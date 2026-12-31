from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Any

from sqlalchemy import select, text
from sqlalchemy.orm import Session

from backend.models import (
    Announcement,
    ClassOverride,
    CustomReminder,
    Holiday,
    MessMenuItem,
    NotificationHistory,
    NotificationSettings,
    SpecialWorkingDay,
    SystemControl,
    Timetable,
    TimetableClass,
    User,
)

BACKUP_FORMAT_VERSION = 1


def _iso(dt: datetime | None) -> str | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.isoformat()


def _parse_dt(val: Any) -> datetime | None:
    if not val:
        return None
    if isinstance(val, datetime):
        return val
    try:
        dt = datetime.fromisoformat(str(val).replace("Z", "+00:00"))
        return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def _row_to_dict(obj: Any) -> dict[str, Any]:
    out: dict[str, Any] = {}
    for col in obj.__table__.columns:
        v = getattr(obj, col.name)
        if isinstance(v, datetime):
            out[col.name] = _iso(v)
        else:
            out[col.name] = v
    return out


def export_backup_json(db: Session) -> dict[str, Any]:
    """Export every important application table into a portable JSON snapshot."""
    return {
        "format": "smart_time_backup",
        "version": BACKUP_FORMAT_VERSION,
        "exported_at": datetime.now(timezone.utc).isoformat(),
        "tables": {
            "system_control": [_row_to_dict(r) for r in db.execute(select(SystemControl)).scalars().all()],
            "users": [_row_to_dict(r) for r in db.execute(select(User).order_by(User.id)).scalars().all()],
            "notification_settings": [_row_to_dict(r) for r in db.execute(select(NotificationSettings)).scalars().all()],
            "timetables": [_row_to_dict(r) for r in db.execute(select(Timetable).order_by(Timetable.id)).scalars().all()],
            "classes": [_row_to_dict(r) for r in db.execute(select(TimetableClass).order_by(TimetableClass.id)).scalars().all()],
            "holidays": [_row_to_dict(r) for r in db.execute(select(Holiday).order_by(Holiday.id)).scalars().all()],
            "special_working_days": [_row_to_dict(r) for r in db.execute(select(SpecialWorkingDay).order_by(SpecialWorkingDay.id)).scalars().all()],
            "class_overrides": [_row_to_dict(r) for r in db.execute(select(ClassOverride).order_by(ClassOverride.id)).scalars().all()],
            "custom_reminders": [_row_to_dict(r) for r in db.execute(select(CustomReminder).order_by(CustomReminder.id)).scalars().all()],
            "announcements": [_row_to_dict(r) for r in db.execute(select(Announcement).order_by(Announcement.id)).scalars().all()],
            "mess_menu_items": [_row_to_dict(r) for r in db.execute(select(MessMenuItem).order_by(MessMenuItem.id)).scalars().all()],
            "notification_history": [_row_to_dict(r) for r in db.execute(select(NotificationHistory).order_by(NotificationHistory.id)).scalars().all()],
        },
    }


def _sql_val(v: Any) -> str:
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, (int, float)):
        return str(v)
    s = str(v).replace("\\", "\\\\").replace("'", "\\'").replace("\r", "\\r").replace("\n", "\\n")
    return f"'{s}'"


