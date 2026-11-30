from __future__ import annotations

from typing import Any

from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.auth import hash_password
from app.engine.corruption import evaluate_corruption
from app.engine.loader import RulesRegistry
from app.engine.validator import validate_dungeon_layout
from app.models.dungeon import Dungeon, DungeonState
from app.models.player import Player
from app.models.raid import Raid

DEMO_USERNAME = "klein_moretti"
DEMO_PASSWORD = "crimson_demo_password"


def _make_grid_tiles(
    specials: dict[tuple[int, int], tuple[str, str | None]],
    width: int = 10,
    height: int = 10,
) -> dict[str, Any]:
    tiles = []
    for y in range(height):
        for x in range(width):
            t_type, entity_id = specials.get((x, y), ("FLOOR", None))
            tiles.append({"x": x, "y": y, "type": t_type, "entity_id": entity_id})
    return {"tiles": tiles}


def _demo_starter_layout() -> dict[str, Any]:
    specials: dict[tuple[int, int], tuple[str, str | None]] = {
        (0, 4): ("ENTRANCE", None),
        (9, 5): ("CORE", None),
        (2, 1): ("WALL", None),
        (2, 2): ("WALL", None),
        (2, 3): ("WALL", None),
        (2, 5): ("WALL", None),
        (2, 6): ("WALL", None),
        (5, 2): ("WALL", None),
        (5, 3): ("WALL", None),
        (5, 4): ("WALL", None),
        (5, 6): ("WALL", None),
        (5, 7): ("WALL", None),
        (3, 4): ("TRAP", "runic_snare"),
        (6, 5): ("TRAP", "alchemical_miasma"),
        (4, 4): ("GUARDIAN", "clockwork_hound"),
        (7, 5): ("GUARDIAN", "wraith_acolyte"),
        (1, 1): ("ARTIFACT", "clockwork_monocle"),
    }
    return _make_grid_tiles(specials)


def _rival_1_layout() -> dict[str, Any]:
    # Lord Vance of Backlund - The Fogbound Cellar (Corruption 15 STABLE)
    specials: dict[tuple[int, int], tuple[str, str | None]] = {
        (0, 1): ("ENTRANCE", None),
        (9, 8): ("CORE", None),
        (2, 0): ("WALL", None),
        (2, 1): ("WALL", None),
        (2, 2): ("WALL", None),
        (2, 3): ("WALL", None),
        (5, 3): ("WALL", None),
        (5, 4): ("WALL", None),
        (5, 5): ("WALL", None),
        (5, 6): ("WALL", None),
        (7, 5): ("WALL", None),
        (7, 6): ("WALL", None),
        (7, 7): ("WALL", None),
        (1, 4): ("TRAP", "runic_snare"),
        (6, 7): ("TRAP", "mirror_sigil"),
        (3, 4): ("GUARDIAN", "clockwork_hound"),
        (8, 8): ("GUARDIAN", "ashen_thrall"),
        (1, 7): ("ARTIFACT", "clockwork_monocle"),
    }
    return _make_grid_tiles(specials)


def _rival_2_layout() -> dict[str, Any]:
    # Inquisitor Elena Blackwood - Sanctum of Cinder (Corruption 55 WHISPERING)
    specials: dict[tuple[int, int], tuple[str, str | None]] = {
        (0, 2): ("ENTRANCE", None),
        (9, 7): ("CORE", None),
        (3, 0): ("WALL", None),
        (3, 1): ("WALL", None),
        (3, 2): ("WALL", None),
        (3, 3): ("WALL", None),
        (3, 4): ("WALL", None),
        (6, 4): ("WALL", None),
        (6, 5): ("WALL", None),
        (6, 6): ("WALL", None),
        (6, 7): ("WALL", None),
        (6, 8): ("WALL", None),
        (2, 5): ("TRAP", "alchemical_miasma"),
        (5, 2): ("TRAP", "whispering_glyph"),
        (7, 3): ("TRAP", "guillotine_pendulum"),
        (4, 5): ("GUARDIAN", "clockwork_hound"),
        (6, 2): ("GUARDIAN", "cathedral_gargoyle"),
        (8, 7): ("GUARDIAN", "plague_apothecary"),
        (5, 7): ("GUARDIAN", "pyre_duelist"),
        (1, 8): ("ARTIFACT", "weeping_chalice"),
        (8, 1): ("ARTIFACT", "mirror_of_the_pale_duke"),
    }
    return _make_grid_tiles(specials)


