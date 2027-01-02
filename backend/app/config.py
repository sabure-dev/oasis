import json
from pathlib import Path
from typing import Annotated

from pydantic import field_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict

PROJECT_ROOT = Path(__file__).parent.parent
ENV_FILE_PATH = PROJECT_ROOT / ".env"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=ENV_FILE_PATH,
        env_file_encoding="utf-8"
    )

    DATABASE_URL: str

    @field_validator("DATABASE_URL", mode="before")
    @classmethod
    def normalize_database_url(cls, v: str) -> str:
        if isinstance(v, str):
            url = v
            if url.startswith("postgres://"):
                url = "postgresql+asyncpg://" + url[len("postgres://"):]
            elif url.startswith("postgresql://"):
                url = "postgresql+asyncpg://" + url[len("postgresql://"):]
            # asyncpg uses `ssl=require` instead of libpq's `sslmode=require`.
            if "postgresql+asyncpg://" in url:
                url = url.replace("sslmode=", "ssl=")
                if ("supabase.co" in url or "supabase.com" in url) and "ssl=" not in url:
                    sep = "&" if "?" in url else "?"
                    url = f"{url}{sep}ssl=require"
            return url
        return v

    REDIS_URL: str = "redis://localhost:6379"

    INTERNET_ARCHIVE_BASE_URL: str = "https://archive.org"
    CORS_ORIGINS: Annotated[list[str], NoDecode] = ["*"]

    @field_validator("CORS_ORIGINS", mode="before")
    @classmethod
    def parse_cors_origins(cls, v):
        if isinstance(v, list):
            return [str(x).strip() for x in v if str(x).strip()] or ["*"]
        if isinstance(v, str):
            raw = v.strip()
            if not raw:
                return ["*"]
            if raw.startswith("["):
                try:
                    parsed = json.loads(raw)
                    if isinstance(parsed, list):
                        return [str(x).strip() for x in parsed if str(x).strip()] or ["*"]
                except Exception:
                    pass
            return [item.strip() for item in raw.split(",") if item.strip()] or ["*"]
        return v

    SECRET_KEY: str
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 30
    REFRESH_TOKEN_EXPIRE_DAYS: int = 30

    SMTP_HOST: str = "smtp.gmail.com"
    SMTP_PORT: int = 465
    SMTP_USER: str = ""
    SMTP_PASSWORD: str = ""

    # HTTPS email provider (works on Render Free where SMTP ports 25/465/587 are blocked)
    BREVO_API_KEY: str = ""
    EMAIL_FROM: str = ""
    EMAIL_FROM_NAME: str = "Oasis"

    FRONTEND_URL: str = "http://localhost:8085"
    BACKEND_PUBLIC_URL: str = "http://localhost:8000"

    GOOGLE_CLIENT_ID: str = ""
    GOOGLE_CLIENT_SECRET: str = ""
    GITHUB_CLIENT_ID: str = ""
    GITHUB_CLIENT_SECRET: str = ""


settings = Settings()
