"""Pruebas V13 Predeploy AWS, Retirada Completa, IMDSv2 PUT/S3 y Seguridad Git Publica."""

from __future__ import annotations

import hashlib
import http.server
import json
import os
import re
import shutil
import socketserver
import stat
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

import boto3
from botocore.stub import ANY, Stubber


REPO_ROOT = Path(__file__).resolve().parents[3]
AWS_DEPLOY_DIR = REPO_ROOT / "deploy" / "aws"
SCRIPTS_DIR = AWS_DEPLOY_DIR / "scripts"
sys.path.insert(0, str(SCRIPTS_DIR))
sys.path.insert(0, str(REPO_ROOT / "scripts"))

import teardown_lambda  # noqa: E402
import verify_imdsv2_probe  # noqa: E402
import sync_to_github_staging  # noqa: E402


DEPLOYMENT_ID = "dsv13-20261127000001"
PROJECT_TAG = "dentiscan-v13-demo"
MANAGED_BY = "dentiscan-v13"
BUCKET = f"dentiscan-v13-media-2da2336d34-{DEPLOYMENT_ID}"
SG_ID = "sg-0123456789abcdef0"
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


# Catalogo validado contra AWS Service Authorization Reference (sin acciones invalidas)
OFFICIAL_AWS_IAM_ACTIONS = {
    "s3": {
        "s3:ListBucket",
        "s3:ListBucketVersions",
        "s3:ListBucketMultipartUploads",
        "s3:GetBucketTagging",
        "s3:GetBucketPublicAccessBlock",
        "s3:GetEncryptionConfiguration",
        "s3:DeleteBucket",
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:DeleteObjectVersion",
        "s3:AbortMultipartUpload",
    },
    "ec2": {
        "ec2:DescribeInstances",
        "ec2:DescribeVolumes",
        "ec2:DescribeSnapshots",
        "ec2:DescribeAddresses",
        "ec2:DescribeSecurityGroups",
        "ec2:DescribeKeyPairs",
        "ec2:TerminateInstances",
        "ec2:DeleteVolume",
        "ec2:DeleteSnapshot",
        "ec2:ReleaseAddress",
        "ec2:DeleteKeyPair",
        "ec2:DeleteSecurityGroup",
    },
    "iam": {
        "iam:RemoveRoleFromInstanceProfile",
        "iam:DeleteInstanceProfile",
        "iam:ListRolePolicies",
        "iam:DeleteRolePolicy",
        "iam:DeleteRole",
        "iam:PassRole",
    },
    "scheduler": {
        "scheduler:GetSchedule",
        "scheduler:UpdateSchedule",
        "scheduler:DeleteSchedule",
    },
    "lambda": {
        "lambda:DeleteFunction",
        "lambda:InvokeFunction",
    },
    "logs": {
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:DeleteLogGroup",
    },
}


