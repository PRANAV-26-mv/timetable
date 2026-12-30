from __future__ import annotations

import logging
import re
import time
from dataclasses import dataclass

import httpx
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from backend.config import get_settings
from backend.models import NotificationHistory, User
from backend.utils.validators import is_valid_e164

logger = logging.getLogger(__name__)


@dataclass
class SMSSendResult:
    status: str  # sent | simulated | failed | skipped
    provider_id: str = ""
    error: str = ""
    history_id: int | None = None
    message: str = ""


def format_sms_schedule_message(schedule: dict, heading: str = "Good Morning!") -> str:
    """Format a compact, carrier-safe plain-text SMS version of the daily schedule."""
    classes = schedule.get("classes", [])
    day_name = schedule.get("day_name", "")
    is_holiday = schedule.get("is_holiday", False)
    holiday_title = schedule.get("holiday_title", "")
    is_special = schedule.get("is_special_working_day", False)
    effective_day = schedule.get("effective_day", day_name)

    if is_holiday and not is_special:
        reason = f": {holiday_title}" if holiday_title else ""
        return f"{heading} Today ({day_name}) is a holiday{reason}. No scheduled classes today."

    if not classes:
        return f"{heading} You have no scheduled classes today ({day_name}). Enjoy your day!"

    day_label = f"{day_name} ({effective_day} timetable)" if is_special and effective_day != day_name else day_name
    lines = [f"{heading} {day_label} Schedule:"]
    for cls in classes:
        start = cls.get("start_display") or cls.get("start_time", "")
        end = cls.get("end_display") or cls.get("end_time", "")
        room = cls.get("classroom") or "As assigned"
        subj = re.sub(r"\s+", " ", cls.get("subject", "Class")).strip()
        lines.append(f"- {start}-{end}: {subj} ({room})")
    lines.append(f"Total: {len(classes)} class(es).")
    return "\n".join(lines)


def is_sms_configured() -> bool:
    env = get_settings()
    if env.sms_provider.lower() == "generic_http":
        return bool(env.sms_webhook_url)
    return bool(env.twilio_account_sid and env.twilio_auth_token and env.twilio_from_number)


def _send_via_twilio(to_phone: str, body: str, max_retries: int = 3) -> tuple[bool, str, str]:
    env = get_settings()
    url = f"https://api.twilio.com/2010-04-01/Accounts/{env.twilio_account_sid}/Messages.json"
    data = {
        "To": to_phone,
        "From": env.twilio_from_number,
        "Body": body[:1500],
    }

    last_error = ""
    for attempt in range(1, max_retries + 1):
        try:
            resp = httpx.post(
                url,
                data=data,
                auth=(env.twilio_account_sid, env.twilio_auth_token),
                timeout=15.0,
            )
            if 200 <= resp.status_code < 300:
                payload = resp.json()
                return True, str(payload.get("sid", "")), ""
            last_error = f"Twilio SMS {resp.status_code}: {resp.text[:250]}"
            if 400 <= resp.status_code < 500 and resp.status_code != 429:
                return False, "", last_error
        except httpx.RequestError as exc:
            last_error = f"Network error contacting SMS provider: {exc}"
        if attempt < max_retries:
            time.sleep(1.5 * attempt)
    return False, "", last_error


def _send_via_generic_http(to_phone: str, body: str, max_retries: int = 3) -> tuple[bool, str, str]:
    env = get_settings()
    headers = {"Content-Type": "application/json"}
    if env.sms_api_key:
        headers["Authorization"] = f"Bearer {env.sms_api_key}"
    payload = {"to": to_phone, "message": body[:1500]}

    last_error = ""
    for attempt in range(1, max_retries + 1):
        try:
            resp = httpx.post(env.sms_webhook_url, json=payload, headers=headers, timeout=15.0)
            if 200 <= resp.status_code < 300:
                try:
                    data = resp.json()
                    msg_id = str(data.get("id") or data.get("message_id") or "")
                except Exception:
                    msg_id = ""
                return True, msg_id, ""
            last_error = f"SMS gateway {resp.status_code}: {resp.text[:250]}"
            if 400 <= resp.status_code < 500 and resp.status_code != 429:
                return False, "", last_error
        except httpx.RequestError as exc:
            last_error = f"Network error contacting SMS gateway: {exc}"
        if attempt < max_retries:
            time.sleep(1.5 * attempt)
    return False, "", last_error


