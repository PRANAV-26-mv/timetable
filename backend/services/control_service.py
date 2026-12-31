from __future__ import annotations

from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.models import SystemControl

GLOBAL_PAUSE_KEY = "global_service_paused"
MESS_MENU_ENABLED_KEY = "mess_menu_enabled"


def is_global_service_paused(db: Session) -> bool:
    row = db.execute(
        select(SystemControl).where(SystemControl.key == GLOBAL_PAUSE_KEY)
    ).scalar_one_or_none()
    return bool(row and row.value.strip().lower() == "true")


def set_global_service_paused(db: Session, paused: bool) -> bool:
    row = db.execute(
        select(SystemControl).where(SystemControl.key == GLOBAL_PAUSE_KEY)
    ).scalar_one_or_none()
    val = "true" if paused else "false"
    if row:
        row.value = val
    else:
        db.add(SystemControl(key=GLOBAL_PAUSE_KEY, value=val))
    db.commit()
    return paused


def is_mess_menu_enabled(db: Session) -> bool:
    row = db.execute(
        select(SystemControl).where(SystemControl.key == MESS_MENU_ENABLED_KEY)
    ).scalar_one_or_none()
    return bool(row and row.value.strip().lower() == "true")


def set_mess_menu_enabled(db: Session, enabled: bool) -> bool:
    row = db.execute(
        select(SystemControl).where(SystemControl.key == MESS_MENU_ENABLED_KEY)
    ).scalar_one_or_none()
    val = "true" if enabled else "false"
    if row:
        row.value = val
    else:
        db.add(SystemControl(key=MESS_MENU_ENABLED_KEY, value=val))
    db.commit()
    return enabled
