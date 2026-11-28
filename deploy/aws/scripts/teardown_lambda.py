"""DentiScan V14 — Auto-Teardown AWS Lambda (Fail-Closed, Recovery Reschedule & Permission-Safe Cleanup).

Correcciones V13 + Cierre V14 (Seccion 6):
- Mantiene alcance estricto por `deployment_id` exacto y triple etiqueta (`Project`, `ManagedBy`, `DeploymentId`).
- Garantiza primero la eliminacion de recursos facturables (`EC2`, `EBS`, `Snapshots`, `EIP`, `S3`) y verifica 0 residuos.
- Distingue reintentos de entrega Scheduler (`Target.RetryPolicy`) de reintentos asincronos Lambda (`EventInvokeConfig`)
  y reprograma recuperacion acotada (`+10 min`) ante fallos parciales sin borrar salvaguardas mientras queden residuos.
- NO revoca las politicas de su propio rol `LambdaRole` antes de ejecutar `delete_function` y `delete_log_group`,
  eliminando primero `Schedule`, `SchedulerRole`, `AppLogGroup`, `LambdaFunction` y `LambdaLogGroup` mientras
  `LambdaRole` mantiene sus permisos completos.
- Separa `LambdaRole` (USD 0.00/mes) hacia limpieza administrativa final via `--profile dentiscan` (o maneja
  explicitamente cualquier perdida de permisos `AccessDenied` si se intenta autolimpieza del rol) y NUNCA declara
  `AUTO_TEARDOWN_COMPLETED` mientras existan recursos auxiliares o administrativos pendientes.
"""

from __future__ import annotations

import datetime
import hashlib
import json
import time
from typing import Any

import boto3
from botocore.exceptions import ClientError


IGNORABLE_NOT_FOUND_CODES = {
    "NoSuchEntity",
    "NoSuchBucket",
    "ResourceNotFoundException",
    "InvalidGroup.NotFound",
    "InvalidKeyPair.NotFound",
    "InvalidInstanceID.NotFound",
    "InvalidVolume.NotFound",
    "InvalidSnapshot.NotFound",
    "InvalidAllocationID.NotFound",
}


def _err_code(exc: ClientError) -> str:
    return str(exc.response.get("Error", {}).get("Code", ""))


def _tag_filters(project_tag: str, managed_by: str, deployment_id: str) -> list[dict[str, Any]]:
    return [
        {"Name": "tag:Project", "Values": [project_tag]},
        {"Name": "tag:ManagedBy", "Values": [managed_by]},
        {"Name": "tag:DeploymentId", "Values": [deployment_id]},
    ]


def _has_exact_tag_set(tags: list[dict[str, Any]], project_tag: str, managed_by: str, deployment_id: str) -> bool:
    kv = {t.get("Key"): t.get("Value") for t in (tags or [])}
    return (
        kv.get("Project") == project_tag
        and kv.get("ManagedBy") == managed_by
        and kv.get("DeploymentId") == deployment_id
    )


def _wait_ec2_terminated(
    ec2: Any,
    instance_ids: list[str],
    max_wait_s: int = 150,
    poll_s: int = 5,
    sleep_fn: Any = time.sleep,
) -> list[str]:
    if not instance_ids:
        return []
    deadline = time.monotonic() + max_wait_s
    pending = set(instance_ids)
    while pending:
        resp = ec2.describe_instances(InstanceIds=sorted(pending))
        still_alive: set[str] = set()
        for res in resp.get("Reservations", []):
            for inst in res.get("Instances", []):
                state = inst.get("State", {}).get("Name", "")
                if state != "terminated":
                    still_alive.add(inst["InstanceId"])
        pending = still_alive
        if not pending or time.monotonic() >= deadline:
            break
        sleep_fn(poll_s)
    return sorted(pending)


