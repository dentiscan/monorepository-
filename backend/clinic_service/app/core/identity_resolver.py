"""Shared patient/user identity resolution helpers for clinic_service.

Resolves the dual-identifier model used across DentiScan:
- identity_schema.users.id (JWT ``sub``, stored in User/Auth/PaymentMethod records)
- identity_schema.patient_profiles.id (stored in TreatmentBudget, InstallmentPlan,
  ClinicalOrder, Appointment, ChatThread, PatientRadiograph, etc.)

Uses PostgreSQL cross-schema read-only SQL (``identity_schema.patient_profiles``
and ``identity_schema.users``) inside a nested savepoint, logs unexpected DB errors
without failing silently, and falls back to authenticated internal HTTP calls to
``identity-service`` whenever cross-schema SQL is unavailable or incomplete.
"""

from __future__ import annotations

import logging
import uuid
from typing import Any, Dict, List, Optional, Sequence, Tuple

import httpx
from sqlalchemy import bindparam, text as sa_text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.core.config import settings

logger = logging.getLogger(__name__)


def parse_uuid(value: Any) -> Optional[uuid.UUID]:
    if value is None:
        return None
    if isinstance(value, uuid.UUID):
        return value
    raw = str(value).strip()
    if not raw:
        return None
    try:
        return uuid.UUID(raw)
    except (ValueError, TypeError, AttributeError):
        return None


def _internal_headers() -> Dict[str, str]:
    return {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}


def _identity_base_url() -> str:
    return (getattr(settings, "IDENTITY_SERVICE_URL", "") or "http://identity-service:8001").rstrip("/")


def _is_testing_unit_mock_disabled() -> bool:
    """Skip slow HTTP retries only if IDENTITY_SERVICE_URL was explicitly cleared."""
    return not bool(_identity_base_url())


def fetch_patient_profile_via_http(
    identifier: uuid.UUID,
    *,
    by_user: bool = False,
    timeout: float = 2.5,
) -> Optional[Dict[str, Any]]:
    if _is_testing_unit_mock_disabled():
        return None
    base = _identity_base_url()
    path = f"/internal/patients/by-user/{identifier}" if by_user else f"/internal/patients/{identifier}"
    try:
        with httpx.Client(timeout=timeout) as client:
            resp = client.get(f"{base}{path}", headers=_internal_headers())
            if resp.status_code == 200:
                data = resp.json()
                if isinstance(data, dict) and (data.get("id") or data.get("user_id")):
                    return data
    except httpx.RequestError as exc:
        logger.debug("Identity HTTP lookup skipped (%s): %s", path, exc)
    except Exception as exc:
        logger.warning("Unexpected error calling Identity HTTP (%s): %s", path, exc)
    return None


def fetch_user_via_http(user_id: uuid.UUID, *, timeout: float = 2.5) -> Optional[Dict[str, Any]]:
    if _is_testing_unit_mock_disabled():
        return None
    base = _identity_base_url()
    path = f"/internal/users/{user_id}"
    try:
        with httpx.Client(timeout=timeout) as client:
            resp = client.get(f"{base}{path}", headers=_internal_headers())
            if resp.status_code == 200:
                data = resp.json()
                if isinstance(data, dict) and data.get("id"):
                    return data
    except httpx.RequestError as exc:
        logger.debug("Identity user HTTP lookup skipped (%s): %s", path, exc)
    except Exception as exc:
        logger.warning("Unexpected error calling Identity user HTTP (%s): %s", path, exc)
    return None


def fetch_clinic_patients_via_http(clinic_id: uuid.UUID, *, timeout: float = 3.5) -> List[Dict[str, Any]]:
    if _is_testing_unit_mock_disabled():
        return []
    base = _identity_base_url()
    path = f"/internal/patients/by-clinic/{clinic_id}"
    try:
        with httpx.Client(timeout=timeout) as client:
            resp = client.get(f"{base}{path}", headers=_internal_headers())
            if resp.status_code == 200:
                data = resp.json()
                if isinstance(data, list):
                    return data
    except httpx.RequestError as exc:
        logger.debug("Identity clinic patients HTTP lookup skipped (%s): %s", path, exc)
    except Exception as exc:
        logger.warning("Unexpected error calling Identity clinic patients HTTP (%s): %s", path, exc)
    return []


