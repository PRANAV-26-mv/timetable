from __future__ import annotations

import hashlib
import hmac
import json
import os
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

# Configure isolated test environment before importing app
TEST_DB_PATH = Path(__file__).resolve().parent / "test_smart_timetable.db"
os.environ["DATABASE_URL"] = f"sqlite:///{TEST_DB_PATH.as_posix()}"
os.environ["WHATSAPP_TEST_MODE"] = "true"
os.environ["WHATSAPP_VERIFY_TOKEN"] = "test-verify-token-123"
os.environ["WHATSAPP_APP_SECRET"] = "test-app-secret-456"
os.environ["ENABLE_SCHEDULER"] = "false"

from backend.config import get_settings  # noqa: E402
get_settings.cache_clear()

from backend.database import Base, get_db  # noqa: E402
from backend.main import create_app  # noqa: E402
from backend.services.notification_scheduler import run_scheduler_tick  # noqa: E402
from backend.services.whatsapp_service import format_daily_schedule_message  # noqa: E402
from backend.utils.time_utils import today_iso  # noqa: E402
from scripts.generate_sample_pdfs import generate_grid_timetable, generate_list_timetable  # noqa: E402


@pytest.fixture(scope="module")
def client_and_db(tmp_path_factory):
    if TEST_DB_PATH.exists():
        TEST_DB_PATH.unlink()

    engine = create_engine(f"sqlite:///{TEST_DB_PATH.as_posix()}", connect_args={"check_same_thread": False}, future=True)
    TestSession = sessionmaker(bind=engine, autoflush=False, autocommit=False, expire_on_commit=False, future=True)
    Base.metadata.create_all(bind=engine)

    app = create_app()

    def override_get_db():
        db = TestSession()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = override_get_db
    with TestClient(app) as client:
        yield client, TestSession, tmp_path_factory.mktemp("pdfs")

    from backend.database import engine as app_engine

    engine.dispose()
    app_engine.dispose()
    if TEST_DB_PATH.exists():
        try:
            TEST_DB_PATH.unlink()
        except PermissionError:
            pass
    for suffix in ("-wal", "-shm"):
        p = Path(str(TEST_DB_PATH) + suffix)
        if p.exists():
            try:
                p.unlink()
            except PermissionError:
                pass