def _retry_delete(
    fn: Any,
    *,
    retry_codes: set[str],
    attempts: int = 5,
    base_sleep_s: int = 3,
    sleep_fn: Any = time.sleep,
) -> bool:
    """Ejecuta borrado con reintento ante contencion transitoria; retorna True si ok o ya eliminado."""
    for idx in range(attempts):
        try:
            fn()
            return True
        except ClientError as exc:
            code = _err_code(exc)
            if code in IGNORABLE_NOT_FOUND_CODES:
                return True
            if code in retry_codes and idx < attempts - 1:
                sleep_fn(base_sleep_s * (idx + 1))
                continue
            raise
    return False


def _empty_and_delete_bucket(
    s3: Any,
    bucket: str,
    project_tag: str,
    managed_by: str,
    deployment_id: str,
    deleted: dict[str, list[str]],
    errors: list[str],
) -> None:
    try:
        s3.head_bucket(Bucket=bucket)
    except ClientError as exc:
        if _err_code(exc) in {"404", "NotFound", "NoSuchBucket"}:
            return
        errors.append(f"s3:head_bucket:{bucket}:{_err_code(exc)}")
        return

    try:
        tag_resp = s3.get_bucket_tagging(Bucket=bucket)
        if not _has_exact_tag_set(tag_resp.get("TagSet", []), project_tag, managed_by, deployment_id):
            errors.append(f"s3:tag_mismatch:{bucket}:refused_delete")
            return
    except ClientError as exc:
        errors.append(f"s3:get_bucket_tagging:{bucket}:{_err_code(exc)}")
        return

    try:
        mp_pag = s3.get_paginator("list_multipart_uploads")
        for page in mp_pag.paginate(Bucket=bucket):
            for upload in page.get("Uploads", []):
                s3.abort_multipart_upload(
                    Bucket=bucket,
                    Key=upload["Key"],
                    UploadId=upload["UploadId"],
                )
                deleted["s3_multipart_aborted"].append(f"{upload['Key']}:{upload['UploadId']}")
    except ClientError as exc:
        if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
            errors.append(f"s3:abort_multipart:{bucket}:{exc}")

    try:
        ver_pag = s3.get_paginator("list_object_versions")
        for page in ver_pag.paginate(Bucket=bucket):
            objs: list[dict[str, str]] = [
                {"Key": v["Key"], "VersionId": v["VersionId"]}
                for v in page.get("Versions", [])
            ] + [
                {"Key": m["Key"], "VersionId": m["VersionId"]}
                for m in page.get("DeleteMarkers", [])
            ]
            for i in range(0, len(objs), 1000):
                batch = objs[i : i + 1000]
                if not batch:
                    continue
                resp = s3.delete_objects(Bucket=bucket, Delete={"Objects": batch})
                if resp.get("Errors"):
                    errors.append(f"s3:delete_objects:{bucket}:{resp['Errors']}")
                deleted["s3_objects_removed"].extend(o["Key"] for o in batch)
    except ClientError as exc:
        if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
            errors.append(f"s3:list_or_delete_versions:{bucket}:{exc}")

    if not any(
        err.startswith(f"s3:delete_objects:{bucket}:")
        or err.startswith(f"s3:list_or_delete_versions:{bucket}:")
        or err.startswith(f"s3:abort_multipart:{bucket}:")
        for err in errors
    ):
        try:
            s3.delete_bucket(Bucket=bucket)
            deleted["s3_bucket"].append(bucket)
        except ClientError as exc:
            if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                errors.append(f"s3:delete_bucket:{bucket}:{exc}")


