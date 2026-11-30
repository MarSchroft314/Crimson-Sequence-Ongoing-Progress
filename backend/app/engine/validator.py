from __future__ import annotations

from collections import deque
from dataclasses import dataclass, field
from typing import Any

from app.engine.corruption import evaluate_corruption
from app.engine.loader import RulesRegistry
from app.engine.schemas import TileType


class LayoutValidationError(Exception):
    def __init__(
        self, code: str, message: str, details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.details = details or {}


@dataclass
class ValidationResult:
    valid: bool
    shortest_path: list[list[int]]
    reachable_count: int
    corruption_score: int
    corruption_tier: str
    placed_artifacts: list[str] = field(default_factory=list)
    errors: list[dict[str, Any]] = field(default_factory=list)


# Orthogonal 4-directional movement order (deterministic)
_DIRS: tuple[tuple[int, int], ...] = ((0, -1), (-1, 0), (1, 0), (0, 1))


def validate_dungeon_layout(
    layout: dict[str, Any],
    grid_width: int,
    grid_height: int,
    rules: RulesRegistry,
    allowed_artifacts: set[str] | None = None,
) -> ValidationResult:
    """Validate structural invariants, entity caps, artifact ownership, and Entrance->Core BFS reachability."""
    tiles = layout.get("tiles")
    if not isinstance(tiles, list):
        raise LayoutValidationError(
            "INVALID_LAYOUT_FORMAT",
            "Layout must contain a 'tiles' list.",
        )

    grid: dict[tuple[int, int], tuple[TileType, str | None]] = {}
    entrances: list[tuple[int, int]] = []
    cores: list[tuple[int, int]] = []
    trap_count = 0
    guardian_count = 0
    guardian_cost_total = 0
    artifact_count = 0

    for raw_tile in tiles:
        x = raw_tile.get("x")
        y = raw_tile.get("y")
        raw_type = raw_tile.get("type")
        entity_id = raw_tile.get("entity_id")

        if not isinstance(x, int) or not isinstance(y, int):
            raise LayoutValidationError(
                "INVALID_COORDINATES",
                "Tile coordinates x and y must be integers.",
                {"tile": raw_tile},
            )
        if not (0 <= x < grid_width and 0 <= y < grid_height):
            raise LayoutValidationError(
                "OUT_OF_BOUNDS",
                f"Tile ({x}, {y}) is outside {grid_width}x{grid_height} grid bounds.",
                {"x": x, "y": y},
            )
        if (x, y) in grid:
            raise LayoutValidationError(
                "DUPLICATE_COORDINATE",
                f"Duplicate tile definition at ({x}, {y}).",
                {"x": x, "y": y},
            )

        try:
            tile_type = TileType(raw_type)
        except ValueError as exc:
            raise LayoutValidationError(
                "UNKNOWN_TILE_TYPE",
                f"Unknown tile type '{raw_type}' at ({x}, {y}).",
                {"x": x, "y": y, "type": raw_type},
            ) from exc

        if tile_type in {TileType.FLOOR, TileType.WALL, TileType.ENTRANCE, TileType.CORE}:
            if entity_id:
                raise LayoutValidationError(
                    "UNEXPECTED_ENTITY",
                    f"Tile type {tile_type.value} at ({x}, {y}) cannot hold entity '{entity_id}'.",
                    {"x": x, "y": y, "type": tile_type.value, "entity_id": entity_id},
                )
        elif tile_type == TileType.TRAP:
            if not entity_id or entity_id not in rules.traps:
                raise LayoutValidationError(
                    "UNKNOWN_TRAP",
                    f"Unknown trap '{entity_id}' at ({x}, {y}).",
                    {"x": x, "y": y, "entity_id": entity_id},
                )
            trap_count += 1
        elif tile_type == TileType.GUARDIAN:
            if not entity_id or entity_id not in rules.guardians:
                raise LayoutValidationError(
                    "UNKNOWN_GUARDIAN",
                    f"Unknown guardian '{entity_id}' at ({x}, {y}).",
                    {"x": x, "y": y, "entity_id": entity_id},
                )
            guardian_count += 1
            guardian_cost_total += rules.guardians[entity_id].placement_cost
        elif tile_type == TileType.ARTIFACT:
            if not entity_id or entity_id not in rules.artifacts:
                raise LayoutValidationError(
                    "UNKNOWN_ARTIFACT",
                    f"Unknown Sealed Artifact '{entity_id}' at ({x}, {y}).",
                    {"x": x, "y": y, "entity_id": entity_id},
                )
            if allowed_artifacts is not None and entity_id not in allowed_artifacts:
                raise LayoutValidationError(
                    "UNOWNED_ARTIFACT",
                    f"You do not own Sealed Artifact '{entity_id}' placed at ({x}, {y}).",
                    {"x": x, "y": y, "entity_id": entity_id},
                )
            artifact_count += 1

        if tile_type == TileType.ENTRANCE:
            entrances.append((x, y))
        elif tile_type == TileType.CORE:
            cores.append((x, y))

        grid[(x, y)] = (tile_type, entity_id)

    if len(entrances) != 1:
        raise LayoutValidationError(
            "INVALID_ENTRANCE_COUNT",
            f"Dungeon must contain exactly 1 Entrance (found {len(entrances)}).",
            {"entrances": [list(p) for p in entrances]},
        )
    if len(cores) != 1:
        raise LayoutValidationError(
            "INVALID_CORE_COUNT",
            f"Dungeon must contain exactly 1 Dungeon Core (found {len(cores)}).",
            {"cores": [list(p) for p in cores]},
        )

    caps = rules.placement_rules
    if trap_count > caps.max_traps:
        raise LayoutValidationError(
            "TRAP_CAP_EXCEEDED",
            f"Maximum {caps.max_traps} traps allowed (found {trap_count}).",
            {"count": trap_count, "max": caps.max_traps},
        )
    if guardian_count > caps.max_guardians:
        raise LayoutValidationError(
            "GUARDIAN_CAP_EXCEEDED",
            f"Maximum {caps.max_guardians} guardians allowed (found {guardian_count}).",
            {"count": guardian_count, "max": caps.max_guardians},
        )
    if guardian_cost_total > caps.max_guardian_cost:
        raise LayoutValidationError(
            "GUARDIAN_COST_EXCEEDED",
            f"Total guardian threat cost {guardian_cost_total} exceeds cap {caps.max_guardian_cost}.",
            {"cost": guardian_cost_total, "max_cost": caps.max_guardian_cost},
        )
    if artifact_count > caps.max_artifacts:
        raise LayoutValidationError(
            "ARTIFACT_CAP_EXCEEDED",
            f"Maximum {caps.max_artifacts} Sealed Artifacts allowed per dungeon (found {artifact_count}).",
            {"count": artifact_count, "max": caps.max_artifacts},
        )

    # Server-side orthogonal BFS from Entrance to Core
    start = entrances[0]
    goal = cores[0]

    queue: deque[tuple[int, int]] = deque([start])
    parent: dict[tuple[int, int], tuple[int, int] | None] = {start: None}

    while queue:
        cx, cy = queue.popleft()
        if (cx, cy) == goal:
            break
        for dx, dy in _DIRS:
            nx, ny = cx + dx, cy + dy
            if not (0 <= nx < grid_width and 0 <= ny < grid_height):
                continue
            if (nx, ny) in parent:
                continue
            tile_type, _ = grid.get((nx, ny), (TileType.FLOOR, None))
            if tile_type == TileType.WALL:
                continue
            parent[(nx, ny)] = (cx, cy)
            queue.append((nx, ny))

    if goal not in parent:
        reachable_sorted = [[x, y] for (x, y) in sorted(parent.keys(), key=lambda p: (p[1], p[0]))]
        raise LayoutValidationError(
            "UNREACHABLE_CORE",
            "Server BFS check failed: no walkable orthogonal path connects the Entrance to the Dungeon Core.",
            {
                "entrance": list(start),
                "core": list(goal),
                "reachable_count": len(reachable_sorted),
                "reachable_tiles": reachable_sorted,
            },
        )

    shortest_path: list[list[int]] = []
    cur: tuple[int, int] | None = goal
    while cur is not None:
        shortest_path.append([cur[0], cur[1]])
        cur = parent[cur]
    shortest_path.reverse()

    corruption_score, corruption_tier, placed_artifacts = evaluate_corruption(layout, rules)

    return ValidationResult(
        valid=True,
        shortest_path=shortest_path,
        reachable_count=len(parent),
        corruption_score=corruption_score,
        corruption_tier=corruption_tier.id,
        placed_artifacts=placed_artifacts,
    )