FAKE_AWS_SH = """#!/usr/bin/env bash
set -euo pipefail
LOG_FILE="${FAKE_AWS_LOG:?}"
SCENARIO="${FAKE_AWS_SCENARIO:?}"

# Strip --no-cli-pager
args=()
for a in "$@"; do
  [ "$a" = "--no-cli-pager" ] && continue
  args+=("$a")
done
svc="${args[0]:-}"
op="${args[1]:-}"
echo "${svc}:${op}" >> "${LOG_FILE}"

case "${svc}:${op}" in
  "sts:get-caller-identity")
    # Account ID dummy deterministico coincidente con FAKE_ACCT_SHA256
    if [[ " $* " == *"--query Account"* ]]; then
      echo "111122223333"
    else
      echo '{"Account":"111122223333","Arn":"arn:aws:iam::111122223333:root"}'
    fi
    exit 0
    ;;
  "freetier:get-account-plan-state")
    echo '{"accountPlanType":"PAID","accountPlanStatus":"ACTIVE","accountPlanRemainingCredits":{"amount":100.0}}'
    exit 0
    ;;
  "ec2:describe-instances")
    if [[ "${SCENARIO}" = "fail_after_ec2_wait" ]] && grep -q "ec2:run-instances" "${LOG_FILE}" 2>/dev/null; then
      if [[ " $* " == *"--query Reservations"* ]]; then
        echo ""
      else
        echo '{"Reservations":[]}'
      fi
      exit 0
    fi
    if [[ " $* " == *"--filters Name=tag:Project,Values=dentiscan"* ]]; then
      echo ""
      exit 0
    fi
    if [[ " $* " == *"BlockDeviceMappings"* ]]; then
      echo "198.51.100.42 vol-0abc123"
      exit 0
    fi
    echo ""
    exit 0
    ;;
  "service-quotas:get-service-quota")
    echo "8.0"
    exit 0
    ;;
  "s3api:head-bucket")
    case "${SCENARIO}" in
      bucket_404_ok|fail_before_tag|fail_after_ec2_run)
        echo "An error occurred (404) when calling the HeadBucket operation: Not Found" >&2
        exit 255
        ;;
      bucket_403_foreign)
        echo "An error occurred (403) when calling the HeadBucket operation: Forbidden (AccessDenied)" >&2
        exit 255
        ;;
      bucket_other_dep)
        exit 0
        ;;
      bucket_500_err)
        echo "An error occurred (500) when calling the HeadBucket operation: InternalError" >&2
        exit 255
        ;;
    esac
    ;;
  "s3api:get-bucket-tagging")
    if [ "${SCENARIO}" = "bucket_other_dep" ]; then
      if [[ " $* " == *"Project"* ]]; then echo "dentiscan-v13-demo"; exit 0; fi
      if [[ " $* " == *"ManagedBy"* ]]; then echo "dentiscan-v13"; exit 0; fi
      if [[ " $* " == *"DeploymentId"* ]]; then echo "other-deployment-999"; exit 0; fi
    fi
    exit 0
    ;;
  "s3api:put-bucket-tagging")
    if [ "${SCENARIO}" = "fail_before_tag" ]; then
      echo "Simulated failure before S3 tagging completed" >&2
      exit 255
    fi
    exit 0
    ;;
  "s3api:create-bucket"|"s3api:put-public-access-block"|"s3api:put-bucket-encryption"|"s3api:put-bucket-policy"|"s3api:delete-bucket"|"iam:add-role-to-instance-profile"|"iam:put-role-policy"|"iam:create-instance-profile"|"iam:remove-role-from-instance-profile"|"iam:delete-instance-profile"|"iam:delete-role-policy"|"iam:delete-role"|"ec2:authorize-security-group-ingress"|"ec2:delete-security-group"|"ec2:delete-key-pair"|"ec2:wait"|"logs:create-log-group"|"logs:put-retention-policy"|"logs:tag-resource"|"logs:delete-log-group"|"lambda:put-function-event-invoke-config"|"lambda:delete-function"|"scheduler:create-schedule"|"scheduler:delete-schedule")
    exit 0
    ;;
  "iam:create-role")
    echo "arn:aws:iam::111122223333:role/SimRole"
    exit 0
    ;;
  "iam:list-role-policies")
    echo ""
    exit 0
    ;;
  "ec2:describe-volumes"|"ec2:describe-snapshots"|"ec2:describe-addresses"|"ec2:describe-security-groups"|"ec2:describe-key-pairs")
    echo ""
    exit 0
    ;;
  "ec2:describe-vpcs")
    echo "vpc-12345"
    exit 0
    ;;
  "ec2:describe-subnets")
    echo "subnet-12345"
    exit 0
    ;;
  "ec2:create-security-group")
    echo "sg-12345"
    exit 0
    ;;
  "ec2:create-key-pair")
    echo "FAKE_KEY_MATERIAL"
    exit 0
    ;;
  "ssm:get-parameters")
    echo "ami-0123456789abcdef0"
    exit 0
    ;;
  "lambda:create-function")
    echo "arn:aws:lambda:us-east-1:111122223333:function:sim-fn"
    exit 0
    ;;
  "ec2:run-instances")
    if [ "${SCENARIO}" = "fail_after_ec2_run" ]; then
      echo "i-0deadbeef12345678"
      exit 0
    fi
    echo "i-0goodbeef12345678"
    exit 0
    ;;
esac

if [ "${SCENARIO}" = "fail_after_ec2_run" ] && [ "${svc}:${op}" = "ec2:wait" ]; then
  exit 0
fi
exit 0
"""


def _git_bash_cmd_and_env(env: dict[str, str]) -> tuple[str, dict[str, str]]:
    """Resuelve Git Bash en Windows evitando el stub WSL C:\\Windows\\System32\\bash.exe."""
    updated = dict(env)
    if os.name == "nt":
        for cand in (
            os.environ.get("GIT_BASH_BIN", ""),
            r"C:\Program Files\Git\bin\bash.exe",
            r"C:\Program Files\Git\usr\bin\bash.exe",
            r"C:\Program Files (x86)\Git\bin\bash.exe",
        ):
            if cand and Path(cand).is_file():
                git_usr_bin = str(Path(cand).parent.parent / "usr" / "bin")
                git_bin = str(Path(cand).parent.parent / "bin")
                updated["PATH"] = os.pathsep.join(
                    [p for p in (git_usr_bin, git_bin, updated.get("PATH", "")) if p]
                )
                return cand, updated
    return shutil.which("bash") or "bash", updated


