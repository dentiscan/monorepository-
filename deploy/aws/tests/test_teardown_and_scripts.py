"""Pruebas unitarias V12 con botocore Stubber, validacion de scripts y allowlist EC2."""

from __future__ import annotations

import hashlib
import json
import re
import sys
from contextlib import contextmanager
from pathlib import Path

import boto3
import botocore.session
from botocore.stub import ANY, Stubber


@contextmanager
def _expect_raises(exc_type):
    try:
        yield
    except exc_type as exc:
        yield_info = exc
        _expect_raises._last = yield_info
        return
    raise AssertionError(f"Se esperaba excepcion {exc_type.__name__}")


AWS_DEPLOY_DIR = Path(__file__).resolve().parents[1]
SCRIPTS_DIR = AWS_DEPLOY_DIR / "scripts"
BILLING_DIR = AWS_DEPLOY_DIR / "billing"
sys.path.insert(0, str(SCRIPTS_DIR))

import teardown_lambda  # noqa: E402
import package_ec2_bundle  # noqa: E402


DEPLOYMENT_ID = "dsv12-20261127000001"
PROJECT_TAG = "dentiscan-v12-demo"
MANAGED_BY = "dentiscan-v12"
BUCKET = f"dentiscan-v12-media-2da2336d34-{DEPLOYMENT_ID}"
SG_ID = "sg-0123456789abcdef0"
KEY_NAME = f"dentiscan-v12-key-{DEPLOYMENT_ID}"
EC2_ROLE = f"DentiScanV12EC2Role-{DEPLOYMENT_ID}"
EC2_PROF = f"DentiScanV12EC2Profile-{DEPLOYMENT_ID}"
SCHED_NAME = f"dentiscan-v12-teardown-{DEPLOYMENT_ID}"
SCHED_ROLE = f"DentiScanV12SchedulerRole-{DEPLOYMENT_ID}"
APP_LOG_GROUP = f"/dentiscan-v12/{DEPLOYMENT_ID}"
ACCT_ID = "123456789012"
ACCT_SHA256 = hashlib.sha256(ACCT_ID.encode("utf-8")).hexdigest()


def _make_stubbed_clients():
    session = botocore.session.get_session()
    raw = {
        name: boto3.Session().client(name, region_name="us-east-1", aws_access_key_id="test", aws_secret_access_key="test")
        for name in ("sts", "ec2", "s3", "iam", "scheduler", "logs", "lambda")
    }
    stubs = {name: Stubber(client) for name, client in raw.items()}
    return raw, stubs


def _base_event() -> dict[str, str]:
    return {
        "deployment_id": DEPLOYMENT_ID,
        "project_tag": PROJECT_TAG,
        "managed_by": MANAGED_BY,
        "region": "us-east-1",
        "expected_account_sha256": ACCT_SHA256,
        "s3_bucket": BUCKET,
        "security_group_id": SG_ID,
        "key_name": KEY_NAME,
        "ec2_iam_role_name": EC2_ROLE,
        "ec2_iam_profile_name": EC2_PROF,
        "schedule_name": SCHED_NAME,
        "scheduler_role_name": SCHED_ROLE,
        "app_log_group": APP_LOG_GROUP,
    }


