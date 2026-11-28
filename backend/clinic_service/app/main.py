from fastapi import FastAPI, status
from fastapi.responses import JSONResponse
from app.core.config import settings
from app.core.database import check_db_connection
from app.api.internal_clinics import router as internal_router
from app.api.patient_finances import router as patient_finances_router

app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
    docs_url="/docs",
    openapi_url="/openapi.json",
)

app.include_router(internal_router)
app.include_router(patient_finances_router)


@app.get("/")
def root():
    return {
        "service": "clinic-service",
        "status": "online",
        "environment": settings.ENVIRONMENT,
    }


@app.get("/health")
def health_check():
    db_ok = check_db_connection()
    overall_status = "healthy" if db_ok else "unhealthy"
    status_code = status.HTTP_200_OK if db_ok else status.HTTP_503_SERVICE_UNAVAILABLE

    return JSONResponse(
        status_code=status_code,
        content={
            "status": overall_status,
            "service": "clinic-service",
            "schema": "clinic_schema",
            "database": db_ok,
            "version": "1.0.0",
        },
    )