def _collect_billable_residuals(
    ec2: Any,
    s3: Any,
    filters: list[dict[str, Any]],
    bucket: str,
) -> list[str]:
    residuals: list[str] = []
    inst_resp = ec2.describe_instances(
        Filters=[*filters, {"Name": "instance-state-name", "Values": ["pending", "running", "stopping", "stopped"]}]
    )
    for res in inst_resp.get("Reservations", []):
        for inst in res.get("Instances", []):
            residuals.append(f"ec2:{inst['InstanceId']}")

    vol_resp = ec2.describe_volumes(
        Filters=[*filters, {"Name": "status", "Values": ["available", "in-use", "creating"]}]
    )
    for vol in vol_resp.get("Volumes", []):
        residuals.append(f"ebs:{vol['VolumeId']}")

    snap_resp = ec2.describe_snapshots(OwnerIds=["self"], Filters=filters)
    for snap in snap_resp.get("Snapshots", []):
        residuals.append(f"snapshot:{snap['SnapshotId']}")

    eip_resp = ec2.describe_addresses(Filters=filters)
    for addr in eip_resp.get("Addresses", []):
        residuals.append(f"eip:{addr['AllocationId']}")

    if bucket:
        try:
            s3.head_bucket(Bucket=bucket)
            residuals.append(f"s3_bucket:{bucket}")
        except ClientError as exc:
            if _err_code(exc) not in {"404", "NotFound", "NoSuchBucket"}:
                residuals.append(f"s3_bucket_unknown:{bucket}:{_err_code(exc)}")

    return residuals


def _reschedule_bounded_recovery(
    scheduler: Any,
    schedule_name: str,
    event: dict[str, Any],
    recovery_delay_minutes: int = 10,
) -> dict[str, Any]:
    """Reprograma un nuevo intento acotado (+10 min) para no depender de un one-shot expirado."""
    cur_attempt = int(event.get("recovery_attempt") or 0)
    max_attempts = int(event.get("max_recovery_attempts") or 6)
    if not schedule_name or cur_attempt >= max_attempts:
        return {"rescheduled": False, "reason": "max_recovery_attempts_reached_or_missing_schedule", "recovery_attempt": cur_attempt}

    try:
        current = scheduler.get_schedule(Name=schedule_name)
        next_run = (
            datetime.datetime.now(datetime.timezone.utc)
            + datetime.timedelta(minutes=recovery_delay_minutes)
        ).strftime("%Y-%m-%dT%H:%M:%S")
        next_event = dict(event)
        next_event["recovery_attempt"] = cur_attempt + 1

        target = dict(current["Target"])
        target["Input"] = json.dumps(next_event, ensure_ascii=True)
        scheduler.update_schedule(
            Name=schedule_name,
            ScheduleExpression=f"at({next_run})",
            ScheduleExpressionTimezone="UTC",
            FlexibleTimeWindow=current.get("FlexibleTimeWindow", {"Mode": "OFF"}),
            ActionAfterCompletion="NONE",
            Target=target,
        )
        return {"rescheduled": True, "next_run_utc": f"{next_run}Z", "next_attempt": cur_attempt + 1}
    except ClientError as exc:
        return {"rescheduled": False, "error": f"scheduler:update_schedule:{exc}", "recovery_attempt": cur_attempt}


def _delete_iam_role_with_inline_policies(
    iam: Any,
    role_name: str,
    deployment_id: str,
    deleted: dict[str, list[str]],
    errors: list[str],
    sleep_fn: Any,
) -> None:
    if not role_name:
        return
    if deployment_id not in role_name:
        errors.append(f"iam:role_scope_refused:{role_name}")
        return
    try:
        pols = iam.list_role_policies(RoleName=role_name).get("PolicyNames", [])
        for pol in pols:
            iam.delete_role_policy(RoleName=role_name, PolicyName=pol)
        _retry_delete(
            lambda rn=role_name: iam.delete_role(RoleName=rn),
            retry_codes={"DeleteConflict"},
            attempts=4,
            base_sleep_s=2,
            sleep_fn=sleep_fn,
        )
        deleted["iam"].append(f"role:{role_name}")
    except ClientError as exc:
        if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
            errors.append(f"iam:role:{role_name}:{exc}")


