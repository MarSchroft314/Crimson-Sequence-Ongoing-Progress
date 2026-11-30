from __future__ import annotations

from collections import deque
import json
import random
import secrets
import time
from typing import Any
import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database import get_redis_client
from app.engine.corruption import evaluate_corruption
from app.engine.effects import EFFECT_REGISTRY, CombatActor
from app.engine.loader import RulesRegistry
from app.engine.schemas import TileType
from app.engine.simulator import SimulationResult, build_attacker_actor, simulate_raid
from app.models.dungeon import Dungeon
from app.models.player import Player
from app.models.raid import Raid, RaidOutcome, RaidStatus
from app.services.state_machine import (
    ServiceError,
    abort_siege,
    acquire_siege_lock,
    complete_siege,
)

REPLAY_CACHE_TTL_SECONDS = 3600


def cache_replay_payload(raid_id: uuid.UUID, payload: dict[str, Any]) -> None:
    try:
        client = get_redis_client()
        client.setex(
            f"replay:{raid_id}",
            REPLAY_CACHE_TTL_SECONDS,
            json.dumps(payload),
        )
    except Exception:
        pass


def get_cached_replay(raid_id: uuid.UUID) -> dict[str, Any] | None:
    try:
        client = get_redis_client()
        raw = client.get(f"replay:{raid_id}")
        if raw:
            return json.loads(raw)
    except Exception:
        return None
    return None


def execute_raid(
    db: Session,
    *,
    dungeon_id: uuid.UUID,
    attacker_id: uuid.UUID,
    rules: RulesRegistry,
    equipped_consumables: list[str] | None = None,
    seed: int | None = None,
    test_delay_ms: int = 0,
) -> tuple[Raid, Dungeon, Player]:
    """Run two-phase locked raid: TX1 lock -> deterministic sim -> TX2 commit & Redis cache."""
    chosen_seed = seed if seed is not None else secrets.randbits(31)
    consumables = list(equipped_consumables or [])

    lock_ctx = acquire_siege_lock(
        db,
        dungeon_id=dungeon_id,
        attacker_id=attacker_id,
        seed=chosen_seed,
        equipped_consumables=consumables,
        rules=rules,
    )

    try:
        if test_delay_ms > 0:
            time.sleep(min(test_delay_ms, 5000) / 1000.0)

        sim_result = simulate_raid(
            chosen_seed,
            lock_ctx.attacker_snapshot,
            lock_ctx.dungeon_snapshot,
            rules,
        )
        raid, dungeon, attacker = complete_siege(
            db,
            dungeon_id=lock_ctx.dungeon_id,
            raid_id=lock_ctx.raid_id,
            attacker_id=attacker_id,
            sim_result=sim_result,
            rules=rules,
        )
    except ServiceError:
        raise
    except Exception as exc:
        abort_siege(
            db,
            dungeon_id=lock_ctx.dungeon_id,
            raid_id=lock_ctx.raid_id,
            reason=str(exc),
        )
        raise ServiceError(
            500, "RAID_SIMULATION_FAILED", f"Raid simulation aborted safely: {exc}"
        ) from exc

    return raid, dungeon, attacker


