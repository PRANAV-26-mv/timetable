from __future__ import annotations

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from fastapi.responses import Response
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from backend.auth import hash_password, require_admin_or_super, require_super_admin
from backend.config import get_settings
from backend.database import DATABASE_URL, get_db
from backend.models import (
    Announcement,
    NotificationHistory,
    NotificationSettings,
    Timetable,
    TimetableClass,
    User,
)
from backend.schemas import BroadcastRequest
from backend.services.backup_service import (
    export_mysql_dump,
    import_backup_json,
    serialize_backup_pretty,
)
from backend.services.control_service import is_global_service_paused, set_global_service_paused
from backend.services.fcm_service import is_fcm_configured, send_fcm_to_users
from backend.services.notification_scheduler import get_scheduler_status, run_scheduler_tick
from backend.services.notification_studio_service import (
    ALLOWED_NOTIFICATION_TYPES,
    build_delivery_report,
    get_studio_policy,
    save_studio_policy,
)
from backend.services.ocr_service import is_ocr_available
from backend.services.sms_service import is_sms_configured, send_and_record_sms
from backend.services.whatsapp_service import send_and_record_notification
from backend.utils.time_utils import now_in_tz, today_iso

router = APIRouter(prefix="/api/admin", tags=["Super Admin"])


class RoleUpdateRequest(BaseModel):
    is_admin: bool = False
    is_super_admin: bool | None = None  # Kept for backward compatibility; always maps to Admin role only


class AdminResetPasswordRequest(BaseModel):
    new_password: str = Field(min_length=6, max_length=128)


class ServiceControlRequest(BaseModel):
    paused: bool


class ServiceByEmailRequest(BaseModel):
    email: str = Field(min_length=3, max_length=255)
    paused: bool


class ApplyTimetableRequest(BaseModel):
    source_timetable_id: int | None = None


ALLOWED_USER_THEMES = {"auto", "daymark", "ocean", "emerald", "rose", "sunset"}


class ThemeUpdateRequest(BaseModel):
    theme: str = Field(min_length=2, max_length=24)


class ThemeByEmailRequest(BaseModel):
    email: str = Field(min_length=3, max_length=255)
    theme: str = Field(min_length=2, max_length=24)


class ApplyTimetableByEmailRequest(BaseModel):
    email: str = Field(min_length=3, max_length=255)
    source_timetable_id: int | None = None


def _resolve_source_timetable(db: Session, actor: User, source_timetable_id: int | None) -> Timetable:
    if source_timetable_id is not None:
        source_tt = db.get(Timetable, source_timetable_id)
        if not source_tt:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Source timetable #{source_timetable_id} not found.",
            )
        # Non-super-admin (Admin) can only share their OWN timetable
        if not actor.is_super_admin and source_tt.user_id != actor.id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Admins can only share their own active timetable.",
            )
        return source_tt

    source_tt = (
        db.execute(
            select(Timetable)
            .where(Timetable.user_id == actor.id, Timetable.is_active.is_(True))
            .order_by(Timetable.version.desc(), Timetable.id.desc())
        )
        .scalars()
        .first()
    )
    if not source_tt:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You don't have an active timetable yet. Upload your timetable first before sharing it with others.",
        )
    return source_tt


