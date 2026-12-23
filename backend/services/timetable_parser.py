from __future__ import annotations

import json
import logging
import re
from dataclasses import dataclass, field

import httpx

from backend.config import get_settings
from backend.services.pdf_extractor import ExtractedPDFContent
from backend.utils.time_utils import (
    COLLEGE_DAYS,
    extract_time_range,
    hhmm_to_minutes,
    normalize_time_token,
    parse_date_token,
)

logger = logging.getLogger(__name__)

DAY_ALIASES: dict[str, str] = {
    "monday": "Monday",
    "mon": "Monday",
    "mond": "Monday",
    "tuesday": "Tuesday",
    "tue": "Tuesday",
    "tues": "Tuesday",
    "wednesday": "Wednesday",
    "wed": "Wednesday",
    "weds": "Wednesday",
    "thursday": "Thursday",
    "thu": "Thursday",
    "thur": "Thursday",
    "thurs": "Thursday",
    "friday": "Friday",
    "fri": "Friday",
    "saturday": "Saturday",
    "sat": "Saturday",
    "sunday": "Sunday",
    "sun": "Sunday",
}

BREAK_KEYWORDS = re.compile(
    r"^(?:lunch|tea|short|coffee|morning|afternoon)?\s*(?:break|recess|lunch|interval|tea|coffee)$",
    re.IGNORECASE,
)
FREE_KEYWORDS = re.compile(
    r"^(?:free(?:\s*(?:period|hour|slot|class))?|no\s*class(?:es)?|nil|none|off|vacant|study\s*hour|library|mentoring|—|–|-|--|n/a|na)$",
    re.IGNORECASE,
)
SUBJECT_CODE_RE = re.compile(r"\b([A-Z]{2,6}[\s\-]?\d{2,4}[A-Z]?|\d{2}[A-Z]{2,4}\d{2,3}[A-Z]?)\b")
ROOM_RE = re.compile(
    r"\b((?:Room|Rm|CR|LH|LT|Hall|Block|Lab|Seminar|Aud|Auditorium|Venue|Class[ \t]*Room)[ \t]*(?:[:\-\.#][ \t]*)?[A-Za-z0-9\-/]*\d[A-Za-z0-9\-/]*|"
    r"COMPUTER[ \t]+LAB[ \t]*\d+(?:[ \t]*/[ \t]*IT[ \t]+LAB[ \t]*\d+)?|"
    r"IT[ \t]+LAB[ \t]*\d+|"
    r"MAIN[ \t]+AUDITORIUM|"
    r"(?:ME|CE|EE|EC|CS|IT|BT|SF|AS|IB|WW|MB)[ \t\-]?\d{3}[A-Z]?)\b",
    re.IGNORECASE,
)
FACULTY_RE = re.compile(
    r"\b((?:Dr|Prof|Mr|Mrs|Ms|Er|Shri|Smt)\.?[ \t]*[A-Z][a-zA-Z\.]+(?:[ \t]+[A-Z][a-zA-Z\.]+){0,3})\b",
    re.IGNORECASE,
)
# Matches college staff-ID lines like:
#   "IT11160 T.ELAVARASI - ME301"
#   "CS11217 MARY SHALINI A - COMPUTER LAB 4 / IT LAB 3"
#   "HU11125 - Dr GAYATHRI G M"
STAFF_ID_LINE_RE = re.compile(
    r"^[A-Z]{2,4}\d{4,6}[ \t]*(?:[-–][ \t]*)?([A-Za-z][A-Za-z.\s]{1,40}?)(?:[ \t]*[-–][ \t]*(.+))?$"
)
STAFF_ID_TOKEN_RE = re.compile(r"^[A-Z]{2,4}\d{4,6}$")
LAB_RE = re.compile(r"\b(?:lab|laboratory|practical|workshop|studio|prac)\b", re.IGNORECASE)
TUTORIAL_RE = re.compile(r"\b(?:tut|tutorial)\b", re.IGNORECASE)


@dataclass
class ParsedTimetable:
    classes: list[dict] = field(default_factory=list)
    layout_detected: str = "unknown"
    ai_used: bool = False
    warnings: list[str] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)
    detected_days: list[str] = field(default_factory=list)


