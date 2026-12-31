from __future__ import annotations

import os
from functools import lru_cache
from pathlib import Path
from pydantic_settings import BaseSettings, SettingsConfigDict


BACKEND_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = BACKEND_DIR.parent
ENV_FILE = BACKEND_DIR / ".env"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=str(ENV_FILE),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "Smart Timetable AI"
    app_env: str = "development"
    host: str = "127.0.0.1"
    port: int = 8000
    timezone: str = "Asia/Kolkata"

    database_url: str = f"sqlite:///{(BACKEND_DIR / 'smart_timetable.db').as_posix()}"

    jwt_secret_key: str = ""
    jwt_algorithm: str = "HS256"
    jwt_expire_minutes: int = 60 * 24 * 7  # 7 days
    credentials_encryption_key: str = ""

    whatsapp_api_version: str = "v21.0"
    whatsapp_access_token: str = ""
    whatsapp_phone_number_id: str = ""
    whatsapp_business_account_id: str = ""
    whatsapp_verify_token: str = ""
    whatsapp_app_secret: str = ""
    whatsapp_test_mode: bool = True
    whatsapp_default_template_name: str = "daily_timetable_reminder"
    whatsapp_default_template_lang: str = "en_US"
    whatsapp_use_template: bool = False

    # SMS Provider (Twilio or generic HTTP gateway)
    sms_provider: str = "twilio"
    sms_test_mode: bool = True
    twilio_account_sid: str = ""
    twilio_auth_token: str = ""
    twilio_from_number: str = ""
    sms_webhook_url: str = ""
    sms_api_key: str = ""

    # Optional Firebase Cloud Messaging (HTTP v1) for instant push notifications
    firebase_service_account_json: str = ""
    firebase_project_id: str = ""

    ai_extraction_api_key: str = ""
    ai_extraction_model: str = "gemini-2.5-flash"

    tesseract_cmd: str = ""

    cors_origins: str = "http://127.0.0.1:8000,http://localhost:8000"
    cron_secret: str = ""
    super_admin_emails: str = "pranavmvelu9659@gmail.com"
    super_admin_name: str = "Super Admin"
    super_admin_password: str = ""
    super_admin_force_reset: bool = False
    max_upload_size_mb: int = 20
    enable_scheduler: bool = True

    @property
    def super_admin_email_set(self) -> set[str]:
        return {e.strip().lower() for e in self.super_admin_emails.split(",") if e.strip()}

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]

    @property
    def uploads_dir(self) -> Path:
        path = BACKEND_DIR / "uploads"
        path.mkdir(parents=True, exist_ok=True)
        return path

    def resolved_database_url(self) -> str:
        url = (self.database_url or "").strip()
        if url.startswith("sqlite:///./"):
            rel = url.replace("sqlite:///./", "", 1)
            return f"sqlite:///{(BACKEND_DIR / rel).as_posix()}"
        # Render/Heroku often supply 'postgres://' which SQLAlchemy 2.0 rejects
        if url.startswith("postgres://"):
            return "postgresql+psycopg2://" + url[len("postgres://") :]
        if url.startswith("postgresql://"):
            return "postgresql+psycopg2://" + url[len("postgresql://") :]
        return url


@lru_cache
def get_settings() -> Settings:
    s = Settings()
    if not s.jwt_secret_key:
        # Process-ephemeral fallback if .env omits a secret (dev only)
        s.jwt_secret_key = os.urandom(32).hex()
    return s
