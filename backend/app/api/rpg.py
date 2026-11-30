from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.auth import serialize_player
from app.auth import get_current_player
from app.database import get_db
from app.engine.loader import RulesRegistry, get_rules_registry
from app.models.player import Player
from app.schemas.api import (
    BuyGearRequest,
    BuyPotionRequest,
    ClaimBountyRequest,
    DismissUnitRequest,
    EquipGearRequest,
    RecruitUnitRequest,
)
from app.services.rpg_service import (
    buy_gear_locked,
    buy_potion_locked,
    claim_bounty_locked,
    dismiss_army_unit_locked,
    equip_gear_locked,
    recruit_army_unit_locked,
)

router = APIRouter(prefix="/api", tags=["rpg"])


@router.post("/shop/buy-potion")
def buy_potion(
    req: BuyPotionRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> dict[str, Any]:
    res = buy_potion_locked(
        db,
        player_id=current_player.id,
        item_id=req.item_id,
        quantity=req.quantity,
        rules=rules,
    )
    return {
        "player": serialize_player(res["player"]).model_dump(mode="json"),
        "item_id": res["item_id"],
        "quantity": res["quantity"],
        "gold_spent": res["gold_spent"],
    }


@router.post("/shop/buy-gear")
def buy_gear(
    req: BuyGearRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> dict[str, Any]:
    res = buy_gear_locked(
        db, player_id=current_player.id, gear_id=req.gear_id, rules=rules
    )
    return {
        "player": serialize_player(res["player"]).model_dump(mode="json"),
        "gear_id": res["gear_id"],
        "gold_spent": res["gold_spent"],
    }


@router.post("/players/equip-gear")
def equip_gear(
    req: EquipGearRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> dict[str, Any]:
    res = equip_gear_locked(
        db,
        player_id=current_player.id,
        slot=req.slot,
        gear_id=req.gear_id,
        rules=rules,
    )
    return {
        "player": serialize_player(res["player"]).model_dump(mode="json"),
        "equipped_gear": res["equipped_gear"],
    }


@router.post("/army/recruit")
def recruit_unit(
    req: RecruitUnitRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> dict[str, Any]:
    res = recruit_army_unit_locked(
        db, player_id=current_player.id, unit_id=req.unit_id, rules=rules
    )
    return {
        "player": serialize_player(res["player"]).model_dump(mode="json"),
        "unit_id": res["unit_id"],
        "gold_spent": res["gold_spent"],
        "army_roster": res["army_roster"],
    }


@router.post("/army/dismiss")
def dismiss_unit(
    req: DismissUnitRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
) -> dict[str, Any]:
    res = dismiss_army_unit_locked(
        db, player_id=current_player.id, index=req.index
    )
    return {
        "player": serialize_player(res["player"]).model_dump(mode="json"),
        "dismissed_unit": res["dismissed_unit"],
        "army_roster": res["army_roster"],
    }


@router.post("/bounties/claim")
def claim_bounty(
    req: ClaimBountyRequest,
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> dict[str, Any]:
    res = claim_bounty_locked(
        db, player_id=current_player.id, bounty_id=req.bounty_id, rules=rules
    )
    return {
        "player": serialize_player(res["player"]).model_dump(mode="json"),
        "bounty_id": res["bounty_id"],
        "reward_gold": res["reward_gold"],
        "reward_potions": res["reward_potions"],
        "reward_gear": res["reward_gear"],
    }