def export_mysql_dump(db: Session) -> str:
    """
    Generate a clean MySQL Workbench-compatible .sql backup script so you can load,
    inspect, and query all data directly inside MySQL Workbench locally.
    """
    snap = export_backup_json(db)
    tables = snap["tables"]
    lines = [
        "-- Smart Time Backup (MySQL Workbench compatible)",
        f"-- Exported at: {snap['exported_at']}",
        "CREATE DATABASE IF NOT EXISTS `smart_time` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;",
        "USE `smart_time`;",
        "SET FOREIGN_KEY_CHECKS = 0;",
        "",
    ]

    ddl_map = {
        "system_control": """CREATE TABLE IF NOT EXISTS `system_control` (
  `id` INT PRIMARY KEY, `key` VARCHAR(80) UNIQUE, `value` VARCHAR(255), `updated_at` VARCHAR(64)
);""",
        "users": """CREATE TABLE IF NOT EXISTS `users` (
  `id` INT PRIMARY KEY, `name` VARCHAR(120), `email` VARCHAR(255) UNIQUE, `password_hash` VARCHAR(255),
  `phone_number` VARCHAR(32), `phone_verified` TINYINT(1), `phone_verified_at` VARCHAR(64),
  `phone_otp_hash` VARCHAR(255), `phone_otp_expires_at` VARCHAR(64), `timezone` VARCHAR(64),
  `whatsapp_consent` TINYINT(1), `whatsapp_consent_at` VARCHAR(64),
  `is_super_admin` TINYINT(1), `is_admin` TINYINT(1), `service_paused` TINYINT(1), `assigned_theme` VARCHAR(24), `created_at` VARCHAR(64)
);""",
        "notification_settings": """CREATE TABLE IF NOT EXISTS `notification_settings` (
  `id` INT PRIMARY KEY, `user_id` INT, `notification_time` VARCHAR(8), `whatsapp_enabled` TINYINT(1),
  `sms_enabled` TINYINT(1), `sms_fallback_enabled` TINYINT(1), `android_notifications_enabled` TINYINT(1),
  `delivery_mode` VARCHAR(24), `reminder_enabled` TINYINT(1), `first_class_reminder_enabled` TINYINT(1),
  `per_class_reminder_enabled` TINYINT(1), `per_class_reminder_minutes` INT, `change_alert_enabled` TINYINT(1),
  `tomorrow_preview_enabled` TINYINT(1), `tomorrow_preview_time` VARCHAR(8), `use_template` TINYINT(1),
  `template_name` VARCHAR(120), `template_language` VARCHAR(16), `whatsapp_phone_number_id` VARCHAR(128),
  `whatsapp_business_account_id` VARCHAR(128), `whatsapp_access_token_encrypted` TEXT, `updated_at` VARCHAR(64)
);""",
        "timetables": """CREATE TABLE IF NOT EXISTS `timetables` (
  `id` INT PRIMARY KEY, `user_id` INT, `filename` VARCHAR(255), `uploaded_at` VARCHAR(64),
  `version` INT, `is_active` TINYINT(1), `extraction_method` VARCHAR(64), `notes` TEXT
);""",
        "classes": """CREATE TABLE IF NOT EXISTS `classes` (
  `id` INT PRIMARY KEY, `timetable_id` INT, `day` VARCHAR(16), `class_date` VARCHAR(10),
  `subject` VARCHAR(200), `subject_code` VARCHAR(40), `start_time` VARCHAR(8), `end_time` VARCHAR(8),
  `classroom` VARCHAR(120), `faculty` VARCHAR(120), `class_type` VARCHAR(32), `is_free` TINYINT(1)
);""",
        "holidays": """CREATE TABLE IF NOT EXISTS `holidays` (
  `id` INT PRIMARY KEY, `user_id` INT, `date` VARCHAR(10), `title` VARCHAR(160), `created_at` VARCHAR(64)
);""",
        "special_working_days": """CREATE TABLE IF NOT EXISTS `special_working_days` (
  `id` INT PRIMARY KEY, `user_id` INT, `date` VARCHAR(10), `follow_day` VARCHAR(16), `note` VARCHAR(200), `created_at` VARCHAR(64)
);""",
        "class_overrides": """CREATE TABLE IF NOT EXISTS `class_overrides` (
  `id` INT PRIMARY KEY, `user_id` INT, `date` VARCHAR(10), `class_id` INT, `action` VARCHAR(24),
  `subject` VARCHAR(200), `subject_code` VARCHAR(40), `start_time` VARCHAR(8), `end_time` VARCHAR(8),
  `classroom` VARCHAR(120), `faculty` VARCHAR(120), `note` VARCHAR(240), `created_at` VARCHAR(64)
);""",
        "custom_reminders": """CREATE TABLE IF NOT EXISTS `custom_reminders` (
  `id` INT PRIMARY KEY, `user_id` INT, `title` VARCHAR(160), `category` VARCHAR(32), `note` VARCHAR(240),
  `repeat_mode` VARCHAR(16), `reminder_date` VARCHAR(10), `weekdays` VARCHAR(64), `reminder_time` VARCHAR(5),
  `lead_minutes` INT, `is_active` TINYINT(1), `created_at` VARCHAR(64)
);""",
        "announcements": """CREATE TABLE IF NOT EXISTS `announcements` (
  `id` INT PRIMARY KEY, `title` VARCHAR(160), `message` TEXT, `target_scope` VARCHAR(16),
  `target_emails` TEXT, `channels` VARCHAR(64), `created_by_email` VARCHAR(255), `sent_count` INT, `created_at` VARCHAR(64)
);""",
        "mess_menu_items": """CREATE TABLE IF NOT EXISTS `mess_menu_items` (
  `id` INT PRIMARY KEY, `day` VARCHAR(16), `meal_type` VARCHAR(16), `items` TEXT, `timing` VARCHAR(48),
  `source_filename` VARCHAR(255), `updated_at` VARCHAR(64)
);""",
        "notification_history": """CREATE TABLE IF NOT EXISTS `notification_history` (
  `id` INT PRIMARY KEY, `user_id` INT, `notification_type` VARCHAR(48), `channel` VARCHAR(24),
  `target_date` VARCHAR(10), `dedupe_key` VARCHAR(160), `message` TEXT, `sent_at` VARCHAR(64),
  `status` VARCHAR(24), `error_message` TEXT, `meta_message_id` VARCHAR(160)
);""",
    }

    for tbl_name, rows in tables.items():
        lines.append(f"-- Table: {tbl_name} ({len(rows)} rows)")
        if tbl_name in ddl_map:
            lines.append(ddl_map[tbl_name])
        lines.append(f"DELETE FROM `{tbl_name}`;")
        if rows:
            cols = list(rows[0].keys())
            col_sql = ", ".join(f"`{c}`" for c in cols)
            for row in rows:
                val_sql = ", ".join(_sql_val(row.get(c)) for c in cols)
                lines.append(f"INSERT INTO `{tbl_name}` ({col_sql}) VALUES ({val_sql});")
        lines.append("")

    lines.append("SET FOREIGN_KEY_CHECKS = 1;")
    return "\n".join(lines)


