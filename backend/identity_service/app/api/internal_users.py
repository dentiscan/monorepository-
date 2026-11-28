import hashlib
import secrets
import uuid
from datetime import datetime, timezone, timedelta
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import case
from sqlalchemy.orm import Session
from app.core.database import SessionLocal
from app.core.dependencies import verify_internal_token
from app.core.security import hash_password, verify_password, create_access_token, generate_refresh_token
from app.models.user import User, RefreshToken, PatientProfile, PasswordResetOTP, UserPreference
from app.schemas.user import (
    UserCreateInternal,
    UserStatusUpdateInternal,
    UserResponseInternal,
    LoginRequestInternal,
    LoginResponseInternal,
    PatientRegisterInternal,
    PatientRegisterResponseInternal,
    PatientProfileResponseInternal,
    PatientProfileUpdateInternal,
    LinkPatientClinicInternal,
    UpdatePatientClinicalStatusInternal,
    RequestOTPInternal,
    RequestOTPResponseInternal,
    VerifyOTPInternal,
    VerifyOTPResponseInternal,
    ResetPasswordInternal,
    ResetPasswordResponseInternal,
    ChangePasswordInternal,
    ChangePasswordResponseInternal,
    RefreshTokenRequestInternal,
    RefreshTokenResponseInternal,
    SessionStatusResponseInternal,
    UserPreferencesResponseInternal,
    UserPreferencesUpdateRequestInternal,
)

router = APIRouter(prefix="/internal", tags=["Internal Identity"], dependencies=[Depends(verify_internal_token)])


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


@router.post("/users", response_model=UserResponseInternal, status_code=status.HTTP_201_CREATED)
def create_user_internal(payload: UserCreateInternal, db: Session = Depends(get_db)):
    normalized_email = payload.email.strip().lower()
    existing = db.query(User).filter(User.email == normalized_email).first()
    if existing:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Correo ya registrado"
        )

    hashed_pw = hash_password(payload.password)
    user = User(
        email=normalized_email,
        password_hash=hashed_pw,
        role=payload.role,
        status="PENDING_SETUP",
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@router.post("/patients", response_model=PatientRegisterResponseInternal, status_code=status.HTTP_201_CREATED)
def create_patient_internal(payload: PatientRegisterInternal, db: Session = Depends(get_db)):
    # 1. Validation: Consent
    if not payload.consent_accepted:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Debe aceptar el consentimiento informado y política de privacidad (Ley N° 29733)."
        )

    # 2. Validation: Duplicate Email (CA3)
    normalized_email = payload.email.strip().lower()
    existing = db.query(User).filter(User.email == normalized_email).first()
    if existing:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Correo ya registrado"
        )

    # 3. Create User with role PATIENT and status ACTIVE (CA1)
    hashed_pw = hash_password(payload.password)
    user = User(
        email=normalized_email,
        password_hash=hashed_pw,
        role="PATIENT",
        status="ACTIVE",
    )
    db.add(user)
    db.flush()  # Flush to get user.id

    # 4. Create PatientProfile
    fn = payload.first_name.strip() if payload.first_name else None
    ln = payload.last_name.strip() if payload.last_name else None
    full = payload.full_name.strip()
    if fn and ln:
        full = f"{fn} {ln}".strip()

    patient = PatientProfile(
        user_id=user.id,
        full_name=full,
        first_name=fn,
        last_name=ln,
        phone=payload.phone.strip() if payload.phone else None,
        clinic_id=payload.clinic_id,
        clinic_name=payload.clinic_name.strip() if payload.clinic_name else None,
        notes=payload.notes.strip() if payload.notes else None,
        consent_accepted=True,
        consent_version=payload.consent_version,
        consent_accepted_at=datetime.now(timezone.utc),
    )
    db.add(patient)
    db.flush()

    # 5. Generate secure encrypted JWT access token (CA4)
    token_data = {
        "sub": str(user.id),
        "email": user.email,
        "role": user.role,
        "status": user.status,
        "token_version": user.token_version or 1,
    }
    access_token = create_access_token(token_data)
    raw_refresh_token, token_hash, expires_at = generate_refresh_token()

    rt_record = RefreshToken(
        user_id=user.id,
        token_hash=token_hash,
        expires_at=expires_at,
    )
    db.add(rt_record)
    db.commit()
    db.refresh(user)
    db.refresh(patient)

    return {
        "user": user,
        "patient": patient,
        "access_token": access_token,
        "refresh_token": raw_refresh_token,
        "token_type": "bearer",
    }


