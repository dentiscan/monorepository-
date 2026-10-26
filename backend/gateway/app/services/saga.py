import json
import hashlib
import uuid
from datetime import datetime, timezone
from typing import Optional, Dict, Any, Tuple
import httpx
from fastapi import HTTPException, status, UploadFile
from sqlalchemy.orm import Session
from app.core.config import settings
from app.models.saga import RegistrationSaga


def compute_request_fingerprint(
    email: str,
    cop_number: str,
    first_name: str,
    last_name: str,
    clinic_name: str,
    clinic_address: str,
    latitude: float,
    longitude: float,
) -> str:
    raw = f"{email.strip().lower()}|{cop_number.strip()}|{first_name.strip()}|{last_name.strip()}|{clinic_name.strip()}|{clinic_address.strip()}|{latitude}|{longitude}"
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def format_error_detail(detail: Any) -> str:
    """Safely converts any error detail (str, dict, list of Pydantic dicts) into a clean string."""
    if isinstance(detail, list):
        parts = []
        for item in detail:
            if isinstance(item, dict):
                loc = ".".join(str(x) for x in item.get("loc", []))
                msg = item.get("msg", "")
                parts.append(f"{loc}: {msg}" if loc else msg)
            else:
                parts.append(str(item))
        return "; ".join(parts) if parts else "Error de validación en los datos."
    elif isinstance(detail, dict):
        if "msg" in detail:
            return str(detail["msg"])
        return json.dumps(detail, ensure_ascii=False)
    return str(detail)