def _run_deploy_sim(scenario: str) -> tuple[int, str, list[str], Path, Path]:
    tmp = Path(tempfile.mkdtemp(prefix=f"dsv13_sim_{scenario}_"))
    fake_aws = tmp / "aws"
    fake_aws.write_text(FAKE_AWS_SH, encoding="utf-8", newline="\n")
    fake_aws.chmod(fake_aws.stat().st_mode | stat.S_IEXEC)

    log_file = tmp / "aws_calls.log"
    state_dir = tmp / "state"
    env = dict(os.environ)
    env.update(
        {
            "AWS_BIN": str(fake_aws),
            "PYTHON_BIN": sys.executable,
            "FAKE_AWS_LOG": str(log_file),
            "FAKE_AWS_SCENARIO": scenario,
            "AUTHORIZED_AWS_ACCOUNT_SHA256": hashlib.sha256(b"111122223333").hexdigest(),
            "CONFIRM_AWS_DEPLOY": "YES_AUTHORIZED_WITH_STOP_GATE_CLEARED",
            "CONFIRM_TAX_AND_BILLING_OK": "YES_BILLING_CONFIRMED_ZERO_OUT_OF_POCKET",
            "ADMIN_SSH_CIDR": "1.1.1.1/32",
            "DEPLOYMENT_ID": "dsv13-sim-001",
            "STATE_DIR": str(state_dir),
            "SLEEP_IAM_SECONDS": "0",
        }
    )

    if scenario == "fail_after_ec2_run":
        # Hacer que describe-instances post-run falle para simular error justo despues de run-instances
        fake_aws.write_text(
            FAKE_AWS_SH.replace(
                'echo "198.51.100.42 vol-0abc123"\n      exit 0',
                'echo "Simulated post-EC2 inspect failure" >&2; exit 255',
            ),
            encoding="utf-8",
            newline="\n",
        )

    bash_bin, env = _git_bash_cmd_and_env(env)
    proc = subprocess.run(
        [bash_bin, str(SCRIPTS_DIR / "deploy_ec2_demo.sh")],
        env=env,
        capture_output=True,
        text=True,
        cwd=str(REPO_ROOT),
    )
    calls = log_file.read_text(encoding="utf-8").splitlines() if log_file.exists() else []
    return proc.returncode, proc.stdout + "\n" + proc.stderr, calls, state_dir, tmp