@router.get("/patients/by-user/{user_id}", response_model=PatientProfileResponseInternal)
def get_patient_by_user_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    patient = db.query(PatientProfile).filter(PatientProfile.user_id == user_id).first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Perfil de paciente no encontrado")
    return patient


@router.put("/patients/by-user/{user_id}", response_model=PatientProfileResponseInternal)
def update_patient_by_user_internal(
    user_id: uuid.UUID,
    payload: PatientProfileUpdateInternal,
    db: Session = Depends(get_db),
):
    patient = db.query(PatientProfile).filter(PatientProfile.user_id == user_id).first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Perfil de paciente no encontrado")

    if payload.first_name is not None:
        patient.first_name = payload.first_name.strip()
    if payload.last_name is not None:
        patient.last_name = payload.last_name.strip()

    if payload.first_name is not None or payload.last_name is not None:
        fn = patient.first_name or ""
        ln = patient.last_name or ""
        full = f"{fn} {ln}".strip()
        if full:
            patient.full_name = full
    elif payload.full_name is not None:
        patient.full_name = payload.full_name.strip()

    if payload.phone is not None:
        patient.phone = payload.phone.strip() if payload.phone else None
    if payload.profile_photo_url is not None:
        patient.profile_photo_url = payload.profile_photo_url.strip() if payload.profile_photo_url else None

    patient.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(patient)
    return patient


@router.get("/patients/{patient_id}", response_model=PatientProfileResponseInternal)
def get_patient_by_id_internal(patient_id: uuid.UUID, db: Session = Depends(get_db)):
    """Obtener el perfil de un paciente por su id de perfil o su id de usuario."""
    patient = db.query(PatientProfile).filter(
        (PatientProfile.id == patient_id) | (PatientProfile.user_id == patient_id)
    ).first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado")
    return patient



@router.get("/patients/by-clinic/{clinic_id}", response_model=List[PatientProfileResponseInternal])
def get_patients_by_clinic_internal(
    clinic_id: uuid.UUID,
    search: Optional[str] = None,
    priority: Optional[str] = None,
    treatment_status: Optional[str] = None,
    payment_status: Optional[str] = None,
    order_by: Optional[str] = "name_asc",
    db: Session = Depends(get_db),
):
    """HU0026, HU0050, HU0051: Directorio, búsqueda y filtros clínicos de pacientes por clínica."""
    query = db.query(PatientProfile).filter(PatientProfile.clinic_id == clinic_id)
    if search and search.strip():
        clean_search = f"%{search.strip()}%"
        query = query.filter(PatientProfile.full_name.ilike(clean_search))
    if priority and priority != "ALL":
        query = query.filter(PatientProfile.priority == priority)
    if treatment_status and treatment_status != "ALL":
        query = query.filter(PatientProfile.treatment_status == treatment_status)
    if payment_status and payment_status != "ALL":
        query = query.filter(PatientProfile.payment_status == payment_status)

    if order_by == "priority_desc":
        # Prioridad Alta -> Media -> Normal
        query = query.order_by(
            case(
                (PatientProfile.priority == "ALTA", 1),
                (PatientProfile.priority == "MEDIA", 2),
                (PatientProfile.priority == "NORMAL", 3),
                else_=4
            ),
            PatientProfile.full_name.asc()
        )
    elif order_by == "recent_desc":
        query = query.order_by(PatientProfile.created_at.desc())
    else:
        # HU0026 CA4: Orden alfabético A-Z por defecto
        query = query.order_by(PatientProfile.full_name.asc())

    return query.all()


@router.patch("/patients/{patient_id}/status", response_model=PatientProfileResponseInternal)
def patch_patient_clinical_status_internal(
    patient_id: uuid.UUID,
    payload: UpdatePatientClinicalStatusInternal,
    db: Session = Depends(get_db),
):
    """Actualización manual del odontólogo para prioridad, tratamiento y finanzas (sin IA ficticia)."""
    patient = db.query(PatientProfile).filter(PatientProfile.id == patient_id).first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Perfil de paciente no encontrado")

    if payload.priority:
        patient.priority = payload.priority
    if payload.treatment_status:
        patient.treatment_status = payload.treatment_status
    if payload.payment_status:
        patient.payment_status = payload.payment_status
    if payload.notes is not None:
        patient.notes = payload.notes
    patient.updated_at = datetime.now(timezone.utc)

    db.commit()
    db.refresh(patient)
    return patient


