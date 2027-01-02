from __future__ import annotations

from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from backend.auth import get_current_user
from backend.database import get_db
from backend.models import (
    ClassOverride,
    Holiday,
    NotificationSettings,
    SpecialWorkingDay,
    Timetable,
    TimetableClass,
    User,
)
from backend.schemas import (
    ClassCreate,
    ClassOverrideCreate,
    ClassOverrideResponse,
    ClassResponse,
    ClassUpdate,
    HolidayCreate,
    HolidayResponse,
    SpecialWorkingDayCreate,
    SpecialWorkingDayResponse,
    TimetableSummary,
)
from backend.services.schedule_service import (
    build_dashboard_payload,
    build_month_calendar,
    get_active_timetable,
    get_subject_wise_schedule,
    resolve_schedule_for_date,
)
from backend.services.whatsapp_service import format_daily_schedule_message, send_and_record_notification
from backend.utils.time_utils import hhmm_to_minutes, now_in_tz, today_iso

router = APIRouter(prefix="/api/timetable", tags=["Timetable Management"])


def _maybe_send_change_alert(db: Session, user: User, target_date: str, reason: str) -> None:
    if target_date != today_iso(user.timezone):
        return
    cfg = db.execute(
        select(NotificationSettings).where(NotificationSettings.user_id == user.id)
    ).scalar_one_or_none()
    if not cfg or not cfg.whatsapp_enabled or not cfg.change_alert_enabled:
        return
    sched = resolve_schedule_for_date(db, user, target_date)
    msg = format_daily_schedule_message(
        sched,
        greeting="Schedule Update 🔔",
        header_note=f"Your schedule for today was updated ({reason}).",
    )
    send_and_record_notification(
        db,
        user,
        message=msg,
        notification_type="change_alert",
        target_date=target_date,
        dedupe_key=None,
    )


