from __future__ import annotations

import re

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.auth import get_current_user
from backend.database import get_db
from backend.models import CustomReminder, User
from backend.schemas import (
    CustomReminderCreate,
    CustomReminderResponse,
    CustomReminderUpdate,
)

router = APIRouter(prefix="/api/reminders", tags=["Custom Reminders"])

_VALID_DAYS = {"Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"}
_DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def _validate_schedule_fields(repeat_mode: str, reminder_date: str, weekdays: str) -> tuple[str, str]:
    clean_date = (reminder_date or "").strip()
    clean_days = ",".join(
        d.strip().capitalize()
        for d in (weekdays or "").split(",")
        if d.strip().capitalize() in _VALID_DAYS
    )
    if repeat_mode == "once":
        if not _DATE_RE.match(clean_date):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Please pick a specific date (YYYY-MM-DD) for a one-time reminder.",
            )
        return clean_date, ""
    if repeat_mode == "weekly":
        if not clean_days:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Please select at least one weekday for a weekly reminder.",
            )
        return "", clean_days
    # daily
    return "", ""


@router.get("", response_model=list[CustomReminderResponse])
def list_reminders(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[CustomReminderResponse]:
    rows = (
        db.execute(
            select(CustomReminder)
            .where(CustomReminder.user_id == current_user.id)
            .order_by(CustomReminder.is_active.desc(), CustomReminder.reminder_time.asc(), CustomReminder.id.desc())
        )
        .scalars()
        .all()
    )
    return [CustomReminderResponse.model_validate(r) for r in rows]


@router.post("", response_model=CustomReminderResponse, status_code=status.HTTP_201_CREATED)
def create_reminder(
    payload: CustomReminderCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> CustomReminderResponse:
    clean_date, clean_days = _validate_schedule_fields(
        payload.repeat_mode, payload.reminder_date, payload.weekdays
    )
    row = CustomReminder(
        user_id=current_user.id,
        title=payload.title.strip(),
        category=payload.category,
        note=payload.note.strip(),
        repeat_mode=payload.repeat_mode,
        reminder_date=clean_date,
        weekdays=clean_days,
        reminder_time=payload.reminder_time,
        lead_minutes=payload.lead_minutes,
        is_active=payload.is_active,
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return CustomReminderResponse.model_validate(row)


@router.patch("/{reminder_id}", response_model=CustomReminderResponse)
def update_reminder(
    reminder_id: int,
    payload: CustomReminderUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> CustomReminderResponse:
    row = db.execute(
        select(CustomReminder).where(
            CustomReminder.id == reminder_id,
            CustomReminder.user_id == current_user.id,
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Reminder not found.")

    data = payload.model_dump(exclude_unset=True)
    new_mode = data.get("repeat_mode", row.repeat_mode)
    new_date = data.get("reminder_date", row.reminder_date)
    new_days = data.get("weekdays", row.weekdays)
    clean_date, clean_days = _validate_schedule_fields(new_mode, new_date, new_days)

    for k, v in data.items():
        if k in {"reminder_date", "weekdays"}:
            continue
        setattr(row, k, v.strip() if isinstance(v, str) else v)
    row.repeat_mode = new_mode
    row.reminder_date = clean_date
    row.weekdays = clean_days

    db.commit()
    db.refresh(row)
    return CustomReminderResponse.model_validate(row)


@router.delete("/{reminder_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_reminder(
    reminder_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    row = db.execute(
        select(CustomReminder).where(
            CustomReminder.id == reminder_id,
            CustomReminder.user_id == current_user.id,
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Reminder not found.")
    db.delete(row)
    db.commit()
