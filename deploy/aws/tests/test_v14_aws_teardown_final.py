"""DentiScan V14 — Pruebas especificas de perdida de permisos IAM durante autolimpieza y cierre verificable."""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

from botocore.exceptions import ClientError

REPO_ROOT = Path(__file__).resolve().parents[3]
SCRIPTS_DIR = REPO_ROOT / "deploy" / "aws" / "scripts"
sys.path.insert(0, str(SCRIPTS_DIR))

import teardown_lambda  # noqa: E402


DEPLOYMENT_ID = "dsv14-20261127000001"
PROJECT_TAG = "dentiscan-v13-demo"
MANAGED_BY = "dentiscan-v13"
BUCKET = f"dentiscan-v13-media-test-{DEPLOYMENT_ID}"
SG_ID = "sg-0aabbccddeeff0011"
KEY_NAME = f"dentiscan-v13-key-{DEPLOYMENT_ID}"
EC2_ROLE = f"DentiScanV13EC2Role-{DEPLOYMENT_ID}"
EC2_PROF = f"DentiScanV13EC2Profile-{DEPLOYMENT_ID}"
SCHED_NAME = f"dentiscan-v13-teardown-{DEPLOYMENT_ID}"
SCHED_ROLE = f"DentiScanV13SchedRole-{DEPLOYMENT_ID}"
LAMBDA_FN = f"dentiscan-v13-auto-teardown-{DEPLOYMENT_ID}"
LAMBDA_ROLE = f"DentiScanV13LambdaRole-{DEPLOYMENT_ID}"
LAMBDA_LG = f"/aws/lambda/{LAMBDA_FN}"
APP_LG = f"/dentiscan-v13/{DEPLOYMENT_ID}"
ACCT_ID = "123456789012"
ACCT_SHA256 = hashlib.sha256(ACCT_ID.encode("utf-8")).hexdigest()


class _DynamicPermissionGuard:
    """Simula evaluacion IAM real de AWS: revocar LambdaRole revoca llamadas siguientes."""

    def __init__(self) -> None:
        self.lambda_role_policy_active = True
        self.call_order: list[str] = []

    def require_perm(self, action: str, target: str = "") -> None:
        entry = f"{action}:{target}" if target else action
        self.call_order.append(entry)
        if not self.lambda_role_policy_active:
            raise ClientError(
                {
                    "Error": {
                        "Code": "AccessDeniedException",
                        "Message": f"User: arn:aws:sts::{ACCT_ID}:assumed-role/{LAMBDA_ROLE}/{LAMBDA_FN} is not authorized to perform: {action} after LambdaRole inline policy revocation",
                    }
                },
                action,
            )


class _GuardedSTS:
    def __init__(self, g: _DynamicPermissionGuard) -> None:
        self.g = g

    def get_caller_identity(self):
        return {"Account": ACCT_ID, "UserId": "AIDATEST", "Arn": f"arn:aws:iam::{ACCT_ID}:root"}


class _GuardedEC2:
    def __init__(self, g: _DynamicPermissionGuard) -> None:
        self.g = g
        self.sg_alive = True

    def describe_instances(self, Filters=None, InstanceIds=None):
        self.g.require_perm("ec2:DescribeInstances")
        return {"Reservations": []}

    def describe_volumes(self, Filters=None):
        self.g.require_perm("ec2:DescribeVolumes")
        return {"Volumes": []}

    def describe_snapshots(self, OwnerIds=None, Filters=None):
        self.g.require_perm("ec2:DescribeSnapshots")
        return {"Snapshots": []}

    def describe_addresses(self, Filters=None):
        self.g.require_perm("ec2:DescribeAddresses")
        return {"Addresses": []}

    def describe_security_groups(self, Filters=None):
        self.g.require_perm("ec2:DescribeSecurityGroups")
        return {"SecurityGroups": [{"GroupId": SG_ID}]} if self.sg_alive else {"SecurityGroups": []}

    def delete_security_group(self, GroupId):
        self.g.require_perm("ec2:DeleteSecurityGroup")
        self.sg_alive = False
        return {}

    def delete_key_pair(self, KeyName):
        self.g.require_perm("ec2:DeleteKeyPair")
        return {}


class _GuardedS3:
    def __init__(self, g: _DynamicPermissionGuard) -> None:
        self.g = g

    def head_bucket(self, Bucket):
        self.g.require_perm("s3:ListBucket")
        raise ClientError({"Error": {"Code": "404", "Message": "Not Found"}}, "HeadBucket")