def _match_day(text: str) -> str | None:
    if not text:
        return None
    cleaned = re.sub(r"[^a-zA-Z\s]", " ", text).strip().lower()
    if not cleaned:
        return None
    tokens = cleaned.split()
    # Exact single token or first token match (e.g., "MON (Day 1)")
    for tok in tokens[:2]:
        if tok in DAY_ALIASES:
            return DAY_ALIASES[tok]
    return None


def _is_break_or_free(text: str) -> tuple[bool, str]:
    flat = re.sub(r"\s+", " ", (text or "").replace("\n", " ")).strip()
    if not flat:
        return True, "empty"
    # Check whole cell text or short break word
    if BREAK_KEYWORDS.fullmatch(flat) or (len(flat) <= 18 and re.search(r"\b(lunch|recess|break|interval)\b", flat, re.I)):
        if re.search(r"\b(break|recess|lunch|interval)\b", flat, re.I):
            return True, "break"
    if FREE_KEYWORDS.fullmatch(flat):
        return True, "free"
    # Also check vertical spelled BREAK like "B R E A K" or "L U N C H"
    collapsed = re.sub(r"\s+", "", flat).lower()
    if collapsed in {"break", "lunch", "lunchbreak", "recess", "teabreak", "shortbreak", "interval", "free"}:
        return True, "break" if collapsed != "free" else "free"
    return False, ""


