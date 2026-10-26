from fastapi import FastAPI, status
from fastapi.responses import JSONResponse
from app.core.config import settings
from app.core.database import check_db_connection
from app.api.internal_professionals import router as internal_router

app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
    docs_url="/docs",
    openapi_url="/openapi.json",
)

app.include_router(internal_router)


@app.get("/")
def root():
    return {
        "service": "professional-service",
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
            "service": "professional-service",
            "schema": "professional_schema",
            "database": db_ok,
            "version": "1.0.0",
        },
    )
