from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan Subscription Service"
    SERVICE_PORT: int = 8004
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"
    ALLOW_PAYMENT_SIMULATION: bool = False
    ALLOW_QA_SUBSCRIPTION_SANDBOX: bool = False
    ALLOW_REAL_SUBSCRIPTION_PAYMENTS: bool = False
    TRIAL_DURATION_VALUE: int = 6
    TRIAL_DURATION_UNIT: str = "MONTHS"

    # Mercado Pago Sandbox Integration
    MERCADOPAGO_ENVIRONMENT: str = "test"
    MERCADOPAGO_PUBLIC_KEY: str = ""
    MERCADOPAGO_ACCESS_TOKEN: str = ""
    MERCADOPAGO_WEBHOOK_SECRET: str = ""

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