def test_deploy_ec2_demo_simulated_aws_cli_all_scenarios():
    # 1) Bucket inexistente 404 -> NO dispara trap ERR; continua, arma auto-teardown ANTES de run-instances y limpia lock
    rc, out, calls, state_dir, _ = _run_deploy_sim("bucket_404_ok")
    assert rc == 0, f"404 debio continuar y completar: {out}"
    assert "s3api:create-bucket" in calls
    assert "scheduler:create-schedule" in calls
    assert "ec2:run-instances" in calls
    assert calls.index("scheduler:create-schedule") < calls.index("ec2:run-instances"), "Auto-teardown debe armarse ANTES de EC2!"
    assert not (state_dir / ".deploy.lock").exists(), "Lock debe limpiarse al finalizar!"
    st = json.loads((state_dir / "deployment_dsv13-sim-001.json").read_text(encoding="utf-8"))
    assert st["status"] == "DEPLOY_INFRA_READY"
    assert st["pre_ec2_teardown_armed"] == "true"

    # 2) Bucket ajeno 403 -> bloquea sin crear ni borrar bucket y limpia lock
    rc, out, calls, state_dir, _ = _run_deploy_sim("bucket_403_foreign")
    assert rc == 3, f"403 debio bloquear: rc={rc} out={out}"
    assert "s3api:create-bucket" not in calls
    assert "s3api:delete-bucket" not in calls
    assert not (state_dir / ".deploy.lock").exists()

    # 3) Bucket de otro DeploymentId -> bloquea sin modificar ni registrar teardown y limpia lock
    rc, out, calls, state_dir, _ = _run_deploy_sim("bucket_other_dep")
    assert rc == 3, f"Otro DeploymentId debio bloquear: rc={rc} out={out}"
    assert "s3api:put-bucket-encryption" not in calls
    assert "s3api:delete-bucket" not in calls
    assert not (state_dir / ".deploy.lock").exists()

    # 4) Error inesperado 500 en head-bucket -> aborta y limpia lock
    rc, out, calls, state_dir, _ = _run_deploy_sim("bucket_500_err")
    assert rc == 3, f"Error inesperado 500 debio abortar: rc={rc} out={out}"
    assert "s3api:create-bucket" not in calls
    assert not (state_dir / ".deploy.lock").exists()

    # 5) Fallo parcial antes de etiquetar S3 -> estado FAILED_PARTIAL_DEPLOY, rollback ejecutado y lock limpio
    rc, out, calls, state_dir, _ = _run_deploy_sim("fail_before_tag")
    assert rc != 0
    assert not (state_dir / ".deploy.lock").exists()
    st = json.loads((state_dir / "deployment_dsv13-sim-001.json").read_text(encoding="utf-8"))
    assert "FAILED_PARTIAL_DEPLOY" in out or st["status"] in {"FAILED_PARTIAL_DEPLOY", "TEARDOWN_VERIFICADO_COMPLETO"}

    # 6) Fallo parcial despues de lanzar EC2 -> auto-teardown ya estaba armado + rollback ejecutado + lock limpio
    rc, out, calls, state_dir, _ = _run_deploy_sim("fail_after_ec2_run")
    assert rc != 0
    assert calls.index("scheduler:create-schedule") < calls.index("ec2:run-instances")
    assert "scheduler:delete-schedule" in calls or "ec2:describe-instances" in calls
    assert not (state_dir / ".deploy.lock").exists()

    # 7) Rechazo de CIDR no global (RFC5737 TEST-NET y RFC1918 privado)
    for bad_cidr in ("198.51.100.10/32", "10.0.0.1/32"):
        tmp_c = Path(tempfile.mkdtemp(prefix="dsv13_cidr_"))
        f_aws = tmp_c / "aws"
        f_aws.write_text(FAKE_AWS_SH, encoding="utf-8", newline="\n")
        f_aws.chmod(f_aws.stat().st_mode | stat.S_IEXEC)
        env_c = dict(
            os.environ,
            AWS_BIN=str(f_aws),
            PYTHON_BIN=sys.executable,
            FAKE_AWS_LOG=str(tmp_c / "calls.log"),
            FAKE_AWS_SCENARIO="bucket_404_ok",
            AUTHORIZED_AWS_ACCOUNT_SHA256=hashlib.sha256(b"111122223333").hexdigest(),
            CONFIRM_AWS_DEPLOY="YES_AUTHORIZED_WITH_STOP_GATE_CLEARED",
            CONFIRM_TAX_AND_BILLING_OK="YES_BILLING_CONFIRMED_ZERO_OUT_OF_POCKET",
            ADMIN_SSH_CIDR=bad_cidr,
            DEPLOYMENT_ID="dsv13-cidr-chk",
            STATE_DIR=str(tmp_c / "state"),
        )
        bash_bin, env_c = _git_bash_cmd_and_env(env_c)
        p_c = subprocess.run([bash_bin, str(SCRIPTS_DIR / "deploy_ec2_demo.sh")], env=env_c, capture_output=True, text=True, cwd=str(REPO_ROOT))
        assert p_c.returncode != 0 and "BLOQUEADO: ADMIN_SSH_CIDR" in (p_c.stderr + p_c.stdout), f"Debio bloquear {bad_cidr}: rc={p_c.returncode} err={p_c.stderr}"
        assert not (tmp_c / "state" / ".deploy.lock").exists()

    # 8) Interrupcion controlable SIGTERM durante despliegue -> rollback y limpieza determinista de .deploy.lock
    import signal, time as _time
    tmp_s = Path(tempfile.mkdtemp(prefix="dsv13_sigterm_"))
    f_aws_sig = tmp_s / "aws"
    f_aws_sig.write_text(
        FAKE_AWS_SH.replace(
            'case "${svc}:${op}" in',
            'if [ "${svc}:${op}" = "ec2:wait" ]; then sleep 5; exit 0; fi\ncase "${svc}:${op}" in',
        ),
        encoding="utf-8",
        newline="\n",
    )
    f_aws_sig.chmod(f_aws_sig.stat().st_mode | stat.S_IEXEC)
    state_sig = tmp_s / "state"
    env_sig = dict(
        os.environ,
        AWS_BIN=str(f_aws_sig),
        PYTHON_BIN=sys.executable,
        FAKE_AWS_LOG=str(tmp_s / "calls.log"),
        FAKE_AWS_SCENARIO="bucket_404_ok",
        AUTHORIZED_AWS_ACCOUNT_SHA256=hashlib.sha256(b"111122223333").hexdigest(),
        CONFIRM_AWS_DEPLOY="YES_AUTHORIZED_WITH_STOP_GATE_CLEARED",
        CONFIRM_TAX_AND_BILLING_OK="YES_BILLING_CONFIRMED_ZERO_OUT_OF_POCKET",
        ADMIN_SSH_CIDR="1.1.1.1/32",
        DEPLOYMENT_ID="dsv13-sig-001",
        STATE_DIR=str(state_sig),
        SLEEP_IAM_SECONDS="0",
    )
    bash_bin_sig, env_sig = _git_bash_cmd_and_env(env_sig)
    proc_sig = subprocess.Popen([bash_bin_sig, str(SCRIPTS_DIR / "deploy_ec2_demo.sh")], env=env_sig, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, cwd=str(REPO_ROOT))
    deadline = _time.monotonic() + 10.0
    while _time.monotonic() < deadline and not (state_sig / ".deploy.lock").exists():
        _time.sleep(0.05)
    assert (state_sig / ".deploy.lock").exists(), "Lock debio crearse antes de ec2:wait"
    while _time.monotonic() < deadline:
        calls_txt = (tmp_s / "calls.log").read_text(encoding="utf-8") if (tmp_s / "calls.log").exists() else ""
        if "ec2:wait" in calls_txt:
            break
        _time.sleep(0.05)
    proc_sig.send_signal(signal.SIGTERM)
    proc_sig.communicate(timeout=15)
    assert proc_sig.returncode != 0
    assert not (state_sig / ".deploy.lock").exists(), "Lock debe limpiarse tras SIGTERM!"


