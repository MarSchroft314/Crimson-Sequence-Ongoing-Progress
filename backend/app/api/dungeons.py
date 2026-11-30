from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import get_current_player
from app.database import get_db
from app.engine.loader import RulesRegistry, get_rules_registry
from app.engine.schemas import TileType
from app.engine.validator import validate_dungeon_layout
from app.models.dungeon import Dungeon
from app.models.player import Player
from app.schemas.api import (
    DungeonDetail,
    DungeonSummary,
    LayoutSaveRequest,
    LayoutValidateResponse,
)
from app.services.state_machine import (
    ServiceError,
    enter_rebuild_mode,
    finalize_dungeon_locked,
    save_dungeon_layout_locked,
)

router = APIRouter(prefix="/api/dungeons", tags=["dungeons"])


def _count_entities(layout_json: dict) -> tuple[int, int, int]:
    guardians = 0
    traps = 0
    artifacts = 0
    for tile in layout_json.get("tiles", []):
        t = tile.get("type")
        if t == TileType.GUARDIAN.value:
            guardians += 1
        elif t == TileType.TRAP.value:
            traps += 1
        elif t == TileType.ARTIFACT.value:
            artifacts += 1
    return guardians, traps, artifacts


def _serialize_summary(dungeon: Dungeon, owner: Player) -> DungeonSummary:
    g_cnt, t_cnt, a_cnt = _count_entities(dungeon.layout_json)
    return DungeonSummary(
        id=dungeon.id,
        name=dungeon.name,
        owner_id=dungeon.owner_id,
        owner_username=owner.username,
        owner_pathway_id=owner.pathway_id,
        owner_sequence_level=owner.sequence_level,
        owner_crest_id=owner.crest_id,
        original_owner_id=dungeon.original_owner_id,
        state=dungeon.state.value,
        grid_width=dungeon.grid_width,
        grid_height=dungeon.grid_height,
        corruption_score=dungeon.corruption_score,
        corruption_tier=dungeon.corruption_tier,
        guardian_count=g_cnt,
        trap_count=t_cnt,
        artifact_count=a_cnt,
        active_raid_id=dungeon.active_raid_id,
        version=dungeon.version,
        updated_at=dungeon.updated_at,
    )


def _serialize_detail(dungeon: Dungeon, owner: Player) -> DungeonDetail:
    summary = _serialize_summary(dungeon, owner)
    return DungeonDetail(**summary.model_dump(), layout_json=dungeon.layout_json)


@router.get("", response_model=list[DungeonSummary])
def list_dungeons(
    db: Session = Depends(get_db),
    _: Player = Depends(get_current_player),
) -> list[DungeonSummary]:
    rows = db.execute(
        select(Dungeon, Player)
        .join(Player, Dungeon.owner_id == Player.id)
        .order_by(Dungeon.name.asc())
    ).all()
    return [_serialize_summary(d, owner) for d, owner in rows]


@router.get("/{dungeon_id}", response_model=DungeonDetail)
def get_dungeon(
    dungeon_id: uuid.UUID,
    db: Session = Depends(get_db),
    _: Player = Depends(get_current_player),
) -> DungeonDetail:
    row = db.execute(
        select(Dungeon, Player)
        .join(Player, Dungeon.owner_id == Player.id)
        .where(Dungeon.id == dungeon_id)
    ).first()
    if row is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Dungeon not found.")
    return _serialize_detail(row[0], row[1])


@router.post("/{dungeon_id}/validate", response_model=LayoutValidateResponse)
def validate_layout_dry_run(
    dungeon_id: uuid.UUID,
    req: LayoutSaveRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> LayoutValidateResponse:
    dungeon = db.scalar(select(Dungeon).where(Dungeon.id == dungeon_id))
    if dungeon is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Dungeon not found.")

    existing_artifacts = {
        str(t["entity_id"])
        for t in dungeon.layout_json.get("tiles", [])
        if t.get("type") == "ARTIFACT" and t.get("entity_id")
    }
    allowed = set(current_player.artifact_inventory or []) | existing_artifacts
    res = validate_dungeon_layout(
        req.layout.model_dump(mode="json"),
        dungeon.grid_width,
        dungeon.grid_height,
        rules,
        allowed_artifacts=allowed,
    )
    return LayoutValidateResponse(
        valid=res.valid,
        shortest_path=res.shortest_path,
        reachable_count=res.reachable_count,
        corruption_score=res.corruption_score,
        corruption_tier=res.corruption_tier,
        placed_artifacts=res.placed_artifacts,
    )


@router.post("/{dungeon_id}/rebuild", response_model=DungeonDetail)
def start_rebuild(
    dungeon_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
) -> DungeonDetail:
    dungeon = enter_rebuild_mode(
        db, dungeon_id=dungeon_id, player_id=current_player.id
    )
    return _serialize_detail(dungeon, current_player)


@router.put("/{dungeon_id}/layout", response_model=DungeonDetail)
def save_layout(
    dungeon_id: uuid.UUID,
    req: LayoutSaveRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> DungeonDetail:
    dungeon, _ = save_dungeon_layout_locked(
        db,
        dungeon_id=dungeon_id,
        player_id=current_player.id,
        layout_dict=req.layout.model_dump(mode="json"),
        rules=rules,
        finalize=req.finalize,
    )
    return _serialize_detail(dungeon, current_player)


@router.post("/{dungeon_id}/finalize", response_model=DungeonDetail)
def finalize_rebuild(
    dungeon_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
) -> DungeonDetail:
    dungeon = finalize_dungeon_locked(
        db, dungeon_id=dungeon_id, player_id=current_player.id
    )
    return _serialize_detail(dungeon, current_player)