def test_complete_end_to_end_workflow(client_and_db):
    client, TestSession, pdf_dir = client_and_db

    # ── Stage 1: Frontend serving & health check ───────────────
    home = client.get("/")
    assert home.status_code == 200
    assert "Smart Timetable" in home.text

    health = client.get("/api/health")
    assert health.status_code == 200
    assert health.json()["status"] == "ok"
    assert health.json()["timezone"] == "Asia/Kolkata"
    assert health.json()["whatsapp_test_mode"] is True

    # ── Auth: Register, login, profile ─────────────────────────
    reg = client.post(
        "/api/auth/register",
        json={
            "name": "Ananya Iyer",
            "email": "ananya@college.edu",
            "password": "StrongPassword1",
            "phone_number": "+919876543210",
        },
    )
    assert reg.status_code == 201, reg.text
    token = reg.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    # Reject bad password
    bad_login = client.post("/api/auth/login", json={"email": "ananya@college.edu", "password": "wrong"})
    assert bad_login.status_code == 401

    login = client.post("/api/auth/login", json={"email": "ananya@college.edu", "password": "StrongPassword1"})
    assert login.status_code == 200

    # ── Stage 2 & 3: Upload PDF & extract/parse grid layout ────
    bad_upload = client.post(
        "/api/upload/extract",
        headers=headers,
        files={"file": ("not_a_pdf.txt", b"hello world", "text/plain")},
    )
    assert bad_upload.status_code == 400

    grid_pdf = generate_grid_timetable(pdf_dir / "grid.pdf")
    with grid_pdf.open("rb") as f:
        ext = client.post(
            "/api/upload/extract",
            headers=headers,
            files={"file": ("semester4_grid.pdf", f, "application/pdf")},
        )
    assert ext.status_code == 200, ext.text
    ext_data = ext.json()
    assert ext_data["layout_detected"] in {"grid_days_rows", "grid_days_columns"}
    assert "Monday" in ext_data["detected_days"]
    assert "Wednesday" in ext_data["detected_days"]
    assert "Saturday" in ext_data["detected_days"]
    wed_real = [c for c in ext_data["classes"] if c["day"] == "Wednesday" and not c["is_free"]]
    assert len(wed_real) >= 4
    subjects_str = " ".join(c["subject"] for c in wed_real)
    assert "Mathematics" in subjects_str
    assert "Data Structures" in subjects_str

    # ── Stage 4: Save verified timetable into SQLite (v1) ──────
    valid_classes = [
        {
            "day": c["day"],
            "subject": c["subject"],
            "subject_code": c["subject_code"],
            "start_time": c["start_time"],
            "end_time": c["end_time"],
            "classroom": c["classroom"],
            "faculty": c["faculty"],
            "class_type": c["class_type"],
            "is_free": c["is_free"],
        }
        for c in ext_data["classes"]
        if c["start_time"] and c["end_time"] and c["end_time"] > c["start_time"]
    ]
    save_v1 = client.post(
        "/api/upload/confirm",
        headers=headers,
        json={"draft_token": ext_data["draft_token"], "classes": valid_classes, "notes": "Initial upload"},
    )
    assert save_v1.status_code == 201, save_v1.text
    v1_id = save_v1.json()["id"]
    assert save_v1.json()["version"] == 1

    # Upload second layout (tabular list) -> creates v2
    list_pdf = generate_list_timetable(pdf_dir / "list.pdf")
    with list_pdf.open("rb") as f:
        ext2 = client.post(
            "/api/upload/extract",
            headers=headers,
            files={"file": ("tabular_v2.pdf", f, "application/pdf")},
        )
    assert ext2.status_code == 200
    assert ext2.json()["layout_detected"] == "tabular_list"
    save_v2 = client.post(
        "/api/upload/confirm",
        headers=headers,
        json={
            "draft_token": ext2.json()["draft_token"],
            "classes": [
                {
                    "day": c["day"],
                    "subject": c["subject"],
                    "subject_code": c["subject_code"],
                    "start_time": c["start_time"],
                    "end_time": c["end_time"],
                    "classroom": c["classroom"],
                    "faculty": c["faculty"],
                    "class_type": c["class_type"],
                    "is_free": c["is_free"],
                }
                for c in ext2.json()["classes"]
            ],
            "replace_existing": True,
        },
    )
    assert save_v2.status_code == 201
    assert save_v2.json()["version"] == 2

    # Verify version list & restore v1
    versions = client.get("/api/timetable/versions", headers=headers).json()
    assert len(versions) == 2
    restore = client.post(f"/api/timetable/versions/{v1_id}/activate", headers=headers)
    assert restore.status_code == 200
    assert restore.json()["is_active"] is True

    # Dashboard & Weekly timetable check
    dash = client.get("/api/timetable/dashboard", headers=headers)
    assert dash.status_code == 200
    dash_json = dash.json()
    assert dash_json["stats"]["timetable_version"] == 1
    assert dash_json["stats"]["total_subjects"] >= 4
    assert "Monday" in dash_json["weekly"]

    # Manual class edit + holiday + special working day + override
    added = client.post(
        "/api/timetable/classes",
        headers=headers,
        json={
            "day": "Wednesday",
            "subject": "AI Ethics",
            "subject_code": "HU210",
            "start_time": "16:45",
            "end_time": "17:30",
            "classroom": "Seminar Hall",
            "faculty": "Dr. Bose",
            "class_type": "lecture",
            "is_free": False,
        },
    )
    assert added.status_code == 201
    cls_id = added.json()["id"]
    upd = client.patch(f"/api/timetable/classes/{cls_id}", headers=headers, json={"classroom": "Room 404"})
    assert upd.status_code == 200
    assert upd.json()["classroom"] == "Room 404"

    # Holiday handling on a specific date
    hol = client.post("/api/timetable/holidays", headers=headers, json={"date": "2026-12-25", "title": "Christmas"})
    assert hol.status_code == 201
    hol_sched = client.get("/api/timetable/date?date=2026-12-25", headers=headers).json()
    assert hol_sched["is_holiday"] is True
    assert hol_sched["total_classes"] == 0
    hol_msg = format_daily_schedule_message(hol_sched)
    assert "no scheduled classes today" in hol_msg.lower()

    # Special working day: Sunday 2026-12-27 following Wednesday schedule
    sp = client.post(
        "/api/timetable/special-days",
        headers=headers,
        json={"date": "2026-12-27", "follow_day": "Wednesday", "note": "Make-up Wednesday"},
    )
    assert sp.status_code == 201
    sp_sched = client.get("/api/timetable/date?date=2026-12-27", headers=headers).json()
    assert sp_sched["effective_day"] == "Wednesday"
    assert sp_sched["total_classes"] >= 4

    # ── Stage 5 & 7: Notification settings, consent guard & credential masking ─
    # Enabling without consent must fail
    no_consent = client.patch("/api/settings/notifications", headers=headers, json={"whatsapp_enabled": True})
    assert no_consent.status_code == 400

    saved_cfg = client.patch(
        "/api/settings/notifications",
        headers=headers,
        json={
            "whatsapp_consent": True,
            "whatsapp_enabled": True,
            "notification_time": "07:00",
            "first_class_reminder_enabled": True,
            "tomorrow_preview_enabled": True,
        },
    )
    assert saved_cfg.status_code == 200
    assert saved_cfg.json()["whatsapp_enabled"] is True

    # Secure credential update never exposes raw secret
    creds = client.put(
        "/api/settings/whatsapp-credentials",
        headers=headers,
        json={
            "whatsapp_phone_number_id": "123456789012345",
            "whatsapp_access_token": "EAAGsuperSecretTokenValue999",
        },
    )
    assert creds.status_code == 200
    assert "EAAGsuperSecretTokenValue999" not in creds.text
    assert creds.json()["has_custom_credentials"] is True
    assert creds.json()["whatsapp_phone_number_id_masked"].endswith("2345")

    # Preview message
    preview = client.get("/api/notifications/preview", headers=headers)
    assert preview.status_code == 200
    assert "Good Morning" in preview.json()["message"]

    # Send test message (simulated in test mode)
    test_msg = client.post("/api/notifications/test", headers=headers, json={"send_today_schedule": True})
    assert test_msg.status_code == 200
    assert test_msg.json()["status"] == "simulated"

    # Send daily now + verify duplicate prevention
    daily1 = client.post("/api/notifications/send-daily-now", headers=headers)
    assert daily1.status_code == 200
    assert daily1.json()["status"] == "simulated"

    daily2 = client.post("/api/notifications/send-daily-now", headers=headers)
    assert daily2.status_code == 200
    assert daily2.json()["status"] == "skipped"

    # History recorded
    history = client.get("/api/notifications/history", headers=headers).json()
    assert len(history) >= 2
    assert any(h["notification_type"] == "daily" and h["status"] == "simulated" for h in history)

    # ── Stage 6: Scheduler tick runs safely without duplicates ─
    with TestSession() as db:
        tick = run_scheduler_tick(db)
        assert isinstance(tick, dict)
        assert tick["errors"] == 0

    # ── Webhook verification & HMAC signature check ────────────
    wh_get = client.get(
        "/api/notifications/webhook",
        params={"hub.mode": "subscribe", "hub.verify_token": "test-verify-token-123", "hub.challenge": "CHALLENGE_OK"},
    )
    assert wh_get.status_code == 200
    assert wh_get.text == "CHALLENGE_OK"

    wh_bad = client.get(
        "/api/notifications/webhook",
        params={"hub.mode": "subscribe", "hub.verify_token": "wrong", "hub.challenge": "CHALLENGE_OK"},
    )
    assert wh_bad.status_code == 403

    body = json.dumps({"entry": []}).encode("utf-8")
    sig = "sha256=" + hmac.new(b"test-app-secret-456", body, hashlib.sha256).hexdigest()
    wh_post = client.post("/api/notifications/webhook", content=body, headers={"X-Hub-Signature-256": sig})
    assert wh_post.status_code == 200

    wh_post_bad = client.post("/api/notifications/webhook", content=body, headers={"X-Hub-Signature-256": "sha256=bad"})
    assert wh_post_bad.status_code == 403

    # Verify today_iso works
    assert len(today_iso("Asia/Kolkata")) == 10

    # ── Stage 9: SMS, Both mode, SMS fallback, OTP verification & Android ack ──
    # Update delivery mode to 'both' and enable SMS
    both_cfg = client.patch(
        "/api/settings/notifications",
        headers=headers,
        json={
            "sms_enabled": True,
            "sms_fallback_enabled": True,
            "android_notifications_enabled": True,
            "delivery_mode": "both",
        },
    )
    assert both_cfg.status_code == 200
    assert both_cfg.json()["sms_enabled"] is True
    assert both_cfg.json()["delivery_mode"] == "both"

    # Send test on both WhatsApp & SMS
    both_test = client.post("/api/notifications/test", headers=headers, json={"channel": "both"})
    assert both_test.status_code == 200
    assert both_test.json()["whatsapp_status"] == "simulated"
    assert both_test.json()["sms_status"] == "simulated"

    # Verify SMS fallback automatically triggers when WhatsApp fails in live mode
    from backend.database import SessionLocal as _Unused  # noqa: F401
    from backend.models import NotificationSettings as NSModel, User as UserModel
    from backend.services.delivery_service import dispatch_schedule_notification

    os.environ["WHATSAPP_TEST_MODE"] = "false"
    get_settings.cache_clear()
    try:
        with TestSession() as db:
            u = db.query(UserModel).filter_by(email="ananya@college.edu").one()
            cfg = db.query(NSModel).filter_by(user_id=u.id).one()
            cfg.delivery_mode = "whatsapp_only"
            cfg.whatsapp_phone_number_id = ""
            cfg.whatsapp_access_token_encrypted = ""
            cfg.sms_fallback_enabled = True
            db.commit()
            disp = dispatch_schedule_notification(
                db,
                u,
                cfg,
                whatsapp_message="Daily test WA",
                sms_message="Daily test SMS fallback",
                notification_type="daily",
                target_date="2029-05-15",
                dedupe_prefix="daily:2029-05-15",
            )
            assert disp.whatsapp_status == "failed"
            assert disp.fallback_triggered is True
            assert disp.sms_status == "simulated"
    finally:
        os.environ["WHATSAPP_TEST_MODE"] = "true"
        get_settings.cache_clear()

    # OTP phone verification flow (test mode returns dev_otp)
    otp_send = client.post("/api/settings/phone/send-otp", headers=headers)
    assert otp_send.status_code == 200
    dev_otp = otp_send.json()["dev_otp"]
    assert len(dev_otp) == 6
    otp_verify = client.post("/api/settings/phone/verify-otp", headers=headers, json={"code": dev_otp})
    assert otp_verify.status_code == 200
    assert otp_verify.json()["phone_verified"] is True

    # Android local notification ack + channel filter
    ack = client.post(
        "/api/notifications/android-ack",
        headers=headers,
        json={"notification_type": "daily", "target_date": "2026-12-23", "message": "Local alarm fired", "status": "sent"},
    )
    assert ack.status_code == 201
    sms_hist = client.get("/api/notifications/history?channel=sms", headers=headers).json()
    assert len(sms_hist) >= 2
    android_hist = client.get("/api/notifications/history?channel=android", headers=headers).json()
    assert len(android_hist) >= 1

    # Render postgres:// URL normalization & cron-tick endpoint auth
    from backend.config import Settings
    assert Settings(database_url="postgres://u:p@host/db").resolved_database_url() == "postgresql+psycopg2://u:p@host/db"
    assert Settings(database_url="postgresql://u:p@host/db").resolved_database_url() == "postgresql+psycopg2://u:p@host/db"

    os.environ["CRON_SECRET"] = "cron-secret-xyz"
    get_settings.cache_clear()
    try:
        assert client.post("/api/notifications/cron-tick").status_code == 403
        ok_cron = client.post("/api/notifications/cron-tick", headers={"X-Cron-Secret": "cron-secret-xyz"})
        assert ok_cron.status_code == 200
        assert ok_cron.json()["status"] == "ok"
    finally:
        os.environ.pop("CRON_SECRET", None)
        get_settings.cache_clear()

    # ── Stage 10: Super Admin role enforcement & auto-promotion ──
    assert client.get("/api/admin/overview", headers=headers).status_code == 403
    assert client.get("/api/admin/users", headers=headers).status_code == 403

    admin_reg = client.post(
        "/api/auth/register",
        json={
            "name": "Pranav M V",
            "email": "pranavmvelu9659@gmail.com",
            "password": "AdminPassword123",
            "phone_number": "+919876543211",
        },
    )
    assert admin_reg.status_code == 201
    assert admin_reg.json()["user"]["is_super_admin"] is True
    admin_headers = {"Authorization": f"Bearer {admin_reg.json()['access_token']}"}
    admin_id = admin_reg.json()["user"]["id"]

    ov = client.get("/api/admin/overview", headers=admin_headers)
    assert ov.status_code == 200
    assert ov.json()["stats"]["total_users"] == 2
    assert ov.json()["stats"]["super_admins"] == 1

    users = client.get("/api/admin/users", headers=admin_headers).json()
    assert len(users) == 2

    # Cannot demote or delete self
    assert client.patch(f"/api/admin/users/{admin_id}/role", headers=admin_headers, json={"is_super_admin": False}).status_code == 400
    assert client.delete(f"/api/admin/users/{admin_id}", headers=admin_headers).status_code == 400

    # Can view all timetables, notifications, and run scheduler tick
    assert client.get("/api/admin/timetables", headers=admin_headers).status_code == 200
    assert client.get("/api/admin/notifications", headers=admin_headers).status_code == 200
    tick_res = client.post("/api/admin/run-scheduler-now", headers=admin_headers)
    assert tick_res.status_code == 200
    assert tick_res.json()["status"] == "ok"

    # ── Stage 11: Excel (.xlsx with merged cells) & CSV extraction ──
    import io
    import openpyxl

    wb = openpyxl.Workbook()
    ws = wb.active
    ws.title = "Timetable"
    ws.append(["Day", "09:00 AM - 10:00 AM", "10:00 AM - 11:00 AM", "11:00 AM - 12:00 PM", "12:00 PM - 01:00 PM"])
    ws.append(["Monday", "Mathematics\nMAT101\nRoom 201\nDr. Rao", "Data Structures Lab\nCS202L\nLab 1", "", "LUNCH BREAK"])
    ws.merge_cells("C2:D2")  # Merged 2-hour lab!
    ws.append(["Tuesday", "Python\nCS203\nLab 2", "Operating Systems\nCS206\nLH-1", "FREE", "LUNCH BREAK"])
    xlsx_buf = io.BytesIO()
    wb.save(xlsx_buf)
    xlsx_bytes = xlsx_buf.getvalue()

    xlsx_res = client.post(
        "/api/upload/extract",
        headers=headers,
        files={"file": ("college_schedule.xlsx", xlsx_bytes, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")},
    )
    assert xlsx_res.status_code == 200, xlsx_res.text
    x_data = xlsx_res.json()
    assert x_data["extraction_method"] == "excel_xlsx"
    mon_lab = [c for c in x_data["classes"] if c["day"] == "Monday" and "Data Structures" in c["subject"]]
    assert len(mon_lab) == 1
    assert mon_lab[0]["start_time"] == "10:00"
    assert mon_lab[0]["end_time"] == "12:00"  # Merged 2-hour span properly merged!

    csv_bytes = (
        "Day,Time,Code,Subject,Room,Faculty\n"
        "Wednesday,09:00 AM - 10:30 AM,CS301,Algorithms,Room 101,Dr. Kapoor\n"
        "Thursday,11:00 AM - 12:30 PM,CS302,DBMS,LH-2,Prof. Verma\n"
    ).encode("utf-8")
    csv_res = client.post(
        "/api/upload/extract",
        headers=headers,
        files={"file": ("schedule.csv", csv_bytes, "text/csv")},
    )
    assert csv_res.status_code == 200, csv_res.text
    assert csv_res.json()["extraction_method"] == "csv"
    assert len(csv_res.json()["classes"]) == 2

    # ── Stage 12: Forgot Password OTP reset & Super Admin reset-password ──
    fp_req = client.post("/api/auth/forgot-password/request", json={"email": "ananya@college.edu"})
    assert fp_req.status_code == 200
    reset_otp = fp_req.json()["dev_otp"]
    assert len(reset_otp) == 6

    # Reject wrong OTP
    fp_bad = client.post(
        "/api/auth/forgot-password/reset",
        json={"email": "ananya@college.edu", "code": "000000", "new_password": "NewPassword99"},
    )
    assert fp_bad.status_code == 400

    # Valid OTP resets password & new login succeeds
    fp_ok = client.post(
        "/api/auth/forgot-password/reset",
        json={"email": "ananya@college.edu", "code": reset_otp, "new_password": "NewPassword99"},
    )
    assert fp_ok.status_code == 200
    assert client.post("/api/auth/login", json={"email": "ananya@college.edu", "password": "NewPassword99"}).status_code == 200

    # Super Admin can reset student password directly
    student_id = next(u["id"] for u in users if u["email"] == "ananya@college.edu")
    adm_pw = client.patch(
        f"/api/admin/users/{student_id}/reset-password",
        headers=admin_headers,
        json={"new_password": "AdminResetPass1"},
    )
    assert adm_pw.status_code == 200
    assert client.post("/api/auth/login", json={"email": "ananya@college.edu", "password": "AdminResetPass1"}).status_code == 200

    # ── Stage 13: Global Stop/Resume Service & Per-Email Pause ──
    assert client.post("/api/admin/service-control", headers=headers, json={"paused": True}).status_code == 403
    assert client.post("/api/admin/users/service-by-email", headers=headers, json={"email": "ananya@college.edu", "paused": True}).status_code == 403

    # Stop global service
    g_stop = client.post("/api/admin/service-control", headers=admin_headers, json={"paused": True})
    assert g_stop.status_code == 200
    assert g_stop.json()["global_service_paused"] is True
    assert client.get("/api/health").json()["global_service_paused"] is True
    assert client.get("/api/auth/me", headers=headers).json()["global_service_paused"] is True

    # Global pause blocks scheduler tick AND manual test / send-daily-now
    with TestSession() as db:
        paused_tick = run_scheduler_tick(db)
        assert paused_tick.get("global_service_paused") is True
    assert client.post("/api/notifications/test", headers=headers, json={"channel": "whatsapp"}).json()["status"] == "skipped"
    assert client.post("/api/notifications/send-daily-now", headers=headers).json()["status"] == "skipped"

    # Resume global service
    g_resume = client.post("/api/admin/service-control", headers=admin_headers, json={"paused": False})
    assert g_resume.status_code == 200
    assert g_resume.json()["global_service_paused"] is False
    assert client.get("/api/auth/me", headers=headers).json()["global_service_paused"] is False

    # Stop and resume service for a particular email (case-insensitive + trimmed!)
    e_stop = client.post(
        "/api/admin/users/service-by-email",
        headers=admin_headers,
        json={"email": "  ANANYA@COLLEGE.EDU  ", "paused": True},
    )
    assert e_stop.status_code == 200
    assert e_stop.json()["service_paused"] is True
    # Existing session is immediately forced out with 403 + X-Service-Paused header
    me_paused = client.get("/api/auth/me", headers=headers)
    assert me_paused.status_code == 403
    assert me_paused.headers.get("x-service-paused") == "true"
    assert "stopped by the Super Admin" in me_paused.json()["detail"]
    # Login attempt while stopped is blocked with clear 403 indication
    login_paused = client.post("/api/auth/login", json={"email": "ananya@college.edu", "password": "AdminResetPass1"})
    assert login_paused.status_code == 403
    assert login_paused.headers.get("x-service-paused") == "true"
    # Super Admin cannot accidentally lock out their own account
    assert client.post(
        "/api/admin/users/service-by-email",
        headers=admin_headers,
        json={"email": "pranavmvelu9659@gmail.com", "paused": True},
    ).status_code == 400
    # Scheduler/send blocked while stopped (verified directly via dispatch)
    with TestSession() as db:
        from backend.models import NotificationSettings as NSModel2, User as UserModel2
        from backend.services.delivery_service import dispatch_schedule_notification as disp_fn
        u2 = db.query(UserModel2).filter_by(email="ananya@college.edu").one()
        cfg2 = db.query(NSModel2).filter_by(user_id=u2.id).one()
        blocked = disp_fn(db, u2, cfg2, whatsapp_message="x", sms_message="y", bypass_enabled_check=True)
        assert blocked.whatsapp_status == "skipped"

    e_resume = client.patch(
        f"/api/admin/users/{student_id}/service",
        headers=admin_headers,
        json={"paused": False},
    )
    assert e_resume.status_code == 200
    assert e_resume.json()["service_paused"] is False
    # After resume, login and /me succeed normally again!
    assert client.get("/api/auth/me", headers=headers).status_code == 200

    # ── Stage 14: Super Admin applies same timetable to specific email ──
    assert client.post(
        "/api/admin/users/apply-timetable-by-email",
        headers=headers,
        json={"email": "ananya@college.edu"},
    ).status_code == 403

    # Upload an active timetable as Super Admin
    admin_csv = (
        "Day,Time,Code,Subject,Room,Faculty\n"
        "Monday,09:00 AM - 10:00 AM,GVN101,AI Fundamentals,ME301,Dr. GVN\n"
        "Tuesday,11:00 AM - 12:00 PM,GVN102,Cloud Systems,COMPUTER LAB 2,Prof. Kavya\n"
    ).encode("utf-8")
    adm_ex = client.post(
        "/api/upload/extract",
        headers=admin_headers,
        files={"file": ("gvn_master.csv", admin_csv, "text/csv")},
    )
    assert adm_ex.status_code == 200
    adm_confirm = client.post(
        "/api/upload/confirm",
        headers=admin_headers,
        json={
            "draft_token": adm_ex.json()["draft_token"],
            "classes": adm_ex.json()["classes"],
            "replace_existing": True,
        },
    )
    assert adm_confirm.status_code == 201

    # Apply Super Admin's timetable directly to student's email
    apply_res = client.post(
        "/api/admin/users/apply-timetable-by-email",
        headers=admin_headers,
        json={"email": "ananya@college.edu"},
    )
    assert apply_res.status_code == 200, apply_res.text
    assert apply_res.json()["status"] == "applied"
    assert apply_res.json()["class_count"] == 2
    assert apply_res.json()["filename"] == "gvn_master.csv"

    # Student's dashboard immediately reflects the cloned timetable
    student_dash = client.get("/api/timetable/dashboard", headers=headers).json()
    mon_subjs = [c["subject"] for c in student_dash["weekly"].get("Monday", [])]
    assert "AI Fundamentals" in mon_subjs

    # Unknown email returns 404
    missing_apply = client.post(
        "/api/admin/users/apply-timetable-by-email",
        headers=admin_headers,
        json={"email": "nobody@college.edu"},
    )
    assert missing_apply.status_code == 404

    # ── Stage 15: Monthly Timetable Calendar API & Date Lookup ──
    month_res = client.get("/api/timetable/month?year=2026&month=12", headers=headers)
    assert month_res.status_code == 200, month_res.text
    m_data = month_res.json()
    assert m_data["month"] == 12
    assert m_data["days_in_month"] == 31
    assert len(m_data["days"]) == 31
    # Check Monday 2026-12-07 has the cloned AI Fundamentals class
    dec7 = next(d for d in m_data["days"] if d["date"] == "2026-12-07")
    assert dec7["day_name"] == "Monday"
    assert dec7["total_classes"] >= 1
    date_res = client.get("/api/timetable/date?date=2026-12-07", headers=headers)
    assert date_res.status_code == 200
    assert any(c["subject"] == "AI Fundamentals" for c in date_res.json()["classes"])

    # ── Stage 16: Strict 3-tier RBAC — Admin = Share Timetable ONLY; Super Admin = ALL access ──
    # Create a third student to receive Admin's shared timetable
    s2_reg = client.post(
        "/api/auth/register",
        json={"name": "Kiran S", "email": "kiran@college.edu", "password": "Password123", "phone_number": "+919876543299"},
    )
    assert s2_reg.status_code == 201
    s2_id = s2_reg.json()["user"]["id"]

    # Super Admin promotes Ananya to Admin (share-only, NEVER super_admin!)
    promote = client.patch(
        f"/api/admin/users/{student_id}/role",
        headers=admin_headers,
        json={"is_admin": True},
    )
    assert promote.status_code == 200
    assert promote.json()["is_admin"] is True
    assert promote.json()["is_super_admin"] is False

    # Admin CAN access share-users & share their own timetable to Kiran
    share_list = client.get("/api/admin/share-users", headers=headers)
    assert share_list.status_code == 200
    assert any(u["email"] == "kiran@college.edu" for u in share_list.json())
    assert all(u["email"] != "pranavmvelu9659@gmail.com" for u in share_list.json())

    share_ok = client.post(
        f"/api/admin/users/{s2_id}/apply-timetable",
        headers=headers,
        json={},
    )
    assert share_ok.status_code == 200
    assert share_ok.json()["status"] == "applied"

    # Admin CANNOT overwrite Super Admin's timetable
    assert client.post(
        "/api/admin/users/apply-timetable-by-email",
        headers=headers,
        json={"email": "pranavmvelu9659@gmail.com"},
    ).status_code == 403

    # Admin CANNOT access ANY Super Admin endpoint (all 403!)
    assert client.get("/api/admin/overview", headers=headers).status_code == 403
    assert client.get("/api/admin/users", headers=headers).status_code == 403
    assert client.post("/api/admin/service-control", headers=headers, json={"paused": True}).status_code == 403
    assert client.patch(f"/api/admin/users/{s2_id}/service", headers=headers, json={"paused": True}).status_code == 403
    assert client.post("/api/admin/users/service-by-email", headers=headers, json={"email": "kiran@college.edu", "paused": True}).status_code == 403
    assert client.patch(f"/api/admin/users/{s2_id}/reset-password", headers=headers, json={"new_password": "HackPass1"}).status_code == 403
    assert client.patch(f"/api/admin/users/{s2_id}/role", headers=headers, json={"is_admin": True}).status_code == 403
    assert client.delete(f"/api/admin/users/{s2_id}", headers=headers).status_code == 403
    assert client.get("/api/admin/timetables", headers=headers).status_code == 403
    assert client.get("/api/admin/notifications", headers=headers).status_code == 403
    assert client.post("/api/admin/run-scheduler-now", headers=headers).status_code == 403

    # ── Stage 17: Custom Reminders (Extra Class — Specific Date, Daily, Weekly) ──
    # Specific date without date must fail validation
    assert client.post(
        "/api/reminders",
        headers=headers,
        json={"title": "Extra DBMS Class", "repeat_mode": "once", "reminder_time": "16:30"},
    ).status_code == 422

    # Weekly without weekdays must fail validation
    assert client.post(
        "/api/reminders",
        headers=headers,
        json={"title": "Weekly Quiz", "repeat_mode": "weekly", "reminder_time": "10:00"},
    ).status_code == 422

    # Create one-time Extra Class reminder
    r_once = client.post(
        "/api/reminders",
        headers=headers,
        json={
            "title": "Extra DBMS Class",
            "category": "extra_class",
            "note": "ME301 · Prof. Rao",
            "repeat_mode": "once",
            "reminder_date": "2026-12-31",
            "reminder_time": "16:30",
            "lead_minutes": 15,
        },
    )
    assert r_once.status_code == 201, r_once.text
    rem_id = r_once.json()["id"]

    # Create Daily reminder
    r_daily = client.post(
        "/api/reminders",
        headers=headers,
        json={
            "title": "Morning Revision",
            "category": "general",
            "repeat_mode": "daily",
            "reminder_time": "06:30",
            "lead_minutes": 0,
        },
    )
    assert r_daily.status_code == 201

    # Create Weekly reminder
    r_weekly = client.post(
        "/api/reminders",
        headers=headers,
        json={
            "title": "Lab Viva Prep",
            "category": "exam",
            "repeat_mode": "weekly",
            "weekdays": "Monday,Wednesday",
            "reminder_time": "18:00",
            "lead_minutes": 30,
        },
    )
    assert r_weekly.status_code == 201

    rem_list = client.get("/api/reminders", headers=headers).json()
    assert len(rem_list) == 3

    # Toggle off & delete
    assert client.patch(f"/api/reminders/{rem_id}", headers=headers, json={"is_active": False}).json()["is_active"] is False
    assert client.delete(f"/api/reminders/{rem_id}", headers=headers).status_code == 204
    assert len(client.get("/api/reminders", headers=headers).json()) == 2

    # ── Stage 18: Device Token (FCM) & Super Admin Broadcast Announcements ──
    dt_reg = client.post(
        "/api/notifications/device-token",
        headers=headers,
        json={"token": "fcm_test_token_1234567890_abcdef", "platform": "android"},
    )
    assert dt_reg.status_code == 201
    assert dt_reg.json()["status"] == "registered"

    # Non-super-admin cannot broadcast
    assert client.post(
        "/api/admin/broadcast",
        headers=headers,
        json={"title": "Unauthorized", "message": "Nope"},
    ).status_code == 403

    # Super Admin broadcasts to all users (gracefully skips FCM when service account env unset)
    bc_res = client.post(
        "/api/admin/broadcast",
        headers=admin_headers,
        json={
            "title": "Rain Holiday",
            "message": "College closed tomorrow due to heavy rain.",
            "target_scope": "all",
            "send_push": True,
            "send_whatsapp": True,
            "send_sms": False,
        },
    )
    assert bc_res.status_code == 201, bc_res.text
    assert bc_res.json()["target_users"] >= 2
    assert bc_res.json()["fcm_status"] == "skipped"

    # Targeted broadcast visible ONLY to recipients (+ super admin)
    anns = client.get("/api/notifications/announcements", headers=headers).json()
    rain_ann = next(a for a in anns if a["title"] == "Rain Holiday")

    # Non-super-admin cannot delete announcement globally
    assert client.delete(f"/api/admin/announcements/{rain_ann['id']}", headers=headers).status_code == 403
    # Super Admin deletes announcement globally so it disappears from everyone's home screen
    assert client.delete(f"/api/admin/announcements/{rain_ann['id']}", headers=admin_headers).status_code == 204
    anns_after = client.get("/api/notifications/announcements", headers=headers).json()
    assert all(a["id"] != rain_ann["id"] for a in anns_after)

    assert client.delete(
        "/api/notifications/device-token",
        headers=headers,
        params={"token": "fcm_test_token_1234567890_abcdef"},
    ).status_code == 204

    # ── Stage 19: Mess Menu (Breakfast / Lunch / Dinner — PDF/Excel upload + Super Admin toggle) ──
    # Disabled by default for regular users
    assert client.get("/api/mess-menu?day=Monday&meal_type=lunch", headers=headers).status_code == 403
    assert client.post("/api/mess-menu/toggle", headers=headers, json={"enabled": True}).status_code == 403

    # Upload a separate Excel (.xlsx) mess menu as Super Admin
    mw = openpyxl.Workbook()
    mws = mw.active
    mws.append(["Day", "Breakfast", "Lunch", "Dinner"])
    mws.append(["Monday", "Idli, Sambar, Chutney", "Rice, Dal, Paneer Curry", "Chapati, Veg Kurma"])
    mws.append(["Tuesday", "Pongal, Vada", "Curd Rice, Potato Fry", "Dosa, Coconut Chutney"])
    mbuf = io.BytesIO()
    mw.save(mbuf)
    up_menu = client.post(
        "/api/mess-menu/upload",
        headers=admin_headers,
        files={"file": ("hostel_menu.xlsx", mbuf.getvalue(), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")},
    )
    assert up_menu.status_code == 200, up_menu.text
    assert up_menu.json()["saved_count"] == 6

    # Super Admin enables mess menu for all users
    tog = client.post("/api/mess-menu/toggle", headers=admin_headers, json={"enabled": True})
    assert tog.status_code == 200
    assert tog.json()["enabled"] is True
    assert client.get("/api/auth/me", headers=headers).json()["mess_menu_enabled"] is True

    # Student presses ONLY Lunch button -> receives ONLY Monday Lunch
    lunch_only = client.get("/api/mess-menu?day=Monday&meal_type=lunch", headers=headers)
    assert lunch_only.status_code == 200
    assert len(lunch_only.json()["meals"]) == 1
    assert lunch_only.json()["meals"][0]["meal_type"] == "lunch"
    assert "Paneer Curry" in lunch_only.json()["meals"][0]["items"]

    # Student presses ONLY Dinner button -> receives ONLY Tuesday Dinner
    din_only = client.get("/api/mess-menu?day=Tuesday&meal_type=dinner", headers=headers)
    assert din_only.status_code == 200
    assert len(din_only.json()["meals"]) == 1
    assert "Dosa" in din_only.json()["meals"][0]["items"]

    # ── Stage 20: Super Admin Database Backup & Restore (JSON + MySQL Workbench .sql) ──
    assert client.get("/api/admin/backup/export", headers=headers).status_code == 403
    assert client.get("/api/admin/backup/export-mysql", headers=headers).status_code == 403

    bj = client.get("/api/admin/backup/export", headers=admin_headers)
    assert bj.status_code == 200
    snap = bj.json()
    assert snap["format"] == "smart_time_backup"
    assert len(snap["tables"]["users"]) >= 2
    assert len(snap["tables"]["mess_menu_items"]) == 6

    msql = client.get("/api/admin/backup/export-mysql", headers=admin_headers)
    assert msql.status_code == 200
    assert "CREATE DATABASE IF NOT EXISTS `smart_time`" in msql.text
    assert "INSERT INTO `mess_menu_items`" in msql.text

    # Re-importing the JSON snapshot cleanly merges with zero duplicates/errors
    imp = client.post(
        "/api/admin/backup/import",
        headers=admin_headers,
        files={"file": ("backup.json", bj.content, "application/json")},
    )
    assert imp.status_code == 200, imp.text
    assert imp.json()["status"] == "restored"
