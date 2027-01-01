from __future__ import annotations

import json
import re
from datetime import date, datetime, timedelta, timezone
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from backend.models import (
    ChallengeCompletion,
    FestivalConfig,
    FestivalGiftClaim,
    GardenActivityLog,
    GardenChallenge,
    StudentGarden,
    SystemControl,
    User,
)
from backend.utils.time_utils import today_iso

GROW_RULES_KEY = "grow_with_time_rules_json"
FESTIVAL_MODE_KEY = "festival_mode_enabled"

ALLOWED_FESTIVAL_CATEGORIES = (
    "new_year",
    "onam",
    "christmas",
    "diwali",
    "eid",
    "college_fest",
    "birthday",
    "academic",
    "custom",
)

ALLOWED_EFFECTS = (
    "fireworks",
    "confetti",
    "snow",
    "petals",
    "lanterns",
    "sparkles",
    "none",
)

ALLOWED_GARDEN_DECOR = (
    "none",
    "lights",
    "pookalam",
    "tree",
    "diyas",
    "crescent",
    "bunting",
    "balloons",
)

STAGE_NAMES = ("Seed", "Sprout", "Plant", "Tree", "Blossoming Tree")

DEFAULT_GROW_RULES: dict[str, Any] = {
    "enabled": True,
    "checkin_xp": 15,
    "goal_xp": 25,
    "assignment_xp": 30,
    "attendance_xp": 10,
    "stage_thresholds": [0, 50, 150, 350, 700],
    "streak_bonus_every": 7,
    "streak_bonus_xp": 40,
}

MOTIVATIONAL_QUOTES = (
    "Small daily progress grows into an unshakeable forest.",
    "Every completed class waters your future self.",
    "Consistency beats intensity — keep your streak blooming!",
    "One goal today brings your blossoming tree closer.",
    "Steady roots make strong semesters.",
)

PLANT_UNLOCK_BY_STAGE = {
    0: "cherry",
    1: "lotus",
    2: "sunflower",
    3: "oak",
    4: "bonsai",
}


