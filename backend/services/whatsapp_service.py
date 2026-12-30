from __future__ import annotations

import hashlib
import hmac
import logging
import time
from dataclasses import dataclass

import httpx
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from backend.auth import decrypt_secret
from backend.config import get_settings
from backend.models import NotificationHistory, NotificationSettings, User
from backend.utils.time_utils import format_time_12h
from backend.utils.validators import is_valid_e164, phone_digits_only

logger = logging.getLogger(__name__)


@dataclass
class SendResult:
    status: str  # sent | simulated | failed | skipped
    message_id: str = ""
    error: str = ""
    history_id: int | None = None
    message: str = ""


def format_daily_schedule_message(schedule: dict, greeting: str = "Good Morning! ☀️", header_note: str = "") -> str:
    """Build clean WhatsApp daily schedule text using actual extracted timetable records."""
    classes = schedule.get("classes", [])
    day_name = schedule.get("day_name", "")
    is_holiday = schedule.get("is_holiday", False)
    holiday_title = schedule.get("holiday_title", "")
    is_special = schedule.get("is_special_working_day", False)
    effective_day = schedule.get("effective_day", day_name)

    if is_holiday and not is_special:
        lines = [
            greeting,
            "",
            f"Today ({day_name}) is marked as a holiday{': ' + holiday_title if holiday_title else ''}.",
            "",
            "You have no scheduled classes today.",
            "",
            "Enjoy your day!",
        ]
        return "\n".join(lines)

    if not classes:
        return "\n".join([
            greeting,
            "",
            "You have no scheduled classes today.",
            "",
            "Enjoy your day!",
        ])

    day_label = f"{day_name} (Following {effective_day} timetable)" if is_special and effective_day != day_name else day_name
    intro = header_note or "Here is your college schedule for today."

    lines = [
        greeting,
        "",
        intro,
        "",
        f"📅 {day_label}",
        "",
        "━━━━━━━━━━━━━━",
    ]

    for cls in classes:
        start_str = cls.get("start_display") or format_time_12h(cls.get("start_time", ""))
        end_str = cls.get("end_display") or format_time_12h(cls.get("end_time", ""))
        subject = cls.get("subject", "Class")
        code = cls.get("subject_code", "")
        title = f"{subject} ({code})" if code else subject
        classroom = cls.get("classroom", "") or "As assigned"
        faculty = cls.get("faculty", "")
        tag = " [Rescheduled]" if cls.get("status") == "rescheduled" else (" [Added]" if cls.get("status") == "added" else "")

        lines.append("")
        lines.append(f"⏰ {start_str} – {end_str}")
        lines.append(f"📚 {title}{tag}")
        lines.append(f"🏫 Classroom: {classroom}")
        if faculty:
            lines.append(f"👨‍🏫 {faculty}")

    cancelled = schedule.get("cancelled_classes", [])
    if cancelled:
        lines.append("")
        lines.append("Cancelled today:")
        for c in cancelled:
            lines.append(f"• {c.get('subject')} ({c.get('start_display')})")

    lines.extend([
        "",
        "━━━━━━━━━━━━━━",
        "",
        f"🎯 Total Classes: {len(classes)}",
        "",
        "Have a productive day! 🚀",
    ])
    return "\n".join(lines)


def format_tomorrow_preview_message(schedule: dict) -> str:
    return format_daily_schedule_message(
        schedule,
        greeting="Evening Preview 🌙",
        header_note="Here is your college schedule for tomorrow.",
    )


def format_class_reminder_message(cls: dict, minutes_before: int) -> str:
    start_str = cls.get("start_display") or format_time_12h(cls.get("start_time", ""))
    end_str = cls.get("end_display") or format_time_12h(cls.get("end_time", ""))
    classroom = cls.get("classroom") or "As assigned"
    lines = [
        f"Class Reminder ⏰ (in {minutes_before} min)",
        "",
        f"📚 {cls.get('subject', 'Class')}",
        f"🕒 {start_str} – {end_str}",
        f"🏫 Classroom: {classroom}",
    ]
    if cls.get("faculty"):
        lines.append(f"👨‍🏫 {cls['faculty']}")
    return "\n".join(lines)


