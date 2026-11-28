"""Sonda de Verificacion IMDSv2 (PUT token) y Acceso S3 Sin Exposicion de Credenciales."""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request


def test_unauth_get_blocked(imds_base_url: str, timeout: float = 2.0) -> tuple[bool, str]:
    req = urllib.request.Request(f"{imds_base_url.rstrip('/')}/latest/meta-data/", method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return False, f"unexpected_http_{resp.status}"
    except urllib.error.HTTPError as exc:
        return True, f"http_{exc.code}_unauth_rejected"
    except Exception as exc:
        return True, f"network_blocked:{type(exc).__name__}"


def acquire_imdsv2_token(imds_base_url: str, timeout: float = 2.0) -> tuple[bool, str]:
    req = urllib.request.Request(
        f"{imds_base_url.rstrip('/')}/latest/api/token",
        method="PUT",
        headers={"X-aws-ec2-metadata-token-ttl-seconds": "60"},
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            token = resp.read().decode("utf-8", errors="replace").strip()
            if resp.status == 200 and token:
                return True, token
            return False, f"unexpected_status_{resp.status}"
    except urllib.error.HTTPError as exc:
        return False, f"http_{exc.code}"
    except Exception as exc:
        return False, f"blocked:{type(exc).__name__}"


def read_iam_role_name(imds_base_url: str, token: str, timeout: float = 2.0) -> str:
    req = urllib.request.Request(
        f"{imds_base_url.rstrip('/')}/latest/meta-data/iam/security-credentials/",
        method="GET",
        headers={"X-aws-ec2-metadata-token": token},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        roles = [ln.strip() for ln in resp.read().decode("utf-8", errors="replace").splitlines() if ln.strip()]
    if not roles:
        raise RuntimeError("IMDSv2 sin rol IAM asignado.")
    # Solo retorna el nombre del rol; NUNCA lee ni imprime AccessKeyId/SecretAccessKey/Token
    return roles[0]


def verify_s3_access(bucket: str, region: str, endpoint_url: str | None = None) -> dict[str, object]:
    import boto3

    kwargs: dict[str, object] = {"region_name": region}
    if endpoint_url:
        kwargs["endpoint_url"] = endpoint_url
    s3 = boto3.client("s3", **kwargs)
    s3.head_bucket(Bucket=bucket)
    listing = s3.list_objects_v2(Bucket=bucket, MaxKeys=1)
    return {
        "s3_bucket": bucket,
        "head_bucket_ok": True,
        "list_objects_status_ok": listing.get("ResponseMetadata", {}).get("HTTPStatusCode") == 200,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Verificador IMDSv2 PUT + S3 sin fugas de credenciales")
    ap.add_argument("--mode", choices=["allow", "deny"], required=True)
    ap.add_argument("--imds-base-url", default="http://169.254.169.254")
    ap.add_argument("--timeout", type=float, default=2.0)
    ap.add_argument("--s3-bucket", default=os.environ.get("S3_BUCKET", ""))
    ap.add_argument("--aws-region", default=os.environ.get("AWS_REGION", "us-east-1"))
    ap.add_argument("--s3-endpoint-url", default=os.environ.get("S3_ENDPOINT_URL", "") or None)
    args = ap.parse_args()

    if args.mode == "deny":
        unauth_ok, unauth_detail = test_unauth_get_blocked(args.imds_base_url, timeout=args.timeout)
        put_ok, put_detail = acquire_imdsv2_token(args.imds_base_url, timeout=args.timeout)
        if put_ok:
            print(
                json.dumps(
                    {
                        "mode": "deny",
                        "isolation_passed": False,
                        "reason": "IMDSV2_PUT_TOKEN_UNEXPECTEDLY_SUCCEEDED",
                        "unauth_get": unauth_detail,
                    }
                )
            )
            return 3
        print(
            json.dumps(
                {
                    "mode": "deny",
                    "isolation_passed": True,
                    "unauth_get_blocked": unauth_ok,
                    "unauth_get_detail": unauth_detail,
                    "imdsv2_put_blocked": True,
                    "imdsv2_put_detail": put_detail,
                    "credentials_exposed": False,
                }
            )
        )
        return 0

    put_ok, token_or_err = acquire_imdsv2_token(args.imds_base_url, timeout=args.timeout)
    if not put_ok:
        print(json.dumps({"mode": "allow", "authorized_passed": False, "put_error": token_or_err}))
        return 4

    role_name = read_iam_role_name(args.imds_base_url, token_or_err, timeout=args.timeout)
    s3_result: dict[str, object] = {"skipped": True}
    if args.s3_bucket:
        s3_result = verify_s3_access(args.s3_bucket, args.aws_region, endpoint_url=args.s3_endpoint_url)

    print(
        json.dumps(
            {
                "mode": "allow",
                "authorized_passed": True,
                "imdsv2_put_token_acquired": True,
                "iam_role_name": role_name,
                "s3_verification": s3_result,
                "credentials_exposed": False,
            }
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
