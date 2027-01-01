from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.auth import get_current_user, require_super_admin
from backend.database import get_db
from backend.models import (
    ChallengeCompletion,
    GardenActivityLog,
    GardenChallenge,
    TimeCapsule,
    User,
)
from backend.services.festival_garden_service import (
    _csv_set,
    _to_csv,
    apply_garden_xp,
    get_grow_rules,
    get_or_create_garden,
    save_grow_rules,
    serialize_garden,
)
from backend.utils.time_utils import today_iso

router = APIRouter(prefix="/api/garden", tags=["Grow With Time"])


class GardenActionRequest(BaseModel):
    action: str = Field(pattern=r"^(checkin|goal|assignment|attendance)$")
    note: str = Field(default="", max_length=160)


class GardenCustomizeRequest(BaseModel):
    plant_type: str | None = Field(default=None, max_length=32)
    plant_name: str | None = Field(default=None, min_length=1, max_length=60)
    garden_style: str | None = Field(default=None, max_length=32)


class TimeCapsuleCreateRequest(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    message: str = Field(min_length=1, max_length=2000)
    unlock_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")


class ChallengeCreateRequest(BaseModel):
    title: str = Field(min_length=2, max_length=140)
    description: str = Field(default="", max_length=500)
    xp_reward: int = Field(default=35, ge=5, le=500)
    badge_key: str = Field(default="", max_length=64)
    due_date: str = Field(default="", max_length=10)
    is_active: bool = True


@router.get("/me")
def get_my_garden(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return serialize_garden(db, current_user)


@router.post("/action")
def do_garden_action(
    payload: GardenActionRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    rules = get_grow_rules(db)
    if not rules.get("enabled", True):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Grow With Time is currently paused by Super Admin.")
    res = apply_garden_xp(db, current_user, action=payload.action, note=payload.note)
    return {**res, "garden": serialize_garden(db, current_user)}


@router.put("/customize")
def customize_my_garden(
    payload: GardenCustomizeRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    g = get_or_create_garden(db, current_user)
    if payload.plant_type:
        p = payload.plant_type.strip().lower()
        unlocked = _csv_set(g.unlocked_plants)
        if p in unlocked:
            g.plant_type = p
    if payload.plant_name:
        g.plant_name = payload.plant_name.strip()
    if payload.garden_style in {"meadow", "zen", "twilight", "campus"}:
        g.garden_style = payload.garden_style
    db.commit()
    return serialize_garden(db, current_user)


@router.post("/challenges/{challenge_id}/complete")
def complete_challenge(
    challenge_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    ch = db.get(GardenChallenge, challenge_id)
    if not ch or not ch.is_active:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Challenge not found.")
    done = db.execute(
        select(ChallengeCompletion).where(
            ChallengeCompletion.user_id == current_user.id,
            ChallengeCompletion.challenge_id == challenge_id,
        )
    ).scalar_one_or_none()
    if done:
        return {"status": "already_completed", "message": "Challenge already completed."}

    g = get_or_create_garden(db, current_user)
    g.xp += int(ch.xp_reward)
    if ch.badge_key:
        badges = _csv_set(g.badges)
        badges.add(ch.badge_key)
        g.badges = _to_csv(badges)
    db.add(ChallengeCompletion(user_id=current_user.id, challenge_id=challenge_id))
    db.add(GardenActivityLog(user_id=current_user.id, action="challenge", xp_delta=int(ch.xp_reward), note=ch.title[:160]))
    db.commit()
    return {"status": "completed", "xp_awarded": int(ch.xp_reward), "garden": serialize_garden(db, current_user)}


# --- Future Me Time Capsule (STRICTLY OWNER-PRIVATE — ZERO ADMIN ACCESS!) ---
@router.get("/capsules")
def list_my_capsules(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    today = today_iso("Asia/Kolkata")
    rows = (
        db.execute(
            select(TimeCapsule)
            .where(TimeCapsule.user_id == current_user.id)
            .order_by(TimeCapsule.unlock_date.asc(), TimeCapsule.id.desc())
        )
        .scalars()
        .all()
    )
    out: list[dict[str, Any]] = []
    dirty = False
    for c in rows:
        is_unlocked = c.unlock_date <= today
        if is_unlocked and c.opened_at is None:
            c.opened_at = datetime.now(timezone.utc)
            dirty = True
        out.append({
            "id": c.id,
            "title": c.title,
            "unlock_date": c.unlock_date,
            "is_unlocked": is_unlocked,
            # NEVER leak locked message text before unlock_date!
            "message": c.message if is_unlocked else "",
            "created_at": c.created_at.isoformat() if c.created_at else "",
        })
    if dirty:
        db.commit()
    return out


@router.post("/capsules", status_code=status.HTTP_201_CREATED)
def create_my_capsule(
    payload: TimeCapsuleCreateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    today = today_iso("Asia/Kolkata")
    if payload.unlock_date < today:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Unlock date must be today or in the future.")
    c = TimeCapsule(
        user_id=current_user.id,
        title=payload.title.strip(),
        message=payload.message.strip(),
        unlock_date=payload.unlock_date,
    )
    db.add(c)
    db.commit()
    db.refresh(c)
    is_unlocked = c.unlock_date <= today
    return {
        "id": c.id,
        "title": c.title,
        "unlock_date": c.unlock_date,
        "is_unlocked": is_unlocked,
        "message": c.message if is_unlocked else "",
        "created_at": c.created_at.isoformat() if c.created_at else "",
    }


@router.delete("/capsules/{capsule_id}")
def delete_my_capsule(
    capsule_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    c = db.execute(
        select(TimeCapsule).where(TimeCapsule.id == capsule_id, TimeCapsule.user_id == current_user.id)
    ).scalar_one_or_none()
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Time capsule not found.")
    db.delete(c)
    db.commit()
    return {"status": "deleted", "id": capsule_id}


# --- Super Admin Grow With Time Controls (Rules & Challenges ONLY; NO Time Capsule access!) ---
@router.get("/admin/rules")
def admin_get_grow_rules(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return get_grow_rules(db)


@router.put("/admin/rules")
def admin_update_grow_rules(
    payload: dict[str, Any],
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return save_grow_rules(db, payload)


@router.get("/admin/challenges")
def admin_list_challenges(
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = db.execute(select(GardenChallenge).order_by(GardenChallenge.id.desc())).scalars().all()
    return [
        {
            "id": r.id,
            "title": r.title,
            "description": r.description,
            "xp_reward": r.xp_reward,
            "badge_key": r.badge_key,
            "due_date": r.due_date,
            "is_active": bool(r.is_active),
        }
        for r in rows
    ]


@router.post("/admin/challenges", status_code=status.HTTP_201_CREATED)
def admin_create_challenge(
    payload: ChallengeCreateRequest,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    ch = GardenChallenge(
        title=payload.title.strip(),
        description=payload.description.strip(),
        xp_reward=payload.xp_reward,
        badge_key=payload.badge_key.strip(),
        due_date=payload.due_date.strip(),
        is_active=payload.is_active,
    )
    db.add(ch)
    db.commit()
    db.refresh(ch)
    return {
        "id": ch.id,
        "title": ch.title,
        "description": ch.description,
        "xp_reward": ch.xp_reward,
        "badge_key": ch.badge_key,
        "due_date": ch.due_date,
        "is_active": bool(ch.is_active),
    }


@router.delete("/admin/challenges/{challenge_id}")
def admin_delete_challenge(
    challenge_id: int,
    _admin: User = Depends(require_super_admin),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    ch = db.get(GardenChallenge, challenge_id)
    if not ch:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Challenge not found.")
    db.delete(ch)
    db.commit()
    return {"status": "deleted", "id": challenge_id}
