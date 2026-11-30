from __future__ import annotations

from enum import StrEnum
from typing import Any, Literal

from pydantic import BaseModel, Field, field_validator, model_validator


class EffectOpcode(StrEnum):
    DAMAGE = "damage"
    HEAL = "heal"
    LIFESTEAL = "lifesteal"
    APPLY_STATUS = "apply_status"
    CLEANSE = "cleanse"
    STAT_MOD = "stat_mod"
    SELF_DAMAGE = "self_damage"
    CORE_DAMAGE = "core_damage"
    DISARM_TRAP = "disarm_trap"
    ON_KILL_HEAL = "on_kill_heal"


class TileType(StrEnum):
    FLOOR = "FLOOR"
    WALL = "WALL"
    ENTRANCE = "ENTRANCE"
    CORE = "CORE"
    TRAP = "TRAP"
    GUARDIAN = "GUARDIAN"
    ARTIFACT = "ARTIFACT"


class EffectSpec(BaseModel):
    opcode: EffectOpcode
    amount: int = 0
    scale_atk: float = 0.0
    ratio: float = 0.0
    damage_type: str = "PHYSICAL"
    bypass_armor: bool = False
    status: str | None = None
    duration: int = 1
    potency: float = 0.0
    stat: str | None = None
    kind: Literal["flat", "pct"] = "flat"
    value: float = 0.0
    target: str = "target"
    statuses: list[str] = Field(default_factory=list)
    charges: int = 0


class PassiveSpec(BaseModel):
    id: str
    name: str
    description: str = ""
    effects: list[EffectSpec] = Field(default_factory=list)


class AbilityVfxSpec(BaseModel):
    animation: str = "cinder_cleave"
    sheet: str = ""
    primary_color: str = "#d8b467"
    secondary_color: str = "#ffffff"
    accent_color: str = "#ef4444"
    radius: float = 155.0
    duration: float = 0.58
    shake: float = 0.45


class AbilitySpec(BaseModel):
    id: str
    name: str
    cooldown: int = 2
    trigger: str = "on_attack"
    description: str = ""
    effects: list[EffectSpec] = Field(default_factory=list)
    vfx: AbilityVfxSpec = Field(default_factory=AbilityVfxSpec)


class BaseStatsSpec(BaseModel):
    max_hp: int
    atk: int
    def_: int = Field(alias="def")
    speed: int = 100
    crit_chance: float = 0.1
    dodge_chance: float = 0.05
    trap_resist: float = 0.0

    model_config = {"populate_by_name": True}


class SequenceSpec(BaseModel):
    title: str
    characteristics_required: int = 0
    lore: str = ""
    base_stats: BaseStatsSpec
    passives: list[PassiveSpec] = Field(default_factory=list)
    abilities: list[AbilitySpec] = Field(default_factory=list)


class PathwaySpec(BaseModel):
    id: str
    name: str
    archetype: str
    tarot_name: str = ""
    tarot_numeral: str = ""
    group: str = "Mysteries"
    theme_color: str
    secondary_color: str = "#f8fafc"
    demigod_title: str = "Sequence 4 Demigod"
    sigil: str = "scarlet_eye"
    default_hat: str = "top_hat"
    default_coat: str = "crimson"
    default_weapon: str = "silver_cane_sword"
    summary: str
    sequences: dict[int, SequenceSpec]
    ultimate_ability: AbilitySpec | None = None


class PathwaysConfig(BaseModel):
    version: str
    pathways: dict[str, PathwaySpec]


class OriginSpec(BaseModel):
    id: str
    name: str
    subtitle: str
    description: str
    effects: list[EffectSpec] = Field(default_factory=list)
    starter_consumables: dict[str, int] = Field(default_factory=dict)


class TraitSpec(BaseModel):
    id: str
    name: str
    description: str
    effects: list[EffectSpec] = Field(default_factory=list)


class CrestSpec(BaseModel):
    id: str
    name: str
    motto: str


class AppearanceOptionSpec(BaseModel):
    id: str
    name: str
    sprite: str | None = None
    color: str | None = None


class AppearanceCatalogSpec(BaseModel):
    hats: list[AppearanceOptionSpec] = Field(default_factory=list)
    coats: list[AppearanceOptionSpec] = Field(default_factory=list)
    weapons: list[AppearanceOptionSpec] = Field(default_factory=list)


class CharacterPresetSpec(BaseModel):
    id: str
    name: str
    subtitle: str
    dungeon_name: str
    pathway_id: str
    origin_id: str
    trait_id: str
    crest_id: str
    starter_artifact_id: str
    appearance: dict[str, str] = Field(default_factory=dict)


class RivalLoreSpec(BaseModel):
    name: str
    title: str
    portrait: str
    bio: str


class CharacterCreationConfig(BaseModel):
    version: str
    origins: dict[str, OriginSpec]
    traits: dict[str, TraitSpec]
    crests: list[CrestSpec]
    starter_artifacts: list[str]
    appearances: AppearanceCatalogSpec = Field(default_factory=AppearanceCatalogSpec)
    presets: list[CharacterPresetSpec] = Field(default_factory=list)
    rival_lore: dict[str, RivalLoreSpec] = Field(default_factory=dict)