@router.post("/patients/{patient_id}/link-clinic", response_model=PatientProfileResponseInternal)
def link_patient_to_clinic_internal(
    patient_id: uuid.UUID,
    payload: LinkPatientClinicInternal,
    db: Session = Depends(get_db),
):
    """Vinculación atómica del paciente a la clínica tras canje de invitación."""
    patient = db.query(PatientProfile).filter(PatientProfile.id == patient_id).first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Perfil de paciente no encontrado")

    patient.clinic_id = payload.clinic_id
    patient.clinic_name = payload.clinic_name
    if payload.notes:
        patient.notes = payload.notes
    patient.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(patient)
    return patient


@router.patch("/users/{user_id}/status", response_model=UserResponseInternal)
def update_user_status_internal(user_id: uuid.UUID, payload: UserStatusUpdateInternal, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    user.status = payload.status
    user.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(user)
    return user


@router.get("/users/{user_id}", response_model=UserResponseInternal)
def get_user_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    return user


@router.delete("/users/{user_id}", status_code=status.HTTP_200_OK)
def delete_user_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    """Compensating action: Idempotently delete user if exists"""
    user = db.query(User).filter(User.id == user_id).first()
    if user:
        db.delete(user)
        db.commit()
    return {"status": "success", "message": "User deleted or already absent"}


@router.post("/auth/verify-credentials", response_model=LoginResponseInternal)
def verify_credentials_internal(payload: LoginRequestInternal, db: Session = Depends(get_db)):
    now = datetime.now(timezone.utc)
    normalized_email = payload.email.strip().lower()
    user = db.query(User).filter(User.email == normalized_email).first()
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Credenciales inválidas o incorrectas."
        )

    # Check temporal lockout (HU0003 - CA3)
    if user.locked_until:
        if user.locked_until > now:
            remaining_mins = max(1, int((user.locked_until - now).total_seconds() / 60))
            raise HTTPException(
                status_code=status.HTTP_423_LOCKED,
                detail=f"Cuenta bloqueada temporalmente por seguridad tras 3 intentos fallidos consecutivos. Intente en {remaining_mins} minutos."
            )
        else:
            # Lockout expired, auto-unlock
            user.locked_until = None
            user.failed_login_attempts = 0
            if user.status == "LOCKED":
                user.status = "ACTIVE"
            db.commit()

    # Verify password (HU0003 - CA2)
    if not verify_password(payload.password, user.password_hash):
        user.failed_login_attempts = (user.failed_login_attempts or 0) + 1
        if user.failed_login_attempts >= 3:
            user.locked_until = now + timedelta(minutes=15)
            user.status = "LOCKED"
            db.commit()
            raise HTTPException(
                status_code=status.HTTP_423_LOCKED,
                detail="Cuenta bloqueada temporalmente por seguridad tras 3 intentos fallidos consecutivos. Intente en 15 minutos."
            )
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Credenciales inválidas o incorrectas. Intentos fallidos: {user.failed_login_attempts}/3."
        )

    # Password correct -> Reset failed attempts
    user.failed_login_attempts = 0
    user.locked_until = None
    if user.status == "LOCKED":
        user.status = "ACTIVE"

    if user.status != "ACTIVE":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"No se puede iniciar sesión con estado '{user.status}'."
        )

    # Generate Access Token & Refresh Token (HU0003 - CA4)
    token_data = {
        "sub": str(user.id),
        "email": user.email,
        "role": user.role,
        "status": user.status,
        "token_version": user.token_version or 1,
    }
    access_token = create_access_token(token_data)
    raw_refresh_token, token_hash, expires_at = generate_refresh_token()

    rt_record = RefreshToken(
        user_id=user.id,
        token_hash=token_hash,
        expires_at=expires_at,
    )
    db.add(rt_record)
    db.commit()
    db.refresh(user)

    return {
        "access_token": access_token,
        "refresh_token": raw_refresh_token,
        "token_type": "bearer",
        "user": user,
    }