def send_and_record_sms(
    db: Session,
    user: User,
    *,
    message: str,
    notification_type: str = "daily",
    target_date: str = "",
    dedupe_key: str | None = None,
    require_consent: bool = True,
) -> SMSSendResult:
    """Send SMS via configured cloud provider (or simulate safely when SMS_TEST_MODE=true)."""
    env = get_settings()

    # Enforce Super Admin pause for schedule/notification SMS (allow security OTP / password reset)
    if notification_type not in {"password_reset", "phone_otp"}:
        from backend.services.control_service import is_global_service_paused
        if is_global_service_paused(db):
            return SMSSendResult(status="skipped", error="Global service is stopped by Super Admin.", message=message)
        if getattr(user, "service_paused", False):
            return SMSSendResult(status="skipped", error="Notification service is stopped for this email by Super Admin.", message=message)

    if dedupe_key:
        existing = db.execute(
            select(NotificationHistory).where(
                NotificationHistory.user_id == user.id,
                NotificationHistory.dedupe_key == dedupe_key,
            )
        ).scalar_one_or_none()
        if existing and existing.status in {"sent", "simulated"}:
            return SMSSendResult(
                status="skipped",
                error="Duplicate SMS prevented for this date/event.",
                history_id=existing.id,
                message=message,
            )

    def _save(status: str, error: str = "", provider_id: str = "") -> NotificationHistory:
        entry = NotificationHistory(
            user_id=user.id,
            notification_type=notification_type,
            channel="sms",
            target_date=target_date,
            dedupe_key=dedupe_key if status in {"sent", "simulated"} else None,
            message=message,
            status=status,
            error_message=error,
            meta_message_id=provider_id,
        )
        db.add(entry)
        try:
            db.commit()
            db.refresh(entry)
        except IntegrityError:
            db.rollback()
            return db.execute(
                select(NotificationHistory).where(
                    NotificationHistory.user_id == user.id,
                    NotificationHistory.dedupe_key == dedupe_key,
                )
            ).scalar_one()
        return entry

    if require_consent and not user.whatsapp_consent:
        entry = _save("failed", error="Messaging consent has not been granted.")
        return SMSSendResult(status="failed", error=entry.error_message, history_id=entry.id, message=message)

    if not is_valid_e164(user.phone_number):
        entry = _save("failed", error="Valid mobile number with country code (e.g., +919876543210) is required.")
        return SMSSendResult(status="failed", error=entry.error_message, history_id=entry.id, message=message)

    if env.sms_test_mode:
        sim_id = f"sms_sim_{int(time.time() * 1000)}"
        entry = _save("simulated", provider_id=sim_id)
        logger.info("[SMS TEST MODE] Simulated SMS %s to %s (id=%s)", notification_type, user.phone_number, sim_id)
        return SMSSendResult(status="simulated", provider_id=sim_id, history_id=entry.id, message=message)

    if not is_sms_configured():
        entry = _save(
            "failed",
            error="SMS provider credentials are not configured in backend/.env.",
        )
        return SMSSendResult(status="failed", error=entry.error_message, history_id=entry.id, message=message)

    if env.sms_provider.lower() == "generic_http":
        ok, pid, err = _send_via_generic_http(user.phone_number, message)
    else:
        ok, pid, err = _send_via_twilio(user.phone_number, message)

    entry = _save("sent" if ok else "failed", error=err, provider_id=pid)
    return SMSSendResult(status=entry.status, provider_id=pid, error=err, history_id=entry.id, message=message)
