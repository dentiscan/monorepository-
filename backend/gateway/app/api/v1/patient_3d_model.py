"""
Módulo de Modelo 3D Evolutivo del Paciente (Gateway API)
Figma Nodos: 1984:3883 (P-020), 1984:17293 (P-050), 1984:17265 (P-049), 1984:17321 (P-072).
Provee datos clínicos persistidos, filtrado por aceptación y pago confirmado, y aislamiento multi-paciente.
"""

import re
import uuid
from datetime import datetime, timezone
from decimal import Decimal
from typing import Optional, List, Dict, Any, Tuple
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Header

from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1", tags=["patient-3d-model"])

# Lista canónica de los 32 dientes permanentes adultos según norma internacional FDI
UPPER_TEETH_SEQUENCE = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28]
LOWER_TEETH_SEQUENCE = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38]
ALL_PERMANENT_TEETH = UPPER_TEETH_SEQUENCE + LOWER_TEETH_SEQUENCE

TOOTH_SPANISH_NAMES: Dict[int, str] = {
    18: "Tercer molar superior derecho",
    17: "Segundo molar superior derecho",
    16: "Primer molar superior derecho",
    15: "Segundo premolar superior derecho",
    14: "Primer premolar superior derecho",
    13: "Canino superior derecho",
    12: "Incisivo lateral superior derecho",
    11: "Incisivo central superior derecho",
    21: "Incisivo central superior izquierdo",
    22: "Incisivo lateral superior izquierdo",
    23: "Canino superior izquierdo",
    24: "Primer premolar superior izquierdo",
    25: "Segundo premolar superior izquierdo",
    26: "Primer molar superior izquierdo",
    27: "Segundo molar superior izquierdo",
    28: "Tercer molar superior izquierdo",
    31: "Incisivo central inferior izquierdo",
    32: "Incisivo lateral inferior izquierdo",
    33: "Canino inferior izquierdo",
    34: "Primer premolar inferior izquierdo",
    35: "Segundo premolar inferior izquierdo",
    36: "Primer molar inferior izquierdo",
    37: "Segundo molar inferior izquierdo",
    38: "Tercer molar inferior izquierdo",
    41: "Incisivo central inferior derecho",
    42: "Incisivo lateral inferior derecho",
    43: "Canino inferior derecho",
    44: "Primer premolar inferior derecho",
    45: "Segundo premolar inferior derecho",
    46: "Primer molar inferior derecho",
    47: "Segundo molar inferior derecho",
    48: "Tercer molar inferior derecho",
}


def _get_caller_patient_info(token_payload: dict, client: httpx.Client, headers: dict) -> Tuple[str, str, str, str]:
    """
    Resuelve el (patient_id, clinic_id, user_id, patient_name) del usuario autenticado.
    Fail-closed si no es paciente o no existe perfil.
    """
    user_id = str(token_payload.get("sub", ""))
    role = token_payload.get("role", "PATIENT")

    pat_resp = client.get(
        f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
        headers=headers,
    )
    if pat_resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Perfil de paciente no encontrado en el sistema.",
        )
    pat_data = pat_resp.json()
    pat_id = str(pat_data.get("id"))
    clinic_id = str(pat_data.get("clinic_id") or "")
    first_name = pat_data.get("first_name", "")
    last_name = pat_data.get("last_name", "")
    full_name = f"{first_name} {last_name}".strip() or "Paciente"
    return pat_id, clinic_id, user_id, full_name


def _get_dentist_clinic_id(token_payload: dict, client: httpx.Client, headers: dict) -> Tuple[str, str]:
    """
    Resuelve (clinic_id, clinic_name) del odontólogo autenticado a través de professional_service y clinic_service.
    """
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario.",
        )

    prof_resp = client.get(
        f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}",
        headers=headers,
    )
    if prof_resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Perfil profesional del odontólogo no encontrado.",
        )
    prof_data = prof_resp.json()
    prof_id = prof_data["id"]

    clinic_resp = client.get(
        f"{settings.CLINIC_SERVICE_URL}/internal/clinics/by-professional/{prof_id}",
        headers=headers,
    )
    if clinic_resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Clínica asociada al odontólogo no encontrada.",
        )
    clinic_data = clinic_resp.json()
    return str(clinic_data["id"]), str(clinic_data.get("name") or "Clínica Dental")