class _GuardedScheduler:
    def __init__(self, g: _DynamicPermissionGuard) -> None:
        self.g = g
        self.exists = True

    def delete_schedule(self, Name):
        self.g.require_perm("scheduler:DeleteSchedule")
        self.exists = False
        return {}


class _GuardedIAM:
    def __init__(self, g: _DynamicPermissionGuard) -> None:
        self.g = g
        self.roles = {
            EC2_ROLE: ["DentiScanV13S3ScopedAccess"],
            SCHED_ROLE: ["InvokeExactTeardownLambda"],
            LAMBDA_ROLE: ["DentiScanV13TeardownExactScope"],
        }

    def remove_role_from_instance_profile(self, InstanceProfileName, RoleName):
        self.g.require_perm("iam:RemoveRoleFromInstanceProfile")
        return {}

    def delete_instance_profile(self, InstanceProfileName):
        self.g.require_perm("iam:DeleteInstanceProfile")
        return {}

    def list_role_policies(self, RoleName):
        self.g.require_perm("iam:ListRolePolicies", RoleName)
        return {"PolicyNames": list(self.roles.get(RoleName, []))}

    def delete_role_policy(self, RoleName, PolicyName):
        self.g.require_perm("iam:DeleteRolePolicy", RoleName)
        if RoleName in self.roles and PolicyName in self.roles[RoleName]:
            self.roles[RoleName].remove(PolicyName)
        if RoleName == LAMBDA_ROLE:
            # Simula la revocacion real de permisos de LambdaRole en AWS IAM!
            self.g.lambda_role_policy_active = False
        return {}

    def delete_role(self, RoleName):
        self.g.require_perm("iam:DeleteRole", RoleName)
        self.roles.pop(RoleName, None)
        return {}


class _GuardedLambda:
    def __init__(self, g: _DynamicPermissionGuard) -> None:
        self.g = g
        self.deleted = False

    def delete_function(self, FunctionName):
        self.g.require_perm("lambda:DeleteFunction", FunctionName)
        self.deleted = True
        return {}


class _GuardedLogs:
    def __init__(self, g: _DynamicPermissionGuard) -> None:
        self.g = g
        self.deleted_groups: list[str] = []

    def delete_log_group(self, logGroupName):
        self.g.require_perm("logs:DeleteLogGroup", logGroupName)
        self.deleted_groups.append(logGroupName)
        return {}


def _build_clients():
    g = _DynamicPermissionGuard()
    clients = {
        "sts": _GuardedSTS(g),
        "ec2": _GuardedEC2(g),
        "s3": _GuardedS3(g),
        "scheduler": _GuardedScheduler(g),
        "iam": _GuardedIAM(g),
        "lambda": _GuardedLambda(g),
        "logs": _GuardedLogs(g),
    }
    return g, clients


def _base_event(separate_admin: bool = True) -> dict[str, object]:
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
        "lambda_function_name": LAMBDA_FN,
        "lambda_role_name": LAMBDA_ROLE,
        "lambda_log_group": LAMBDA_LG,
        "app_log_group": APP_LG,
        "recovery_attempt": 0,
        "max_recovery_attempts": 6,
        "separate_admin_role_cleanup": separate_admin,
    }


def test_v14_no_permission_revocation_before_delete_function_and_log_group():
    g, clients = _build_clients()
    res = teardown_lambda.lambda_handler(_base_event(separate_admin=True), None, clients=clients, sleep_fn=lambda _: None)

    # LambdaFunction y LambdaLogGroup DEBEN eliminarse sin perdida de permisos IAM
    assert clients["lambda"].deleted is True
    assert LAMBDA_LG in clients["logs"].deleted_groups
    assert APP_LG in clients["logs"].deleted_groups
    assert g.lambda_role_policy_active is True, "Lambda no debio revocar su propio rol en vuelo!"

    # LambdaRole separado hacia --profile dentiscan: NO declara AUTO_TEARDOWN_COMPLETED
    assert res["status"] == "AUTO_TEARDOWN_BILLABLE_CLEAN_PENDING_ADMIN_CLEANUP"
    assert res["complete_teardown"] is False
    assert res["billable_residuals"] == []
    assert res["errors"] == []
    assert len(res["pending_admin_cleanup"]) == 1
    assert res["pending_admin_cleanup"][0]["name"] == LAMBDA_ROLE
    assert res["pending_admin_cleanup"][0]["estimated_monthly_cost_usd"] == 0.0
    assert res["admin_verification_cli"], "Debe incluir comandos verificables via --profile dentiscan"