def resolve_whatsapp_credentials(notif_settings: NotificationSettings | None) -> tuple[str, str]:
    """Return (phone_number_id, access_token) from user override or server environment."""
    env = get_settings()
    phone_id = (notif_settings.whatsapp_phone_number_id if notif_settings else "") or env.whatsapp_phone_number_id
    enc_token = notif_settings.whatsapp_access_token_encrypted if notif_settings else ""
    token = decrypt_secret(enc_token) if enc_token else ""
    if not token:
        token = env.whatsapp_access_token
    return phone_id.strip(), token.strip()


def verify_webhook_signature(raw_body: bytes, signature_header: str) -> bool:
    """Verify Meta X-Hub-Signature-256 header when WHATSAPP_APP_SECRET is configured."""
    app_secret = get_settings().whatsapp_app_secret
    if not app_secret:
        return True
    if not signature_header or not signature_header.startswith("sha256="):
        return False
    expected = hmac.new(app_secret.encode("utf-8"), raw_body, hashlib.sha256).hexdigest()
    provided = signature_header.split("sha256=", 1)[1].strip()
    return hmac.compare_digest(expected, provided)


def _send_via_meta_cloud_api(
    *,
    to_phone: str,
    message: str,
    phone_number_id: str,
    access_token: str,
    use_template: bool = False,
    template_name: str = "",
    template_language: str = "en_US",
    max_retries: int = 3,
) -> tuple[bool, str, str]:
    """
    Call the official Meta WhatsApp Cloud API with bounded retry/backoff.
    Returns (ok, meta_message_id, error_message).
    """
    env = get_settings()
    url = f"https://graph.facebook.com/{env.whatsapp_api_version}/{phone_number_id}/messages"
    headers = {
        "Authorization": f"Bearer {access_token}",
        "Content-Type": "application/json",
    }
    recipient = phone_digits_only(to_phone)

    if use_template and template_name:
        payload: dict = {
            "messaging_product": "whatsapp",
            "to": recipient,
            "type": "template",
            "template": {
                "name": template_name,
                "language": {"code": template_language or "en_US"},
                "components": [
                    {
                        "type": "body",
                        "parameters": [{"type": "text", "text": message[:1000]}],
                    }
                ],
            },
        }
    else:
        payload = {
            "messaging_product": "whatsapp",
            "recipient_type": "individual",
            "to": recipient,
            "type": "text",
            "text": {"preview_url": False, "body": message[:4096]},
        }

    last_error = ""
    for attempt in range(1, max_retries + 1):
        try:
            resp = httpx.post(url, headers=headers, json=payload, timeout=15.0)
            if 200 <= resp.status_code < 300:
                data = resp.json()
                msg_id = ""
                if isinstance(data.get("messages"), list) and data["messages"]:
                    msg_id = str(data["messages"][0].get("id", ""))
                return True, msg_id, ""

            try:
                err_json = resp.json()
                err_obj = err_json.get("error", {})
                last_error = f"Meta API {resp.status_code}: {err_obj.get('message', resp.text[:250])}"
            except Exception:
                last_error = f"Meta API {resp.status_code}: {resp.text[:250]}"

            # Do not retry client errors except rate limit (429)
            if 400 <= resp.status_code < 500 and resp.status_code != 429:
                return False, "", last_error
        except httpx.RequestError as exc:
            last_error = f"Network error contacting Meta WhatsApp API: {exc}"

        if attempt < max_retries:
            time.sleep(1.5 * attempt)

    return False, "", last_error


