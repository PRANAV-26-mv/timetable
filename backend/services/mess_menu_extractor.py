from __future__ import annotations

import re

from backend.services.excel_extractor import extract_csv_content, extract_xlsx_content
from backend.services.pdf_extractor import ExtractedPDFContent, extract_pdf_content

DAY_MAP: dict[str, str] = {
    "monday": "Monday",
    "mon": "Monday",
    "tuesday": "Tuesday",
    "tue": "Tuesday",
    "tues": "Tuesday",
    "wednesday": "Wednesday",
    "wed": "Wednesday",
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

MEAL_DEFAULT_TIMING: dict[str, str] = {
    "breakfast": "7:30 AM – 9:00 AM",
    "lunch": "12:30 PM – 2:00 PM",
    "dinner": "7:30 PM – 9:00 PM",
}


def _match_day(text: str) -> str | None:
    cleaned = re.sub(r"[^a-zA-Z\s]", " ", text or "").strip().lower()
    for tok in cleaned.split()[:4]:
        if tok in DAY_MAP:
            return DAY_MAP[tok]
    return None


def _match_meal(text: str) -> str | None:
    low = re.sub(r"[\s\-\._/]+", " ", (text or "").lower()).strip()
    if any(k in low for k in ("breakfast", "break fast", "morning", "tiffin", "brunch")) or low in ("b f", "bf"):
        return "breakfast"
    if any(k in low for k in ("lunch", "afternoon", "noon", "mid day", "midday")):
        return "lunch"
    if any(k in low for k in ("dinner", "supper", "night")):
        return "dinner"
    return None


def _clean_items(val: str) -> str:
    lines = [re.sub(r"\s+", " ", ln).strip(" ,;-") for ln in (val or "").replace("\r", "\n").split("\n")]
    lines = [ln for ln in lines if ln]
    return ", ".join(lines)


def _extract_from_table(table: list[list[str]]) -> list[dict]:
    if not table or len(table) < 2:
        return []

    # Layout A: Days as rows, Meals (Breakfast/Lunch/Dinner) as columns
    for r_idx, row in enumerate(table[:6]):
        meal_cols: dict[int, str] = {}
        for c_idx, cell in enumerate(row):
            m = _match_meal(cell)
            if m and c_idx not in meal_cols:
                meal_cols[c_idx] = m
        if len(set(meal_cols.values())) >= 2:
            out: list[dict] = []
            for data_row in table[r_idx + 1 :]:
                day = None
                for c_idx in range(min(3, len(data_row))):
                    if c_idx not in meal_cols:
                        d = _match_day(data_row[c_idx])
                        if d:
                            day = d
                            break
                if not day:
                    continue
                for c_idx, meal in meal_cols.items():
                    if c_idx < len(data_row):
                        items = _clean_items(data_row[c_idx])
                        if items:
                            out.append({
                                "day": day,
                                "meal_type": meal,
                                "items": items,
                                "timing": MEAL_DEFAULT_TIMING[meal],
                            })
            if out:
                return out

    # Layout B: Meals as rows, Days as columns
    for r_idx, row in enumerate(table[:6]):
        day_cols: dict[int, str] = {}
        for c_idx, cell in enumerate(row):
            d = _match_day(cell)
            if d and c_idx not in day_cols:
                day_cols[c_idx] = d
        if len(set(day_cols.values())) >= 3:
            out = []
            for data_row in table[r_idx + 1 :]:
                meal = None
                for c_idx in range(min(3, len(data_row))):
                    if c_idx not in day_cols:
                        m = _match_meal(data_row[c_idx])
                        if m:
                            meal = m
                            break
                if not meal:
                    continue
                for c_idx, day in day_cols.items():
                    if c_idx < len(data_row):
                        items = _clean_items(data_row[c_idx])
                        if items:
                            out.append({
                                "day": day,
                                "meal_type": meal,
                                "items": items,
                                "timing": MEAL_DEFAULT_TIMING[meal],
                            })
            if out:
                return out

    # Layout C: Tabular list (Day | Meal | Items | [Timing])
    header_roles: dict[str, int] = {}
    header_idx = -1
    for r_idx, row in enumerate(table[:4]):
        roles: dict[str, int] = {}
        for c_idx, cell in enumerate(row):
            low = cell.strip().lower()
            if "day" in low:
                roles.setdefault("day", c_idx)
            elif "meal" in low or "type" in low or "session" in low:
                roles.setdefault("meal", c_idx)
            elif "item" in low or "menu" in low or "food" in low or "dish" in low:
                roles.setdefault("items", c_idx)
            elif "time" in low or "timing" in low:
                roles.setdefault("timing", c_idx)
        if {"day", "meal", "items"}.issubset(roles.keys()):
            header_roles = roles
            header_idx = r_idx
            break

    if header_roles:
        out = []
        last_day = ""
        for row in table[header_idx + 1 :]:
            d_raw = row[header_roles["day"]] if header_roles["day"] < len(row) else ""
            day = _match_day(d_raw) or (last_day if not d_raw.strip() else None)
            if not day:
                continue
            last_day = day
            m_raw = row[header_roles["meal"]] if header_roles["meal"] < len(row) else ""
            meal = _match_meal(m_raw)
            if not meal:
                continue
            i_raw = row[header_roles["items"]] if header_roles["items"] < len(row) else ""
            items = _clean_items(i_raw)
            if not items:
                continue
            timing = (
                row[header_roles["timing"]].strip()
                if "timing" in header_roles and header_roles["timing"] < len(row) and row[header_roles["timing"]].strip()
                else MEAL_DEFAULT_TIMING[meal]
            )
            out.append({
                "day": day,
                "meal_type": meal,
                "items": items,
                "timing": timing,
            })
        if out:
            return out

    return []


def _extract_from_text(text: str) -> list[dict]:
    out: list[dict] = []
    current_day: str | None = None
    for raw in (text or "").splitlines():
        line = re.sub(r"\s+", " ", raw).strip()
        if not line:
            continue

        # Pipe-delimited PDF text rows (e.g. "Monday | Idli | Rice | Dosa")
        if "|" in line:
            parts = [p.strip() for p in line.split("|") if p.strip()]
            if len(parts) == 4:
                d = _match_day(parts[0])
                if d and not _match_meal(parts[1]):
                    for meal_name, col_val in zip(("breakfast", "lunch", "dinner"), parts[1:4]):
                        cleaned = _clean_items(col_val)
                        if cleaned:
                            out.append({"day": d, "meal_type": meal_name, "items": cleaned, "timing": MEAL_DEFAULT_TIMING[meal_name]})
                    continue

        heading_day = _match_day(line)
        if heading_day and len(line.split()) <= 4 and not _match_meal(line):
            current_day = heading_day
            continue

        # Match meal lines with ':', '-', or just whitespace after meal label
        m_sep = re.match(
            r"^(break\s*fast|b/?f|morning|tiffin|brunch|lunch|afternoon|dinner|supper|night)\s*[:\-–—]?\s+(.+)$",
            line,
            flags=re.IGNORECASE,
        )
        if m_sep and current_day:
            meal = _match_meal(m_sep.group(1))
            items = _clean_items(m_sep.group(2))
            if meal and items:
                out.append({
                    "day": current_day,
                    "meal_type": meal,
                    "items": items,
                    "timing": MEAL_DEFAULT_TIMING[meal],
                })
                continue

        if ":" in line:
            left, right = line.split(":", 1)
            meal = _match_meal(left)
            if meal and current_day and right.strip():
                out.append({
                    "day": current_day,
                    "meal_type": meal,
                    "items": _clean_items(right),
                    "timing": MEAL_DEFAULT_TIMING[meal],
                })
    return out


def parse_mess_menu_file(file_bytes: bytes, ext: str) -> tuple[list[dict], list[str], str]:
    """Extract (day, meal_type, items, timing) records from PDF, Excel (.xlsx), or CSV."""
    if ext == ".xlsx":
        content: ExtractedPDFContent = extract_xlsx_content(file_bytes)
    elif ext == ".csv":
        content = extract_csv_content(file_bytes)
    else:
        content = extract_pdf_content(file_bytes)

    best: list[dict] = []
    for tbl in content.tables:
        parsed = _extract_from_table(tbl)
        best.extend(parsed)

    if content.full_text:
        text_parsed = _extract_from_text(content.full_text)
        if not best or len(text_parsed) > len(best):
            best.extend(text_parsed)

    # Deduplicate by (day, meal_type) keeping longest items string
    deduped: dict[tuple[str, str], dict] = {}
    for entry in best:
        k = (entry["day"], entry["meal_type"])
        if k not in deduped or len(entry["items"]) > len(deduped[k]["items"]):
            deduped[k] = entry

    items = list(deduped.values())
    warnings = list(content.warnings) + list(content.errors)
    if not items and not warnings:
        warnings.append(
            "Could not detect Breakfast / Lunch / Dinner rows. Use a table with Days and Breakfast / Lunch / Dinner columns."
        )
    return items, warnings, content.extraction_method
