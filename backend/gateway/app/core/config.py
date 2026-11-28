import base64
import hashlib
import hmac
import json
import time
from typing import Optional

from pydantic_settings import BaseSettings


_ALLOWED_QA_ENVS = frozenset({"test", "testing", "qa", "development", "dev"})
_FORBIDDEN_PROD_ENVS = frozenset(
    {"prod", "production", "live", "clinical", "clinical_prod", "staging", "release"}
)
_CLOUD_RESEARCH_ALLOWED_ENVS = frozenset({"prod", "production", "cloud", "cloud_research"})


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan API Gateway"
    SERVICE_PORT: int = 8000
    ENVIRONMENT: str = ""
    DENTISCAN_ENV: Optional[str] = None
    DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED: bool = False
    DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED: bool = False
    CLOUD_RESEARCH_ALLOWED_USER_EMAILS: str = ""
    CLOUD_RESEARCH_ALLOWED_CLINIC_IDS: str = ""
    CLOUD_RESEARCH_REQUIRE_NON_TEST_DATA: bool = True
    DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY: str = "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1"
    DATABASE_URL: str
    JWT_SECRET_KEY: str = "change_me_in_env_local"
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"

    # Internal Microservices Base URLs
    IDENTITY_SERVICE_URL: str = "http://identity-service:8001"
    PROFESSIONAL_SERVICE_URL: str = "http://professional-service:8002"
    CLINIC_SERVICE_URL: str = "http://clinic-service:8003"
    SUBSCRIPTION_SERVICE_URL: str = "http://subscription-service:8004"
    AI_INFERENCE_SERVICE_URL: str = "http://host.docker.internal:8008"

    # Culqi Sandbox Integration
    CULQI_ENVIRONMENT: str = "test"
    CULQI_PUBLIC_KEY: str = ""
    CULQI_SECRET_KEY: str = ""
    CULQI_WEBHOOK_SECRET: str = ""

    # Mercado Pago Sandbox Integration
    MERCADOPAGO_ENVIRONMENT: str = "test"
    MERCADOPAGO_PUBLIC_KEY: str = ""
    MERCADOPAGO_ACCESS_TOKEN: str = ""
    MERCADOPAGO_WEBHOOK_SECRET: str = ""

    # Cloud HTTPS Public URL & CORS Origin Governance
    PUBLIC_BASE_URL: str = ""
    CORS_ALLOWED_ORIGINS: str = ""

    # Storage Backend (Local filesystem or Private AWS S3 via IAM Role)
    STORAGE_BACKEND: str = "local"
    STORAGE_LOCAL_ROOT: str = ""
    S3_BUCKET: str = ""
    S3_PREFIX: str = "dentiscan"
    AWS_REGION: str = "us-east-1"
    S3_ENDPOINT_URL: str = ""
    S3_SSE_MODE: str = "AES256"
    S3_KMS_KEY_ID: str = ""
    S3_PRESIGNED_TTL_SECONDS: int = 300
    MEDIA_REQUIRE_AUTH: bool = False

    class Config:
        env_file = ".env"
        extra = "ignore"

    def get_experimental_5ia_guard_status(self) -> dict:
        """
        Evalúa de forma estricta (fail-closed) el estado de entorno y bandera QA.
        Rechaza entornos ausentes, desconocidos, contradictorios o productivos.
        """
        raw_d = (self.DENTISCAN_ENV or "").strip().lower() or None
        raw_e = (self.ENVIRONMENT or "").strip().lower() or None
        missing_env = raw_d is None and raw_e is None
        contradictory = bool(raw_d and raw_e and raw_d != raw_e)
        envs_present = [v for v in (raw_d, raw_e) if v is not None]
        is_prod = any(v in _FORBIDDEN_PROD_ENVS for v in envs_present)
        all_allowed = bool(envs_present) and all(v in _ALLOWED_QA_ENVS for v in envs_present)
        qa_flag = bool(self.DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED)
        allowed = (not missing_env) and (not contradictory) and (not is_prod) and all_allowed and qa_flag
        return {
            "environment": raw_d or raw_e or "MISSING",
            "dentiscan_env": raw_d,
            "runtime_environment": raw_e,
            "missing_env": missing_env,
            "contradictory_envs": contradictory,
            "is_production": is_prod,
            "env_allowlisted": all_allowed and not missing_env and not contradictory,
            "qa_flag_enabled": qa_flag,
            "allowed_in_env": allowed,
            "active_default_policy": self.DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY,
        }

    def is_experimental_5ia_qa_allowed(self) -> bool:
        """
        Fail-closed guard: solo permite modalidad experimental 5-IA cuando se activó
        explícitamente DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=true y el entorno QA explícito es válido.
        """
        return bool(self.get_experimental_5ia_guard_status()["allowed_in_env"])

    def get_cors_allowed_origins(self) -> list[str]:
        """
        Retorna los origenes CORS permitidos:
        - En cloud/produccion restringe explicitamente a CORS_ALLOWED_ORIGINS (o PUBLIC_BASE_URL).
        - En desarrollo local sin configuracion explicita conserva compatibilidad '*'.
        """
        raw = (self.CORS_ALLOWED_ORIGINS or "").strip()
        if raw:
            origins = [item.strip().rstrip("/") for item in raw.split(",") if item.strip()]
            if origins:
                return origins
        pub = (self.PUBLIC_BASE_URL or "").strip().rstrip("/")
        if pub:
            return [pub]
        return ["*"]

    def _allowed_cloud_research_emails(self) -> frozenset[str]:
        return frozenset(
            item.strip().lower()
            for item in (self.CLOUD_RESEARCH_ALLOWED_USER_EMAILS or "").split(",")
            if item.strip()
        )

    def _allowed_cloud_research_clinic_ids(self) -> frozenset[str]:
        return frozenset(
            item.strip()
            for item in (self.CLOUD_RESEARCH_ALLOWED_CLINIC_IDS or "").split(",")
            if item.strip()
        )

    def get_cloud_research_5ia_guard_status(
        self,
        token_payload: Optional[dict] = None,
        clinic_id: Optional[str] = None,
    ) -> dict:
        """
        Evalúa (fail-closed) el modo cloud de investigación 5-IA sin falsificar entorno QA.
        Exige activación explícita en servidor + entorno válido coherente + lista blanca
        de usuarios investigadores (y clínicas si está configurada) + rol DENTIST.
        """
        raw_d = (self.DENTISCAN_ENV or "").strip().lower() or None
        raw_e = (self.ENVIRONMENT or "").strip().lower() or None
        missing_env = raw_d is None and raw_e is None
        contradictory = bool(raw_d and raw_e and raw_d != raw_e)
        envs_present = [v for v in (raw_d, raw_e) if v is not None]
        allowed_envs = _CLOUD_RESEARCH_ALLOWED_ENVS | _ALLOWED_QA_ENVS
        env_valid = (
            (not missing_env)
            and (not contradictory)
            and bool(envs_present)
            and all(v in allowed_envs for v in envs_present)
        )
        flag_enabled = bool(self.DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED)
        allowed_emails = self._allowed_cloud_research_emails()
        allowed_clinics = self._allowed_cloud_research_clinic_ids()

        caller_role = str((token_payload or {}).get("role") or "").strip().upper()
        caller_email = str((token_payload or {}).get("email") or "").strip().lower()
        clinic_str = str(clinic_id or "").strip()

        role_ok = caller_role == "DENTIST"
        email_ok = bool(allowed_emails) and bool(caller_email) and (caller_email in allowed_emails)
        clinic_ok = (not allowed_clinics) or (bool(clinic_str) and clinic_str in allowed_clinics)

        authorized_for_caller = bool(
            env_valid
            and flag_enabled
            and bool(allowed_emails)
            and token_payload is not None
            and role_ok
            and email_ok
            and clinic_ok
        )
        return {
            "enabled": flag_enabled,
            "env_valid": env_valid,
            "environment": raw_d or raw_e or "MISSING",
            "allowlisted_users_configured": len(allowed_emails) > 0,
            "allowlisted_clinics_configured": len(allowed_clinics) > 0,
            "require_non_test_data": bool(self.CLOUD_RESEARCH_REQUIRE_NON_TEST_DATA),
            "authorized_for_caller": authorized_for_caller,
        }

    def authorize_5ia_execution(
        self,
        token_payload: Optional[dict] = None,
        clinic_id: Optional[str] = None,
    ) -> tuple[bool, Optional[str], str]:
        """Retorna (autorizado, ambito, detalle_motivo)."""
        if self.is_experimental_5ia_qa_allowed():
            return True, "QA", "OK"
        cr = self.get_cloud_research_5ia_guard_status(token_payload=token_payload, clinic_id=clinic_id)
        if cr["authorized_for_caller"]:
            return True, "CLOUD_RESEARCH_5IA", "OK"
        if not cr["enabled"]:
            return False, None, "Modalidad experimental 5-IA deshabilitada o prohibida en este entorno."
        if not cr["env_valid"]:
            return False, None, "Modalidad de investigación 5-IA bloqueada por configuración de entorno inconsistente."
        if not cr["allowlisted_users_configured"]:
            return False, None, "Modalidad de investigación 5-IA bloqueada: sin investigadores autorizados en servidor."
        return False, None, "Usuario o clínica no autorizados para la modalidad cloud de investigación 5-IA."

    def build_cloud_research_context_token(
        self,
        *,
        user_id: str,
        dentist_email: str,
        clinic_id: str,
        radiograph_id: str,
    ) -> str:
        """Firma HMAC-SHA256 para autorizar contexto cloud-research entre Gateway y AI Service."""
        payload = {
            "mode": "CLOUD_RESEARCH_5IA",
            "user_id": str(user_id),
            "email": str(dentist_email).strip().lower(),
            "clinic_id": str(clinic_id),
            "radiograph_id": str(radiograph_id),
            "iat": int(time.time()),
        }
        raw_b64 = base64.urlsafe_b64encode(
            json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
        ).decode("ascii")
        sig = hmac.new(
            (self.INTERNAL_SERVICE_SECRET or "").encode("utf-8"),
            raw_b64.encode("ascii"),
            hashlib.sha256,
        ).hexdigest()
        return f"{raw_b64}.{sig}"

    def verify_cloud_research_context_token(self, token: Optional[str], max_age_seconds: int = 300) -> Optional[dict]:
        """Valida localmente token HMAC interno de contexto de investigación cloud."""
        if not token or "." not in token or not (self.INTERNAL_SERVICE_SECRET or "").strip():
            return None
        raw_b64, sig = token.split(".", 1)
        expected = hmac.new(
            self.INTERNAL_SERVICE_SECRET.encode("utf-8"),
            raw_b64.encode("ascii"),
            hashlib.sha256,
        ).hexdigest()
        if not hmac.compare_digest(sig, expected):
            return None
        try:
            data = json.loads(base64.urlsafe_b64decode(raw_b64.encode("ascii")).decode("utf-8"))
        except Exception:
            return None
        if data.get("mode") != "CLOUD_RESEARCH_5IA":
            return None
        iat = int(data.get("iat") or 0)
        if abs(int(time.time()) - iat) > max_age_seconds:
            return None
        return data


settings = Settings()