def test_lambda_teardown_happy_path_aborts_multipart_and_cleans_exact_resources():
    clients, stubs = _make_stubbed_clients()
    with stubs["sts"], stubs["ec2"], stubs["s3"], stubs["iam"], stubs["scheduler"], stubs["logs"]:
        stubs["sts"].add_response("get_caller_identity", {"Account": ACCT_ID, "UserId": "AIDATEST", "Arn": f"arn:aws:iam::{ACCT_ID}:root"})

        # 1. EC2 terminate + wait terminated
        stubs["ec2"].add_response(
            "describe_instances",
            {"Reservations": [{"Instances": [{"InstanceId": "i-0aabbccddeeff0011", "State": {"Name": "running"}}]}]},
            {"Filters": ANY},
        )
        stubs["ec2"].add_response(
            "terminate_instances",
            {"TerminatingInstances": [{"InstanceId": "i-0aabbccddeeff0011"}]},
            {"InstanceIds": ["i-0aabbccddeeff0011"]},
        )
        stubs["ec2"].add_response(
            "describe_instances",
            {"Reservations": [{"Instances": [{"InstanceId": "i-0aabbccddeeff0011", "State": {"Name": "terminated"}}]}]},
            {"InstanceIds": ["i-0aabbccddeeff0011"]},
        )

        # 2. EBS, snapshots, EIPs
        stubs["ec2"].add_response("describe_volumes", {"Volumes": [{"VolumeId": "vol-00112233445566778"}]}, {"Filters": ANY})
        stubs["ec2"].add_response("delete_volume", {}, {"VolumeId": "vol-00112233445566778"})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})

        # 3. S3 tags verified -> multipart abort -> object versions delete -> delete_bucket
        stubs["s3"].add_response("head_bucket", {}, {"Bucket": BUCKET})
        stubs["s3"].add_response(
            "get_bucket_tagging",
            {"TagSet": [{"Key": "Project", "Value": PROJECT_TAG}, {"Key": "ManagedBy", "Value": MANAGED_BY}, {"Key": "DeploymentId", "Value": DEPLOYMENT_ID}]},
            {"Bucket": BUCKET},
        )
        stubs["s3"].add_response(
            "list_multipart_uploads",
            {"Uploads": [{"Key": "radiographs/broken.dcm", "UploadId": "up-123"}]},
            {"Bucket": BUCKET},
        )
        stubs["s3"].add_response("abort_multipart_upload", {}, {"Bucket": BUCKET, "Key": "radiographs/broken.dcm", "UploadId": "up-123"})
        stubs["s3"].add_response(
            "list_object_versions",
            {"Versions": [{"Key": "radiographs/ok.jpg", "VersionId": "v1"}], "DeleteMarkers": [{"Key": "radiographs/old.jpg", "VersionId": "m1"}]},
            {"Bucket": BUCKET},
        )
        stubs["s3"].add_response(
            "delete_objects",
            {"Deleted": [{"Key": "radiographs/ok.jpg"}, {"Key": "radiographs/old.jpg"}]},
            {"Bucket": BUCKET, "Delete": {"Objects": [{"Key": "radiographs/ok.jpg", "VersionId": "v1"}, {"Key": "radiographs/old.jpg", "VersionId": "m1"}]}},
        )
        stubs["s3"].add_response("delete_bucket", {}, {"Bucket": BUCKET})

        # 4. Pre-IAM/Scheduler billable residuals check (all clean)
        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_client_error("head_bucket", service_error_code="404", http_status_code=404)

        # 5. SG, KeyPair, EC2 IAM
        stubs["ec2"].add_response("delete_security_group", {}, {"GroupId": SG_ID})
        stubs["ec2"].add_response("delete_key_pair", {}, {"KeyName": KEY_NAME})
        stubs["iam"].add_response("remove_role_from_instance_profile", {}, {"InstanceProfileName": EC2_PROF, "RoleName": EC2_ROLE})
        stubs["iam"].add_response("delete_instance_profile", {}, {"InstanceProfileName": EC2_PROF})
        stubs["iam"].add_response("list_role_policies", {"PolicyNames": ["DentiScanV12S3ScopedAccess"]}, {"RoleName": EC2_ROLE})
        stubs["iam"].add_response("delete_role_policy", {}, {"RoleName": EC2_ROLE, "PolicyName": "DentiScanV12S3ScopedAccess"})
        stubs["iam"].add_response("delete_role", {}, {"RoleName": EC2_ROLE})

        # 5b. Verify 0 final residuals (incl SG) BEFORE removing Scheduler & App LogGroup
        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_client_error("head_bucket", service_error_code="404", http_status_code=404)
        stubs["ec2"].add_response("describe_security_groups", {"SecurityGroups": []}, {"Filters": ANY})

        # 6. Remove Scheduler, SchedulerRole, App LogGroup
        stubs["scheduler"].add_response("delete_schedule", {}, {"Name": SCHED_NAME})
        stubs["iam"].add_response("list_role_policies", {"PolicyNames": ["InvokeExactTeardownLambda"]}, {"RoleName": SCHED_ROLE})
        stubs["iam"].add_response("delete_role_policy", {}, {"RoleName": SCHED_ROLE, "PolicyName": "InvokeExactTeardownLambda"})
        stubs["iam"].add_response("delete_role", {}, {"RoleName": SCHED_ROLE})
        stubs["logs"].add_response("delete_log_group", {}, {"logGroupName": APP_LOG_GROUP})

        result = teardown_lambda.lambda_handler(_base_event(), None, clients=clients, sleep_fn=lambda _: None)

        assert result["status"] == "AUTO_TEARDOWN_COMPLETED"
        assert result["errors"] == []
        assert result["residuals"] == []
        assert result["deleted"]["s3_multipart_aborted"] == ["radiographs/broken.dcm:up-123"]
        assert result["deleted"]["s3_bucket"] == [BUCKET]
        assert result["deleted"]["scheduler"] == [SCHED_NAME]
        for st in stubs.values():
            st.assert_no_pending_responses()


