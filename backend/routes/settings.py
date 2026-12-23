from __future__ import annotations

import secrets
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.auth import encrypt_secret, get_current_user, hash_password, mask_identifier, verify_password
from backend.config import get_settings
from backend.database import get_db
from backend.models import NotificationSettings, User
from backend.schemas import (
    NotificationSettingsResponse,
    NotificationSettingsUpdate,
    PhoneVerifyOtpRequest,
    WhatsAppCredentialsUpdate,
)
from backend.services.sms_service import is_sms_configured, send_and_record_sms
from backend.utils.validators import is_valid_e164, normalize_phone_number

router = APIRouter(prefix="/api/settings", tags=["Notification & WhatsApp Settings"])


def _get_or_create_settings(db: Session, user: User) -> NotificationSettings:
    cfg = db.execute(
        select(NotificationSettings).where(NotificationSettings.user_id == user.id)
    ).scalar_one_or_none()
    if not cfg:
        cfg = NotificationSettings(user_id=user.id, notification_time="07:00")
        db.add(cfg)
        db.commit()
        db.refresh(cfg)
    return cfg


def _build_response(user: User, cfg: NotificationSettings) -> NotificationSettingsResponse:
    env = get_settings()
    has_custom = bool(cfg.whatsapp_phone_number_id and cfg.whatsapp_access_token_encrypted)
    env_configured = bool(env.whatsapp_phone_number_id and env.whatsapp_access_token)
    return NotificationSettingsResponse(
        phone_number=user.phone_number,
        phone_verified=bool(user.phone_verified),
        whatsapp_consent=user.whatsapp_consent,
        timezone=user.timezone,
        notification_time=cfg.notification_time,
        whatsapp_enabled=cfg.whatsapp_enabled,
        sms_enabled=bool(cfg.sms_enabled),
        sms_fallback_enabled=bool(cfg.sms_fallback_enabled),
        android_notifications_enabled=bool(cfg.android_notifications_enabled),
        delivery_mode=cfg.delivery_mode or "whatsapp_only",
        reminder_enabled=cfg.reminder_enabled,
        first_class_reminder_enabled=cfg.first_class_reminder_enabled,
        per_class_reminder_enabled=cfg.per_class_reminder_enabled,
        per_class_reminder_minutes=cfg.per_class_reminder_minutes,
        change_alert_enabled=cfg.change_alert_enabled,
        tomorrow_preview_enabled=cfg.tomorrow_preview_enabled,
        tomorrow_preview_time=cfg.tomorrow_preview_time,
        use_template=cfg.use_template,
        template_name=cfg.template_name or env.whatsapp_default_template_name,
        template_language=cfg.template_language or env.whatsapp_default_template_lang,
        has_custom_credentials=has_custom,
        whatsapp_phone_number_id_masked=mask_identifier(cfg.whatsapp_phone_number_id or env.whatsapp_phone_number_id),
        whatsapp_business_account_id_masked=mask_identifier(
            cfg.whatsapp_business_account_id or env.whatsapp_business_account_id
        ),
        env_configured=env_configured,
        test_mode=env.whatsapp_test_mode,
        sms_test_mode=env.sms_test_mode,
        sms_configured=is_sms_configured(),
    )