def _parse_cell_details(raw_cell: str) -> dict | None:
    """Parse a single timetable cell into subject, code, room, faculty, class_type, is_free."""
    if raw_cell is None:
        return None
    text = raw_cell.strip()
    if not text:
        return None

    is_special, kind = _is_break_or_free(text)
    if is_special:
        if kind == "empty":
            return None
        label = re.sub(r"\s+", " ", text.replace("\n", " ")).strip().title()
        if label in {"-", "--", "—", "–", "Nil", "None", "N/A", "Na"}:
            label = "Free Period"
        return {
            "subject": label or ("Lunch / Break" if kind == "break" else "Free Period"),
            "subject_code": "",
            "classroom": "",
            "faculty": "",
            "class_type": "break" if kind == "break" else "free",
            "is_free": True,
            "confidence": 0.92,
        }

    # Clean multi-line cell
    lines = [ln.strip() for ln in text.replace("\r", "\n").split("\n") if ln.strip()]
    joined = " ".join(lines)

    # Extract embedded time range if any (to avoid leaving it in subject name)
    embedded_time = extract_time_range(joined)
    working = joined

    subject_code = ""
    code_match = SUBJECT_CODE_RE.search(working)
    if code_match:
        cand = code_match.group(1).strip()
        # Avoid matching room labels (LH-101, ME301) or staff IDs (IT11160) as subject code
        if (
            not re.match(r"^(?:LH|LT|CR|RM|ROOM|HALL|LAB|BLK)[\s\-]?\d", cand, re.I)
            and not STAFF_ID_TOKEN_RE.fullmatch(cand)
        ):
            subject_code = cand

    # Multi-section & staff-ID line extraction (handles BIT-style college timetables cleanly)
    fac_list: list[str] = []
    room_list: list[str] = []
    subj_candidates: list[str] = []

    def _add_unique(target: list[str], val: str) -> None:
        clean = re.sub(r"\s+", " ", (val or "")).strip(" ,;()-–.")
        if not clean or len(clean) < 2:
            return
        if clean.lower() not in {x.lower() for x in target}:
            target.append(clean)

    for ln in lines:
        ln_strip = ln.strip()
        if not ln_strip or ln_strip in {"/", "-", "|"}:
            continue

        # Pattern A: Staff-ID line ("IT11160 T.ELAVARASI - ME301" or "HU11125 - Dr GAYATHRI G M")
        sm = STAFF_ID_LINE_RE.match(ln_strip)
        if sm and not re.match(r"^\d{2}[A-Z]{2,4}\d{3}", ln_strip):
            fac_part = (sm.group(1) or "").strip()
            room_part = (sm.group(2) or "").strip()
            # Avoid grabbing subject titles containing hyphens if first token isn't a staff ID
            if fac_part and not re.search(r"\b(?:LAB|TECHNOLOGY|SYSTEM|MATHEMATICS|STRUCTURES|PROJECT|DESIGN|DEVELOPMENT|AUTOMATION|EXPRESSION|SCIENCE)\b", fac_part, re.I):
                _add_unique(fac_list, fac_part)
                if room_part:
                    rm_m = ROOM_RE.search(room_part)
                    _add_unique(room_list, rm_m.group(1) if rm_m else room_part)
                continue

        # Extract any room/lab codes on this line (skipping pure subject-code lines like "22IT402")
        line_has_room = False
        if not (subject_code and ln_strip.upper() == subject_code.upper()):
            for rm in ROOM_RE.finditer(ln_strip):
                cand_room = re.sub(r"\s+", " ", rm.group(1)).strip(" ,;()-.")
                if not subject_code or subject_code.upper() not in cand_room.upper():
                    # Ignore "ME" false match inside subject name words
                    _add_unique(room_list, cand_room)
                    line_has_room = True

        # Extract faculty titles even without space after dot ("Dr.VINOTHINI V R ME301", "MS.PREETHA R- ME302")
        line_has_fac = False
        for fm in FACULTY_RE.finditer(ln_strip):
            cand_fac = fm.group(1).strip(" ,;()-–.")
            # Strip trailing room code captured inside faculty regex (e.g. "Dr.VINOTHINI V R ME301")
            cand_fac = ROOM_RE.sub("", cand_fac).strip(" ,;()-–.")
            # Remove trailing parenthetical hints like "(EIE SH)" only if needed
            if len(cand_fac) >= 4:
                _add_unique(fac_list, cand_fac)
                line_has_fac = True

        # Only consider this line as a subject candidate if it isn't purely a faculty/room line
        if line_has_fac and not re.search(r"^\d{2}[A-Z]{2,4}\d{3}", ln_strip):
            continue

        cleaned_ln = ln_strip
        if line_has_room:
            cleaned_ln = ROOM_RE.sub("", cleaned_ln)
        if embedded_time:
            cleaned_ln = re.sub(r"\d{1,2}[:.;]\d{2}\s*(?:[AaPp]\.?[Mm]\.?)?\s*(?:–|—|-|to|TO)\s*\d{1,2}[:.;]\d{2}\s*(?:[AaPp]\.?[Mm]\.?)?", "", cleaned_ln)
        if subject_code and cleaned_ln.strip() != subject_code:
            cleaned_ln = re.sub(r"[\(\[]?\s*" + re.escape(subject_code) + r"\s*[\)\]]?", "", cleaned_ln)
        cleaned_ln = re.sub(r"\s*[/|,;:\-–]+\s*$", "", cleaned_ln)
        cleaned_ln = re.sub(r"^\s*[/|,;:\-–]+\s*", "", cleaned_ln)
        cleaned_ln = re.sub(r"\s+", " ", cleaned_ln).strip()
        if cleaned_ln and cleaned_ln.lower() not in {"room", "faculty", "venue", "by"}:
            subj_candidates.append(cleaned_ln)

    classroom = ", ".join(room_list)[:120]
    faculty = ", ".join(fac_list)[:120]

    subject = subj_candidates[0] if subj_candidates else (subject_code or re.sub(r"\s+", " ", joined).strip())
    # If line 1 is just a short generic prefix like 'IT', 'DEPT', or 'ELECTIVE 1', combine with the descriptive line
    if subject_code and subject == subject_code and len(subj_candidates) > 1:
        subject = subj_candidates[1]
    elif re.fullmatch(r"(?:IT|CS|CSE|ECE|EEE|ME|CE|BT|AI|AIDS|DEPT|ELECTIVE\s*\d*)", subject.strip(), re.IGNORECASE):
        meaningful = [
            c for c in subj_candidates[1:]
            if not re.fullmatch(r"[\d\s/\-:]+", c) and len(c) >= 3
        ]
        if meaningful:
            subject = f"{subject.strip()} — {meaningful[0]}"

    # Guard against accidental header text leaking in
    if len(subject) < 2:
        return None

    class_type = "lecture"
    if LAB_RE.search(joined):
        class_type = "lab"
    elif TUTORIAL_RE.search(joined):
        class_type = "tutorial"

    return {
        "subject": subject[:200],
        "subject_code": subject_code[:40],
        "classroom": classroom[:120],
        "faculty": faculty[:120],
        "class_type": class_type,
        "is_free": False,
        "embedded_time": embedded_time,
        "confidence": 0.9 if (subject_code or faculty or classroom) else 0.78,
    }


