from __future__ import annotations

import re
from datetime import datetime, time, timedelta
from zoneinfo import ZoneInfo

IST = ZoneInfo("Asia/Kolkata")
WEEKDAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
COLLEGE_DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]


def get_tz(tz_name: str | None = None) -> ZoneInfo:
    try:
        return ZoneInfo(tz_name or "Asia/Kolkata")
    except Exception:
        return IST


def now_in_tz(tz_name: str | None = None) -> datetime:
    return datetime.now(get_tz(tz_name))


def today_iso(tz_name: str | None = None) -> str:
    return now_in_tz(tz_name).strftime("%Y-%m-%d")


def weekday_name(dt: datetime) -> str:
    return WEEKDAYS[dt.weekday()]


def parse_hhmm(value: str) -> time | None:
    if not value or not re.match(r"^\d{2}:\d{2}$", value.strip()):
        return None
    hh, mm = map(int, value.strip().split(":"))
    if 0 <= hh <= 23 and 0 <= mm <= 59:
        return time(hh, mm)
    return None


def hhmm_to_minutes(value: str) -> int:
    t = parse_hhmm(value)
    if t is None:
        return -1
    return t.hour * 60 + t.minute


def minutes_to_hhmm(total: int) -> str:
    total = max(0, min(23 * 60 + 59, total))
    return f"{total // 60:02d}:{total % 60:02d}"


def format_time_12h(value: str) -> str:
    """Convert 24h 'HH:MM' to '8:45 AM'."""
    t = parse_hhmm(value)
    if t is None:
        return value or ""
    hour = t.hour % 12 or 12
    suffix = "AM" if t.hour < 12 else "PM"
    return f"{hour}:{t.minute:02d} {suffix}"


def normalize_time_token(token: str, default_pm_before: int = 8) -> str | None:
    """Normalize diverse time strings like '8.45', '8:45 A.M.', '11:40A.M.', '13:40', '1:40pm', '0845' to 'HH:MM'."""
    if not token:
        return None
    s = token.strip().upper()
    # Normalize dotted meridiem forms even with no space after digits ('11:40A.M.' -> '11:40AM')
    s = re.sub(r"(?<=[\d\s])A\.?\s*M\.?(?=$|\s)", " AM", s)
    s = re.sub(r"(?<=[\d\s])P\.?\s*M\.?(?=$|\s)", " PM", s)
    s = s.replace(".", ":").replace(";", ":")
    s = re.sub(r"\s+", " ", s).strip()

    # Compact 3 or 4 digit forms like '900' or '1345'
    compact = re.match(r"^(\d{3,4})\s*(AM|PM|HRS?)?$", s)
    if compact and ":" not in s:
        digits, meridiem = compact.group(1), compact.group(2)
        if len(digits) == 3:
            hh, mm = int(digits[0]), int(digits[1:])
        else:
            hh, mm = int(digits[:2]), int(digits[2:])
        if meridiem == "PM" and hh < 12:
            hh += 12
        elif meridiem == "AM" and hh == 12:
            hh = 0
        if 0 <= hh <= 23 and 0 <= mm <= 59:
            return f"{hh:02d}:{mm:02d}"
        return None

    m = re.match(r"^(\d{1,2})\s*:\s*(\d{2})\s*(AM|PM|HRS?)?$", s)
    if not m:
        m_hr = re.match(r"^(\d{1,2})\s*(AM|PM)$", s)
        if not m_hr:
            return None
        hh, mm, meridiem = int(m_hr.group(1)), 0, m_hr.group(2)
    else:
        hh, mm, meridiem = int(m.group(1)), int(m.group(2)), m.group(3)

    if meridiem == "PM" and hh < 12:
        hh += 12
    elif meridiem == "AM" and hh == 12:
        hh = 0
    elif meridiem is None:
        # Academic timetable heuristic: 1:00–7:59 without AM/PM are usually afternoon classes
        if 1 <= hh < default_pm_before:
            hh += 12

    if 0 <= hh <= 23 and 0 <= mm <= 59:
        return f"{hh:02d}:{mm:02d}"
    return None


TIME_RANGE_PATTERN = re.compile(
    r"(\d{1,2}[:.;]\d{2}\s*(?:[AaPp]\.?[Mm]\.?)?|\d{1,2}\s*(?:[AaPp]\.?[Mm]\.?))\s*"
    r"(?:–|—|-|to|TO)\s*"
    r"(\d{1,2}[:.;]\d{2}\s*(?:[AaPp]\.?[Mm]\.?)?|\d{1,2}\s*(?:[AaPp]\.?[Mm]\.?))"
)


