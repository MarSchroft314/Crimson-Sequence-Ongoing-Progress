from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
import threading

from sqlalchemy import select

from app.database import SessionLocal
from app.models.dungeon import Dungeon, DungeonState
from app.models.player import Player
from app.seed import DEMO_USERNAME
from app.services.state_machine import (
    ServiceError,
    acquire_siege_lock,
    complete_siege,
    enter_rebuild_mode,
    finalize_dungeon_locked,
    save_dungeon_layout_locked,
)


def test_concurrent_siege_locks_allow_strictly_one_attacker(db_session, rules):
    demo = db_session.scalar(select(Player).where(Player.username == DEMO_USERNAME))
    rival1_dungeon = db_session.scalar(
        select(Dungeon).where(Dungeon.name == "The Fogbound Cellar")
    )
    assert demo is not None and rival1_dungeon is not None
    assert rival1_dungeon.state == DungeonState.PEACEFUL

    dungeon_id = rival1_dungeon.id
    attacker_id = demo.id

    num_threads = 10
    barrier = threading.Barrier(num_threads)

    def worker(idx: int) -> tuple[str, str]:
        with SessionLocal() as thread_db:
            barrier.wait(timeout=5.0)
            try:
                ctx = acquire_siege_lock(
                    thread_db,
                    dungeon_id=dungeon_id,
                    attacker_id=attacker_id,
                    seed=1000 + idx,
                    equipped_consumables=[],
                    rules=rules,
                )
                return ("ACQUIRED", str(ctx.raid_id))
            except ServiceError as exc:
                return (f"REJECTED:{exc.status_code}:{exc.code}", exc.message)

    with ThreadPoolExecutor(max_workers=num_threads) as pool:
        results = list(pool.map(worker, range(num_threads)))

    acquired = [r for r in results if r[0] == "ACQUIRED"]
    rejected = [r for r in results if r[0].startswith("REJECTED:409:")]

    assert len(acquired) == 1, f"Expected strictly 1 siege lock, got {results}"
    assert len(rejected) == num_threads - 1

    db_session.expire_all()
    refreshed = db_session.scalar(select(Dungeon).where(Dungeon.id == dungeon_id))
    assert refreshed is not None
    assert refreshed.state == DungeonState.UNDER_SIEGE
    assert str(refreshed.active_raid_id) == acquired[0][1]


def test_cannot_rebuild_or_edit_dungeon_while_under_siege(db_session, rules):
    demo = db_session.scalar(select(Player).where(Player.username == DEMO_USERNAME))
    rival1_dungeon = db_session.scalar(
        select(Dungeon).where(Dungeon.name == "The Fogbound Cellar")
    )
    assert demo is not None and rival1_dungeon is not None
    owner_id = rival1_dungeon.owner_id

    acquire_siege_lock(
        db_session,
        dungeon_id=rival1_dungeon.id,
        attacker_id=demo.id,
        seed=42,
        equipped_consumables=[],
        rules=rules,
    )

    try:
        enter_rebuild_mode(db_session, dungeon_id=rival1_dungeon.id, player_id=owner_id)
        raise AssertionError("Should not enter rebuild mode while UNDER_SIEGE")
    except ServiceError as exc:
        assert exc.status_code == 409
        assert exc.code == "DUNGEON_UNDER_SIEGE"

    try:
        save_dungeon_layout_locked(
            db_session,
            dungeon_id=rival1_dungeon.id,
            player_id=owner_id,
            layout_dict=rival1_dungeon.layout_json,
            rules=rules,
        )
        raise AssertionError("Should not save layout while UNDER_SIEGE")
    except ServiceError as exc:
        assert exc.status_code == 409
        assert exc.code == "DUNGEON_UNDER_SIEGE"


def test_full_state_machine_transitions_and_invalid_rejections(db_session, rules):
    demo = db_session.scalar(select(Player).where(Player.username == DEMO_USERNAME))
    rival1_dungeon = db_session.scalar(
        select(Dungeon).where(Dungeon.name == "The Fogbound Cellar")
    )
    assert demo is not None and rival1_dungeon is not None

    # Self-raid rejected with 400
    demo_dungeon = db_session.scalar(
        select(Dungeon).where(Dungeon.owner_id == demo.id)
    )
    assert demo_dungeon is not None
    try:
        acquire_siege_lock(
            db_session,
            dungeon_id=demo_dungeon.id,
            attacker_id=demo.id,
            seed=1,
            equipped_consumables=[],
            rules=rules,
        )
        raise AssertionError("Expected 400 for self raid")
    except ServiceError as exc:
        assert exc.status_code == 400

    # PEACEFUL -> UNDER_SIEGE -> OCCUPIED
    from app.engine.simulator import simulate_raid

    ctx = acquire_siege_lock(
        db_session,
        dungeon_id=rival1_dungeon.id,
        attacker_id=demo.id,
        seed=777,
        equipped_consumables=[],
        rules=rules,
    )
    sim = simulate_raid(777, ctx.attacker_snapshot, ctx.dungeon_snapshot, rules)
    assert sim.outcome == "VICTORY"

    _, updated_dungeon, _ = complete_siege(
        db_session,
        dungeon_id=rival1_dungeon.id,
        raid_id=ctx.raid_id,
        attacker_id=demo.id,
        sim_result=sim,
        rules=rules,
    )
    assert updated_dungeon.state == DungeonState.OCCUPIED
    assert updated_dungeon.owner_id == demo.id

    # Cannot save layout before entering REBUILDING
    try:
        save_dungeon_layout_locked(
            db_session,
            dungeon_id=updated_dungeon.id,
            player_id=demo.id,
            layout_dict=updated_dungeon.layout_json,
            rules=rules,
        )
        raise AssertionError("Expected 409 REBUILD_MODE_REQUIRED")
    except ServiceError as exc:
        assert exc.status_code == 409
        assert exc.code == "REBUILD_MODE_REQUIRED"

    # OCCUPIED -> REBUILDING -> PEACEFUL
    rebuilding = enter_rebuild_mode(
        db_session, dungeon_id=updated_dungeon.id, player_id=demo.id
    )
    assert rebuilding.state == DungeonState.REBUILDING

    finalized = finalize_dungeon_locked(
        db_session, dungeon_id=updated_dungeon.id, player_id=demo.id
    )
    assert finalized.state == DungeonState.PEACEFUL
