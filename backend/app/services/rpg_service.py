from __future__ import annotations

from typing import Any
import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.engine.loader import RulesRegistry
from app.models.dungeon import Dungeon
from app.models.player import Player
from app.models.raid import Raid, RaidOutcome
from app.services.state_machine import ServiceError


def buy_potion_locked(
    db: Session, *, player_id: uuid.UUID, item_id: str, quantity: int, rules: RulesRegistry
) -> dict[str, Any]:
    if quantity < 1 or quantity > 10:
        raise ServiceError(400, "INVALID_QUANTITY", "Quantity must be between 1 and 10.")
    spec = rules.consumables.get(item_id)
    if spec is None:
        raise ServiceError(404, "UNKNOWN_POTION", f"Unknown potion '{item_id}'.")

    player = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if player is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player not found.")

    total_cost = spec.price * quantity
    if player.gold < total_cost:
        raise ServiceError(
            400,
            "INSUFFICIENT_GOLD",
            f"Need {total_cost} Spirit Echoes for {quantity}x {spec.name} (you have {player.gold}).",
        )

    player.gold -= total_cost
    inv = dict(player.consumable_inventory or {})
    inv[item_id] = inv.get(item_id, 0) + quantity
    player.consumable_inventory = inv
    db.commit()
    db.refresh(player)
    return {
        "player": player,
        "item_id": item_id,
        "quantity": quantity,
        "gold_spent": total_cost,
    }


def buy_gear_locked(
    db: Session, *, player_id: uuid.UUID, gear_id: str, rules: RulesRegistry
) -> dict[str, Any]:
    spec = rules.gear.get(gear_id)
    if spec is None:
        raise ServiceError(404, "UNKNOWN_GEAR", f"Unknown gear '{gear_id}'.")

    player = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if player is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player not found.")

    owned = list(player.owned_gear or [])
    if gear_id in owned:
        raise ServiceError(409, "GEAR_ALREADY_OWNED", f"You already own '{spec.name}'.")

    if player.gold < spec.price:
        raise ServiceError(
            400,
            "INSUFFICIENT_GOLD",
            f"Need {spec.price} Spirit Echoes for {spec.name} (you have {player.gold}).",
        )

    player.gold -= spec.price
    owned.append(gear_id)
    player.owned_gear = owned

    # Auto-equip if slot empty
    equipped = dict(player.equipped_gear_json or {})
    if not equipped.get(spec.slot):
        equipped[spec.slot] = gear_id
        player.equipped_gear_json = equipped
        if spec.slot == "weapon" and gear_id in {w.id for w in rules.character_creation.appearances.weapons}:
            app_cfg = dict(player.appearance_json or {})
            app_cfg["weapon"] = gear_id
            player.appearance_json = app_cfg

    db.commit()
    db.refresh(player)
    return {"player": player, "gear_id": gear_id, "gold_spent": spec.price}


def equip_gear_locked(
    db: Session, *, player_id: uuid.UUID, slot: str, gear_id: str | None, rules: RulesRegistry
) -> dict[str, Any]:
    if slot not in {"weapon", "coat", "charm"}:
        raise ServiceError(400, "INVALID_SLOT", f"Invalid gear slot '{slot}'.")

    player = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if player is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player not found.")

    equipped = dict(player.equipped_gear_json or {})
    if gear_id is None:
        equipped[slot] = None
    else:
        spec = rules.gear.get(gear_id)
        if spec is None:
            raise ServiceError(404, "UNKNOWN_GEAR", f"Unknown gear '{gear_id}'.")
        if spec.slot != slot:
            raise ServiceError(400, "SLOT_MISMATCH", f"'{spec.name}' fits slot '{spec.slot}', not '{slot}'.")
        if gear_id not in (player.owned_gear or []):
            raise ServiceError(403, "GEAR_NOT_OWNED", f"You do not own '{spec.name}'.")
        equipped[slot] = gear_id
        if slot == "weapon" and gear_id in {w.id for w in rules.character_creation.appearances.weapons}:
            app_cfg = dict(player.appearance_json or {})
            app_cfg["weapon"] = gear_id
            player.appearance_json = app_cfg

    player.equipped_gear_json = equipped
    db.commit()
    db.refresh(player)
    return {"player": player, "equipped_gear": equipped}


