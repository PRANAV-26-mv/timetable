from __future__ import annotations

import csv
import io
import logging
import time

from backend.services.pdf_extractor import ExtractedPDFContent

logger = logging.getLogger(__name__)


def _cell_str(value: object) -> str:
    if value is None:
        return ""
    if hasattr(value, "year") and hasattr(value, "month") and hasattr(value, "day"):
        try:
            # Excel date / datetime cell -> unambiguous ISO YYYY-MM-DD
            return value.strftime("%Y-%m-%d")
        except Exception:
            pass
    if hasattr(value, "strftime"):
        try:
            return value.strftime("%H:%M")
        except Exception:
            pass
    text = str(value).strip()
    lines = [ln.strip() for ln in text.replace("\r", "\n").split("\n") if ln.strip()]
    return " \n ".join(lines)


def extract_xlsx_content(file_bytes: bytes) -> ExtractedPDFContent:
    """
    Extract timetable grids/lists directly from an Excel (.xlsx) workbook using openpyxl.
    Properly expands merged cells so multi-period labs, day headers, and break columns
    map cleanly into the timetable parser.
    """
    t0 = time.perf_counter()
    result = ExtractedPDFContent(extraction_method="excel_xlsx", ocr_available=False)

    try:
        import openpyxl
    except ImportError as exc:
        result.errors.append(f"Excel support requires openpyxl ({exc}).")
        return result

    try:
        wb = openpyxl.load_workbook(io.BytesIO(file_bytes), data_only=True, read_only=False)
    except Exception as exc:
        logger.warning("Failed to open XLSX file: %s", exc)
        result.errors.append(f"Could not read Excel file (.xlsx): {exc}")
        return result

    text_chunks: list[str] = []
    sheet_count = 0

    try:
        for sheet_name in wb.sheetnames:
            ws = wb[sheet_name]
            max_row = min(ws.max_row or 0, 500)
            max_col = min(ws.max_column or 0, 60)
            if max_row < 2 or max_col < 2:
                continue

            sheet_count += 1
            grid: list[list[str]] = [
                [_cell_str(ws.cell(row=r, column=c).value) for c in range(1, max_col + 1)]
                for r in range(1, max_row + 1)
            ]

            # Expand merged cells into every covered cell (critical for college Excel timetables!)
            for merged_range in ws.merged_cells.ranges:
                r1, c1, r2, c2 = (
                    merged_range.min_row,
                    merged_range.min_col,
                    min(merged_range.max_row, max_row),
                    min(merged_range.max_col, max_col),
                )
                if r1 > max_row or c1 > max_col:
                    continue
                master_val = grid[r1 - 1][c1 - 1]
                if not master_val:
                    continue
                for r in range(r1 - 1, r2):
                    for c in range(c1 - 1, c2):
                        if not grid[r][c]:
                            grid[r][c] = master_val

            # Drop completely empty rows
            non_empty_rows = [row for row in grid if any(cell.strip() for cell in row)]
            if len(non_empty_rows) >= 2:
                result.tables.append(non_empty_rows)
                preview_lines = [f"=== Sheet: {sheet_name} ==="]
                for row in non_empty_rows[:40]:
                    joined = " | ".join(cell.replace("\n", " ") for cell in row if cell.strip())
                    if joined:
                        preview_lines.append(joined)
                text_chunks.append("\n".join(preview_lines))
    finally:
        wb.close()

    result.pages_processed = max(sheet_count, 1)
    result.full_text = "\n\n".join(text_chunks).strip()
    result.text_by_page = text_chunks
    result.elapsed_ms = int((time.perf_counter() - t0) * 1000)

    if not result.tables:
        result.errors.append("No usable timetable rows were found in the uploaded Excel workbook.")

    return result


def extract_csv_content(file_bytes: bytes) -> ExtractedPDFContent:
    """Extract timetable rows directly from a UTF-8/Latin-1 CSV file."""
    t0 = time.perf_counter()
    result = ExtractedPDFContent(extraction_method="csv", pages_processed=1, ocr_available=False)

    decoded = ""
    for enc in ("utf-8-sig", "utf-8", "cp1252", "latin-1"):
        try:
            decoded = file_bytes.decode(enc)
            break
        except UnicodeDecodeError:
            continue

    if not decoded.strip():
        result.errors.append("The uploaded CSV file is empty.")
        return result

    reader = csv.reader(io.StringIO(decoded))
    rows: list[list[str]] = []
    for raw_row in reader:
        cleaned = [_cell_str(cell) for cell in raw_row]
        if any(cleaned):
            rows.append(cleaned)
        if len(rows) >= 500:
            break

    if len(rows) >= 2:
        result.tables.append(rows)
        result.full_text = "\n".join(" | ".join(c.replace("\n", " ") for c in r if c.strip()) for r in rows[:40])
        result.text_by_page = [result.full_text]
    else:
        result.errors.append("CSV file must contain at least a header row and one data row.")

    result.elapsed_ms = int((time.perf_counter() - t0) * 1000)
    return result
