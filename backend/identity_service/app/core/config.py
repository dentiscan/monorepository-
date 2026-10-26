from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan Identity Service"
    SERVICE_PORT: int = 8001
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    JWT_SECRET_KEY: str = "change_me_in_env_local"
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