def _dedupe_and_merge_consecutive(classes: list[dict]) -> list[dict]:
    """Merge identical back-to-back periods on the same (day, class_date) (e.g., 2-hour labs/merged cells)."""
    if not classes:
        return []

    seen_exact: set[tuple[str, str, str, str, str]] = set()
    unique: list[dict] = []
    for c in classes:
        cdate = c.get("class_date", "")
        key = (cdate, c["day"], c["subject"].strip().lower(), c.get("start_time", ""), c.get("end_time", ""))
        if key in seen_exact:
            continue
        seen_exact.add(key)
        unique.append(c)

    # Sort by date (if dated), then day order, then start time
    day_order = {d: i for i, d in enumerate(COLLEGE_DAYS + ["Sunday"])}
    unique.sort(key=lambda x: (x.get("class_date", ""), day_order.get(x["day"], 99), hhmm_to_minutes(x.get("start_time", ""))))

    merged: list[dict] = []
    for curr in unique:
        if not merged:
            merged.append(curr)
            continue
        prev = merged[-1]
        same_date = (prev.get("class_date", "") == curr.get("class_date", ""))
        same_day = prev["day"] == curr["day"]
        same_subj = prev["subject"].strip().lower() == curr["subject"].strip().lower()
        same_code = (prev.get("subject_code") or "").lower() == (curr.get("subject_code") or "").lower()
        same_room = (prev.get("classroom") or "").lower() == (curr.get("classroom") or "").lower()
        prev_end = hhmm_to_minutes(prev.get("end_time", ""))
        curr_start = hhmm_to_minutes(curr.get("start_time", ""))
        contiguous = prev_end >= 0 and curr_start >= 0 and 0 <= (curr_start - prev_end) <= 5
        if same_date and same_day and same_subj and same_code and same_room and contiguous and not prev.get("is_free"):
            prev["end_time"] = curr["end_time"]
            if not prev.get("faculty") and curr.get("faculty"):
                prev["faculty"] = curr["faculty"]
            if not prev.get("classroom") and curr.get("classroom"):
                prev["classroom"] = curr["classroom"]
        else:
            merged.append(curr)
    return merged


def _find_header_times(row: list[str]) -> dict[int, tuple[str, str]]:
    slot_map: dict[int, tuple[str, str]] = {}
    for col_idx, cell in enumerate(row):
        tr = extract_time_range(cell)
        if tr:
            slot_map[col_idx] = tr
    return slot_map


def _parse_grid_days_as_rows(table: list[list[str]]) -> list[dict]:
    """
    Layout 1: Header row (scanned in first 15 rows!) contains time ranges;
    Day names (and optional Date column) appear in columns before the first time slot.
    Handles college institutional banners AND rotating Day-Order calendar sheets!
    """
    header_idx = -1
    slot_map: dict[int, tuple[str, str]] = {}
    for r_idx, row in enumerate(table[:15]):
        found = _find_header_times(row)
        if len(found) > len(slot_map):
            slot_map = found
            header_idx = r_idx

    if len(slot_map) < 2:
        return []

    parsed: list[dict] = []
    current_day: str | None = None
    current_date: str = ""
    col_indices = sorted(slot_map.keys())
    first_slot_col = col_indices[0]
    max_col = max(len(r) for r in table)

    # Identify optional Date & Day columns to the left of the first time column
    header_row = table[header_idx]
    day_cols: list[int] = []
    date_cols: list[int] = []
    for c_idx in range(first_slot_col):
        low = header_row[c_idx].strip().lower() if c_idx < len(header_row) else ""
        if "date" in low:
            date_cols.append(c_idx)
        elif "day" in low or "weekday" in low:
            day_cols.append(c_idx)
    if not day_cols:
        day_cols = list(range(min(first_slot_col, 4)))
    if not date_cols:
        date_cols = [c for c in range(min(first_slot_col, 4)) if c not in day_cols]

    for row in table[header_idx + 1 :]:
        # Detect date cell (for rotating Day-Order / calendar timetables)
        row_date = ""
        for dt_col in date_cols:
            if dt_col < len(row):
                d_iso = parse_date_token(row[dt_col])
                if d_iso:
                    row_date = d_iso
                    break

        # Detect weekday name — check right-most labeled day column first (handles "DAY 1 | Date | Monday")
        row_day = None
        for d_col in reversed(day_cols):
            if d_col < len(row):
                matched = _match_day(row[d_col])
                if matched:
                    row_day = matched
                    break
        if not row_day and row_date:
            from datetime import datetime as _dt
            row_day = _dt.strptime(row_date, "%Y-%m-%d").strftime("%A")

        if row_day:
            current_day = row_day
            current_date = row_date
        if not current_day:
            continue

        row_joined = " ".join(row).lower()
        if "holiday" in row_joined and len([c for c in row if c.strip()]) <= 3:
            continue

        i = 0
        while i < len(col_indices):
            c_idx = col_indices[i]
            if c_idx >= len(row):
                i += 1
                continue
            raw_cell = row[c_idx].strip()
            start_t, end_t = slot_map[c_idx]

            if not raw_cell:
                i += 1
                continue

            details = _parse_cell_details(raw_cell)
            if not details:
                i += 1
                continue

            span_end = end_t
            if (
                details["class_type"] == "lab"
                and i + 1 < len(col_indices)
                and col_indices[i + 1] < max_col
            ):
                next_idx = col_indices[i + 1]
                next_val = row[next_idx].strip() if next_idx < len(row) else ""
                gap_min = hhmm_to_minutes(slot_map[next_idx][0]) - hhmm_to_minutes(end_t)
                if next_val == "" and 0 <= gap_min <= 10 and (c_idx + 1 == next_idx):
                    span_end = slot_map[next_idx][1]
                    i += 1

            embedded = details.pop("embedded_time", None)
            # Only override column timing with embedded text time if cell is NOT a lab/multi-slot
            if embedded and raw_cell.lower().count("ps test") == 0:
                start_t, span_end = embedded

            parsed.append({
                "day": current_day,
                "class_date": current_date,
                "subject": details["subject"],
                "subject_code": details["subject_code"],
                "start_time": start_t,
                "end_time": span_end,
                "classroom": details["classroom"],
                "faculty": details["faculty"],
                "class_type": details["class_type"],
                "is_free": details["is_free"],
                "confidence": details["confidence"],
                "needs_review": False,
                "review_reason": "",
            })
            i += 1

    return parsed