def send_and_record_notification(
    db: Session,
    user: User,
    *,
    message: str,
    notification_type: str = "daily",
    target_date: str = "",
    dedupe_key: str | None = None,
    bypass_enabled_check: bool = False,
) -> SendResult:
    """
    Validate consent, phone number, duplicate guard, and send via Meta WhatsApp Cloud API
    (or record as 'simulated' when WHATSAPP_TEST_MODE=true).
    """
    settings = get_settings()

    # Always enforce Super Admin global & per-email service pause
    from backend.services.control_service import is_global_service_paused
    if is_global_service_paused(db):
        return SendResult(status="skipped", error="Global service is stopped by Super Admin.", message=message)
    if getattr(user, "service_paused", False):
        return SendResult(status="skipped", error="Notification service is stopped for this email by Super Admin.", message=message)

    notif_settings = db.execute(
        select(NotificationSettings).where(NotificationSettings.user_id == user.id)
    ).scalar_one_or_none()

    # Duplicate prevention guard
    if dedupe_key:
        existing = db.execute(
            select(NotificationHistory).where(
                NotificationHistory.user_id == user.id,
                NotificationHistory.dedupe_key == dedupe_key,
            )
        ).scalar_one_or_none()
        if existing and existing.status in {"sent", "simulated"}:
            return SendResult(
                status="skipped",
                error="Duplicate notification prevented for this date/event.",
                history_id=existing.id,
                message=message,
            )

    def _save_history(status: str, error: str = "", meta_id: str = "") -> NotificationHistory:
        entry = NotificationHistory(
            user_id=user.id,
            notification_type=notification_type,
            channel="whatsapp",
            target_date=target_date,
            dedupe_key=dedupe_key if status in {"sent", "simulated"} else None,
            message=message,
            status=status,
            error_message=error,
            meta_message_id=meta_id,
        )
        db.add(entry)
        try:
            db.commit()
            db.refresh(entry)
        except IntegrityError:
            db.rollback()
            # Race-condition duplicate safely caught by unique constraint
            existing_row = db.execute(
                select(NotificationHistory).where(
                    NotificationHistory.user_id == user.id,
                    NotificationHistory.dedupe_key == dedupe_key,
                )
            ).scalar_one()
            return existing_row
        return entry

    if not bypass_enabled_check and (not notif_settings or not notif_settings.whatsapp_enabled):
        return SendResult(status="skipped", error="WhatsApp notifications are disabled for this account.", message=message)

    if not user.whatsapp_consent:
        entry = _save_history("failed", error="WhatsApp notification consent has not been granted.")
        return SendResult(status="failed", error=entry.error_message, history_id=entry.id, message=message)

    if not is_valid_e164(user.phone_number):
        entry = _save_history("failed", error="Valid WhatsApp mobile number with country code (e.g., +919876543210) is required.")
        return SendResult(status="failed", error=entry.error_message, history_id=entry.id, message=message)

    # Test Mode: safely simulate delivery without hitting Meta servers
    if settings.whatsapp_test_mode:
        sim_id = f"sim_{int(time.time() * 1000)}"
        entry = _save_history("simulated", error="", meta_id=sim_id)
        logger.info("[TEST MODE] Simulated WhatsApp %s to %s (id=%s)", notification_type, user.phone_number, sim_id)
        return SendResult(status="simulated", message_id=sim_id, history_id=entry.id, message=message)

    phone_id, access_token = resolve_whatsapp_credentials(notif_settings)
    if not phone_id or not access_token:
        entry = _save_history(
            "failed",
            error="Meta WhatsApp Cloud API credentials (Phone Number ID / Access Token) are missing. Configure them in backend/.env or Notification Settings.",
        )
        return SendResult(status="failed", error=entry.error_message, history_id=entry.id, message=message)

    use_template = bool(notif_settings.use_template) if notif_settings else settings.whatsapp_use_template
    tpl_name = (notif_settings.template_name if notif_settings else "") or settings.whatsapp_default_template_name
    tpl_lang = (notif_settings.template_language if notif_settings else "") or settings.whatsapp_default_template_lang

    ok, meta_id, err = _send_via_meta_cloud_api(
        to_phone=user.phone_number,
        message=message,
        phone_number_id=phone_id,
        access_token=access_token,
        use_template=use_template,
        template_name=tpl_name,
        template_language=tpl_lang,
    )
    status = "sent" if ok else "failed"
    entry = _save_history(status, error=err, meta_id=meta_id)
    return SendResult(status=status, message_id=meta_id, error=err, history_id=entry.id, message=message)
