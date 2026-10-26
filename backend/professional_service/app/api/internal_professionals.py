import re
import uuid
from datetime import datetime, timezone
from typing import Optional
from fastapi import APIRouter, Depends, Form, UploadFile, File, HTTPException, status
from sqlalchemy.orm import Session
from app.core.database import SessionLocal
from app.core.config import settings
from app.core.dependencies import verify_internal_token
from app.models.professional import Professional, CredentialDocument
from app.schemas.professional import ProfessionalResponse, DocumentResponse, ProfessionalUpdateRequest
from app.services.storage import validate_and_save_credential_file, delete_credential_file

router = APIRouter(prefix="/internal", tags=["Internal Professional"], dependencies=[Depends(verify_internal_token)])


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


@router.post("/professionals", response_model=ProfessionalResponse, status_code=status.HTTP_201_CREATED)
def create_professional_internal(
    user_id: uuid.UUID = Form(...),
    first_name: str = Form(...),
    last_name: str = Form(...),
    cop_number: str = Form(...),
    phone: Optional[str] = Form(None),
    consent_version: Optional[str] = Form("1.0"),
    credential_file: Optional[UploadFile] = File(None),
    db: Session = Depends(get_db),
):
    first_name = first_name.strip()
    last_name = last_name.strip()
    cop_number = cop_number.strip()

    if not first_name or not last_name:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Nombres y apellidos son obligatorios."
        )

    # 1. Validate COP format against configurable regex
    cop_regex = settings.COP_VALIDATION_REGEX
    if not re.match(cop_regex, cop_number):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"El número de colegiatura COP '{cop_number}' no tiene un formato válido (debe contener entre 4 y 6 dígitos numéricos)."
        )

    # 2. Check COP uniqueness
    existing_cop = db.query(Professional).filter(Professional.cop_number == cop_number).first()
    if existing_cop:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"El número de colegiatura COP '{cop_number}' ya se encuentra registrado."
        )

    # 3. Check User ID uniqueness in professional service
    existing_user = db.query(Professional).filter(Professional.user_id == user_id).first()
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="El usuario ya tiene un perfil profesional asociado."
        )

    # 4. Handle credential file if provided
    doc_record = None
    if credential_file and credential_file.filename:
        orig_name, mime_type, size, storage_key, sha256 = validate_and_save_credential_file(credential_file)
        doc_record = CredentialDocument(
            original_filename=orig_name,
            mime_type=mime_type,
            file_size_bytes=size,
            storage_key=storage_key,
            sha256_checksum=sha256,
        )

    prof = Professional(
        user_id=user_id,
        first_name=first_name,
        last_name=last_name,
        cop_number=cop_number,
        phone=phone.strip() if phone else None,
        status="REGISTERED",
        consent_version=consent_version.strip() if consent_version else "1.0",
        consent_accepted_at=datetime.now(timezone.utc),
    )
    if doc_record:
        prof.credential_documents.append(doc_record)

    db.add(prof)
    db.commit()
    db.refresh(prof)

    resp = ProfessionalResponse.from_orm(prof)
    if prof.credential_documents:
        resp.document = DocumentResponse.from_orm(prof.credential_documents[0])
    return resp


@router.get("/professionals/{professional_id}", response_model=ProfessionalResponse)
def get_professional_internal(professional_id: uuid.UUID, db: Session = Depends(get_db)):
    prof = db.query(Professional).filter(Professional.id == professional_id).first()
    if not prof:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Professional not found")
    resp = ProfessionalResponse.from_orm(prof)
    if prof.credential_documents:
        resp.document = DocumentResponse.from_orm(prof.credential_documents[0])
    return resp


@router.get("/professionals/by-user/{user_id}", response_model=ProfessionalResponse)
def get_professional_by_user_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):
    prof = db.query(Professional).filter(Professional.user_id == user_id).first()
    if not prof:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Professional profile not found for user")
    resp = ProfessionalResponse.from_orm(prof)
    if prof.credential_documents:
        resp.document = DocumentResponse.from_orm(prof.credential_documents[0])
    return resp


@router.put("/professionals/by-user/{user_id}", response_model=ProfessionalResponse)
def update_professional_by_user_internal(user_id: uuid.UUID, payload: ProfessionalUpdateRequest, db: Session = Depends(get_db)):
    """HU0062: Actualizar perfil profesional, especialidad y datos visibles"""
    prof = db.query(Professional).filter(Professional.user_id == user_id).first()
    if not prof:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Professional profile not found for user")

    if payload.first_name is not None:
        val = payload.first_name.strip()
        if not val:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="El nombre es obligatorio y no puede estar vacío.")
        prof.first_name = val

    if payload.last_name is not None:
        val = payload.last_name.strip()
        if not val:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="El apellido es obligatorio y no puede estar vacío.")
        prof.last_name = val

    if payload.specialty is not None:
        val = payload.specialty.strip()
        if not val:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="La especialidad no puede estar vacía.")
        prof.specialty = val

    if payload.phone is not None:
        prof.phone = payload.phone.strip() if payload.phone else None

    if payload.secondary_phone is not None:
        prof.secondary_phone = payload.secondary_phone.strip() if payload.secondary_phone else None

    if payload.bio is not None:
        prof.bio = payload.bio.strip() if payload.bio else None

    if payload.profile_photo_url is not None:
        prof.profile_photo_url = payload.profile_photo_url.strip() if payload.profile_photo_url else None

    if payload.email_visible is not None:
        prof.email_visible = payload.email_visible

    if payload.phone_visible is not None:
        prof.phone_visible = payload.phone_visible

    prof.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(prof)

    resp = ProfessionalResponse.from_orm(prof)
    if prof.credential_documents:
        resp.document = DocumentResponse.from_orm(prof.credential_documents[0])
    return resp


@router.delete("/professionals/{professional_id}", status_code=status.HTTP_200_OK)
def delete_professional_internal(professional_id: uuid.UUID, db: Session = Depends(get_db)):
    """Compensating action: Idempotently delete professional and remove physical documents"""
    prof = db.query(Professional).filter(Professional.id == professional_id).first()
    if prof:
        for doc in prof.credential_documents:
            delete_credential_file(doc.storage_key)
        db.delete(prof)
        db.commit()
    return {"status": "success", "message": "Professional deleted or already absent"}
