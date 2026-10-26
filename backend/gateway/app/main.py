import httpx
from fastapi import FastAPI, status
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from app.core.config import settings
from app.core.database import check_db_connection
from app.api.v1.registration import router as registration_router
from app.api.v1.auth import router as auth_router
from app.api.v1.patients import router as patients_router
from app.api.v1.radiographs import router as radiographs_router
from app.api.v1.procedures import router as procedures_router
from app.api.v1.budgets import router as budgets_router
from app.api.v1.appointments import router as appointments_router
from app.api.v1.communications import router as communications_router
from app.api.v1.finances import router as finances_router
from app.api.v1.subscriptions import router as subscriptions_router
from app.api.v1.account import router as account_router

app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
    docs_url="/docs",
    openapi_url="/openapi.json",
    description="API Gateway y Coordinador de Registro Odontológico para DentiScan (HU0002)",
)

# CORS configuration for Flutter Web and local development
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(registration_router)
app.include_router(auth_router)
app.include_router(patients_router)
app.include_router(radiographs_router)
app.include_router(procedures_router)
app.include_router(budgets_router)
app.include_router(appointments_router)
app.include_router(communications_router)
app.include_router(finances_router)
app.include_router(subscriptions_router)
app.include_router(account_router)




@app.get("/")
def root():
    return {
        "service": "api-gateway",
        "status": "online",
        "environment": settings.ENVIRONMENT,
        "role": "BFF and Saga Coordinator",
    }


def _ping_service(url: str, timeout_seconds: float = 2.0) -> dict:
    try:
        with httpx.Client(timeout=timeout_seconds) as client:
            resp = client.get(f"{url}/health")
            if resp.status_code == 200:
                data = resp.json()
                return {"reachable": True, "status": data.get("status", "unknown")}
            return {"reachable": True, "status": f"http_{resp.status_code}"}
    except Exception as e:
        return {"reachable": False, "status": "unreachable", "detail": str(e.__class__.__name__)}


@app.get("/health")
def health_check():
    db_ok = check_db_connection()

    downstream_health = {
        "identity_service": _ping_service(settings.IDENTITY_SERVICE_URL),
        "professional_service": _ping_service(settings.PROFESSIONAL_SERVICE_URL),
        "clinic_service": _ping_service(settings.CLINIC_SERVICE_URL),
        "subscription_service": _ping_service(settings.SUBSCRIPTION_SERVICE_URL),
    }

    all_downstream_healthy = all(
        s.get("reachable") and s.get("status") == "healthy"
        for s in downstream_health.values()
    )

    overall_healthy = db_ok and all_downstream_healthy
    status_code = status.HTTP_200_OK if overall_healthy else status.HTTP_503_SERVICE_UNAVAILABLE

    return JSONResponse(
        status_code=status_code,
        content={
            "status": "healthy" if overall_healthy else "degraded",
            "service": "api-gateway",
            "schema": "saga_schema",
            "database": db_ok,
            "downstream_services": downstream_health,
            "version": "1.0.0",
        },
    )
