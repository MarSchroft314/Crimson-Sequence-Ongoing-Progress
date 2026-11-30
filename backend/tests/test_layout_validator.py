from __future__ import annotations

import pytest

from app.engine.validator import LayoutValidationError, validate_dungeon_layout
from app.seed import _make_grid_tiles


def test_valid_maze_passes_bfs_and_returns_shortest_path(rules):
    specials = {
        (0, 0): ("ENTRANCE", None),
        (9, 9): ("CORE", None),
        (1, 0): ("WALL", None),
        (1, 1): ("WALL", None),
        (1, 2): ("WALL", None),
        (3, 4): ("TRAP", "runic_snare"),
        (5, 5): ("GUARDIAN", "clockwork_hound"),
        (2, 2): ("ARTIFACT", "clockwork_monocle"),
    }
    layout = _make_grid_tiles(specials)
    res = validate_dungeon_layout(
        layout, 10, 10, rules, allowed_artifacts={"clockwork_monocle"}
    )
    assert res.valid is True
    assert res.shortest_path[0] == [0, 0]
    assert res.shortest_path[-1] == [9, 9]
    assert res.corruption_score == 15
    assert res.corruption_tier == "STABLE"


def test_walled_off_core_rejected_with_unreachable_core(rules):
    specials = {
        (0, 0): ("ENTRANCE", None),
        (9, 9): ("CORE", None),
    }
    # Build vertical wall dividing the map along x = 5
    for y in range(10):
        specials[(5, y)] = ("WALL", None)
    layout = _make_grid_tiles(specials)

    with pytest.raises(LayoutValidationError) as exc:
        validate_dungeon_layout(layout, 10, 10, rules)
    assert exc.value.code == "UNREACHABLE_CORE"
    assert exc.value.details["core"] == [9, 9]
    assert exc.value.details["reachable_count"] == 50


def test_diagonal_only_gap_is_rejected_by_orthogonal_bfs(rules):
    specials = {
        (0, 0): ("ENTRANCE", None),
        (1, 0): ("WALL", None),
        (0, 1): ("WALL", None),
        # (1, 1) is open diagonally, which MUST NOT allow passage
        (9, 9): ("CORE", None),
    }
    layout = _make_grid_tiles(specials)
    with pytest.raises(LayoutValidationError) as exc:
        validate_dungeon_layout(layout, 10, 10, rules)
    assert exc.value.code == "UNREACHABLE_CORE"
    assert exc.value.details["reachable_count"] == 1


def test_missing_or_duplicate_core_and_unowned_artifact_rejected(rules):
    # Duplicate core
    layout_dup = _make_grid_tiles(
        {
            (0, 0): ("ENTRANCE", None),
            (5, 5): ("CORE", None),
            (9, 9): ("CORE", None),
        }
    )
    with pytest.raises(LayoutValidationError) as exc:
        validate_dungeon_layout(layout_dup, 10, 10, rules)
    assert exc.value.code == "INVALID_CORE_COUNT"

    # Unowned artifact
    layout_art = _make_grid_tiles(
        {
            (0, 0): ("ENTRANCE", None),
            (9, 9): ("CORE", None),
            (2, 2): ("ARTIFACT", "crown_of_the_crimson_moon"),
        }
    )
    with pytest.raises(LayoutValidationError) as exc2:
        validate_dungeon_layout(
            layout_art, 10, 10, rules, allowed_artifacts={"clockwork_monocle"}
        )
    assert exc2.value.code == "UNOWNED_ARTIFACT"
