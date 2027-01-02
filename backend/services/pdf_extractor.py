from __future__ import annotations

import io
import logging
import time
from dataclasses import dataclass, field

from backend.services.ocr_service import is_ocr_available, ocr_pdf_bytes

logger = logging.getLogger(__name__)

MAX_TABLE_PAGES = 10


@dataclass
class ExtractedPDFContent:
    tables: list[list[list[str]]] = field(default_factory=list)
    text_by_page: list[str] = field(default_factory=list)
    full_text: str = ""
    pages_processed: int = 0
    extraction_method: str = "pymupdf"
    ocr_used: bool = False
    ocr_available: bool = False
    elapsed_ms: int = 0
    warnings: list[str] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)


def _clean_cell(val: object) -> str:
    if val is None:
        return ""
    text = str(val)
    lines = [ln.strip() for ln in text.replace("\r", "\n").split("\n") if ln.strip()]
    return " \n ".join(lines)


def _extract_with_pymupdf(pdf_bytes: bytes) -> tuple[list[list[list[str]]], list[str], int]:
    """Fast C-backed extraction via PyMuPDF (10–50x faster than pdfplumber on low-CPU hosts)."""
    import pymupdf as fitz

    tables: list[list[list[str]]] = []
    text_pages: list[str] = []
    doc = fitz.open(stream=pdf_bytes, filetype="pdf")
    try:
        page_count = len(doc)
        for idx in range(page_count):
            page = doc[idx]
            txt = page.get_text("text") or ""
            text_pages.append(txt.strip())

            # Only invoke table finder on the first MAX_TABLE_PAGES pages that actually contain text
            if idx < MAX_TABLE_PAGES and len(txt.strip()) >= 15:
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
                except Exception as exc:
                    logger.debug("PyMuPDF find_tables skipped on page %s: %s", idx + 1, exc)
    finally:
        doc.close()
    return tables, text_pages, page_count


def _extract_with_pdfplumber(pdf_bytes: bytes, max_pages: int = 3) -> tuple[list[list[list[str]]], list[str], int]:
    """Fallback table extractor used only when PyMuPDF finds no usable tables."""
    import pdfplumber

    tables: list[list[list[str]]] = []
    text_pages: list[str] = []
    page_count = 0

    with pdfplumber.open(io.BytesIO(pdf_bytes)) as pdf:
        page_count = len(pdf.pages)
        for page in pdf.pages[:max_pages]:
            page_tables = page.extract_tables({
                "vertical_strategy": "lines",
                "horizontal_strategy": "lines",
                "snap_tolerance": 4,
                "join_tolerance": 4,
                "intersection_tolerance": 5,
            }) or []

            if not page_tables:
                page_tables = page.extract_tables({
                    "vertical_strategy": "text",
                    "horizontal_strategy": "text",
                    "min_words_vertical": 2,
                    "min_words_horizontal": 1,
                }) or []

            for tbl in page_tables:
                cleaned_rows = [
                    [_clean_cell(cell) for cell in row]
                    for row in tbl
                    if row and any(_clean_cell(c) for c in row)
                ]
                if len(cleaned_rows) >= 2:
                    tables.append(cleaned_rows)

            txt = page.extract_text() or ""
            text_pages.append(txt.strip())

    return tables, text_pages, page_count


def extract_pdf_content(pdf_bytes: bytes) -> ExtractedPDFContent:
    """
    Fast-first PDF extraction pipeline tuned for low-CPU cloud containers (Render Free):
      1. PyMuPDF text + table finder (fast C engine — usually <0.3s)
      2. pdfplumber table fallback ONLY if PyMuPDF found zero tables (and text exists)
      3. Tesseract OCR (150 DPI, max 3 pages, timeout-guarded) ONLY for scanned/image PDFs
    """
    t0 = time.perf_counter()
    result = ExtractedPDFContent(ocr_available=is_ocr_available())

    if not pdf_bytes or b"%PDF-" not in pdf_bytes[:1024]:
        result.errors.append("Uploaded file is not a valid PDF document.")
        return result
    pdf_offset = pdf_bytes.find(b"%PDF-")
    if pdf_offset > 0:
        pdf_bytes = pdf_bytes[pdf_offset:]

    # Step 1: Fast PyMuPDF pass
    try:
        m_tables, m_text, m_pages = _extract_with_pymupdf(pdf_bytes)
        result.tables.extend(m_tables)
        result.text_by_page = m_text
        result.full_text = "\n\n".join(t for t in m_text if t).strip()
        result.pages_processed = m_pages
        result.extraction_method = "pymupdf"
        if m_pages > MAX_TABLE_PAGES:
            result.warnings.append(
                f"PDF has {m_pages} pages; scanned the first {MAX_TABLE_PAGES} pages for fast extraction."
            )
    except Exception as exc:
        logger.warning("PyMuPDF extraction error: %s", exc)
        result.warnings.append(f"PyMuPDF encountered an issue; tried pdfplumber fallback ({exc}).")

    meaningful_chars = len("".join(result.full_text.split()))

    # Step 2: Run pdfplumber ONLY when PyMuPDF found no tables AND the PDF has selectable text
    # (Skip pdfplumber completely on scanned image PDFs — saves 5–20 seconds on Render Free!)
    if not result.tables and meaningful_chars >= 40:
        try:
            p_tables, p_text, p_pages = _extract_with_pdfplumber(pdf_bytes)
            if result.pages_processed == 0:
                result.pages_processed = p_pages
            if p_tables:
                result.tables.extend(p_tables)
                result.extraction_method = "pdfplumber"
            joined_plumber = "\n\n".join(t for t in p_text if t).strip()
            if len(joined_plumber) > len(result.full_text):
                result.text_by_page = p_text
                result.full_text = joined_plumber
        except Exception as exc:
            logger.warning("pdfplumber fallback error: %s", exc)
            result.warnings.append(f"pdfplumber fallback encountered an issue ({exc}).")

    # Step 3: Scanned/image PDF -> bounded Tesseract OCR fallback
    meaningful_chars = len("".join(result.full_text.split()))
    if meaningful_chars < 40 and not result.tables:
        ocr_text, ocr_warnings = ocr_pdf_bytes(pdf_bytes, dpi=150, max_pages=3)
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

    result.elapsed_ms = int((time.perf_counter() - t0) * 1000)
    logger.info(
        "PDF extracted in %d ms (method=%s, pages=%d, tables=%d, chars=%d, ocr=%s)",
        result.elapsed_ms,
        result.extraction_method,
        result.pages_processed,
        len(result.tables),
        len(result.full_text),
        result.ocr_used,
    )
    return result