def _parse_grid_days_as_cols(table: list[list[str]]) -> list[dict]:
    """Layout 2: First row(s) contain day names; first column contains time ranges."""
    header_idx = -1
    day_map: dict[int, str] = {}
    for r_idx, row in enumerate(table[:4]):
        found: dict[int, str] = {}
        for c_idx, cell in enumerate(row):
            matched = _match_day(cell)
            if matched:
                found[c_idx] = matched
        if len(found) > len(day_map):
            day_map = found
            header_idx = r_idx

    if len(day_map) < 2:
        return []

    parsed: list[dict] = []
    for row in table[header_idx + 1 :]:
        row_time = None
        for t_col in range(min(2, len(row))):
            if t_col not in day_map:
                tr = extract_time_range(row[t_col])
                if tr:
                    row_time = tr
                    break
        if not row_time:
            continue
        start_t, end_t = row_time
        for c_idx, day in day_map.items():
            if c_idx >= len(row):
                continue
            details = _parse_cell_details(row[c_idx])
            if not details:
                continue
            embedded = details.pop("embedded_time", None)
            s_t, e_t = embedded if embedded else (start_t, end_t)
            parsed.append({
                "day": day,
                "subject": details["subject"],
                "subject_code": details["subject_code"],
                "start_time": s_t,
                "end_time": e_t,
                "classroom": details["classroom"],
                "faculty": details["faculty"],
                "class_type": details["class_type"],
                "is_free": details["is_free"],
                "confidence": details["confidence"],
                "needs_review": False,
                "review_reason": "",
            })
    return parsed


