from __future__ import annotations

from datetime import datetime, timezone

from sqlalchemy import (
    Boolean,
    DateTime,
    ForeignKey,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from backend.database import Base


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


class User(Base):
    __tablename__ = "users"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True, nullable=False)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    phone_number: Mapped[str] = mapped_column(String(32), default="", nullable=False)
    phone_verified: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    phone_verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    phone_otp_hash: Mapped[str] = mapped_column(String(255), default="", nullable=False)
    phone_otp_expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    timezone: Mapped[str] = mapped_column(String(64), default="Asia/Kolkata", nullable=False)
    whatsapp_consent: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    whatsapp_consent_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    is_super_admin: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_admin: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    service_paused: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    assigned_theme: Mapped[str] = mapped_column(String(24), default="auto", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)

    timetables: Mapped[list[Timetable]] = relationship("Timetable", back_populates="user", cascade="all, delete-orphan")
    notification_settings: Mapped[NotificationSettings | None] = relationship(
        "NotificationSettings", back_populates="user", uselist=False, cascade="all, delete-orphan"
    )
    notification_history: Mapped[list[NotificationHistory]] = relationship(
        "NotificationHistory", back_populates="user", cascade="all, delete-orphan"
    )
    holidays: Mapped[list[Holiday]] = relationship("Holiday", back_populates="user", cascade="all, delete-orphan")
    special_working_days: Mapped[list[SpecialWorkingDay]] = relationship(
        "SpecialWorkingDay", back_populates="user", cascade="all, delete-orphan"
    )
    class_overrides: Mapped[list[ClassOverride]] = relationship(
        "ClassOverride", back_populates="user", cascade="all, delete-orphan"
    )
    custom_reminders: Mapped[list[CustomReminder]] = relationship(
        "CustomReminder", back_populates="user", cascade="all, delete-orphan"
    )
    device_tokens: Mapped[list[DeviceToken]] = relationship(
        "DeviceToken", back_populates="user", cascade="all, delete-orphan"
    )


class Timetable(Base):
    __tablename__ = "timetables"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    filename: Mapped[str] = mapped_column(String(255), nullable=False)
    uploaded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)
    version: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False, index=True)
    extraction_method: Mapped[str] = mapped_column(String(64), default="pdfplumber", nullable=False)
    notes: Mapped[str] = mapped_column(Text, default="", nullable=False)

    user: Mapped[User] = relationship("User", back_populates="timetables")
    classes: Mapped[list[TimetableClass]] = relationship(
        "TimetableClass", back_populates="timetable", cascade="all, delete-orphan"
    )


class TimetableClass(Base):
    __tablename__ = "classes"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    timetable_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("timetables.id", ondelete="CASCADE"), index=True, nullable=False
    )
    day: Mapped[str] = mapped_column(String(16), index=True, nullable=False)
    class_date: Mapped[str] = mapped_column(String(10), default="", index=True, nullable=False)  # Optional YYYY-MM-DD for calendar/day-order timetables
    subject: Mapped[str] = mapped_column(String(200), nullable=False)
    subject_code: Mapped[str] = mapped_column(String(40), default="", nullable=False)
    start_time: Mapped[str] = mapped_column(String(8), nullable=False)  # 24h HH:MM
    end_time: Mapped[str] = mapped_column(String(8), nullable=False)    # 24h HH:MM
    classroom: Mapped[str] = mapped_column(String(120), default="", nullable=False)
    faculty: Mapped[str] = mapped_column(String(120), default="", nullable=False)
    class_type: Mapped[str] = mapped_column(String(32), default="lecture", nullable=False)
    is_free: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)

    timetable: Mapped[Timetable] = relationship("Timetable", back_populates="classes")


