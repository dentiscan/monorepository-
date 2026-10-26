from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan Subscription Service"
    SERVICE_PORT: int = 8004
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"
    TRIAL_DURATION_VALUE: int = 6
    TRIAL_DURATION_UNIT: str = "MONTHS"

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