@router.post("/auth/request-otp", response_model=RequestOTPResponseInternal)
def request_otp_internal(payload: RequestOTPInternal, db: Session = Depends(get_db)):
    now = datetime.now(timezone.utc)
    normalized_email = payload.email.strip().lower()
    user = db.query(User).filter(User.email == normalized_email).first()

    # Check if there is an active lockout on this email (CA4)
    existing_lock = (
        db.query(PasswordResetOTP)
        .filter(PasswordResetOTP.email == normalized_email, PasswordResetOTP.locked_until > now)
        .order_by(PasswordResetOTP.created_at.desc())
        .first()
    )
    if existing_lock and existing_lock.locked_until:
        remaining_mins = max(1, int((existing_lock.locked_until - now).total_seconds() / 60))
        raise HTTPException(
            status_code=status.HTTP_423_LOCKED,
            detail=f"Recuperación bloqueada temporalmente por 5 intentos fallidos consecutivos. Intente en {remaining_mins} minutos.",
        )

    if not user:
        # Privacy-safe generic response
        return {
            "status": "success",
            "message": "Si el correo está registrado, se ha enviado un código de verificación de 6 dígitos.",
            "email": normalized_email,
            "dev_otp": None,
            "expires_in_minutes": 15,
        }

    # Generate 6-digit OTP (CA1/CA3)
    otp_code = f"{secrets.randbelow(900000) + 100000}"
    otp_hash = hashlib.sha256(otp_code.encode()).hexdigest()
    expires_at = now + timedelta(minutes=15)

    # Invalidate previous unused OTPs for this user
    db.query(PasswordResetOTP).filter(
        PasswordResetOTP.user_id == user.id,
        PasswordResetOTP.is_used == False,
    ).update({"is_used": True})

    otp_record = PasswordResetOTP(
        user_id=user.id,
        email=normalized_email,
        otp_hash=otp_hash,
        otp_code_dev=otp_code,
        expires_at=expires_at,
        is_used=False,
    )
    db.add(otp_record)
    db.commit()

    return {
        "status": "success",
        "message": "Código de verificación de 6 dígitos enviado.",
        "email": normalized_email,
        "dev_otp": otp_code,
        "expires_in_minutes": 15,
    }


@router.post("/auth/verify-otp", response_model=VerifyOTPResponseInternal)
def verify_otp_internal(payload: VerifyOTPInternal, db: Session = Depends(get_db)):
    now = datetime.now(timezone.utc)
    normalized_email = payload.email.strip().lower()

    # Check for active lockout (CA4)
    active_lock = (
        db.query(PasswordResetOTP)
        .filter(PasswordResetOTP.email == normalized_email, PasswordResetOTP.locked_until > now)
        .order_by(PasswordResetOTP.created_at.desc())
        .first()
    )
    if active_lock and active_lock.locked_until:
        remaining_mins = max(1, int((active_lock.locked_until - now).total_seconds() / 60))
        raise HTTPException(
            status_code=status.HTTP_423_LOCKED,
            detail=f"Recuperación bloqueada temporalmente por 5 intentos fallidos consecutivos. Intente en {remaining_mins} minutos.",
        )

    # Retrieve most recent unused OTP for this email
    otp_record = (
        db.query(PasswordResetOTP)
        .filter(
            PasswordResetOTP.email == normalized_email,
            PasswordResetOTP.is_used == False,
        )
        .order_by(PasswordResetOTP.created_at.desc())
        .first()
    )

    if not otp_record or otp_record.expires_at < now:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El código de verificación ha expirado o no es válido. Solicite un nuevo código.",
        )

    # Verify OTP hash
    input_hash = hashlib.sha256(payload.otp.strip().encode()).hexdigest()
    if input_hash != otp_record.otp_hash:
        otp_record.failed_attempts += 1
        if otp_record.failed_attempts >= 5:
            otp_record.locked_until = now + timedelta(minutes=15)
            db.commit()
            raise HTTPException(
                status_code=status.HTTP_423_LOCKED,
                detail="Acceso temporalmente bloqueado tras 5 intentos erróneos. Por seguridad, intente en 15 minutos.",
            )
        db.commit()
        remaining = 5 - otp_record.failed_attempts
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Código de verificación incorrecto. Intentos restantes: {remaining}.",
        )

    # OTP verified! Generate single-use reset token
    reset_token = f"rst_{secrets.token_urlsafe(32)}"
    otp_record.reset_token = reset_token
    db.commit()

    return {
        "status": "success",
        "message": "Código verificado correctamente.",
        "reset_token": reset_token,
        "email": normalized_email,
    }