def _query_sql_profiles_for_identifiers(db: Session, identifiers: Sequence[uuid.UUID]) -> Tuple[List[Dict[str, Any]], bool]:
    """Query identity_schema.patient_profiles safely in a savepoint.

    Returns ``(rows, sql_available)`` where ``sql_available=False`` signals that
    cross-schema SQL failed (e.g. permission denied or isolated test DB).
    """
    unique_ids = list(dict.fromkeys(identifiers))
    if not unique_ids:
        return [], True
    try:
        with db.begin_nested():
            stmt = sa_text(
                "SELECT id, user_id, clinic_id, full_name, first_name, last_name, phone, priority "
                "FROM identity_schema.patient_profiles "
                "WHERE id IN :ids OR user_id IN :ids"
            ).bindparams(bindparam("ids", expanding=True))
            rows = db.execute(stmt, {"ids": unique_ids}).fetchall()
            out: List[Dict[str, Any]] = []
            for r in rows:
                out.append(
                    {
                        "id": str(r[0]) if r[0] else None,
                        "user_id": str(r[1]) if r[1] else None,
                        "clinic_id": str(r[2]) if r[2] else None,
                        "full_name": r[3],
                        "first_name": r[4],
                        "last_name": r[5],
                        "phone": r[6],
                        "priority": r[7],
                    }
                )
            return out, True
    except SQLAlchemyError as exc:
        logger.warning(
            "Cross-schema SQL lookup on identity_schema.patient_profiles failed (%s); falling back to Identity HTTP.",
            exc.__class__.__name__,
        )
        return [], False
    except Exception as exc:
        logger.warning("Unexpected SQL lookup failure on identity_schema.patient_profiles: %s", exc)
        return [], False


def resolve_linked_patient_ids(db: Session, identifier: Any) -> List[uuid.UUID]:
    """Return every verified UUID belonging to the same patient identity.

    Always preserves the input UUID first and appends corresponding
    ``patient_profiles.id`` / ``users.id`` values found via PostgreSQL or Identity HTTP.
    """
    uid = parse_uuid(identifier)
    if not uid:
        return []

    ids: List[uuid.UUID] = [uid]
    seen = {uid}

    def _collect_profile(pdata: Optional[Dict[str, Any]]) -> None:
        if not pdata:
            return
        for key in ("id", "user_id"):
            parsed = parse_uuid(pdata.get(key))
            if parsed and parsed not in seen:
                seen.add(parsed)
                ids.append(parsed)

    rows, sql_ok = _query_sql_profiles_for_identifiers(db, [uid])
    for row in rows:
        _collect_profile(row)

    # Expand one hop if rows matched another ID (safety for linked profiles)
    if len(ids) == 1 or not sql_ok:
        by_user = fetch_patient_profile_via_http(uid, by_user=True)
        _collect_profile(by_user)
        if len(ids) == 1:
            by_prof = fetch_patient_profile_via_http(uid, by_user=False)
            _collect_profile(by_prof)

    return ids


def check_patient_identity_ownership(
    db: Session,
    target_patient_id: Any,
    actor_user_id: Any,
) -> bool:
    """Verify strictly whether ``target_patient_id`` and ``actor_user_id`` refer to the same patient."""
    t_uuid = parse_uuid(target_patient_id)
    a_uuid = parse_uuid(actor_user_id)
    if not t_uuid or not a_uuid:
        return False
    if t_uuid == a_uuid:
        return True

    # Fast batch SQL check before any HTTP call
    rows, sql_ok = _query_sql_profiles_for_identifiers(db, [t_uuid, a_uuid])
    for row in rows:
        pid = parse_uuid(row.get("id"))
        uid = parse_uuid(row.get("user_id"))
        if pid and uid and {pid, uid} == {t_uuid, a_uuid}:
            return True

    # HTTP fallback (handles cross-schema permission gaps, multi-DB topology, or SQLite unit tests)
    if not sql_ok or not rows:
        actor_ids = set(resolve_linked_patient_ids(db, a_uuid))
        if t_uuid in actor_ids:
            return True
        target_ids = set(resolve_linked_patient_ids(db, t_uuid))
        if actor_ids & target_ids:
            return True
        return False

    # Even when SQL succeeded with partial rows, double-check intersection across linked sets
    actor_ids = {a_uuid}
    target_ids = {t_uuid}
    for row in rows:
        pid = parse_uuid(row.get("id"))
        uid = parse_uuid(row.get("user_id"))
        pair = {x for x in (pid, uid) if x is not None}
        if a_uuid in pair:
            actor_ids.update(pair)
        if t_uuid in pair:
            target_ids.update(pair)
    if actor_ids & target_ids:
        return True

    # Last check via Identity HTTP only if SQL returned zero rows for one of the IDs
    has_actor_row = any(a_uuid in {parse_uuid(r.get("id")), parse_uuid(r.get("user_id"))} for r in rows)
    has_target_row = any(t_uuid in {parse_uuid(r.get("id")), parse_uuid(r.get("user_id"))} for r in rows)
    if not has_actor_row or not has_target_row:
        actor_ids.update(resolve_linked_patient_ids(db, a_uuid))
        target_ids.update(resolve_linked_patient_ids(db, t_uuid))
        return bool(actor_ids & target_ids)

    return False


