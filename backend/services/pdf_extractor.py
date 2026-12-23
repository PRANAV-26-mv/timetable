from __future__ import annotations

import io
import logging
from dataclasses import dataclass, field

from backend.services.ocr_service import is_ocr_available, ocr_pdf_bytes

logger = logging.getLogger(__name__)


@dataclass
class ExtractedPDFContent:
    tables: list[list[list[str]]] = field(default_factory=list)
    text_by_page: list[str] = field(default_factory=list)
    full_text: str = ""
    pages_processed: int = 0
    extraction_method: str = "pdfplumber"
    ocr_used: bool = False
    ocr_available: bool = False
    warnings: list[str] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)


def _clean_cell(val: object) -> str:
    if val is None:
        return ""
    text = str(val)
    # Normalize whitespace inside cell while keeping intentional line breaks as " | "
    lines = [ln.strip() for ln in text.replace("\r", "\n").split("\n") if ln.strip()]
    return " \n ".join(lines)


def _extract_with_pdfplumber(pdf_bytes: bytes) -> tuple[list[list[list[str]]], list[str], int]:
    import pdfplumber

    tables: list[list[list[str]]] = []
    text_pages: list[str] = []
    page_count = 0

    with pdfplumber.open(io.BytesIO(pdf_bytes)) as pdf:
        page_count = len(pdf.pages)
        for page in pdf.pages:
            # 1. Try line-based table extraction (best for bordered college timetables)
            page_tables = page.extract_tables({
                "vertical_strategy": "lines",
                "horizontal_strategy": "lines",
                "snap_tolerance": 4,
                "join_tolerance": 4,
                "intersection_tolerance": 5,
            }) or []

            # 2. Fallback to text-aligned extraction for borderless tables
            if not page_tables:
                page_tables = page.extract_tables({
                    "vertical_strategy": "text",
                    "horizontal_strategy": "text",
                    "min_words_vertical": 2,
                    "min_words_horizontal": 1,
                }) or []

            for tbl in page_tables:
                cleaned_rows = [[_clean_cell(cell) for cell in row] for row in tbl if row and any(_clean_cell(c) for c in row)]
                if len(cleaned_rows) >= 2:
                    tables.append(cleaned_rows)

            txt = page.extract_text(layout=True) or page.extract_text() or ""
            text_pages.append(txt.strip())

    return tables, text_pages, page_count


def _extract_with_pymupdf(pdf_bytes: bytes) -> tuple[list[list[list[str]]], list[str], int]:
    import pymupdf as fitz  # PyMuPDF

    tables: list[list[list[str]]] = []
    text_pages: list[str] = []
    doc = fitz.open(stream=pdf_bytes, filetype="pdf")
    try:
        page_count = len(doc)
        for page in doc:
            # Try PyMuPDF built-in table finder if available
            try:
                finder = page.find_tables()
                if finder and finder.tables:
                    for tbl in finder.tables:
                        raw_rows = tbl.extract() or []
                        cleaned = [
                            [_clean_cell(c) for c in row]
                            for row in raw_rows
                            if row and any(_clean_cell(c) for c in row)
                        ]
                        if len(cleaned) >= 2:
                            tables.append(cleaned)
            except Exception:
                pass

            txt = page.get_text("text") or ""
            text_pages.append(txt.strip())
    finally:
        doc.close()
    return tables, text_pages, page_count


def extract_pdf_content(pdf_bytes: bytes) -> ExtractedPDFContent:
    """
    Extract tables and text from a PDF using pdfplumber + PyMuPDF,
    automatically falling back to Tesseract OCR for scanned/image PDFs.
    """
    result = ExtractedPDFContent(ocr_available=is_ocr_available())

    if not pdf_bytes or not pdf_bytes.startswith(b"%PDF-"):
        result.errors.append("Uploaded file is not a valid PDF document.")
        return result

    # Step 1: pdfplumber (strongest for academic timetable grids)
    try:
        tables, text_pages, page_count = _extract_with_pdfplumber(pdf_bytes)
        result.tables.extend(tables)
        result.text_by_page = text_pages
        result.pages_processed = page_count
        result.extraction_method = "pdfplumber"
    except Exception as exc:
        logger.warning("pdfplumber extraction error: %s", exc)
        result.warnings.append(f"pdfplumber encountered an issue; tried PyMuPDF fallback ({exc}).")

    # Step 2: PyMuPDF supplementation (fills text gaps or adds tables if pdfplumber missed them)
    try:
        m_tables, m_text, m_pages = _extract_with_pymupdf(pdf_bytes)
        if result.pages_processed == 0:
            result.pages_processed = m_pages
        if not result.tables and m_tables:
            result.tables.extend(m_tables)
            result.extraction_method = "pymupdf"
        elif result.tables and m_tables:
            result.extraction_method = "pdfplumber+pymupdf"

        joined_plumber = "\n\n".join(t for t in result.text_by_page if t).strip()
        joined_pymupdf = "\n\n".join(t for t in m_text if t).strip()
        if len(joined_pymupdf) > len(joined_plumber) * 1.15 or not joined_plumber:
            result.text_by_page = m_text
            result.full_text = joined_pymupdf
        else:
            result.full_text = joined_plumber
    except Exception as exc:
        logger.warning("PyMuPDF extraction error: %s", exc)
        if not result.full_text:
            result.full_text = "\n\n".join(t for t in result.text_by_page if t).strip()

    # Step 3: Scanned PDF detection -> OCR fallback
    meaningful_chars = len("".join(result.full_text.split()))
    if meaningful_chars < 40 and not result.tables:
        ocr_text, ocr_warnings = ocr_pdf_bytes(pdf_bytes)
        result.warnings.extend(ocr_warnings)
        if ocr_text.strip():
            result.full_text = ocr_text.strip()
            result.text_by_page = [ocr_text.strip()]
            result.ocr_used = True
            result.extraction_method = "tesseract_ocr"
        else:
            result.warnings.append(
                "Very little selectable text was found in this PDF. It may be a scanned image or vector-outlined graphic."
            )

    if not result.full_text and not result.tables and not result.errors:
        result.errors.append("No text or tables could be extracted from the uploaded PDF.")

    return result
