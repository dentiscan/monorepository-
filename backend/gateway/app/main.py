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
from app.api.v1.devices import router as devices_router
from app.api.v1.patient_payments import router as patient_payments_router
from app.api.v1.webhooks import router as webhooks_router
from app.api.v1.intraoral import router as intraoral_router
from app.api.v1.patient_3d_model import router as patient_3d_model_router

app = FastAPI(
    title=settings.PROJECT_NAME,
    version="1.0.0",
    docs_url="/docs",
    openapi_url="/openapi.json",
    description="API Gateway y Coordinador de Registro Odontológico para DentiScan (HU0002)",
)

# CORS configuration: strict explicit origins in Cloud/HTTPS, permissive locally when unset
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.get_cors_allowed_origins(),
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(registration_router)
app.include_router(auth_router)
app.include_router(patients_router)
app.include_router(radiographs_router)
app.include_router(intraoral_router)
app.include_router(procedures_router)
app.include_router(budgets_router)
app.include_router(appointments_router)
app.include_router(communications_router)
app.include_router(finances_router)
app.include_router(subscriptions_router)
app.include_router(account_router)
app.include_router(devices_router)
app.include_router(patient_payments_router)
app.include_router(webhooks_router)
app.include_router(patient_3d_model_router)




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
            "experimental_5ia_qa_guard": settings.get_experimental_5ia_guard_status(),
            "cloud_research_5ia_guard": settings.get_cloud_research_5ia_guard_status(),
            "downstream_services": downstream_health,
            "version": "1.0.0",
        },
    )
