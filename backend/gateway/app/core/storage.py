"""
backend/gateway/app/core/storage.py
Adaptador dual de almacenamiento para DentiScan (Local filesystem / AWS S3 privado).

Garantias de seguridad e integridad:
- Ninguna URL publica de S3; acceso estrictamente privado con cifrado en reposo (SSE-S3 o KMS).
- Cero credenciales AWS en codigo cliente (en AWS usa IAM Instance Profile / cadena estandar boto3).
- Validacion estricta de claves para bloquear path traversal (.., /, \\, null bytes).
- Verificacion de integridad SHA-256 en carga y lectura S3.
- Emision de URLs prefirmadas con expiracion corta configurable (<= 900 s).
"""

from __future__ import annotations

import hashlib
import json
import os
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional

from app.core.config import settings

VALID_CATEGORIES = frozenset({"radiographs", "intraoral", "documents", "avatars", "crops"})
_SAFE_KEY_RE = re.compile(r"^[A-Za-z0-9._-]+$")
MAX_PRESIGNED_TTL_SECONDS = 900


class StorageConfigError(RuntimeError):
    """Error de configuracion o soporte del backend de almacenamiento."""


class StorageSecurityError(RuntimeError):
    """Violacion de clave, traversal o configuracion insegura en S3."""


class StorageIntegrityError(RuntimeError):
    """Discrepancia criptografica SHA-256 al recuperar un objeto."""


@dataclass(frozen=True)
class StoredObjectMeta:
    backend: str
    category: str
    key: str
    full_location: str
    size_bytes: int
    sha256: str
    content_type: str


def sanitize_storage_key(key: str) -> str:
    clean = (key or "").strip()
    if (
        not clean
        or ".." in clean
        or "/" in clean
        or "\\" in clean
        or "\x00" in clean
        or not _SAFE_KEY_RE.match(clean)
    ):
        raise StorageSecurityError(f"Clave de almacenamiento invalida o insegura: {key!r}")
    return clean


def _validate_category(category: str) -> str:
    cat = (category or "").strip().lower()
    if cat not in VALID_CATEGORIES:
        raise StorageSecurityError(f"Categoria de almacenamiento no permitida: {category!r}")
    return cat


