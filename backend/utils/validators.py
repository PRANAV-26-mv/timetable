from __future__ import annotations

import re
from pathlib import Path


def normalize_phone_number(phone: str) -> str:
    """Normalize phone to digits with leading '+' for E.164 storage; returns '' if empty."""
    if not phone:
        return ""
    cleaned = re.sub(r"[\s\-\(\)\.]+", "", phone.strip())
    if cleaned.startswith("00"):
        cleaned = "+" + cleaned[2:]
    if not cleaned.startswith("+"):
        # If 10-digit Indian number without country code, leave explicit validation to caller or add +91?
        # Be safe: require explicit country code for Meta Cloud API
        if re.fullmatch(r"\d{11,15}", cleaned):
            cleaned = "+" + cleaned
        elif re.fullmatch(r"\d{10}", cleaned):
            cleaned = "+91" + cleaned
    return cleaned


def is_valid_e164(phone: str) -> bool:
    if not phone:
        return False
    return bool(re.fullmatch(r"\+[1-9]\d{9,14}", phone))


def phone_digits_only(phone: str) -> str:
    return re.sub(r"\D", "", phone or "")


def sanitize_filename(name: str) -> str:
    base = Path(name or "timetable.pdf").name
    safe = re.sub(r"[^A-Za-z0-9._\- ]+", "_", base).strip()
    if not safe.lower().endswith(".pdf"):
        safe += ".pdf"
    return safe[:180]


def validate_pdf_header(content: bytes) -> bool:
    return content[:5] == b"%PDF-"
