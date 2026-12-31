from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field


DayName = Literal["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]


# --- Auth / User ---
class RegisterRequest(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    email: EmailStr
    password: str = Field(min_length=6, max_length=128)
    phone_number: str = Field(default="", max_length=32)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ForgotPasswordResetRequest(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^\d{6}$")
    new_password: str = Field(min_length=6, max_length=128)


class UserProfileUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=120)
    phone_number: str | None = Field(default=None, max_length=32)
    timezone: str | None = Field(default=None, max_length=64)
    whatsapp_consent: bool | None = None


class UserResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    email: str
    phone_number: str
    phone_verified: bool = False
    phone_verified_at: datetime | None = None
    timezone: str
    whatsapp_consent: bool
    whatsapp_consent_at: datetime | None = None
    is_super_admin: bool = False
    is_admin: bool = False
    service_paused: bool = False
    assigned_theme: str = "auto"
    global_service_paused: bool = False
    mess_menu_enabled: bool = False
    created_at: datetime


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse


# --- Timetable Classes ---
class ClassBase(BaseModel):
    day: DayName
    class_date: str = Field(default="", max_length=10)
    subject: str = Field(min_length=1, max_length=200)
    subject_code: str = Field(default="", max_length=40)
    start_time: str = Field(pattern=r"^\d{2}:\d{2}$")
    end_time: str = Field(pattern=r"^\d{2}:\d{2}$")
    classroom: str = Field(default="", max_length=120)
    faculty: str = Field(default="", max_length=120)
    class_type: str = Field(default="lecture", max_length=32)
    is_free: bool = False


class ClassCreate(ClassBase):
    pass


class ClassUpdate(BaseModel):
    day: DayName | None = None
    subject: str | None = Field(default=None, min_length=1, max_length=200)
    subject_code: str | None = Field(default=None, max_length=40)
    start_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    end_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    classroom: str | None = Field(default=None, max_length=120)
    faculty: str | None = Field(default=None, max_length=120)
    class_type: str | None = Field(default=None, max_length=32)
    is_free: bool | None = None


class ClassResponse(ClassBase):
    model_config = ConfigDict(from_attributes=True)

    id: int
    timetable_id: int


class TimetableSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    filename: str
    uploaded_at: datetime
    version: int
    is_active: bool
    extraction_method: str
    notes: str = ""
    class_count: int = 0


# --- Upload & Verification ---
class ExtractedClassDraft(BaseModel):
    day: str
    class_date: str = ""
    subject: str
    subject_code: str = ""
    start_time: str = ""
    end_time: str = ""
    classroom: str = ""
    faculty: str = ""
    class_type: str = "lecture"
    is_free: bool = False
    confidence: float = 0.8
    needs_review: bool = False
    review_reason: str = ""


class UploadExtractResponse(BaseModel):
    draft_token: str
    filename: str
    extraction_method: str
    layout_detected: str
    ocr_used: bool
    ocr_available: bool
    ai_used: bool
    pages_processed: int
    classes: list[ExtractedClassDraft]
    warnings: list[str]
    errors: list[str]
    detected_days: list[str]
    raw_preview: str = ""


class ConfirmUploadRequest(BaseModel):
    draft_token: str
    classes: list[ClassCreate]
    notes: str = Field(default="", max_length=500)
    replace_existing: bool = True


# --- Holidays / Special Working Days / Overrides ---
class HolidayCreate(BaseModel):
    date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    title: str = Field(min_length=1, max_length=160)


class HolidayResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    date: str
    title: str
    created_at: datetime


class SpecialWorkingDayCreate(BaseModel):
    date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    follow_day: Literal["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    note: str = Field(default="", max_length=200)


class SpecialWorkingDayResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    date: str
    follow_day: str
    note: str
    created_at: datetime


class ClassOverrideCreate(BaseModel):
    date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    class_id: int | None = None
    action: Literal["cancel", "reschedule", "add"]
    subject: str = Field(default="", max_length=200)
    subject_code: str = Field(default="", max_length=40)
    start_time: str = Field(default="", max_length=8)
    end_time: str = Field(default="", max_length=8)
    classroom: str = Field(default="", max_length=120)
    faculty: str = Field(default="", max_length=120)
    note: str = Field(default="", max_length=240)


class ClassOverrideResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    date: str
    class_id: int | None = None
    action: str
    subject: str
    subject_code: str
    start_time: str
    end_time: str
    classroom: str
    faculty: str
    note: str
    created_at: datetime


# --- Notification Settings ---
class NotificationSettingsUpdate(BaseModel):
    phone_number: str | None = Field(default=None, max_length=32)
    whatsapp_consent: bool | None = None
    notification_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    whatsapp_enabled: bool | None = None
    sms_enabled: bool | None = None
    sms_fallback_enabled: bool | None = None
    android_notifications_enabled: bool | None = None
    delivery_mode: Literal["whatsapp_only", "sms_only", "both"] | None = None
    reminder_enabled: bool | None = None
    first_class_reminder_enabled: bool | None = None
    per_class_reminder_enabled: bool | None = None
    per_class_reminder_minutes: int | None = Field(default=None, ge=5, le=60)
    change_alert_enabled: bool | None = None
    tomorrow_preview_enabled: bool | None = None
    tomorrow_preview_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    use_template: bool | None = None
    template_name: str | None = Field(default=None, max_length=120)
    template_language: str | None = Field(default=None, max_length=16)


class WhatsAppCredentialsUpdate(BaseModel):
    whatsapp_phone_number_id: str | None = Field(default=None, max_length=128)
    whatsapp_business_account_id: str | None = Field(default=None, max_length=128)
    whatsapp_access_token: str | None = Field(default=None, max_length=1024)
    clear_credentials: bool = False


class NotificationSettingsResponse(BaseModel):
    phone_number: str
    phone_verified: bool = False
    whatsapp_consent: bool
    timezone: str
    notification_time: str
    whatsapp_enabled: bool
    sms_enabled: bool = False
    sms_fallback_enabled: bool = True
    android_notifications_enabled: bool = True
    delivery_mode: str = "whatsapp_only"
    reminder_enabled: bool
    first_class_reminder_enabled: bool
    per_class_reminder_enabled: bool
    per_class_reminder_minutes: int
    change_alert_enabled: bool
    tomorrow_preview_enabled: bool
    tomorrow_preview_time: str
    use_template: bool
    template_name: str
    template_language: str
    has_custom_credentials: bool
    whatsapp_phone_number_id_masked: str
    whatsapp_business_account_id_masked: str
    env_configured: bool
    test_mode: bool
    sms_test_mode: bool = True
    sms_configured: bool = False


class NotificationHistoryResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    notification_type: str
    channel: str = "whatsapp"
    target_date: str
    message: str
    sent_at: datetime
    status: str
    error_message: str
    meta_message_id: str


class TestMessageRequest(BaseModel):
    custom_note: str | None = Field(default=None, max_length=200)
    send_today_schedule: bool = True
    channel: Literal["whatsapp", "sms", "both", "configured"] = "whatsapp"


class PhoneVerifyOtpRequest(BaseModel):
    code: str = Field(pattern=r"^\d{6}$")


class AndroidNotificationAckRequest(BaseModel):
    notification_type: str = Field(default="daily", max_length=32)
    target_date: str = Field(default="", max_length=10)
    message: str = Field(min_length=1, max_length=2000)
    status: Literal["sent", "failed"] = "sent"
    error_message: str = Field(default="", max_length=500)


# --- Custom Reminders (Extra Class / Daily / Specific Date & Time) ---
ReminderCategory = Literal["extra_class", "exam", "assignment", "meeting", "general"]
ReminderRepeatMode = Literal["once", "daily", "weekly"]


class CustomReminderCreate(BaseModel):
    title: str = Field(min_length=1, max_length=160)
    category: ReminderCategory = "extra_class"
    note: str = Field(default="", max_length=240)
    repeat_mode: ReminderRepeatMode = "once"
    reminder_date: str = Field(default="", max_length=10)
    weekdays: str = Field(default="", max_length=64)
    reminder_time: str = Field(pattern=r"^\d{2}:\d{2}$")
    lead_minutes: int = Field(default=0, ge=0, le=120)
    is_active: bool = True


class CustomReminderUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=160)
    category: ReminderCategory | None = None
    note: str | None = Field(default=None, max_length=240)
    repeat_mode: ReminderRepeatMode | None = None
    reminder_date: str | None = Field(default=None, max_length=10)
    weekdays: str | None = Field(default=None, max_length=64)
    reminder_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    lead_minutes: int | None = Field(default=None, ge=0, le=120)
    is_active: bool | None = None


class CustomReminderResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    title: str
    category: str
    note: str
    repeat_mode: str
    reminder_date: str
    weekdays: str
    reminder_time: str
    lead_minutes: int
    is_active: bool
    created_at: datetime


# --- FCM Device Tokens & Super Admin Broadcast Announcements ---
class DeviceTokenRequest(BaseModel):
    token: str = Field(min_length=16, max_length=512)
    platform: Literal["android", "ios", "web"] = "android"


class BroadcastRequest(BaseModel):
    title: str = Field(min_length=2, max_length=160)
    message: str = Field(min_length=2, max_length=1500)
    target_scope: Literal["all", "emails"] = "all"
    target_emails: str = Field(default="", max_length=4000)
    send_whatsapp: bool = True
    send_sms: bool = False
    send_push: bool = True


class AnnouncementResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    title: str
    message: str
    target_scope: str
    channels: str
    created_by_email: str
    sent_count: int
    created_at: datetime


# --- Mess / Food Menu (Breakfast / Lunch / Dinner) ---
MealType = Literal["breakfast", "lunch", "dinner"]


class MessMenuItemUpsert(BaseModel):
    day: DayName
    meal_type: MealType
    items: str = Field(min_length=1, max_length=2000)
    timing: str = Field(default="", max_length=48)


class MessMenuToggleRequest(BaseModel):
    enabled: bool
