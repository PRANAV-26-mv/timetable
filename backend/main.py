from __future__ import annotations

import logging
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from backend.config import PROJECT_ROOT, get_settings
from backend.database import DATABASE_URL, SessionLocal, init_db
from backend.routes import admin, auth, festivals, garden, mess_menu, notifications, reminders, settings as settings_route, timetable, upload
from backend.services.control_service import is_global_service_paused
from backend.services.notification_scheduler import get_scheduler_status, start_scheduler, stop_scheduler
from backend.services.ocr_service import is_ocr_available
from backend.services.sms_service import is_sms_configured
from backend.utils.time_utils import now_in_tz

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)-7s | %(name)s | %(message)s",
)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    init_db()
    start_scheduler()
    logger.info("Smart Timetable AI backend ready (IST=%s)", now_in_tz("Asia/Kolkata").isoformat())
    try:
        yield
    finally:
        stop_scheduler()


def create_app() -> FastAPI:
    cfg = get_settings()
    app = FastAPI(
        title=cfg.app_name,
        description="Automated college timetable PDF extraction, dashboard, and daily Meta WhatsApp Cloud API messenger.",
        version="1.0.0",
        lifespan=lifespan,
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=cfg.cors_origin_list,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    # Register REST API routers
    app.include_router(auth.router)
    app.include_router(upload.router)
    app.include_router(timetable.router)
    app.include_router(settings_route.router)
    app.include_router(notifications.router)
    app.include_router(reminders.router)
    app.include_router(mess_menu.router)
    app.include_router(festivals.router)
    app.include_router(garden.router)
    app.include_router(admin.router)

    @app.get("/api/health", tags=["System"])
    def health() -> dict:
        with SessionLocal() as db:
            paused = is_global_service_paused(db)
        return {
            "status": "ok",
            "app": cfg.app_name,
            "database": "SQLite" if DATABASE_URL.startswith("sqlite") else "PostgreSQL",
            "timezone": cfg.timezone,
            "global_service_paused": paused,
            "ist_now": now_in_tz("Asia/Kolkata").isoformat(),
            "whatsapp_test_mode": cfg.whatsapp_test_mode,
            "sms_test_mode": cfg.sms_test_mode,
            "sms_configured": is_sms_configured(),
            "ocr_available": is_ocr_available(),
            "ai_extraction_configured": bool(cfg.ai_extraction_api_key),
            "scheduler": get_scheduler_status(),
        }

    # Serve frontend assets cleanly from /
    frontend_dir = PROJECT_ROOT / "frontend"
    if frontend_dir.exists():
        app.mount("/css", StaticFiles(directory=str(frontend_dir / "css")), name="css")
        app.mount("/js", StaticFiles(directory=str(frontend_dir / "js")), name="js")
        if (frontend_dir / "assets").exists():
            app.mount("/assets", StaticFiles(directory=str(frontend_dir / "assets")), name="assets")

        @app.get("/", include_in_schema=False)
        def serve_index() -> FileResponse:
            return FileResponse(str(frontend_dir / "index.html"))

        @app.get("/{full_path:path}", include_in_schema=False)
        def serve_spa(full_path: str):
            if full_path.startswith("api/") or full_path in {"docs", "redoc", "openapi.json"}:
                return {"detail": "Not Found"}
            target = frontend_dir / full_path
            if target.is_file():
                return FileResponse(str(target))
            return FileResponse(str(frontend_dir / "index.html"))

    return app


app = create_app()