def slugify(text: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", (text or "festival").strip().lower()).strip("-")
    return s[:72] or "festival"


def _csv_set(raw: str | None) -> set[str]:
    return {x.strip() for x in (raw or "").split(",") if x.strip()}


def _to_csv(items: set[str]) -> str:
    return ",".join(sorted(items))


def is_festival_mode_enabled(db: Session) -> bool:
    row = db.execute(select(SystemControl).where(SystemControl.key == FESTIVAL_MODE_KEY)).scalar_one_or_none()
    if row is None:
        return True
    return row.value.strip().lower() == "true"


def set_festival_mode_enabled(db: Session, enabled: bool) -> bool:
    row = db.execute(select(SystemControl).where(SystemControl.key == FESTIVAL_MODE_KEY)).scalar_one_or_none()
    val = "true" if enabled else "false"
    if row:
        row.value = val
    else:
        db.add(SystemControl(key=FESTIVAL_MODE_KEY, value=val))
    db.commit()
    return enabled


def get_grow_rules(db: Session) -> dict[str, Any]:
    row = db.execute(select(SystemControl).where(SystemControl.key == GROW_RULES_KEY)).scalar_one_or_none()
    rules = json.loads(json.dumps(DEFAULT_GROW_RULES))
    if row and row.value:
        try:
            saved = json.loads(row.value)
            if isinstance(saved, dict):
                for k in ("enabled", "checkin_xp", "goal_xp", "assignment_xp", "attendance_xp", "streak_bonus_every", "streak_bonus_xp"):
                    if k in saved:
                        rules[k] = saved[k]
                th = saved.get("stage_thresholds")
                if isinstance(th, list) and len(th) == 5:
                    rules["stage_thresholds"] = [max(0, int(x)) for x in th]
        except Exception:
            pass
    return rules


def save_grow_rules(db: Session, updates: dict[str, Any]) -> dict[str, Any]:
    cur = get_grow_rules(db)
    if "enabled" in updates:
        cur["enabled"] = bool(updates["enabled"])
    for k in ("checkin_xp", "goal_xp", "assignment_xp", "attendance_xp", "streak_bonus_every", "streak_bonus_xp"):
        if k in updates:
            try:
                cur[k] = max(1, min(500, int(updates[k])))
            except (TypeError, ValueError):
                pass
    if isinstance(updates.get("stage_thresholds"), list) and len(updates["stage_thresholds"]) == 5:
        try:
            vals = sorted(max(0, int(x)) for x in updates["stage_thresholds"])
            vals[0] = 0
            cur["stage_thresholds"] = vals
        except (TypeError, ValueError):
            pass

    encoded = json.dumps(cur)
    row = db.execute(select(SystemControl).where(SystemControl.key == GROW_RULES_KEY)).scalar_one_or_none()
    if row:
        row.value = encoded
    else:
        db.add(SystemControl(key=GROW_RULES_KEY, value=encoded))
    db.commit()
    return cur


def seed_default_festivals_if_empty(db: Session) -> None:
    """Seed a clean New Year 2027 festival so Festival Mode works immediately out of the box."""
    existing = db.execute(select(FestivalConfig.id).limit(1)).scalar_one_or_none()
    if existing is not None:
        return
    db.add(
        FestivalConfig(
            name="New Year 2027",
            slug="new-year-2027",
            category="new_year",
            is_enabled=True,
            start_date="2026-12-31",
            end_date="2027-01-07",
            priority=100,
            primary_color="#1A103B",
            secondary_color="#4833B5",
            accent_color="#FFD670",
            wish_title="Happy New Year 2027! 🎉",
            wish_message="Fresh goals, clean schedules, and your brightest semester yet.",
            greeting_card_body="May 2027 bring calm mornings, sharp focus, top grades, and joyful memories on campus.",
            notification_title="Happy New Year 2027! ✨",
            notification_body="Open Daymark to unwrap your surprise New Year gift box!",
            effect_type="fireworks",
            banner_url="",
            show_countdown=True,
            gift_enabled=True,
            gift_title="New Year 2027 Gift Box",
            gift_reward_xp=50,
            gift_reward_badge="new_year_2027",
            gift_reward_theme="daymark",
            garden_decor="lights",
        )
    )
    db.commit()


def serialize_festival(f: FestivalConfig, *, gift_claimed: bool = False) -> dict[str, Any]:
    return {
        "id": f.id,
        "name": f.name,
        "slug": f.slug,
        "category": f.category,
        "is_enabled": bool(f.is_enabled),
        "start_date": f.start_date,
        "end_date": f.end_date,
        "priority": int(f.priority),
        "primary_color": f.primary_color,
        "secondary_color": f.secondary_color,
        "accent_color": f.accent_color,
        "wish_title": f.wish_title,
        "wish_message": f.wish_message,
        "greeting_card_body": f.greeting_card_body,
        "notification_title": f.notification_title,
        "notification_body": f.notification_body,
        "effect_type": f.effect_type,
        "banner_url": f.banner_url,
        "show_countdown": bool(f.show_countdown),
        "gift_enabled": bool(f.gift_enabled),
        "gift_title": f.gift_title,
        "gift_reward_xp": int(f.gift_reward_xp),
        "gift_reward_badge": f.gift_reward_badge,
        "gift_reward_theme": f.gift_reward_theme,
        "garden_decor": f.garden_decor,
        "gift_claimed": gift_claimed,
    }


def get_active_festival(db: Session, user: User | None = None) -> dict[str, Any] | None:
    seed_default_festivals_if_empty(db)
    if not is_festival_mode_enabled(db):
        return None
    today = today_iso("Asia/Kolkata")
    fest = (
        db.execute(
            select(FestivalConfig)
            .where(
                FestivalConfig.is_enabled.is_(True),
                FestivalConfig.start_date <= today,
                FestivalConfig.end_date >= today,
            )
            .order_by(FestivalConfig.priority.desc(), FestivalConfig.id.desc())
        )
        .scalars()
        .first()
    )
    if not fest:
        return None
    claimed = False
    if user is not None:
        claimed = (
            db.execute(
                select(FestivalGiftClaim.id).where(
                    FestivalGiftClaim.user_id == user.id,
                    FestivalGiftClaim.festival_id == fest.id,
                )
            ).scalar_one_or_none()
            is not None
        )
    return serialize_festival(fest, gift_claimed=claimed)


def get_or_create_garden(db: Session, user: User) -> StudentGarden:
    g = db.execute(select(StudentGarden).where(StudentGarden.user_id == user.id)).scalar_one_or_none()
    if g:
        return g
    g = StudentGarden(user_id=user.id, plant_type="cherry", plant_name="My Daymark Tree", garden_style="meadow")
    db.add(g)
    db.commit()
    db.refresh(g)
    return g


def compute_stage(xp: int, thresholds: list[int]) -> tuple[int, str, int, int, float]:
    stage_idx = 0
    for i, th in enumerate(thresholds):
        if xp >= th:
            stage_idx = i
    cur_floor = thresholds[stage_idx]
    if stage_idx >= len(thresholds) - 1:
        return stage_idx, STAGE_NAMES[stage_idx], cur_floor, cur_floor, 1.0
    next_cap = thresholds[stage_idx + 1]
    span = max(1, next_cap - cur_floor)
    return stage_idx, STAGE_NAMES[stage_idx], cur_floor, next_cap, min(1.0, max(0.0, (xp - cur_floor) / span))


def apply_garden_xp(
    db: Session,
    user: User,
    *,
    action: str,
    note: str = "",
) -> dict[str, Any]:
    rules = get_grow_rules(db)
    g = get_or_create_garden(db, user)
    today = today_iso("Asia/Kolkata")
    yesterday = (date.fromisoformat(today) - timedelta(days=1)).isoformat()

    xp_delta = 0
    unlocked_now: list[str] = []
    badge_set = _csv_set(g.badges)
    plant_set = _csv_set(g.unlocked_plants)
    old_stage, *_ = compute_stage(g.xp, rules["stage_thresholds"])

    if action == "checkin":
        if g.last_checkin_date == today:
            return {"status": "already_checked_in", "xp_delta": 0, "message": "Already watered your garden today!"}
        g.streak_days = g.streak_days + 1 if g.last_checkin_date == yesterday else 1
        g.last_checkin_date = today
        xp_delta = int(rules["checkin_xp"])
        if g.streak_days >= int(rules["streak_bonus_every"]) and g.streak_days % int(rules["streak_bonus_every"]) == 0:
            xp_delta += int(rules["streak_bonus_xp"])
            badge_set.add(f"streak_{g.streak_days}")
            unlocked_now.append(f"streak_{g.streak_days}")
    elif action == "goal":
        g.goals_completed += 1
        xp_delta = int(rules["goal_xp"])
        if g.goals_completed in (1, 5, 10, 25):
            b = f"goals_{g.goals_completed}"
            badge_set.add(b)
            unlocked_now.append(b)
    elif action == "assignment":
        g.assignments_completed += 1
        xp_delta = int(rules["assignment_xp"])
        if g.assignments_completed in (1, 5, 10):
            b = f"assignments_{g.assignments_completed}"
            badge_set.add(b)
            unlocked_now.append(b)
    elif action == "attendance":
        if g.last_attendance_date == today:
            return {"status": "already_logged", "xp_delta": 0, "message": "Attendance already logged today!"}
        g.last_attendance_date = today
        g.attendance_count += 1
        xp_delta = int(rules["attendance_xp"])
        if g.attendance_count in (5, 15, 30):
            b = f"attendance_{g.attendance_count}"
            badge_set.add(b)
            unlocked_now.append(b)
    else:
        raise ValueError("Unsupported garden action.")

    g.xp += xp_delta
    new_stage, new_name, *_ = compute_stage(g.xp, rules["stage_thresholds"])
    for st_i in range(0, new_stage + 1):
        p = PLANT_UNLOCK_BY_STAGE.get(st_i)
        if p:
            plant_set.add(p)
    if new_stage > old_stage:
        milestone_badge = f"stage_{new_stage + 1}"
        badge_set.add(milestone_badge)
        unlocked_now.append(milestone_badge)

    g.badges = _to_csv(badge_set)
    g.unlocked_plants = _to_csv(plant_set)
    db.add(GardenActivityLog(user_id=user.id, action=action, xp_delta=xp_delta, note=note[:160]))
    db.commit()
    db.refresh(g)
    return {
        "status": "ok",
        "xp_delta": xp_delta,
        "new_xp": g.xp,
        "streak_days": g.streak_days,
        "stage_index": new_stage,
        "stage_name": new_name,
        "leveled_up": new_stage > old_stage,
        "unlocked_badges": unlocked_now,
    }


def serialize_garden(db: Session, user: User) -> dict[str, Any]:
    rules = get_grow_rules(db)
    g = get_or_create_garden(db, user)
    today = today_iso("Asia/Kolkata")
    stage_idx, stage_name, floor_xp, next_xp, ratio = compute_stage(g.xp, rules["stage_thresholds"])
    active_fest = get_active_festival(db, user)

    challenges = db.execute(select(GardenChallenge).where(GardenChallenge.is_active.is_(True)).order_by(GardenChallenge.id.desc())).scalars().all()
    done_ids = {
        cid
        for (cid,) in db.execute(select(ChallengeCompletion.challenge_id).where(ChallengeCompletion.user_id == user.id)).all()
    }
    logs = (
        db.execute(
            select(GardenActivityLog)
            .where(GardenActivityLog.user_id == user.id)
            .order_by(GardenActivityLog.id.desc())
            .limit(12)
        )
        .scalars()
        .all()
    )
    quote = MOTIVATIONAL_QUOTES[(date.fromisoformat(today).toordinal() + user.id) % len(MOTIVATIONAL_QUOTES)]

    return {
        "enabled": bool(rules["enabled"]),
        "today_iso": today,
        "plant_type": g.plant_type,
        "plant_name": g.plant_name,
        "garden_style": g.garden_style,
        "xp": g.xp,
        "stage_index": stage_idx,
        "stage_name": stage_name,
        "stage_floor_xp": floor_xp,
        "next_stage_xp": next_xp,
        "stage_progress": round(ratio, 3),
        "streak_days": g.streak_days,
        "checked_in_today": g.last_checkin_date == today,
        "attendance_today": g.last_attendance_date == today,
        "goals_completed": g.goals_completed,
        "assignments_completed": g.assignments_completed,
        "attendance_count": g.attendance_count,
        "unlocked_plants": sorted(_csv_set(g.unlocked_plants)),
        "badges": sorted(_csv_set(g.badges)),
        "unlocked_themes": sorted(_csv_set(g.unlocked_themes)),
        "seasonal_decor": active_fest["garden_decor"] if active_fest else "none",
        "active_festival_name": active_fest["name"] if active_fest else "",
        "active_festival_accent": active_fest["accent_color"] if active_fest else "",
        "quote": quote,
        "rules": rules,
        "challenges": [
            {
                "id": ch.id,
                "title": ch.title,
                "description": ch.description,
                "xp_reward": ch.xp_reward,
                "badge_key": ch.badge_key,
                "due_date": ch.due_date,
                "completed": ch.id in done_ids,
            }
            for ch in challenges
        ],
        "recent_logs": [
            {
                "action": lg.action,
                "xp_delta": lg.xp_delta,
                "note": lg.note,
                "created_at": lg.created_at.isoformat() if lg.created_at else "",
            }
            for lg in logs
        ],
    }
