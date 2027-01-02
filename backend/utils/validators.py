from __future__ import annotations

import re
from pathlib import Path

SUPPORTED_UPLOAD_EXTENSIONS = {".pdf", ".xlsx", ".csv"}


def normalize_phone_number(phone: str) -> str:
    """Normalize phone to digits with leading '+' for E.164 storage; returns '' if empty."""
    if not phone:
        return ""
    cleaned = re.sub(r"[\s\-\(\)\.]+", "", phone.strip())
    if cleaned.startswith("00"):
        cleaned = "+" + cleaned[2:]
    if not cleaned.startswith("+"):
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
    ext = Path(safe).suffix.lower()
    if ext not in SUPPORTED_UPLOAD_EXTENSIONS:
        safe += ".pdf"
    return safe[:180]


def get_upload_extension(name: str) -> str:
    return Path(name or "").suffix.lower()


def validate_pdf_header(content: bytes) -> bool:
    # Some college PDF generators prepend whitespace or BOM before %PDF-
    return b"%PDF-" in content[:1024]


def validate_xlsx_header(content: bytes) -> bool:
    # .xlsx files are ZIP archives starting with PK\x03\x04
    return content[:4] == b"PK\x03\x04"