def _rival_3_layout() -> dict[str, Any]:
    # Archon Malakor - Cathedral of the Crimson Moon (Corruption 115 ABYSSAL_BREACH)
    specials: dict[tuple[int, int], tuple[str, str | None]] = {
        (0, 4): ("ENTRANCE", None),
        (9, 4): ("CORE", None),
        (2, 2): ("WALL", None),
        (2, 3): ("WALL", None),
        (2, 4): ("WALL", None),
        (2, 5): ("WALL", None),
        (2, 6): ("WALL", None),
        (5, 1): ("WALL", None),
        (5, 2): ("WALL", None),
        (5, 3): ("WALL", None),
        (5, 5): ("WALL", None),
        (5, 6): ("WALL", None),
        (5, 7): ("WALL", None),
        (1, 7): ("TRAP", "whispering_glyph"),
        (4, 4): ("TRAP", "guillotine_pendulum"),
        (7, 4): ("TRAP", "mirror_sigil"),
        (3, 7): ("GUARDIAN", "clockwork_hound"),
        (5, 4): ("GUARDIAN", "mirror_marionette"),
        (6, 6): ("GUARDIAN", "abyss_inquisitor"),
        (8, 4): ("GUARDIAN", "corrupted_bishop"),
        (9, 3): ("GUARDIAN", "crimson_abomination"),
        (1, 1): ("ARTIFACT", "crown_of_the_crimson_moon"),
        (8, 8): ("ARTIFACT", "bell_of_the_sunken_cathedral"),
    }
    return _make_grid_tiles(specials)


SEED_ROSTER = [
    {
        "username": DEMO_USERNAME,
        "is_demo": True,
        "pathway_id": "crimson_vanguard",
        "sequence_level": 9,
        "origin_id": "nighthawk_defector",
        "trait_id": "blood_oath",
        "crest_id": "scarlet_eye",
        "characteristics_count": 0,
        "gold": 250,
        "appearance_json": {
            "hat": "top_hat",
            "coat": "crimson",
            "weapon": "silver_cane_sword",
        },
        "equipped_gear_json": {
            "weapon": "silver_cane_sword",
            "coat": "victorian_trenchcoat",
            "charm": None,
        },
        "owned_gear": ["silver_cane_sword", "victorian_trenchcoat"],
        "army_roster": [
            "clockwork_vanguard",
            "nighthawk_rifleman",
            "ally_clockwork_hound",
        ],
        "artifact_inventory": ["clockwork_monocle"],
        "consumable_inventory": {
            "crimson_vitality_potion": 2,
            "sanity_draught": 2,
            "crimson_firebomb": 2,
            "spirit_elixir": 1,
        },
        "dungeon_name": "The Tingen Clocktower Vault",
        "layout_fn": _demo_starter_layout,
    },
    {
        "username": "lord_vance",
        "is_demo": False,
        "pathway_id": "veil_of_mirrors",
        "sequence_level": 9,
        "origin_id": "antiquarian_scholar",
        "trait_id": "phantom_reflex",
        "crest_id": "shattered_mirror",
        "characteristics_count": 1,
        "artifact_inventory": ["clockwork_monocle"],
        "consumable_inventory": {"sanity_draught": 1},
        "dungeon_name": "The Fogbound Cellar",
        "layout_fn": _rival_1_layout,
    },
    {
        "username": "inquisitor_elena",
        "is_demo": False,
        "pathway_id": "crimson_vanguard",
        "sequence_level": 8,
        "origin_id": "clockwork_artificer",
        "trait_id": "iron_sanity",
        "crest_id": "iron_chalice",
        "characteristics_count": 2,
        "artifact_inventory": ["weeping_chalice", "mirror_of_the_pale_duke"],
        "consumable_inventory": {"alchemical_stimulant": 1},
        "dungeon_name": "Sanctum of Cinder",
        "layout_fn": _rival_2_layout,
    },
    {
        "username": "archon_malakor",
        "is_demo": False,
        "pathway_id": "abyssal_whisper",
        "sequence_level": 7,
        "origin_id": "tarot_heretic",
        "trait_id": "soul_siphon",
        "crest_id": "crimson_moon",
        "characteristics_count": 4,
        "artifact_inventory": [
            "crown_of_the_crimson_moon",
            "bell_of_the_sunken_cathedral",
        ],
        "consumable_inventory": {"fog_blink_tonic": 1},
        "dungeon_name": "Cathedral of the Crimson Moon",
        "layout_fn": _rival_3_layout,
    },
]