def test_lambda_teardown_partial_failure_raises_and_preserves_scheduler():
    clients, stubs = _make_stubbed_clients()
    with stubs["sts"], stubs["ec2"], stubs["s3"], stubs["iam"], stubs["scheduler"], stubs["logs"]:
        stubs["sts"].add_response("get_caller_identity", {"Account": ACCT_ID, "UserId": "AIDATEST", "Arn": f"arn:aws:iam::{ACCT_ID}:root"})
        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})

        # S3 delete_objects returns explicit per-object error -> must refuse deleting bucket & scheduler
        stubs["s3"].add_response("head_bucket", {}, {"Bucket": BUCKET})
        stubs["s3"].add_response(
            "get_bucket_tagging",
            {"TagSet": [{"Key": "Project", "Value": PROJECT_TAG}, {"Key": "ManagedBy", "Value": MANAGED_BY}, {"Key": "DeploymentId", "Value": DEPLOYMENT_ID}]},
            {"Bucket": BUCKET},
        )
        stubs["s3"].add_response("list_multipart_uploads", {}, {"Bucket": BUCKET})
        stubs["s3"].add_response(
            "list_object_versions",
            {"Versions": [{"Key": "locked.bin", "VersionId": "v1"}]},
            {"Bucket": BUCKET},
        )
        stubs["s3"].add_response(
            "delete_objects",
            {"Errors": [{"Key": "locked.bin", "VersionId": "v1", "Code": "AccessDenied", "Message": "Locked"}]},
            {"Bucket": BUCKET, "Delete": {"Objects": [{"Key": "locked.bin", "VersionId": "v1"}]}},
        )

        # Residual scan sees S3 bucket still alive -> reschedules bounded recovery and raises BEFORE scheduler.delete_schedule!
        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_response("head_bucket", {}, {"Bucket": BUCKET})
        stubs["scheduler"].add_response("get_schedule", {"Arn": f"arn:aws:scheduler:us-east-1:{ACCT_ID}:schedule/default/{SCHED_NAME}", "FlexibleTimeWindow": {"Mode": "OFF"}, "Name": SCHED_NAME, "ScheduleExpression": "at(2026-11-27T00:00:00)", "Target": {"Arn": "arn:aws:lambda:us-east-1:123456789012:function:fn", "RoleArn": f"arn:aws:iam::{ACCT_ID}:role/{SCHED_ROLE}", "Input": "{}"}}, {"Name": SCHED_NAME})
        stubs["scheduler"].add_response("update_schedule", {"ScheduleArn": f"arn:aws:scheduler:us-east-1:{ACCT_ID}:schedule/default/{SCHED_NAME}"})

        with _expect_raises(RuntimeError):
            teardown_lambda.lambda_handler(_base_event(), None, clients=clients, sleep_fn=lambda _: None)

        payload = json.loads(str(_expect_raises._last))
        assert payload["status"] == "AUTO_TEARDOWN_PARTIAL_FAILURE"
        assert "AUTO_TEARDOWN_COMPLETED" not in str(_expect_raises._last)
        assert any("s3:delete_objects" in e for e in payload["errors"])
        assert f"s3_bucket:{BUCKET}" in payload["residuals"]
        for st in stubs.values():
            st.assert_no_pending_responses()


def test_lambda_teardown_refuses_wildcard_or_missing_deployment_id():
    for bad in ("", "   ", "all", "ALL", "*"):
        with _expect_raises(ValueError):
            teardown_lambda.lambda_handler({"deployment_id": bad}, None)


def test_lambda_teardown_refuses_mismatched_s3_bucket_tags():
    clients, stubs = _make_stubbed_clients()
    with stubs["sts"], stubs["ec2"], stubs["s3"], stubs["iam"], stubs["scheduler"], stubs["logs"]:
        stubs["sts"].add_response("get_caller_identity", {"Account": ACCT_ID, "UserId": "AIDATEST", "Arn": f"arn:aws:iam::{ACCT_ID}:root"})
        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_response("head_bucket", {}, {"Bucket": BUCKET})
        stubs["s3"].add_response(
            "get_bucket_tagging",
            {"TagSet": [{"Key": "Project", "Value": PROJECT_TAG}, {"Key": "ManagedBy", "Value": MANAGED_BY}, {"Key": "DeploymentId", "Value": "other-deploy"}]},
            {"Bucket": BUCKET},
        )
        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_response("head_bucket", {}, {"Bucket": BUCKET})
        stubs["scheduler"].add_response("get_schedule", {"Arn": f"arn:aws:scheduler:us-east-1:{ACCT_ID}:schedule/default/{SCHED_NAME}", "FlexibleTimeWindow": {"Mode": "OFF"}, "Name": SCHED_NAME, "ScheduleExpression": "at(2026-11-27T00:00:00)", "Target": {"Arn": "arn:aws:lambda:us-east-1:123456789012:function:fn", "RoleArn": f"arn:aws:iam::{ACCT_ID}:role/{SCHED_ROLE}", "Input": "{}"}}, {"Name": SCHED_NAME})
        stubs["scheduler"].add_response("update_schedule", {"ScheduleArn": f"arn:aws:scheduler:us-east-1:{ACCT_ID}:schedule/default/{SCHED_NAME}"})

        with _expect_raises(RuntimeError):
            teardown_lambda.lambda_handler(_base_event(), None, clients=clients, sleep_fn=lambda _: None)

        payload = json.loads(str(_expect_raises._last))
        assert any("s3:tag_mismatch" in e for e in payload["errors"])


