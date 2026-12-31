from __future__ import annotations

from collections.abc import Generator

from sqlalchemy import create_engine, event
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from backend.config import get_settings


settings = get_settings()
DATABASE_URL = settings.resolved_database_url()

connect_args = {"check_same_thread": False} if DATABASE_URL.startswith("sqlite") else {}

engine = create_engine(
    DATABASE_URL,
    connect_args=connect_args,
    future=True,
    pool_pre_ping=True,
)


if DATABASE_URL.startswith("sqlite"):
    @event.listens_for(engine, "connect")
    def _set_sqlite_pragma(dbapi_connection, _connection_record) -> None:
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.execute("PRAGMA journal_mode=WAL")
        cursor.close()


SessionLocal = sessionmaker(bind=engine, autoflush=False, autocommit=False, expire_on_commit=False, future=True)


class Base(DeclarativeBase):
    pass


def get_db() -> Generator[Session, None, None]:
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def _run_column_migrations() -> None:
    """Safely add newly introduced columns to existing SQLite/PostgreSQL tables without data loss."""
    migrations_sqlite: dict[str, list[tuple[str, str]]] = {
        "users": [
            ("phone_verified", "BOOLEAN NOT NULL DEFAULT 0"),
            ("phone_verified_at", "DATETIME"),
            ("phone_otp_hash", "VARCHAR(255) NOT NULL DEFAULT ''"),
            ("phone_otp_expires_at", "DATETIME"),
            ("is_super_admin", "BOOLEAN NOT NULL DEFAULT 0"),
            ("is_admin", "BOOLEAN NOT NULL DEFAULT 0"),
            ("service_paused", "BOOLEAN NOT NULL DEFAULT 0"),
            ("assigned_theme", "VARCHAR(24) NOT NULL DEFAULT 'auto'"),
        ],
        "notification_settings": [
            ("sms_enabled", "BOOLEAN NOT NULL DEFAULT 0"),
            ("sms_fallback_enabled", "BOOLEAN NOT NULL DEFAULT 1"),
            ("android_notifications_enabled", "BOOLEAN NOT NULL DEFAULT 1"),
            ("delivery_mode", "VARCHAR(24) NOT NULL DEFAULT 'whatsapp_only'"),
        ],
        "notification_history": [
            ("channel", "VARCHAR(24) NOT NULL DEFAULT 'whatsapp'"),
        ],
        "classes": [
            ("class_date", "VARCHAR(10) NOT NULL DEFAULT ''"),
        ],
    }

    if DATABASE_URL.startswith("sqlite"):
        with engine.begin() as conn:
            for table, columns in migrations_sqlite.items():
                existing_rows = conn.exec_driver_sql(f"PRAGMA table_info({table})").fetchall()
                if not existing_rows:
                    continue
                existing_cols = {row[1] for row in existing_rows}
                for col_name, col_def in columns:
                    if col_name not in existing_cols:
                        conn.exec_driver_sql(f"ALTER TABLE {table} ADD COLUMN {col_name} {col_def}")
    else:
        pg_migrations = [
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_verified BOOLEAN NOT NULL DEFAULT FALSE",
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_verified_at TIMESTAMPTZ",
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_otp_hash VARCHAR(255) NOT NULL DEFAULT ''",
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_otp_expires_at TIMESTAMPTZ",
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS is_super_admin BOOLEAN NOT NULL DEFAULT FALSE",
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS is_admin BOOLEAN NOT NULL DEFAULT FALSE",
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS service_paused BOOLEAN NOT NULL DEFAULT FALSE",
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS assigned_theme VARCHAR(24) NOT NULL DEFAULT 'auto'",
            "ALTER TABLE notification_settings ADD COLUMN IF NOT EXISTS sms_enabled BOOLEAN NOT NULL DEFAULT FALSE",
            "ALTER TABLE notification_settings ADD COLUMN IF NOT EXISTS sms_fallback_enabled BOOLEAN NOT NULL DEFAULT TRUE",
            "ALTER TABLE notification_settings ADD COLUMN IF NOT EXISTS android_notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE",
            "ALTER TABLE notification_settings ADD COLUMN IF NOT EXISTS delivery_mode VARCHAR(24) NOT NULL DEFAULT 'whatsapp_only'",
            "ALTER TABLE notification_history ADD COLUMN IF NOT EXISTS channel VARCHAR(24) NOT NULL DEFAULT 'whatsapp'",
            "ALTER TABLE classes ADD COLUMN IF NOT EXISTS class_date VARCHAR(10) NOT NULL DEFAULT ''",
            "ALTER TABLE system_control ALTER COLUMN value TYPE TEXT",
        ]
        with engine.begin() as conn:
            for sql in pg_migrations:
                conn.exec_driver_sql(sql)


def _promote_configured_super_admins() -> None:
    from backend.auth import hash_password
    from backend.models import NotificationSettings, User

    admin_emails = settings.super_admin_email_set
    if not admin_emails:
        return
    with SessionLocal() as db:
        users = db.query(User).all()
        by_email = {u.email.strip().lower(): u for u in users}
        changed = False

        # Enforce strict boundary: ONLY emails in SUPER_ADMIN_EMAILS may hold is_super_admin.
        # Any previously promoted user outside SUPER_ADMIN_EMAILS is safely moved to Admin (share-only).
        for u in users:
            email_l = u.email.strip().lower()
            if email_l not in admin_emails and u.is_super_admin:
                u.is_super_admin = False
                u.is_admin = True
                changed = True

        for email in admin_emails:
            existing = by_email.get(email)
            if existing:
                if not existing.is_super_admin:
                    existing.is_super_admin = True
                    changed = True
                if settings.super_admin_force_reset and settings.super_admin_password and len(settings.super_admin_password) >= 6:
                    existing.password_hash = hash_password(settings.super_admin_password)
                    changed = True
                    import logging
                    logging.getLogger(__name__).warning(
                        "SUPER_ADMIN_FORCE_RESET applied for %s. Set SUPER_ADMIN_FORCE_RESET=false in Render after logging in.",
                        email,
                    )
            elif settings.super_admin_password and len(settings.super_admin_password) >= 6:
                # Auto-create Super Admin from private env var ONLY (never hardcoded in Git)
                admin_user = User(
                    name=(settings.super_admin_name or "Super Admin").strip(),
                    email=email,
                    password_hash=hash_password(settings.super_admin_password),
                    phone_number="",
                    timezone=settings.timezone or "Asia/Kolkata",
                    whatsapp_consent=False,
                    is_super_admin=True,
                )
                db.add(admin_user)
                db.flush()
                db.add(NotificationSettings(user_id=admin_user.id, notification_time="07:00"))
                changed = True

        if changed:
            db.commit()


def init_db() -> None:
    from backend import models  # noqa: F401
    Base.metadata.create_all(bind=engine)
    _run_column_migrations()
    _promote_configured_super_admins()