class NotificationSettings(Base):
    __tablename__ = "notification_settings"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), unique=True, index=True, nullable=False
    )
    notification_time: Mapped[str] = mapped_column(String(8), default="07:00", nullable=False)
    whatsapp_enabled: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    sms_enabled: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    sms_fallback_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    android_notifications_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    delivery_mode: Mapped[str] = mapped_column(String(24), default="whatsapp_only", nullable=False)  # whatsapp_only | sms_only | both
    reminder_enabled: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    first_class_reminder_enabled: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    per_class_reminder_enabled: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    per_class_reminder_minutes: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    change_alert_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    tomorrow_preview_enabled: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    tomorrow_preview_time: Mapped[str] = mapped_column(String(8), default="21:00", nullable=False)

    use_template: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    template_name: Mapped[str] = mapped_column(String(120), default="", nullable=False)
    template_language: Mapped[str] = mapped_column(String(16), default="en_US", nullable=False)

    # Server-side encrypted credentials override (never returned raw to frontend)
    whatsapp_phone_number_id: Mapped[str] = mapped_column(String(128), default="", nullable=False)
    whatsapp_business_account_id: Mapped[str] = mapped_column(String(128), default="", nullable=False)
    whatsapp_access_token_encrypted: Mapped[str] = mapped_column(Text, default="", nullable=False)

    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False)

    user: Mapped[User] = relationship("User", back_populates="notification_settings")