def start_interactive_raid(
    db: Session,
    *,
    dungeon_id: uuid.UUID,
    attacker_id: uuid.UUID,
    rules: RulesRegistry,
    seed: int | None = None,
) -> dict[str, Any]:
    """TX1: Lock dungeon UNDER_SIEGE and return full tactical state for playable 2D Roguelike Delve."""
    chosen_seed = seed if seed is not None else secrets.randbits(31)
    lock_ctx = acquire_siege_lock(
        db,
        dungeon_id=dungeon_id,
        attacker_id=attacker_id,
        seed=chosen_seed,
        equipped_consumables=[],
        rules=rules,
    )

    rng = random.Random(chosen_seed)
    atk_snap = lock_ctx.attacker_snapshot
    dung_snap = lock_ctx.dungeon_snapshot

    entrance = (0, 0)
    core_pos = (9, 9)
    guardians: list[CombatActor] = []
    placed_artifacts: list[str] = []
    traps: list[dict[str, Any]] = []

    for tile in sorted(dung_snap.layout.get("tiles", []), key=lambda t: (t["y"], t["x"])):
        pos = (int(tile["x"]), int(tile["y"]))
        tt = TileType(tile["type"])
        eid = tile.get("entity_id")
        if tt == TileType.ENTRANCE:
            entrance = pos
        elif tt == TileType.CORE:
            core_pos = pos
        elif tt == TileType.TRAP and eid and eid in rules.traps:
            traps.append({"x": pos[0], "y": pos[1], "trap_id": eid})
        elif tt == TileType.GUARDIAN and eid and eid in rules.guardians:
            spec = rules.guardians[eid]
            g_actor = CombatActor(
                actor_id=f"guardian_{pos[0]}_{pos[1]}",
                name=spec.name,
                x=pos[0],
                y=pos[1],
                base_stats=spec.base_stats.model_dump(by_alias=True),
                tier=spec.tier,
            )
            for passive in spec.passives:
                EFFECT_REGISTRY.apply_effects(
                    passive.effects,
                    source_id=f"passive:{passive.id}",
                    source_name=passive.name,
                    caster=g_actor,
                    target=g_actor,
                    all_defenders=guardians,
                    core_state={},
                    rng=rng,
                    allow_crit_and_dodge=False,
                )
            g_actor.hp = g_actor.max_hp
            g_actor.base_stats["_spec_id"] = eid  # type: ignore[assignment]
            guardians.append(g_actor)
        elif tt == TileType.ARTIFACT and eid:
            placed_artifacts.append(eid)

    hero, attack_range = build_attacker_actor(atk_snap, entrance, rules, rng)

    seq_tier_bonus = max(0, 9 - dung_snap.owner_sequence_level)
    core_max_hp = (
        rules.placement_rules.core_base_hp
        + seq_tier_bonus * rules.placement_rules.core_hp_per_sequence_tier
    )
    core_def = (
        rules.placement_rules.core_base_def
        + seq_tier_bonus * rules.placement_rules.core_def_per_sequence_tier
    )
    core_state: dict[str, Any] = {"hp": core_max_hp, "max_hp": core_max_hp, "def": core_def}

    corr_score, corr_tier, _ = evaluate_corruption(dung_snap.layout, rules)
    for idx, art_id in enumerate(placed_artifacts):
        art_spec = rules.artifacts[art_id]
        EFFECT_REGISTRY.apply_effects(
            art_spec.buffs,
            source_id=f"dungeon_art:{idx}:{art_spec.id}",
            source_name=art_spec.name,
            caster=None,
            target=None,
            all_defenders=guardians,
            core_state=core_state,
            rng=rng,
            allow_crit_and_dodge=False,
        )
    for g in guardians:
        g.hp = g.max_hp

    pathway = rules.pathways[atk_snap.pathway_id]
    abilities = []
    for lvl in range(9, atk_snap.sequence_level - 1, -1):
        for ab in pathway.sequences[lvl].abilities:
            abilities.append(ab.model_dump(by_alias=True))

    army_units = []
    for idx, uid in enumerate(atk_snap.army_roster):
        unit = rules.army_units.get(uid)
        if unit is not None:
            army_units.append(
                {
                    "instance_id": f"ally_{idx}_{uid}",
                    "unit_id": uid,
                    "name": unit.name,
                    "unit_type": unit.unit_type,
                    "role": unit.role,
                    "attack_range": unit.attack_range,
                    "sprite": unit.sprite,
                    "stats": unit.base_stats.model_dump(by_alias=True),
                    "ability": unit.ability.model_dump(by_alias=True),
                }
            )

    dungeon_owner = db.scalar(select(Player).where(Player.username == dung_snap.owner_username))
    owner_pathway_id = dungeon_owner.pathway_id if dungeon_owner else "veil_of_mirrors"

    def _find_open_floor(
        anchor: tuple[int, int],
        occupied_pts: set[tuple[int, int]],
        wall_pts: set[tuple[int, int]],
        grid_w: int,
        grid_h: int,
        min_dist: int = 1,
    ) -> tuple[int, int]:
        q: deque[tuple[int, int, int]] = deque([(anchor[0], anchor[1], 0)])
        seen: set[tuple[int, int]] = {anchor}
        while q:
            cx, cy, dist = q.popleft()
            if dist >= min_dist and (cx, cy) not in occupied_pts and (cx, cy) not in wall_pts:
                return (cx, cy)
            for dx, dy in ((0, -1), (-1, 0), (1, 0), (0, 1)):
                nx, ny = cx + dx, cy + dy
                if 0 <= nx < grid_w and 0 <= ny < grid_h and (nx, ny) not in seen:
                    seen.add((nx, ny))
                    if (nx, ny) not in wall_pts:
                        q.append((nx, ny, dist + 1))
        return anchor

    walls_set: set[tuple[int, int]] = set()
    occupied_set: set[tuple[int, int]] = {entrance, core_pos}
    for tile in dung_snap.layout.get("tiles", []):
        pos_xy = (int(tile["x"]), int(tile["y"]))
        tt_val = TileType(tile["type"])
        if tt_val == TileType.WALL:
            walls_set.add(pos_xy)
        elif tt_val in {TileType.GUARDIAN, TileType.TRAP, TileType.ARTIFACT}:
            occupied_set.add(pos_xy)

    guardian_snapshots = []
    for g in guardians:
        spec_id = str(g.base_stats.get("_spec_id", ""))
        g_spec = rules.guardians[spec_id]
        guardian_snapshots.append(
            {
                "id": g.actor_id,
                "entity_id": spec_id,
                "name": g.name,
                "category": g_spec.category,
                "x": g.x,
                "y": g.y,
                "hp": g.hp,
                "max_hp": g.max_hp,
                "atk": int(round(g.stat("atk"))),
                "def": int(round(g.stat("def"))),
                "crit_chance": round(g.stat("crit_chance"), 3),
                "dodge_chance": round(g.stat("dodge_chance"), 3),
                "attack_range": g_spec.attack_range,
                "tier": g.tier,
                "sprite": g_spec.sprite,
                "abilities": [a.model_dump(by_alias=True) for a in g_spec.abilities],
            }
        )

    # Ensure Tier 2 Powered Human is present in every interactive dungeon delve
    if not any(g["category"] == "powered_human" for g in guardian_snapshots):
        ph_map = {
            "lord_vance": "mirror_phantom",
            "inquisitor_elena": "pyre_duelist",
            "archon_malakor": "abyss_inquisitor",
        }
        ph_id = ph_map.get(dung_snap.owner_username, "corsair_gunner")
        ph_spec = rules.guardians.get(ph_id)
        if ph_spec is not None:
            mid = (
                max(2, min(dung_snap.grid_width - 3, (entrance[0] + core_pos[0]) // 2)),
                max(1, min(dung_snap.grid_height - 2, (entrance[1] + core_pos[1]) // 2)),
            )
            ph_pos = _find_open_floor(mid, occupied_set, walls_set, dung_snap.grid_width, dung_snap.grid_height, min_dist=0)
            occupied_set.add(ph_pos)
            guardian_snapshots.append(
                {
                    "id": f"guardian_{ph_pos[0]}_{ph_pos[1]}_{ph_id}",
                    "entity_id": ph_id,
                    "name": ph_spec.name,
                    "category": ph_spec.category,
                    "x": ph_pos[0],
                    "y": ph_pos[1],
                    "hp": ph_spec.base_stats.max_hp,
                    "max_hp": ph_spec.base_stats.max_hp,
                    "atk": ph_spec.base_stats.atk,
                    "def": ph_spec.base_stats.def_,
                    "crit_chance": ph_spec.base_stats.crit_chance,
                    "dodge_chance": ph_spec.base_stats.dodge_chance,
                    "attack_range": ph_spec.attack_range,
                    "tier": ph_spec.tier,
                    "sprite": ph_spec.sprite,
                    "abilities": [a.model_dump(by_alias=True) for a in ph_spec.abilities],
                }
            )

    # Ensure Tier 3 Demigod Dungeon Owner Boss guards the Core in every interactive delve
    demigod_boss: dict[str, Any] | None = next(
        (g for g in guardian_snapshots if g["category"] == "demigod"), None
    )
    if demigod_boss is None:
        dg_owner_map = {
            "lord_vance": "demigod_lord_vance",
            "inquisitor_elena": "demigod_lady_elena",
            "archon_malakor": "demigod_archon_malakor",
        }
        dg_id = dg_owner_map.get(dung_snap.owner_username)
        if dg_id is None:
            if owner_pathway_id in {"crimson_vanguard", "twilight_giant", "eternal_sun", "storm_sovereign"}:
                dg_id = "demigod_lady_elena"
            elif owner_pathway_id in {"veil_of_mirrors", "door_of_stars", "error_of_fate", "demoness_frost"}:
                dg_id = "demigod_lord_vance"
            else:
                dg_id = "demigod_archon_malakor"
        dg_spec = rules.guardians.get(dg_id)
        if dg_spec is not None:
            dg_pos = _find_open_floor(core_pos, occupied_set, walls_set, dung_snap.grid_width, dung_snap.grid_height, min_dist=1)
            occupied_set.add(dg_pos)
            # Keep Rival 1 intro Demigod fair for Seq 9 Demo DM + Army Squad
            dg_hp = 155 if dung_snap.owner_username == "lord_vance" else dg_spec.base_stats.max_hp
            dg_atk = 21 if dung_snap.owner_username == "lord_vance" else dg_spec.base_stats.atk
            demigod_boss = {
                "id": f"demigod_{dg_id}",
                "entity_id": dg_id,
                "name": dg_spec.name,
                "category": dg_spec.category,
                "x": dg_pos[0],
                "y": dg_pos[1],
                "hp": dg_hp,
                "max_hp": dg_hp,
                "atk": dg_atk,
                "def": dg_spec.base_stats.def_,
                "crit_chance": dg_spec.base_stats.crit_chance,
                "dodge_chance": dg_spec.base_stats.dodge_chance,
                "attack_range": dg_spec.attack_range,
                "tier": dg_spec.tier,
                "sprite": dg_spec.sprite,
                "abilities": [a.model_dump(by_alias=True) for a in dg_spec.abilities],
            }
            guardian_snapshots.append(demigod_boss)

    player = db.scalar(select(Player).where(Player.id == attacker_id))

    return {
        "raid_id": str(lock_ctx.raid_id),
        "dungeon_id": str(lock_ctx.dungeon_id),
        "dungeon_name": dung_snap.name,
        "defender_username": dung_snap.owner_username,
        "defender_sequence_level": dung_snap.owner_sequence_level,
        "demigod_boss": demigod_boss,
        "seed": chosen_seed,
        "grid_width": dung_snap.grid_width,
        "grid_height": dung_snap.grid_height,
        "entrance": [entrance[0], entrance[1]],
        "core": {
            "x": core_pos[0],
            "y": core_pos[1],
            "hp": core_state["hp"],
            "max_hp": core_state["max_hp"],
            "def": core_state["def"],
        },
        "layout": dung_snap.layout,
        "traps": traps,
        "guardians": guardian_snapshots,
        "placed_artifacts": placed_artifacts,
        "corruption_score": corr_score,
        "corruption_tier": corr_tier.model_dump(by_alias=True),
        "hero": {
            "player_id": atk_snap.player_id,
            "username": atk_snap.username,
            "pathway_id": atk_snap.pathway_id,
            "sequence_level": atk_snap.sequence_level,
            "pathway": {
                "id": pathway.id,
                "name": pathway.name,
                "tarot_name": pathway.tarot_name,
                "tarot_numeral": pathway.tarot_numeral,
                "group": pathway.group,
                "theme_color": pathway.theme_color,
                "secondary_color": pathway.secondary_color,
                "demigod_title": pathway.demigod_title,
                "ultimate_ability": (
                    pathway.ultimate_ability.model_dump(by_alias=True)
                    if pathway.ultimate_ability
                    else None
                ),
            },
            "appearance": dict(player.appearance_json) if player else {},
            "hp": hero.max_hp,
            "max_hp": hero.max_hp,
            "atk": int(round(hero.stat("atk"))),
            "def": int(round(hero.stat("def"))),
            "crit_chance": round(hero.stat("crit_chance"), 3),
            "dodge_chance": round(hero.stat("dodge_chance"), 3),
            "trap_resist": round(hero.stat("trap_resist"), 3),
            "disarm_charges": hero.disarm_charges,
            "on_kill_heal": hero.on_kill_heal_amount,
            "attack_range": attack_range,
            "abilities": abilities,
            "consumables": dict(player.consumable_inventory) if player else {},
        },
        "army_units": army_units,
    }


def complete_interactive_raid(
    db: Session,
    *,
    raid_id: uuid.UUID,
    attacker_id: uuid.UUID,
    outcome: str,
    turns_count: int,
    replay_log: list[dict[str, Any]],
    used_consumables: list[str],
    rules: RulesRegistry,
) -> tuple[Raid, Dungeon, Player]:
    """TX2: Validate active siege ownership, deduct consumed potions, commit Victory/Defeat."""
    if outcome not in {RaidOutcome.VICTORY.value, RaidOutcome.DEFEAT.value}:
        raise ServiceError(400, "INVALID_OUTCOME", "Outcome must be VICTORY or DEFEAT.")

    raid = db.scalar(select(Raid).where(Raid.id == raid_id).with_for_update())
    if raid is None:
        raise ServiceError(404, "RAID_NOT_FOUND", "Raid record not found.")
    if raid.attacker_id != attacker_id:
        raise ServiceError(403, "FORBIDDEN", "Only the raiding Beyonder may complete this delve.")
    if raid.status != RaidStatus.IN_PROGRESS:
        raise ServiceError(409, "RAID_NOT_ACTIVE", f"Raid already finalized ({raid.status.value}).")

    dungeon = db.scalar(select(Dungeon).where(Dungeon.id == raid.dungeon_id))
    if dungeon is None:
        raise ServiceError(404, "DUNGEON_NOT_FOUND", "Target dungeon not found.")

    attacker = db.scalar(select(Player).where(Player.id == attacker_id).with_for_update())
    if attacker is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player missing.")

    inv = dict(attacker.consumable_inventory or {})
    actually_used: list[str] = []
    for item_id in used_consumables:
        if inv.get(item_id, 0) > 0:
            inv[item_id] -= 1
            if inv[item_id] <= 0:
                del inv[item_id]
            actually_used.append(item_id)
    attacker.consumable_inventory = inv
    raid.equipped_consumables = actually_used

    corr_score, corr_tier, _ = evaluate_corruption(dungeon.layout_json, rules)
    sim_result = SimulationResult(
        outcome=outcome,
        turns_count=max(1, turns_count),
        corruption_score=corr_score,
        corruption_tier=corr_tier.id,
        replay_log=replay_log,
        summary={"interactive": True},
    )
    return complete_siege(
        db,
        dungeon_id=dungeon.id,
        raid_id=raid.id,
        attacker_id=attacker_id,
        sim_result=sim_result,
        rules=rules,
    )


def abort_interactive_raid(
    db: Session, *, raid_id: uuid.UUID, attacker_id: uuid.UUID
) -> Dungeon:
    """Safely release UNDER_SIEGE lock back to PEACEFUL when player retreats."""
    raid = db.scalar(select(Raid).where(Raid.id == raid_id).with_for_update())
    if raid is None:
        raise ServiceError(404, "RAID_NOT_FOUND", "Raid not found.")
    if raid.attacker_id != attacker_id:
        raise ServiceError(403, "FORBIDDEN", "Not your active raid.")
    if raid.status != RaidStatus.IN_PROGRESS:
        raise ServiceError(409, "RAID_NOT_ACTIVE", "Raid is already closed.")

    dungeon_id = raid.dungeon_id
    abort_siege(
        db,
        dungeon_id=dungeon_id,
        raid_id=raid_id,
        reason="Raider retreated from interactive delve.",
    )
    dungeon = db.scalar(select(Dungeon).where(Dungeon.id == dungeon_id))
    assert dungeon is not None
    return dungeon
