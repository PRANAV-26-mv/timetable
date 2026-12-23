from __future__ import annotations

from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.auth import create_access_token, get_current_user, hash_password, verify_password
from backend.config import get_settings
from backend.database import get_db
from backend.models import NotificationSettings, User
from backend.schemas import AuthResponse, LoginRequest, RegisterRequest, UserProfileUpdate, UserResponse
from backend.utils.validators import is_valid_e164, normalize_phone_number

router = APIRouter(prefix="/api/auth", tags=["Authentication"])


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
    return AuthResponse(access_token=token, user=UserResponse.model_validate(user))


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
    token = create_access_token(user.id)
    return AuthResponse(access_token=token, user=UserResponse.model_validate(user))


@router.get("/me", response_model=UserResponse)
def get_me(current_user: User = Depends(get_current_user)) -> UserResponse:
    return UserResponse.model_validate(current_user)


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
    return UserResponse.model_validate(current_user)