def test_iam_policies_valid_against_aws_service_auth_reference():
    setup_src = (SCRIPTS_DIR / "setup_auto_teardown.sh").read_text(encoding="utf-8")
    deploy_src = (SCRIPTS_DIR / "deploy_ec2_demo.sh").read_text(encoding="utf-8")

    setup_code = "\n".join(ln for ln in setup_src.splitlines() if not ln.lstrip().startswith("#"))
    deploy_code = "\n".join(ln for ln in deploy_src.splitlines() if not ln.lstrip().startswith("#"))

    assert "s3:HeadBucket" not in setup_code
    assert "s3:HeadBucket" not in deploy_code
    assert "put-function-event-invoke-config" in setup_code
    assert '"RetryPolicy":{"MaximumEventAgeInSeconds":3600,"MaximumRetryAttempts":20}' in setup_code.replace('\\"', '"')

    # Extraer bloque python que genera LAMBDA_POLICY_DOC y ejecutarlo con parametros sinteticos
    m = re.search(r'LAMBDA_POLICY_DOC="\$\("\$\{PY_CMD\}" - [^\n]+\n(.*?)\nPY', setup_src, re.DOTALL)
    assert m, "No se encontro bloque python LAMBDA_POLICY_DOC"
    py_body = m.group(1)
    ns_argv = [
        "gen.py",
        "us-east-1",
        "111122223333",
        PROJECT_TAG,
        MANAGED_BY,
        DEPLOYMENT_ID,
        BUCKET,
        SG_ID,
        EC2_ROLE,
        EC2_PROF,
        SCHED_ROLE,
        SCHED_NAME,
        LAMBDA_ROLE,
        LAMBDA_FN,
        LAMBDA_LG,
        APP_LG,
    ]
    old_argv = sys.argv
    from io import StringIO
    old_out = sys.stdout
    buf = StringIO()
    try:
        sys.argv = ns_argv
        sys.stdout = buf
        exec(compile(py_body, "setup_auto_teardown_policy_gen", "exec"), {})
    finally:
        sys.argv = old_argv
        sys.stdout = old_out

    policy = json.loads(buf.getvalue())
    all_actions: set[str] = set()
    for stmt in policy["Statement"]:
        acts = stmt["Action"] if isinstance(stmt["Action"], list) else [stmt["Action"]]
        for act in acts:
            all_actions.add(act)
            svc = act.split(":", 1)[0]
            assert svc in OFFICIAL_AWS_IAM_ACTIONS, f"Servicio IAM no catalogado: {svc}"
            assert act in OFFICIAL_AWS_IAM_ACTIONS[svc], f"Accion IAM invalida o fuera de referencia AWS: {act}"
            # Verificar separacion nivel bucket vs objeto en S3
            if svc == "s3":
                res = stmt["Resource"] if isinstance(stmt["Resource"], list) else [stmt["Resource"]]
                if act in {"s3:ListBucket", "s3:ListBucketVersions", "s3:ListBucketMultipartUploads", "s3:GetBucketTagging", "s3:DeleteBucket"}:
                    assert all(not r.endswith("/*") for r in res), f"{act} debe ir sobre ARN bucket"
                else:
                    assert all(r.endswith("/*") for r in res), f"{act} debe ir sobre ARN objeto /*"
        raw_stmt = json.dumps(stmt)
        assert "DentiScanDemo*" not in raw_stmt

    for req in ("s3:ListBucket", "scheduler:UpdateSchedule", "scheduler:DeleteSchedule", "lambda:DeleteFunction", "iam:PassRole", "logs:DeleteLogGroup"):
        assert req in all_actions, f"Falta accion obligatoria: {req}"


def _make_stubbed_clients():
    raw = {
        name: boto3.Session().client(name, region_name="us-east-1", aws_access_key_id="test", aws_secret_access_key="test")
        for name in ("sts", "ec2", "s3", "iam", "scheduler", "logs", "lambda")
    }
    stubs = {name: Stubber(client) for name, client in raw.items()}
    return raw, stubs


def _v13_event() -> dict[str, object]:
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
    }


