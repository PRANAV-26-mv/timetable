from __future__ import annotations

import json
import secrets
from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from fastapi.concurrency import run_in_threadpool
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from backend.auth import get_current_user
from backend.config import get_settings
from backend.database import get_db
from backend.models import Timetable, TimetableClass, UploadDraft, User
from backend.schemas import ConfirmUploadRequest, TimetableSummary, UploadExtractResponse
from backend.services.excel_extractor import extract_csv_content, extract_xlsx_content
from backend.services.pdf_extractor import extract_pdf_content
from backend.services.timetable_parser import parse_timetable_content
from backend.utils.time_utils import hhmm_to_minutes
from backend.utils.validators import (
    SUPPORTED_UPLOAD_EXTENSIONS,
    get_upload_extension,
    sanitize_filename,
    validate_pdf_header,
    validate_xlsx_header,
)

router = APIRouter(prefix="/api/upload", tags=["Timetable Upload & Extraction"])


@router.post("/extract", response_model=UploadExtractResponse)
async def upload_and_extract_timetable(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> UploadExtractResponse:
    settings = get_settings()
    orig_name = file.filename or "timetable.pdf"
    ext = get_upload_extension(orig_name)
    if ext not in SUPPORTED_UPLOAD_EXTENSIONS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Unsupported file type. Please upload a PDF (.pdf), Excel (.xlsx), or CSV (.csv) timetable.",
        )

    safe_name = sanitize_filename(orig_name)
    file_bytes = await file.read()
    max_bytes = settings.max_upload_size_mb * 1024 * 1024
    if len(file_bytes) == 0:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="The uploaded file is empty.")
    if len(file_bytes) > max_bytes:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail=f"File exceeds the {settings.max_upload_size_mb} MB upload limit.",
        )

    if ext == ".pdf" and not validate_pdf_header(file_bytes):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The uploaded file does not appear to be a valid PDF document.",
        )
    if ext == ".xlsx" and not validate_xlsx_header(file_bytes):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The uploaded file does not appear to be a valid Excel (.xlsx) workbook.",
        )

    # Persist copy safely without failing extraction if ephemeral disk is tight
    token = secrets.token_urlsafe(24)
    try:
        if len(file_bytes) <= 5 * 1024 * 1024:
            stored_path = Path(settings.uploads_dir) / f"u{current_user.id}_{token[:10]}_{safe_name}"
            await run_in_threadpool(stored_path.write_bytes, file_bytes)
    except OSError:
        pass

    # Dispatch to the right fast extractor inside a worker thread
    if ext == ".xlsx":
        content = await run_in_threadpool(extract_xlsx_content, file_bytes)
    elif ext == ".csv":
        content = await run_in_threadpool(extract_csv_content, file_bytes)
    else:
        content = await run_in_threadpool(extract_pdf_content, file_bytes)

    parsed = await run_in_threadpool(parse_timetable_content, content)

    draft = UploadDraft(
        token=token,
        user_id=current_user.id,
        filename=safe_name,
        extraction_method=content.extraction_method,
        extracted_json=json.dumps(parsed.classes, ensure_ascii=False),
    )
    db.add(draft)
    db.commit()

    return UploadExtractResponse(
        draft_token=token,
        filename=safe_name,
        extraction_method=content.extraction_method,
        layout_detected=parsed.layout_detected,
        ocr_used=content.ocr_used,
        ocr_available=content.ocr_available,
        ai_used=parsed.ai_used,
        pages_processed=content.pages_processed,
        classes=parsed.classes,
        warnings=parsed.warnings,
        errors=parsed.errors,
        detected_days=parsed.detected_days,
        raw_preview=(content.full_text or "")[:2000],
    )


@router.post("/confirm", response_model=TimetableSummary, status_code=status.HTTP_201_CREATED)
def confirm_and_save_timetable(
    payload: ConfirmUploadRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> TimetableSummary:
    draft = db.execute(
        select(UploadDraft).where(
            UploadDraft.token == payload.draft_token,
            UploadDraft.user_id == current_user.id,
        )
    ).scalar_one_or_none()
    if not draft:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Upload verification session expired or not found. Please upload the file again.",
        )

    if not payload.classes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one class must be present before saving the timetable.",
        )

    for idx, cls in enumerate(payload.classes, start=1):
        s_min = hhmm_to_minutes(cls.start_time)
        e_min = hhmm_to_minutes(cls.end_time)
        if s_min < 0 or e_min < 0 or e_min <= s_min:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"Row {idx} ('{cls.subject}'): end time ({cls.end_time}) must be after start time ({cls.start_time}).",
            )

    max_ver = db.execute(
        select(func.coalesce(func.max(Timetable.version), 0)).where(Timetable.user_id == current_user.id)
    ).scalar_one()

    if payload.replace_existing:
        existing_active = db.execute(
            select(Timetable).where(Timetable.user_id == current_user.id, Timetable.is_active.is_(True))
        ).scalars().all()
        for tt in existing_active:
            tt.is_active = False

    new_tt = Timetable(
        user_id=current_user.id,
        filename=draft.filename,
        version=int(max_ver) + 1,
        is_active=True,
        extraction_method=draft.extraction_method,
        notes=payload.notes.strip(),
    )
    db.add(new_tt)
    db.flush()

    for cls in payload.classes:
        db.add(
            TimetableClass(
                timetable_id=new_tt.id,
                day=cls.day,
                class_date=(cls.class_date or "").strip(),
                subject=cls.subject.strip(),
                subject_code=cls.subject_code.strip(),
                start_time=cls.start_time,
                end_time=cls.end_time,
                classroom=cls.classroom.strip(),
                faculty=cls.faculty.strip(),
                class_type=cls.class_type.strip() or "lecture",
                is_free=cls.is_free or cls.class_type in {"break", "free"},
            )
        )

    db.delete(draft)
    db.commit()
    db.refresh(new_tt)

    return TimetableSummary(
        id=new_tt.id,
        filename=new_tt.filename,
        uploaded_at=new_tt.uploaded_at,
        version=new_tt.version,
        is_active=new_tt.is_active,
        extraction_method=new_tt.extraction_method,
        notes=new_tt.notes,
        class_count=len(payload.classes),
    )
