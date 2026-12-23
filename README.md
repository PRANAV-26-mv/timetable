# Smart Timetable AI — Automated Daily Schedule Messenger (Web + Android APK)

Upload your college timetable PDF once, verify the extracted classes, and automatically receive your daily schedule via:
1. **Android Local Notifications** (exact `AlarmManager` alarms in `Asia/Kolkata`, fires even when app is closed, backgrounded, screen locked, offline, or after device reboot).
2. **Cloud WhatsApp Notifications** (official **Meta WhatsApp Cloud API** triggered by the FastAPI backend scheduler — works even if the APK is closed or phone is switched off).
3. **Cloud SMS Notifications & Fallback** (Twilio REST API or generic HTTP gateway triggered by the cloud backend — supports `whatsapp_only`, `sms_only`, `both`, and automatic SMS fallback if WhatsApp fails).

## Project Structure

```text
backend/                   # FastAPI + SQLAlchemy + SQLite + APScheduler (IST)
  main.py                  # REST API + SPA frontend + scheduler lifespan
  config.py                # Env settings (WhatsApp, SMS, OCR, AI fallback)
  database.py              # SQLite engine + automatic non-destructive migrations
  models.py                # Users, Timetable, Classes, NotificationSettings, NotificationHistory, Holidays, SpecialWorkingDays, ClassOverride, UploadDraft
  services/
    pdf_extractor.py       # pdfplumber + PyMuPDF + OCR fallback
    timetable_parser.py    # Multi-layout timetable extractor + review flags
    schedule_service.py    # IST date resolver (holidays, special days, overrides)
    whatsapp_service.py    # Official Meta WhatsApp Cloud API client + webhooks
    sms_service.py         # Twilio / HTTP SMS gateway + Test Mode
    delivery_service.py    # Unified WhatsApp / SMS / Both + SMS fallback dispatcher
    notification_scheduler.py # Cloud APScheduler (Asia/Kolkata)
frontend/                  # Liquid Glass responsive web dashboard (served at /)
mobile/                    # Production Flutter Android app (AlarmManager + WorkManager)
  android/app/src/main/
    AndroidManifest.xml    # POST_NOTIFICATIONS, SCHEDULE_EXACT_ALARM, USE_EXACT_ALARM, RECEIVE_BOOT_COMPLETED, WAKE_LOCK, REQUEST_IGNORE_BATTERY_OPTIMIZATIONS
    kotlin/.../MainActivity.kt       # Exact alarm & battery optimization MethodChannel
    kotlin/.../TimeChangeReceiver.kt # Timezone/clock change & boot reconciliation marker
  lib/
    main.dart
    data/models/timetable_models.dart
    data/services/         # api_service, local_cache_service, android_system_service, notification_service, background_sync_service
    ui/core/               # Liquid Glass Material 3 theme & reusable widgets
    ui/features/           # auth, home, dashboard (Today), weekly, upload, settings, history
samples/                   # Ready-to-upload sample college timetable PDFs
tests/test_end_to_end.py   # Full backend verification suite (incl. SMS & fallback)
```

## 1. Backend Setup & Run

```powershell
pip install -r backend/requirements.txt
uvicorn backend.main:app --host 0.0.0.0 --port 8000 --reload
```

- Web app: `http://127.0.0.1:8000`
- Swagger API Docs: `http://127.0.0.1:8000/docs`
- Use `--host 0.0.0.0` when connecting a **physical Android phone** on the same Wi-Fi network (e.g., `http://192.168.x.x:8000`). Use `http://10.0.2.2:8000` for the Android Emulator.

### Environment Variables (`backend/.env`)

See `backend/.env.example` for all keys. Both messaging channels default to safe simulation mode:
- `WHATSAPP_TEST_MODE=true` — set to `false` with `WHATSAPP_PHONE_NUMBER_ID` and `WHATSAPP_ACCESS_TOKEN` for live Meta Cloud API delivery.
- `SMS_TEST_MODE=true` — set to `false` with `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER` (or `SMS_PROVIDER=generic_http` + `SMS_WEBHOOK_URL` + `SMS_API_KEY`) for live SMS delivery.