class PlacementRulesConfig(BaseModel):
    grid_width: int = 10
    grid_height: int = 10
    max_traps: int = 6
    max_guardians: int = 6
    max_guardian_cost: int = 12
    max_artifacts: int = 3
    core_base_hp: int = 75
    core_hp_per_sequence_tier: int = 20
    core_base_def: int = 2
    core_def_per_sequence_tier: int = 2


class GuardianSpec(BaseModel):
    id: str
    name: str
    category: Literal["monster", "powered_human", "demigod"] = "monster"
    tier: Literal["minion", "standard", "elite", "boss", "demigod"]
    archetype: str
    placement_cost: int = 1
    attack_range: int = 1
    sigil: str
    sprite: str = ""
    lore: str
    base_stats: BaseStatsSpec
    passives: list[PassiveSpec] = Field(default_factory=list)
    abilities: list[AbilitySpec] = Field(default_factory=list)


class TrapSpec(BaseModel):
    id: str
    name: str
    sigil: str
    sprite: str = ""
    lore: str
    effects: list[EffectSpec] = Field(default_factory=list)


class EntitiesConfig(BaseModel):
    version: str
    placement_rules: PlacementRulesConfig
    guardians: dict[str, GuardianSpec]
    traps: dict[str, TrapSpec]


class DrawbackSpec(BaseModel):
    trigger: str
    effects: list[EffectSpec] = Field(min_length=1)


class ArtifactSpec(BaseModel):
    id: str
    name: str
    grade: int = Field(ge=1, le=3)
    corruption_cost: int = Field(gt=0)
    sigil: str
    lore: str
    buff_summary: str
    drawback_summary: str
    buffs: list[EffectSpec] = Field(min_length=1)
    raider_passive_effects: list[EffectSpec] = Field(default_factory=list)
    drawbacks: list[DrawbackSpec] = Field(min_length=1)

    @field_validator("buffs", "drawbacks")
    @classmethod
    def ensure_non_empty(cls, v: list[Any]) -> list[Any]:
        if not v:
            raise ValueError("Sealed Artifacts must declare buffs and mandatory drawbacks.")
        return v


class CorruptionTierSpec(BaseModel):
    id: str
    name: str
    min_score: int
    max_score: int
    color: str
    description: str
    surge_chance_per_tick: float = 0.0
    effects: list[EffectSpec] = Field(default_factory=list)


class ArtifactsConfig(BaseModel):
    version: str
    artifacts: dict[str, ArtifactSpec]
    corruption_tiers: list[CorruptionTierSpec]


class ConsumableSpec(BaseModel):
    id: str
    name: str
    sigil: str
    sprite: str = ""
    price: int = 50
    rarity: str
    trigger: str
    trigger_threshold: float | None = None
    hotkey_usable: bool = True
    aoe_radius: int = 0
    lore: str
    description: str
    effects: list[EffectSpec] = Field(min_length=1)


class GearSpec(BaseModel):
    id: str
    name: str
    slot: Literal["weapon", "coat", "charm"]
    price: int = 100
    attack_range: int = 1
    sprite: str = ""
    lore: str
    description: str
    effects: list[EffectSpec] = Field(min_length=1)


class ItemsConfig(BaseModel):
    version: str
    max_equipped_per_raid: int = 4
    consumables: dict[str, ConsumableSpec]
    gear: dict[str, GearSpec] = Field(default_factory=dict)


class ArmyUnitSpec(BaseModel):
    id: str
    name: str
    unit_type: Literal["human", "monster"] = "human"
    role: Literal["tank", "ranged", "healer", "assassin", "caster", "elite", "siege", "summoner"]
    faction: str = "Church Nighthawks"
    recruit_cost: int = 70
    attack_range: int = 1
    sprite: str = ""
    lore: str
    base_stats: BaseStatsSpec
    ability: AbilitySpec


class ArmyConfig(BaseModel):
    version: str
    max_squad_size: int = 4
    units: dict[str, ArmyUnitSpec]


class DialogueLineSpec(BaseModel):
    prompt: str
    reply: str


class NpcSpec(BaseModel):
    id: str
    name: str
    title: str
    station: str
    hub_pos: list[int] = Field(min_length=2, max_length=2)
    service: str
    sprite: str = ""
    portrait: str = ""
    greeting: str
    dialogue: list[DialogueLineSpec] = Field(default_factory=list)


class BountySpec(BaseModel):
    id: str
    name: str
    description: str
    condition_type: str
    reward_gold: int = 100
    reward_potions: dict[str, int] = Field(default_factory=dict)
    reward_gear: str | None = None


class NpcsConfig(BaseModel):
    version: str
    npcs: dict[str, NpcSpec]
    bounties: dict[str, BountySpec]


class TilePayload(BaseModel):
    x: int
    y: int
    type: TileType
    entity_id: str | None = None

    @model_validator(mode="after")
    def strip_blank_entity(self) -> "TilePayload":
        if self.entity_id is not None and not self.entity_id.strip():
            self.entity_id = None
        return self


class DungeonLayoutPayload(BaseModel):
    tiles: list[TilePayload]