def parse_date_token(text: str) -> str | None:
    """Parse common timetable date cells ('2026-12-14', '12/14/2026', '14/12/2026', '14.12.2026') to YYYY-MM-DD."""
    if not text:
        return None
    s = text.strip()
    # ISO YYYY-MM-DD (optionally with trailing time)
    m_iso = re.match(r"^(\d{4})-(\d{1,2})-(\d{1,2})(?:\s|$|T)", s)
    if m_iso:
        y, mo, d = int(m_iso.group(1)), int(m_iso.group(2)), int(m_iso.group(3))
        try:
            return datetime(y, mo, d).strftime("%Y-%m-%d")
        except ValueError:
            return None
    # Slash / dot / dash formats: MM/DD/YYYY or DD/MM/YYYY
    m_num = re.match(r"^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})$", s)
    if m_num:
        a, b, y = int(m_num.group(1)), int(m_num.group(2)), int(m_num.group(3))
        # Disambiguate unambiguously when > 12; prefer M/D/Y for slash (Excel default) and D/M/Y for dot/dash
        sep = "/" if "/" in s else "."
        if a > 12 and b <= 12:
            d, mo = a, b
        elif b > 12 and a <= 12:
            mo, d = a, b
        elif sep == "/":
            mo, d = a, b
        else:
            d, mo = a, b
        try:
            return datetime(y, mo, d).strftime("%Y-%m-%d")
        except ValueError:
            return None
    return None


def extract_time_range(text: str) -> tuple[str, str] | None:
    if not text:
        return None
    m = TIME_RANGE_PATTERN.search(text)
    if not m:
        return None
    raw_start, raw_end = m.group(1).strip(), m.group(2).strip()
    start = normalize_time_token(raw_start)
    end = normalize_time_token(raw_end)
    if not start or not end:
        return None

    # Handle case like '11:30 - 12:30 PM' or '12:00 - 1:00'
    sh, sm = map(int, start.split(":"))
    eh, em = map(int, end.split(":"))
    if (eh * 60 + em) <= (sh * 60 + sm) and eh < 12:
        eh += 12
        if eh <= 23:
            end = f"{eh:02d}:{em:02d}"
    # If start says no AM/PM and end is AM <=12, e.g. '10:40 - 11:30 AM'
    if (eh * 60 + em) <= (sh * 60 + sm):
        return None
    return start, end


def compute_free_periods(classes: list[dict]) -> list[dict]:
    """Identify free periods and gaps >= 15 min between scheduled non-free classes."""
    active = sorted(
        [c for c in classes if not c.get("is_free") and c.get("class_type") != "break"],
        key=lambda c: hhmm_to_minutes(c.get("start_time", "")),
    )
    free_slots: list[dict] = []

    # Explicitly marked free periods
    for c in classes:
        if c.get("is_free") or c.get("class_type") == "break":
            free_slots.append({
                "start_time": c["start_time"],
                "end_time": c["end_time"],
                "label": c.get("subject") or "Free Period",
                "duration_minutes": max(0, hhmm_to_minutes(c["end_time"]) - hhmm_to_minutes(c["start_time"])),
                "source": "explicit",
            })

    # Gaps between consecutive classes
    for prev, curr in zip(active, active[1:]):
        prev_end = hhmm_to_minutes(prev["end_time"])
        curr_start = hhmm_to_minutes(curr["start_time"])
        gap = curr_start - prev_end
        if gap >= 15:
            # Avoid duplicating if already explicitly recorded
            already = any(
                abs(hhmm_to_minutes(f["start_time"]) - prev_end) <= 2
                and abs(hhmm_to_minutes(f["end_time"]) - curr_start) <= 2
                for f in free_slots
            )
            if not already:
                label = "Lunch / Break" if (prev_end >= 12 * 60 and gap >= 35) else "Break / Free Slot"
                free_slots.append({
                    "start_time": prev["end_time"],
                    "end_time": curr["start_time"],
                    "label": label,
                    "duration_minutes": gap,
                    "source": "gap",
                })

    free_slots.sort(key=lambda s: hhmm_to_minutes(s["start_time"]))
    return free_slots


def next_date_iso(date_str: str, days: int = 1) -> str:
    dt = datetime.strptime(date_str, "%Y-%m-%d") + timedelta(days=days)
    return dt.strftime("%Y-%m-%d")