@router.post("/auth/reset-password", response_model=ResetPasswordResponseInternal)
def reset_password_internal(payload: ResetPasswordInternal, db: Session = Depends(get_db)):
    now = datetime.now(timezone.utc)
    normalized_email = payload.email.strip().lower()

    otp_record = (
        db.query(PasswordResetOTP)
        .filter(
            PasswordResetOTP.email == normalized_email,
            PasswordResetOTP.reset_token == payload.reset_token,
            PasswordResetOTP.is_used == False,
        )
        .first()
    )

    if not otp_record or otp_record.expires_at < now:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El token de recuperación ha expirado o no es válido. Solicite un nuevo código.",
        )

    # Validate password length (CA1)
    if len(payload.new_password) < 8:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La nueva contraseña debe tener al menos 8 caracteres.",
        )

    user = db.query(User).filter(User.id == otp_record.user_id).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Usuario no encontrado.")

    # Hash new password with Argon2id (CA1)
    new_hash = hash_password(payload.new_password)
    user.password_hash = new_hash
    user.failed_login_attempts = 0
    user.locked_until = None
    if user.status == "LOCKED":
        user.status = "ACTIVE"
    user.token_version = (user.token_version or 1) + 1
    user.updated_at = now

    # Mark OTP as consumed
    otp_record.is_used = True
    otp_record.reset_token = None

    # Revoke existing refresh tokens for security
    db.query(RefreshToken).filter(RefreshToken.user_id == user.id).update({"revoked": True})

    db.commit()

    return {
        "status": "success",
        "message": "Contraseña actualizada exitosamente.",
    }


@router.get("/auth/session-status/{user_id}", response_model=SessionStatusResponseInternal)
def get_session_status_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Usuario no encontrado.")
    return {
        "user_id": user.id,
        "status": user.status,
        "token_version": user.token_version or 1,
    }


@router.post("/auth/revoke-sessions/{user_id}", status_code=status.HTTP_200_OK)
def revoke_sessions_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Usuario no encontrado.")
    user.token_version = (user.token_version or 1) + 1
    user.updated_at = datetime.now(timezone.utc)
    db.query(RefreshToken).filter(RefreshToken.user_id == user.id).update({"revoked": True})
    db.commit()
    db.refresh(user)
    return {
        "status": "success",
        "message": "Todas las sesiones activas han sido revocadas exitosamente.",
        "token_version": user.token_version,
    }


@router.post("/users/{user_id}/change-password", response_model=ChangePasswordResponseInternal)
def change_password_internal(user_id: uuid.UUID, payload: ChangePasswordInternal, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Usuario no encontrado.")
    if not verify_password(payload.old_password, user.password_hash):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="La contraseña actual es incorrecta.")
    if len(payload.new_password) < 8:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="La nueva contraseña debe tener al menos 8 caracteres.")

    user.password_hash = hash_password(payload.new_password)
    user.token_version = (user.token_version or 1) + 1
    user.failed_login_attempts = 0
    user.locked_until = None
    user.updated_at = datetime.now(timezone.utc)
    db.commit()

    new_token = create_access_token(
        data={"sub": str(user.id), "email": user.email, "role": user.role, "token_version": user.token_version}
    )
    return {
        "status": "success",
        "message": "Contraseña actualizada exitosamente.",
        "access_token": new_token,
    }