def _clone_timetable_to_user(db: Session, source_tt: Timetable, target: User, actor: User) -> dict:
    # Protect Super Admin's own timetable from being overwritten by a regular Admin
    if target.is_super_admin and not actor.is_super_admin:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admins cannot overwrite a Super Admin's timetable.",
        )

    source_classes = (
        db.execute(select(TimetableClass).where(TimetableClass.timetable_id == source_tt.id))
        .scalars()
        .all()
    )
    if not source_classes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Source timetable has no class slots to apply.",
        )

    if target.id == actor.id and source_tt.user_id == actor.id and source_tt.is_active:
        return {
            "id": target.id,
            "email": target.email,
            "timetable_id": source_tt.id,
            "version": source_tt.version,
            "filename": source_tt.filename,
            "class_count": len(source_classes),
            "status": "already_active",
        }

    max_ver = db.execute(
        select(func.coalesce(func.max(Timetable.version), 0)).where(Timetable.user_id == target.id)
    ).scalar_one()

    existing_active = (
        db.execute(
            select(Timetable).where(Timetable.user_id == target.id, Timetable.is_active.is_(True))
        )
        .scalars()
        .all()
    )
    for tt in existing_active:
        tt.is_active = False

    role_label = "Super Admin" if actor.is_super_admin else "Admin"
    new_tt = Timetable(
        user_id=target.id,
        filename=source_tt.filename,
        version=int(max_ver) + 1,
        is_active=True,
        extraction_method=source_tt.extraction_method or "admin_assigned",
        notes=f"Shared by {role_label} ({actor.email}) from v{source_tt.version}",
    )
    db.add(new_tt)
    db.flush()

    for c in source_classes:
        db.add(
            TimetableClass(
                timetable_id=new_tt.id,
                day=c.day,
                class_date=c.class_date or "",
                subject=c.subject,
                subject_code=c.subject_code or "",
                start_time=c.start_time,
                end_time=c.end_time,
                classroom=c.classroom or "",
                faculty=c.faculty or "",
                class_type=c.class_type or "lecture",
                is_free=bool(c.is_free),
            )
        )

    db.commit()
    db.refresh(new_tt)
    return {
        "id": target.id,
        "email": target.email,
        "timetable_id": new_tt.id,
        "version": new_tt.version,
        "filename": new_tt.filename,
        "class_count": len(source_classes),
        "status": "applied",
    }


