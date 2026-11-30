from __future__ import annotations

import json
import uuid

from sqlalchemy import select

from app.engine.simulator import AttackerSnapshot, DungeonSnapshot, simulate_raid
from app.models.dungeon import Dungeon
from app.models.player import Player
from app.seed import DEMO_USERNAME


def test_deterministic_simulation_same_seed_identical_log(db_session, rules):
    demo = db_session.scalar(select(Player).where(Player.username == DEMO_USERNAME))
    rival1 = db_session.scalar(
        select(Dungeon).where(Dungeon.name == "The Fogbound Cellar")
    )
    defender = db_session.scalar(select(Player).where(Player.id == rival1.owner_id))
    assert demo and rival1 and defender

    atk_snap = AttackerSnapshot(
        player_id=str(demo.id),
        username=demo.username,
        pathway_id=demo.pathway_id,
        sequence_level=demo.sequence_level,
        origin_id=demo.origin_id,
        trait_id=demo.trait_id,
        crest_id=demo.crest_id,
        artifact_inventory=tuple(demo.artifact_inventory),
        equipped_consumables=("sanity_draught",),
    )
    dung_snap = DungeonSnapshot(
        dungeon_id=str(rival1.id),
        name=rival1.name,
        owner_id=str(defender.id),
        owner_username=defender.username,
        owner_sequence_level=defender.sequence_level,
        grid_width=rival1.grid_width,
        grid_height=rival1.grid_height,
        layout=rival1.layout_json,
    )

    runs = [simulate_raid(987654, atk_snap, dung_snap, rules) for _ in range(5)]
    baseline = json.dumps(runs[0].replay_log, sort_keys=True)
    for r in runs[1:]:
        assert r.outcome == runs[0].outcome
        assert r.turns_count == runs[0].turns_count
        assert json.dumps(r.replay_log, sort_keys=True) == baseline


def test_monte_carlo_balance_and_abyssal_breach_instability(db_session, rules):
    demo = db_session.scalar(select(Player).where(Player.username == DEMO_USERNAME))
    rival1 = db_session.scalar(
        select(Dungeon).where(Dungeon.name == "The Fogbound Cellar")
    )
    def1 = db_session.scalar(select(Player).where(Player.id == rival1.owner_id))

    rival3 = db_session.scalar(
        select(Dungeon).where(Dungeon.name == "Cathedral of the Crimson Moon")
    )
    def3 = db_session.scalar(select(Player).where(Player.id == rival3.owner_id))
    assert demo and rival1 and def1 and rival3 and def3

    atk_snap = AttackerSnapshot(
        player_id=str(demo.id),
        username=demo.username,
        pathway_id=demo.pathway_id,
        sequence_level=demo.sequence_level,
        origin_id=demo.origin_id,
        trait_id=demo.trait_id,
        crest_id=demo.crest_id,
        artifact_inventory=tuple(demo.artifact_inventory),
        equipped_consumables=(),
    )
    d1_snap = DungeonSnapshot(
        dungeon_id=str(rival1.id),
        name=rival1.name,
        owner_id=str(def1.id),
        owner_username=def1.username,
        owner_sequence_level=def1.sequence_level,
        grid_width=rival1.grid_width,
        grid_height=rival1.grid_height,
        layout=rival1.layout_json,
    )
    wins = sum(
        1
        for seed in range(100, 120)
        if simulate_raid(seed, atk_snap, d1_snap, rules).outcome == "VICTORY"
    )
    assert wins >= 18, f"Expected Demo DM to conquer Rival 1 >=90% across 20 seeds, got {wins}/20"

    # Rival 3 must trigger ABYSSAL_BREACH CORRUPTION_EVENT backfires
    d3_snap = DungeonSnapshot(
        dungeon_id=str(rival3.id),
        name=rival3.name,
        owner_id=str(def3.id),
        owner_username=def3.username,
        owner_sequence_level=def3.sequence_level,
        grid_width=rival3.grid_width,
        grid_height=rival3.grid_height,
        layout=rival3.layout_json,
    )
    sim3 = simulate_raid(42, atk_snap, d3_snap, rules)
    assert sim3.corruption_tier == "ABYSSAL_BREACH"
    assert any(ev["type"] == "CORRUPTION_EVENT" for ev in sim3.replay_log)


