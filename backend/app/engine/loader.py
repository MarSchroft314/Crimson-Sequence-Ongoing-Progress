from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Any

import yaml

from app.config import get_settings
from app.engine.schemas import (
    ArmyConfig,
    ArmyUnitSpec,
    ArtifactSpec,
    ArtifactsConfig,
    BountySpec,
    CharacterCreationConfig,
    ConsumableSpec,
    CorruptionTierSpec,
    EntitiesConfig,
    GearSpec,
    GuardianSpec,
    ItemsConfig,
    NpcSpec,
    NpcsConfig,
    PathwaysConfig,
    PathwaySpec,
    PlacementRulesConfig,
    TrapSpec,
)


@dataclass(frozen=True)
class RulesRegistry:
    pathways: dict[str, PathwaySpec]
    character_creation: CharacterCreationConfig
    placement_rules: PlacementRulesConfig
    guardians: dict[str, GuardianSpec]
    traps: dict[str, TrapSpec]
    artifacts: dict[str, ArtifactSpec]
    corruption_tiers: list[CorruptionTierSpec]
    consumables: dict[str, ConsumableSpec]
    gear: dict[str, GearSpec]
    max_equipped_per_raid: int
    max_squad_size: int
    army_units: dict[str, ArmyUnitSpec]
    npcs: dict[str, NpcSpec]
    bounties: dict[str, BountySpec]

    def to_public_dict(self) -> dict[str, Any]:
        return {
            "pathways": {
                k: v.model_dump(by_alias=True) for k, v in self.pathways.items()
            },
            "character_creation": self.character_creation.model_dump(by_alias=True),
            "placement_rules": self.placement_rules.model_dump(by_alias=True),
            "guardians": {
                k: v.model_dump(by_alias=True) for k, v in self.guardians.items()
            },
            "traps": {k: v.model_dump(by_alias=True) for k, v in self.traps.items()},
            "artifacts": {
                k: v.model_dump(by_alias=True) for k, v in self.artifacts.items()
            },
            "corruption_tiers": [
                t.model_dump(by_alias=True) for t in self.corruption_tiers
            ],
            "consumables": {
                k: v.model_dump(by_alias=True) for k, v in self.consumables.items()
            },
            "gear": {k: v.model_dump(by_alias=True) for k, v in self.gear.items()},
            "max_equipped_per_raid": self.max_equipped_per_raid,
            "max_squad_size": self.max_squad_size,
            "army_units": {
                k: v.model_dump(by_alias=True) for k, v in self.army_units.items()
            },
            "npcs": {k: v.model_dump(by_alias=True) for k, v in self.npcs.items()},
            "bounties": {
                k: v.model_dump(by_alias=True) for k, v in self.bounties.items()
            },
        }


def _load_yaml(path: Path) -> dict[str, Any]:
    if not path.exists():
        raise FileNotFoundError(f"Missing ruleset file: {path}")
    with path.open("r", encoding="utf-8") as fh:
        data = yaml.safe_load(fh)
    if not isinstance(data, dict):
        raise ValueError(f"Invalid YAML root mapping in {path}")
    return data


def load_rules(config_dir: Path | None = None) -> RulesRegistry:
    base = config_dir or get_settings().resolved_config_dir

    pathways_cfg = PathwaysConfig.model_validate(_load_yaml(base / "pathways.yaml"))
    char_cfg = CharacterCreationConfig.model_validate(
        _load_yaml(base / "character_creation.yaml")
    )
    entities_cfg = EntitiesConfig.model_validate(_load_yaml(base / "entities.yaml"))
    artifacts_cfg = ArtifactsConfig.model_validate(_load_yaml(base / "artifacts.yaml"))
    items_cfg = ItemsConfig.model_validate(_load_yaml(base / "items.yaml"))
    army_cfg = ArmyConfig.model_validate(_load_yaml(base / "army.yaml"))
    npcs_cfg = NpcsConfig.model_validate(_load_yaml(base / "npcs.yaml"))

    for art_id in char_cfg.starter_artifacts:
        if art_id not in artifacts_cfg.artifacts:
            raise ValueError(
                f"character_creation.yaml references unknown starter artifact '{art_id}'"
            )

    for origin in char_cfg.origins.values():
        for item_id in origin.starter_consumables:
            if item_id not in items_cfg.consumables:
                raise ValueError(
                    f"Origin '{origin.id}' references unknown consumable '{item_id}'"
                )

    for bounty in npcs_cfg.bounties.values():
        for item_id in bounty.reward_potions:
            if item_id not in items_cfg.consumables:
                raise ValueError(
                    f"Bounty '{bounty.id}' references unknown potion '{item_id}'"
                )
        if bounty.reward_gear and bounty.reward_gear not in items_cfg.gear:
            raise ValueError(
                f"Bounty '{bounty.id}' references unknown gear '{bounty.reward_gear}'"
            )

    sorted_tiers = sorted(artifacts_cfg.corruption_tiers, key=lambda t: t.min_score)

    return RulesRegistry(
        pathways=pathways_cfg.pathways,
        character_creation=char_cfg,
        placement_rules=entities_cfg.placement_rules,
        guardians=entities_cfg.guardians,
        traps=entities_cfg.traps,
        artifacts=artifacts_cfg.artifacts,
        corruption_tiers=sorted_tiers,
        consumables=items_cfg.consumables,
        gear=items_cfg.gear,
        max_equipped_per_raid=items_cfg.max_equipped_per_raid,
        max_squad_size=army_cfg.max_squad_size,
        army_units=army_cfg.units,
        npcs=npcs_cfg.npcs,
        bounties=npcs_cfg.bounties,
    )


_cached_rules: RulesRegistry | None = None


def get_rules_registry() -> RulesRegistry:
    global _cached_rules
    if _cached_rules is None:
        _cached_rules = load_rules()
    return _cached_rules


def reload_rules_registry(config_dir: Path | None = None) -> RulesRegistry:
    global _cached_rules
    _cached_rules = load_rules(config_dir)
    return _cached_rules
