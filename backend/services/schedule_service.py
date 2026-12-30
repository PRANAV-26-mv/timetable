from __future__ import annotations

from datetime import datetime, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.models import (
    ClassOverride,
    Holiday,
    SpecialWorkingDay,
    Timetable,
    TimetableClass,
    User,
)
from backend.utils.time_utils import (
    COLLEGE_DAYS,
    compute_free_periods,
    format_time_12h,
    hhmm_to_minutes,
    now_in_tz,
    weekday_name,
)


def get_active_timetable(db: Session, user_id: int) -> Timetable | None:
    return db.execute(
        select(Timetable)
        .where(Timetable.user_id == user_id, Timetable.is_active.is_(True))
        .order_by(Timetable.version.desc(), Timetable.uploaded_at.desc())
    ).scalars().first()


def _serialize_class(c: TimetableClass, status: str = "scheduled", note: str = "") -> dict:
    return {
        "id": c.id,
        "timetable_id": c.timetable_id,
        "day": c.day,
        "class_date": c.class_date or "",
        "subject": c.subject,
        "subject_code": c.subject_code,
        "start_time": c.start_time,
        "end_time": c.end_time,
        "start_display": format_time_12h(c.start_time),
        "end_display": format_time_12h(c.end_time),
        "classroom": c.classroom,
        "faculty": c.faculty,
        "class_type": c.class_type,
        "is_free": c.is_free,
        "status": status,
        "note": note,
        "is_override": False,
    }


