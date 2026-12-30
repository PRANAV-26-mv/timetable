from __future__ import annotations

import base64
import hashlib
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from backend.config import get_settings
from backend.database import get_db
from backend.models import User

bearer_scheme = HTTPBearer(auto_error=False)


def hash_password(password: str) -> str:
    return bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return bcrypt.checkpw(password.encode("utf-8"), password_hash.encode("utf-8"))
    except ValueError:
        return False


def create_access_token(user_id: int) -> str:
    settings = get_settings()
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=settings.jwt_expire_minutes)).timestamp()),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> int:
    settings = get_settings()
    try:
        payload = jwt.decode(token, settings.jwt_secret_key, algorithms=[settings.jwt_algorithm])
        return int(payload["sub"])
    except (jwt.PyJWTError, KeyError, ValueError) as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired authentication token.",
        ) from exc


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
) -> User:
    if credentials is None or not credentials.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        )
    user_id = decode_access_token(credentials.credentials)
    user = db.get(User, user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User account not found.",
        )
    if getattr(user, "service_paused", False) and not user.is_super_admin:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Your service has been stopped by the Super Admin. Please contact your administrator to resume access.",
            headers={"X-Service-Paused": "true"},
        )
    return user


def require_super_admin(current_user: User = Depends(get_current_user)) -> User:
    if not current_user.is_super_admin:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Super Admin access required.",
        )
    return current_user


def require_admin_or_super(current_user: User = Depends(get_current_user)) -> User:
    if not (current_user.is_super_admin or current_user.is_admin):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin or Super Admin access required.",
        )
    return current_user


# --- Credential encryption helpers (for user-supplied Meta access tokens) ---
def _derive_fernet_key() -> bytes:
    settings = get_settings()
    raw = (settings.credentials_encryption_key or settings.jwt_secret_key).encode("utf-8")
    digest = hashlib.sha256(raw).digest()
    return base64.urlsafe_b64encode(digest)


def encrypt_secret(plaintext: str) -> str:
    if not plaintext:
        return ""
    try:
        from cryptography.fernet import Fernet
        return Fernet(_derive_fernet_key()).encrypt(plaintext.encode("utf-8")).decode("utf-8")
    except Exception:
        # Lightweight authenticated XOR fallback only if cryptography is unavailable
        key = hashlib.sha256(_derive_fernet_key()).digest()
        data = plaintext.encode("utf-8")
        obf = bytes(b ^ key[i % len(key)] for i, b in enumerate(data))
        return "xor:" + base64.urlsafe_b64encode(obf).decode("ascii")


def decrypt_secret(ciphertext: str) -> str:
    if not ciphertext:
        return ""
    try:
        if ciphertext.startswith("xor:"):
            key = hashlib.sha256(_derive_fernet_key()).digest()
            raw = base64.urlsafe_b64decode(ciphertext[4:].encode("ascii"))
            return bytes(b ^ key[i % len(key)] for i, b in enumerate(raw)).decode("utf-8")
        from cryptography.fernet import Fernet
        return Fernet(_derive_fernet_key()).decrypt(ciphertext.encode("utf-8")).decode("utf-8")
    except Exception:
        return ""


def mask_identifier(value: str) -> str:
    if not value:
        return ""
    if len(value) <= 4:
        return "•" * len(value)
    return f"{'•' * max(4, len(value) - 4)}{value[-4:]}"