class NotificationHistory(Base):
    __tablename__ = "notification_history"
    __table_args__ = (
        UniqueConstraint("user_id", "dedupe_key", name="uq_notification_user_dedupe"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    notification_type: Mapped[str] = mapped_column(String(32), default="daily", nullable=False)
    channel: Mapped[str] = mapped_column(String(24), default="whatsapp", nullable=False)  # whatsapp | sms | android
    target_date: Mapped[str] = mapped_column(String(10), default="", nullable=False)  # YYYY-MM-DD
    dedupe_key: Mapped[str | None] = mapped_column(String(128), nullable=True)
    message: Mapped[str] = mapped_column(Text, nullable=False)
    sent_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)
    status: Mapped[str] = mapped_column(String(24), default="pending", nullable=False)  # sent | simulated | failed | skipped
    error_message: Mapped[str] = mapped_column(Text, default="", nullable=False)
    meta_message_id: Mapped[str] = mapped_column(String(160), default="", nullable=False)

    user: Mapped[User] = relationship("User", back_populates="notification_history")


class Holiday(Base):
    __tablename__ = "holidays"
    __table_args__ = (UniqueConstraint("user_id", "date", name="uq_holiday_user_date"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    date: Mapped[str] = mapped_column(String(10), nullable=False)  # YYYY-MM-DD
    title: Mapped[str] = mapped_column(String(160), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)

    user: Mapped[User] = relationship("User", back_populates="holidays")


class SpecialWorkingDay(Base):
    __tablename__ = "special_working_days"
    __table_args__ = (UniqueConstraint("user_id", "date", name="uq_special_day_user_date"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    date: Mapped[str] = mapped_column(String(10), nullable=False)  # YYYY-MM-DD
    follow_day: Mapped[str] = mapped_column(String(16), nullable=False)  # Monday..Saturday
    note: Mapped[str] = mapped_column(String(200), default="", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)

    user: Mapped[User] = relationship("User", back_populates="special_working_days")


class ClassOverride(Base):
    __tablename__ = "class_overrides"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    date: Mapped[str] = mapped_column(String(10), index=True, nullable=False)  # YYYY-MM-DD
    class_id: Mapped[int | None] = mapped_column(Integer, nullable=True)
    action: Mapped[str] = mapped_column(String(24), nullable=False)  # cancel | reschedule | add
    subject: Mapped[str] = mapped_column(String(200), default="", nullable=False)
    subject_code: Mapped[str] = mapped_column(String(40), default="", nullable=False)
    start_time: Mapped[str] = mapped_column(String(8), default="", nullable=False)
    end_time: Mapped[str] = mapped_column(String(8), default="", nullable=False)
    classroom: Mapped[str] = mapped_column(String(120), default="", nullable=False)
    faculty: Mapped[str] = mapped_column(String(120), default="", nullable=False)
    note: Mapped[str] = mapped_column(String(240), default="", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)

    user: Mapped[User] = relationship("User", back_populates="class_overrides")


class UploadDraft(Base):
    """Stores temporary parsed extraction drafts awaiting user verification before saving."""

    __tablename__ = "upload_drafts"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    token: Mapped[str] = mapped_column(String(64), unique=True, index=True, nullable=False)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    filename: Mapped[str] = mapped_column(String(255), nullable=False)
    extraction_method: Mapped[str] = mapped_column(String(64), default="pdfplumber", nullable=False)
    extracted_json: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)


class SystemControl(Base):
    """Stores persistent global toggles (e.g., global_service_paused) controllable by Super Admin."""

    __tablename__ = "system_control"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    key: Mapped[str] = mapped_column(String(80), unique=True, index=True, nullable=False)
    value: Mapped[str] = mapped_column(Text, default="", nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False)


class CustomReminder(Base):
    """User-defined reminders for extra classes, exams, assignments, etc. (once / daily / weekly)."""

    __tablename__ = "custom_reminders"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    title: Mapped[str] = mapped_column(String(160), nullable=False)
    category: Mapped[str] = mapped_column(String(32), default="extra_class", nullable=False)
    note: Mapped[str] = mapped_column(String(240), default="", nullable=False)
    repeat_mode: Mapped[str] = mapped_column(String(16), default="once", nullable=False)  # once | daily | weekly
    reminder_date: Mapped[str] = mapped_column(String(10), default="", nullable=False)  # YYYY-MM-DD (for once)
    weekdays: Mapped[str] = mapped_column(String(64), default="", nullable=False)  # CSV e.g. Monday,Wednesday
    reminder_time: Mapped[str] = mapped_column(String(5), nullable=False)  # HH:MM (24h)
    lead_minutes: Mapped[int] = mapped_column(Integer, default=0, nullable=False)  # 0 = exact time
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)

    user: Mapped[User] = relationship("User", back_populates="custom_reminders")


class DeviceToken(Base):
    """Stores FCM push registration tokens per user device."""

    __tablename__ = "device_tokens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    token: Mapped[str] = mapped_column(String(512), unique=True, index=True, nullable=False)
    platform: Mapped[str] = mapped_column(String(24), default="android", nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False)

    user: Mapped[User] = relationship("User", back_populates="device_tokens")


class Announcement(Base):
    """Broadcast announcements created by Super Admin (all users or specific emails)."""

    __tablename__ = "announcements"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    title: Mapped[str] = mapped_column(String(160), nullable=False)
    message: Mapped[str] = mapped_column(Text, nullable=False)
    target_scope: Mapped[str] = mapped_column(String(16), default="all", nullable=False)  # all | emails
    target_emails: Mapped[str] = mapped_column(Text, default="", nullable=False)  # CSV lowercase emails
    channels: Mapped[str] = mapped_column(String(64), default="push,whatsapp,sms", nullable=False)
    created_by_email: Mapped[str] = mapped_column(String(255), default="", nullable=False)
    sent_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)


class MessMenuItem(Base):
    """Separate hostel / college mess menu (Breakfast / Lunch / Dinner) uploaded as PDF, Excel, or CSV."""

    __tablename__ = "mess_menu_items"
    __table_args__ = (UniqueConstraint("day", "meal_type", name="uq_mess_day_meal"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    day: Mapped[str] = mapped_column(String(16), nullable=False, index=True)
    meal_type: Mapped[str] = mapped_column(String(16), nullable=False, index=True)  # breakfast | lunch | dinner
    items: Mapped[str] = mapped_column(Text, default="", nullable=False)
    timing: Mapped[str] = mapped_column(String(48), default="", nullable=False)
    source_filename: Mapped[str] = mapped_column(String(255), default="", nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False)


class FestivalConfig(Base):
    """Super Admin-controlled reusable Festival Mode campaign (zero APK rebuilds needed)."""

    __tablename__ = "festivals"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    slug: Mapped[str] = mapped_column(String(80), unique=True, index=True, nullable=False)
    category: Mapped[str] = mapped_column(String(32), default="custom", nullable=False)
    is_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    start_date: Mapped[str] = mapped_column(String(10), nullable=False, index=True)  # YYYY-MM-DD (IST)
    end_date: Mapped[str] = mapped_column(String(10), nullable=False, index=True)    # YYYY-MM-DD (IST)
    priority: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    primary_color: Mapped[str] = mapped_column(String(16), default="#1A103B", nullable=False)
    secondary_color: Mapped[str] = mapped_column(String(16), default="#4833B5", nullable=False)
    accent_color: Mapped[str] = mapped_column(String(16), default="#FFD670", nullable=False)
    wish_title: Mapped[str] = mapped_column(String(160), nullable=False)
    wish_message: Mapped[str] = mapped_column(Text, default="", nullable=False)
    greeting_card_body: Mapped[str] = mapped_column(Text, default="", nullable=False)
    notification_title: Mapped[str] = mapped_column(String(160), default="", nullable=False)
    notification_body: Mapped[str] = mapped_column(Text, default="", nullable=False)
    effect_type: Mapped[str] = mapped_column(String(24), default="fireworks", nullable=False)
    banner_url: Mapped[str] = mapped_column(String(500), default="", nullable=False)
    show_countdown: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    gift_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    gift_title: Mapped[str] = mapped_column(String(120), default="Surprise Festival Gift", nullable=False)
    gift_reward_xp: Mapped[int] = mapped_column(Integer, default=50, nullable=False)
    gift_reward_badge: Mapped[str] = mapped_column(String(64), default="", nullable=False)
    gift_reward_theme: Mapped[str] = mapped_column(String(32), default="", nullable=False)
    garden_decor: Mapped[str] = mapped_column(String(32), default="lights", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False)


class FestivalBannerBlob(Base):
    """Stores uploaded custom festival banner image bytes directly in DB (survives Render restarts)."""

    __tablename__ = "festival_banners"

    festival_id: Mapped[int] = mapped_column(Integer, ForeignKey("festivals.id", ondelete="CASCADE"), primary_key=True)
    content_type: Mapped[str] = mapped_column(String(64), default="image/webp", nullable=False)
    data_base64: Mapped[str] = mapped_column(Text, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False)


class FestivalGiftClaim(Base):
    """Tracks one-time surprise gift box claims per student per festival."""

    __tablename__ = "festival_gift_claims"
    __table_args__ = (UniqueConstraint("user_id", "festival_id", name="uq_user_festival_gift"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    festival_id: Mapped[int] = mapped_column(Integer, ForeignKey("festivals.id", ondelete="CASCADE"), index=True, nullable=False)
    claimed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)


class StudentGarden(Base):
    """Grow With Time interactive virtual garden state per student."""

    __tablename__ = "student_gardens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), unique=True, index=True, nullable=False)
    plant_type: Mapped[str] = mapped_column(String(32), default="cherry", nullable=False)
    plant_name: Mapped[str] = mapped_column(String(60), default="My Daymark Tree", nullable=False)
    garden_style: Mapped[str] = mapped_column(String(32), default="meadow", nullable=False)
    xp: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    streak_days: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    last_checkin_date: Mapped[str] = mapped_column(String(10), default="", nullable=False)
    last_attendance_date: Mapped[str] = mapped_column(String(10), default="", nullable=False)
    goals_completed: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    assignments_completed: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    attendance_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    unlocked_plants: Mapped[str] = mapped_column(Text, default="cherry,lotus", nullable=False)
    badges: Mapped[str] = mapped_column(Text, default="", nullable=False)
    unlocked_themes: Mapped[str] = mapped_column(Text, default="", nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False)


class GardenActivityLog(Base):
    """Audit trail of student's own XP events inside Grow With Time."""

    __tablename__ = "garden_activity_logs"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    action: Mapped[str] = mapped_column(String(32), nullable=False)
    xp_delta: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    note: Mapped[str] = mapped_column(String(160), default="", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)


class TimeCapsule(Base):
    """Future Me Time Capsule — STRICTLY PRIVATE to owner; NO admin read endpoints exist."""

    __tablename__ = "time_capsules"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    title: Mapped[str] = mapped_column(String(120), nullable=False)
    message: Mapped[str] = mapped_column(Text, nullable=False)
    unlock_date: Mapped[str] = mapped_column(String(10), nullable=False, index=True)  # YYYY-MM-DD (IST)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)
    opened_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class GardenChallenge(Base):
    """Super Admin-managed academic challenges rewarding XP & badges."""

    __tablename__ = "garden_challenges"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    title: Mapped[str] = mapped_column(String(140), nullable=False)
    description: Mapped[str] = mapped_column(Text, default="", nullable=False)
    xp_reward: Mapped[int] = mapped_column(Integer, default=35, nullable=False)
    badge_key: Mapped[str] = mapped_column(String(64), default="", nullable=False)
    due_date: Mapped[str] = mapped_column(String(10), default="", nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)


class ChallengeCompletion(Base):
    """Tracks one-time completion of challenges per student."""

    __tablename__ = "challenge_completions"
    __table_args__ = (UniqueConstraint("user_id", "challenge_id", name="uq_user_challenge_done"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    challenge_id: Mapped[int] = mapped_column(Integer, ForeignKey("garden_challenges.id", ondelete="CASCADE"), index=True, nullable=False)
    completed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utc_now, nullable=False)