def resolve_user_account_status(db: Session, identifier: Any) -> Optional[str]:
    """Resolve user account status cleanly via SQL + HTTP fallback. Returns None if unavailable."""
    linked_ids = resolve_linked_patient_ids(db, identifier)
    if not linked_ids:
        return None
    try:
        with db.begin_nested():
            stmt = sa_text(
                "SELECT id, status FROM identity_schema.users WHERE id IN :ids"
            ).bindparams(bindparam("ids", expanding=True))
            row = db.execute(stmt, {"ids": linked_ids}).first()
            if row and row[1]:
                return str(row[1]).strip().upper()
    except SQLAlchemyError as exc:
        logger.warning(
            "Cross-schema SQL lookup on identity_schema.users (status) failed (%s); falling back to HTTP.",
            exc.__class__.__name__,
        )
    except Exception as exc:
        logger.warning("Unexpected SQL error resolving user status: %s", exc)

    for candidate in linked_ids:
        u_data = fetch_user_via_http(candidate)
        if u_data and u_data.get("status"):
            return str(u_data["status"]).strip().upper()
    return None


def resolve_patient_email(db: Session, identifier: Any, fallback_email: Optional[str] = None) -> Optional[str]:
    """Resolve canonical user email from users table via SQL + Identity HTTP fallback."""
    linked_ids = resolve_linked_patient_ids(db, identifier)
    if linked_ids:
        try:
            with db.begin_nested():
                stmt = sa_text(
                    "SELECT email FROM identity_schema.users WHERE id IN :ids AND email IS NOT NULL"
                ).bindparams(bindparam("ids", expanding=True))
                row = db.execute(stmt, {"ids": linked_ids}).first()
                if row and row[0]:
                    return str(row[0]).strip().lower()
        except SQLAlchemyError as exc:
            logger.warning(
                "Cross-schema SQL lookup on identity_schema.users (email) failed (%s); falling back to HTTP.",
                exc.__class__.__name__,
            )
        except Exception as exc:
            logger.warning("Unexpected SQL error resolving user email: %s", exc)

        for candidate in linked_ids:
            u_data = fetch_user_via_http(candidate)
            if u_data and u_data.get("email"):
                return str(u_data["email"]).strip().lower()

    if fallback_email and str(fallback_email).strip():
        return str(fallback_email).strip().lower()
    return None


