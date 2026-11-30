from __future__ import annotations

from dataclasses import dataclass, field
import heapq
import random
from typing import Any

from app.engine.corruption import evaluate_corruption
from app.engine.effects import EFFECT_REGISTRY, CombatActor, DamageData, resolve_damage
from app.engine.loader import RulesRegistry
from app.engine.schemas import TileType


@dataclass(frozen=True)
class AttackerSnapshot:
    player_id: str
    username: str
    pathway_id: str
    sequence_level: int
    origin_id: str
    trait_id: str
    crest_id: str
    artifact_inventory: tuple[str, ...]
    equipped_consumables: tuple[str, ...]
    equipped_gear: tuple[str, ...] = ()
    army_roster: tuple[str, ...] = ()


@dataclass(frozen=True)
class DungeonSnapshot:
    dungeon_id: str
    name: str
    owner_id: str
    owner_username: str
    owner_sequence_level: int
    grid_width: int
    grid_height: int
    layout: dict[str, Any]


@dataclass
class SimulationResult:
    outcome: str  # "VICTORY" | "DEFEAT"
    turns_count: int
    corruption_score: int
    corruption_tier: str
    replay_log: list[dict[str, Any]] = field(default_factory=list)
    summary: dict[str, Any] = field(default_factory=dict)


_DIRS: tuple[tuple[int, int], ...] = ((0, -1), (-1, 0), (1, 0), (0, 1))


def _deterministic_astar(
    start: tuple[int, int],
    goal: tuple[int, int],
    walls: set[tuple[int, int]],
    width: int,
    height: int,
) -> list[tuple[int, int]]:
    """Deterministic A* shortest path with strict (y, x) tie-breaking."""
    open_heap: list[tuple[int, int, int, int]] = []
    heapq.heappush(open_heap, (abs(goal[0] - start[0]) + abs(goal[1] - start[1]), 0, start[1], start[0]))
    came_from: dict[tuple[int, int], tuple[int, int] | None] = {start: None}
    g_score: dict[tuple[int, int], int] = {start: 0}

    while open_heap:
        _, cur_g, cy, cx = heapq.heappop(open_heap)
        cur = (cx, cy)
        if cur == goal:
            break
        if cur_g > g_score.get(cur, 10**9):
            continue
        for dx, dy in _DIRS:
            nx, ny = cx + dx, cy + dy
            if not (0 <= nx < width and 0 <= ny < height):
                continue
            if (nx, ny) in walls:
                continue
            nxt = (nx, ny)
            tentative = cur_g + 1
            if tentative < g_score.get(nxt, 10**9):
                g_score[nxt] = tentative
                came_from[nxt] = cur
                f = tentative + abs(goal[0] - nx) + abs(goal[1] - ny)
                heapq.heappush(open_heap, (f, tentative, ny, nx))

    if goal not in came_from:
        raise ValueError("Dungeon Core is unreachable from Entrance.")

    path: list[tuple[int, int]] = []
    node: tuple[int, int] | None = goal
    while node is not None:
        path.append(node)
        node = came_from[node]
    path.reverse()
    return path


def _tick_statuses(actor: CombatActor, rng: random.Random) -> list[tuple[str, int]]:
    """Apply DoT statuses and decay remaining durations; returns [(status_name, dmg)]."""
    dot_events: list[tuple[str, int]] = []
    for st_name in sorted(actor.statuses.keys()):
        st = actor.statuses[st_name]
        if st_name in {"BLEEDING", "POISONED", "CURSED", "SANITY_SHATTER"} and st.potency > 0:
            dmg_data = DamageData(
                raw_amount=st.potency,
                damage_type="CORRUPTION" if st_name in {"CURSED", "SANITY_SHATTER"} else "OCCULT",
                bypass_armor=True,
                can_crit=False,
                can_dodge=False,
                source_name=st_name,
            )
            dealt, _, _ = resolve_damage(dmg_data, actor, None, rng)
            dot_events.append((st_name, dealt))
        st.remaining_ticks -= 1
    expired = [k for k, v in actor.statuses.items() if v.remaining_ticks <= 0]
    for k in expired:
        del actor.statuses[k]
    return dot_events