def test_scripts_policies_and_stop_gates_static_assertions():
    setup_teardown = (SCRIPTS_DIR / "setup_auto_teardown.sh").read_text(encoding="utf-8")
    setup_code_lines = "\n".join(
        ln for ln in setup_teardown.splitlines() if not ln.lstrip().startswith("#")
    )
    assert "DentiScanDemo*" not in setup_code_lines
    assert "AbortMultipartUpload" in setup_code_lines
    assert "put-retention-policy" in setup_code_lines
    assert "--retention-in-days 7" in setup_code_lines
    assert "MSYS_NO_PATHCONV=1" in setup_code_lines

    budgets = (BILLING_DIR / "setup_budgets_alerts.sh").read_text(encoding="utf-8")
    budgets_code = "\n".join(
        ln for ln in budgets.splitlines() if not ln.lstrip().startswith("#")
    )
    assert ">/dev/null 2>&1 || true" not in budgets_code
    assert '"IncludeTax": True' in budgets_code
    assert "describe-notifications-for-budget" in budgets_code
    assert "describe-subscribers-for-notification" in budgets_code

    deploy_sh = (SCRIPTS_DIR / "deploy_ec2_demo.sh").read_text(encoding="utf-8")
    deploy_code = "\n".join(
        ln for ln in deploy_sh.splitlines() if not ln.lstrip().startswith("#")
    )
    assert not re.search(r'(?<!\d)\d{12}(?!\d)', deploy_sh.replace("20261127180000", ""))
    assert "BucketKeyEnabled" not in deploy_code
    assert '"SSEAlgorithm":"AES256"' in deploy_code

    teardown_sh = (SCRIPTS_DIR / "teardown_ec2_demo.sh").read_text(encoding="utf-8")
    teardown_code = "\n".join(
        ln for ln in teardown_sh.splitlines() if not ln.lstrip().startswith("#")
    )
    assert not re.search(r'(?<!\d)\d{12}(?!\d)', teardown_sh)
    assert "|| true" not in teardown_code.replace("2>/dev/null || true", "")


def test_package_ec2_bundle_allowlist_excludes_secrets_and_qa_data():
    plan = package_ec2_bundle.collect_bundle_entries(include_models=False)
    paths = [item["path"] for item in plan["included_files"]]
    assert "deploy/aws/docker-compose.cloud.yml" in paths
    assert "deploy/aws/.env.cloud.example" in paths
    assert "base_de_datos/01_init.sh" in paths
    assert "backend/gateway/app/main.py" in paths or any(p.startswith("backend/gateway/") for p in paths)
    assert any(p.startswith("backend/ai_service/") for p in paths)
    assert any(p.startswith("IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/inference/") for p in paths)

    for bad_cand in (
        ".env",
        "deploy/aws/.env.cloud",
        "deploy/aws/state/key.pem",
        "deploy/aws/seed/sample_images/rx.png",
        "C:/Project/DentiScan_Secure/CUENTAS_QA_DENTISCAN.xlsx",
        "IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/models/tooth/yolo11_tooth_best.pt",
        "backend/gateway/tests/test_x.py",
        "frontend/android/local.properties",
        "docs/entrega/V11/DENTISCAN_ENTREGA_V11.zip",
    ):
        ok, _ = package_ec2_bundle.verify_bundle_path(bad_cand, include_models=False)
        assert not ok, f"Debio bloquear ruta peligrosa: {bad_cand}"
    for p in paths:
        assert not p.endswith((".pt", ".pth", ".pem", ".kdbx", ".xlsx", ".zip", ".apk"))
        assert "/tests/" not in f"/{p}"


if __name__ == "__main__":
    tests = [
        test_lambda_teardown_happy_path_aborts_multipart_and_cleans_exact_resources,
        test_lambda_teardown_partial_failure_raises_and_preserves_scheduler,
        test_lambda_teardown_refuses_wildcard_or_missing_deployment_id,
        test_lambda_teardown_refuses_mismatched_s3_bucket_tags,
        test_scripts_policies_and_stop_gates_static_assertions,
        test_package_ec2_bundle_allowlist_excludes_secrets_and_qa_data,
    ]
    for fn in tests:
        fn()
        print(f"PASSED: {fn.__name__}")
    print(f"ALL_{len(tests)}_AWS_TEARDOWN_AND_ALLOWLIST_TESTS_PASSED")
