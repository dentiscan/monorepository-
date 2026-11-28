from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "DentiScan Professional Service"
    SERVICE_PORT: int = 8002
    ENVIRONMENT: str = "development"
    DATABASE_URL: str
    INTERNAL_SERVICE_SECRET: str = "change_me_in_env_local"
    COP_VALIDATION_REGEX: str = "^[0-9]{4,6}$"
    STORAGE_PATH: str = "/app/storage/credentials"
    STORAGE_BACKEND: str = "local"
    S3_BUCKET: str = ""
    S3_PREFIX: str = "dentiscan"
    AWS_REGION: str = "us-east-1"
    S3_ENDPOINT_URL: str = ""
    S3_SSE_MODE: str = "AES256"
    S3_KMS_KEY_ID: str = ""
    S3_PRESIGNED_TTL_SECONDS: int = 300

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