def _parse_list_table(table: list[list[str]]) -> list[dict]:
    """Layout 3: Row-per-class table with labeled columns (Day, Time, Subject, Code, Room, Faculty)."""
    if len(table) < 2:
        return []

    col_roles: dict[str, int] = {}
    header_idx = -1
    for r_idx, row in enumerate(table[:3]):
        temp_roles: dict[str, int] = {}
        for c_idx, cell in enumerate(row):
            low = cell.strip().lower()
            if re.search(r"\b(day|weekday)\b", low):
                temp_roles.setdefault("day", c_idx)
            elif re.search(r"\b(start\s*time|from)\b", low):
                temp_roles.setdefault("start_time", c_idx)
            elif re.search(r"\b(end\s*time|to)\b", low):
                temp_roles.setdefault("end_time", c_idx)
            elif re.search(r"\b(time|timing|slot|hours|period)\b", low):
                temp_roles.setdefault("time", c_idx)
            elif re.search(r"\b(code|course\s*code|sub\s*code)\b", low):
                temp_roles.setdefault("code", c_idx)
            elif re.search(r"\b(subject|course|paper|class|module|title)\b", low):
                temp_roles.setdefault("subject", c_idx)
            elif re.search(r"\b(room|classroom|venue|hall|lab)\b", low):
                temp_roles.setdefault("room", c_idx)
            elif re.search(r"\b(faculty|teacher|professor|instructor|staff|lecturer)\b", low):
                temp_roles.setdefault("faculty", c_idx)
        if "day" in temp_roles and ("subject" in temp_roles) and (
            "time" in temp_roles or ("start_time" in temp_roles and "end_time" in temp_roles)
        ):
            col_roles = temp_roles
            header_idx = r_idx
            break

    if not col_roles:
        return []

    parsed: list[dict] = []
    last_day = ""
    for row in table[header_idx + 1 :]:
        day_raw = row[col_roles["day"]].strip() if col_roles["day"] < len(row) else ""
        day = _match_day(day_raw) or (last_day if not day_raw else None)
        if not day:
            continue
        last_day = day

        subj_raw = row[col_roles["subject"]].strip() if col_roles["subject"] < len(row) else ""
        if not subj_raw:
            continue

        start_t, end_t = "", ""
        if "time" in col_roles and col_roles["time"] < len(row):
            tr = extract_time_range(row[col_roles["time"]])
            if tr:
                start_t, end_t = tr
        if (not start_t or not end_t) and "start_time" in col_roles and "end_time" in col_roles:
            s_raw = row[col_roles["start_time"]] if col_roles["start_time"] < len(row) else ""
            e_raw = row[col_roles["end_time"]] if col_roles["end_time"] < len(row) else ""
            s_norm = normalize_time_token(s_raw)
            e_norm = normalize_time_token(e_raw)
            if s_norm and e_norm:
                start_t, end_t = s_norm, e_norm

        code = row[col_roles["code"]].strip() if "code" in col_roles and col_roles["code"] < len(row) else ""
        room = row[col_roles["room"]].strip() if "room" in col_roles and col_roles["room"] < len(row) else ""
        faculty = row[col_roles["faculty"]].strip() if "faculty" in col_roles and col_roles["faculty"] < len(row) else ""

        is_special, kind = _is_break_or_free(subj_raw)
        needs_review = not (start_t and end_t)
        parsed.append({
            "day": day,
            "subject": re.sub(r"\s+", " ", subj_raw)[:200],
            "subject_code": code[:40],
            "start_time": start_t,
            "end_time": end_t,
            "classroom": room[:120],
            "faculty": faculty[:120],
            "class_type": ("break" if kind == "break" else "free") if is_special else (
                "lab" if LAB_RE.search(subj_raw) else ("tutorial" if TUTORIAL_RE.search(subj_raw) else "lecture")
            ),
            "is_free": is_special,
            "confidence": 0.94 if not needs_review else 0.6,
            "needs_review": needs_review,
            "review_reason": "Missing or unrecognized class timing — please verify before saving." if needs_review else "",
        })
    return parsed


def _parse_free_text(text: str) -> list[dict]:
    """Layout 4: Text/OCR fallback for line-based schedules grouped by weekday."""
    if not text:
        return []
    parsed: list[dict] = []
    current_day: str | None = None

    for raw_line in text.splitlines():
        line = re.sub(r"\s+", " ", raw_line).strip()
        if not line:
            continue

        # Standalone day heading (e.g., "Monday", "WEDNESDAY:", "--- Friday ---")
        heading_clean = re.sub(r"^[\s\-:=•*]+|[\s\-:=•*]+$", "", line)
        matched_heading = _match_day(heading_clean)
        if matched_heading and len(heading_clean.split()) <= 2:
            current_day = matched_heading
            continue

        # Inline day prefix (e.g., "Monday: 9:00 AM - 10:00 AM Mathematics")
        prefix_match = re.match(r"^([A-Za-z]+)\s*[:\-|]\s*(.+)$", line)
        if prefix_match:
            d = _match_day(prefix_match.group(1))
            if d:
                current_day = d
                line = prefix_match.group(2).strip()

        tr = extract_time_range(line)
        if tr and current_day:
            start_t, end_t = tr
            # Remove the matched time range from the line
            remainder = re.sub(
                r"\d{1,2}[:.;]\d{2}\s*(?:AM|PM|am|pm)?\s*(?:–|—|-|to|TO)\s*\d{1,2}[:.;]\d{2}\s*(?:AM|PM|am|pm)?",
                "",
                line,
                count=1,
            ).strip(" |-:,")
            details = _parse_cell_details(remainder)
            if details:
                parsed.append({
                    "day": current_day,
                    "subject": details["subject"],
                    "subject_code": details["subject_code"],
                    "start_time": start_t,
                    "end_time": end_t,
                    "classroom": details["classroom"],
                    "faculty": details["faculty"],
                    "class_type": details["class_type"],
                    "is_free": details["is_free"],
                    "confidence": 0.72,
                    "needs_review": False,
                    "review_reason": "Extracted from text/OCR — please confirm details.",
                })
    return parsed


