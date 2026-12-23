from __future__ import annotations

import io
import logging
import shutil
from pathlib import Path

from backend.config import get_settings

logger = logging.getLogger(__name__)


def _configure_tesseract() -> str | None:
    """Locate Tesseract binary from env or PATH or standard Windows install locations."""
    settings = get_settings()
    candidates = [
        settings.tesseract_cmd,
        shutil.which("tesseract") or "",
        r"C:\Program Files\Tesseract-OCR\tesseract.exe",
        r"C:\Program Files (x86)\Tesseract-OCR\tesseract.exe",
    ]
    for candidate in candidates:
        if candidate and Path(candidate).exists():
            return str(candidate)
    return None


def is_ocr_available() -> bool:
    try:
        import pytesseract  # noqa: F401
        from PIL import Image  # noqa: F401
    except ImportError:
        return False
    return _configure_tesseract() is not None


def ocr_pdf_bytes(pdf_bytes: bytes, dpi: int = 150, max_pages: int = 3) -> tuple[str, list[str]]:
    """
    Render PDF pages with PyMuPDF and run Tesseract OCR.
    Uses 150 DPI and caps pages at `max_pages` so it stays fast and fits comfortably
    inside Render Free's 512 MB RAM / 0.1 CPU budget.
    """
    warnings: list[str] = []
    tesseract_path = _configure_tesseract()
    if not tesseract_path:
        return "", [
            "This PDF appears to be scanned/image-based, and Tesseract OCR is not installed on the server. "
            "Install Tesseract OCR (and set TESSERACT_CMD in backend/.env if needed) or upload a searchable PDF."
        ]

    try:
        import pymupdf as fitz  # PyMuPDF
        import pytesseract
        from PIL import Image, ImageOps
    except ImportError as exc:
        return "", [f"OCR dependencies missing ({exc}). Install pymupdf, pytesseract, and Pillow."]

    pytesseract.pytesseract.tesseract_cmd = tesseract_path
    pages_text: list[str] = []

    try:
        doc = fitz.open(stream=pdf_bytes, filetype="pdf")
        try:
            total = len(doc)
            if total > max_pages:
                warnings.append(
                    f"Scanned PDF has {total} pages; ran OCR on the first {max_pages} pages for speed."
                )
            scale = dpi / 72.0
            matrix = fitz.Matrix(scale, scale)
            for idx in range(min(total, max_pages)):
                page = doc[idx]
                pix = page.get_pixmap(matrix=matrix, colorspace=fitz.csGRAY, alpha=False)
                img = Image.open(io.BytesIO(pix.tobytes("png")))
                enhanced = ImageOps.autocontrast(img)
                text = pytesseract.image_to_string(enhanced, config="--oem 1 --psm 6", timeout=25)
                if text and text.strip():
                    pages_text.append(f"--- PAGE {idx + 1} ---\n{text.strip()}")
        finally:
            doc.close()
    except RuntimeError as exc:
        logger.warning("OCR timed out: %s", exc)
        warnings.append("OCR timed out on this scanned PDF. Try uploading a clearer single-page timetable PDF.")
        return "\n\n".join(pages_text), warnings
    except Exception as exc:
        logger.exception("OCR processing failed")
        warnings.append(f"OCR failed while reading scanned PDF: {exc}")
        return "", warnings

    if not pages_text:
        warnings.append("OCR completed but no readable text could be extracted from the PDF images.")
    return "\n\n".join(pages_text), warnings