class SagaOrchestrator:
    def __init__(self, db: Session):
        self.db = db
        self.headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    def execute_registration_saga(
        self,
        idempotency_key: str,
        email: str,
        password: str,
        first_name: str,
        last_name: str,
        cop_number: str,
        phone: Optional[str],
        clinic_name: str,
        clinic_address: str,
        clinic_city: str,
        clinic_district: str,
        clinic_reference: Optional[str],
        clinic_latitude: float,
        clinic_longitude: float,
        schedules_list: list,
        special_schedules_list: Optional[list] = None,
        credential_file: Optional[UploadFile] = None,
        consent_accepted: bool = True,
        consent_version: str = "1.0",
    ) -> Dict[str, Any]:
        fingerprint = compute_request_fingerprint(
            email=email,
            cop_number=cop_number,
            first_name=first_name,
            last_name=last_name,
            clinic_name=clinic_name,
            clinic_address=clinic_address,
            latitude=clinic_latitude,
            longitude=clinic_longitude,
        )

        sanitized_payload = {
            "email": email.strip().lower(),
            "password": "[REDACTED]",
            "first_name": first_name.strip(),
            "last_name": last_name.strip(),
            "cop_number": cop_number.strip(),
            "phone": phone,
            "clinic": {
                "name": clinic_name.strip(),
                "address": clinic_address.strip(),
                "city": clinic_city,
                "district": clinic_district,
                "latitude": clinic_latitude,
                "longitude": clinic_longitude,
            },
            "consent": {
                "accepted": consent_accepted,
                "version": consent_version,
                "accepted_at": datetime.now(timezone.utc).isoformat(),
                "legal_framework": "Ley N° 29733 - Protección de Datos Personales",
            },
        }

        # 1. Idempotency Check
        existing_saga = self.db.query(RegistrationSaga).filter(
            RegistrationSaga.idempotency_key == idempotency_key
        ).first()

        if existing_saga:
            if existing_saga.request_fingerprint_sha256 != fingerprint:
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="Idempotency-Key mismatch: Esta clave ya fue utilizada para una solicitud con datos diferentes."
                )

            if existing_saga.status == "COMPLETED":
                # Return cached sanitized metadata
                return existing_saga.response_metadata

            if existing_saga.status == "PENDING":
                now = datetime.now(timezone.utc)
                last_updated = existing_saga.updated_at or existing_saga.created_at
                age_seconds = (now - last_updated).total_seconds() if last_updated else 0
                if age_seconds < 15:
                    raise HTTPException(
                        status_code=status.HTTP_409_CONFLICT,
                        detail="El registro con esta clave de idempotencia se encuentra en proceso. Intente nuevamente en unos instantes."
                    )

            # Re-use existing_saga for retries without duplicate key error
            saga = existing_saga
            saga.status = "PENDING"
            saga.current_step = "INITIALIZING"
            saga.retry_count += 1
            saga.error_detail = None
            saga.updated_at = datetime.now(timezone.utc)
            self.db.commit()
        else:
            # 2. Record new Saga in PENDING state
            saga = RegistrationSaga(
                idempotency_key=idempotency_key,
                request_fingerprint_sha256=fingerprint,
                status="PENDING",
                current_step="INITIALIZING",
                sanitized_request_payload=sanitized_payload,
            )
            self.db.add(saga)
            self.db.commit()
            self.db.refresh(saga)

        user_id = None
        professional_id = None
        clinic_id = None
        subscription_id = None

        try:
            with httpx.Client(timeout=10.0) as client:
                # -------------------------------------------------------------
                # STEP 1: Identity Service - Create Pending Account
                # -------------------------------------------------------------
                saga.current_step = "CREATING_IDENTITY"
                self.db.commit()

                identity_resp = client.post(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/users",
                    headers=self.headers,
                    json={"email": email, "password": password, "role": "DENTIST"}
                )
                if identity_resp.status_code != 201:
                    detail = identity_resp.json().get("detail", "Error al crear cuenta de usuario.")
                    raise HTTPException(status_code=identity_resp.status_code, detail=detail)

                user_data = identity_resp.json()
                user_id = uuid.UUID(user_data["id"])
                saga.user_id = user_id
                saga.current_step = "IDENTITY_CREATED"
                self.db.commit()

                # -------------------------------------------------------------
                # STEP 2: Professional Service - Create Profile & Upload Doc
                # -------------------------------------------------------------
                saga.current_step = "CREATING_PROFESSIONAL"
                self.db.commit()

                files = None
                if credential_file and credential_file.filename:
                    credential_file.file.seek(0)
                    file_content = credential_file.file.read()
                    files = {
                        "credential_file": (
                            credential_file.filename,
                            file_content,
                            credential_file.content_type or "application/octet-stream",
                        )
                    }

                data = {
                    "user_id": str(user_id),
                    "first_name": first_name,
                    "last_name": last_name,
                    "cop_number": cop_number,
                    "phone": phone or "",
                    "consent_version": consent_version,
                }

                prof_resp = client.post(
                    f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals",
                    headers=self.headers,
                    data=data,
                    files=files,
                )
                if prof_resp.status_code != 201:
                    detail = prof_resp.json().get("detail", "Error al registrar perfil profesional.")
                    raise HTTPException(status_code=prof_resp.status_code, detail=detail)

                prof_data = prof_resp.json()
                professional_id = uuid.UUID(prof_data["id"])
                saga.professional_id = professional_id
                saga.current_step = "PROFESSIONAL_CREATED"
                self.db.commit()

                # -------------------------------------------------------------
                # STEP 3: Clinic Service - Create Clinic & Schedules
                # -------------------------------------------------------------
                saga.current_step = "CREATING_CLINIC"
                self.db.commit()

                clinic_payload = {
                    "professional_id": str(professional_id),
                    "name": clinic_name,
                    "address": clinic_address,
                    "city": clinic_city,
                    "district": clinic_district,
                    "reference": clinic_reference,
                    "latitude": clinic_latitude,
                    "longitude": clinic_longitude,
                    "schedules": schedules_list,
                    "special_schedules": special_schedules_list or [],
                }

                clinic_resp = client.post(
                    f"{settings.CLINIC_SERVICE_URL}/internal/clinics",
                    headers=self.headers,
                    json=clinic_payload,
                )
                if clinic_resp.status_code != 201:
                    detail = clinic_resp.json().get("detail", "Error al registrar datos de la clínica.")
                    raise HTTPException(status_code=clinic_resp.status_code, detail=detail)

                clinic_data = clinic_resp.json()
                clinic_id = uuid.UUID(clinic_data["id"])
                saga.clinic_id = clinic_id
                saga.current_step = "CLINIC_CREATED"
                self.db.commit()

                # -------------------------------------------------------------
                # STEP 4: Subscription Service - Activate Trial Plan
                # -------------------------------------------------------------
                saga.current_step = "ACTIVATING_SUBSCRIPTION"
                self.db.commit()

                sub_resp = client.post(
                    f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/trial",
                    headers=self.headers,
                    json={"user_id": str(user_id), "plan_code": "TRIAL"},
                )
                if sub_resp.status_code != 201:
                    detail = sub_resp.json().get("detail", "Error al activar periodo de prueba.")
                    raise HTTPException(status_code=sub_resp.status_code, detail=detail)

                sub_data = sub_resp.json()
                subscription_id = uuid.UUID(sub_data["id"])
                saga.subscription_id = subscription_id
                saga.current_step = "SUBSCRIPTION_ACTIVATED"
                self.db.commit()

                # -------------------------------------------------------------
                # STEP 5: Identity Service - Activate User Account
                # -------------------------------------------------------------
                saga.current_step = "ACTIVATING_USER"
                self.db.commit()

                act_resp = client.patch(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}/status",
                    headers=self.headers,
                    json={"status": "ACTIVE"},
                )
                if act_resp.status_code != 200:
                    raise HTTPException(status_code=500, detail="Error al activar cuenta de usuario.")

                saga.current_step = "USER_ACTIVATED"

                # -------------------------------------------------------------
                # STEP 6: Successful Completion & Safe Metadata Storage
                # -------------------------------------------------------------
                response_metadata = {
                    "status": "success",
                    "message": "Odontólogo registrado exitosamente y periodo de prueba activado.",
                    "user_id": str(user_id),
                    "email": email.strip().lower(),
                    "professional": prof_data,
                    "clinic": clinic_data,
                    "subscription": sub_data,
                }

                saga.status = "COMPLETED"
                saga.response_metadata = response_metadata
                self.db.commit()

                return response_metadata

        except HTTPException as http_exc:
            clean_detail = format_error_detail(http_exc.detail)
            self._compensate(saga, user_id, professional_id, clinic_id, subscription_id, clean_detail)
            raise HTTPException(status_code=http_exc.status_code, detail=clean_detail)
        except Exception as exc:
            safe_err = "Error interno del sistema durante la orquestación del registro."
            self._compensate(saga, user_id, professional_id, clinic_id, subscription_id, safe_err)
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=safe_err
            )

    def _compensate(
        self,
        saga: RegistrationSaga,
        user_id: Optional[uuid.UUID],
        professional_id: Optional[uuid.UUID],
        clinic_id: Optional[uuid.UUID],
        subscription_id: Optional[uuid.UUID],
        error_msg: Any,
    ):
        clean_error = format_error_detail(error_msg)
        try:
            saga.status = "COMPENSATING"
            saga.error_detail = clean_error
            self.db.commit()
        except Exception:
            self.db.rollback()

        with httpx.Client(timeout=5.0) as client:
            # Compensate Subscription
            if subscription_id:
                try:
                    client.delete(
                        f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/{subscription_id}",
                        headers=self.headers,
                    )
                except Exception:
                    pass

            # Compensate Clinic
            if clinic_id:
                try:
                    client.delete(
                        f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}",
                        headers=self.headers,
                    )
                except Exception:
                    pass

            # Compensate Professional (and cleanup documents)
            if professional_id:
                try:
                    client.delete(
                        f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/{professional_id}",
                        headers=self.headers,
                    )
                except Exception:
                    pass

            # Compensate Identity
            if user_id:
                try:
                    client.delete(
                        f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}",
                        headers=self.headers,
                    )
                except Exception:
                    pass

        try:
            saga.status = "FAILED"
            saga.error_detail = clean_error
            self.db.commit()
        except Exception:
            self.db.rollback()