def seed_world_if_needed(db: Session, rules: RulesRegistry) -> Player:
    """Idempotently ensure the Demo DM and 3 Rival Dungeon Masters exist."""
    demo_player = db.scalar(select(Player).where(Player.username == DEMO_USERNAME))
    if demo_player is not None:
        return demo_player

    for entry in SEED_ROSTER:
        existing_p = db.scalar(
            select(Player).where(Player.username == entry["username"])
        )
        if existing_p is None:
            player = Player(
                username=entry["username"],
                password_hash=hash_password(DEMO_PASSWORD),
                is_demo=entry["is_demo"],
                pathway_id=entry["pathway_id"],
                sequence_level=entry["sequence_level"],
                origin_id=entry["origin_id"],
                trait_id=entry["trait_id"],
                crest_id=entry["crest_id"],
                characteristics_count=entry["characteristics_count"],
                gold=entry.get("gold", 250),
                appearance_json=dict(
                    entry.get(
                        "appearance_json",
                        {
                            "hat": "top_hat",
                            "coat": "crimson",
                            "weapon": "silver_cane_sword",
                        },
                    )
                ),
                equipped_gear_json=dict(
                    entry.get(
                        "equipped_gear_json",
                        {
                            "weapon": "silver_cane_sword",
                            "coat": "victorian_trenchcoat",
                            "charm": None,
                        },
                    )
                ),
                owned_gear=list(
                    entry.get(
                        "owned_gear",
                        ["silver_cane_sword", "victorian_trenchcoat"],
                    )
                ),
                army_roster=list(
                    entry.get(
                        "army_roster",
                        ["clockwork_vanguard", "nighthawk_rifleman"],
                    )
                ),
                completed_bounties=[],
                artifact_inventory=list(entry["artifact_inventory"]),
                consumable_inventory=dict(entry["consumable_inventory"]),
            )
            db.add(player)
            db.flush()
        else:
            player = existing_p

        existing_d = db.scalar(
            select(Dungeon).where(Dungeon.name == entry["dungeon_name"])
        )
        if existing_d is None:
            layout = entry["layout_fn"]()
            validate_dungeon_layout(
                layout,
                10,
                10,
                rules,
                allowed_artifacts=set(entry["artifact_inventory"]),
            )
            corr_score, corr_tier, _ = evaluate_corruption(layout, rules)
            dungeon = Dungeon(
                name=entry["dungeon_name"],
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
            if entry["is_demo"]:
                demo_player = player

    db.commit()
    assert demo_player is not None
    return demo_player


def reset_demo_world(db: Session, rules: RulesRegistry) -> Player:
    """Restore the seeded demo player and 3 rival dungeons to pristine state."""
    usernames = [e["username"] for e in SEED_ROSTER]
    seeded_players = list(
        db.scalars(select(Player).where(Player.username.in_(usernames)))
    )
    seeded_ids = [p.id for p in seeded_players]

    if seeded_ids:
        db.execute(
            delete(Raid).where(
                (Raid.attacker_id.in_(seeded_ids)) | (Raid.defender_id.in_(seeded_ids))
            )
        )
        db.execute(delete(Dungeon).where(Dungeon.original_owner_id.in_(seeded_ids)))
        db.execute(delete(Player).where(Player.id.in_(seeded_ids)))
        db.commit()

    return seed_world_if_needed(db, rules)