def test_v14_self_role_revocation_detects_permission_loss_never_claims_complete():
    g, clients = _build_clients()
    raised = None
    try:
        teardown_lambda.lambda_handler(_base_event(separate_admin=False), None, clients=clients, sleep_fn=lambda _: None)
    except RuntimeError as exc:
        raised = json.loads(str(exc))

    assert raised is not None, "Perdida de permisos al revocar LambdaRole debio abortar fallo parcial!"
    # Aun intentando borrar LambdaRole al final, LambdaFunction y LambdaLogGroup YA habian sido eliminados primero!
    assert clients["lambda"].deleted is True
    assert LAMBDA_LG in clients["logs"].deleted_groups
    assert g.call_order.index(f"lambda:DeleteFunction:{LAMBDA_FN}") < g.call_order.index(f"iam:DeleteRolePolicy:{LAMBDA_ROLE}")
    assert g.call_order.index(f"logs:DeleteLogGroup:{LAMBDA_LG}") < g.call_order.index(f"iam:DeleteRolePolicy:{LAMBDA_ROLE}")
    assert g.call_order.index(f"iam:DeleteRolePolicy:{LAMBDA_ROLE}") < g.call_order.index(f"iam:DeleteRole:{LAMBDA_ROLE}")

    # Y tras delete_role_policy -> delete_role falla con AccessDeniedException sin mentir AUTO_TEARDOWN_COMPLETED
    assert raised["status"] == "AUTO_TEARDOWN_PARTIAL_FAILURE"
    assert raised["complete_teardown"] is False
    assert raised["permission_loss_detected"] is True
    assert any("AccessDeniedException" in e for e in raised["errors"])
    assert any(item["name"] == LAMBDA_ROLE for item in raised["pending_admin_cleanup"])


def test_v14_setup_auto_teardown_excludes_self_lambda_role_from_delete_policy():
    setup_src = (SCRIPTS_DIR / "setup_auto_teardown.sh").read_text(encoding="utf-8")
    assert '"separate_admin_role_cleanup": True' in setup_src
    # LambdaRole NO debe tener permiso iam:DeleteRole/DeleteRolePolicy sobre l_role para no auto-revocarse
    block_start = setup_src.index("iam_role_arns = [")
    block_end = setup_src.index("statements = [")
    iam_block = setup_src[block_start:block_end]
    assert "l_role" not in iam_block, "LambdaRole no debe autorizarse a borrar su propio rol"


