import json
import re
import threading
import uuid
from typing import Optional, Dict
import httpx
from fastapi import APIRouter, Depends, Header, Form, UploadFile, File, HTTPException, status
from sqlalchemy.orm import Session
from app.core.config import settings
from app.core.database import SessionLocal
from app.services.saga import SagaOrchestrator
from app.models.saga import RegistrationSaga
from app.schemas.registration import PatientRegistrationRequest, PatientRegistrationResponse
from app.services.push_service import dispatch_push_notification

router = APIRouter(prefix="/api/v1/registration", tags=["Registration"])

# Cache en memoria para idempotencia ante reintentos de registro de pacientes
_patient_idempotency_cache: Dict[str, dict] = {}
_patient_idempotency_lock = threading.Lock()


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


@router.post("/patient", response_model=PatientRegistrationResponse, status_code=status.HTTP_201_CREATED)
def register_patient(
    payload: PatientRegistrationRequest,
    idempotency_key: Optional[str] = Header(None, alias="Idempotency-Key"),
):
    clean_idempotency_key = idempotency_key.strip() if idempotency_key else None
    if clean_idempotency_key:
        with _patient_idempotency_lock:
            cached = _patient_idempotency_cache.get(clean_idempotency_key)
            if cached:
                return cached

    # 1. Validation: Consent (HU0001 - CA2)
    if not payload.consent_accepted:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Debe aceptar el consentimiento informado y política de privacidad (Ley N° 29733)."
        )

    # 2. Validation: Password min length
    if not payload.password or len(payload.password) < 8:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="La contraseña debe tener al menos 8 caracteres."
        )

    # 3. Validation: Full Name
    if not payload.full_name or len(payload.full_name.strip()) < 2:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="El nombre completo es obligatorio."
        )

    # 4. Forward to Identity Service
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    target_clinic_id = str(payload.clinic_id) if payload.clinic_id else None
    target_clinic_name = payload.clinic_name or None

    with httpx.Client(timeout=10.0) as client:
        # Pre-validación de código de invitación / QR si fue provisto
        target_code_type = None
        if payload.invitation_code and payload.invitation_code.strip():
            clean_code = payload.invitation_code.strip().upper()
            val_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/invitations/validate/{clean_code}",
                headers=headers,
            )
            if val_resp.status_code == 200:
                val_data = val_resp.json()
                target_clinic_id = str(val_data["clinic_id"])
                target_clinic_name = val_data["clinic_name"]
                target_code_type = val_data.get("code_type", "SHARED")
            else:
                detail = val_resp.json().get("detail", "Código de vinculación inválido o expirado.")
                raise HTTPException(status_code=val_resp.status_code, detail=detail)

        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients",
            headers=headers,
            json={
                "email": payload.email,
                "password": payload.password,
                "full_name": payload.full_name,
                "first_name": payload.first_name,
                "last_name": payload.last_name,
                "phone": payload.phone,
                "clinic_id": target_clinic_id,
                "clinic_name": target_clinic_name,
                "consent_accepted": payload.consent_accepted,
                "consent_version": payload.consent_version or "1.0",
                "notes": f"LINK_METHOD:{target_code_type}" if target_code_type else None,
            },
        )
        if resp.status_code == 409:
            # HU0001 - CA3: Duplicidad
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Correo ya registrado"
            )
        if resp.status_code != 201:
            err = resp.json().get("detail", "Error en el registro del paciente.")
            raise HTTPException(status_code=resp.status_code, detail=err)

        data = resp.json()

        # Si se usó código de invitación, canjearlo atómicamente para descontar cupo / uso
        if payload.invitation_code and payload.invitation_code.strip():
            clean_code = payload.invitation_code.strip().upper()
            patient_id = data["patient"]["id"]
            # Generar identificador de operación determinista y estable para reintentos idempotentes
            stable_op_id = str(uuid.uuid5(uuid.NAMESPACE_OID, f"dentiscan:redeem:{patient_id}:{clean_code}"))

            # Determinar si la clínica destino tiene derecho ilimitado por suscripción pagada confirmada
            is_clinic_unlimited = False
            if target_clinic_id:
                try:
                    c_resp = client.get(
                        f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{target_clinic_id}",
                        headers=headers,
                    )
                    if c_resp.status_code == 200:
                        prof_id = c_resp.json().get("professional_id")
                        if prof_id:
                            p_resp = client.get(
                                f"{settings.IDENTITY_SERVICE_URL}/internal/professionals/{prof_id}",
                                headers=headers,
                            )
                            if p_resp.status_code == 200:
                                p_uid = p_resp.json().get("user_id")
                                if p_uid:
                                    s_resp = client.get(
                                        f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/by-user/{p_uid}",
                                        headers=headers,
                                    )
                                    if s_resp.status_code == 200:
                                        s_data = s_resp.json()
                                        plan_d = s_data.get("plan") or {}
                                        has_real_payment = s_data.get("has_real_payment", False)
                                        is_simulated = s_data.get("is_simulated", False)
                                        if (
                                            s_data.get("status") == "ACTIVE"
                                            and s_data.get("is_active") is True
                                            and not s_data.get("is_trial")
                                            and plan_d.get("price_cents", 0) > 0
                                            and plan_d.get("code") in ("PRO_MONTHLY", "CLINIC_ANNUAL")
                                            and has_real_payment is True
                                            and not is_simulated
                                        ):
                                            is_clinic_unlimited = True
                except Exception:
                    is_clinic_unlimited = False

            try:
                client.post(
                    f"{settings.CLINIC_SERVICE_URL}/internal/invitations/redeem",
                    headers=headers,
                    json={
                        "code": clean_code,
                        "patient_id": patient_id,
                        "patient_name": payload.full_name.strip(),
                        "operation_id": stable_op_id,
                        "is_unlimited": is_clinic_unlimited,
                    },
                )
            except Exception:
                pass

            # Despacho de Notificación Push para el Odontólogo
            try:
                if target_clinic_id:
                    c_resp = client.get(
                        f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{target_clinic_id}",
                        headers=headers,
                    )
                    if c_resp.status_code == 200:
                        prof_id = c_resp.json().get("professional_id")
                        if prof_id:
                            p_resp = client.get(
                                f"{settings.IDENTITY_SERVICE_URL}/internal/professionals/{prof_id}",
                                headers=headers,
                            )
                            if p_resp.status_code == 200:
                                dentist_uid = p_resp.json().get("user_id")
                                if dentist_uid:
                                    dispatch_push_notification(
                                        recipient_user_id=str(dentist_uid),
                                        event_type="PATIENT_LINKED",
                                        title="DentiScan Pacientes",
                                        body="Tienes un nuevo paciente vinculado.",
                                        payload_data={
                                            "route": "/patients",
                                            "type": "PATIENT_LINKED",
                                            "patient_id": str(patient_id),
                                        },
                                        client=client,
                                        headers=headers,
                                    )
            except Exception:
                pass

        result = {
            "status": "success",
            "message": "Cuenta de paciente creada exitosamente.",
            "user_id": data["user"]["id"],
            "email": data["user"]["email"],
            "role": "PATIENT",
            "patient": data["patient"],
            "access_token": data["access_token"],
            "refresh_token": data["refresh_token"],
            "token_type": "bearer",
        }
        if clean_idempotency_key:
            with _patient_idempotency_lock:
                _patient_idempotency_cache[clean_idempotency_key] = result
        return result