@router.get("/notifications", response_model=NotificationSettingsResponse)
def get_notification_settings(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> NotificationSettingsResponse:
    cfg = _get_or_create_settings(db, current_user)
    return _build_response(current_user, cfg)


@router.patch("/notifications", response_model=NotificationSettingsResponse)
def update_notification_settings(
    payload: NotificationSettingsUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> NotificationSettingsResponse:
    cfg = _get_or_create_settings(db, current_user)

    if payload.phone_number is not None:
        phone = normalize_phone_number(payload.phone_number)
        if phone and not is_valid_e164(phone):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Enter a valid WhatsApp/SMS number with country code (e.g., +919876543210).",
            )
        if phone != current_user.phone_number:
            current_user.phone_verified = False
            current_user.phone_verified_at = None
        current_user.phone_number = phone

    if payload.whatsapp_consent is not None:
        current_user.whatsapp_consent = payload.whatsapp_consent
        current_user.whatsapp_consent_at = datetime.now(timezone.utc) if payload.whatsapp_consent else None

    if payload.whatsapp_enabled is True or payload.sms_enabled is True:
        if not current_user.whatsapp_consent:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Please grant messaging consent before activating WhatsApp or SMS notifications.",
            )
        if not is_valid_e164(current_user.phone_number):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Please enter a valid mobile number with country code first.",
            )

    fields = [
        "notification_time",
        "whatsapp_enabled",
        "sms_enabled",
        "sms_fallback_enabled",
        "android_notifications_enabled",
        "delivery_mode",
        "reminder_enabled",
        "first_class_reminder_enabled",
        "per_class_reminder_enabled",
        "per_class_reminder_minutes",
        "change_alert_enabled",
        "tomorrow_preview_enabled",
        "tomorrow_preview_time",
        "use_template",
        "template_name",
        "template_language",
    ]
    data = payload.model_dump(exclude_unset=True)
    for field in fields:
        if field in data and data[field] is not None:
            setattr(cfg, field, data[field])

    db.commit()
    db.refresh(current_user)
    db.refresh(cfg)
    return _build_response(current_user, cfg)


@router.put("/whatsapp-credentials", response_model=NotificationSettingsResponse)
def update_whatsapp_credentials(
    payload: WhatsAppCredentialsUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> NotificationSettingsResponse:
    """Securely save Meta WhatsApp Cloud API credentials encrypted server-side."""
    cfg = _get_or_create_settings(db, current_user)

    if payload.clear_credentials:
        cfg.whatsapp_phone_number_id = ""
        cfg.whatsapp_business_account_id = ""
        cfg.whatsapp_access_token_encrypted = ""
    else:
        if payload.whatsapp_phone_number_id is not None and payload.whatsapp_phone_number_id.strip():
            cfg.whatsapp_phone_number_id = payload.whatsapp_phone_number_id.strip()
        if payload.whatsapp_business_account_id is not None and payload.whatsapp_business_account_id.strip():
            cfg.whatsapp_business_account_id = payload.whatsapp_business_account_id.strip()
        if payload.whatsapp_access_token is not None and payload.whatsapp_access_token.strip():
            cfg.whatsapp_access_token_encrypted = encrypt_secret(payload.whatsapp_access_token.strip())

    db.commit()
    db.refresh(cfg)
    return _build_response(current_user, cfg)


@router.post("/phone/send-otp")
def send_phone_verification_otp(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    """Send a 6-digit verification OTP to the user's phone via SMS (returns code in SMS_TEST_MODE only)."""
    if not is_valid_e164(current_user.phone_number):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Save a valid mobile number with country code first (e.g., +919876543210).",
        )

    code = f"{secrets.randbelow(900000) + 100000:06d}"
    current_user.phone_otp_hash = hash_password(code)
    current_user.phone_otp_expires_at = datetime.now(timezone.utc) + timedelta(minutes=10)
    db.commit()

    sms_res = send_and_record_sms(
        db,
        current_user,
        message=f"Smart Timetable AI verification code: {code}. Valid for 10 minutes.",
        notification_type="otp",
        target_date="",
        dedupe_key=None,
        require_consent=False,
    )

    resp: dict = {
        "status": sms_res.status,
        "message": "Verification OTP sent." if sms_res.status in {"sent", "simulated"} else sms_res.error,
        "sms_test_mode": get_settings().sms_test_mode,
    }
    if get_settings().sms_test_mode:
        resp["dev_otp"] = code
    return resp


@router.post("/phone/verify-otp")
def verify_phone_otp(
    payload: PhoneVerifyOtpRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    if not current_user.phone_otp_hash or not current_user.phone_otp_expires_at:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No active verification OTP found. Request a new code first.",
        )

    expires = current_user.phone_otp_expires_at
    if expires.tzinfo is None:
        expires = expires.replace(tzinfo=timezone.utc)
    if datetime.now(timezone.utc) > expires:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Verification OTP expired. Please request a new code.",
        )

    if not verify_password(payload.code, current_user.phone_otp_hash):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid verification code.",
        )

    current_user.phone_verified = True
    current_user.phone_verified_at = datetime.now(timezone.utc)
    current_user.phone_otp_hash = ""
    current_user.phone_otp_expires_at = None
    db.commit()
    return {"phone_verified": True, "phone_number": current_user.phone_number}
