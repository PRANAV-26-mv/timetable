from __future__ import annotations

import json
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from backend.models import NotificationHistory, SystemControl

STUDIO_POLICY_KEY = "notification_studio_policy_json"

ALLOWED_NOTIFICATION_THEMES = (
    "premium_purple",
    "amoled_black",
    "minimal_white",
    "ocean_blue",
    "emerald_green",
    "sunset_orange",
    "dynamic_subject",
    "system_default",
)

ALLOWED_NOTIFICATION_TYPES = (
    "upcoming_class",
    "ongoing_class",
    "exam",
    "assignment",
    "mess_menu",
    "holiday",
    "cancellation",
    "personal_reminder",
    "announcement",
    "emergency_alert",
)

DEFAULT_TEMPLATES: dict[str, dict[str, str]] = {
    "upcoming_class": {
        "title": "In {lead} min · {subject}",
        "body": "{start}–{end} · {classroom} · {faculty}",
    },
    "ongoing_class": {
        "title": "Live Now · {subject}",
        "body": "{minutes_left} min left · {classroom} · Next: {next_subject}",
    },
    "exam": {
        "title": "Exam Alert · {subject}",
        "body": "{start}–{end} · Hall: {classroom}",
    },
    "assignment": {
        "title": "Assignment Due · {title}",
        "body": "Due {time} · {note}",
    },
    "mess_menu": {
        "title": "{meal} Menu · {day}",
        "body": "{items}",
    },
    "holiday": {
        "title": "Holiday · {title}",
        "body": "No scheduled classes today. Enjoy your day!",
    },
    "cancellation": {
        "title": "Class Cancelled · {subject}",
        "body": "{start}–{end} cancelled. {note}",
    },
    "personal_reminder": {
        "title": "Reminder · {title}",
        "body": "{time} · {note}",
    },
    "announcement": {
        "title": "Announcement · {title}",
        "body": "{message}",
    },
    "emergency_alert": {
        "title": "URGENT · {title}",
        "body": "{message}",
    },
}

DEFAULT_STUDIO_POLICY: dict[str, Any] = {
    "notification_style": "rich",  # rich (custom RemoteViews) | standard (native Android)
    "default_theme": "premium_purple",
    "custom_accent_hex": "#5942D4",
    "allow_user_theme_override": True,
    "default_lead_minutes": 10,
    "quiet_hours_enabled": True,
    "quiet_start": "22:30",
    "quiet_end": "06:30",
    "lock_screen_privacy": "public",  # public | private
    "sound_profile": "default",  # default | chime | gentle | urgent | silent
    "vibration_pattern": "default",  # default | short | double | pulse | off
    "auto_remove_completed": True,
    "templates": DEFAULT_TEMPLATES,
}


def get_studio_policy(db: Session) -> dict[str, Any]:
    row = db.execute(
        select(SystemControl).where(SystemControl.key == STUDIO_POLICY_KEY)
    ).scalar_one_or_none()
    merged = json.loads(json.dumps(DEFAULT_STUDIO_POLICY))
    if row and row.value:
        try:
            saved = json.loads(row.value)
            if isinstance(saved, dict):
                for k in (
                    "notification_style",
                    "default_theme",
                    "custom_accent_hex",
                    "allow_user_theme_override",
                    "default_lead_minutes",
                    "quiet_hours_enabled",
                    "quiet_start",
                    "quiet_end",
                    "lock_screen_privacy",
                    "sound_profile",
                    "vibration_pattern",
                    "auto_remove_completed",
                ):
                    if k in saved:
                        merged[k] = saved[k]
                if isinstance(saved.get("templates"), dict):
                    for t_key, t_val in saved["templates"].items():
                        if t_key in merged["templates"] and isinstance(t_val, dict):
                            if isinstance(t_val.get("title"), str):
                                merged["templates"][t_key]["title"] = t_val["title"][:160]
                            if isinstance(t_val.get("body"), str):
                                merged["templates"][t_key]["body"] = t_val["body"][:320]
        except Exception:
            pass
    return merged


