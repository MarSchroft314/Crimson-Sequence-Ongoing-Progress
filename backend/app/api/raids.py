from __future__ import annotations

from typing import Any
import uuid

from fastapi import APIRouter, Depends, Header
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import get_current_player
from app.database import get_db
from app.engine.loader import RulesRegistry, get_rules_registry
from app.models.dungeon import Dungeon
from app.models.player import Player
from app.models.raid import Raid
from app.schemas.api import (
    InteractiveRaidCompleteRequest,
    InteractiveRaidStartRequest,
    LaunchRaidRequest,
    RaidDetail,
    RaidSummary,
)
from app.services.raid_service import (
    abort_interactive_raid,
    cache_replay_payload,
    complete_interactive_raid,
    execute_raid,
    get_cached_replay,
    start_interactive_raid,
)
from app.services.state_machine import ServiceError

router = APIRouter(prefix="/api/raids", tags=["raids"])


def _serialize_raid_detail(
    raid: Raid,
    *,
    attacker_name: str,
    defender_name: str,
    dungeon_name: str,
    dungeon_state: str | None = None,
    dungeon_owner_id: uuid.UUID | None = None,
) -> RaidDetail:
    return RaidDetail(
        id=raid.id,
        attacker_id=raid.attacker_id,
        attacker_username=attacker_name,
        defender_id=raid.defender_id,
        defender_username=defender_name,
        dungeon_id=raid.dungeon_id,
        dungeon_name=dungeon_name,
        seed=raid.seed,
        status=raid.status.value,
        outcome=raid.outcome.value if raid.outcome else None,
        turns_count=raid.turns_count,
        equipped_consumables=list(raid.equipped_consumables or []),
        rewards_json=dict(raid.rewards_json or {}),
        started_at=raid.started_at,
        finished_at=raid.finished_at,
        replay_log_json=list(raid.replay_log_json or []),
        updated_dungeon_state=dungeon_state,
        updated_dungeon_owner_id=dungeon_owner_id,
    )


@router.post("", response_model=RaidDetail)
def launch_raid(
    req: LaunchRaidRequest,
    x_test_siege_delay_ms: int = Header(default=0),
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> RaidDetail:
    raid, dungeon, _ = execute_raid(
        db,
        dungeon_id=req.dungeon_id,
        attacker_id=current_player.id,
        rules=rules,
        equipped_consumables=req.equipped_consumables,
        seed=req.seed,
        test_delay_ms=max(0, x_test_siege_delay_ms),
    )
    defender = db.scalar(select(Player).where(Player.id == raid.defender_id))
    detail = _serialize_raid_detail(
        raid,
        attacker_name=current_player.username,
        defender_name=defender.username if defender else "Unknown",
        dungeon_name=dungeon.name,
        dungeon_state=dungeon.state.value,
        dungeon_owner_id=dungeon.owner_id,
    )
    cache_replay_payload(raid.id, detail.model_dump(mode="json"))
    return detail


@router.post("/interactive/start")
def interactive_start(
    req: InteractiveRaidStartRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> dict[str, Any]:
    return start_interactive_raid(
        db,
        dungeon_id=req.dungeon_id,
        attacker_id=current_player.id,
        rules=rules,
        seed=req.seed,
    )


@router.post("/{raid_id}/complete", response_model=RaidDetail)
def interactive_complete(
    raid_id: uuid.UUID,
    req: InteractiveRaidCompleteRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> RaidDetail:
    raid, dungeon, _ = complete_interactive_raid(
        db,
        raid_id=raid_id,
        attacker_id=current_player.id,
        outcome=req.outcome,
        turns_count=req.turns_count,
        replay_log=req.replay_log,
        used_consumables=req.used_consumables,
        rules=rules,
    )
    defender = db.scalar(select(Player).where(Player.id == raid.defender_id))
    detail = _serialize_raid_detail(
        raid,
        attacker_name=current_player.username,
        defender_name=defender.username if defender else "Unknown",
        dungeon_name=dungeon.name,
        dungeon_state=dungeon.state.value,
        dungeon_owner_id=dungeon.owner_id,
    )
    cache_replay_payload(raid.id, detail.model_dump(mode="json"))
    return detail


@router.post("/{raid_id}/abort")
def interactive_abort(
    raid_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
) -> dict[str, Any]:
    dungeon = abort_interactive_raid(
        db, raid_id=raid_id, attacker_id=current_player.id
    )
    return {
        "aborted": True,
        "dungeon_id": str(dungeon.id),
        "dungeon_state": dungeon.state.value,
    }


@router.get("", response_model=list[RaidSummary])
def list_raids(
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
) -> list[RaidSummary]:
    raids = list(
        db.scalars(
            select(Raid)
            .where(
                (Raid.attacker_id == current_player.id)
                | (Raid.defender_id == current_player.id)
            )
            .order_by(Raid.started_at.desc())
            .limit(30)
        )
    )
    if not raids:
        return []

    player_ids = {r.attacker_id for r in raids} | {r.defender_id for r in raids}
    dungeon_ids = {r.dungeon_id for r in raids}
    players_by_id = {
        p.id: p.username
        for p in db.scalars(select(Player).where(Player.id.in_(player_ids)))
    }
    dungeons_by_id = {
        d.id: d.name
        for d in db.scalars(select(Dungeon).where(Dungeon.id.in_(dungeon_ids)))
    }

    return [
        RaidSummary(
            id=r.id,
            attacker_id=r.attacker_id,
            attacker_username=players_by_id.get(r.attacker_id, "Unknown"),
            defender_id=r.defender_id,
            defender_username=players_by_id.get(r.defender_id, "Unknown"),
            dungeon_id=r.dungeon_id,
            dungeon_name=dungeons_by_id.get(r.dungeon_id, "Sanctum"),
            seed=r.seed,
            status=r.status.value,
            outcome=r.outcome.value if r.outcome else None,
            turns_count=r.turns_count,
            equipped_consumables=list(r.equipped_consumables or []),
            rewards_json=dict(r.rewards_json or {}),
            started_at=r.started_at,
            finished_at=r.finished_at,
        )
        for r in raids
    ]


@router.get("/{raid_id}", response_model=RaidDetail)
def get_raid_detail(
    raid_id: uuid.UUID,
    db: Session = Depends(get_db),
    _: Player = Depends(get_current_player),
) -> RaidDetail:
    cached = get_cached_replay(raid_id)
    if cached is not None:
        return RaidDetail.model_validate(cached)

    raid = db.scalar(select(Raid).where(Raid.id == raid_id))
    if raid is None:
        raise ServiceError(404, "RAID_NOT_FOUND", "Raid chronicle not found.")

    attacker = db.scalar(select(Player).where(Player.id == raid.attacker_id))
    defender = db.scalar(select(Player).where(Player.id == raid.defender_id))
    dungeon = db.scalar(select(Dungeon).where(Dungeon.id == raid.dungeon_id))

    detail = _serialize_raid_detail(
        raid,
        attacker_name=attacker.username if attacker else "Unknown",
        defender_name=defender.username if defender else "Unknown",
        dungeon_name=dungeon.name if dungeon else "Sanctum",
        dungeon_state=dungeon.state.value if dungeon else None,
        dungeon_owner_id=dungeon.owner_id if dungeon else None,
    )
    cache_replay_payload(raid.id, detail.model_dump(mode="json"))
    return detail