def test_v14_teardown_ec2_demo_verify_only_and_admin_cleanup_simulation():
    fake_aws_tpl = """#!/usr/bin/env bash
set -euo pipefail
STATE_MARKER="${FAKE_ADMIN_STATE:?}"
args=()
for a in "$@"; do
  [ "$a" = "--no-cli-pager" ] && continue
  args+=("$a")
done
svc="${args[0]:-}"
op="${args[1]:-}"
case "${svc}:${op}" in
  "sts:get-caller-identity")
    echo "111122223333"; exit 0 ;;
  "ec2:describe-instances"|"ec2:describe-volumes"|"ec2:describe-snapshots"|"ec2:describe-addresses"|"ec2:describe-security-groups"|"ec2:describe-key-pairs")
    echo ""; exit 0 ;;
  "ec2:delete-key-pair")
    exit 0 ;;
  "s3api:head-bucket")
    echo "An error occurred (404): Not Found" >&2; exit 255 ;;
  "scheduler:get-schedule"|"lambda:get-function"|"iam:get-instance-profile")
    echo "ResourceNotFoundException" >&2; exit 255 ;;
  "scheduler:delete-schedule"|"lambda:delete-function"|"iam:remove-role-from-instance-profile"|"iam:delete-instance-profile"|"logs:delete-log-group")
    exit 0 ;;
  "logs:describe-log-groups")
    echo ""; exit 0 ;;
  "iam:get-role")
    if [[ " $* " == *"DentiScanV13LambdaRole"* ]] && [ -f "${STATE_MARKER}" ]; then
      echo '{"Role":{"RoleName":"DentiScanV13LambdaRole-dsv14-sim"}}'; exit 0
    fi
    echo "NoSuchEntity" >&2; exit 255 ;;
  "iam:list-role-policies")
    if [[ " $* " == *"DentiScanV13LambdaRole"* ]] && [ -f "${STATE_MARKER}" ]; then
      echo "DentiScanV13TeardownExactScope"; exit 0
    fi
    echo ""; exit 0 ;;
  "iam:delete-role-policy"|"iam:delete-role")
    if [[ " $* " == *"DentiScanV13LambdaRole"* ]]; then
      rm -f "${STATE_MARKER}"
    fi
    exit 0 ;;
esac
exit 0
"""
    with tempfile.TemporaryDirectory(prefix="dsv14_admin_verify_") as td:
        tmp = Path(td)
        fake_aws = tmp / "aws"
        fake_aws.write_text(fake_aws_tpl, encoding="utf-8", newline="\n")
        fake_aws.chmod(fake_aws.stat().st_mode | stat.S_IEXEC)
        marker = tmp / "lambda_role_still_exists"
        marker.write_text("alive", encoding="utf-8")

        env = dict(
            os.environ,
            AWS_BIN=str(fake_aws),
            PYTHON_BIN=sys.executable,
            AUTHORIZED_AWS_ACCOUNT_SHA256=hashlib.sha256(b"111122223333").hexdigest(),
            FAKE_ADMIN_STATE=str(marker),
            CONFIRM_AWS_TEARDOWN="YES_DELETE_DENTISCAN_DEMO_ONLY",
        )

        if os.name == "nt":
            bash_bin = next(
                (
                    c
                    for c in (
                        os.environ.get("GIT_BASH_BIN", ""),
                        r"C:\Program Files\Git\bin\bash.exe",
                        r"C:\Program Files\Git\usr\bin\bash.exe",
                        r"C:\Program Files (x86)\Git\bin\bash.exe",
                    )
                    if c and Path(c).is_file()
                ),
                shutil.which("bash") or "bash",
            )
            if Path(bash_bin).is_file():
                git_usr_bin = str(Path(bash_bin).parent.parent / "usr" / "bin")
                git_bin = str(Path(bash_bin).parent.parent / "bin")
                env["PATH"] = os.pathsep.join([p for p in (git_usr_bin, git_bin, env.get("PATH", "")) if p])
        else:
            bash_bin = shutil.which("bash") or "bash"

        # 1) --verify-only con LambdaRole residual pendiente -> DEBE fallar (rc=4) e informar costo USD 0.00!
        p1 = subprocess.run(
            [bash_bin, str(SCRIPTS_DIR / "teardown_ec2_demo.sh"), "--deployment-id", "dsv14-sim", "--verify-only"],
            env=env,
            capture_output=True,
            text=True,
            cwd=str(REPO_ROOT),
        )
        out1 = p1.stdout + p1.stderr
        assert p1.returncode == 4, f"verify-only con LambdaRole pendiente debio retornar rc=4: {out1}"
        assert "TEARDOWN_INCOMPLETO" in out1 and "iam_role(DentiScanV13LambdaRole-dsv14-sim,costo=USD_0.00)" in out1
        assert "TEARDOWN_VERIFICADO_COMPLETO" not in out1

        # 2) Teardown administrativo final con --deployment-id -> limpia LambdaRole y verifica 0 residuos!
        p2 = subprocess.run(
            [bash_bin, str(SCRIPTS_DIR / "teardown_ec2_demo.sh"), "--deployment-id", "dsv14-sim"],
            env=env,
            capture_output=True,
            text=True,
            cwd=str(REPO_ROOT),
        )
        out2 = p2.stdout + p2.stderr
        assert p2.returncode == 0, f"Teardown administrativo debio completar con exito: {out2}"
        assert "TEARDOWN_VERIFICADO_COMPLETO" in out2
        assert not marker.exists()

        # 3) --verify-only posterior -> 0 residuos totales!
        p3 = subprocess.run(
            [bash_bin, str(SCRIPTS_DIR / "teardown_ec2_demo.sh"), "--deployment-id", "dsv14-sim", "--verify-only"],
            env=env,
            capture_output=True,
            text=True,
            cwd=str(REPO_ROOT),
        )
        assert p3.returncode == 0 and "TEARDOWN_VERIFICADO_COMPLETO" in p3.stdout


if __name__ == "__main__":
    tests = [
        test_v14_no_permission_revocation_before_delete_function_and_log_group,
        test_v14_self_role_revocation_detects_permission_loss_never_claims_complete,
        test_v14_setup_auto_teardown_excludes_self_lambda_role_from_delete_policy,
        test_v14_teardown_ec2_demo_verify_only_and_admin_cleanup_simulation,
    ]
    for fn in tests:
        fn()
        print(f"PASSED: {fn.__name__}")
    print(f"ALL_{len(tests)}_V14_AWS_TEARDOWN_FINAL_TESTS_PASSED")
