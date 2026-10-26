from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan API Gateway"
    SERVICE_PORT: int = 8000
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    JWT_SECRET_KEY: str = "change_me_in_env_local"
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"

    # Internal Microservices Base URLs
    IDENTITY_SERVICE_URL: str = "http://identity-service:8001"
    PROFESSIONAL_SERVICE_URL: str = "http://professional-service:8002"
    CLINIC_SERVICE_URL: str = "http://clinic-service:8003"
    SUBSCRIPTION_SERVICE_URL: str = "http://subscription-service:8004"

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
