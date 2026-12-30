from __future__ import annotations

import logging
from datetime import timedelta

from apscheduler.schedulers.background import BackgroundScheduler
from apscheduler.triggers.cron import CronTrigger
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from backend.config import get_settings
from backend.database import SessionLocal
from backend.models import CustomReminder, NotificationSettings, User
from backend.services.control_service import is_global_service_paused
from backend.services.delivery_service import dispatch_schedule_notification
from backend.services.schedule_service import resolve_schedule_for_date
from backend.services.sms_service import format_sms_schedule_message
from backend.services.whatsapp_service import (
    format_class_reminder_message,
    format_daily_schedule_message,
    format_tomorrow_preview_message,
)
from backend.utils.time_utils import IST, format_time_12h, hhmm_to_minutes, now_in_tz

logger = logging.getLogger(__name__)

_scheduler: BackgroundScheduler | None = None


def run_scheduler_tick(db: Session | None = None) -> dict:
    """
    Evaluate all users with WhatsApp and/or SMS notifications enabled for the current minute
    in their timezone (default Asia/Kolkata). Runs purely on the cloud backend — independent
    of whether the Flutter APK is open, closed, or the phone is switched off.
    """
    owns_db = db is None
    session = db or SessionLocal()
    summary = {"daily_sent": 0, "reminders_sent": 0, "previews_sent": 0, "fallbacks": 0, "errors": 0}

    try:
        if is_global_service_paused(session):
            logger.info("Global notification service is PAUSED by Super Admin — skipping scheduler tick.")
            return {**summary, "global_service_paused": True}

        rows = session.execute(
            select(NotificationSettings, User)
            .join(User, User.id == NotificationSettings.user_id)
            .where(
                User.service_paused.is_(False),
                or_(
                    NotificationSettings.whatsapp_enabled.is_(True),
                    NotificationSettings.sms_enabled.is_(True),
                ),
            )
        ).all()

        for notif_cfg, user in rows:
            tz = user.timezone or get_settings().timezone or "Asia/Kolkata"
            now = now_in_tz(tz)
            today_str = now.strftime("%Y-%m-%d")
            current_hhmm = now.strftime("%H:%M")
            now_min = now.hour * 60 + now.minute

            try:
                # 1. Daily morning schedule notification (WhatsApp / SMS / Both + fallback)
                if current_hhmm == (notif_cfg.notification_time or "07:00"):
                    sched = resolve_schedule_for_date(session, user, today_str)
                    res = dispatch_schedule_notification(
                        session,
                        user,
                        notif_cfg,
                        whatsapp_message=format_daily_schedule_message(sched),
                        sms_message=format_sms_schedule_message(sched),
                        notification_type="daily",
                        target_date=today_str,
                        dedupe_prefix=f"daily:{today_str}",
                    )
                    if res.any_success:
                        summary["daily_sent"] += 1
                    if res.fallback_triggered:
                        summary["fallbacks"] += 1
                    if res.errors and not res.any_success:
                        summary["errors"] += 1

                # 2. First class reminder (30 minutes before first class)
                if notif_cfg.first_class_reminder_enabled or notif_cfg.reminder_enabled:
                    sched = resolve_schedule_for_date(session, user, today_str)
                    classes = sched.get("classes", [])
                    if classes:
                        first_cls = classes[0]
                        first_start = hhmm_to_minutes(first_cls["start_time"])
                        if first_start >= 0 and (first_start - now_min) == 30:
                            wa_msg = format_class_reminder_message(first_cls, 30)
                            res = dispatch_schedule_notification(
                                session,
                                user,
                                notif_cfg,
                                whatsapp_message=wa_msg,
                                sms_message=wa_msg.replace("⏰", "").replace("📚", "").replace("🕒", "").replace("🏫", "").replace("👨‍🏫", ""),
                                notification_type="reminder_first",
                                target_date=today_str,
                                dedupe_prefix=f"reminder_first:{today_str}:{first_cls['start_time']}",
                            )
                            if res.any_success:
                                summary["reminders_sent"] += 1

                # 3. Per-class reminder (N minutes before each class)
                if notif_cfg.per_class_reminder_enabled:
                    lead = int(notif_cfg.per_class_reminder_minutes or 10)
                    sched = resolve_schedule_for_date(session, user, today_str)
                    for cls in sched.get("classes", []):
                        cls_start = hhmm_to_minutes(cls["start_time"])
                        if cls_start >= 0 and (cls_start - now_min) == lead:
                            wa_msg = format_class_reminder_message(cls, lead)
                            res = dispatch_schedule_notification(
                                session,
                                user,
                                notif_cfg,
                                whatsapp_message=wa_msg,
                                sms_message=wa_msg.replace("⏰", "").replace("📚", "").replace("🕒", "").replace("🏫", "").replace("👨‍🏫", ""),
                                notification_type="reminder_class",
                                target_date=today_str,
                                dedupe_prefix=f"reminder_class:{today_str}:{cls['start_time']}:{cls['subject'][:20]}",
                            )
                            if res.any_success:
                                summary["reminders_sent"] += 1

                # 4. Tomorrow preview evening message
                if notif_cfg.tomorrow_preview_enabled and current_hhmm == (notif_cfg.tomorrow_preview_time or "21:00"):
                    tomorrow_str = (now + timedelta(days=1)).strftime("%Y-%m-%d")
                    t_sched = resolve_schedule_for_date(session, user, tomorrow_str)
                    res = dispatch_schedule_notification(
                        session,
                        user,
                        notif_cfg,
                        whatsapp_message=format_tomorrow_preview_message(t_sched),
                        sms_message=format_sms_schedule_message(t_sched, heading="Tomorrow Preview:"),
                        notification_type="tomorrow_preview",
                        target_date=tomorrow_str,
                        dedupe_prefix=f"tomorrow_preview:{tomorrow_str}",
                    )
                    if res.any_success:
                        summary["previews_sent"] += 1

                # 5. Custom Reminders (extra class, daily, specific date/time, weekly)
                custom_rems = (
                    session.execute(
                        select(CustomReminder).where(
                            CustomReminder.user_id == user.id,
                            CustomReminder.is_active.is_(True),
                        )
                    )
                    .scalars()
                    .all()
                )
                today_weekday = now.strftime("%A")
                for rem in custom_rems:
                    target_min = hhmm_to_minutes(rem.reminder_time)
                    if target_min < 0:
                        continue
                    fire_min = target_min - int(rem.lead_minutes or 0)
                    if fire_min != now_min:
                        continue
                    matches = (
                        rem.repeat_mode == "daily"
                        or (rem.repeat_mode == "once" and rem.reminder_date == today_str)
                        or (
                            rem.repeat_mode == "weekly"
                            and today_weekday in {d.strip() for d in (rem.weekdays or "").split(",") if d.strip()}
                        )
                    )
                    if not matches:
                        continue
                    cat_label = rem.category.replace("_", " ").title()
                    when_note = (
                        f"Starts in {rem.lead_minutes} min ({format_time_12h(rem.reminder_time)})"
                        if rem.lead_minutes > 0
                        else f"Scheduled for {format_time_12h(rem.reminder_time)}"
                    )
                    wa_msg = (
                        f"🔔 *{cat_label} Reminder*\n\n"
                        f"📌 *{rem.title}*\n"
                        f"⏰ {when_note}"
                        + (f"\n📝 {rem.note}" if rem.note else "")
                    )
                    sms_msg = f"{cat_label} Reminder: {rem.title} - {when_note}" + (f" ({rem.note})" if rem.note else "")
                    res = dispatch_schedule_notification(
                        session,
                        user,
                        notif_cfg,
                        whatsapp_message=wa_msg,
                        sms_message=sms_msg,
                        notification_type="custom_reminder",
                        target_date=today_str,
                        dedupe_prefix=f"custom_reminder:{rem.id}:{today_str}",
                    )
                    if res.any_success:
                        summary["reminders_sent"] += 1
                    # Auto-deactivate one-time reminders after firing
                    if rem.repeat_mode == "once":
                        rem.is_active = False
                        session.commit()
            except Exception:
                logger.exception("Scheduler tick error for user_id=%s", user.id)
                summary["errors"] += 1
    finally:
        if owns_db:
            session.close()

    return summary


def start_scheduler() -> None:
    global _scheduler
    settings = get_settings()
    if not settings.enable_scheduler:
        logger.info("Background scheduler disabled by configuration.")
        return
    if _scheduler and _scheduler.running:
        return

    _scheduler = BackgroundScheduler(timezone=IST)
    _scheduler.add_job(
        run_scheduler_tick,
        trigger=CronTrigger(second=5, timezone=IST),
        id="smart_timetable_minute_tick",
        replace_existing=True,
        coalesce=True,
        max_instances=1,
    )
    _scheduler.start()
    logger.info("APScheduler started (timezone=Asia/Kolkata, checking every minute).")


def stop_scheduler() -> None:
    global _scheduler
    if _scheduler and _scheduler.running:
        _scheduler.shutdown(wait=False)
        logger.info("APScheduler stopped.")
    _scheduler = None


def get_scheduler_status() -> dict:
    running = bool(_scheduler and _scheduler.running)
    next_run = None
    if running and _scheduler:
        job = _scheduler.get_job("smart_timetable_minute_tick")
        if job and job.next_run_time:
            next_run = job.next_run_time.isoformat()
    return {
        "running": running,
        "timezone": "Asia/Kolkata",
        "next_tick": next_run,
    }
