from __future__ import annotations

from typing import Any

from app.engine.loader import RulesRegistry
from app.engine.schemas import CorruptionTierSpec, TileType


def evaluate_corruption(
    layout: dict[str, Any], rules: RulesRegistry
) -> tuple[int, CorruptionTierSpec, list[str]]:
    """Compute total Corruption score, active tier, and placed artifact IDs."""
    total_score = 0
    placed_artifacts: list[str] = []

    for tile in layout.get("tiles", []):
        if tile.get("type") == TileType.ARTIFACT.value or tile.get("type") == TileType.ARTIFACT:
            entity_id = tile.get("entity_id")
            if entity_id and entity_id in rules.artifacts:
                artifact = rules.artifacts[entity_id]
                total_score += artifact.corruption_cost
                placed_artifacts.append(entity_id)

    active_tier = rules.corruption_tiers[-1]
    for tier in rules.corruption_tiers:
        if tier.min_score <= total_score <= tier.max_score:
            active_tier = tier
            break

    return total_score, active_tier, placed_artifacts
