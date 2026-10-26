from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan Clinic Service"
    SERVICE_PORT: int = 8003
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