Secrets always remain on the backend and are never hardcoded in the Flutter APK or frontend JS.

## 2. Android APK Installation

Pre-built APKs are generated at:
- Debug APK: `mobile/build/app/outputs/flutter-apk/app-debug.apk`
- Release APK: `mobile/build/app/outputs/flutter-apk/app-release.apk`

Install on a connected Android phone via ADB:
```powershell
adb install -r mobile/build/app/outputs/flutter-apk/app-release.apk
```
*(Or copy the `.apk` file to your phone and open it to install.)*

### Rebuilding APKs Yourself

```powershell
cd mobile
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
flutter build apk --debug
flutter build apk --release
```

## 3. Recommended First-Run Android Setup

1. Open **Smart Timetable AI** and tap the server icon (top right of Sign In) if using a custom LAN IP or deployed HTTPS backend URL.
2. Create an account or sign in.
3. Open **Upload** → pick your college timetable PDF → verify extracted rows → **Confirm & Save**.
4. Open **Settings**:
   - Tap **Enable** next to any pending permission (**Notifications**, **Exact Alarm Scheduling**, **Unrestricted Battery**).
   - Pick your daily notification time (default **7:00 AM IST**).
   - Toggle **Android Local Notifications**, **Cloud WhatsApp**, and/or **Cloud SMS**, choose delivery mode (**WhatsApp** / **SMS** / **Both**), and keep **SMS Fallback** enabled.
   - Enter your phone number with country code (e.g., `+919876543210`) and tap **Verify via OTP**.
   - Tap **Save Settings & Reschedule Alarms**.

## 4. Testing Checklist (All 10 Scenarios)

| # | Scenario | How to Test |
| --- | --- | --- |
| 1 | App open | Tap **Test Android Local Notification** in Settings. |
| 2 | App in background | Set daily time 1–2 min ahead, save, press Home, wait for exact alarm. |
| 3 | App completely closed | Swipe the app away from Recents after saving; exact `AlarmManager` alarm still fires. |
| 4 | Screen locked | Lock screen before the scheduled minute; notification appears with `VISIBILITY_PUBLIC`. |
| 5 | Phone restarted | Reboot phone after scheduling; `ScheduledNotificationBootReceiver` restores exact alarms. |
| 6 | Internet disconnected | Enable Airplane Mode; cached schedule remains visible in **Today/Weekly** and local alarms fire on time. |
| 7 | Phone switched off | Backend `APScheduler` sends WhatsApp/SMS at the configured IST time regardless of phone power state; messages arrive upon reconnect. |
| 8 | Timetable updated | Upload a new PDF or edit/delete a class in **Weekly**; deterministic alarm IDs cancel and reschedule automatically with no duplicates. |
| 9 | Permission denied → granted | Deny notification permission, verify Settings shows amber warning with **Enable**, grant it, return to app — status auto-updates to **OK**. |
| 10 | Cloud WhatsApp/SMS while APK closed | Close/force-stop APK; run `POST /api/notifications/test` (or wait for scheduled IST minute); verify entries in **History** filtered by `WHATSAPP` / `SMS`. |

## 5. Automated Tests

```powershell
# Backend (auth, PDF extraction, SQLite versioning, WhatsApp, SMS, fallback, OTP, webhooks)
python -m pytest -v

# Flutter static analysis
cd mobile
flutter analyze
```

> **Note on `flutter test` on Windows:** If your Windows user profile path contains a space (e.g., `C:\Users\PRANAV M V`), Dart's native-asset compiler hook for transitive desktop packages like `objective_c` may fail to quote the path during host unit tests. Run `flutter test` from a space-free path/junction (e.g. `subst T: "C:\Users\PRANAV M V\project-timetable"`) to run Dart unit tests cleanly on Windows.
