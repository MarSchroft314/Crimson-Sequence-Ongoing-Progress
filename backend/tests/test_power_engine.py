from __future__ import annotations

import random

from pydantic import ValidationError
import pytest

from app.engine.corruption import evaluate_corruption
from app.engine.effects import EFFECT_REGISTRY, CombatActor
from app.engine.schemas import ArtifactSpec, EffectOpcode, EffectSpec
from app.seed import _make_grid_tiles


def test_yaml_ruleset_loads_complete_content(rules):
    assert len(rules.pathways) == 22
    assert {"veil_of_mirrors", "crimson_vanguard", "abyssal_whisper", "storm_sovereign", "eternal_sun", "pale_death"}.issubset(
        set(rules.pathways.keys())
    )
    for pathway in rules.pathways.values():
        assert set(pathway.sequences.keys()) == {9, 8, 7}
        assert pathway.ultimate_ability is not None
        assert bool(pathway.ultimate_ability.vfx.animation)
        for seq in pathway.sequences.values():
            assert len(seq.abilities) >= 1
            for ab in seq.abilities:
                assert bool(ab.vfx.animation)

    assert len(rules.character_creation.origins) == 4
    assert len(rules.character_creation.traits) == 4
    assert len(rules.character_creation.crests) == 6
    assert len(rules.guardians) == 17
    assert sum(1 for g in rules.guardians.values() if g.category == "monster") == 10
    assert sum(1 for g in rules.guardians.values() if g.category == "powered_human") == 4
    assert sum(1 for g in rules.guardians.values() if g.category == "demigod") == 3
    assert len(rules.traps) == 5
    assert len(rules.artifacts) == 8
    assert len(rules.consumables) == 8
    assert len(rules.gear) == 8
    assert len(rules.army_units) == 14
    assert sum(1 for u in rules.army_units.values() if u.unit_type == "human") == 8
    assert sum(1 for u in rules.army_units.values() if u.unit_type == "monster") == 6
    assert len(rules.npcs) == 6
    assert len(rules.bounties) == 4

    for art in rules.artifacts.values():
        assert len(art.buffs) >= 1
        assert len(art.drawbacks) >= 1
        assert art.corruption_cost > 0


def test_all_22_pathways_simulate_deterministically(rules):
    from app.engine.simulator import AttackerSnapshot, DungeonSnapshot, simulate_raid

    layout = _make_grid_tiles(
        {
            (0, 0): ("ENTRANCE", None),
            (9, 9): ("CORE", None),
            (2, 2): ("WALL", None),
            (4, 0): ("GUARDIAN", "clockwork_hound"),
            (7, 9): ("GUARDIAN", "pyre_duelist"),
            (1, 1): ("ARTIFACT", "clockwork_monocle"),
        }
    )
    d_snap = DungeonSnapshot(
        dungeon_id="test-dungeon",
        name="Test Vault",
        owner_id="test-owner",
        owner_username="lord_vance",
        owner_sequence_level=9,
        grid_width=10,
        grid_height=10,
        layout=layout,
    )
    for pathway_id in rules.pathways.keys():
        atk = AttackerSnapshot(
            player_id=f"p-{pathway_id}",
            username=f"user_{pathway_id}",
            pathway_id=pathway_id,
            sequence_level=9,
            origin_id="nighthawk_defector",
            trait_id="blood_oath",
            crest_id="scarlet_eye",
            artifact_inventory=("clockwork_monocle",),
            equipped_consumables=(),
        )
        res1 = simulate_raid(1234, atk, d_snap, rules)
        res2 = simulate_raid(1234, atk, d_snap, rules)
        assert res1.outcome in {"VICTORY", "DEFEAT"}
        assert res1.outcome == res2.outcome
        assert res1.turns_count == res2.turns_count
        assert len(res1.replay_log) >= 2


def test_artifact_schema_forbids_missing_mandatory_drawback():
    with pytest.raises(ValidationError):
        ArtifactSpec(
            id="broken_relic",
            name="Broken Relic",
            grade=3,
            corruption_cost=10,
            sigil="x",
            lore="Missing drawback",
            buff_summary="buff",
            drawback_summary="none",
            buffs=[EffectSpec(opcode=EffectOpcode.STAT_MOD, stat="atk", kind="flat", value=5)],
            drawbacks=[],
        )


def test_modifier_stack_add_and_clean_removal_via_effect_registry():
    actor = CombatActor(
        actor_id="test",
        name="Tester",
        x=0,
        y=0,
        base_stats={"max_hp": 100, "atk": 20, "def": 10, "speed": 100},
    )
    rng = random.Random(1)
    assert actor.stat("atk") == 20.0

    EFFECT_REGISTRY.apply_effects(
        [EffectSpec(opcode=EffectOpcode.STAT_MOD, stat="atk", kind="flat", value=10, target="self")],
        source_id="relic:1",
        source_name="Relic",
        caster=actor,
        target=actor,
        all_defenders=[],
        core_state={"hp": 100, "max_hp": 100},
        rng=rng,
        allow_crit_and_dodge=False,
    )
    assert actor.stat("atk") == 30.0
    actor.remove_modifiers_by_source("relic:1")
    assert actor.stat("atk") == 20.0


def test_corruption_thresholds_evaluate_correctly(rules):
    stable = _make_grid_tiles(
        {(0, 0): ("ENTRANCE", None), (9, 9): ("CORE", None), (1, 1): ("ARTIFACT", "clockwork_monocle")}
    )
    score1, tier1, _ = evaluate_corruption(stable, rules)
    assert score1 == 15
    assert tier1.id == "STABLE"

    breach = _make_grid_tiles(
        {
            (0, 0): ("ENTRANCE", None),
            (9, 9): ("CORE", None),
            (1, 1): ("ARTIFACT", "crown_of_the_crimson_moon"),
            (2, 2): ("ARTIFACT", "bell_of_the_sunken_cathedral"),
        }
    )
    score2, tier2, _ = evaluate_corruption(breach, rules)
    assert score2 == 115
    assert tier2.id == "ABYSSAL_BREACH"