def build_attacker_actor(
    attacker: AttackerSnapshot,
    entrance: tuple[int, int],
    rules: RulesRegistry,
    rng: random.Random,
) -> tuple[CombatActor, int]:
    """Assemble CombatActor from Pathway, Sequence passives, Origin, Trait, Equipped Gear, and Lead Artifact."""
    pathway = rules.pathways[attacker.pathway_id]
    seq_spec = pathway.sequences[attacker.sequence_level]
    raider = CombatActor(
        actor_id=attacker.player_id,
        name=attacker.username,
        x=entrance[0],
        y=entrance[1],
        base_stats=seq_spec.base_stats.model_dump(by_alias=True),
        tier="player",
    )

    for lvl in range(9, attacker.sequence_level - 1, -1):
        for passive in pathway.sequences[lvl].passives:
            EFFECT_REGISTRY.apply_effects(
                passive.effects,
                source_id=f"seq{lvl}:{passive.id}",
                source_name=passive.name,
                caster=raider,
                target=raider,
                all_defenders=[],
                core_state={},
                rng=rng,
                allow_crit_and_dodge=False,
            )

    if attacker.origin_id in rules.character_creation.origins:
        origin = rules.character_creation.origins[attacker.origin_id]
        EFFECT_REGISTRY.apply_effects(
            origin.effects,
            source_id=f"origin:{origin.id}",
            source_name=origin.name,
            caster=raider,
            target=raider,
            all_defenders=[],
            core_state={},
            rng=rng,
            allow_crit_and_dodge=False,
        )

    if attacker.trait_id in rules.character_creation.traits:
        trait = rules.character_creation.traits[attacker.trait_id]
        EFFECT_REGISTRY.apply_effects(
            trait.effects,
            source_id=f"trait:{trait.id}",
            source_name=trait.name,
            caster=raider,
            target=raider,
            all_defenders=[],
            core_state={},
            rng=rng,
            allow_crit_and_dodge=False,
        )

    attack_range = 1
    for gear_id in attacker.equipped_gear:
        gear_spec = rules.gear.get(gear_id)
        if gear_spec is not None:
            attack_range = max(attack_range, gear_spec.attack_range)
            EFFECT_REGISTRY.apply_effects(
                gear_spec.effects,
                source_id=f"gear:{gear_spec.id}",
                source_name=gear_spec.name,
                caster=raider,
                target=raider,
                all_defenders=[],
                core_state={},
                rng=rng,
                allow_crit_and_dodge=False,
            )

    if attacker.artifact_inventory:
        lead_art_id = attacker.artifact_inventory[0]
        if lead_art_id in rules.artifacts:
            lead_art = rules.artifacts[lead_art_id]
            EFFECT_REGISTRY.apply_effects(
                lead_art.raider_passive_effects,
                source_id=f"raider_art:{lead_art.id}",
                source_name=lead_art.name,
                caster=raider,
                target=raider,
                all_defenders=[],
                core_state={},
                rng=rng,
                allow_crit_and_dodge=False,
            )

    raider.hp = raider.max_hp
    return raider, attack_range


