from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any
import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.engine.loader import RulesRegistry
from app.engine.simulator import AttackerSnapshot, DungeonSnapshot, SimulationResult
from app.engine.validator import ValidationResult, validate_dungeon_layout
from app.models.dungeon import Dungeon, DungeonState
from app.models.player import Player
from app.models.raid import Raid, RaidOutcome, RaidStatus

ALLOWED_TRANSITIONS: dict[DungeonState, set[DungeonState]] = {
    DungeonState.PEACEFUL: {DungeonState.UNDER_SIEGE, DungeonState.REBUILDING},
    DungeonState.UNDER_SIEGE: {DungeonState.OCCUPIED, DungeonState.PEACEFUL},
    DungeonState.OCCUPIED: {DungeonState.REBUILDING, DungeonState.PEACEFUL},
    DungeonState.REBUILDING: {DungeonState.PEACEFUL},
}


class ServiceError(Exception):
    def __init__(
        self,
        status_code: int,
        code: str,
        message: str,
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message
        self.details = details or {}


@dataclass
class SiegeLockContext:
    raid_id: uuid.UUID
    dungeon_id: uuid.UUID
    attacker_snapshot: AttackerSnapshot
    dungeon_snapshot: DungeonSnapshot


def _ensure_transition(current: DungeonState, target: DungeonState) -> None:
    if target not in ALLOWED_TRANSITIONS.get(current, set()):
        raise ServiceError(
            409,
            "INVALID_STATE_TRANSITION",
            f"Cannot transition dungeon from {current.value} to {target.value}.",
            {"current_state": current.value, "target_state": target.value},
        )


def acquire_siege_lock(
    db: Session,
    *,
    dungeon_id: uuid.UUID,
    attacker_id: uuid.UUID,
    seed: int,
    equipped_consumables: list[str],
    rules: RulesRegistry,
) -> SiegeLockContext:
    """TX1: Acquire PostgreSQL row-level lock on Dungeon & transition PEACEFUL -> UNDER_SIEGE."""
    if len(equipped_consumables) > rules.max_equipped_per_raid:
        raise ServiceError(
            400,
            "TOO_MANY_CONSUMABLES",
            f"At most {rules.max_equipped_per_raid} consumables may be equipped per raid.",
        )

    dungeon = db.scalar(
        select(Dungeon).where(Dungeon.id == dungeon_id).with_for_update()
    )
    if dungeon is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Target dungeon not found.")

    if dungeon.owner_id == attacker_id:
        raise ServiceError(
            400, "SELF_RAID_FORBIDDEN", "You cannot raid your own sanctum."
        )

    if dungeon.state == DungeonState.UNDER_SIEGE:
        raise ServiceError(
            409,
            "DUNGEON_UNDER_SIEGE",
            "This dungeon is already under siege by another Beyonder.",
            {"state": dungeon.state.value, "active_raid_id": str(dungeon.active_raid_id)},
        )
    if dungeon.state == DungeonState.REBUILDING:
        raise ServiceError(
            409,
            "DUNGEON_REBUILDING",
            "This dungeon is currently sealed in Rebuild Mode and cannot be raided.",
            {"state": dungeon.state.value},
        )
    if dungeon.state == DungeonState.OCCUPIED:
        raise ServiceError(
            409,
            "DUNGEON_OCCUPIED",
            "This dungeon is newly OCCUPIED and awaiting re-sanctification by its conqueror.",
            {"state": dungeon.state.value},
        )

    _ensure_transition(dungeon.state, DungeonState.UNDER_SIEGE)

    attacker = db.scalar(
        select(Player).where(Player.id == attacker_id).with_for_update()
    )
    if attacker is None:
        raise ServiceError(404, "ATTACKER_NOT_FOUND", "Attacker profile not found.")

    defender = db.scalar(select(Player).where(Player.id == dungeon.owner_id))
    if defender is None:
        raise ServiceError(404, "DEFENDER_NOT_FOUND", "Defender profile not found.")

    # Verify and reserve consumables atomically inside TX1
    inv = dict(attacker.consumable_inventory or {})
    for item_id in equipped_consumables:
        if item_id not in rules.consumables:
            raise ServiceError(400, "UNKNOWN_CONSUMABLE", f"Unknown consumable '{item_id}'.")
        if inv.get(item_id, 0) <= 0:
            raise ServiceError(
                400,
                "INSUFFICIENT_CONSUMABLE",
                f"You have no remaining charges of '{item_id}'.",
            )
        inv[item_id] -= 1
        if inv[item_id] <= 0:
            del inv[item_id]
    attacker.consumable_inventory = inv

    raid_id = uuid.uuid4()
    raid = Raid(
        id=raid_id,
        attacker_id=attacker.id,
        defender_id=defender.id,
        dungeon_id=dungeon.id,
        seed=seed,
        status=RaidStatus.IN_PROGRESS,
        equipped_consumables=list(equipped_consumables),
        replay_log_json=[],
        rewards_json={},
    )
    db.add(raid)

    dungeon.state = DungeonState.UNDER_SIEGE
    dungeon.active_raid_id = raid_id
    dungeon.version += 1

    eq_gear_tuple = tuple(
        str(gid)
        for gid in (attacker.equipped_gear_json or {}).values()
        if gid
    )
    attacker_snapshot = AttackerSnapshot(
        player_id=str(attacker.id),
        username=attacker.username,
        pathway_id=attacker.pathway_id,
        sequence_level=attacker.sequence_level,
        origin_id=attacker.origin_id,
        trait_id=attacker.trait_id,
        crest_id=attacker.crest_id,
        artifact_inventory=tuple(attacker.artifact_inventory or []),
        equipped_consumables=tuple(equipped_consumables),
        equipped_gear=eq_gear_tuple,
        army_roster=tuple(attacker.army_roster or []),
    )
    dungeon_snapshot = DungeonSnapshot(
        dungeon_id=str(dungeon.id),
        name=dungeon.name,
        owner_id=str(defender.id),
        owner_username=defender.username,
        owner_sequence_level=defender.sequence_level,
        grid_width=dungeon.grid_width,
        grid_height=dungeon.grid_height,
        layout=dict(dungeon.layout_json),
    )

    db.commit()
    return SiegeLockContext(
        raid_id=raid_id,
        dungeon_id=dungeon.id,
        attacker_snapshot=attacker_snapshot,
        dungeon_snapshot=dungeon_snapshot,
    )


def complete_siege(
    db: Session,
    *,
    dungeon_id: uuid.UUID,
    raid_id: uuid.UUID,
    attacker_id: uuid.UUID,
    sim_result: SimulationResult,
    rules: RulesRegistry,
) -> tuple[Raid, Dungeon, Player]:
    """TX2: Persist deterministic raid outcome, transfer ownership on Victory, and unlock dungeon."""
    dungeon = db.scalar(
        select(Dungeon).where(Dungeon.id == dungeon_id).with_for_update()
    )
    if dungeon is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Dungeon vanished before completion.")
    if dungeon.state != DungeonState.UNDER_SIEGE or dungeon.active_raid_id != raid_id:
        raise ServiceError(
            409,
            "SIEGE_LOCK_LOST",
            "Dungeon siege state mismatch during completion.",
        )

    raid = db.scalar(select(Raid).where(Raid.id == raid_id).with_for_update())
    if raid is None:
        raise ServiceError(404, "RAID_NOT_FOUND", "Raid record missing.")

    attacker = db.scalar(
        select(Player).where(Player.id == attacker_id).with_for_update()
    )
    if attacker is None:
        raise ServiceError(404, "ATTACKER_NOT_FOUND", "Attacker vanished.")

    defender = db.scalar(select(Player).where(Player.id == raid.defender_id))
    defender_seq = defender.sequence_level if defender else 9

    rewards: dict[str, Any] = {
        "characteristics_gained": 0,
        "gold_gained": 0,
        "looted_artifacts": [],
        "looted_consumables": {},
        "ownership_transferred": False,
    }

    if sim_result.outcome == RaidOutcome.VICTORY.value:
        _ensure_transition(dungeon.state, DungeonState.OCCUPIED)
        dungeon.owner_id = attacker.id
        dungeon.state = DungeonState.OCCUPIED

        # Award Beyonder Characteristics & Spirit Echoes scaled to defeated DM's Sequence
        chars_gain = 2 if defender_seq >= 9 else 3
        gold_gain = 180 if defender_seq >= 9 else (260 if defender_seq == 8 else 350)
        attacker.characteristics_count += chars_gain
        attacker.gold += gold_gain
        rewards["characteristics_gained"] = chars_gain
        rewards["gold_gained"] = gold_gain
        rewards["ownership_transferred"] = True

        # Award Sealed Artifacts housed in the conquered dungeon if not yet owned
        inv_artifacts = list(attacker.artifact_inventory or [])
        looted_arts: list[str] = []
        for tile in dungeon.layout_json.get("tiles", []):
            if tile.get("type") == "ARTIFACT" and tile.get("entity_id"):
                art_id = str(tile["entity_id"])
                if art_id in rules.artifacts and art_id not in inv_artifacts:
                    inv_artifacts.append(art_id)
                    looted_arts.append(art_id)
        attacker.artifact_inventory = inv_artifacts
        rewards["looted_artifacts"] = looted_arts

        # Deterministic consumable drop
        cons_inv = dict(attacker.consumable_inventory or {})
        bonus_item = "alchemical_stimulant" if defender_seq <= 8 else "sanity_draught"
        if bonus_item in rules.consumables:
            cons_inv[bonus_item] = cons_inv.get(bonus_item, 0) + 1
            rewards["looted_consumables"] = {bonus_item: 1}
        attacker.consumable_inventory = cons_inv

        raid.outcome = RaidOutcome.VICTORY
    else:
        _ensure_transition(dungeon.state, DungeonState.PEACEFUL)
        dungeon.state = DungeonState.PEACEFUL
        raid.outcome = RaidOutcome.DEFEAT

    dungeon.active_raid_id = None
    dungeon.version += 1

    raid.status = RaidStatus.COMPLETED
    raid.turns_count = sim_result.turns_count
    raid.replay_log_json = sim_result.replay_log
    raid.rewards_json = rewards
    raid.finished_at = datetime.now(timezone.utc)

    db.commit()
    db.refresh(raid)
    db.refresh(dungeon)
    db.refresh(attacker)
    return raid, dungeon, attacker


def abort_siege(
    db: Session, *, dungeon_id: uuid.UUID, raid_id: uuid.UUID, reason: str
) -> None:
    """Crash recovery: safely unlock UNDER_SIEGE -> PEACEFUL if simulation fails."""
    dungeon = db.scalar(
        select(Dungeon).where(Dungeon.id == dungeon_id).with_for_update()
    )
    if dungeon is not None and dungeon.active_raid_id == raid_id:
        if dungeon.state == DungeonState.UNDER_SIEGE:
            dungeon.state = DungeonState.PEACEFUL
        dungeon.active_raid_id = None
        dungeon.version += 1

    raid = db.scalar(select(Raid).where(Raid.id == raid_id).with_for_update())
    if raid is not None:
        raid.status = RaidStatus.FAILED
        raid.rewards_json = {"error": reason}
        raid.finished_at = datetime.now(timezone.utc)

    db.commit()


def enter_rebuild_mode(
    db: Session, *, dungeon_id: uuid.UUID, player_id: uuid.UUID
) -> Dungeon:
    """Transition OCCUPIED or PEACEFUL -> REBUILDING under row lock."""
    dungeon = db.scalar(
        select(Dungeon).where(Dungeon.id == dungeon_id).with_for_update()
    )
    if dungeon is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Dungeon not found.")

    if dungeon.owner_id != player_id:
        raise ServiceError(
            403,
            "NOT_DUNGEON_OWNER",
            "Only the current Dungeon Master may enter Rebuild Mode.",
        )

    if dungeon.state == DungeonState.UNDER_SIEGE:
        raise ServiceError(
            409,
            "DUNGEON_UNDER_SIEGE",
            "Cannot enter Rebuild Mode while the dungeon is UNDER_SIEGE.",
        )

    if dungeon.state == DungeonState.REBUILDING:
        return dungeon

    _ensure_transition(dungeon.state, DungeonState.REBUILDING)
    dungeon.state = DungeonState.REBUILDING
    dungeon.version += 1
    db.commit()
    db.refresh(dungeon)
    return dungeon


def save_dungeon_layout_locked(
    db: Session,
    *,
    dungeon_id: uuid.UUID,
    player_id: uuid.UUID,
    layout_dict: dict[str, Any],
    rules: RulesRegistry,
    finalize: bool = False,
) -> tuple[Dungeon, ValidationResult]:
    """Validate BFS path & Corruption under row lock, persist layout, optionally finalize to PEACEFUL."""
    dungeon = db.scalar(
        select(Dungeon).where(Dungeon.id == dungeon_id).with_for_update()
    )
    if dungeon is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Dungeon not found.")

    if dungeon.owner_id != player_id:
        raise ServiceError(
            403,
            "NOT_DUNGEON_OWNER",
            "Only the current Dungeon Master may modify this dungeon.",
        )

    if dungeon.state == DungeonState.UNDER_SIEGE:
        raise ServiceError(
            409,
            "DUNGEON_UNDER_SIEGE",
            "Cannot modify dungeon layout while it is UNDER_SIEGE.",
        )

    if dungeon.state != DungeonState.REBUILDING:
        raise ServiceError(
            409,
            "REBUILD_MODE_REQUIRED",
            f"Dungeon must be in REBUILDING state before saving layout (current: {dungeon.state.value}).",
        )

    owner = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if owner is None:
        raise ServiceError(404, "OWNER_NOT_FOUND", "Owner record missing.")

    existing_artifacts = {
        str(t["entity_id"])
        for t in dungeon.layout_json.get("tiles", [])
        if t.get("type") == "ARTIFACT" and t.get("entity_id")
    }
    allowed_artifacts = set(owner.artifact_inventory or []) | existing_artifacts

    validation = validate_dungeon_layout(
        layout_dict,
        dungeon.grid_width,
        dungeon.grid_height,
        rules,
        allowed_artifacts=allowed_artifacts,
    )

    dungeon.layout_json = layout_dict
    dungeon.corruption_score = validation.corruption_score
    dungeon.corruption_tier = validation.corruption_tier
    if finalize:
        _ensure_transition(dungeon.state, DungeonState.PEACEFUL)
        dungeon.state = DungeonState.PEACEFUL
    dungeon.version += 1

    db.commit()
    db.refresh(dungeon)
    return dungeon, validation


def finalize_dungeon_locked(
    db: Session, *, dungeon_id: uuid.UUID, player_id: uuid.UUID
) -> Dungeon:
    """Transition REBUILDING -> PEACEFUL under row lock."""
    dungeon = db.scalar(
        select(Dungeon).where(Dungeon.id == dungeon_id).with_for_update()
    )
    if dungeon is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Dungeon not found.")
    if dungeon.owner_id != player_id:
        raise ServiceError(
            403, "NOT_DUNGEON_OWNER", "Only the owner may finalize reconstruction."
        )
    if dungeon.state == DungeonState.UNDER_SIEGE:
        raise ServiceError(
            409, "DUNGEON_UNDER_SIEGE", "Cannot finalize while UNDER_SIEGE."
        )
    if dungeon.state == DungeonState.PEACEFUL:
        return dungeon

    _ensure_transition(dungeon.state, DungeonState.PEACEFUL)
    dungeon.state = DungeonState.PEACEFUL
    dungeon.version += 1
    db.commit()
    db.refresh(dungeon)
    return dungeon