def save_studio_policy(db: Session, updates: dict[str, Any]) -> dict[str, Any]:
    current = get_studio_policy(db)

    if updates.get("notification_style") in ("rich", "standard"):
        current["notification_style"] = updates["notification_style"]

    if "default_theme" in updates:
        t = str(updates["default_theme"]).strip().lower()
        if t in ALLOWED_NOTIFICATION_THEMES:
            current["default_theme"] = t

    if "custom_accent_hex" in updates:
        hx = str(updates["custom_accent_hex"]).strip().upper()
        if hx.startswith("#") and len(hx) in (7, 9):
            try:
                int(hx[1:], 16)
                current["custom_accent_hex"] = hx
            except ValueError:
                pass

    for b_key in ("allow_user_theme_override", "quiet_hours_enabled", "auto_remove_completed"):
        if b_key in updates:
            current[b_key] = bool(updates[b_key])

    if "default_lead_minutes" in updates:
        try:
            current["default_lead_minutes"] = max(5, min(60, int(updates["default_lead_minutes"])))
        except (TypeError, ValueError):
            pass

    for s_key in ("quiet_start", "quiet_end"):
        if s_key in updates and isinstance(updates[s_key], str) and len(updates[s_key].strip()) == 5:
            current[s_key] = updates[s_key].strip()

    if updates.get("lock_screen_privacy") in ("public", "private"):
        current["lock_screen_privacy"] = updates["lock_screen_privacy"]

    if updates.get("sound_profile") in ("default", "chime", "gentle", "urgent", "silent"):
        current["sound_profile"] = updates["sound_profile"]

    if updates.get("vibration_pattern") in ("default", "short", "double", "pulse", "off"):
        current["vibration_pattern"] = updates["vibration_pattern"]

    if isinstance(updates.get("templates"), dict):
        for t_key, t_val in updates["templates"].items():
            if t_key in DEFAULT_TEMPLATES and isinstance(t_val, dict):
                if isinstance(t_val.get("title"), str) and t_val["title"].strip():
                    current["templates"][t_key]["title"] = t_val["title"].strip()[:160]
                if isinstance(t_val.get("body"), str):
                    current["templates"][t_key]["body"] = t_val["body"].strip()[:320]

    encoded = json.dumps(current, ensure_ascii=False)
    row = db.execute(
        select(SystemControl).where(SystemControl.key == STUDIO_POLICY_KEY)
    ).scalar_one_or_none()
    if row:
        row.value = encoded
    else:
        db.add(SystemControl(key=STUDIO_POLICY_KEY, value=encoded))
    db.commit()
    return current


def build_delivery_report(db: Session) -> dict[str, Any]:
    by_status = dict(
        db.execute(
            select(NotificationHistory.status, func.count(NotificationHistory.id)).group_by(
                NotificationHistory.status
            )
        ).all()
    )
    by_channel = dict(
        db.execute(
            select(NotificationHistory.channel, func.count(NotificationHistory.id)).group_by(
                NotificationHistory.channel
            )
        ).all()
    )
    by_type = dict(
        db.execute(
            select(NotificationHistory.notification_type, func.count(NotificationHistory.id)).group_by(
                NotificationHistory.notification_type
            )
        ).all()
    )
    recent_failed = (
        db.execute(
            select(NotificationHistory)
            .where(NotificationHistory.status == "failed")
            .order_by(NotificationHistory.id.desc())
            .limit(10)
        )
        .scalars()
        .all()
    )
    return {
        "totals": {
            "all": sum(int(v) for v in by_status.values()),
            "sent": int(by_status.get("sent", 0)),
            "simulated": int(by_status.get("simulated", 0)),
            "failed": int(by_status.get("failed", 0)),
            "skipped": int(by_status.get("skipped", 0)),
        },
        "by_channel": {str(k): int(v) for k, v in by_channel.items()},
        "by_type": {str(k): int(v) for k, v in by_type.items()},
        "recent_failures": [
            {
                "id": r.id,
                "user_id": r.user_id,
                "channel": r.channel,
                "notification_type": r.notification_type,
                "error_message": r.error_message,
                "sent_at": r.sent_at.isoformat() if r.sent_at else "",
            }
            for r in recent_failed
        ],
    }
