from __future__ import annotations

import json
import logging
from dataclasses import dataclass

import httpx
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.config import get_settings
from backend.models import DeviceToken, NotificationHistory

logger = logging.getLogger(__name__)


@dataclass
class FCMResult:
    status: str  # sent | skipped | failed
    sent_count: int = 0
    error: str = ""


def is_fcm_configured() -> bool:
    cfg = get_settings()
    return bool(cfg.firebase_service_account_json.strip())


def _get_service_account_info() -> dict | None:
    raw = get_settings().firebase_service_account_json.strip()
    if not raw:
        return None
    try:
        data = json.loads(raw)
        if isinstance(data, dict) and data.get("client_email") and data.get("private_key"):
            return data
    except Exception as exc:
        logger.warning("Invalid FIREBASE_SERVICE_ACCOUNT_JSON: %s", exc)
    return None


def _get_access_token(sa_info: dict) -> str | None:
    """Exchange service-account JSON for a short-lived Google OAuth2 token (FCM HTTP v1)."""
    try:
        import time
        import jwt

        now = int(time.time())
        claims = {
            "iss": sa_info["client_email"],
            "scope": "https://www.googleapis.com/auth/firebase.messaging",
            "aud": "https://oauth2.googleapis.com/token",
            "iat": now,
            "exp": now + 3600,
        }
        assertion = jwt.encode(claims, sa_info["private_key"], algorithm="RS256")
        resp = httpx.post(
            "https://oauth2.googleapis.com/token",
            data={
                "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                "assertion": assertion,
            },
            timeout=10.0,
        )
        if resp.status_code == 200:
            return resp.json().get("access_token")
        logger.warning("FCM OAuth token exchange failed (%s): %s", resp.status_code, resp.text[:200])
    except Exception as exc:
        logger.warning("FCM access token error: %s", exc)
    return None


def send_fcm_to_users(
    db: Session,
    user_ids: list[int],
    *,
    title: str,
    body: str,
    data: dict[str, str] | None = None,
    notification_type: str = "broadcast",
) -> FCMResult:
    """
    Send real Firebase Cloud Messaging HTTP v1 push notifications to all registered devices
    for the given user IDs. Safely returns status='skipped' when Firebase credentials are not yet configured.
    """
    if not user_ids:
        return FCMResult(status="skipped", error="No target users.")

    sa_info = _get_service_account_info()
    if not sa_info:
        return FCMResult(
            status="skipped",
            error="FCM not configured yet (set FIREBASE_SERVICE_ACCOUNT_JSON on backend).",
        )

    tokens = (
        db.execute(select(DeviceToken).where(DeviceToken.user_id.in_(user_ids)))
        .scalars()
        .all()
    )
    if not tokens:
        return FCMResult(status="skipped", error="No registered Android FCM tokens yet.")

    project_id = get_settings().firebase_project_id.strip() or sa_info.get("project_id", "")
    if not project_id:
        return FCMResult(status="failed", error="Missing firebase_project_id.")

    access_token = _get_access_token(sa_info)
    if not access_token:
        return FCMResult(status="failed", error="Could not obtain Firebase OAuth access token.")

    url = f"https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"
    headers = {"Authorization": f"Bearer {access_token}", "Content-Type": "application/json"}
    sent = 0
    last_err = ""
    stale_tokens: list[DeviceToken] = []

    for row in tokens:
        payload = {
            "message": {
                "token": row.token,
                "notification": {"title": title, "body": body},
                "data": {k: str(v) for k, v in (data or {}).items()},
                "android": {"priority": "HIGH"},
            }
        }
        try:
            resp = httpx.post(url, headers=headers, json=payload, timeout=10.0)
            if 200 <= resp.status_code < 300:
                sent += 1
                db.add(
                    NotificationHistory(
                        user_id=row.user_id,
                        notification_type=notification_type,
                        channel="fcm",
                        target_date="",
                        message=f"{title}: {body}",
                        status="sent",
                        error_message="",
                        meta_message_id=resp.json().get("name", ""),
                    )
                )
            elif resp.status_code in {404, 410} or "UNREGISTERED" in resp.text:
                stale_tokens.append(row)
            else:
                last_err = f"FCM {resp.status_code}: {resp.text[:180]}"
        except Exception as exc:
            last_err = str(exc)

    for st in stale_tokens:
        db.delete(st)
    db.commit()

    return FCMResult(
        status="sent" if sent > 0 else ("failed" if last_err else "skipped"),
        sent_count=sent,
        error=last_err,
    )