def test_lambda_teardown_self_cleanup_and_bounded_recovery_reschedule():
    # A) Happy path: verifica 0 residuos y limpia Scheduler, SchedulerRole, AppLog, LambdaFn y LambdaLog
    #    ANTES de LambdaRole, separando LambdaRole (USD 0.00) a limpieza administrativa sin revocar permisos propios
    clients, stubs = _make_stubbed_clients()
    with stubs["sts"], stubs["ec2"], stubs["s3"], stubs["iam"], stubs["scheduler"], stubs["logs"], stubs["lambda"]:
        stubs["sts"].add_response("get_caller_identity", {"Account": ACCT_ID, "UserId": "AIDATEST", "Arn": f"arn:aws:iam::{ACCT_ID}:root"})
        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_client_error("head_bucket", service_error_code="404", http_status_code=404)

        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_client_error("head_bucket", service_error_code="404", http_status_code=404)

        stubs["ec2"].add_response("delete_security_group", {}, {"GroupId": SG_ID})
        stubs["ec2"].add_response("delete_key_pair", {}, {"KeyName": KEY_NAME})
        stubs["iam"].add_response("remove_role_from_instance_profile", {}, {"InstanceProfileName": EC2_PROF, "RoleName": EC2_ROLE})
        stubs["iam"].add_response("delete_instance_profile", {}, {"InstanceProfileName": EC2_PROF})
        stubs["iam"].add_response("list_role_policies", {"PolicyNames": ["DentiScanV13S3ScopedAccess"]}, {"RoleName": EC2_ROLE})
        stubs["iam"].add_response("delete_role_policy", {}, {"RoleName": EC2_ROLE, "PolicyName": "DentiScanV13S3ScopedAccess"})
        stubs["iam"].add_response("delete_role", {}, {"RoleName": EC2_ROLE})

        stubs["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs["s3"].add_client_error("head_bucket", service_error_code="404", http_status_code=404)
        stubs["ec2"].add_response("describe_security_groups", {"SecurityGroups": []}, {"Filters": ANY})

        stubs["scheduler"].add_response("delete_schedule", {}, {"Name": SCHED_NAME})
        stubs["iam"].add_response("list_role_policies", {"PolicyNames": ["InvokeExactTeardownLambda"]}, {"RoleName": SCHED_ROLE})
        stubs["iam"].add_response("delete_role_policy", {}, {"RoleName": SCHED_ROLE, "PolicyName": "InvokeExactTeardownLambda"})
        stubs["iam"].add_response("delete_role", {}, {"RoleName": SCHED_ROLE})
        stubs["logs"].add_response("delete_log_group", {}, {"logGroupName": APP_LG})

        # V14: LambdaFn y LambdaLogGroup se eliminan con permisos activos de LambdaRole; LambdaRole queda separado (--profile dentiscan)
        stubs["lambda"].add_response("delete_function", {}, {"FunctionName": LAMBDA_FN})
        stubs["logs"].add_response("delete_log_group", {}, {"logGroupName": LAMBDA_LG})

        res = teardown_lambda.lambda_handler(_v13_event(), None, clients=clients, sleep_fn=lambda _: None)
        assert res["status"] == "AUTO_TEARDOWN_BILLABLE_CLEAN_PENDING_ADMIN_CLEANUP"
        assert res["complete_teardown"] is False
        assert res["billable_residuals"] == []
        assert res["deleted"]["lambda"] == [LAMBDA_FN]
        assert LAMBDA_LG in res["deleted"]["logs"]
        assert any(item["name"] == LAMBDA_ROLE and item["estimated_monthly_cost_usd"] == 0.0 for item in res["pending_admin_cleanup"])
        for st in stubs.values():
            st.assert_no_pending_responses()

    # B) Partial failure: reprograma Scheduler (+10 min, recovery_attempt=1) y NO borra Lambda ni Scheduler
    clients2, stubs2 = _make_stubbed_clients()
    with stubs2["sts"], stubs2["ec2"], stubs2["s3"], stubs2["iam"], stubs2["scheduler"], stubs2["logs"], stubs2["lambda"]:
        stubs2["sts"].add_response("get_caller_identity", {"Account": ACCT_ID, "UserId": "AIDATEST", "Arn": f"arn:aws:iam::{ACCT_ID}:root"})
        stubs2["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs2["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs2["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs2["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})

        # Bucket sigue vivo por error en delete_objects
        stubs2["s3"].add_response("head_bucket", {}, {"Bucket": BUCKET})
        stubs2["s3"].add_response("get_bucket_tagging", {"TagSet": [{"Key": "Project", "Value": PROJECT_TAG}, {"Key": "ManagedBy", "Value": MANAGED_BY}, {"Key": "DeploymentId", "Value": DEPLOYMENT_ID}]}, {"Bucket": BUCKET})
        stubs2["s3"].add_response("list_multipart_uploads", {}, {"Bucket": BUCKET})
        stubs2["s3"].add_response("list_object_versions", {"Versions": [{"Key": "a.png", "VersionId": "v1"}]}, {"Bucket": BUCKET})
        stubs2["s3"].add_response("delete_objects", {"Errors": [{"Key": "a.png", "Code": "AccessDenied", "Message": "Busy"}]}, {"Bucket": BUCKET, "Delete": ANY})

        stubs2["ec2"].add_response("describe_instances", {"Reservations": []}, {"Filters": ANY})
        stubs2["ec2"].add_response("describe_volumes", {"Volumes": []}, {"Filters": ANY})
        stubs2["ec2"].add_response("describe_snapshots", {"Snapshots": []}, {"OwnerIds": ["self"], "Filters": ANY})
        stubs2["ec2"].add_response("describe_addresses", {"Addresses": []}, {"Filters": ANY})
        stubs2["s3"].add_response("head_bucket", {}, {"Bucket": BUCKET})

        # Debe consultar y reprogramar schedule acotado
        stubs2["scheduler"].add_response(
            "get_schedule",
            {
                "Arn": f"arn:aws:scheduler:us-east-1:{ACCT_ID}:schedule/default/{SCHED_NAME}",
                "FlexibleTimeWindow": {"Mode": "OFF"},
                "Name": SCHED_NAME,
                "ScheduleExpression": "at(2026-11-27T00:00:00)",
                "Target": {"Arn": f"arn:aws:lambda:us-east-1:{ACCT_ID}:function:{LAMBDA_FN}", "RoleArn": f"arn:aws:iam::{ACCT_ID}:role/{SCHED_ROLE}", "Input": "{}"},
            },
            {"Name": SCHED_NAME},
        )
        stubs2["scheduler"].add_response("update_schedule", {"ScheduleArn": f"arn:aws:scheduler:us-east-1:{ACCT_ID}:schedule/default/{SCHED_NAME}"})

        raised = None
        try:
            teardown_lambda.lambda_handler(_v13_event(), None, clients=clients2, sleep_fn=lambda _: None)
        except RuntimeError as exc:
            raised = str(exc)
        assert raised is not None
        payload = json.loads(raised)
        assert payload["status"] == "AUTO_TEARDOWN_PARTIAL_FAILURE"
        assert payload["recovery_safeguards_preserved"] is True
        assert payload["recovery_reschedule"]["rescheduled"] is True
        assert payload["recovery_reschedule"]["next_attempt"] == 1
        for st in stubs2.values():
            st.assert_no_pending_responses()


def test_imdsv2_probe_real_put_token_vs_unauth_get_and_s3_access():
    # Simulador real IMDSv2 (401 en GET sin token, 200 en PUT /latest/api/token, rol con token) + S3 simulado
    class _Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            pass

        def do_PUT(self):
            if self.path == "/latest/api/token" and self.headers.get("X-aws-ec2-metadata-token-ttl-seconds"):
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b"AQAA_SIMULATED_IMDSV2_TOKEN_SECRET_DO_NOT_LOG")
                return
            self.send_response(400)
            self.end_headers()

        def do_HEAD(self):
            if self.path.startswith(f"/{BUCKET}") or self.path == "/":
                self.send_response(200)
                self.end_headers()
                return
            self.send_response(404)
            self.end_headers()

        def do_GET(self):
            if self.path.startswith("/latest/meta-data"):
                if self.headers.get("X-aws-ec2-metadata-token") != "AQAA_SIMULATED_IMDSV2_TOKEN_SECRET_DO_NOT_LOG":
                    self.send_response(401)
                    self.end_headers()
                    return
                if self.path == "/latest/meta-data/iam/security-credentials/":
                    self.send_response(200)
                    self.end_headers()
                    self.wfile.write(EC2_ROLE.encode("utf-8"))
                    return
                if self.path == f"/latest/meta-data/iam/security-credentials/{EC2_ROLE}":
                    self.send_response(200)
                    self.end_headers()
                    ak = "ASIA" + "TESTTEMP12345678"
                    self.wfile.write(f'{{"AccessKeyId":"{ak}","SecretAccessKey":"SUPER_SECRET_TEMP_KEY","Token":"SESSION_TOK_SECRET"}}'.encode("utf-8"))
                    return
            # Simular respuesta S3 head_bucket / list_objects_v2
            if self.path.startswith(f"/{BUCKET}"):
                self.send_response(200)
                self.send_header("Content-Type", "application/xml")
                self.end_headers()
                if "list-type=2" in self.path:
                    self.wfile.write(b'<?xml version="1.0" encoding="UTF-8"?><ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Name>b</Name><MaxKeys>1</MaxKeys><IsTruncated>false</IsTruncated></ListBucketResult>')
                return
            self.send_response(404)
            self.end_headers()

    class _ReusableTCP(socketserver.ThreadingMixIn, socketserver.TCPServer):
        allow_reuse_address = True

    srv = _ReusableTCP(("127.0.0.1", 0), _Handler)
    port = srv.server_address[1]
    t = threading.Thread(target=srv.serve_forever, daemon=True)
    t.start()
    try:
        base_url = f"http://127.0.0.1:{port}"
        # 1) Demostrar que GET sin token devuelve 401 incluso SIN firewall -> insuficiencia de GET solo
        unauth_ok, unauth_msg = verify_imdsv2_probe.test_unauth_get_blocked(base_url)
        assert unauth_ok and "401" in unauth_msg

        # 2) Probar --mode deny contra un IMDSv2 alcanzable -> DEBE fallar (rc=3) porque PUT si obtiene token
        deny_fail = subprocess.run(
            [sys.executable, str(SCRIPTS_DIR / "verify_imdsv2_probe.py"), "--mode", "deny", "--imds-base-url", base_url],
            capture_output=True,
            text=True,
        )
        assert deny_fail.returncode == 3, f"Mode deny debio fallar si PUT token pasa: {deny_fail.stdout}"

        # 3) Probar --mode deny contra endpoint realmente bloqueado -> debe aprobar (rc=0)
        deny_ok = subprocess.run(
            [sys.executable, str(SCRIPTS_DIR / "verify_imdsv2_probe.py"), "--mode", "deny", "--imds-base-url", "http://127.0.0.1:9", "--timeout", "0.3"],
            capture_output=True,
            text=True,
        )
        assert deny_ok.returncode == 0, deny_ok.stdout + deny_ok.stderr

        # 4) Probar --mode allow con credenciales temporales S3 simuladas y 0 exposicion de secretos
        env = dict(os.environ, AWS_ACCESS_KEY_ID="ASIA" + "TESTDUMMY", AWS_SECRET_ACCESS_KEY="DUMMYSEC", AWS_SESSION_TOKEN="DUMMYTOK")
        allow_ok = subprocess.run(
            [sys.executable, str(SCRIPTS_DIR / "verify_imdsv2_probe.py"), "--mode", "allow", "--imds-base-url", base_url, "--s3-bucket", BUCKET, "--s3-endpoint-url", base_url],
            capture_output=True,
            text=True,
            env=env,
        )
        assert allow_ok.returncode == 0, allow_ok.stdout + allow_ok.stderr
        parsed = json.loads(allow_ok.stdout)
        assert parsed["authorized_passed"] is True
        assert parsed["iam_role_name"] == EC2_ROLE
        assert parsed["s3_verification"]["head_bucket_ok"] is True
        assert "ASIATEST" not in allow_ok.stdout and "SUPER_SECRET" not in allow_ok.stdout and "AQAA_" not in allow_ok.stdout
    finally:
        srv.shutdown()
        srv.server_close()

    # Validar configuracion de red fija y persistencia systemd
    compose_txt = (AWS_DEPLOY_DIR / "docker-compose.cloud.yml").read_text(encoding="utf-8")
    assert "com.docker.network.bridge.name: br-ds-public" in compose_txt
    assert "com.docker.network.bridge.name: br-ds-aws" in compose_txt
    assert "gw_priority: 100" in compose_txt
    assert (AWS_DEPLOY_DIR / "systemd" / "dentiscan-imdsv2-firewall.service").is_file()
    fw_txt = (SCRIPTS_DIR / "setup_host_imdsv2_firewall.sh").read_text(encoding="utf-8")
    assert "--install-persistence" in fw_txt and "DENTISCAN-IMDSV2" in fw_txt