def _assign_attrs(obj: Any, row: dict[str, Any], skip: set[str]) -> None:
    dt_cols = {
        c.name for c in obj.__table__.columns
        if "DATETIME" in str(c.type).upper() or "TIMESTAMP" in str(c.type).upper()
    }
    valid_cols = {c.name for c in obj.__table__.columns}
    for k, v in row.items():
        if k in skip or k not in valid_cols:
            continue
        setattr(obj, k, _parse_dt(v) if k in dt_cols else v)


def import_backup_json(db: Session, payload: dict[str, Any], *, merge_by_email: bool = True) -> dict[str, int]:
    """
    Restore a Smart Time JSON snapshot into the current database (PostgreSQL / SQLite).
    Safely remaps user_id & timetable_id foreign keys by email so restoring onto a fresh
    Render database (even one with a seeded Super Admin) never fails with PK conflicts.
    """
    if not isinstance(payload, dict) or "tables" not in payload:
        raise ValueError("Invalid backup file: missing 'tables' object.")
    tables = payload["tables"]
    counts: dict[str, int] = {}

    # 1. System Control toggles
    sc_cnt = 0
    for row in tables.get("system_control", []):
        key = row.get("key")
        if not key:
            continue
        existing = db.execute(select(SystemControl).where(SystemControl.key == key)).scalar_one_or_none()
        if existing:
            existing.value = str(row.get("value", ""))
        else:
            db.add(SystemControl(key=key, value=str(row.get("value", ""))))
        sc_cnt += 1
    db.flush()
    counts["system_control"] = sc_cnt

    # 2. Users (build old_id -> new_id map)
    user_map: dict[int, int] = {}
    u_cnt = 0
    for row in tables.get("users", []):
        old_id = row.get("id")
        email = (row.get("email") or "").strip().lower()
        if not email:
            continue
        existing = db.execute(select(User).where(User.email == email)).scalar_one_or_none()
        if existing:
            if merge_by_email:
                _assign_attrs(existing, row, skip={"id", "email"})
                db.flush()
            user_obj = existing
        else:
            user_obj = User(email=email, name=row.get("name") or "Student", password_hash=row.get("password_hash") or "")
            _assign_attrs(user_obj, row, skip={"id", "email"})
            db.add(user_obj)
            db.flush()
            u_cnt += 1
        if old_id is not None:
            user_map[int(old_id)] = user_obj.id
    counts["users_added"] = u_cnt

    # 3. Notification Settings
    ns_cnt = 0
    for row in tables.get("notification_settings", []):
        new_uid = user_map.get(int(row.get("user_id", -1)))
        if not new_uid:
            continue
        existing = db.execute(
            select(NotificationSettings).where(NotificationSettings.user_id == new_uid)
        ).scalar_one_or_none()
        if existing:
            _assign_attrs(existing, row, skip={"id", "user_id"})
        else:
            ns = NotificationSettings(user_id=new_uid)
            _assign_attrs(ns, row, skip={"id", "user_id"})
            db.add(ns)
        ns_cnt += 1
    db.flush()
    counts["notification_settings"] = ns_cnt

    # 4. Timetables & Classes (rebuild old_tt_id -> new_tt_id map)
    tt_map: dict[int, int] = {}
    tt_cnt = 0
    for row in tables.get("timetables", []):
        old_tt_id = row.get("id")
        new_uid = user_map.get(int(row.get("user_id", -1)))
        if not new_uid:
            continue
        existing = db.execute(
            select(Timetable).where(
                Timetable.user_id == new_uid,
                Timetable.version == int(row.get("version", 1)),
                Timetable.filename == (row.get("filename") or ""),
            )
        ).scalar_one_or_none()
        if existing:
            tt_obj = existing
        else:
            tt_obj = Timetable(user_id=new_uid, filename=row.get("filename") or "backup")
            _assign_attrs(tt_obj, row, skip={"id", "user_id"})
            db.add(tt_obj)
            db.flush()
            tt_cnt += 1
        if old_tt_id is not None:
            tt_map[int(old_tt_id)] = tt_obj.id
    counts["timetables_added"] = tt_cnt

    cls_cnt = 0
    # Only insert classes for newly created timetables to prevent duplicate rows on re-import
    existing_cls_tt_ids = {
        tid for (tid,) in db.execute(select(TimetableClass.timetable_id).distinct()).all()
    }
    for row in tables.get("classes", []):
        new_tid = tt_map.get(int(row.get("timetable_id", -1)))
        if not new_tid or new_tid in existing_cls_tt_ids:
            continue
        obj = TimetableClass(
            timetable_id=new_tid,
            day=row.get("day") or "Monday",
            subject=row.get("subject") or "Class",
            start_time=row.get("start_time") or "09:00",
            end_time=row.get("end_time") or "10:00",
        )
        _assign_attrs(obj, row, skip={"id", "timetable_id"})
        db.add(obj)
        cls_cnt += 1
    counts["classes_added"] = cls_cnt

    # 5. Holidays & Special Working Days
    hol_cnt = 0
    for row in tables.get("holidays", []):
        new_uid = user_map.get(int(row.get("user_id", -1)))
        d = row.get("date")
        if not new_uid or not d:
            continue
        exists = db.execute(select(Holiday).where(Holiday.user_id == new_uid, Holiday.date == d)).scalar_one_or_none()
        if not exists:
            obj = Holiday(user_id=new_uid, date=d, title=row.get("title") or "Holiday")
            _assign_attrs(obj, row, skip={"id", "user_id"})
            db.add(obj)
            hol_cnt += 1
    counts["holidays_added"] = hol_cnt

    sp_cnt = 0
    for row in tables.get("special_working_days", []):
        new_uid = user_map.get(int(row.get("user_id", -1)))
        d = row.get("date")
        if not new_uid or not d:
            continue
        exists = db.execute(
            select(SpecialWorkingDay).where(SpecialWorkingDay.user_id == new_uid, SpecialWorkingDay.date == d)
        ).scalar_one_or_none()
        if not exists:
            obj = SpecialWorkingDay(user_id=new_uid, date=d, follow_day=row.get("follow_day") or "Monday")
            _assign_attrs(obj, row, skip={"id", "user_id"})
            db.add(obj)
            sp_cnt += 1
    counts["special_days_added"] = sp_cnt

    # 6. Custom Reminders
    rem_cnt = 0
    for row in tables.get("custom_reminders", []):
        new_uid = user_map.get(int(row.get("user_id", -1)))
        if not new_uid:
            continue
        exists = db.execute(
            select(CustomReminder).where(
                CustomReminder.user_id == new_uid,
                CustomReminder.title == (row.get("title") or ""),
                CustomReminder.reminder_time == (row.get("reminder_time") or ""),
                CustomReminder.repeat_mode == (row.get("repeat_mode") or "once"),
            )
        ).scalar_one_or_none()
        if not exists:
            obj = CustomReminder(
                user_id=new_uid,
                title=row.get("title") or "Reminder",
                reminder_time=row.get("reminder_time") or "09:00",
            )
            _assign_attrs(obj, row, skip={"id", "user_id"})
            db.add(obj)
            rem_cnt += 1
    counts["reminders_added"] = rem_cnt

    # 7. Mess Menu Items (upsert by day + meal_type)
    mm_cnt = 0
    for row in tables.get("mess_menu_items", []):
        d = row.get("day")
        m = row.get("meal_type")
        if not d or not m:
            continue
        existing = db.execute(
            select(MessMenuItem).where(MessMenuItem.day == d, MessMenuItem.meal_type == m)
        ).scalar_one_or_none()
        if existing:
            _assign_attrs(existing, row, skip={"id"})
        else:
            obj = MessMenuItem(day=d, meal_type=m, items=row.get("items") or "")
            _assign_attrs(obj, row, skip={"id"})
            db.add(obj)
        mm_cnt += 1
    counts["mess_menu_items"] = mm_cnt

    # 8. Announcements (dedupe by title + created_at)
    ann_cnt = 0
    for row in tables.get("announcements", []):
        title = row.get("title") or ""
        msg = row.get("message") or ""
        exists = db.execute(
            select(Announcement).where(Announcement.title == title, Announcement.message == msg)
        ).scalar_one_or_none()
        if not exists:
            obj = Announcement(title=title, message=msg)
            _assign_attrs(obj, row, skip={"id"})
            db.add(obj)
            ann_cnt += 1
    counts["announcements_added"] = ann_cnt

    db.commit()
    return counts


def serialize_backup_pretty(db: Session) -> str:
    return json.dumps(export_backup_json(db), ensure_ascii=False, indent=2)
