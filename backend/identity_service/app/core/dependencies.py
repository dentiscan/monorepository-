from fastapi import Header, HTTPException, status
from app.core.config import settings


def verify_internal_token(x_internal_service_key: str = Header(..., alias="X-Internal-Service-Key")):
    if not settings.INTERNAL_SERVICE_SECRET or x_internal_service_key != settings.INTERNAL_SERVICE_SECRET:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Forbidden: Invalid or missing internal service key"
        )