def lambda_handler(
    event: dict[str, Any],
    context: Any,
    clients: dict[str, Any] | None = None,
    sleep_fn: Any = time.sleep,
) -> dict[str, Any]:
    event = event or {}
    deployment_id = str(event.get("deployment_id", "")).strip()
    if not deployment_id or deployment_id.lower() in {"all", "*"}:
        raise ValueError("deployment_id obligatorio y exacto; wildcard prohibido.")

    project_tag = str(event.get("project_tag") or "dentiscan-v13-demo").strip()
    managed_by = str(event.get("managed_by") or "dentiscan-v13").strip()
    region = str(event.get("region") or "us-east-1").strip()
    expected_account_sha256 = str(event.get("expected_account_sha256") or "").strip()

    s3_bucket = str(event.get("s3_bucket") or "").strip()
    sg_id = str(event.get("security_group_id") or "").strip()
    key_name = str(event.get("key_name") or "").strip()
    ec2_iam_role = str(event.get("ec2_iam_role_name") or "").strip()
    ec2_iam_profile = str(event.get("ec2_iam_profile_name") or "").strip()
    schedule_name = str(event.get("schedule_name") or "").strip()
    scheduler_role = str(event.get("scheduler_role_name") or "").strip()
    lambda_function_name = str(event.get("lambda_function_name") or "").strip()
    lambda_role_name = str(event.get("lambda_role_name") or "").strip()
    lambda_log_group = str(event.get("lambda_log_group") or "").strip()
    app_log_group = str(event.get("app_log_group") or "").strip()

    c = clients or {}
    sts = c.get("sts") or boto3.client("sts", region_name=region)
    ec2 = c.get("ec2") or boto3.client("ec2", region_name=region)
    s3 = c.get("s3") or boto3.client("s3", region_name=region)
    iam = c.get("iam") or boto3.client("iam", region_name=region)
    scheduler = c.get("scheduler") or boto3.client("scheduler", region_name=region)
    logs = c.get("logs") or boto3.client("logs", region_name=region)
    lam = c.get("lambda") or boto3.client("lambda", region_name=region)

    if expected_account_sha256:
        acct = sts.get_caller_identity()["Account"]
        actual_sha = hashlib.sha256(acct.encode("utf-8")).hexdigest()
        if actual_sha != expected_account_sha256:
            raise RuntimeError("AUTO_TEARDOWN_BLOCKED: Account SHA-256 mismatch.")

    filters = _tag_filters(project_tag, managed_by, deployment_id)
    deleted: dict[str, list[str]] = {
        "ec2": [],
        "ebs": [],
        "snapshots": [],
        "eip": [],
        "s3_multipart_aborted": [],
        "s3_objects_removed": [],
        "s3_bucket": [],
        "security_groups": [],
        "key_pairs": [],
        "iam": [],
        "scheduler": [],
        "lambda": [],
        "logs": [],
    }
    errors: list[str] = []

    # 1. Terminar instancias EC2 acotadas
    try:
        inst_resp = ec2.describe_instances(
            Filters=[*filters, {"Name": "instance-state-name", "Values": ["pending", "running", "stopping", "stopped"]}]
        )
        inst_ids = [
            inst["InstanceId"]
            for r in inst_resp.get("Reservations", [])
            for inst in r.get("Instances", [])
        ]
        if inst_ids:
            ec2.terminate_instances(InstanceIds=inst_ids)
            deleted["ec2"].extend(inst_ids)
            max_wait = 150
            if context is not None and hasattr(context, "get_remaining_time_in_millis"):
                rem_s = max(15, int(context.get_remaining_time_in_millis() / 1000) - 90)
                max_wait = min(150, rem_s)
            still_up = _wait_ec2_terminated(ec2, inst_ids, max_wait_s=max_wait, poll_s=5, sleep_fn=sleep_fn)
            if still_up:
                errors.append(f"ec2:termination_timeout:{still_up}")
    except ClientError as exc:
        errors.append(f"ec2:terminate:{exc}")

    # 2. EBS disponibles, snapshots y EIPs etiquetados exactamente
    try:
        vols = ec2.describe_volumes(
            Filters=[*filters, {"Name": "status", "Values": ["available"]}]
        ).get("Volumes", [])
        for v in vols:
            vid = v["VolumeId"]
            try:
                _retry_delete(
                    lambda v_id=vid: ec2.delete_volume(VolumeId=v_id),
                    retry_codes={"VolumeInUse"},
                    attempts=3,
                    base_sleep_s=3,
                    sleep_fn=sleep_fn,
                )
                deleted["ebs"].append(vid)
            except ClientError as exc:
                errors.append(f"ebs:{vid}:{exc}")
    except ClientError as exc:
        errors.append(f"ebs:describe:{exc}")

    try:
        snaps = ec2.describe_snapshots(OwnerIds=["self"], Filters=filters).get("Snapshots", [])
        for sn in snaps:
            sid = sn["SnapshotId"]
            try:
                _retry_delete(lambda s_id=sid: ec2.delete_snapshot(SnapshotId=s_id), retry_codes=set(), attempts=2, sleep_fn=sleep_fn)
                deleted["snapshots"].append(sid)
            except ClientError as exc:
                errors.append(f"snapshot:{sid}:{exc}")
    except ClientError as exc:
        errors.append(f"snapshot:describe:{exc}")

    try:
        eips = ec2.describe_addresses(Filters=filters).get("Addresses", [])
        for addr in eips:
            if addr.get("AssociationId"):
                errors.append(f"eip:still_associated:{addr['AllocationId']}")
                continue
            aid = addr["AllocationId"]
            try:
                ec2.release_address(AllocationId=aid)
                deleted["eip"].append(aid)
            except ClientError as exc:
                if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                    errors.append(f"eip:{aid}:{exc}")
    except ClientError as exc:
        errors.append(f"eip:describe:{exc}")

    # 3. Vaciar y eliminar S3 (versiones + delete markers + multipart abort)
    if s3_bucket:
        _empty_and_delete_bucket(s3, s3_bucket, project_tag, managed_by, deployment_id, deleted, errors)

    # 4. Verificar 0 residuos facturables ANTES de limpiar red/IAM/Scheduler/Lambda
    billable_residuals = _collect_billable_residuals(ec2, s3, filters, s3_bucket)
    if errors or billable_residuals:
        recovery_meta = _reschedule_bounded_recovery(scheduler, schedule_name, event)
        summary = {
            "status": "AUTO_TEARDOWN_PARTIAL_FAILURE",
            "complete_teardown": False,
            "deployment_id": deployment_id,
            "recovery_safeguards_preserved": True,
            "recovery_reschedule": recovery_meta,
            "deleted": deleted,
            "errors": errors,
            "residuals": billable_residuals,
        }
        raise RuntimeError(json.dumps(summary, ensure_ascii=True))

    # 5. Limpiar SecurityGroup, KeyPair, EC2 IAM, Scheduler, Scheduler Role y App LogGroup
    if sg_id:
        try:
            _retry_delete(lambda: ec2.delete_security_group(GroupId=sg_id), retry_codes={"DependencyViolation"}, attempts=5, base_sleep_s=4, sleep_fn=sleep_fn)
            deleted["security_groups"].append(sg_id)
        except ClientError as exc:
            errors.append(f"sg:{sg_id}:{exc}")

    if key_name:
        try:
            ec2.delete_key_pair(KeyName=key_name)
            deleted["key_pairs"].append(key_name)
        except ClientError as exc:
            if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                errors.append(f"key_pair:{key_name}:{exc}")

    if ec2_iam_profile and ec2_iam_role:
        try:
            iam.remove_role_from_instance_profile(InstanceProfileName=ec2_iam_profile, RoleName=ec2_iam_role)
        except ClientError as exc:
            if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                errors.append(f"iam:detach_profile:{ec2_iam_profile}:{exc}")
        try:
            _retry_delete(lambda: iam.delete_instance_profile(InstanceProfileName=ec2_iam_profile), retry_codes={"DeleteConflict"}, attempts=4, base_sleep_s=2, sleep_fn=sleep_fn)
            deleted["iam"].append(f"instance-profile:{ec2_iam_profile}")
        except ClientError as exc:
            errors.append(f"iam:delete_profile:{ec2_iam_profile}:{exc}")

    _delete_iam_role_with_inline_policies(iam, ec2_iam_role, deployment_id, deleted, errors, sleep_fn)

    final_residuals = _collect_billable_residuals(ec2, s3, filters, s3_bucket)
    if sg_id:
        try:
            sg_resp = ec2.describe_security_groups(Filters=filters)
            for g in sg_resp.get("SecurityGroups", []):
                final_residuals.append(f"sg:{g['GroupId']}")
        except ClientError as exc:
            errors.append(f"sg:verify:{exc}")

    if errors or final_residuals:
        recovery_meta = _reschedule_bounded_recovery(scheduler, schedule_name, event)
        summary = {
            "status": "AUTO_TEARDOWN_PARTIAL_FAILURE",
            "complete_teardown": False,
            "deployment_id": deployment_id,
            "recovery_safeguards_preserved": True,
            "recovery_reschedule": recovery_meta,
            "deleted": deleted,
            "errors": errors,
            "residuals": final_residuals,
        }
        raise RuntimeError(json.dumps(summary, ensure_ascii=True))

    # 6. Confirmados 0 residuos facturables/red: retirar Scheduler, Scheduler Role, App Logs, LambdaFn y LambdaLogGroup
    #    SIEMPRE mientras LambdaRole conserva intactos sus permisos IAM.
    if schedule_name:
        try:
            scheduler.delete_schedule(Name=schedule_name)
            deleted["scheduler"].append(schedule_name)
        except ClientError as exc:
            if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                errors.append(f"scheduler:{schedule_name}:{exc}")

    _delete_iam_role_with_inline_policies(iam, scheduler_role, deployment_id, deleted, errors, sleep_fn)

    if app_log_group:
        try:
            logs.delete_log_group(logGroupName=app_log_group)
            deleted["logs"].append(app_log_group)
        except ClientError as exc:
            if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                errors.append(f"logs:{app_log_group}:{exc}")

    # Autolimpieza de Lambda y LambdaLogGroup ANTES de cualquier operacion sobre su propio LambdaRole
    if not errors:
        if lambda_function_name:
            if deployment_id not in lambda_function_name:
                errors.append(f"lambda:scope_refused:{lambda_function_name}")
            else:
                try:
                    lam.delete_function(FunctionName=lambda_function_name)
                    deleted["lambda"].append(lambda_function_name)
                except ClientError as exc:
                    if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                        errors.append(f"lambda:{lambda_function_name}:{exc}")
        if lambda_log_group:
            try:
                logs.delete_log_group(logGroupName=lambda_log_group)
                deleted["logs"].append(lambda_log_group)
            except ClientError as exc:
                if _err_code(exc) not in IGNORABLE_NOT_FOUND_CODES:
                    errors.append(f"logs:{lambda_log_group}:{exc}")

    # 7. Limpieza administrativa separada para LambdaRole propio (evita revocar sus permisos en vuelo)
    pending_admin_cleanup: list[dict[str, Any]] = []
    permission_loss_detected = False
    separate_admin_role_cleanup = bool(event.get("separate_admin_role_cleanup", True))

    if lambda_role_name:
        if errors or separate_admin_role_cleanup:
            pending_admin_cleanup.append(
                {
                    "resource_type": "iam:role",
                    "name": lambda_role_name,
                    "estimated_monthly_cost_usd": 0.0,
                    "billable": False,
                    "reason": (
                        "Limpieza administrativa final separada hacia --profile dentiscan para no revocar "
                        "permisos IAM de LambdaRole durante la autolimpieza."
                        if not errors
                        else "Preservado porque ocurrieron errores previos durante el retiro de auxiliares."
                    ),
                    "cleanup_cli": (
                        f"CONFIRM_AWS_TEARDOWN=YES_DELETE_DENTISCAN_DEMO_ONLY "
                        f"bash deploy/aws/scripts/teardown_ec2_demo.sh --deployment-id {deployment_id}"
                    ),
                }
            )
        else:
            # Solo si el invocador solicita explicitamente intento final sobre LambdaRole despues de delete_function/log_group
            before_errs = len(errors)
            _delete_iam_role_with_inline_policies(iam, lambda_role_name, deployment_id, deleted, errors, sleep_fn)
            if len(errors) > before_errs or f"role:{lambda_role_name}" not in deleted["iam"]:
                for new_err in errors[before_errs:]:
                    if "AccessDenied" in new_err or "Unauthorized" in new_err or "DeleteConflict" in new_err:
                        permission_loss_detected = True
                pending_admin_cleanup.append(
                    {
                        "resource_type": "iam:role",
                        "name": lambda_role_name,
                        "estimated_monthly_cost_usd": 0.0,
                        "billable": False,
                        "permission_loss_detected": permission_loss_detected,
                        "reason": "Fallo al intentar borrar LambdaRole propio tras modificar/revocar su politica en linea.",
                        "cleanup_cli": (
                            f"CONFIRM_AWS_TEARDOWN=YES_DELETE_DENTISCAN_DEMO_ONLY "
                            f"bash deploy/aws/scripts/teardown_ec2_demo.sh --deployment-id {deployment_id}"
                        ),
                    }
                )

    admin_verification_cli = [
        cmd
        for cmd in (
            f"aws ec2 describe-instances --profile dentiscan --region {region} --filters Name=tag:DeploymentId,Values={deployment_id} Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[*].Instances[*].InstanceId' --output text",
            f"aws ec2 describe-volumes --profile dentiscan --region {region} --filters Name=tag:DeploymentId,Values={deployment_id} --query 'Volumes[*].VolumeId' --output text",
            f"aws ec2 describe-addresses --profile dentiscan --region {region} --filters Name=tag:DeploymentId,Values={deployment_id} --query 'Addresses[*].AllocationId' --output text",
            f"aws s3api head-bucket --profile dentiscan --bucket {s3_bucket}" if s3_bucket else "",
            f"aws lambda get-function --profile dentiscan --region {region} --function-name {lambda_function_name}" if lambda_function_name else "",
            f"aws scheduler get-schedule --profile dentiscan --region {region} --name {schedule_name}" if schedule_name else "",
            f"aws iam get-role --profile dentiscan --role-name {lambda_role_name}" if lambda_role_name else "",
        )
        if cmd
    ]

    if errors:
        summary = {
            "status": "AUTO_TEARDOWN_PARTIAL_FAILURE",
            "complete_teardown": False,
            "deployment_id": deployment_id,
            "recovery_safeguards_preserved": False,
            "permission_loss_detected": permission_loss_detected,
            "deleted": deleted,
            "errors": errors,
            "billable_residuals": [],
            "pending_admin_cleanup": pending_admin_cleanup,
            "residuals": [f"{item['resource_type']}:{item['name']}" for item in pending_admin_cleanup],
            "admin_verification_cli": admin_verification_cli,
        }
        raise RuntimeError(json.dumps(summary, ensure_ascii=True))

    if pending_admin_cleanup:
        return {
            "status": "AUTO_TEARDOWN_BILLABLE_CLEAN_PENDING_ADMIN_CLEANUP",
            "complete_teardown": False,
            "deployment_id": deployment_id,
            "deleted": deleted,
            "errors": [],
            "billable_residuals": [],
            "pending_admin_cleanup": pending_admin_cleanup,
            "residuals": [f"{item['resource_type']}:{item['name']}" for item in pending_admin_cleanup],
            "admin_verification_cli": admin_verification_cli,
        }

    return {
        "status": "AUTO_TEARDOWN_COMPLETED",
        "complete_teardown": True,
        "deployment_id": deployment_id,
        "deleted": deleted,
        "errors": [],
        "billable_residuals": [],
        "pending_admin_cleanup": [],
        "residuals": [],
        "admin_verification_cli": admin_verification_cli,
    }