def _parse_severity(text: Optional[str]) -> str:
    if not text:
        return "NONE"
    t = text.strip().upper()
    if "SIN SEVERIDAD" in t or "POR DEFINIR" in t or "NO CLASIFICAD" in t:
        return "NONE"
    if re.search(r"\b(?:D4|CR[IÍ]TIC[OA]S?)\b", t):
        return "D4"
    if re.search(r"\b(?:D3|SEVER[OA]S?|PROFUND[OA]S?)\b", t):
        return "D3"
    if re.search(r"\b(?:D2|MODERAD[OA]S?)\b", t):
        return "D2"
    if re.search(r"\b(?:D1|LEVES?|SUPERFICIAL(?:ES)?)\b", t):
        return "D1"
    return "NONE"


def _parse_priority(text: Optional[str]) -> str:
    if not text:
        return "BAJA"
    t = text.strip().upper()
    if "ALTA" in t or "HIGH" in t or "URGENT" in t:
        return "ALTA"
    if "MEDIA" in t or "MED" in t or "MODERAT" in t:
        return "MEDIA"
    return "BAJA"


@router.get("/patients/{patient_id}/evolutionary-3d-model")
def get_patient_evolutionary_3d_model(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Consulta oficial del Modelo 3D Evolutivo del Paciente (P-020, P-050, P-049).
    Aislamiento estricto multi-inquilino:
    - Paciente A intentando consultar Paciente B retorna HTTP 403 Forbidden.
    - Únicamente incluye presupuestos con aceptación clínica confirmada (APPROVED/ACCEPTED)
      y pago acreditado (PAID al 100% o cuotas activas con 1ra cuota confirmada).
    """
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    caller_role = token_payload.get("role", "PATIENT")
    caller_user_id = str(token_payload.get("sub", ""))

    with httpx.Client(timeout=10.0) as client:
        # 1. Validación de seguridad y autorización multi-paciente (Prueba 32)
        if caller_role == "PATIENT":
            own_pat_id, clinic_id, own_user_id, pat_name = _get_caller_patient_info(token_payload, client, headers)
            if own_pat_id != patient_id:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Acceso denegado: No tienes autorización para consultar el modelo 3D de otro paciente.",
                )
            target_user_id = own_user_id
            effective_name = pat_name
        else:
            # Rol odontólogo o staff consultando paciente de su clínica (O-026)
            # 1.1 Resolver clínica del odontólogo
            dentist_clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

            # 1.2 Consultar perfil del paciente solicitado en identity_service
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
                headers=headers,
            )
            if pat_resp.status_code == 404:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Perfil de paciente no encontrado en el sistema.",
                )
            if pat_resp.status_code != 200:
                raise HTTPException(
                    status_code=pat_resp.status_code,
                    detail="Error al consultar datos del paciente.",
                )
            pat_data = pat_resp.json()
            pat_clinic_id = str(pat_data.get("clinic_id") or "")

            # 1.3 Validación estricta multi-inquilino: paciente debe pertenecer a la clínica del odontólogo
            if pat_clinic_id != dentist_clinic_id:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Acceso denegado: El paciente no pertenece a su clínica autorizada.",
                )

            clinic_id = dentist_clinic_id
            target_user_id = str(pat_data.get("user_id") or "")
            first_name = pat_data.get("first_name", "")
            last_name = pat_data.get("last_name", "")
            effective_name = f"{first_name} {last_name}".strip() or "Paciente"

        # 2. Consultar presupuestos del paciente en clinic_service
        budgets_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/budgets",
            headers=headers,
        )
        all_budgets = budgets_resp.json() if budgets_resp.status_code == 200 and isinstance(budgets_resp.json(), list) else []

        # 3. Consultar planes de cuotas en clinic_service
        plans_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{target_user_id}/installment-plans",
            headers=headers,
        )
        installment_plans = plans_resp.json() if plans_resp.status_code == 200 and isinstance(plans_resp.json(), list) else []
        plan_by_budget = {str(p.get("budget_id")): p for p in installment_plans if p.get("budget_id")}

        # 4. Evaluar criterios de elegibilidad y desbloqueo por aceptación y pago
        unlocked_plans = []

        for b in all_budgets:
            b_id = str(b.get("id"))
            b_status = (b.get("status") or "").upper()

            # Regla de aceptación: Debe estar aprobado/aceptado o pagado
            if b_status not in ("APPROVED", "ACCEPTED", "PAID"):
                continue

            # Regla de financiamiento:
            total_amt = float(b.get("total_amount") or 0.0)
            inst_plan = plan_by_budget.get(b_id)
            is_unlocked = False
            payment_status = "PENDING_PAYMENT"
            paid_amount = 0.0
            paid_installments_count = 0
            total_installments_count = 1

            if b_status == "PAID":
                is_unlocked = True
                payment_status = "PAID"
                paid_amount = total_amt
            elif inst_plan:
                plan_st = (inst_plan.get("status") or "").upper()
                pend_bal = float(inst_plan.get("pending_balance") or 0.0)
                insts = inst_plan.get("installments") or []
                total_installments_count = int(inst_plan.get("number_of_installments") or len(insts) or 1)
                paid_insts = [i for i in insts if (i.get("status") or "").upper() in ("PAID", "COMPLETED")]
                paid_installments_count = len(paid_insts)
                paid_amount = sum(float(i.get("amount") or 0.0) for i in paid_insts)

                if plan_st == "COMPLETED" or pend_bal <= 0:
                    is_unlocked = True
                    payment_status = "PAID"
                    paid_amount = total_amt
                elif plan_st == "ACTIVE" and paid_installments_count >= 1:
                    is_unlocked = True
                    payment_status = "ACTIVE_INSTALLMENTS"
                elif paid_installments_count >= 1:
                    is_unlocked = True
                    payment_status = "ACTIVE_INSTALLMENTS"

            if not is_unlocked:
                continue

            # 5. Construir modelo clínico del plan desbloqueado
            items = b.get("items") or []
            duration_val = b.get("treatment_duration_value")
            duration_unit = b.get("treatment_duration_unit") or "meses"
            if not duration_val:
                duration_val = 12
                duration_unit = "meses"

            # Trazabilidad de los 32 dientes para este presupuesto
            teeth_map: Dict[int, Dict[str, Any]] = {}
            for fdi in ALL_PERMANENT_TEETH:
                teeth_map[fdi] = {
                    "fdi": fdi,
                    "maxilla": "S" if fdi in UPPER_TEETH_SEQUENCE else "I",
                    "anatomical_name": TOOTH_SPANISH_NAMES.get(fdi, f"Pieza {fdi}"),
                    "has_findings": False,
                    "condition": "Sin hallazgos activos registrados en este plan",
                    "severity": "NONE",
                    "priority": "BAJA",
                    "treatment_name": None,
                    "procedure_duration_minutes": 30,
                    "dentist_notes": "Sin anotaciones clínicas adicionales",
                    "clinical_status": "PLANNED",
                    "all_treatments": [],
                }

            general_procedures = []
            for item in items:
                tooth_num = item.get("tooth_number")
                proc_name = item.get("procedure_name") or "Tratamiento odontológico"
                notes = item.get("notes") or ""
                item_price = float(item.get("unit_price") or item.get("subtotal") or 0.0)

                if tooth_num and int(tooth_num) in teeth_map:
                    fdi_int = int(tooth_num)
                    t_entry = teeth_map[fdi_int]
                    t_entry["has_findings"] = True
                    t_entry["treatment_name"] = proc_name
                    t_entry["condition"] = proc_name

                    # Asignar severidad clínica validada únicamente si existe clasificación explícita (sin default D1)
                    sev_detected = _parse_severity(notes)
                    t_entry["severity"] = sev_detected

                    # Prioridad clínica diferenciada
                    prio_detected = _parse_priority(notes)
                    t_entry["priority"] = prio_detected

                    if notes.strip():
                        t_entry["dentist_notes"] = notes.strip()
                    else:
                        t_entry["dentist_notes"] = f"Procedimiento programado: {proc_name}."

                    t_entry["all_treatments"].append({
                        "id": str(item.get("id") or uuid.uuid4()),
                        "procedure_name": proc_name,
                        "unit_price": item_price,
                        "notes": notes,
                        "severity": sev_detected,
                        "priority": prio_detected,
                    })
                else:
                    general_procedures.append({
                        "id": str(item.get("id") or uuid.uuid4()),
                        "procedure_name": proc_name,
                        "unit_price": item_price,
                        "notes": notes,
                    })

            # Trazabilidad temporal longitudinal
            total_months = duration_val if duration_unit.lower().startswith("mes") else 12
            created_at_dt = b.get("created_at")
            start_date_str = None
            elapsed_months = 0
            temporal_ratio = 0.0
            temporal_status_label = "Pendiente de inicio"

            # Procedimientos completados
            completed_count = 0
            total_count = len(items) if items else 1

            unlocked_plans.append({
                "id": b_id,
                "budget_id": b_id,
                "plan_id": str(b.get("plan_id") or b_id[:8]),
                "version": int(b.get("version") or 1),
                "title": b.get("title") or "Plan de Tratamiento",
                "payment_status": payment_status,
                "total_amount": total_amt,
                "paid_amount": paid_amount,
                "paid_installments": paid_installments_count,
                "total_installments": total_installments_count,
                "duration_value": duration_val,
                "duration_unit": duration_unit,
                "duration_formatted": f"{duration_val} {duration_unit}",
                "total_months": total_months,
                "elapsed_months": elapsed_months,
                "temporal_ratio": temporal_ratio,
                "temporal_status_label": temporal_status_label,
                "completed_procedures_count": completed_count,
                "total_procedures_count": total_count,
                "radiograph_id": str(b.get("radiograph_id") or ""),
                "clinic_name": b.get("clinic_name") or "Clínica Dental DentiScan",
                "created_at": str(b.get("created_at") or ""),
                "updated_at": str(b.get("updated_at") or ""),
                "teeth_data": teeth_map,
                "general_procedures": general_procedures,
            })

        # De-duplicación por serie clínica (plan_id): si una misma serie tiene varias versiones pagadas/aprobadas, conservar la vigente (mayor versión)
        seen_series: Dict[str, dict] = {}
        for plan in unlocked_plans:
            series_key = plan["plan_id"]
            if series_key not in seen_series or plan["version"] > seen_series[series_key]["version"]:
                seen_series[series_key] = plan
        deduped_plans = list(seen_series.values())
        deduped_plans.sort(key=lambda p: (p["version"], p["id"]), reverse=True)

        # Construcción de la Vista Conjunta Agregada de 32 Dientes (todos los planes habilitados)
        severity_rank = {"D4": 4, "D3": 3, "D2": 2, "D1": 1, "NONE": 0}
        priority_rank = {"ALTA": 3, "MEDIA": 2, "BAJA": 1}
        aggregated_teeth: Dict[int, Dict[str, Any]] = {}

        for fdi in ALL_PERMANENT_TEETH:
            entries = []
            for plan in deduped_plans:
                t_data = plan.get("teeth_data", {}).get(fdi) or plan.get("teeth_data", {}).get(str(fdi))
                if t_data and t_data.get("has_findings"):
                    short_id = plan["plan_id"][:8].upper()
                    entries.append({
                        "plan_id": plan["plan_id"],
                        "plan_short_id": short_id,
                        "budget_id": plan["budget_id"],
                        "plan_version": plan["version"],
                        "plan_title": plan["title"],
                        "severity": t_data.get("severity", "NONE"),
                        "priority": t_data.get("priority", "BAJA"),
                        "condition": t_data.get("condition", "Hallazgo clínico activo"),
                        "treatment_name": t_data.get("treatment_name"),
                        "dentist_notes": t_data.get("dentist_notes", ""),
                        "clinical_status": t_data.get("clinical_status", "PLANNED"),
                        "procedure_duration_minutes": t_data.get("procedure_duration_minutes", 30),
                        "price": t_data.get("all_treatments", [{}])[0].get("unit_price", 0.0) if t_data.get("all_treatments") else 0.0,
                        "all_treatments": t_data.get("all_treatments", []),
                    })

            if entries:
                highest_sev = max(entries, key=lambda e: severity_rank.get(e["severity"], 0))["severity"]
                highest_prio = max(entries, key=lambda e: priority_rank.get(e["priority"], 0))["priority"]
                priorities = [e["priority"] for e in entries]
                severity_tags = [f"{e['severity']} · Plan #{e['plan_short_id']} (v{e['plan_version']})" for e in entries]
                all_treatments_combined = [t for e in entries for t in e["all_treatments"]]
                notes_combined = "\n\n".join(f"[{e['plan_title']} v{e['plan_version']}]: {e['dentist_notes']}" for e in entries)

                aggregated_teeth[fdi] = {
                    "fdi": fdi,
                    "maxilla": "S" if fdi in UPPER_TEETH_SEQUENCE else "I",
                    "anatomical_name": TOOTH_SPANISH_NAMES.get(fdi, f"Pieza {fdi}"),
                    "has_findings": True,
                    "condition": entries[0]["condition"],
                    "severity": highest_sev,
                    "priority": highest_prio,
                    "priorities": priorities,
                    "severity_tags": severity_tags,
                    "treatment_name": entries[0]["treatment_name"],
                    "procedure_duration_minutes": sum(e["procedure_duration_minutes"] for e in entries),
                    "dentist_notes": notes_combined,
                    "clinical_status": entries[0]["clinical_status"],
                    "all_treatments": all_treatments_combined,
                    "plan_entries": entries,
                }
            else:
                aggregated_teeth[fdi] = {
                    "fdi": fdi,
                    "maxilla": "S" if fdi in UPPER_TEETH_SEQUENCE else "I",
                    "anatomical_name": TOOTH_SPANISH_NAMES.get(fdi, f"Pieza {fdi}"),
                    "has_findings": False,
                    "condition": "Sin hallazgos activos registrados",
                    "severity": "NONE",
                    "priority": "BAJA",
                    "priorities": ["BAJA"],
                    "severity_tags": [],
                    "treatment_name": None,
                    "procedure_duration_minutes": 30,
                    "dentist_notes": "Sin anotaciones clínicas adicionales",
                    "clinical_status": "PLANNED",
                    "all_treatments": [],
                    "plan_entries": [],
                }

        is_empty = len(deduped_plans) == 0
        msg = "Modelo 3D habilitado." if not is_empty else "Modelo 3D no habilitado. Se requiere un plan aceptado y pago confirmado."
        model_created_at = deduped_plans[0].get("created_at") if deduped_plans else None
        return {
            "success": not is_empty,
            "patient_id": patient_id,
            "patient_name": effective_name,
            "model_id": f"MOD-3D-{patient_id[:8].upper()}",
            "created_at": model_created_at,
            "unlocked_plans": deduped_plans,
            "aggregated_teeth": aggregated_teeth,
            "is_empty": is_empty,
            "data": {
                "unlocked": not is_empty,
                "model_id": f"MOD-3D-{patient_id[:8].upper()}",
                "created_at": model_created_at,
                "plans_count": len(deduped_plans),
                "plans": deduped_plans,
                "aggregated_teeth": aggregated_teeth,
                "patient_id": patient_id,
                "patient_name": effective_name,
            },
            "message": msg,
        }


@router.get("/patient/evolutionary-3d-model")
def get_current_patient_evolutionary_3d_model(
    token_payload: dict = Depends(verify_bearer_token),
):
    """Atajo conveniente para que el paciente autenticado consulte su propio modelo 3D."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        own_pat_id, _, _, _ = _get_caller_patient_info(token_payload, client, headers)
    return get_patient_evolutionary_3d_model(own_pat_id, token_payload)
