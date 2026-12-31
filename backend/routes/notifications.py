from __future__ import annotations

import hmac
import logging
from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import PlainTextResponse
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.auth import get_current_user
from backend.config import get_settings
from backend.database import get_db
from backend.models import DeviceToken, NotificationHistory, NotificationSettings, User
from backend.schemas import (
    AndroidNotificationAckRequest,
    DeviceTokenRequest,
    NotificationHistoryResponse,
    TestMessageRequest,
)
from backend.services.fcm_service import is_fcm_configured
from backend.services.delivery_service import dispatch_schedule_notification
from backend.services.notification_studio_service import get_studio_policy
from backend.services.notification_scheduler import get_scheduler_status, run_scheduler_tick
from backend.services.schedule_service import resolve_schedule_for_date
from backend.services.sms_service import format_sms_schedule_message, send_and_record_sms
from backend.services.whatsapp_service import (
    format_daily_schedule_message,
    send_and_record_notification,
    verify_webhook_signature,
)
from backend.utils.time_utils import today_iso

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/notifications", tags=["WhatsApp & SMS Notifications"])


@router.get("/studio-policy")
def read_notification_studio_policy(
    _current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    """Return the centralized Super Admin notification theme/policy & templates."""
    return get_studio_policy(db)


@router.get("/preview")
def preview_today_message(
    date: str | None = Query(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    target = date or today_iso(current_user.timezone)
    sched = resolve_schedule_for_date(db, current_user, target)
    return {
        "date": target,
        "day_name": sched["day_name"],
        "total_classes": sched["total_classes"],
        "message": format_daily_schedule_message(sched),
        "sms_message": format_sms_schedule_message(sched),
    }


@router.post("/test")
def send_test_message(
    payload: TestMessageRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    target = today_iso(current_user.timezone)
    if payload.send_today_schedule:
        sched = resolve_schedule_for_date(db, current_user, target)
        wa_msg = format_daily_schedule_message(
            sched,
            greeting="Good Morning! ☀️ (Test Message)",
            header_note=payload.custom_note or "Here is a test preview of your college schedule.",
        )
        sms_msg = format_sms_schedule_message(sched, heading="Test Schedule:")
    else:
        wa_msg = payload.custom_note or "Smart Timetable AI test notification: WhatsApp integration is active!"
        sms_msg = payload.custom_note or "Smart Timetable AI test SMS: Cloud SMS integration is active!"

    cfg = db.execute(
        select(NotificationSettings).where(NotificationSettings.user_id == current_user.id)
    ).scalar_one_or_none()

    if payload.channel == "sms":
        res = send_and_record_sms(
            db,
            current_user,
            message=sms_msg,
            notification_type="test",
            target_date=target,
            dedupe_key=None,
        )
        return {
            "status": res.status,
            "channel": "sms",
            "message_id": res.provider_id,
            "error": res.error,
            "history_id": res.history_id,
            "message_preview": res.message,
            "test_mode": get_settings().sms_test_mode,
        }

    if payload.channel == "both":
        wa_res = send_and_record_notification(
            db,
            current_user,
            message=wa_msg,
            notification_type="test",
            target_date=target,
            dedupe_key=None,
            bypass_enabled_check=True,
        )
        sms_res = send_and_record_sms(
            db,
            current_user,
            message=sms_msg,
            notification_type="test",
            target_date=target,
            dedupe_key=None,
        )
        ok_any = wa_res.status in {"sent", "simulated"} or sms_res.status in {"sent", "simulated"}
        return {
            "status": "simulated" if (wa_res.status == "simulated" or sms_res.status == "simulated") else ("sent" if ok_any else "failed"),
            "channel": "both",
            "whatsapp_status": wa_res.status,
            "sms_status": sms_res.status,
            "error": " | ".join([e for e in [wa_res.error, sms_res.error] if e]),
            "message_preview": wa_msg,
            "test_mode": get_settings().whatsapp_test_mode,
            "sms_test_mode": get_settings().sms_test_mode,
        }

    if payload.channel == "configured" and cfg is not None:
        disp = dispatch_schedule_notification(
            db,
            current_user,
            cfg,
            whatsapp_message=wa_msg,
            sms_message=sms_msg,
            notification_type="test",
            target_date=target,
            dedupe_prefix=None,
            bypass_enabled_check=True,
        )
        return {
            "status": disp.whatsapp_status or disp.sms_status or "skipped",
            "channel": cfg.delivery_mode,
            "whatsapp_status": disp.whatsapp_status,
            "sms_status": disp.sms_status,
            "fallback_triggered": disp.fallback_triggered,
            "error": " | ".join(disp.errors),
            "message_preview": wa_msg,
            "test_mode": get_settings().whatsapp_test_mode,
            "sms_test_mode": get_settings().sms_test_mode,
        }

    res = send_and_record_notification(
        db,
        current_user,
        message=wa_msg,
        notification_type="test",
        target_date=target,
        dedupe_key=None,
        bypass_enabled_check=True,
    )
    return {
        "status": res.status,
        "channel": "whatsapp",
        "message_id": res.message_id,
        "error": res.error,
        "history_id": res.history_id,
        "message_preview": res.message,
        "test_mode": get_settings().whatsapp_test_mode,
    }


@router.post("/send-daily-now")
def send_daily_now(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    target = today_iso(current_user.timezone)
    sched = resolve_schedule_for_date(db, current_user, target)
    wa_msg = format_daily_schedule_message(sched)
    sms_msg = format_sms_schedule_message(sched)

    cfg = db.execute(
        select(NotificationSettings).where(NotificationSettings.user_id == current_user.id)
    ).scalar_one_or_none()

    if cfg is not None:
        disp = dispatch_schedule_notification(
            db,
            current_user,
            cfg,
            whatsapp_message=wa_msg,
            sms_message=sms_msg,
            notification_type="daily",
            target_date=target,
            dedupe_prefix=f"daily:{target}",
            bypass_enabled_check=True,
        )
        return {
            "status": disp.whatsapp_status or disp.sms_status or "skipped",
            "whatsapp_status": disp.whatsapp_status,
            "sms_status": disp.sms_status,
            "fallback_triggered": disp.fallback_triggered,
            "error": " | ".join(disp.errors),
            "message_preview": wa_msg,
            "test_mode": get_settings().whatsapp_test_mode,
            "sms_test_mode": get_settings().sms_test_mode,
        }

    res = send_and_record_notification(
        db,
        current_user,
        message=wa_msg,
        notification_type="daily",
        target_date=target,
        dedupe_key=f"daily:{target}",
        bypass_enabled_check=True,
    )
    return {
        "status": res.status,
        "message_id": res.message_id,
        "error": res.error,
        "history_id": res.history_id,
        "message_preview": res.message,
        "test_mode": get_settings().whatsapp_test_mode,
    }


@router.post("/android-ack", status_code=status.HTTP_201_CREATED)
def record_android_notification(
    payload: AndroidNotificationAckRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    """Allow the Android app to mirror delivered local notifications into NotificationHistory."""
    entry = NotificationHistory(
        user_id=current_user.id,
        notification_type=payload.notification_type,
        channel="android",
        target_date=payload.target_date,
        dedupe_key=None,
        message=payload.message,
        status=payload.status,
        error_message=payload.error_message,
        meta_message_id="android_local",
    )
    db.add(entry)
    db.commit()
    db.refresh(entry)
    return {"id": entry.id, "status": entry.status}


@router.get("/history", response_model=list[NotificationHistoryResponse])
def get_history(
    limit: int = Query(default=50, ge=1, le=200),
    channel: str | None = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[NotificationHistoryResponse]:
    stmt = select(NotificationHistory).where(NotificationHistory.user_id == current_user.id)
    if channel and channel in {"whatsapp", "sms", "android"}:
        stmt = stmt.where(NotificationHistory.channel == channel)
    rows = db.execute(
        stmt.order_by(NotificationHistory.sent_at.desc(), NotificationHistory.id.desc()).limit(limit)
    ).scalars().all()
    return [NotificationHistoryResponse.model_validate(r) for r in rows]


@router.post("/device-token", status_code=status.HTTP_201_CREATED)
def register_device_token(
    payload: DeviceTokenRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    existing = db.execute(
        select(DeviceToken).where(DeviceToken.token == payload.token.strip())
    ).scalar_one_or_none()
    if existing:
        existing.user_id = current_user.id
        existing.platform = payload.platform
    else:
        db.add(DeviceToken(user_id=current_user.id, token=payload.token.strip(), platform=payload.platform))
    db.commit()
    return {"status": "registered", "fcm_configured": is_fcm_configured()}


@router.delete("/device-token", status_code=status.HTTP_204_NO_CONTENT)
def unregister_device_token(
    token: str = Query(..., min_length=16),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    row = db.execute(
        select(DeviceToken).where(DeviceToken.token == token.strip(), DeviceToken.user_id == current_user.id)
    ).scalar_one_or_none()
    if row:
        db.delete(row)
        db.commit()


@router.get("/announcements")
def list_user_announcements(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict]:
    from backend.models import Announcement

    rows = (
        db.execute(select(Announcement).order_by(Announcement.created_at.desc(), Announcement.id.desc()).limit(30))
        .scalars()
        .all()
    )
    my_email = current_user.email.strip().lower()
    out: list[dict] = []
    for a in rows:
        if a.target_scope == "emails":
            allowed = {e.strip().lower() for e in (a.target_emails or "").split(",") if e.strip()}
            if my_email not in allowed and not current_user.is_super_admin:
                continue
        out.append({
            "id": a.id,
            "title": a.title,
            "message": a.message,
            "target_scope": a.target_scope,
            "channels": a.channels,
            "created_by_email": a.created_by_email,
            "created_at": a.created_at.isoformat() if a.created_at else "",
        })
        if len(out) >= 10:
            break
    return out


@router.get("/scheduler-status")
def scheduler_status() -> dict:
    return {
        **get_scheduler_status(),
        "test_mode": get_settings().whatsapp_test_mode,
        "sms_test_mode": get_settings().sms_test_mode,
    }


@router.post("/cron-tick")
def trigger_cron_tick(request: Request, db: Session = Depends(get_db)) -> dict:
    """
    Protected endpoint for external free cron services (e.g., cron-job.org) to wake
    a sleeping Render Free web service and evaluate scheduled WhatsApp/SMS notifications.
    Requires X-Cron-Secret header matching CRON_SECRET env var.
    """
    expected = get_settings().cron_secret
    provided = request.headers.get("X-Cron-Secret", "")
    if not expected:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="CRON_SECRET is not configured on the server.",
        )
    if not provided or not hmac.compare_digest(expected, provided):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid cron secret.")
    return {"status": "ok", "summary": run_scheduler_tick(db)}


# --- Official Meta WhatsApp Cloud API Webhook Verification & Events ---
@router.get("/webhook")
def verify_meta_webhook(
    hub_mode: str = Query(default="", alias="hub.mode"),
    hub_verify_token: str = Query(default="", alias="hub.verify_token"),
    hub_challenge: str = Query(default="", alias="hub.challenge"),
):
    expected = get_settings().whatsapp_verify_token
    if hub_mode == "subscribe" and expected and hub_verify_token == expected:
        return PlainTextResponse(content=hub_challenge, status_code=200)
    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Webhook verification failed.")


@router.post("/webhook")
async def receive_meta_webhook(request: Request) -> dict:
    raw = await request.body()
    sig = request.headers.get("X-Hub-Signature-256", "")
    if not verify_webhook_signature(raw, sig):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid webhook signature.")
    try:
        payload = await request.json()
    except Exception:
        payload = {}
    logger.info("Received Meta WhatsApp webhook event: %s", str(payload)[:400])
    return {"status": "received"}