def resolve_schedule_for_date(db: Session, user: User, target_date: str) -> dict:
    """
    Resolve the effective schedule for a specific YYYY-MM-DD date in the user's timezone.
    Handles:
      - Holidays (returns empty classes with holiday banner)
      - Special working days (e.g., Sunday following Tuesday's timetable)
      - Class overrides (cancel, reschedule, add)
      - Free periods and breaks
    """
    dt = datetime.strptime(target_date, "%Y-%m-%d")
    natural_day = weekday_name(dt)

    holiday = db.execute(
        select(Holiday).where(Holiday.user_id == user.id, Holiday.date == target_date)
    ).scalar_one_or_none()

    special_day = db.execute(
        select(SpecialWorkingDay).where(
            SpecialWorkingDay.user_id == user.id,
            SpecialWorkingDay.date == target_date,
        )
    ).scalar_one_or_none()

    active_tt = get_active_timetable(db, user.id)
    effective_day = special_day.follow_day if special_day else natural_day

    result = {
        "date": target_date,
        "day_name": natural_day,
        "effective_day": effective_day,
        "is_holiday": holiday is not None,
        "holiday_title": holiday.title if holiday else "",
        "is_special_working_day": special_day is not None,
        "special_note": special_day.note if special_day else "",
        "has_timetable": active_tt is not None,
        "timetable_version": active_tt.version if active_tt else None,
        "classes": [],
        "cancelled_classes": [],
        "free_periods": [],
        "total_classes": 0,
    }

    if holiday and not special_day:
        return result

    if not active_tt:
        return result

    # Prefer exact calendar date rows when the active timetable is a dated Day-Order sheet
    has_dated = (
        db.execute(
            select(TimetableClass.id).where(
                TimetableClass.timetable_id == active_tt.id,
                TimetableClass.class_date != "",
            ).limit(1)
        ).first()
        is not None
    )

    if has_dated:
        base_rows = db.execute(
            select(TimetableClass).where(
                TimetableClass.timetable_id == active_tt.id,
                TimetableClass.class_date == target_date,
            )
        ).scalars().all()
    else:
        base_rows = db.execute(
            select(TimetableClass).where(
                TimetableClass.timetable_id == active_tt.id,
                TimetableClass.day == effective_day,
            )
        ).scalars().all()

    overrides = db.execute(
        select(ClassOverride).where(
            ClassOverride.user_id == user.id,
            ClassOverride.date == target_date,
        )
    ).scalars().all()

    override_by_class_id: dict[int, ClassOverride] = {}
    added_overrides: list[ClassOverride] = []
    for ov in overrides:
        if ov.action == "add" or ov.class_id is None:
            added_overrides.append(ov)
        else:
            override_by_class_id[ov.class_id] = ov

    items: list[dict] = []
    cancelled: list[dict] = []

    for row in base_rows:
        ov = override_by_class_id.get(row.id)
        if ov and ov.action == "cancel":
            c_dict = _serialize_class(row, status="cancelled", note=ov.note or "Cancelled")
            cancelled.append(c_dict)
            continue
        if ov and ov.action == "reschedule":
            c_dict = _serialize_class(row, status="rescheduled", note=ov.note or "Rescheduled")
            if ov.subject:
                c_dict["subject"] = ov.subject
            if ov.subject_code:
                c_dict["subject_code"] = ov.subject_code
            if ov.start_time:
                c_dict["start_time"] = ov.start_time
                c_dict["start_display"] = format_time_12h(ov.start_time)
            if ov.end_time:
                c_dict["end_time"] = ov.end_time
                c_dict["end_display"] = format_time_12h(ov.end_time)
            if ov.classroom:
                c_dict["classroom"] = ov.classroom
            if ov.faculty:
                c_dict["faculty"] = ov.faculty
            c_dict["is_override"] = True
            items.append(c_dict)
            continue
        items.append(_serialize_class(row))

    for ov in added_overrides:
        if not ov.subject or not ov.start_time or not ov.end_time:
            continue
        items.append({
            "id": -ov.id,
            "timetable_id": active_tt.id,
            "day": effective_day,
            "subject": ov.subject,
            "subject_code": ov.subject_code,
            "start_time": ov.start_time,
            "end_time": ov.end_time,
            "start_display": format_time_12h(ov.start_time),
            "end_display": format_time_12h(ov.end_time),
            "classroom": ov.classroom,
            "faculty": ov.faculty,
            "class_type": "extra",
            "is_free": False,
            "status": "added",
            "note": ov.note or "Extra / special class",
            "is_override": True,
        })

    items.sort(key=lambda x: hhmm_to_minutes(x["start_time"]))
    cancelled.sort(key=lambda x: hhmm_to_minutes(x["start_time"]))

    real_classes = [x for x in items if not x["is_free"] and x["class_type"] != "break"]
    free_slots = compute_free_periods(items)
    for f in free_slots:
        f["start_display"] = format_time_12h(f["start_time"])
        f["end_display"] = format_time_12h(f["end_time"])

    result["classes"] = real_classes
    result["all_slots"] = items
    result["cancelled_classes"] = cancelled
    result["free_periods"] = free_slots
    result["total_classes"] = len(real_classes)
    return result


def get_next_upcoming_class(today_schedule: dict, tz_name: str = "Asia/Kolkata") -> dict | None:
    now = now_in_tz(tz_name)
    now_minutes = now.hour * 60 + now.minute

    for cls in today_schedule.get("classes", []):
        start_min = hhmm_to_minutes(cls["start_time"])
        end_min = hhmm_to_minutes(cls["end_time"])
        if start_min <= now_minutes < end_min:
            return {**cls, "state": "ongoing", "minutes_until": 0, "minutes_remaining": end_min - now_minutes}
        if start_min > now_minutes:
            return {**cls, "state": "upcoming", "minutes_until": start_min - now_minutes, "minutes_remaining": end_min - start_min}
    return None