@router.get("/overview")
def admin_overview(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    cfg = get_settings()
    total_users = db.execute(select(func.count(User.id))).scalar_one()
    admin_count = db.execute(select(func.count(User.id)).where(User.is_super_admin.is_(True))).scalar_one()
    verified_phones = db.execute(select(func.count(User.id)).where(User.phone_verified.is_(True))).scalar_one()
    total_timetables = db.execute(select(func.count(Timetable.id))).scalar_one()
    active_timetables = db.execute(select(func.count(Timetable.id)).where(Timetable.is_active.is_(True))).scalar_one()
    total_classes = db.execute(select(func.count(TimetableClass.id))).scalar_one()

    total_notifs = db.execute(select(func.count(NotificationHistory.id))).scalar_one()
    sent_notifs = db.execute(
        select(func.count(NotificationHistory.id)).where(NotificationHistory.status == "sent")
    ).scalar_one()
    simulated_notifs = db.execute(
        select(func.count(NotificationHistory.id)).where(NotificationHistory.status == "simulated")
    ).scalar_one()
    failed_notifs = db.execute(
        select(func.count(NotificationHistory.id)).where(NotificationHistory.status == "failed")
    ).scalar_one()

    db_kind = "SQLite" if DATABASE_URL.startswith("sqlite") else "PostgreSQL"
    return {
        "stats": {
            "total_users": int(total_users),
            "super_admins": int(admin_count),
            "verified_phones": int(verified_phones),
            "total_timetables": int(total_timetables),
            "active_timetables": int(active_timetables),
            "total_classes": int(total_classes),
            "total_notifications": int(total_notifs),
            "notifications_sent": int(sent_notifs),
            "notifications_simulated": int(simulated_notifs),
            "notifications_failed": int(failed_notifs),
        },
        "system": {
            "database": db_kind,
            "timezone": cfg.timezone,
            "ist_now": now_in_tz("Asia/Kolkata").isoformat(),
            "global_service_paused": is_global_service_paused(db),
            "whatsapp_test_mode": cfg.whatsapp_test_mode,
            "whatsapp_env_configured": bool(cfg.whatsapp_phone_number_id and cfg.whatsapp_access_token),
            "sms_test_mode": cfg.sms_test_mode,
            "sms_configured": is_sms_configured(),
            "fcm_configured": is_fcm_configured(),
            "ocr_available": is_ocr_available(),
            "ai_configured": bool(cfg.ai_extraction_api_key),
            "scheduler": get_scheduler_status(),
        },
    }


@router.get("/users")
def admin_list_users(
    search: str = Query(default=""),
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> list[dict]:
    users = db.execute(select(User).order_by(User.created_at.desc(), User.id.desc())).scalars().all()
    q = search.strip().lower()
    out: list[dict] = []
    for u in users:
        if q and q not in u.name.lower() and q not in u.email.lower() and q not in (u.phone_number or "").lower():
            continue
        ns = db.execute(select(NotificationSettings).where(NotificationSettings.user_id == u.id)).scalar_one_or_none()
        active_tt = db.execute(
            select(Timetable).where(Timetable.user_id == u.id, Timetable.is_active.is_(True)).order_by(Timetable.version.desc())
        ).scalars().first()
        tt_count = db.execute(select(func.count(Timetable.id)).where(Timetable.user_id == u.id)).scalar_one()
        class_count = (
            db.execute(select(func.count(TimetableClass.id)).where(TimetableClass.timetable_id == active_tt.id)).scalar_one()
            if active_tt
            else 0
        )
        out.append({
            "id": u.id,
            "name": u.name,
            "email": u.email,
            "phone_number": u.phone_number,
            "phone_verified": bool(u.phone_verified),
            "whatsapp_consent": bool(u.whatsapp_consent),
            "is_super_admin": bool(u.is_super_admin),
            "is_admin": bool(u.is_admin),
            "service_paused": bool(u.service_paused),
            "assigned_theme": getattr(u, "assigned_theme", "auto") or "auto",
            "created_at": u.created_at.isoformat() if u.created_at else "",
            "delivery_mode": ns.delivery_mode if ns else "whatsapp_only",
            "notification_time": ns.notification_time if ns else "07:00",
            "whatsapp_enabled": bool(ns.whatsapp_enabled) if ns else False,
            "sms_enabled": bool(ns.sms_enabled) if ns else False,
            "timetable_count": int(tt_count),
            "class_count": int(class_count),
            "active_timetable": f"v{active_tt.version} · {active_tt.filename}" if active_tt else "None",
        })
    return out


@router.get("/share-users")
def admin_list_share_users(
    search: str = Query(default=""),
    actor: User = Depends(require_admin_or_super),
    db: Session = Depends(get_db),
) -> list[dict]:
    """Minimal user directory for Admins who are ONLY allowed to share their own timetable."""
    users = db.execute(select(User).order_by(User.name.asc(), User.id.asc())).scalars().all()
    q = search.strip().lower()
    out: list[dict] = []
    for u in users:
        if u.id == actor.id or u.is_super_admin:
            continue
        if q and q not in u.name.lower() and q not in u.email.lower():
            continue
        out.append({
            "id": u.id,
            "name": u.name,
            "email": u.email,
        })
    return out


@router.patch("/users/{user_id}/role")
def admin_update_role(
    user_id: int,
    payload: RoleUpdateRequest,
    admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    target = db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found.")
    if target.id == admin.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="You cannot modify your own Super Admin role.")
    if target.is_super_admin:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Configured Super Admin accounts cannot be downgraded here.")
    # Promoting via panel ONLY grants limited Admin (timetable sharing), NEVER Super Admin!
    make_admin = bool(payload.is_admin or payload.is_super_admin)
    target.is_admin = make_admin
    target.is_super_admin = False
    db.commit()
    db.refresh(target)
    return {
        "id": target.id,
        "email": target.email,
        "is_admin": bool(target.is_admin),
        "is_super_admin": bool(target.is_super_admin),
    }


@router.patch("/users/{user_id}/theme")
def admin_set_user_theme(
    user_id: int,
    payload: ThemeUpdateRequest,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    theme_key = payload.theme.strip().lower()
    if theme_key not in ALLOWED_USER_THEMES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid theme '{theme_key}'. Allowed: {', '.join(sorted(ALLOWED_USER_THEMES))}",
        )
    target = db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found.")
    target.assigned_theme = theme_key
    db.commit()
    db.refresh(target)
    return {"id": target.id, "email": target.email, "assigned_theme": target.assigned_theme}


@router.patch("/users/theme-by-email")
def admin_set_user_theme_by_email(
    payload: ThemeByEmailRequest,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    theme_key = payload.theme.strip().lower()
    if theme_key not in ALLOWED_USER_THEMES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid theme '{theme_key}'. Allowed: {', '.join(sorted(ALLOWED_USER_THEMES))}",
        )
    email_norm = payload.email.strip().lower()
    target = db.execute(select(User).where(func.lower(User.email) == email_norm)).scalar_one_or_none()
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"No user found with email '{email_norm}'.")
    target.assigned_theme = theme_key
    db.commit()
    db.refresh(target)
    return {"id": target.id, "email": target.email, "assigned_theme": target.assigned_theme}


@router.post("/service-control")
def admin_set_global_service(
    payload: ServiceControlRequest,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    paused = set_global_service_paused(db, payload.paused)
    return {
        "status": "paused" if paused else "active",
        "global_service_paused": paused,
    }


@router.patch("/users/{user_id}/service")
def admin_set_user_service(
    user_id: int,
    payload: ServiceControlRequest,
    admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    target = db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found.")
    if target.id == admin.id and payload.paused:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="You cannot stop your own active Super Admin account.")
    target.service_paused = payload.paused
    db.commit()
    db.refresh(target)
    send_fcm_to_users(
        db,
        [target.id],
        title="Service Stopped" if payload.paused else "Service Resumed",
        body="Your account was stopped by Super Admin." if payload.paused else "Your account is active again.",
        data={"type": "service_stopped" if payload.paused else "service_resumed"},
        notification_type="service_state",
    )
    return {
        "id": target.id,
        "email": target.email,
        "service_paused": bool(target.service_paused),
    }


@router.post("/users/service-by-email")
def admin_set_user_service_by_email(
    payload: ServiceByEmailRequest,
    admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    email_norm = payload.email.strip().lower()
    target = db.execute(select(User).where(func.lower(func.trim(User.email)) == email_norm)).scalar_one_or_none()
    if not target:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No user found with email '{email_norm}'.",
        )
    if target.id == admin.id and payload.paused:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="You cannot stop your own active Super Admin account.")
    target.service_paused = payload.paused
    db.commit()
    db.refresh(target)
    send_fcm_to_users(
        db,
        [target.id],
        title="Service Stopped" if payload.paused else "Service Resumed",
        body="Your account was stopped by Super Admin." if payload.paused else "Your account is active again.",
        data={"type": "service_stopped" if payload.paused else "service_resumed"},
        notification_type="service_state",
    )
    return {
        "id": target.id,
        "email": target.email,
        "service_paused": bool(target.service_paused),
    }


@router.post("/users/{user_id}/apply-timetable")
def admin_apply_timetable_to_user(
    user_id: int,
    payload: ApplyTimetableRequest | None = None,
    actor: User = Depends(require_admin_or_super),
    db: Session = Depends(get_db),
) -> dict:
    target = db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found.")
    source_id = payload.source_timetable_id if payload else None
    source_tt = _resolve_source_timetable(db, actor, source_id)
    return _clone_timetable_to_user(db, source_tt, target, actor)


@router.post("/users/apply-timetable-by-email")
def admin_apply_timetable_by_email(
    payload: ApplyTimetableByEmailRequest,
    actor: User = Depends(require_admin_or_super),
    db: Session = Depends(get_db),
) -> dict:
    email_norm = payload.email.strip().lower()
    target = db.execute(select(User).where(func.lower(func.trim(User.email)) == email_norm)).scalar_one_or_none()
    if not target:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No user found with email '{email_norm}'.",
        )
    source_tt = _resolve_source_timetable(db, actor, payload.source_timetable_id)
    res = _clone_timetable_to_user(db, source_tt, target, actor)
    send_fcm_to_users(
        db,
        [target.id],
        title="Timetable Updated",
        body=f"{res['filename']} ({res['class_count']} slots) applied by {actor.name}.",
        data={"type": "timetable_updated", "version": str(res["version"])},
        notification_type="timetable_sync",
    )
    return res