def _try_ai_extraction(text: str, tables: list[list[list[str]]]) -> list[dict] | None:
    """Optional AI-assisted extraction using Gemini API when AI_EXTRACTION_API_KEY is configured."""
    settings = get_settings()
    if not settings.ai_extraction_api_key:
        return None

    prompt = (
        "Extract ONLY the classes explicitly present in this college timetable data. "
        "NEVER invent or guess missing subjects, timings, classrooms, or faculty. "
        "Leave unknown fields as empty string \"\". Use 24-hour HH:MM format for start_time and end_time.\n"
        "Return a JSON array of objects with keys: "
        "day (Monday..Saturday), subject, subject_code, start_time, end_time, classroom, faculty, "
        "class_type (lecture|lab|tutorial|break|free), is_free (bool), needs_review (bool), review_reason.\n\n"
        f"TABLES:\n{json.dumps(tables[:4], ensure_ascii=False)[:6000]}\n\n"
        f"TEXT:\n{text[:8000]}"
    )

    url = f"https://generativelanguage.googleapis.com/v1beta/models/{settings.ai_extraction_model}:generateContent"
    payload = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"temperature": 0.0, "responseMimeType": "application/json"},
    }
    try:
        resp = httpx.post(
            url,
            params={"key": settings.ai_extraction_api_key},
            json=payload,
            timeout=25.0,
        )
        if resp.status_code != 200:
            logger.warning("AI extraction returned %s: %s", resp.status_code, resp.text[:300])
            return None
        data = resp.json()
        raw_text = data["candidates"][0]["content"]["parts"][0]["text"]
        items = json.loads(raw_text)
        if not isinstance(items, list):
            return None
        valid: list[dict] = []
        for item in items:
            day = _match_day(str(item.get("day", "")))
            subject = str(item.get("subject", "")).strip()
            if not day or not subject:
                continue
            s_t = normalize_time_token(str(item.get("start_time", ""))) or ""
            e_t = normalize_time_token(str(item.get("end_time", ""))) or ""
            needs_review = bool(item.get("needs_review")) or not (s_t and e_t)
            valid.append({
                "day": day,
                "subject": subject[:200],
                "subject_code": str(item.get("subject_code", ""))[:40],
                "start_time": s_t,
                "end_time": e_t,
                "classroom": str(item.get("classroom", ""))[:120],
                "faculty": str(item.get("faculty", ""))[:120],
                "class_type": str(item.get("class_type", "lecture"))[:32],
                "is_free": bool(item.get("is_free", False)),
                "confidence": 0.85 if not needs_review else 0.55,
                "needs_review": needs_review,
                "review_reason": str(item.get("review_reason", "")) or (
                    "Missing timing from AI extraction — please fill before saving." if not (s_t and e_t) else ""
                ),
            })
        return valid if valid else None
    except Exception as exc:
        logger.warning("AI extraction failed, falling back to deterministic parser: %s", exc)
        return None