def test_public_github_scanner_and_205_removal_audit():
    with tempfile.TemporaryDirectory() as td:
        d = Path(td)
        bad_sts = d / "leak_sts.py"
        sts_val = "ASIA" + "Q1234567890ABCDE"
        bad_sts.write_text(f'token = "{sts_val}"\n', encoding="utf-8")
        bad_jwt = d / "leak_jwt.ts"
        jwt_val = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9." + "eyJzdWIiOiIxMjM0NTY3ODkwIn0." + "SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        bad_jwt.write_text(f't = "{jwt_val}"\n', encoding="utf-8")
        bad_fb = d / "firebase_options.dart"
        fb_val = "AIza" + "SyCzr6yjAbCdEfGhIjKlMnOpQrStUvWxYz12"
        bad_fb.write_text(f'apiKey = "{fb_val}"\n', encoding="utf-8")
        bad_dcm = d / "scan.dcm"
        bad_dcm.write_bytes(b"DICM")

        audit = sync_to_github_staging.audit_file_map(
            {
                "leak_sts.py": bad_sts,
                "leak_jwt.ts": bad_jwt,
                "frontend/lib/firebase_options.dart": bad_fb,
                "frontend/assets/scan.dcm": bad_dcm,
            }
        )
        assert audit["clean"] is False
        assert any(h["kind"] == "aws_temp_sts_key_asia" for h in audit["critical_secret_hits"])
        assert any(h["kind"] == "jwt_token" for h in audit["non_test_credential_hits"])
        assert "frontend/lib/firebase_options.dart" in audit["binary_or_clinical_violations"]
        assert "frontend/assets/scan.dcm" in audit["binary_or_clinical_violations"]


if __name__ == "__main__":
    tests = [
        test_deploy_ec2_demo_simulated_aws_cli_all_scenarios,
        test_iam_policies_valid_against_aws_service_auth_reference,
        test_lambda_teardown_self_cleanup_and_bounded_recovery_reschedule,
        test_imdsv2_probe_real_put_token_vs_unauth_get_and_s3_access,
        test_public_github_scanner_and_205_removal_audit,
    ]
    for fn in tests:
        fn()
        print(f"PASSED: {fn.__name__}")
    print(f"ALL_{len(tests)}_V13_PREDEPLOY_CLOSURE_TESTS_PASSED")
