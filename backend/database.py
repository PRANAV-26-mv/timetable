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


def _run_sqlite_column_migrations() -> None:
    """Safely add newly introduced columns to existing SQLite tables without data loss."""
    if not DATABASE_URL.startswith("sqlite"):
        return

    migrations: dict[str, list[tuple[str, str]]] = {
        "users": [
            ("phone_verified", "BOOLEAN NOT NULL DEFAULT 0"),
            ("phone_verified_at", "DATETIME"),
            ("phone_otp_hash", "VARCHAR(255) NOT NULL DEFAULT ''"),
            ("phone_otp_expires_at", "DATETIME"),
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
    }

    with engine.begin() as conn:
        for table, columns in migrations.items():
            existing_rows = conn.exec_driver_sql(f"PRAGMA table_info({table})").fetchall()
            if not existing_rows:
                continue
            existing_cols = {row[1] for row in existing_rows}
            for col_name, col_def in columns:
                if col_name not in existing_cols:
                    conn.exec_driver_sql(f"ALTER TABLE {table} ADD COLUMN {col_name} {col_def}")


def init_db() -> None:
    from backend import models  # noqa: F401
    Base.metadata.create_all(bind=engine)
    _run_sqlite_column_migrations()
