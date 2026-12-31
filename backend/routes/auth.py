from __future__ import annotations

import secrets
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.auth import create_access_token, get_current_user, hash_password, verify_password
from backend.config import get_settings
from backend.database import get_db
from backend.models import NotificationSettings, User
from backend.schemas import (
    AuthResponse,
    ForgotPasswordRequest,
    ForgotPasswordResetRequest,
    LoginRequest,
    RegisterRequest,
    UserProfileUpdate,
    UserResponse,
)
from backend.services.control_service import is_global_service_paused, is_mess_menu_enabled
from backend.services.sms_service import send_and_record_sms
from backend.utils.validators import is_valid_e164, normalize_phone_number

router = APIRouter(prefix="/api/auth", tags=["Authentication"])


def _user_response(db: Session, user: User) -> UserResponse:
    resp = UserResponse.model_validate(user)
    resp.global_service_paused = is_global_service_paused(db)
    resp.mess_menu_enabled = is_mess_menu_enabled(db)
    return resp


@router.post("/register", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
def register(payload: RegisterRequest, db: Session = Depends(get_db)) -> AuthResponse:
    email_norm = payload.email.strip().lower()
    existing = db.execute(select(User).where(User.email == email_norm)).scalar_one_or_none()
    if existing:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An account with this email already exists.",
        )

    phone = normalize_phone_number(payload.phone_number)
    if phone and not is_valid_e164(phone):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Please enter a valid mobile number with country code (e.g., +919876543210).",
        )

    is_admin = email_norm in get_settings().super_admin_email_set
    user = User(
        name=payload.name.strip(),
        email=email_norm,
        password_hash=hash_password(payload.password),
        phone_number=phone,
        timezone="Asia/Kolkata",
        whatsapp_consent=False,
        is_super_admin=is_admin,
    )
    db.add(user)
    db.flush()

    db.add(NotificationSettings(user_id=user.id, notification_time="07:00"))
    db.commit()
    db.refresh(user)

    token = create_access_token(user.id)
    return AuthResponse(access_token=token, user=_user_response(db, user))


@router.post("/login", response_model=AuthResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)) -> AuthResponse:
    email_norm = payload.email.strip().lower()
    user = db.execute(select(User).where(User.email == email_norm)).scalar_one_or_none()
    if not user or not verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password.",
        )
    if email_norm in get_settings().super_admin_email_set and not user.is_super_admin:
        user.is_super_admin = True
        db.commit()
        db.refresh(user)
    if getattr(user, "service_paused", False) and not user.is_super_admin:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Your service has been stopped by the Super Admin. Please contact your administrator to resume access.",
            headers={"X-Service-Paused": "true"},
        )
    token = create_access_token(user.id)
    return AuthResponse(access_token=token, user=_user_response(db, user))


@router.get("/me", response_model=UserResponse)
def get_me(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> UserResponse:
    return _user_response(db, current_user)


@router.patch("/me", response_model=UserResponse)
def update_me(
    payload: UserProfileUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> UserResponse:
    if payload.name is not None:
        current_user.name = payload.name.strip()
    if payload.phone_number is not None:
        phone = normalize_phone_number(payload.phone_number)
        if phone and not is_valid_e164(phone):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Please enter a valid mobile number with country code (e.g., +919876543210).",
            )
        if phone != current_user.phone_number:
            current_user.phone_verified = False
            current_user.phone_verified_at = None
        current_user.phone_number = phone
    if payload.timezone is not None:
        current_user.timezone = payload.timezone.strip() or "Asia/Kolkata"
    if payload.whatsapp_consent is not None:
        current_user.whatsapp_consent = payload.whatsapp_consent
        current_user.whatsapp_consent_at = datetime.now(timezone.utc) if payload.whatsapp_consent else None

    db.commit()
    db.refresh(current_user)
    return _user_response(db, current_user)


@router.post("/forgot-password/request")
def forgot_password_request(payload: ForgotPasswordRequest, db: Session = Depends(get_db)) -> dict:
    """
    Generate a 6-digit password reset OTP and send it via SMS.
    In SMS_TEST_MODE=true, returns dev_otp so recovery can be tested safely.
    """
    email_norm = payload.email.strip().lower()
    user = db.execute(select(User).where(User.email == email_norm)).scalar_one_or_none()
    env = get_settings()

    if not user:
        # Generic response avoids account enumeration
        return {
            "status": "sent",
            "message": "If an account with that email exists and has a phone number saved, a 6-digit OTP has been sent.",
            "sms_test_mode": env.sms_test_mode,
        }

    code = f"{secrets.randbelow(900000) + 100000:06d}"
    user.phone_otp_hash = hash_password(code)
    user.phone_otp_expires_at = datetime.now(timezone.utc) + timedelta(minutes=10)
    db.commit()

    sms_status = "simulated"
    if is_valid_e164(user.phone_number):
        sms_res = send_and_record_sms(
            db,
            user,
            message=f"Smart Timetable AI password reset code: {code}. Valid for 10 minutes.",
            notification_type="password_reset",
            target_date="",
            dedupe_key=None,
            require_consent=False,
        )
        sms_status = sms_res.status
    elif not env.sms_test_mode:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No mobile number is saved on this account. Ask a Super Admin to reset your password.",
        )

    resp: dict = {
        "status": sms_status,
        "message": "If an account with that email exists, a 6-digit reset code has been sent.",
        "sms_test_mode": env.sms_test_mode,
    }
    if env.sms_test_mode:
        resp["dev_otp"] = code
    return resp


@router.post("/forgot-password/reset")
def forgot_password_reset(payload: ForgotPasswordResetRequest, db: Session = Depends(get_db)) -> dict:
    email_norm = payload.email.strip().lower()
    user = db.execute(select(User).where(User.email == email_norm)).scalar_one_or_none()
    if not user or not user.phone_otp_hash or not user.phone_otp_expires_at:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No active reset code found. Request a new OTP first.",
        )

    expires = user.phone_otp_expires_at
    if expires.tzinfo is None:
        expires = expires.replace(tzinfo=timezone.utc)
    if datetime.now(timezone.utc) > expires:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Reset code expired. Please request a new OTP.",
        )

    if not verify_password(payload.code, user.phone_otp_hash):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid 6-digit reset code.",
        )

    user.password_hash = hash_password(payload.new_password)
    user.phone_otp_hash = ""
    user.phone_otp_expires_at = None
    db.commit()
    return {"status": "ok", "message": "Password reset successfully. You can now sign in with your new password."}
