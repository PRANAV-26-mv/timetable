from __future__ import annotations

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from fastapi.concurrency import run_in_threadpool
from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from backend.auth import get_current_user, require_super_admin
from backend.config import get_settings
from backend.database import get_db
from backend.models import MessMenuItem, User
from backend.schemas import MessMenuItemUpsert, MessMenuToggleRequest
from backend.services.control_service import is_mess_menu_enabled, set_mess_menu_enabled
from backend.services.fcm_service import send_fcm_to_users
from backend.services.mess_menu_extractor import MEAL_DEFAULT_TIMING, parse_mess_menu_file
from backend.utils.time_utils import now_in_tz
from backend.utils.validators import (
    SUPPORTED_UPLOAD_EXTENSIONS,
    get_upload_extension,
    sanitize_filename,
    validate_pdf_header,
    validate_xlsx_header,
)

router = APIRouter(prefix="/api/mess-menu", tags=["Mess Menu (Breakfast / Lunch / Dinner)"])


@router.get("/status")
def mess_menu_status(
    _user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    enabled = is_mess_menu_enabled(db)
    count = int(db.execute(select(func.count(MessMenuItem.id))).scalar_one())
    days = sorted(
        {d for (d,) in db.execute(select(MessMenuItem.day).distinct()).all()},
        key=lambda x: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"].index(x)
        if x in ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        else 99,
    )
    return {
        "enabled": enabled,
        "item_count": count,
        "days": days,
    }


@router.get("")
def get_mess_menu(
    day: str = Query(default=""),
    meal_type: str = Query(default=""),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    """
    Return the mess menu. When meal_type ('breakfast' | 'lunch' | 'dinner') is specified,
    returns ONLY that specific meal for the selected day (defaults to today in IST).
    """
    enabled = is_mess_menu_enabled(db)
    if not enabled and not current_user.is_super_admin:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Mess menu feature is currently disabled by the Super Admin.",
        )

    target_day = day.strip().capitalize() if day.strip() else now_in_tz("Asia/Kolkata").strftime("%A")
    meal_filter = meal_type.strip().lower()

    stmt = select(MessMenuItem).where(MessMenuItem.day == target_day)
    if meal_filter in {"breakfast", "lunch", "dinner"}:
        stmt = stmt.where(MessMenuItem.meal_type == meal_filter)

    rows = db.execute(stmt).scalars().all()
    order = {"breakfast": 0, "lunch": 1, "dinner": 2}
    rows.sort(key=lambda r: order.get(r.meal_type, 99))

    return {
        "enabled": enabled,
        "day": target_day,
        "meal_type": meal_filter or "all",
        "meals": [
            {
                "id": r.id,
                "day": r.day,
                "meal_type": r.meal_type,
                "items": r.items,
                "timing": r.timing or MEAL_DEFAULT_TIMING.get(r.meal_type, ""),
                "source_filename": r.source_filename,
            }
            for r in rows
        ],
    }


@router.post("/toggle")
def toggle_mess_menu(
    payload: MessMenuToggleRequest,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    enabled = set_mess_menu_enabled(db, payload.enabled)
    return {"status": "ok", "enabled": enabled}


@router.post("/upload")
async def upload_mess_menu(
    file: UploadFile = File(...),
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    """Super Admin uploads a SEPARATE PDF, Excel (.xlsx), or CSV file for Breakfast/Lunch/Dinner."""
    settings = get_settings()
    orig_name = file.filename or "mess_menu.pdf"
    ext = get_upload_extension(orig_name)
    file_bytes = await file.read()
    if not file_bytes:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Uploaded file is empty.")
    if len(file_bytes) > settings.max_upload_size_mb * 1024 * 1024:
        raise HTTPException(status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, detail="File too large.")
    if ext not in SUPPORTED_UPLOAD_EXTENSIONS:
        if validate_pdf_header(file_bytes):
            ext = ".pdf"
            orig_name = f"{orig_name}.pdf"
        elif validate_xlsx_header(file_bytes):
            ext = ".xlsx"
            orig_name = f"{orig_name}.xlsx"
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Unsupported file type. Please upload PDF (.pdf), Excel (.xlsx), or CSV (.csv).",
            )
    safe_name = sanitize_filename(orig_name)
    if ext == ".pdf" and not validate_pdf_header(file_bytes):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid PDF file.")
    if ext == ".xlsx" and not validate_xlsx_header(file_bytes):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid Excel (.xlsx) file.")

    parsed, warnings, method = await run_in_threadpool(parse_mess_menu_file, file_bytes, ext)
    if not parsed:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=warnings[0] if warnings else "Could not detect Breakfast / Lunch / Dinner rows in the uploaded file.",
        )

    # Replace previous menu atomically
    db.execute(delete(MessMenuItem))
    for entry in parsed:
        db.add(
            MessMenuItem(
                day=entry["day"],
                meal_type=entry["meal_type"],
                items=entry["items"],
                timing=entry["timing"] or MEAL_DEFAULT_TIMING.get(entry["meal_type"], ""),
                source_filename=safe_name,
            )
        )
    db.commit()

    # Notify active users if FCM is configured
    user_ids = [u_id for (u_id,) in db.execute(select(User.id).where(User.service_paused.is_(False))).all()]
    if user_ids and is_mess_menu_enabled(db):
        send_fcm_to_users(
            db,
            user_ids,
            title="Mess Menu Updated",
            body=f"New Breakfast, Lunch & Dinner menu ({safe_name}) is live!",
            data={"type": "mess_menu_updated"},
            notification_type="mess_menu",
        )

    return {
        "status": "saved",
        "filename": safe_name,
        "extraction_method": method,
        "saved_count": len(parsed),
        "warnings": warnings,
    }


@router.put("/item")
def upsert_mess_menu_item(
    payload: MessMenuItemUpsert,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    row = db.execute(
        select(MessMenuItem).where(
            MessMenuItem.day == payload.day,
            MessMenuItem.meal_type == payload.meal_type,
        )
    ).scalar_one_or_none()
    timing = payload.timing.strip() or MEAL_DEFAULT_TIMING[payload.meal_type]
    if row:
        row.items = payload.items.strip()
        row.timing = timing
    else:
        row = MessMenuItem(
            day=payload.day,
            meal_type=payload.meal_type,
            items=payload.items.strip(),
            timing=timing,
            source_filename="manual",
        )
        db.add(row)
    db.commit()
    db.refresh(row)
    return {
        "id": row.id,
        "day": row.day,
        "meal_type": row.meal_type,
        "items": row.items,
        "timing": row.timing,
    }


@router.delete("", status_code=status.HTTP_204_NO_CONTENT)
def clear_mess_menu(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> None:
    db.execute(delete(MessMenuItem))
    db.commit()
