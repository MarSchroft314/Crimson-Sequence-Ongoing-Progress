from __future__ import annotations

import pytest


def test_army_shop_gear_bounty_and_interactive_delve_locking(client):
    auth = client.post("/api/auth/demo").json()
    token = auth["access_token"]
    demo_id = auth["player"]["id"]
    headers = {"Authorization": f"Bearer {token}"}

    # 1. Buy a potion from Old Neil
    buy_p = client.post(
        "/api/shop/buy-potion",
        json={"item_id": "antidote_tincture", "quantity": 1},
        headers=headers,
    )
    assert buy_p.status_code == 200
    assert buy_p.json()["gold_spent"] == 40
    assert buy_p.json()["player"]["consumable_inventory"]["antidote_tincture"] == 1

    # 2. Recruit 4th army unit — Monster ally alongside Humans (Cap = 4) -> hit SQUAD_FULL 409 on 5th
    rec1 = client.post(
        "/api/army/recruit",
        json={"unit_id": "ally_cathedral_gargoyle"},
        headers=headers,
    )
    assert rec1.status_code == 200
    assert len(rec1.json()["army_roster"]) == 4

    rec_overflow = client.post(
        "/api/army/recruit",
        json={"unit_id": "iron_templar"},
        headers=headers,
    )
    assert rec_overflow.status_code == 409
    assert rec_overflow.json()["detail"]["code"] == "SQUAD_FULL"

    # 3. Claim "army_commander" bounty (4/4 squad)
    bounty_res = client.post(
        "/api/bounties/claim",
        json={"bounty_id": "army_commander"},
        headers=headers,
    )
    assert bounty_res.status_code == 200
    assert bounty_res.json()["reward_gold"] == 120

    # 4. Buy & equip Nighthawk Revolver (attack_range = 2)
    buy_g = client.post(
        "/api/shop/buy-gear",
        json={"gear_id": "nighthawk_revolver"},
        headers=headers,
    )
    assert buy_g.status_code == 200
    eq_g = client.post(
        "/api/players/equip-gear",
        json={"slot": "weapon", "gear_id": "nighthawk_revolver"},
        headers=headers,
    )
    assert eq_g.status_code == 200
    assert eq_g.json()["equipped_gear"]["weapon"] == "nighthawk_revolver"

    # 5. Interactive Roguelike Delve lock & abort safety
    dungeons = client.get("/api/dungeons", headers=headers).json()
    rival1 = next(d for d in dungeons if d["name"] == "The Fogbound Cellar")

    start_res = client.post(
        "/api/raids/interactive/start",
        json={"dungeon_id": rival1["id"], "seed": 31415},
        headers=headers,
    )
    assert start_res.status_code == 200
    session = start_res.json()
    assert session["hero"]["attack_range"] == 2
    assert len(session["army_units"]) == 4
    assert any(u.get("unit_type") == "human" for u in session["army_units"])
    assert any(u.get("unit_type") == "monster" for u in session["army_units"])
    assert session["demigod_boss"] is not None
    assert any(g.get("category") == "powered_human" for g in session["guardians"])
    assert any(g.get("category") == "demigod" for g in session["guardians"])
    assert session["hero"]["pathway"]["ultimate_ability"] is not None
    raid_id = session["raid_id"]

    # While UNDER_SIEGE, competing auto-raid MUST return 409 DUNGEON_UNDER_SIEGE
    compete = client.post(
        "/api/raids",
        json={"dungeon_id": rival1["id"], "equipped_consumables": []},
        headers=headers,
    )
    assert compete.status_code == 409
    assert compete.json()["detail"]["code"] == "DUNGEON_UNDER_SIEGE"

    # Owner rebuild during UNDER_SIEGE MUST return 409
    vance_tok = client.post(
        "/api/auth/login",
        json={"username": "lord_vance", "password": "crimson_demo_password"},
    ).json()["access_token"]
    owner_edit = client.post(
        f"/api/dungeons/{rival1['id']}/rebuild",
        headers={"Authorization": f"Bearer {vance_tok}"},
    )
    assert owner_edit.status_code == 409

    # Retreat -> abort cleanly restores PEACEFUL
    abort_res = client.post(f"/api/raids/{raid_id}/abort", headers=headers)
    assert abort_res.status_code == 200
    assert abort_res.json()["dungeon_state"] == "PEACEFUL"

    # 6. Start again & complete interactively with VICTORY -> OCCUPIED + gold + chars
    session2 = client.post(
        "/api/raids/interactive/start",
        json={"dungeon_id": rival1["id"], "seed": 999},
        headers=headers,
    ).json()
    comp_res = client.post(
        f"/api/raids/{session2['raid_id']}/complete",
        json={
            "outcome": "VICTORY",
            "turns_count": 14,
            "used_consumables": ["crimson_vitality_potion"],
            "replay_log": [
                {
                    "tick": 1,
                    "type": "RAID_VICTORY",
                    "actor": "ATTACKER",
                    "position": [9, 8],
                    "message": "Interactive army shattered The Fogbound Cellar Core!",
                }
            ],
        },
        headers=headers,
    )
    assert comp_res.status_code == 200
    comp_data = comp_res.json()
    assert comp_data["outcome"] == "VICTORY"
    assert comp_data["updated_dungeon_state"] == "OCCUPIED"
    assert comp_data["updated_dungeon_owner_id"] == demo_id
    assert comp_data["rewards_json"]["gold_gained"] == 180
    assert comp_data["rewards_json"]["characteristics_gained"] == 2
