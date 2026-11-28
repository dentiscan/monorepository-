from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan Clinic Service"
    SERVICE_PORT: int = 8003
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"
    IDENTITY_SERVICE_URL: str = "http://identity-service:8001"
    ALLOW_PAYMENT_SIMULATION: bool = False
    REAL_PAYMENTS_ENABLED: bool = False

    # Culqi Sandbox Integration
    CULQI_ENVIRONMENT: str = "test"
    CULQI_PUBLIC_KEY: str = ""
    CULQI_SECRET_KEY: str = ""
    CULQI_WEBHOOK_SECRET: str = ""

    # Mercado Pago Sandbox Integration
    MERCADOPAGO_ENVIRONMENT: str = "test"
    MERCADOPAGO_PUBLIC_KEY: str = ""
    MERCADOPAGO_ACCESS_TOKEN: str = ""
    MERCADOPAGO_WEBHOOK_SECRET: str = ""

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
