from __future__ import annotations

import base64
from typing import Any

from fastapi import APIRouter, Depends, File, HTTPException, Response, UploadFile, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.auth import get_current_user, require_super_admin
from backend.database import get_db
from backend.models import (
    FestivalBannerBlob,
    FestivalConfig,
    FestivalGiftClaim,
    GardenActivityLog,
    User,
)
from backend.services.festival_garden_service import (
    ALLOWED_EFFECTS,
    ALLOWED_FESTIVAL_CATEGORIES,
    ALLOWED_GARDEN_DECOR,
    _csv_set,
    _to_csv,
    get_active_festival,
    get_or_create_garden,
    is_festival_mode_enabled,
    seed_default_festivals_if_empty,
    serialize_festival,
    set_festival_mode_enabled,
    slugify,
)
from backend.utils.time_utils import today_iso

router = APIRouter(prefix="/api/festivals", tags=["Festival Mode"])

MAX_BANNER_BYTES = 10_000_000  # 10 MB upload limit; auto-compressed to crisp WebP in DB


class FestivalCreateUpdate(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    category: str = Field(default="custom", max_length=32)
    is_enabled: bool = True
    start_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    end_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    priority: int = Field(default=10, ge=0, le=999)
    primary_color: str = Field(default="#1A103B", max_length=16)
    secondary_color: str = Field(default="#4833B5", max_length=16)
    accent_color: str = Field(default="#FFD670", max_length=16)
    wish_title: str = Field(min_length=1, max_length=160)
    wish_message: str = Field(default="", max_length=500)
    greeting_card_body: str = Field(default="", max_length=1000)
    notification_title: str = Field(default="", max_length=160)
    notification_body: str = Field(default="", max_length=400)
    effect_type: str = Field(default="fireworks", max_length=24)
    banner_url: str = Field(default="", max_length=500)
    show_countdown: bool = True
    gift_enabled: bool = True
    gift_title: str = Field(default="Surprise Festival Gift", max_length=120)
    gift_reward_xp: int = Field(default=50, ge=0, le=500)
    gift_reward_badge: str = Field(default="", max_length=64)
    gift_reward_theme: str = Field(default="", max_length=32)
    garden_decor: str = Field(default="lights", max_length=32)


class FestivalModeToggle(BaseModel):
    enabled: bool


@router.get("/active")
def get_active_festival_endpoint(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return {
        "mode_enabled": is_festival_mode_enabled(db),
        "today_iso": today_iso("Asia/Kolkata"),
        "festival": get_active_festival(db, current_user),
    }


@router.get("/{festival_id}/banner")
def get_festival_banner(festival_id: int, db: Session = Depends(get_db)) -> Response:
    blob = db.get(FestivalBannerBlob, festival_id)
    if not blob:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No banner uploaded.")
    raw = base64.b64decode(blob.data_base64.encode("ascii"))
    return Response(
        content=raw,
        media_type=blob.content_type,
        headers={"Cache-Control": "public, max-age=3600"},
    )


@router.post("/{festival_id}/claim-gift")
def claim_festival_gift(
    festival_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    fest = db.get(FestivalConfig, festival_id)
    if not fest or not fest.is_enabled or not fest.gift_enabled:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Gift box not available.")
    existing = db.execute(
        select(FestivalGiftClaim).where(
            FestivalGiftClaim.user_id == current_user.id,
            FestivalGiftClaim.festival_id == festival_id,
        )
    ).scalar_one_or_none()
    if existing:
        return {"status": "already_claimed", "message": "Gift box already opened!"}

    garden = get_or_create_garden(db, current_user)
    garden.xp += int(fest.gift_reward_xp)
    if fest.gift_reward_badge:
        badges = _csv_set(garden.badges)
        badges.add(fest.gift_reward_badge)
        garden.badges = _to_csv(badges)
    if fest.gift_reward_theme:
        themes = _csv_set(garden.unlocked_themes)
        themes.add(fest.gift_reward_theme)
        garden.unlocked_themes = _to_csv(themes)

    db.add(FestivalGiftClaim(user_id=current_user.id, festival_id=festival_id))
    db.add(
        GardenActivityLog(
            user_id=current_user.id,
            action="gift",
            xp_delta=int(fest.gift_reward_xp),
            note=f"{fest.name} Gift Box",
        )
    )
    db.commit()
    return {
        "status": "claimed",
        "gift_title": fest.gift_title,
        "xp_awarded": int(fest.gift_reward_xp),
        "badge_awarded": fest.gift_reward_badge,
        "theme_unlocked": fest.gift_reward_theme,
        "new_xp": garden.xp,
    }


# --- Super Admin Festival Mode Management ---
@router.get("/admin/all")
def admin_list_festivals(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    seed_default_festivals_if_empty(db)
    rows = db.execute(select(FestivalConfig).order_by(FestivalConfig.start_date.desc(), FestivalConfig.priority.desc())).scalars().all()
    return {
        "mode_enabled": is_festival_mode_enabled(db),
        "today_iso": today_iso("Asia/Kolkata"),
        "festivals": [serialize_festival(f) for f in rows],
    }


@router.put("/admin/mode")
def admin_toggle_festival_mode(
    payload: FestivalModeToggle,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return {"mode_enabled": set_festival_mode_enabled(db, payload.enabled)}


def _validate_festival_fields(payload: FestivalCreateUpdate) -> tuple[str, str, str]:
    if payload.end_date < payload.start_date:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="End date must be on or after start date.")
    cat = payload.category.strip().lower()
    if cat not in ALLOWED_FESTIVAL_CATEGORIES:
        cat = "custom"
    eff = payload.effect_type.strip().lower()
    if eff not in ALLOWED_EFFECTS:
        eff = "sparkles"
    decor = payload.garden_decor.strip().lower()
    if decor not in ALLOWED_GARDEN_DECOR:
        decor = "none"
    return cat, eff, decor


@router.post("/admin", status_code=status.HTTP_201_CREATED)
def admin_create_festival(
    payload: FestivalCreateUpdate,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    cat, eff, decor = _validate_festival_fields(payload)
    base_slug = slugify(payload.name)
    slug = base_slug
    idx = 2
    while db.execute(select(FestivalConfig.id).where(FestivalConfig.slug == slug)).scalar_one_or_none() is not None:
        slug = f"{base_slug}-{idx}"
        idx += 1

    fest = FestivalConfig(
        name=payload.name.strip(),
        slug=slug,
        category=cat,
        is_enabled=payload.is_enabled,
        start_date=payload.start_date,
        end_date=payload.end_date,
        priority=payload.priority,
        primary_color=payload.primary_color,
        secondary_color=payload.secondary_color,
        accent_color=payload.accent_color,
        wish_title=payload.wish_title.strip(),
        wish_message=payload.wish_message.strip(),
        greeting_card_body=payload.greeting_card_body.strip(),
        notification_title=payload.notification_title.strip(),
        notification_body=payload.notification_body.strip(),
        effect_type=eff,
        banner_url=payload.banner_url.strip(),
        show_countdown=payload.show_countdown,
        gift_enabled=payload.gift_enabled,
        gift_title=payload.gift_title.strip(),
        gift_reward_xp=payload.gift_reward_xp,
        gift_reward_badge=payload.gift_reward_badge.strip(),
        gift_reward_theme=payload.gift_reward_theme.strip(),
        garden_decor=decor,
    )
    db.add(fest)
    db.commit()
    db.refresh(fest)
    return serialize_festival(fest)


@router.put("/admin/{festival_id}")
def admin_update_festival(
    festival_id: int,
    payload: FestivalCreateUpdate,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    fest = db.get(FestivalConfig, festival_id)
    if not fest:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Festival not found.")
    cat, eff, decor = _validate_festival_fields(payload)
    fest.name = payload.name.strip()
    fest.category = cat
    fest.is_enabled = payload.is_enabled
    fest.start_date = payload.start_date
    fest.end_date = payload.end_date
    fest.priority = payload.priority
    fest.primary_color = payload.primary_color
    fest.secondary_color = payload.secondary_color
    fest.accent_color = payload.accent_color
    fest.wish_title = payload.wish_title.strip()
    fest.wish_message = payload.wish_message.strip()
    fest.greeting_card_body = payload.greeting_card_body.strip()
    fest.notification_title = payload.notification_title.strip()
    fest.notification_body = payload.notification_body.strip()
    fest.effect_type = eff
    if payload.banner_url.strip():
        fest.banner_url = payload.banner_url.strip()
    fest.show_countdown = payload.show_countdown
    fest.gift_enabled = payload.gift_enabled
    fest.gift_title = payload.gift_title.strip()
    fest.gift_reward_xp = payload.gift_reward_xp
    fest.gift_reward_badge = payload.gift_reward_badge.strip()
    fest.gift_reward_theme = payload.gift_reward_theme.strip()
    fest.garden_decor = decor
    db.commit()
    db.refresh(fest)
    return serialize_festival(fest)


@router.delete("/admin/{festival_id}")
def admin_delete_festival(
    festival_id: int,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    fest = db.get(FestivalConfig, festival_id)
    if not fest:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Festival not found.")
    db.delete(fest)
    db.commit()
    return {"status": "deleted", "id": festival_id}


@router.post("/admin/{festival_id}/banner")
async def admin_upload_festival_banner(
    festival_id: int,
    file: UploadFile = File(...),
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    import io
    from pathlib import Path

    fest = db.get(FestivalConfig, festival_id)
    if not fest:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Festival not found.")

    raw = await file.read()
    if not raw:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Uploaded image file is empty.")
    if len(raw) > MAX_BANNER_BYTES:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Image too large (max 10 MB).")

    # Detect & validate real image bytes (handles Flutter's application/octet-stream MIME cleanly!)
    ext = Path(file.filename or "").suffix.lower()
    ctype_in = (file.content_type or "").lower()
    stored_ctype = "image/webp"
    stored_bytes = raw
    try:
        from PIL import Image, ImageOps

        img = Image.open(io.BytesIO(raw))
        img = ImageOps.exif_transpose(img)
        if img.mode in ("RGBA", "LA", "P"):
            img = img.convert("RGBA")
        else:
            img = img.convert("RGB")
        img.thumbnail((1280, 1280), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        img.save(buf, format="WEBP", quality=82, method=4)
        stored_bytes = buf.getvalue()
        stored_ctype = "image/webp"
    except Exception as exc:
        if ext in {".png", ".jpg", ".jpeg", ".webp"} or ctype_in in {"image/png", "image/jpeg", "image/jpg", "image/webp"}:
            stored_ctype = "image/png" if ext == ".png" else ("image/webp" if ext == ".webp" else "image/jpeg")
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Please upload a valid PNG, JPEG, or WebP image.",
            ) from exc

    b64 = base64.b64encode(stored_bytes).decode("ascii")
    existing = db.get(FestivalBannerBlob, festival_id)
    if existing:
        existing.content_type = stored_ctype
        existing.data_base64 = b64
    else:
        db.add(
            FestivalBannerBlob(
                festival_id=festival_id,
                content_type=stored_ctype,
                data_base64=b64,
            )
        )
    # Cache-busting query string ensures APK & browser immediately show newly replaced banners
    import time

    fest.banner_url = f"/api/festivals/{festival_id}/banner?v={int(time.time())}"
    db.commit()
    return {"status": "uploaded", "banner_url": fest.banner_url, "size_bytes": len(stored_bytes)}