def resolve_clinic_patient_profiles(
    db: Session,
    clinic_id: uuid.UUID,
    extra_patient_ids: Optional[Sequence[Any]] = None,
) -> List[Dict[str, Any]]:
    """Return patient profile dicts for a clinic + any explicit extra IDs (e.g. historical budgets/txs)."""
    profiles_by_key: Dict[str, Dict[str, Any]] = {}
    extra_uuids = [u for u in (parse_uuid(x) for x in (extra_patient_ids or [])) if u is not None]

    sql_ok = True
    try:
        with db.begin_nested():
            rows = db.execute(
                sa_text(
                    "SELECT id, user_id, clinic_id, full_name, first_name, last_name, phone, priority "
                    "FROM identity_schema.patient_profiles WHERE clinic_id = :cid"
                ),
                {"cid": clinic_id},
            ).fetchall()
            for r in rows:
                item = _row_to_profile_dict(r)
                if item.get("id"):
                    profiles_by_key[item["id"]] = item
    except SQLAlchemyError as exc:
        sql_ok = False
        logger.warning(
            "Cross-schema SQL lookup for clinic %s patients failed (%s); falling back to Identity HTTP.",
            clinic_id,
            exc.__class__.__name__,
        )
    except Exception as exc:
        sql_ok = False
        logger.warning("Unexpected error fetching clinic %s patients: %s", clinic_id, exc)

    if not sql_ok or not profiles_by_key:
        for item in fetch_clinic_patients_via_http(clinic_id):
            pid = item.get("id")
            if pid and pid not in profiles_by_key:
                profiles_by_key[str(pid)] = item

    # Resolve any extra patient IDs not present in current clinic directory
    # (for instance, patient later linked another clinic or ID is user_id)
    known_any_ids = set(profiles_by_key.keys())
    for item in list(profiles_by_key.values()):
        if item.get("user_id"):
            known_any_ids.add(str(item["user_id"]))

    missing_extras = [u for u in extra_uuids if str(u) not in known_any_ids]
    if missing_extras:
        extra_rows, _ = _query_sql_profiles_for_identifiers(db, missing_extras)
        for item in extra_rows:
            pid = item.get("id")
            if pid and pid not in profiles_by_key:
                profiles_by_key[pid] = item
                known_any_ids.add(pid)
                if item.get("user_id"):
                    known_any_ids.add(str(item["user_id"]))

        still_missing = [u for u in missing_extras if str(u) not in known_any_ids]
        for u in still_missing:
            pdata = fetch_patient_profile_via_http(u, by_user=False) or fetch_patient_profile_via_http(u, by_user=True)
            if pdata and pdata.get("id"):
                pid = str(pdata["id"])
                profiles_by_key[pid] = pdata
                known_any_ids.add(pid)
                if pdata.get("user_id"):
                    known_any_ids.add(str(pdata["user_id"]))

    return list(profiles_by_key.values())


def resolve_patient_profile_map(
    db: Session,
    clinic_id: Optional[uuid.UUID] = None,
    patient_ids: Optional[Sequence[Any]] = None,
) -> Dict[str, Dict[str, Any]]:
    """Build a bidirectional lookup mapping BOTH str(profile.id) and str(profile.user_id) -> profile dict."""
    if clinic_id is not None:
        profiles = resolve_clinic_patient_profiles(db, clinic_id, extra_patient_ids=patient_ids)
    else:
        parsed_ids = [u for u in (parse_uuid(x) for x in (patient_ids or [])) if u is not None]
        rows, sql_ok = _query_sql_profiles_for_identifiers(db, parsed_ids)
        profiles = list(rows)
        found_keys = set()
        for p in profiles:
            if p.get("id"):
                found_keys.add(str(p["id"]))
            if p.get("user_id"):
                found_keys.add(str(p["user_id"]))
        for u in parsed_ids:
            if str(u) not in found_keys:
                pdata = fetch_patient_profile_via_http(u, by_user=False) or fetch_patient_profile_via_http(u, by_user=True)
                if pdata:
                    profiles.append(pdata)

    mapping: Dict[str, Dict[str, Any]] = {}
    for prof in profiles:
        fn = (prof.get("first_name") or "").strip()
        ln = (prof.get("last_name") or "").strip()
        computed_name = (prof.get("full_name") or "").strip() or f"{fn} {ln}".strip() or "Paciente"
        enriched = dict(prof)
        enriched["resolved_name"] = computed_name
        if prof.get("id"):
            mapping[str(prof["id"])] = enriched
        if prof.get("user_id"):
            mapping[str(prof["user_id"])] = enriched
    return mapping


def _row_to_profile_dict(r: Any) -> Dict[str, Any]:
    return {
        "id": str(r[0]) if r[0] else None,
        "user_id": str(r[1]) if r[1] else None,
        "clinic_id": str(r[2]) if r[2] else None,
        "full_name": r[3],
        "first_name": r[4],
        "last_name": r[5],
        "phone": r[6],
        "priority": r[7],
    }