@router.get("/dashboard")
def get_dashboard(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    return build_dashboard_payload(db, current_user)


@router.get("/today")
def get_today_schedule(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    return resolve_schedule_for_date(db, current_user, today_iso(current_user.timezone))


@router.get("/tomorrow")
def get_tomorrow_schedule(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    tmr = (now_in_tz(current_user.timezone) + timedelta(days=1)).strftime("%Y-%m-%d")
    return resolve_schedule_for_date(db, current_user, tmr)


@router.get("/date")
def get_schedule_by_date(
    date: str = Query(..., pattern=r"^\d{4}-\d{2}-\d{2}$"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    return resolve_schedule_for_date(db, current_user, date)


@router.get("/weekly")
def get_weekly_timetable(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    payload = build_dashboard_payload(db, current_user)
    return {
        "timetable_version": payload["stats"]["timetable_version"],
        "timetable_filename": payload["stats"]["timetable_filename"],
        "weekly": payload["weekly"],
    }


@router.get("/month")
def get_monthly_timetable(
    year: int = Query(default=0, ge=0, le=2100),
    month: int = Query(default=0, ge=0, le=12),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    now = now_in_tz(current_user.timezone)
    y = year if year >= 2000 else now.year
    m = month if 1 <= month <= 12 else now.month
    return build_month_calendar(db, current_user, y, m)


@router.get("/subjects")
def get_subjects(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict]:
    return get_subject_wise_schedule(db, current_user)


# --- Versions ---
@router.get("/versions", response_model=list[TimetableSummary])
def list_versions(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[TimetableSummary]:
    rows = db.execute(
        select(Timetable)
        .where(Timetable.user_id == current_user.id)
        .order_by(Timetable.version.desc())
    ).scalars().all()

    out: list[TimetableSummary] = []
    for tt in rows:
        cnt = db.execute(
            select(func.count(TimetableClass.id)).where(TimetableClass.timetable_id == tt.id)
        ).scalar_one()
        out.append(
            TimetableSummary(
                id=tt.id,
                filename=tt.filename,
                uploaded_at=tt.uploaded_at,
                version=tt.version,
                is_active=tt.is_active,
                extraction_method=tt.extraction_method,
                notes=tt.notes,
                class_count=int(cnt),
            )
        )
    return out


@router.post("/versions/{timetable_id}/activate", response_model=TimetableSummary)
def activate_version(
    timetable_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> TimetableSummary:
    target = db.execute(
        select(Timetable).where(Timetable.id == timetable_id, Timetable.user_id == current_user.id)
    ).scalar_one_or_none()
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Timetable version not found.")

    all_tt = db.execute(select(Timetable).where(Timetable.user_id == current_user.id)).scalars().all()
    for tt in all_tt:
        tt.is_active = tt.id == target.id
    db.commit()
    db.refresh(target)

    cnt = db.execute(
        select(func.count(TimetableClass.id)).where(TimetableClass.timetable_id == target.id)
    ).scalar_one()
    return TimetableSummary(
        id=target.id,
        filename=target.filename,
        uploaded_at=target.uploaded_at,
        version=target.version,
        is_active=target.is_active,
        extraction_method=target.extraction_method,
        notes=target.notes,
        class_count=int(cnt),
    )


@router.delete("/versions/{timetable_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_version(
    timetable_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    """Delete a saved timetable version owned by the current user."""
    target = db.execute(
        select(Timetable).where(Timetable.id == timetable_id, Timetable.user_id == current_user.id)
    ).scalar_one_or_none()
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Timetable version not found.")
    was_active = target.is_active
    db.delete(target)
    db.commit()
    if was_active:
        newest = db.execute(
            select(Timetable)
            .where(Timetable.user_id == current_user.id)
            .order_by(Timetable.version.desc())
        ).scalars().first()
        if newest:
            newest.is_active = True
            db.commit()


# --- CRUD Classes in Active Timetable ---
@router.post("/classes", response_model=ClassResponse, status_code=status.HTTP_201_CREATED)
def add_class(
    payload: ClassCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ClassResponse:
    if hhmm_to_minutes(payload.end_time) <= hhmm_to_minutes(payload.start_time):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="End time must be after start time.",
        )
    active_tt = get_active_timetable(db, current_user.id)
    if not active_tt:
        active_tt = Timetable(
            user_id=current_user.id,
            filename="Manual Timetable",
            version=1,
            is_active=True,
            extraction_method="manual",
            notes="Created manually",
        )
        db.add(active_tt)
        db.flush()

    row = TimetableClass(
        timetable_id=active_tt.id,
        day=payload.day,
        subject=payload.subject.strip(),
        subject_code=payload.subject_code.strip(),
        start_time=payload.start_time,
        end_time=payload.end_time,
        classroom=payload.classroom.strip(),
        faculty=payload.faculty.strip(),
        class_type=payload.class_type.strip() or "lecture",
        is_free=payload.is_free or payload.class_type in {"break", "free"},
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return ClassResponse.model_validate(row)


@router.patch("/classes/{class_id}", response_model=ClassResponse)
def update_class(
    class_id: int,
    payload: ClassUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ClassResponse:
    row = db.execute(
        select(TimetableClass)
        .join(Timetable, Timetable.id == TimetableClass.timetable_id)
        .where(TimetableClass.id == class_id, Timetable.user_id == current_user.id)
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Class entry not found.")

    data = payload.model_dump(exclude_unset=True)
    new_start = data.get("start_time", row.start_time)
    new_end = data.get("end_time", row.end_time)
    if hhmm_to_minutes(new_end) <= hhmm_to_minutes(new_start):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="End time must be after start time.",
        )

    for k, v in data.items():
        setattr(row, k, v.strip() if isinstance(v, str) else v)

    db.commit()
    db.refresh(row)
    _maybe_send_change_alert(db, current_user, today_iso(current_user.timezone), f"Updated {row.subject}")
    return ClassResponse.model_validate(row)


@router.delete("/classes/{class_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_class(
    class_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    row = db.execute(
        select(TimetableClass)
        .join(Timetable, Timetable.id == TimetableClass.timetable_id)
        .where(TimetableClass.id == class_id, Timetable.user_id == current_user.id)
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Class entry not found.")
    db.delete(row)
    db.commit()


# --- Holidays ---
@router.get("/holidays", response_model=list[HolidayResponse])
def list_holidays(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[HolidayResponse]:
    rows = db.execute(
        select(Holiday).where(Holiday.user_id == current_user.id).order_by(Holiday.date.asc())
    ).scalars().all()
    return [HolidayResponse.model_validate(r) for r in rows]


@router.post("/holidays", response_model=HolidayResponse, status_code=status.HTTP_201_CREATED)
def add_holiday(
    payload: HolidayCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> HolidayResponse:
    row = Holiday(user_id=current_user.id, date=payload.date, title=payload.title.strip())
    db.add(row)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="A holiday is already set for this date.")
    db.refresh(row)
    _maybe_send_change_alert(db, current_user, payload.date, f"Holiday: {row.title}")
    return HolidayResponse.model_validate(row)


@router.delete("/holidays/{holiday_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_holiday(
    holiday_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    row = db.execute(
        select(Holiday).where(Holiday.id == holiday_id, Holiday.user_id == current_user.id)
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Holiday not found.")
    db.delete(row)
    db.commit()


# --- Special Working Days ---
@router.get("/special-days", response_model=list[SpecialWorkingDayResponse])
def list_special_days(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[SpecialWorkingDayResponse]:
    rows = db.execute(
        select(SpecialWorkingDay)
        .where(SpecialWorkingDay.user_id == current_user.id)
        .order_by(SpecialWorkingDay.date.asc())
    ).scalars().all()
    return [SpecialWorkingDayResponse.model_validate(r) for r in rows]


@router.post("/special-days", response_model=SpecialWorkingDayResponse, status_code=status.HTTP_201_CREATED)
def add_special_day(
    payload: SpecialWorkingDayCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SpecialWorkingDayResponse:
    row = SpecialWorkingDay(
        user_id=current_user.id,
        date=payload.date,
        follow_day=payload.follow_day,
        note=payload.note.strip(),
    )
    db.add(row)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="A special working day is already set for this date.")
    db.refresh(row)
    _maybe_send_change_alert(db, current_user, payload.date, f"Follows {row.follow_day} schedule")
    return SpecialWorkingDayResponse.model_validate(row)


@router.delete("/special-days/{special_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_special_day(
    special_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    row = db.execute(
        select(SpecialWorkingDay).where(
            SpecialWorkingDay.id == special_id,
            SpecialWorkingDay.user_id == current_user.id,
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Special working day not found.")
    db.delete(row)
    db.commit()


# --- Date-Specific Class Overrides / Cancellations ---
@router.get("/overrides", response_model=list[ClassOverrideResponse])
def list_overrides(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[ClassOverrideResponse]:
    rows = db.execute(
        select(ClassOverride)
        .where(ClassOverride.user_id == current_user.id)
        .order_by(ClassOverride.date.desc(), ClassOverride.id.desc())
    ).scalars().all()
    return [ClassOverrideResponse.model_validate(r) for r in rows]


@router.post("/overrides", response_model=ClassOverrideResponse, status_code=status.HTTP_201_CREATED)
def add_override(
    payload: ClassOverrideCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ClassOverrideResponse:
    if payload.action == "add":
        if not payload.subject or not payload.start_time or not payload.end_time:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Subject, start time, and end time are required when adding an extra class.",
            )
    if payload.action in {"cancel", "reschedule"} and payload.class_id is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="A target class_id is required to cancel or reschedule a class.",
        )

    row = ClassOverride(
        user_id=current_user.id,
        date=payload.date,
        class_id=payload.class_id,
        action=payload.action,
        subject=payload.subject.strip(),
        subject_code=payload.subject_code.strip(),
        start_time=payload.start_time.strip(),
        end_time=payload.end_time.strip(),
        classroom=payload.classroom.strip(),
        faculty=payload.faculty.strip(),
        note=payload.note.strip(),
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    _maybe_send_change_alert(db, current_user, payload.date, f"Class {payload.action}")
    return ClassOverrideResponse.model_validate(row)


@router.delete("/overrides/{override_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_override(
    override_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    row = db.execute(
        select(ClassOverride).where(ClassOverride.id == override_id, ClassOverride.user_id == current_user.id)
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Override not found.")
    db.delete(row)
    db.commit()