def _validate_and_flag(classes: list[dict]) -> tuple[list[dict], list[str]]:
    """Detect missing timings, inverted intervals, and overlapping classes."""
    warnings: list[str] = []
    by_day: dict[str, list[dict]] = {}

    for c in classes:
        s_min = hhmm_to_minutes(c.get("start_time", ""))
        e_min = hhmm_to_minutes(c.get("end_time", ""))
        if s_min < 0 or e_min < 0:
            c["needs_review"] = True
            c["review_reason"] = c.get("review_reason") or "Missing start or end time."
        elif e_min <= s_min:
            c["needs_review"] = True
            c["review_reason"] = "End time must be after start time."
        # Group by (day, class_date) so calendar Day-Order timetables don't flag false cross-date overlaps
        group_key = (c["day"], c.get("class_date", ""))
        by_day.setdefault(group_key, []).append(c)

    for (day, cdate), items in by_day.items():
        real = [x for x in items if not x.get("is_free") and hhmm_to_minutes(x.get("start_time", "")) >= 0]
        real.sort(key=lambda x: hhmm_to_minutes(x["start_time"]))
        for prev, curr in zip(real, real[1:]):
            if hhmm_to_minutes(curr["start_time"]) < hhmm_to_minutes(prev["end_time"]):
                curr["needs_review"] = True
                prev["needs_review"] = True
                label = f"{day} ({cdate})" if cdate else day
                reason = f"Overlaps with another class on {label}."
                curr["review_reason"] = curr.get("review_reason") or reason
                warnings.append(
                    f"Schedule conflict detected on {label}: '{prev['subject']}' ({prev['start_time']}–{prev['end_time']}) "
                    f"overlaps with '{curr['subject']}' ({curr['start_time']}–{curr['end_time']})."
                )

    missing_rooms = sum(1 for c in classes if not c.get("is_free") and not c.get("classroom"))
    if missing_rooms > 0:
        warnings.append(
            f"{missing_rooms} class(es) did not specify a classroom in the PDF. "
            "You can add rooms below or leave them blank (messages will show 'As assigned')."
        )

    flagged = sum(1 for c in classes if c.get("needs_review"))
    if flagged > 0:
        warnings.append(f"{flagged} extracted row(s) are flagged for manual review before saving.")

    return classes, warnings


def parse_timetable_content(content: ExtractedPDFContent) -> ParsedTimetable:
    result = ParsedTimetable(
        warnings=list(content.warnings),
        errors=list(content.errors),
    )
    if result.errors and not content.tables and not content.full_text:
        return result

    candidates: list[tuple[str, list[dict]]] = []

    for table in content.tables:
        grid_rows = _parse_grid_days_as_rows(table)
        if grid_rows:
            candidates.append(("grid_days_rows", grid_rows))
        grid_cols = _parse_grid_days_as_cols(table)
        if grid_cols:
            candidates.append(("grid_days_columns", grid_cols))
        list_rows = _parse_list_table(table)
        if list_rows:
            candidates.append(("tabular_list", list_rows))

    # Pick the table layout that extracted the highest number of non-free classes
    best_layout = "unknown"
    best_classes: list[dict] = []
    for layout_name, items in candidates:
        score = sum(1 for x in items if not x.get("is_free")) * 2 + len(items)
        best_score = sum(1 for x in best_classes if not x.get("is_free")) * 2 + len(best_classes)
        if score > best_score:
            best_classes = items
            best_layout = layout_name

    # If tables yielded nothing, try structured free-text/OCR parsing
    if not best_classes and content.full_text:
        text_classes = _parse_free_text(content.full_text)
        if text_classes:
            best_classes = text_classes
            best_layout = "text_lines"

    # Optional AI-assisted fallback when deterministic extraction found < 2 classes or OCR was used
    if (len([c for c in best_classes if not c.get("is_free")]) < 2 or content.ocr_used) and get_settings().ai_extraction_api_key:
        ai_classes = _try_ai_extraction(content.full_text, content.tables)
        if ai_classes and len(ai_classes) >= len(best_classes):
            best_classes = ai_classes
            best_layout = "ai_assisted"
            result.ai_used = True

    if not best_classes:
        result.warnings.append(
            "Could not automatically detect timetable rows from this PDF layout. "
            "You can add classes manually below, configure AI_EXTRACTION_API_KEY in backend/.env, or upload a clearer PDF."
        )
        return result

    merged = _dedupe_and_merge_consecutive(best_classes)
    validated, val_warnings = _validate_and_flag(merged)
    result.classes = validated
    result.layout_detected = best_layout
    result.warnings.extend(val_warnings)

    day_order = {d: i for i, d in enumerate(COLLEGE_DAYS + ["Sunday"])}
    result.detected_days = sorted(
        list({c["day"] for c in validated}),
        key=lambda d: day_order.get(d, 99),
    )

    missing_days = [d for d in ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"] if d not in result.detected_days]
    if missing_days and len(result.detected_days) > 0:
        result.warnings.append(f"No classes detected for: {', '.join(missing_days)}. Verify if this is intentional.")

    return result