def recruit_army_unit_locked(
    db: Session, *, player_id: uuid.UUID, unit_id: str, rules: RulesRegistry
) -> dict[str, Any]:
    unit = rules.army_units.get(unit_id)
    if unit is None:
        raise ServiceError(404, "UNKNOWN_UNIT", f"Unknown army unit '{unit_id}'.")

    player = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if player is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player not found.")

    roster = list(player.army_roster or [])
    if len(roster) >= rules.max_squad_size:
        raise ServiceError(
            409,
            "SQUAD_FULL",
            f"Your Army Squad is already at maximum capacity ({rules.max_squad_size}/{rules.max_squad_size}). Dismiss a unit first.",
        )

    if player.gold < unit.recruit_cost:
        raise ServiceError(
            400,
            "INSUFFICIENT_GOLD",
            f"Recruiting {unit.name} costs {unit.recruit_cost} Spirit Echoes (you have {player.gold}).",
        )

    player.gold -= unit.recruit_cost
    roster.append(unit_id)
    player.army_roster = roster
    db.commit()
    db.refresh(player)
    return {
        "player": player,
        "unit_id": unit_id,
        "gold_spent": unit.recruit_cost,
        "army_roster": roster,
    }


def dismiss_army_unit_locked(
    db: Session, *, player_id: uuid.UUID, index: int
) -> dict[str, Any]:
    player = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if player is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player not found.")

    roster = list(player.army_roster or [])
    if index < 0 or index >= len(roster):
        raise ServiceError(400, "INVALID_UNIT_INDEX", "Invalid squad slot index.")

    removed = roster.pop(index)
    player.army_roster = roster
    db.commit()
    db.refresh(player)
    return {"player": player, "dismissed_unit": removed, "army_roster": roster}


def claim_bounty_locked(
    db: Session, *, player_id: uuid.UUID, bounty_id: str, rules: RulesRegistry
) -> dict[str, Any]:
    bounty = rules.bounties.get(bounty_id)
    if bounty is None:
        raise ServiceError(404, "UNKNOWN_BOUNTY", f"Unknown bounty '{bounty_id}'.")

    player = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if player is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player not found.")

    claimed = list(player.completed_bounties or [])
    if bounty_id in claimed:
        raise ServiceError(409, "BOUNTY_ALREADY_CLAIMED", f"Bounty '{bounty.name}' already claimed.")

    # Verify bounty condition deterministically from authoritative DB state
    cond = bounty.condition_type
    satisfied = False
    if cond == "win_raid":
        win = db.scalar(
            select(Raid).where(Raid.attacker_id == player_id, Raid.outcome == RaidOutcome.VICTORY)
        )
        satisfied = win is not None
    elif cond == "squad_size_4":
        satisfied = len(player.army_roster or []) >= 4
    elif cond == "sequence_8":
        satisfied = player.sequence_level <= 8
    elif cond == "win_abyssal":
        abyss_win = db.scalar(
            select(Raid)
            .join(Dungeon, Raid.dungeon_id == Dungeon.id)
            .where(
                Raid.attacker_id == player_id,
                Raid.outcome == RaidOutcome.VICTORY,
                Dungeon.corruption_tier == "ABYSSAL_BREACH",
            )
        )
        satisfied = abyss_win is not None

    if not satisfied:
        raise ServiceError(
            400,
            "BOUNTY_INCOMPLETE",
            f"Condition not yet met for '{bounty.name}': {bounty.description}",
        )

    claimed.append(bounty_id)
    player.completed_bounties = claimed
    player.gold += bounty.reward_gold

    cons = dict(player.consumable_inventory or {})
    for pid, qty in bounty.reward_potions.items():
        if pid in rules.consumables:
            cons[pid] = cons.get(pid, 0) + qty
    player.consumable_inventory = cons

    if bounty.reward_gear and bounty.reward_gear in rules.gear:
        owned = list(player.owned_gear or [])
        if bounty.reward_gear not in owned:
            owned.append(bounty.reward_gear)
        player.owned_gear = owned

    db.commit()
    db.refresh(player)
    return {
        "player": player,
        "bounty_id": bounty_id,
        "reward_gold": bounty.reward_gold,
        "reward_potions": dict(bounty.reward_potions),
        "reward_gear": bounty.reward_gear,
    }