@router.post("/auth/refresh", response_model=RefreshTokenResponseInternal)
def refresh_token_internal(payload: RefreshTokenRequestInternal, db: Session = Depends(get_db)):
    now = datetime.now(timezone.utc)
    raw_token = payload.refresh_token.strip()
    token_hash = hashlib.sha256(raw_token.encode()).hexdigest()

    rt_record = db.query(RefreshToken).filter(RefreshToken.token_hash == token_hash).first()
    if not rt_record:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token no válido.")

    if rt_record.revoked:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token revocado.")

    if rt_record.expires_at < now:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token expirado.")

    user = db.query(User).filter(User.id == rt_record.user_id).first()
    if not user or user.status != "ACTIVE":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Usuario inactivo o no encontrado.")

    # Rotate refresh token: revoke current, issue new
    rt_record.revoked = True

    new_raw_refresh, new_token_hash, new_expires_at = generate_refresh_token()
    new_rt = RefreshToken(
        user_id=user.id,
        token_hash=new_token_hash,
        expires_at=new_expires_at,
        revoked=False,
    )
    db.add(new_rt)

    # Generate new access token with current token_version
    token_data = {
        "sub": str(user.id),
        "email": user.email,
        "role": user.role,
        "status": user.status,
        "token_version": user.token_version or 1,
    }
    new_access_token = create_access_token(token_data)

    db.commit()

    return {
        "access_token": new_access_token,
        "refresh_token": new_raw_refresh,
        "token_type": "bearer",
    }


# ============================================================================
# User Preferences Endpoints (HU0064)
# ============================================================================

@router.get("/users/{user_id}/preferences", response_model=UserPreferencesResponseInternal)
def get_user_preferences_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    """HU0064: Obtener preferencias del usuario o aprovisionar por defecto"""
    pref = db.query(UserPreference).filter(UserPreference.user_id == user_id).first()
    if not pref:
        now = datetime.now(timezone.utc)
        pref = UserPreference(
            user_id=user_id,
            theme_mode="SYSTEM",
            push_notifications_enabled=True,
            email_notifications_enabled=True,
            appointment_reminders_enabled=True,
            share_anonymous_telemetry=False,
            created_at=now,
            updated_at=now,
        )
        db.add(pref)
        db.commit()
        db.refresh(pref)
    return pref


@router.put("/users/{user_id}/preferences", response_model=UserPreferencesResponseInternal)
def update_user_preferences_internal(user_id: uuid.UUID, payload: UserPreferencesUpdateRequestInternal, db: Session = Depends(get_db)):
    """HU0064: Actualizar preferencias de tema, notificaciones y privacidad"""
    pref = db.query(UserPreference).filter(UserPreference.user_id == user_id).first()
    now = datetime.now(timezone.utc)
    if not pref:
        pref = UserPreference(
            user_id=user_id,
            theme_mode="SYSTEM",
            push_notifications_enabled=True,
            email_notifications_enabled=True,
            appointment_reminders_enabled=True,
            share_anonymous_telemetry=False,
            created_at=now,
            updated_at=now,
        )
        db.add(pref)

    if payload.theme_mode is not None:
        mode = payload.theme_mode.strip().upper()
        if mode not in ("SYSTEM", "LIGHT", "DARK"):
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Modo de tema debe ser SYSTEM, LIGHT o DARK.")
        pref.theme_mode = mode

    if payload.push_notifications_enabled is not None:
        pref.push_notifications_enabled = payload.push_notifications_enabled

    if payload.email_notifications_enabled is not None:
        pref.email_notifications_enabled = payload.email_notifications_enabled

    if payload.appointment_reminders_enabled is not None:
        pref.appointment_reminders_enabled = payload.appointment_reminders_enabled

    if payload.share_anonymous_telemetry is not None:
        pref.share_anonymous_telemetry = payload.share_anonymous_telemetry

    pref.updated_at = now
    db.commit()
    db.refresh(pref)
    return pref


@router.post("/users/{user_id}/preferences/reset", response_model=UserPreferencesResponseInternal)
def reset_user_preferences_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    """HU0064 CA4: Restablecer preferencias a los valores iniciales por defecto"""
    pref = db.query(UserPreference).filter(UserPreference.user_id == user_id).first()
    now = datetime.now(timezone.utc)
    if not pref:
        pref = UserPreference(user_id=user_id, created_at=now)
        db.add(pref)

    pref.theme_mode = "LIGHT"
    pref.push_notifications_enabled = False
    pref.email_notifications_enabled = True
    pref.appointment_reminders_enabled = False
    pref.share_anonymous_telemetry = False
    pref.updated_at = now

    db.commit()
    db.refresh(pref)
    return pref