def get_subject_wise_schedule(db: Session, user: User) -> list[dict]:
    active_tt = get_active_timetable(db, user.id)
    if not active_tt:
        return []
    rows = db.execute(
        select(TimetableClass).where(
            TimetableClass.timetable_id == active_tt.id,
            TimetableClass.is_free.is_(False),
        )
    ).scalars().all()

    day_order = {d: i for i, d in enumerate(COLLEGE_DAYS + ["Sunday"])}
    grouped: dict[str, dict] = {}
    for row in rows:
        if row.class_type == "break":
            continue
        key = (row.subject_code.strip().upper() or row.subject.strip().lower())
        entry = grouped.setdefault(key, {
            "subject": row.subject,
            "subject_code": row.subject_code,
            "faculty": row.faculty,
            "classroom": row.classroom,
            "weekly_count": 0,
            "sessions": [],
        })
        if not entry["faculty"] and row.faculty:
            entry["faculty"] = row.faculty
        if not entry["classroom"] and row.classroom:
            entry["classroom"] = row.classroom
        entry["weekly_count"] += 1
        entry["sessions"].append({
            "id": row.id,
            "day": row.day,
            "start_time": row.start_time,
            "end_time": row.end_time,
            "start_display": format_time_12h(row.start_time),
            "end_display": format_time_12h(row.end_time),
            "classroom": row.classroom,
            "faculty": row.faculty,
            "class_type": row.class_type,
        })

    items = list(grouped.values())
    for item in items:
        item["sessions"].sort(key=lambda s: (day_order.get(s["day"], 99), hhmm_to_minutes(s["start_time"])))
    items.sort(key=lambda x: x["subject"].lower())
    return items


def build_dashboard_payload(db: Session, user: User) -> dict:
    tz = user.timezone or "Asia/Kolkata"
    now = now_in_tz(tz)
    today_str = now.strftime("%Y-%m-%d")
    tomorrow_str = (now + timedelta(days=1)).strftime("%Y-%m-%d")

    today_sched = resolve_schedule_for_date(db, user, today_str)
    tomorrow_sched = resolve_schedule_for_date(db, user, tomorrow_str)
    next_cls = get_next_upcoming_class(today_sched, tz)
    subjects = get_subject_wise_schedule(db, user)

    active_tt = get_active_timetable(db, user.id)
    weekly: dict[str, list[dict]] = {d: [] for d in COLLEGE_DAYS}
    weekly_total = 0
    if active_tt:
        has_dated = (
            db.execute(
                select(TimetableClass.id).where(
                    TimetableClass.timetable_id == active_tt.id,
                    TimetableClass.class_date != "",
                ).limit(1)
            ).first()
            is not None
        )
        if has_dated:
            # Show the current Monday–Saturday calendar week cleanly for Day-Order timetables
            week_start = now - timedelta(days=now.weekday())
            week_dates = [(week_start + timedelta(days=i)).strftime("%Y-%m-%d") for i in range(6)]
            rows = db.execute(
                select(TimetableClass).where(
                    TimetableClass.timetable_id == active_tt.id,
                    TimetableClass.class_date.in_(week_dates),
                )
            ).scalars().all()
        else:
            rows = db.execute(
                select(TimetableClass).where(TimetableClass.timetable_id == active_tt.id)
            ).scalars().all()
        for r in rows:
            weekly.setdefault(r.day, []).append(_serialize_class(r))
            if not r.is_free and r.class_type != "break":
                weekly_total += 1
        for d in weekly:
            weekly[d].sort(key=lambda x: hhmm_to_minutes(x["start_time"]))

    return {
        "now_iso": now.isoformat(),
        "timezone": tz,
        "today": today_sched,
        "tomorrow": tomorrow_sched,
        "next_class": next_cls,
        "subject_wise": subjects,
        "weekly": weekly,
        "stats": {
            "total_classes_today": today_sched["total_classes"],
            "free_periods_today": len(today_sched["free_periods"]),
            "total_subjects": len(subjects),
            "weekly_classes": weekly_total,
            "timetable_version": active_tt.version if active_tt else 0,
            "timetable_filename": active_tt.filename if active_tt else "",
        },
    }