def simulate_raid(
    seed: int,
    attacker: AttackerSnapshot,
    dungeon: DungeonSnapshot,
    rules: RulesRegistry,
) -> SimulationResult:
    """Pure deterministic server-authoritative raid simulation."""
    rng = random.Random(seed)
    max_ticks = 120

    # Parse dungeon layout deterministically
    tiles = sorted(dungeon.layout.get("tiles", []), key=lambda t: (t["y"], t["x"]))
    walls: set[tuple[int, int]] = set()
    entrance: tuple[int, int] | None = None
    core_pos: tuple[int, int] | None = None
    traps_by_pos: dict[tuple[int, int], str] = {}
    guardians: list[CombatActor] = []
    guardians_by_pos: dict[tuple[int, int], CombatActor] = {}
    placed_artifact_ids: list[str] = []

    for tile in tiles:
        pos = (int(tile["x"]), int(tile["y"]))
        t_type = TileType(tile["type"])
        entity_id = tile.get("entity_id")
        if t_type == TileType.WALL:
            walls.add(pos)
        elif t_type == TileType.ENTRANCE:
            entrance = pos
        elif t_type == TileType.CORE:
            core_pos = pos
        elif t_type == TileType.TRAP and entity_id:
            traps_by_pos[pos] = entity_id
        elif t_type == TileType.GUARDIAN and entity_id:
            spec = rules.guardians[entity_id]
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
            guardians.append(g_actor)
            guardians_by_pos[pos] = g_actor
            # Store spec id cleanly inside cooldowns lookup reference
            g_actor.base_stats["_spec_id"] = entity_id  # type: ignore[assignment]
        elif t_type == TileType.ARTIFACT and entity_id:
            placed_artifact_ids.append(entity_id)

    if entrance is None or core_pos is None:
        raise ValueError("Dungeon snapshot missing Entrance or Core.")

    path = _deterministic_astar(entrance, core_pos, walls, dungeon.grid_width, dungeon.grid_height)

    # Build Attacker CombatActor via unified stat assembly
    pathway = rules.pathways[attacker.pathway_id]
    seq_spec = pathway.sequences[attacker.sequence_level]
    raider, _ = build_attacker_actor(attacker, entrance, rules, rng)

    # Build Core state
    seq_tier_bonus = max(0, 9 - dungeon.owner_sequence_level)
    core_max_hp = (
        rules.placement_rules.core_base_hp
        + seq_tier_bonus * rules.placement_rules.core_hp_per_sequence_tier
    )
    core_def = (
        rules.placement_rules.core_base_def
        + seq_tier_bonus * rules.placement_rules.core_def_per_sequence_tier
    )
    core_state: dict[str, Any] = {"hp": core_max_hp, "max_hp": core_max_hp, "def": core_def}

    # Evaluate Dungeon Corruption & apply Artifact Buffs to Defenders
    corruption_score, corruption_tier, _ = evaluate_corruption(dungeon.layout, rules)
    for idx, art_id in enumerate(placed_artifact_ids):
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

    replay_log: list[dict[str, Any]] = []

    def emit(
        tick: int,
        ev_type: str,
        message: str,
        *,
        actor: str = "SYSTEM",
        position: tuple[int, int] | None = None,
        target_position: tuple[int, int] | None = None,
        source_name: str = "",
        damage: int = 0,
        heal: int = 0,
        status: str | None = None,
        is_crit: bool = False,
        target_id: str | None = None,
        target_hp: int | None = None,
        target_max_hp: int | None = None,
        extra: dict[str, Any] | None = None,
    ) -> None:
        pos = position or (raider.x, raider.y)
        entry: dict[str, Any] = {
            "tick": tick,
            "type": ev_type,
            "actor": actor,
            "position": [pos[0], pos[1]],
            "target_position": [target_position[0], target_position[1]] if target_position else None,
            "source_name": source_name,
            "damage": damage,
            "heal": heal,
            "status": status,
            "is_crit": is_crit,
            "attacker_hp": raider.hp,
            "attacker_max_hp": raider.max_hp,
            "target_id": target_id,
            "target_hp": target_hp,
            "target_max_hp": target_max_hp,
            "core_hp": core_state["hp"],
            "core_max_hp": core_state["max_hp"],
            "corruption": corruption_score,
            "corruption_tier": corruption_tier.id,
            "message": message,
        }
        if extra:
            entry.update(extra)
        replay_log.append(entry)

    # Consumables tracking
    unused_consumables = list(attacker.equipped_consumables[: rules.max_equipped_per_raid])

    def trigger_consumables(trigger_name: str) -> None:
        triggered_indices: list[int] = []
        for idx, item_id in enumerate(unused_consumables):
            item_spec = rules.consumables.get(item_id)
            if item_spec is None or item_spec.trigger != trigger_name:
                continue
            if trigger_name == "on_low_hp":
                thresh = item_spec.trigger_threshold or 0.5
                if (raider.hp / raider.max_hp) > thresh:
                    continue
            res = EFFECT_REGISTRY.apply_effects(
                item_spec.effects,
                source_id=f"item:{item_spec.id}",
                source_name=item_spec.name,
                caster=raider,
                target=raider,
                all_defenders=guardians,
                core_state=core_state,
                rng=rng,
                allow_crit_and_dodge=False,
            )
            triggered_indices.append(idx)
            emit(
                current_tick,
                "CONSUMABLE_USED",
                f"{raider.name} triggered {item_spec.name}: {item_spec.description}",
                actor="ATTACKER",
                source_name=item_spec.name,
                heal=res.heal_amount,
            )
        for idx in reversed(triggered_indices):
            unused_consumables.pop(idx)

    current_tick = 0
    # Emit initial snapshot
    emit(
        0,
        "RAID_START",
        f"{raider.name} ({seq_spec.title}) breached {dungeon.name} [Corruption: {corruption_score} · {corruption_tier.name}].",
        actor="SYSTEM",
        position=entrance,
        extra={
            "grid_width": dungeon.grid_width,
            "grid_height": dungeon.grid_height,
            "layout": dungeon.layout,
            "path": [[p[0], p[1]] for p in path],
            "guardians": [
                {
                    "id": g.actor_id,
                    "name": g.name,
                    "x": g.x,
                    "y": g.y,
                    "hp": g.hp,
                    "max_hp": g.max_hp,
                    "tier": g.tier,
                }
                for g in guardians
            ],
        },
    )

    # Start triggers: consumables + artifact raid_start drawbacks
    trigger_consumables("on_raid_start")
    for idx, art_id in enumerate(placed_artifact_ids):
        art_spec = rules.artifacts[art_id]
        for db in art_spec.drawbacks:
            if db.trigger == "on_raid_start":
                res = EFFECT_REGISTRY.apply_effects(
                    db.effects,
                    source_id=f"art_db:{idx}:{art_spec.id}",
                    source_name=art_spec.name,
                    caster=None,
                    target=None,
                    all_defenders=guardians,
                    core_state=core_state,
                    rng=rng,
                    allow_crit_and_dodge=False,
                )
                if res.core_damage > 0 or res.self_damage_dealt > 0:
                    emit(
                        0,
                        "ARTIFACT_DRAWBACK",
                        f"{art_spec.name} drawback triggered at dawn of siege: {' '.join(res.notes)}",
                        actor="CORRUPTION",
                        source_name=art_spec.name,
                        damage=res.core_damage + res.self_damage_dealt,
                    )

    # Available attacker abilities (collected up to current sequence)
    attacker_abilities = []
    for lvl in range(9, attacker.sequence_level - 1, -1):
        attacker_abilities.extend(pathway.sequences[lvl].abilities)

    path_index = 0
    outcome = "DEFEAT"

    for tick in range(1, max_ticks + 1):
        current_tick = tick

        # 1. Corruption instability surge check
        if corruption_tier.surge_chance_per_tick > 0 and corruption_tier.effects:
            if rng.random() < corruption_tier.surge_chance_per_tick:
                res = EFFECT_REGISTRY.apply_effects(
                    corruption_tier.effects,
                    source_id=f"corruption:{corruption_tier.id}",
                    source_name=corruption_tier.name,
                    caster=None,
                    target=None,
                    all_defenders=guardians,
                    core_state=core_state,
                    rng=rng,
                    allow_crit_and_dodge=False,
                )
                emit(
                    tick,
                    "CORRUPTION_EVENT",
                    f"CORRUPTION SURGE ({corruption_tier.name})! {' '.join(res.notes)}",
                    actor="CORRUPTION",
                    source_name=corruption_tier.name,
                    damage=res.self_damage_dealt + res.core_damage,
                    status=res.status_applied,
                )

        # 2. Periodic artifact drawbacks
        for idx, art_id in enumerate(placed_artifact_ids):
            art_spec = rules.artifacts[art_id]
            for db in art_spec.drawbacks:
                if db.trigger == "on_tick" or (db.trigger == "on_every_3_ticks" and tick % 3 == 0):
                    alive_defs = [g for g in guardians if g.is_alive]
                    if not alive_defs:
                        continue
                    res = EFFECT_REGISTRY.apply_effects(
                        db.effects,
                        source_id=f"art_db:{idx}:{art_spec.id}",
                        source_name=art_spec.name,
                        caster=None,
                        target=None,
                        all_defenders=alive_defs,
                        core_state=core_state,
                        rng=rng,
                        allow_crit_and_dodge=False,
                    )
                    if res.self_damage_dealt > 0 or res.core_damage > 0:
                        emit(
                            tick,
                            "ARTIFACT_DRAWBACK",
                            f"{art_spec.name} drawback: {' '.join(res.notes)}",
                            actor="CORRUPTION",
                            source_name=art_spec.name,
                            damage=res.self_damage_dealt + res.core_damage,
                        )

        # Remove guardians slain by backlash/corruption
        for g in guardians:
            if not g.is_alive and (g.x, g.y) in guardians_by_pos:
                del guardians_by_pos[(g.x, g.y)]
                emit(
                    tick,
                    "GUARDIAN_DEFEATED",
                    f"{g.name} collapsed from Sealed Artifact backlash!",
                    actor="CORRUPTION",
                    position=(g.x, g.y),
                    target_id=g.actor_id,
                    target_hp=0,
                    target_max_hp=g.max_hp,
                )

        # 3. Tick statuses on Raider and engaged guardian
        for st_name, dealt in _tick_statuses(raider, rng):
            emit(
                tick,
                "STATUS_TICK",
                f"{raider.name} suffers {dealt} damage from {st_name}.",
                actor="STATUS",
                source_name=st_name,
                damage=dealt,
                status=st_name,
            )
        if not raider.is_alive:
            emit(tick, "RAID_DEFEAT", f"{raider.name} succumbed to occult afflictions.", actor="SYSTEM")
            outcome = "DEFEAT"
            break

        # Low-HP consumable check
        trigger_consumables("on_low_hp")

        # Tick cooldowns
        for actor_obj in [raider, *guardians]:
            for ab_id in list(actor_obj.cooldowns.keys()):
                if actor_obj.cooldowns[ab_id] > 0:
                    actor_obj.cooldowns[ab_id] -= 1

        pos = (raider.x, raider.y)
        guardian = guardians_by_pos.get(pos)

        # 4. Combat if guardian occupies current tile
        if guardian is not None and guardian.is_alive:
            if guardian.tier in {"elite", "boss", "demigod"}:
                trigger_consumables("on_elite_or_boss")

            for st_name, dealt in _tick_statuses(guardian, rng):
                emit(
                    tick,
                    "STATUS_TICK",
                    f"{guardian.name} takes {dealt} from {st_name}.",
                    actor="STATUS",
                    position=pos,
                    source_name=st_name,
                    damage=dealt,
                    status=st_name,
                    target_id=guardian.actor_id,
                    target_hp=guardian.hp,
                    target_max_hp=guardian.max_hp,
                )

            if guardian.is_alive and not raider.is_stunned:
                # Choose ready ability (highest sequence unlocked first)
                chosen_ab = None
                for ab in reversed(attacker_abilities):
                    if raider.cooldowns.get(ab.id, 0) <= 0:
                        chosen_ab = ab
                        break
                if chosen_ab is not None:
                    raider.cooldowns[chosen_ab.id] = chosen_ab.cooldown
                    res = EFFECT_REGISTRY.apply_effects(
                        chosen_ab.effects,
                        source_id=f"ab:{chosen_ab.id}",
                        source_name=chosen_ab.name,
                        caster=raider,
                        target=guardian,
                        all_defenders=guardians,
                        core_state=core_state,
                        rng=rng,
                    )
                    emit(
                        tick,
                        "ABILITY_CAST",
                        " ".join(res.notes) or f"{raider.name} cast {chosen_ab.name}!",
                        actor="ATTACKER",
                        position=pos,
                        target_position=pos,
                        source_name=chosen_ab.name,
                        damage=res.damage_dealt,
                        heal=res.heal_amount,
                        status=res.status_applied,
                        is_crit=res.is_crit,
                        target_id=guardian.actor_id,
                        target_hp=guardian.hp,
                        target_max_hp=guardian.max_hp,
                    )
                else:
                    dmg, is_crit, dodged = resolve_damage(
                        DamageData(
                            raw_amount=raider.stat("atk"),
                            damage_type="PHYSICAL",
                            can_crit=True,
                            can_dodge=True,
                            source_name="Strike",
                        ),
                        guardian,
                        raider,
                        rng,
                    )
                    msg = (
                        f"{guardian.name} dodged {raider.name}'s strike!"
                        if dodged
                        else (
                            f"CRIT! {raider.name} struck {guardian.name} for {dmg}!"
                            if is_crit
                            else f"{raider.name} struck {guardian.name} for {dmg}."
                        )
                    )
                    emit(
                        tick,
                        "ATTACK",
                        msg,
                        actor="ATTACKER",
                        position=pos,
                        target_position=pos,
                        source_name="Strike",
                        damage=dmg,
                        is_crit=is_crit,
                        target_id=guardian.actor_id,
                        target_hp=guardian.hp,
                        target_max_hp=guardian.max_hp,
                    )
            elif raider.is_stunned:
                emit(
                    tick,
                    "STUNNED_SKIP",
                    f"{raider.name} is STUNNED and loses their action!",
                    actor="ATTACKER",
                    position=pos,
                    status="STUNNED",
                )

            if not guardian.is_alive:
                del guardians_by_pos[pos]
                heal_on_kill = 0
                if raider.on_kill_heal_amount > 0:
                    before = raider.hp
                    raider.hp = min(raider.max_hp, raider.hp + raider.on_kill_heal_amount)
                    heal_on_kill = raider.hp - before
                emit(
                    tick,
                    "GUARDIAN_DEFEATED",
                    f"{guardian.name} was vanquished!"
                    + (f" (+{heal_on_kill} HP siphoned)" if heal_on_kill > 0 else ""),
                    actor="ATTACKER",
                    position=pos,
                    heal=heal_on_kill,
                    target_id=guardian.actor_id,
                    target_hp=0,
                    target_max_hp=guardian.max_hp,
                )
            elif not guardian.is_stunned:
                # Guardian counter-turn
                g_spec_id = str(guardian.base_stats.get("_spec_id", ""))
                g_spec = rules.guardians.get(g_spec_id)
                g_ab = None
                if g_spec:
                    for ab in g_spec.abilities:
                        if guardian.cooldowns.get(ab.id, 0) <= 0:
                            g_ab = ab
                            break
                if g_ab is not None:
                    guardian.cooldowns[g_ab.id] = g_ab.cooldown
                    res = EFFECT_REGISTRY.apply_effects(
                        g_ab.effects,
                        source_id=f"g_ab:{g_ab.id}",
                        source_name=g_ab.name,
                        caster=guardian,
                        target=raider,
                        all_defenders=guardians,
                        core_state=core_state,
                        rng=rng,
                    )
                    emit(
                        tick,
                        "DEFENDER_ABILITY",
                        " ".join(res.notes) or f"{guardian.name} used {g_ab.name}!",
                        actor="DEFENDER",
                        position=pos,
                        target_position=pos,
                        source_name=g_ab.name,
                        damage=res.damage_dealt,
                        heal=res.heal_amount,
                        status=res.status_applied,
                        is_crit=res.is_crit,
                        target_id=guardian.actor_id,
                        target_hp=guardian.hp,
                        target_max_hp=guardian.max_hp,
                    )
                else:
                    dmg, is_crit, dodged = resolve_damage(
                        DamageData(
                            raw_amount=guardian.stat("atk"),
                            damage_type="PHYSICAL",
                            can_crit=True,
                            can_dodge=True,
                            source_name="Counter",
                        ),
                        raider,
                        guardian,
                        rng,
                    )
                    msg = (
                        f"{raider.name} dodged {guardian.name}'s blow!"
                        if dodged
                        else (
                            f"CRIT! {guardian.name} slammed {raider.name} for {dmg}!"
                            if is_crit
                            else f"{guardian.name} hit {raider.name} for {dmg}."
                        )
                    )
                    emit(
                        tick,
                        "DEFENDER_ATTACK",
                        msg,
                        actor="DEFENDER",
                        position=pos,
                        target_position=pos,
                        source_name="Counter",
                        damage=dmg,
                        is_crit=is_crit,
                        target_id=guardian.actor_id,
                        target_hp=guardian.hp,
                        target_max_hp=guardian.max_hp,
                    )

        # 5. Core assault if standing on Dungeon Core
        elif pos == core_pos:
            if raider.is_stunned:
                emit(
                    tick,
                    "STUNNED_SKIP",
                    f"{raider.name} is STUNNED before the Dungeon Core!",
                    actor="ATTACKER",
                    position=pos,
                    status="STUNNED",
                )
            else:
                raw_core_dmg = raider.stat("atk") * 1.15
                is_crit = rng.random() < raider.stat("crit_chance")
                if is_crit:
                    raw_core_dmg *= 1.5
                mitigated = raw_core_dmg * (35.0 / (35.0 + core_state["def"]))
                dealt = max(1, int(round(mitigated)))
                core_state["hp"] = max(0, core_state["hp"] - dealt)
                emit(
                    tick,
                    "CORE_DAMAGE",
                    f"{'CRIT! ' if is_crit else ''}{raider.name} struck the Dungeon Core for {dealt}!",
                    actor="ATTACKER",
                    position=pos,
                    target_position=core_pos,
                    source_name="Core Assault",
                    damage=dealt,
                    is_crit=is_crit,
                )
                if core_state["hp"] <= 0:
                    outcome = "VICTORY"
                    emit(
                        tick,
                        "RAID_VICTORY",
                        f"VICTORY! {raider.name} shattered the Dungeon Core of {dungeon.name}!",
                        actor="ATTACKER",
                        position=core_pos,
                    )
                    break

        # 6. Advance 1 tile along deterministic A* path
        else:
            if raider.is_stunned:
                emit(
                    tick,
                    "STUNNED_SKIP",
                    f"{raider.name} is STUNNED and cannot advance.",
                    actor="ATTACKER",
                    position=pos,
                    status="STUNNED",
                )
            elif path_index + 1 < len(path):
                path_index += 1
                nx, ny = path[path_index]
                raider.x, raider.y = nx, ny
                new_pos = (nx, ny)
                emit(
                    tick,
                    "MOVE",
                    f"{raider.name} advanced to ({nx}, {ny}).",
                    actor="ATTACKER",
                    position=new_pos,
                )

                # Check trap on newly entered tile
                trap_id = traps_by_pos.pop(new_pos, None)
                if trap_id is not None:
                    trap_spec = rules.traps[trap_id]
                    if raider.disarm_charges <= 0:
                        trigger_consumables("on_first_hazard")
                    if raider.disarm_charges > 0:
                        raider.disarm_charges -= 1
                        emit(
                            tick,
                            "TRAP_DISARMED",
                            f"{raider.name} neutralized {trap_spec.name} with an occult charm!",
                            actor="ATTACKER",
                            position=new_pos,
                            source_name=trap_spec.name,
                        )
                    elif rng.random() < raider.stat("trap_resist"):
                        emit(
                            tick,
                            "TRAP_EVADED",
                            f"{raider.name} sensed and evaded {trap_spec.name}!",
                            actor="ATTACKER",
                            position=new_pos,
                            source_name=trap_spec.name,
                        )
                    else:
                        res = EFFECT_REGISTRY.apply_effects(
                            trap_spec.effects,
                            source_id=f"trap:{trap_spec.id}",
                            source_name=trap_spec.name,
                            caster=None,
                            target=raider,
                            all_defenders=guardians,
                            core_state=core_state,
                            rng=rng,
                            allow_crit_and_dodge=False,
                        )
                        emit(
                            tick,
                            "TRAP_TRIGGER",
                            f"{trap_spec.name} triggered! {' '.join(res.notes)}",
                            actor="TRAP",
                            position=new_pos,
                            source_name=trap_spec.name,
                            damage=res.damage_dealt,
                            status=res.status_applied,
                        )

                if new_pos in guardians_by_pos and raider.is_alive:
                    g = guardians_by_pos[new_pos]
                    emit(
                        tick,
                        "ENGAGE_GUARDIAN",
                        f"{raider.name} engaged {g.name} ({g.hp} HP)!",
                        actor="SYSTEM",
                        position=new_pos,
                        target_id=g.actor_id,
                        target_hp=g.hp,
                        target_max_hp=g.max_hp,
                    )

        if not raider.is_alive:
            emit(
                tick,
                "RAID_DEFEAT",
                f"DEFEAT! {raider.name} fell inside {dungeon.name}.",
                actor="SYSTEM",
            )
            outcome = "DEFEAT"
            break
    else:
        emit(
            max_ticks,
            "RAID_DEFEAT",
            f"DEFEAT! Time expired after {max_ticks} ticks before shattering the Core.",
            actor="SYSTEM",
        )
        outcome = "DEFEAT"

    return SimulationResult(
        outcome=outcome,
        turns_count=current_tick,
        corruption_score=corruption_score,
        corruption_tier=corruption_tier.id,
        replay_log=replay_log,
        summary={
            "attacker_remaining_hp": raider.hp,
            "attacker_max_hp": raider.max_hp,
            "core_remaining_hp": core_state["hp"],
            "core_max_hp": core_state["max_hp"],
            "guardians_remaining": sum(1 for g in guardians if g.is_alive),
            "guardians_total": len(guardians),
        },
    )
