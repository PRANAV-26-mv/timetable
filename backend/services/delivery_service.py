from __future__ import annotations

from dataclasses import dataclass, field

from sqlalchemy.orm import Session

from backend.models import NotificationSettings, User
from backend.services.control_service import is_global_service_paused
from backend.services.sms_service import send_and_record_sms
from backend.services.whatsapp_service import send_and_record_notification


@dataclass
class DispatchResult:
    whatsapp_status: str | None = None
    sms_status: str | None = None
    fallback_triggered: bool = False
    errors: list[str] = field(default_factory=list)

    @property
    def any_success(self) -> bool:
        return (self.whatsapp_status in {"sent", "simulated"}) or (self.sms_status in {"sent", "simulated"})


def resolve_effective_channels(cfg: NotificationSettings) -> tuple[bool, bool]:
    """Determine (send_whatsapp, send_sms) from delivery_mode + individual toggles."""
    mode = (cfg.delivery_mode or "whatsapp_only").lower()
    if mode == "both":
        return (True if cfg.whatsapp_enabled or cfg.sms_enabled else False, True if cfg.sms_enabled or cfg.whatsapp_enabled else False)
    if mode == "sms_only":
        return (False, bool(cfg.sms_enabled))
    # whatsapp_only (default)
    return (bool(cfg.whatsapp_enabled), False)


def dispatch_schedule_notification(
    db: Session,
    user: User,
    cfg: NotificationSettings,
    *,
    whatsapp_message: str,
    sms_message: str,
    notification_type: str = "daily",
    target_date: str = "",
    dedupe_prefix: str | None = None,
    bypass_enabled_check: bool = False,
) -> DispatchResult:
    """
    Cloud-side multi-channel dispatcher supporting:
      - whatsapp_only
      - sms_only
      - both
      - automatic SMS fallback when WhatsApp delivery fails and sms_fallback_enabled is True
    """
    result = DispatchResult()

    # Always enforce global & per-user Super Admin service pauses (even on manual Send/Test!)
    if is_global_service_paused(db):
        result.whatsapp_status = "skipped"
        result.sms_status = "skipped"
        result.errors.append("Global service is stopped by Super Admin.")
        return result
    if getattr(user, "service_paused", False):
        result.whatsapp_status = "skipped"
        result.sms_status = "skipped"
        result.errors.append("Notification service is stopped for this email by Super Admin.")
        return result

    if bypass_enabled_check:
        send_wa = (cfg.delivery_mode in {"whatsapp_only", "both"}) or (not cfg.sms_enabled and cfg.whatsapp_enabled)
        send_sms = (cfg.delivery_mode in {"sms_only", "both"})
        if not send_wa and not send_sms:
            send_wa = True
    else:
        send_wa, send_sms = resolve_effective_channels(cfg)

    if send_wa:
        wa_res = send_and_record_notification(
            db,
            user,
            message=whatsapp_message,
            notification_type=notification_type,
            target_date=target_date,
            dedupe_key=f"{dedupe_prefix}:whatsapp" if dedupe_prefix else None,
            bypass_enabled_check=True,
        )
        result.whatsapp_status = wa_res.status
        if wa_res.status == "failed" and wa_res.error:
            result.errors.append(f"WhatsApp: {wa_res.error}")
            # Automatic SMS fallback on WhatsApp failure
            if cfg.sms_fallback_enabled and not send_sms:
                result.fallback_triggered = True
                fb_res = send_and_record_sms(
                    db,
                    user,
                    message=sms_message,
                    notification_type=f"{notification_type}_fallback",
                    target_date=target_date,
                    dedupe_key=f"{dedupe_prefix}:sms_fallback" if dedupe_prefix else None,
                )
                result.sms_status = fb_res.status
                if fb_res.status == "failed" and fb_res.error:
                    result.errors.append(f"SMS fallback: {fb_res.error}")

    if send_sms:
        sms_res = send_and_record_sms(
            db,
            user,
            message=sms_message,
            notification_type=notification_type,
            target_date=target_date,
            dedupe_key=f"{dedupe_prefix}:sms" if dedupe_prefix else None,
        )
        result.sms_status = sms_res.status
        if sms_res.status == "failed" and sms_res.error:
            result.errors.append(f"SMS: {sms_res.error}")

    return result
