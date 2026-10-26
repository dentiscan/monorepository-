from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan Professional Service"
    SERVICE_PORT: int = 8002
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"
    COP_VALIDATION_REGEX: str = "^[0-9]{4,6}$"
    STORAGE_PATH: str = "/app/storage/credentials"

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
