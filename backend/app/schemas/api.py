from __future__ import annotations

from datetime import datetime
from typing import Any
import uuid

from pydantic import BaseModel, Field

from app.engine.schemas import DungeonLayoutPayload


class RegisterRequest(BaseModel):
    username: str = Field(min_length=3, max_length=48)
    password: str = Field(min_length=4, max_length=128)
    dungeon_name: str = Field(min_length=3, max_length=96)
    pathway_id: str
    origin_id: str = "nighthawk_defector"
    trait_id: str = "blood_oath"
    crest_id: str = "scarlet_eye"
    starter_artifact_id: str = "clockwork_monocle"
    appearance: dict[str, str] = Field(
        default_factory=lambda: {
            "hat": "top_hat",
            "coat": "crimson",
            "weapon": "silver_cane_sword",
        }
    )


class LoginRequest(BaseModel):
    username: str
    password: str


class PlayerPublic(BaseModel):
    id: uuid.UUID
    username: str
    is_demo: bool
    pathway_id: str
    sequence_level: int
    origin_id: str
    trait_id: str
    crest_id: str
    characteristics_count: int
    gold: int
    appearance_json: dict[str, str]
    equipped_gear_json: dict[str, str | None]
    owned_gear: list[str]
    army_roster: list[str]
    completed_bounties: list[str]
    artifact_inventory: list[str]
    consumable_inventory: dict[str, int]


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    player: PlayerPublic


class DungeonSummary(BaseModel):
    id: uuid.UUID
    name: str
    owner_id: uuid.UUID
    owner_username: str
    owner_pathway_id: str
    owner_sequence_level: int
    owner_crest_id: str
    original_owner_id: uuid.UUID
    state: str
    grid_width: int
    grid_height: int
    corruption_score: int
    corruption_tier: str
    guardian_count: int
    trap_count: int
    artifact_count: int
    active_raid_id: uuid.UUID | None
    version: int
    updated_at: datetime


class DungeonDetail(DungeonSummary):
    layout_json: dict[str, Any]


class LayoutSaveRequest(BaseModel):
    layout: DungeonLayoutPayload
    finalize: bool = False


class LayoutValidateResponse(BaseModel):
    valid: bool
    shortest_path: list[list[int]]
    reachable_count: int
    corruption_score: int
    corruption_tier: str
    placed_artifacts: list[str]


class LaunchRaidRequest(BaseModel):
    dungeon_id: uuid.UUID
    equipped_consumables: list[str] = Field(default_factory=list, max_length=4)
    seed: int | None = None


class InteractiveRaidStartRequest(BaseModel):
    dungeon_id: uuid.UUID
    seed: int | None = None


class InteractiveRaidCompleteRequest(BaseModel):
    outcome: str
    turns_count: int = 1
    replay_log: list[dict[str, Any]] = Field(default_factory=list)
    used_consumables: list[str] = Field(default_factory=list)


class RaidSummary(BaseModel):
    id: uuid.UUID
    attacker_id: uuid.UUID
    attacker_username: str
    defender_id: uuid.UUID
    defender_username: str
    dungeon_id: uuid.UUID
    dungeon_name: str
    seed: int
    status: str
    outcome: str | None
    turns_count: int
    equipped_consumables: list[str]
    rewards_json: dict[str, Any]
    started_at: datetime
    finished_at: datetime | None


class RaidDetail(RaidSummary):
    replay_log_json: list[dict[str, Any]]
    updated_dungeon_state: str | None = None
    updated_dungeon_owner_id: uuid.UUID | None = None


class AdvanceResponse(BaseModel):
    player: PlayerPublic
    previous_sequence: int
    new_sequence: int
    new_title: str
    characteristics_spent: int


class BuyPotionRequest(BaseModel):
    item_id: str
    quantity: int = Field(default=1, ge=1, le=10)


class BuyGearRequest(BaseModel):
    gear_id: str


class EquipGearRequest(BaseModel):
    slot: str
    gear_id: str | None = None


class RecruitUnitRequest(BaseModel):
    unit_id: str


class DismissUnitRequest(BaseModel):
    index: int = Field(ge=0)


class ClaimBountyRequest(BaseModel):
    bounty_id: str