class StorageAdapter:
    """Abstraccion unificada de persistencia binaria y JSON (Local <-> AWS S3 privado)."""

    def __init__(
        self,
        *,
        backend: Optional[str] = None,
        local_root: Optional[str] = None,
        bucket: Optional[str] = None,
        prefix: Optional[str] = None,
        region: Optional[str] = None,
        endpoint_url: Optional[str] = None,
        sse_mode: Optional[str] = None,
        kms_key_id: Optional[str] = None,
        presigned_ttl_seconds: Optional[int] = None,
        s3_client: Any = None,
    ) -> None:
        self.backend = (backend or settings.STORAGE_BACKEND or "local").strip().lower()
        if self.backend not in ("local", "s3"):
            raise StorageConfigError(f"STORAGE_BACKEND invalido: {self.backend!r}. Use 'local' o 's3'.")

        raw_root = local_root if local_root is not None else settings.STORAGE_LOCAL_ROOT
        self.local_root = Path(raw_root or os.path.join(os.getcwd(), "media")).resolve()
        self.bucket = (bucket if bucket is not None else settings.S3_BUCKET).strip()
        self.prefix = (prefix if prefix is not None else settings.S3_PREFIX).strip().strip("/")
        self.region = (region if region is not None else settings.AWS_REGION).strip() or "us-east-1"
        raw_endpoint = endpoint_url if endpoint_url is not None else settings.S3_ENDPOINT_URL
        self.endpoint_url = (raw_endpoint or "").strip() or None
        self.sse_mode = (sse_mode if sse_mode is not None else settings.S3_SSE_MODE).strip() or "AES256"
        self.kms_key_id = (kms_key_id if kms_key_id is not None else settings.S3_KMS_KEY_ID).strip() or None
        raw_ttl = int(presigned_ttl_seconds if presigned_ttl_seconds is not None else settings.S3_PRESIGNED_TTL_SECONDS)
        self.presigned_ttl_seconds = max(1, min(raw_ttl, MAX_PRESIGNED_TTL_SECONDS))
        self._s3_client = s3_client

        if self.backend == "local":
            for cat in VALID_CATEGORIES:
                (self.local_root / cat).mkdir(parents=True, exist_ok=True)
        elif not self.bucket:
            raise StorageConfigError("STORAGE_BACKEND='s3' requiere S3_BUCKET configurado.")

    def _get_s3_client(self) -> Any:
        if self._s3_client is not None:
            return self._s3_client
        try:
            import boto3  # type: ignore
            from botocore.config import Config  # type: ignore
        except ImportError as exc:
            raise StorageConfigError(
                "boto3 no esta instalado; agreguelo al entorno para usar STORAGE_BACKEND=s3."
            ) from exc

        kwargs: Dict[str, Any] = {
            "region_name": self.region,
            "config": Config(signature_version="s3v4", s3={"addressing_style": "path"} if self.endpoint_url else {}),
        }
        if self.endpoint_url:
            kwargs["endpoint_url"] = self.endpoint_url
        self._s3_client = boto3.client("s3", **kwargs)
        return self._s3_client

    def _local_path(self, category: str, filename: str) -> Path:
        cat = _validate_category(category)
        safe_name = sanitize_storage_key(filename)
        cat_dir = (self.local_root / cat).resolve()
        cat_dir.mkdir(parents=True, exist_ok=True)
        target = (cat_dir / safe_name).resolve()
        if not target.is_relative_to(cat_dir):
            raise StorageSecurityError("Path traversal detectado fuera del directorio de categoria.")
        return target

    def _s3_object_key(self, category: str, filename: str) -> str:
        cat = _validate_category(category)
        safe_name = sanitize_storage_key(filename)
        parts = [p for p in (self.prefix, cat, safe_name) if p]
        return "/".join(parts)

    def _build_sse_kwargs(self) -> Dict[str, Any]:
        if self.sse_mode == "aws:kms":
            res: Dict[str, Any] = {"ServerSideEncryption": "aws:kms"}
            if self.kms_key_id:
                res["SSEKMSKeyId"] = self.kms_key_id
            return res
        return {"ServerSideEncryption": "AES256"}

    def save_bytes(
        self,
        category: str,
        filename: str,
        data: bytes,
        *,
        content_type: str = "application/octet-stream",
        metadata: Optional[Dict[str, str]] = None,
    ) -> StoredObjectMeta:
        cat = _validate_category(category)
        safe_name = sanitize_storage_key(filename)
        sha256 = hashlib.sha256(data).hexdigest()

        if self.backend == "local":
            target = self._local_path(cat, safe_name)
            tmp_path = target.with_name(f".tmp_{os.getpid()}_{safe_name}")
            try:
                with open(tmp_path, "wb") as f:
                    f.write(data)
                os.replace(tmp_path, target)
            finally:
                if tmp_path.exists():
                    try:
                        tmp_path.unlink()
                    except OSError:
                        pass
            return StoredObjectMeta(
                backend="local",
                category=cat,
                key=safe_name,
                full_location=str(target),
                size_bytes=len(data),
                sha256=sha256,
                content_type=content_type,
            )

        object_key = self._s3_object_key(cat, safe_name)
        meta_headers = {str(k).lower(): str(v) for k, v in (metadata or {}).items()}
        meta_headers["sha256"] = sha256
        meta_headers["category"] = cat
        put_kwargs: Dict[str, Any] = {
            "Bucket": self.bucket,
            "Key": object_key,
            "Body": data,
            "ContentType": content_type,
            "Metadata": meta_headers,
            **self._build_sse_kwargs(),
        }
        # Nunca establecer ACL='public-read' ni equivalentes publicos.
        self._get_s3_client().put_object(**put_kwargs)
        return StoredObjectMeta(
            backend="s3",
            category=cat,
            key=safe_name,
            full_location=f"s3://{self.bucket}/{object_key}",
            size_bytes=len(data),
            sha256=sha256,
            content_type=content_type,
        )

    def read_bytes(
        self,
        category: str,
        filename: str,
        *,
        expected_sha256: Optional[str] = None,
    ) -> Optional[bytes]:
        cat = _validate_category(category)
        safe_name = sanitize_storage_key(filename)

        if self.backend == "local":
            target = self._local_path(cat, safe_name)
            if not target.is_file():
                return None
            raw = target.read_bytes()
            if expected_sha256:
                actual = hashlib.sha256(raw).hexdigest()
                if actual.lower() != expected_sha256.lower():
                    raise StorageIntegrityError(
                        f"Discrepancia SHA-256 en objeto local {cat}/{safe_name}."
                    )
            return raw

        object_key = self._s3_object_key(cat, safe_name)
        client = self._get_s3_client()
        try:
            resp = client.get_object(Bucket=self.bucket, Key=object_key)
        except Exception as exc:
            err_code = str(getattr(exc, "response", {}).get("Error", {}).get("Code", ""))
            if err_code in ("NoSuchKey", "404", "NotFound"):
                return None
            raise

        raw = resp["Body"].read()
        meta = {str(k).lower(): str(v) for k, v in (resp.get("Metadata") or {}).items()}
        target_sha = (expected_sha256 or meta.get("sha256") or "").strip().lower()
        if target_sha:
            actual_sha = hashlib.sha256(raw).hexdigest().lower()
            if actual_sha != target_sha:
                raise StorageIntegrityError(
                    f"Discrepancia SHA-256 en objeto S3 {object_key}: esperado={target_sha}, real={actual_sha}."
                )
        return raw

    def write_json(self, category: str, filename: str, payload: Dict[str, Any]) -> StoredObjectMeta:
        encoded = json.dumps(payload, ensure_ascii=False, indent=2).encode("utf-8")
        return self.save_bytes(category, filename, encoded, content_type="application/json")

    def read_json(self, category: str, filename: str) -> Optional[Dict[str, Any]]:
        raw = self.read_bytes(category, filename)
        if raw is None:
            return None
        return json.loads(raw.decode("utf-8"))

    def exists(self, category: str, filename: str) -> bool:
        cat = _validate_category(category)
        safe_name = sanitize_storage_key(filename)
        if self.backend == "local":
            return self._local_path(cat, safe_name).is_file()
        object_key = self._s3_object_key(cat, safe_name)
        try:
            self._get_s3_client().head_object(Bucket=self.bucket, Key=object_key)
            return True
        except Exception as exc:
            err_code = str(getattr(exc, "response", {}).get("Error", {}).get("Code", ""))
            if err_code in ("NoSuchKey", "404", "NotFound"):
                return False
            raise

    def list_keys(self, category: str, *, suffix: Optional[str] = None) -> List[str]:
        cat = _validate_category(category)
        if self.backend == "local":
            cat_dir = self.local_root / cat
            if not cat_dir.is_dir():
                return []
            items = [p.name for p in cat_dir.iterdir() if p.is_file() and not p.name.startswith(".tmp_")]
            if suffix:
                items = [name for name in items if name.endswith(suffix)]
            return sorted(items)

        cat_prefix = f"{self.prefix}/{cat}/" if self.prefix else f"{cat}/"
        client = self._get_s3_client()
        keys: List[str] = []
        continuation: Optional[str] = None
        while True:
            kwargs: Dict[str, Any] = {"Bucket": self.bucket, "Prefix": cat_prefix}
            if continuation:
                kwargs["ContinuationToken"] = continuation
            resp = client.list_objects_v2(**kwargs)
            for obj in resp.get("Contents") or []:
                full_key = obj.get("Key", "")
                rel = full_key[len(cat_prefix):] if full_key.startswith(cat_prefix) else os.path.basename(full_key)
                if rel and (not suffix or rel.endswith(suffix)):
                    keys.append(rel)
            if not resp.get("IsTruncated"):
                break
            continuation = resp.get("NextContinuationToken")
        return sorted(keys)

    def delete_object(self, category: str, filename: str) -> bool:
        cat = _validate_category(category)
        safe_name = sanitize_storage_key(filename)
        if self.backend == "local":
            target = self._local_path(cat, safe_name)
            if target.is_file():
                target.unlink()
                return True
            return False
        object_key = self._s3_object_key(cat, safe_name)
        self._get_s3_client().delete_object(Bucket=self.bucket, Key=object_key)
        return True

    def generate_presigned_get_url(
        self,
        category: str,
        filename: str,
        *,
        expires_in: Optional[int] = None,
        response_content_type: Optional[str] = None,
    ) -> str:
        cat = _validate_category(category)
        safe_name = sanitize_storage_key(filename)
        if self.backend != "s3":
            raise StorageConfigError(
                "Presigned URLs de S3 solo aplican cuando STORAGE_BACKEND=s3; en local utilice rutas autenticadas del Gateway."
            )
        ttl = max(1, min(int(expires_in or self.presigned_ttl_seconds), MAX_PRESIGNED_TTL_SECONDS))
        object_key = self._s3_object_key(cat, safe_name)
        params: Dict[str, Any] = {"Bucket": self.bucket, "Key": object_key}
        if response_content_type:
            params["ResponseContentType"] = response_content_type
        return self._get_s3_client().generate_presigned_url(
            ClientMethod="get_object",
            Params=params,
            ExpiresIn=ttl,
        )

    def audit_s3_bucket_security(self) -> Dict[str, Any]:
        if self.backend != "s3":
            raise StorageConfigError("audit_s3_bucket_security solo aplica a STORAGE_BACKEND=s3.")
        client = self._get_s3_client()
        pab_cfg = client.get_public_access_block(Bucket=self.bucket).get("PublicAccessBlockConfiguration") or {}
        pab_ok = all(
            bool(pab_cfg.get(flag))
            for flag in (
                "BlockPublicAcls",
                "IgnorePublicAcls",
                "BlockPublicPolicy",
                "RestrictPublicBuckets",
            )
        )
        enc_rules = (
            client.get_bucket_encryption(Bucket=self.bucket)
            .get("ServerSideEncryptionConfiguration", {})
            .get("Rules", [])
        )
        sse_algos = [
            rule.get("ApplyServerSideEncryptionByDefault", {}).get("SSEAlgorithm")
            for rule in enc_rules
        ]
        enc_ok = any(alg in ("AES256", "aws:kms") for alg in sse_algos)
        return {
            "bucket": self.bucket,
            "public_access_blocked": pab_ok,
            "public_access_block_configuration": pab_cfg,
            "encryption_enabled": enc_ok,
            "sse_algorithms": sse_algos,
        }


_cached_signature: Optional[tuple] = None
_cached_adapter: Optional[StorageAdapter] = None


def get_storage_adapter() -> StorageAdapter:
    global _cached_signature, _cached_adapter
    sig = (
        settings.STORAGE_BACKEND,
        settings.STORAGE_LOCAL_ROOT,
        settings.S3_BUCKET,
        settings.S3_PREFIX,
        settings.AWS_REGION,
        settings.S3_ENDPOINT_URL,
        settings.S3_SSE_MODE,
        settings.S3_KMS_KEY_ID,
        settings.S3_PRESIGNED_TTL_SECONDS,
    )
    if _cached_adapter is None or _cached_signature != sig:
        _cached_adapter = StorageAdapter()
        _cached_signature = sig
    return _cached_adapter


def reset_storage_adapter() -> None:
    global _cached_signature, _cached_adapter
    _cached_signature = None
    _cached_adapter = None