def test_api_end_to_end_conquest_advancement_and_rebuild(client):
    # 1. Demo Login
    auth_resp = client.post("/api/auth/demo")
    assert auth_resp.status_code == 200
    auth_data = auth_resp.json()
    token = auth_data["access_token"]
    demo_id = auth_data["player"]["id"]
    headers = {"Authorization": f"Bearer {token}"}

    # 2. Fetch rules & world map
    rules_resp = client.get("/api/rules")
    assert rules_resp.status_code == 200
    assert len(rules_resp.json()["pathways"]) == 22
    assert len(rules_resp.json()["guardians"]) == 17
    army_units = rules_resp.json()["army_units"]
    assert len(army_units) == 14
    assert sum(1 for u in army_units.values() if u["unit_type"] == "human") == 8
    assert sum(1 for u in army_units.values() if u["unit_type"] == "monster") == 6
    assert len(rules_resp.json()["npcs"]) == 6

    dungeons = client.get("/api/dungeons", headers=headers).json()
    assert len(dungeons) >= 4
    rival1 = next(d for d in dungeons if d["name"] == "The Fogbound Cellar")
    assert rival1["state"] == "PEACEFUL"

    # 3. Raid Rival 1 -> Victory & OCCUPIED ownership transfer
    raid_resp = client.post(
        "/api/raids",
        json={"dungeon_id": rival1["id"], "equipped_consumables": ["sanity_draught"], "seed": 2026},
        headers=headers,
    )
    assert raid_resp.status_code == 200
    raid_data = raid_resp.json()
    assert raid_data["outcome"] == "VICTORY"
    assert raid_data["updated_dungeon_state"] == "OCCUPIED"
    assert raid_data["updated_dungeon_owner_id"] == demo_id
    assert raid_data["rewards_json"]["characteristics_gained"] == 2

    # Verify Redis cache hit on GET /api/raids/{id}
    cached_resp = client.get(f"/api/raids/{raid_data['id']}", headers=headers)
    assert cached_resp.status_code == 200
    assert cached_resp.json()["outcome"] == "VICTORY"

    # 4. Advance Sequence 9 -> 8 using earned Characteristics
    adv_resp = client.post("/api/players/advance", headers=headers)
    assert adv_resp.status_code == 200
    adv_data = adv_resp.json()
    assert adv_data["previous_sequence"] == 9
    assert adv_data["new_sequence"] == 8
    assert adv_data["player"]["sequence_level"] == 8

    # 5. Enter Rebuild Mode on conquered dungeon
    rebuild_resp = client.post(f"/api/dungeons/{rival1['id']}/rebuild", headers=headers)
    assert rebuild_resp.status_code == 200
    detail = rebuild_resp.json()
    assert detail["state"] == "REBUILDING"

    # 6. Submit deliberately blocked layout -> expect 422 UNREACHABLE_CORE
    blocked_tiles = [dict(t) for t in detail["layout_json"]["tiles"]]
    for t in blocked_tiles:
        if t["x"] == 4 and t["type"] in {"FLOOR", "TRAP", "GUARDIAN", "ARTIFACT"}:
            t["type"] = "WALL"
            t["entity_id"] = None
    bad_save = client.put(
        f"/api/dungeons/{rival1['id']}/layout",
        json={"layout": {"tiles": blocked_tiles}, "finalize": False},
        headers=headers,
    )
    assert bad_save.status_code == 422
    assert bad_save.json()["detail"]["code"] == "UNREACHABLE_CORE"

    # 7. Edit a valid tile & save + finalize back to PEACEFUL
    valid_tiles = [dict(t) for t in detail["layout_json"]["tiles"]]
    for t in valid_tiles:
        if t["x"] == 4 and t["y"] == 2:
            t["type"] = "TRAP"
            t["entity_id"] = "alchemical_miasma"
    good_save = client.put(
        f"/api/dungeons/{rival1['id']}/layout",
        json={"layout": {"tiles": valid_tiles}, "finalize": True},
        headers=headers,
    )
    assert good_save.status_code == 200
    assert good_save.json()["state"] == "PEACEFUL"

    # 8. Custom character creation registration
    reg_resp = client.post(
        "/api/auth/register",
        json={
            "username": f"miss_justice_{uuid.uuid4().hex[:8]}",
            "password": "tarot_secret_password",
            "dungeon_name": "Hall of Gilded Truth",
            "pathway_id": "abyssal_whisper",
            "origin_id": "tarot_heretic",
            "trait_id": "phantom_reflex",
            "crest_id": "crimson_moon",
            "starter_artifact_id": "silver_pendulum",
        },
    )
    assert reg_resp.status_code == 201
    assert reg_resp.json()["player"]["sequence_level"] == 9
    assert reg_resp.json()["player"]["origin_id"] == "tarot_heretic"