def build_month_calendar(db: Session, user: User, year: int, month: int) -> dict:
    """
    Build a fast, lightweight summary for every day in (year, month).
    Runs only 4 SQL queries total regardless of month length so Render Free stays snappy.
    """
    import calendar

    tz = user.timezone or "Asia/Kolkata"
    today_str = now_in_tz(tz).strftime("%Y-%m-%d")
    _, days_in_month = calendar.monthrange(year, month)
    # calendar.weekday returns 0=Mon..6=Sun; convert to 0=Sun..6=Sat for standard calendar grids
    first_dt = datetime(year, month, 1)
    first_sunday_offset = (first_dt.weekday() + 1) % 7
    month_start = f"{year:04d}-{month:02d}-01"
    month_end = f"{year:04d}-{month:02d}-{days_in_month:02d}"

    active_tt = get_active_timetable(db, user.id)
    has_dated = False
    dated_counts: dict[str, int] = {}
    weekday_counts: dict[str, int] = {}

    if active_tt:
        all_classes = (
            db.execute(
                select(
                    TimetableClass.day,
                    TimetableClass.class_date,
                    TimetableClass.is_free,
                    TimetableClass.class_type,
                ).where(TimetableClass.timetable_id == active_tt.id)
            ).all()
        )
        for day_name, c_date, is_free, c_type in all_classes:
            if c_date:
                has_dated = True
            if is_free or c_type == "break":
                continue
            if c_date:
                if month_start <= c_date <= month_end:
                    dated_counts[c_date] = dated_counts.get(c_date, 0) + 1
            else:
                weekday_counts[day_name] = weekday_counts.get(day_name, 0) + 1

    holidays = {
        h.date: h.title
        for h in db.execute(
            select(Holiday).where(
                Holiday.user_id == user.id,
                Holiday.date >= month_start,
                Holiday.date <= month_end,
            )
        ).scalars().all()
    }

    specials = {
        s.date: s
        for s in db.execute(
            select(SpecialWorkingDay).where(
                SpecialWorkingDay.user_id == user.id,
                SpecialWorkingDay.date >= month_start,
                SpecialWorkingDay.date <= month_end,
            )
        ).scalars().all()
    }

    override_counts: dict[str, tuple[int, int]] = {}  # date -> (adds, cancels)
    for ov in db.execute(
        select(ClassOverride).where(
            ClassOverride.user_id == user.id,
            ClassOverride.date >= month_start,
            ClassOverride.date <= month_end,
        )
    ).scalars().all():
        adds, cancels = override_counts.get(ov.date, (0, 0))
        if ov.action == "add":
            adds += 1
        elif ov.action == "cancel":
            cancels += 1
        override_counts[ov.date] = (adds, cancels)

    days: list[dict] = []
    for d_num in range(1, days_in_month + 1):
        dt = datetime(year, month, d_num)
        iso = f"{year:04d}-{month:02d}-{d_num:02d}"
        nat_day = weekday_name(dt)
        sp = specials.get(iso)
        eff_day = sp.follow_day if sp else nat_day
        hol_title = holidays.get(iso, "")
        is_hol = bool(hol_title) and sp is None
        adds, cancels = override_counts.get(iso, (0, 0))

        if not active_tt or is_hol:
            total = 0
        elif has_dated:
            base = dated_counts.get(iso, 0)
            total = max(0, base + adds - cancels)
        else:
            base = weekday_counts.get(eff_day, 0)
            total = max(0, base + adds - cancels)

        days.append({
            "date": iso,
            "day": d_num,
            "day_name": nat_day,
            "effective_day": eff_day,
            "total_classes": total,
            "is_holiday": is_hol,
            "holiday_title": hol_title,
            "is_special_working_day": sp is not None,
            "special_note": sp.note if sp else "",
            "has_overrides": (adds + cancels) > 0,
        })

    return {
        "year": year,
        "month": month,
        "month_name": calendar.month_name[month],
        "first_weekday": first_sunday_offset,
        "days_in_month": days_in_month,
        "today_iso": today_str,
        "has_timetable": active_tt is not None,
        "has_dated_timetable": has_dated,
        "days": days,
    }