@router.patch("/users/{user_id}/reset-password")
def admin_reset_user_password(
    user_id: int,
    payload: AdminResetPasswordRequest,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    target = db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found.")
    target.password_hash = hash_password(payload.new_password)
    target.phone_otp_hash = ""
    target.phone_otp_expires_at = None
    db.commit()
    return {"id": target.id, "email": target.email, "status": "password_reset"}


@router.delete("/users/{user_id}", status_code=status.HTTP_204_NO_CONTENT)
def admin_delete_user(
    user_id: int,
    admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> None:
    if user_id == admin.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="You cannot delete your own active super admin account.")
    target = db.get(User, user_id)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found.")
    db.delete(target)
    db.commit()


@router.get("/timetables")
def admin_list_timetables(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> list[dict]:
    rows = db.execute(
        select(Timetable, User)
        .join(User, User.id == Timetable.user_id)
        .order_by(Timetable.uploaded_at.desc(), Timetable.id.desc())
        .limit(200)
    ).all()
    out: list[dict] = []
    for tt, u in rows:
        cnt = db.execute(select(func.count(TimetableClass.id)).where(TimetableClass.timetable_id == tt.id)).scalar_one()
        out.append({
            "id": tt.id,
            "user_name": u.name,
            "user_email": u.email,
            "filename": tt.filename,
            "version": tt.version,
            "is_active": bool(tt.is_active),
            "extraction_method": tt.extraction_method,
            "class_count": int(cnt),
            "uploaded_at": tt.uploaded_at.isoformat() if tt.uploaded_at else "",
        })
    return out


@router.get("/notifications")
def admin_list_notifications(
    limit: int = Query(default=100, ge=1, le=300),
    channel: str = Query(default="all"),
    status_filter: str = Query(default="all", alias="status"),
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> list[dict]:
    stmt = (
        select(NotificationHistory, User)
        .join(User, User.id == NotificationHistory.user_id)
        .order_by(NotificationHistory.sent_at.desc(), NotificationHistory.id.desc())
    )
    if channel in {"whatsapp", "sms", "android"}:
        stmt = stmt.where(NotificationHistory.channel == channel)
    if status_filter in {"sent", "simulated", "failed", "skipped"}:
        stmt = stmt.where(NotificationHistory.status == status_filter)
    rows = db.execute(stmt.limit(limit)).all()
    return [
        {
            "id": n.id,
            "user_name": u.name,
            "user_email": u.email,
            "channel": n.channel,
            "notification_type": n.notification_type,
            "target_date": n.target_date,
            "status": n.status,
            "error_message": n.error_message,
            "message": n.message,
            "sent_at": n.sent_at.isoformat() if n.sent_at else "",
        }
        for n, u in rows
    ]


@router.post("/run-scheduler-now")
def admin_run_scheduler(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    summary = run_scheduler_tick(db)
    return {"status": "ok", "summary": summary}


@router.get("/announcements")
def admin_list_announcements(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> list[dict]:
    rows = (
        db.execute(select(Announcement).order_by(Announcement.created_at.desc(), Announcement.id.desc()).limit(50))
        .scalars()
        .all()
    )
    return [
        {
            "id": a.id,
            "title": a.title,
            "message": a.message,
            "target_scope": a.target_scope,
            "target_emails": a.target_emails,
            "channels": a.channels,
            "created_by_email": a.created_by_email,
            "sent_count": a.sent_count,
            "created_at": a.created_at.isoformat() if a.created_at else "",
        }
        for a in rows
    ]


@router.delete("/announcements/{announcement_id}", status_code=status.HTTP_204_NO_CONTENT)
def admin_delete_announcement(
    announcement_id: int,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> None:
    row = db.get(Announcement, announcement_id)
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Announcement not found.")
    db.delete(row)
    db.commit()


@router.post("/broadcast", status_code=status.HTTP_201_CREATED)
def admin_broadcast_announcement(
    payload: BroadcastRequest,
    admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    """Send a Super Admin broadcast announcement to all users or specific emails via Push, WhatsApp & SMS."""
    if payload.target_scope == "emails":
        email_list = [e.strip().lower() for e in payload.target_emails.replace("\n", ",").split(",") if e.strip()]
        if not email_list:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Enter at least one email address for targeted broadcast.",
            )
        targets = (
            db.execute(select(User).where(func.lower(func.trim(User.email)).in_(email_list)))
            .scalars()
            .all()
        )
        if not targets:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No matching users found for those emails.")
        stored_emails = ",".join(email_list)
    else:
        targets = db.execute(select(User).where(User.service_paused.is_(False))).scalars().all()
        stored_emails = ""

    channels_used = []
    if payload.send_push:
        channels_used.append("push")
    if payload.send_whatsapp:
        channels_used.append("whatsapp")
    if payload.send_sms:
        channels_used.append("sms")

    wa_text = f"📢 *{payload.title.strip()}*\n\n{payload.message.strip()}\n\n— {admin.name}"
    sms_text = f"[{payload.title.strip()}] {payload.message.strip()}"
    today = today_iso("Asia/Kolkata")

    wa_sent = 0
    sms_sent = 0
    if payload.send_whatsapp or payload.send_sms:
        for u in targets:
            if payload.send_whatsapp and u.whatsapp_consent and u.phone_number:
                r = send_and_record_notification(
                    db, u, message=wa_text, notification_type="broadcast", target_date=today, bypass_enabled_check=True
                )
                if r.status in {"sent", "simulated"}:
                    wa_sent += 1
            if payload.send_sms and u.phone_number:
                r = send_and_record_sms(
                    db, u, message=sms_text, notification_type="broadcast", target_date=today, require_consent=False
                )
                if r.status in {"sent", "simulated"}:
                    sms_sent += 1

    fcm_res = None
    if payload.send_push:
        fcm_res = send_fcm_to_users(
            db,
            [u.id for u in targets],
            title=payload.title.strip(),
            body=payload.message.strip(),
            data={"type": "broadcast"},
            notification_type="broadcast",
        )

    ann = Announcement(
        title=payload.title.strip(),
        message=payload.message.strip(),
        target_scope=payload.target_scope,
        target_emails=stored_emails,
        channels=",".join(channels_used) or "in_app",
        created_by_email=admin.email,
        sent_count=len(targets),
    )
    db.add(ann)
    db.commit()
    db.refresh(ann)

    return {
        "id": ann.id,
        "status": "sent",
        "target_users": len(targets),
        "whatsapp_sent": wa_sent,
        "sms_sent": sms_sent,
        "fcm_status": fcm_res.status if fcm_res else "skipped",
        "fcm_sent": fcm_res.sent_count if fcm_res else 0,
        "fcm_note": fcm_res.error if fcm_res else "",
    }


class TypedNotificationRequest(BaseModel):
    notification_type: str = Field(default="announcement", max_length=40)
    title: str = Field(min_length=1, max_length=160)
    message: str = Field(min_length=1, max_length=1000)
    target_scope: str = Field(default="all", max_length=16)  # all | emails
    target_emails: str = Field(default="", max_length=2000)
    send_push: bool = True
    send_whatsapp: bool = False
    send_sms: bool = False
    priority: str = Field(default="high", max_length=16)


# --- Super Admin Notification Studio (Centralized Themes, Templates, Reports & Typed Alerts) ---
@router.get("/notification-studio/policy")
def admin_get_studio_policy(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    return get_studio_policy(db)


@router.put("/notification-studio/policy")
def admin_update_studio_policy(
    payload: dict,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    return save_studio_policy(db, payload)


@router.get("/notification-studio/report")
def admin_get_delivery_report(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    return build_delivery_report(db)


@router.post("/notification-studio/send-typed")
def admin_send_typed_notification(
    payload: TypedNotificationRequest,
    admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    ntype = payload.notification_type.strip().lower()
    if ntype not in ALLOWED_NOTIFICATION_TYPES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unknown notification_type '{ntype}'.",
        )
    all_users = db.execute(select(User)).scalars().all()
    if payload.target_scope == "emails":
        wanted = {e.strip().lower() for e in payload.target_emails.split(",") if e.strip()}
        targets = [u for u in all_users if u.email.strip().lower() in wanted]
    else:
        targets = [u for u in all_users if not getattr(u, "service_paused", False)]

    if not targets:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="No matching target users found.")

    channels_used: list[str] = []
    wa_sent = 0
    sms_sent = 0
    fcm_res = None
    target_date = today_iso("Asia/Kolkata")
    formatted = f"[{ntype.replace('_', ' ').upper()}] {payload.title}\n{payload.message}"

    if payload.send_whatsapp:
        channels_used.append("whatsapp")
        for u in targets:
            res = send_and_record_notification(
                db,
                u,
                message=formatted,
                notification_type=ntype,
                target_date=target_date,
                dedupe_key=None,
                bypass_enabled_check=True,
            )
            if res.status in {"sent", "simulated"}:
                wa_sent += 1

    if payload.send_sms:
        channels_used.append("sms")
        for u in targets:
            res = send_and_record_sms(
                db,
                u,
                message=formatted,
                notification_type=ntype,
                target_date=target_date,
                dedupe_key=None,
            )
            if res.status in {"sent", "simulated"}:
                sms_sent += 1

    if payload.send_push:
        channels_used.append("push")
        fcm_res = send_fcm_to_users(
            db,
            [u.id for u in targets],
            title=payload.title,
            body=payload.message,
            data={"notification_type": ntype, "priority": payload.priority},
            notification_type=ntype,
        )

    ann = Announcement(
        title=f"[{ntype.replace('_', ' ').upper()}] {payload.title}",
        message=payload.message,
        target_scope="emails" if payload.target_scope == "emails" else "all",
        target_emails=payload.target_emails.strip() if payload.target_scope == "emails" else "",
        channels=",".join(channels_used) or "in_app",
        created_by_email=admin.email,
        sent_count=len(targets),
    )
    db.add(ann)
    db.commit()
    db.refresh(ann)

    return {
        "id": ann.id,
        "notification_type": ntype,
        "target_users": len(targets),
        "whatsapp_sent": wa_sent,
        "sms_sent": sms_sent,
        "fcm_status": fcm_res.status if fcm_res else "skipped",
        "fcm_sent": fcm_res.sent_count if fcm_res else 0,
    }


# --- Database Backup & Restore (Super Admin Only — JSON & MySQL Workbench .sql) ---
@router.get("/backup/export")
def admin_export_backup_json(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> Response:
    stamp = now_in_tz("Asia/Kolkata").strftime("%Y%m%d_%H%M%S")
    content = serialize_backup_pretty(db)
    return Response(
        content=content,
        media_type="application/json",
        headers={"Content-Disposition": f'attachment; filename="smart_time_backup_{stamp}.json"'},
    )


@router.get("/backup/export-mysql")
def admin_export_backup_mysql(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> Response:
    stamp = now_in_tz("Asia/Kolkata").strftime("%Y%m%d_%H%M%S")
    sql = export_mysql_dump(db)
    return Response(
        content=sql,
        media_type="application/sql; charset=utf-8",
        headers={"Content-Disposition": f'attachment; filename="smart_time_mysql_{stamp}.sql"'},
    )


@router.post("/backup/import")
async def admin_import_backup_json(
    file: UploadFile = File(...),
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict:
    import json

    raw = await file.read()
    if not raw:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Backup file is empty.")
    try:
        payload = json.loads(raw.decode("utf-8"))
        summary = import_backup_json(db, payload, merge_by_email=True)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=f"Restore failed: {exc}") from exc
    return {"status": "restored", "summary": summary}
