from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import (
    create_access_token,
    get_current_player,
    hash_password,
    verify_password,
)
from app.database import get_db
from app.engine.corruption import evaluate_corruption
from app.engine.loader import RulesRegistry, get_rules_registry
from app.engine.validator import validate_dungeon_layout
from app.models.dungeon import Dungeon, DungeonState
from app.models.player import Player
from app.schemas.api import AuthResponse, LoginRequest, PlayerPublic, RegisterRequest
from app.seed import _make_grid_tiles, reset_demo_world, seed_world_if_needed

router = APIRouter(prefix="/api/auth", tags=["auth"])


def serialize_player(player: Player) -> PlayerPublic:
    return PlayerPublic(
        id=player.id,
        username=player.username,
        is_demo=player.is_demo,
        pathway_id=player.pathway_id,
        sequence_level=player.sequence_level,
        origin_id=player.origin_id,
        trait_id=player.trait_id,
        crest_id=player.crest_id,
        characteristics_count=player.characteristics_count,
        gold=player.gold,
        appearance_json=dict(player.appearance_json or {}),
        equipped_gear_json=dict(player.equipped_gear_json or {}),
        owned_gear=list(player.owned_gear or []),
        army_roster=list(player.army_roster or []),
        completed_bounties=list(player.completed_bounties or []),
        artifact_inventory=list(player.artifact_inventory or []),
        consumable_inventory=dict(player.consumable_inventory or {}),
    )


def _build_starter_layout(starter_artifact_id: str) -> dict:
    specials = {
        (0, 4): ("ENTRANCE", None),
        (9, 5): ("CORE", None),
        (3, 2): ("WALL", None),
        (3, 3): ("WALL", None),
        (3, 4): ("WALL", None),
        (6, 5): ("WALL", None),
        (6, 6): ("WALL", None),
        (4, 4): ("TRAP", "runic_snare"),
        (7, 5): ("GUARDIAN", "clockwork_hound"),
        (1, 1): ("ARTIFACT", starter_artifact_id),
    }
    return _make_grid_tiles(specials)


@router.post("/register", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
def register_character(
    req: RegisterRequest,
    db: Session = Depends(get_db),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> AuthResponse:
    if req.pathway_id not in rules.pathways:
        raise HTTPException(status_code=400, detail={"code": "INVALID_PATHWAY", "message": f"Unknown pathway '{req.pathway_id}'."})
    if req.origin_id not in rules.character_creation.origins:
        raise HTTPException(status_code=400, detail={"code": "INVALID_ORIGIN", "message": f"Unknown origin '{req.origin_id}'."})
    if req.trait_id not in rules.character_creation.traits:
        raise HTTPException(status_code=400, detail={"code": "INVALID_TRAIT", "message": f"Unknown trait '{req.trait_id}'."})
    crest_ids = {c.id for c in rules.character_creation.crests}
    if req.crest_id not in crest_ids:
        raise HTTPException(status_code=400, detail={"code": "INVALID_CREST", "message": f"Unknown crest '{req.crest_id}'."})
    if req.starter_artifact_id not in rules.character_creation.starter_artifacts:
        raise HTTPException(status_code=400, detail={"code": "INVALID_STARTER_ARTIFACT", "message": f"Invalid starter artifact '{req.starter_artifact_id}'."})

    existing = db.scalar(select(Player).where(Player.username == req.username.strip()))
    if existing is not None:
        raise HTTPException(status_code=409, detail={"code": "USERNAME_TAKEN", "message": "That Beyonder alias is already claimed."})

    origin = rules.character_creation.origins[req.origin_id]
    starter_wpn = str(req.appearance.get("weapon", "silver_cane_sword"))
    if starter_wpn not in rules.gear:
        starter_wpn = "silver_cane_sword"
    appearance = {
        "hat": str(req.appearance.get("hat", "top_hat")),
        "coat": str(req.appearance.get("coat", "crimson")),
        "weapon": starter_wpn,
    }
    owned_gear = [starter_wpn]
    if "victorian_trenchcoat" not in owned_gear:
        owned_gear.append("victorian_trenchcoat")

    player = Player(
        username=req.username.strip(),
        password_hash=hash_password(req.password),
        is_demo=False,
        pathway_id=req.pathway_id,
        sequence_level=9,
        origin_id=req.origin_id,
        trait_id=req.trait_id,
        crest_id=req.crest_id,
        characteristics_count=0,
        gold=220,
        appearance_json=appearance,
        equipped_gear_json={
            "weapon": starter_wpn,
            "coat": "victorian_trenchcoat",
            "charm": None,
        },
        owned_gear=owned_gear,
        army_roster=["clockwork_vanguard", "nighthawk_rifleman", "ally_clockwork_hound"],
        completed_bounties=[],
        artifact_inventory=[req.starter_artifact_id],
        consumable_inventory=dict(origin.starter_consumables),
    )
    db.add(player)
    db.flush()

    layout = _build_starter_layout(req.starter_artifact_id)
    validate_dungeon_layout(
        layout, 10, 10, rules, allowed_artifacts={req.starter_artifact_id}
    )
    corr_score, corr_tier, _ = evaluate_corruption(layout, rules)

    dungeon = Dungeon(
        name=req.dungeon_name.strip(),
        owner_id=player.id,
        original_owner_id=player.id,
        state=DungeonState.PEACEFUL,
        grid_width=10,
        grid_height=10,
        layout_json=layout,
        corruption_score=corr_score,
        corruption_tier=corr_tier.id,
        version=1,
    )
    db.add(dungeon)
    db.commit()
    db.refresh(player)

    token = create_access_token(player.id, player.username)
    return AuthResponse(access_token=token, player=serialize_player(player))


@router.post("/login", response_model=AuthResponse)
def login(req: LoginRequest, db: Session = Depends(get_db)) -> AuthResponse:
    player = db.scalar(select(Player).where(Player.username == req.username.strip()))
    if player is None or not verify_password(req.password, player.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "INVALID_CREDENTIALS", "message": "Invalid username or occult passphrase."},
        )
    token = create_access_token(player.id, player.username)
    return AuthResponse(access_token=token, player=serialize_player(player))


@router.post("/demo", response_model=AuthResponse)
def demo_login(
    db: Session = Depends(get_db),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> AuthResponse:
    demo_player = seed_world_if_needed(db, rules)
    token = create_access_token(demo_player.id, demo_player.username)
    return AuthResponse(access_token=token, player=serialize_player(demo_player))


@router.post("/demo/reset", response_model=AuthResponse)
def demo_reset(
    db: Session = Depends(get_db),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> AuthResponse:
    demo_player = reset_demo_world(db, rules)
    token = create_access_token(demo_player.id, demo_player.username)
    return AuthResponse(access_token=token, player=serialize_player(demo_player))


@router.get("/me", response_model=PlayerPublic)
def get_me(current_player: Player = Depends(get_current_player)) -> PlayerPublic:
    return serialize_player(current_player)