@router.post("/dentist", status_code=status.HTTP_201_CREATED)
def register_dentist(
    idempotency_key: str = Header(..., alias="Idempotency-Key"),
    email: str = Form(...),
    password: str = Form(...),
    first_name: str = Form(...),
    last_name: str = Form(...),
    cop_number: str = Form(...),
    phone: Optional[str] = Form(None),
    clinic_name: str = Form(...),
    clinic_address: str = Form(...),
    clinic_city: str = Form("Huánuco"),
    clinic_district: str = Form("Huánuco"),
    clinic_reference: Optional[str] = Form(None),
    clinic_latitude: float = Form(...),
    clinic_longitude: float = Form(...),
    schedules_json: Optional[str] = Form(None),
    special_schedules_json: Optional[str] = Form(None),
    consent_accepted: bool = Form(...),
    consent_version: str = Form("1.0"),
    credential_file: Optional[UploadFile] = File(None),
    db: Session = Depends(get_db),
):
    if not idempotency_key or len(idempotency_key.strip()) < 8:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Header 'Idempotency-Key' es obligatorio y debe tener al menos 8 caracteres."
        )

    if not consent_accepted:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Debe aceptar el consentimiento informado y la política de privacidad (Ley N° 29733) para registrarse."
        )

    if not password or len(password) < 8:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="La contraseña debe tener al menos 8 caracteres."
        )

    if not email or "@" not in email:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="El correo electrónico no tiene un formato válido."
        )

    cop_clean = cop_number.strip()
    if not re.match(r"^[0-9]{4,6}$", cop_clean):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"El número de colegiatura COP '{cop_clean}' no tiene un formato válido (debe contener entre 4 y 6 dígitos numéricos)."
        )

    if not first_name.strip() or not last_name.strip():
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Nombres y apellidos son obligatorios."
        )

    if not clinic_name.strip() or not clinic_address.strip():
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="El nombre y la dirección de la clínica son obligatorios."
        )

    # Parse schedules if provided
    schedules_list = []
    if schedules_json:
        try:
            schedules_list = json.loads(schedules_json)
        except Exception:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Formato JSON inválido en 'schedules_json'."
            )
    else:
        # Default schedule: Monday-Friday 08:00 - 18:00
        for day in range(1, 6):
            schedules_list.append({
                "day_of_week": day,
                "interval_index": 1,
                "opening_time": "08:00",
                "closing_time": "18:00",
                "is_closed": False,
            })
        # Saturday 08:00 - 13:00
        schedules_list.append({
            "day_of_week": 6,
            "interval_index": 1,
            "opening_time": "08:00",
            "closing_time": "13:00",
            "is_closed": False,
        })
        # Sunday closed
        schedules_list.append({
            "day_of_week": 7,
            "interval_index": 1,
            "opening_time": None,
            "closing_time": None,
            "is_closed": True,
        })

    # Parse special schedules if provided
    special_schedules_list = []
    if special_schedules_json:
        try:
            special_schedules_list = json.loads(special_schedules_json)
            if not isinstance(special_schedules_list, list):
                raise ValueError()
            for item in special_schedules_list:
                if isinstance(item, dict):
                    if "specific_date" not in item and "date" in item:
                        item["specific_date"] = item["date"]
                    elif "date" not in item and "specific_date" in item:
                        item["date"] = item["specific_date"]
        except Exception:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Formato JSON inválido en 'special_schedules_json'."
            )

    orchestrator = SagaOrchestrator(db)
    result = orchestrator.execute_registration_saga(
        idempotency_key=idempotency_key.strip(),
        email=email,
        password=password,
        first_name=first_name,
        last_name=last_name,
        cop_number=cop_number,
        phone=phone,
        clinic_name=clinic_name,
        clinic_address=clinic_address,
        clinic_city=clinic_city,
        clinic_district=clinic_district,
        clinic_reference=clinic_reference,
        clinic_latitude=clinic_latitude,
        clinic_longitude=clinic_longitude,
        schedules_list=schedules_list,
        special_schedules_list=special_schedules_list,
        credential_file=credential_file,
        consent_accepted=consent_accepted,
        consent_version=consent_version,
    )

    return result


@router.get("/status/{idempotency_key}")
def get_registration_status(idempotency_key: str, db: Session = Depends(get_db)):
    saga = db.query(RegistrationSaga).filter(RegistrationSaga.idempotency_key == idempotency_key).first()
    if not saga:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No se encontró registro con esa clave de idempotencia.")
    return {
        "idempotency_key": saga.idempotency_key,
        "status": saga.status,
        "current_step": saga.current_step,
        "error_detail": saga.error_detail,
        "created_at": saga.created_at,
        "updated_at": saga.updated_at,
    }
