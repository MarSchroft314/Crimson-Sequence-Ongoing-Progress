from __future__ import annotations

import argparse
import asyncio
import sys
import uuid

import httpx


async def main() -> int:
    parser = argparse.ArgumentParser(
        description="Concurrency stress test for Crimson Sequence PostgreSQL siege locking."
    )
    parser.add_argument("--base-url", default="http://127.0.0.1:8000")
    parser.add_argument("--attackers", type=int, default=20)
    parser.add_argument("--edits", type=int, default=5)
    parser.add_argument("--delay-ms", type=int, default=600)
    args = parser.parse_args()

    async with httpx.AsyncClient(base_url=args.base_url, timeout=20.0) as client:
        # 1. Reset demo world & login as Klein Moretti
        reset_resp = await client.post("/api/auth/demo/reset")
        reset_resp.raise_for_status()
        demo_token = reset_resp.json()["access_token"]

        dungeons_resp = await client.get(
            "/api/dungeons", headers={"Authorization": f"Bearer {demo_token}"}
        )
        dungeons_resp.raise_for_status()
        target = next(
            d for d in dungeons_resp.json() if d["name"] == "The Fogbound Cellar"
        )
        target_id = target["id"]

        # Login as Rival 1 owner (lord_vance) to fire concurrent rebuild requests
        owner_login = await client.post(
            "/api/auth/login",
            json={"username": "lord_vance", "password": "crimson_demo_password"},
        )
        owner_login.raise_for_status()
        owner_token = owner_login.json()["access_token"]

        # Register N-1 distinct extra attackers so 20 independent Beyonders strike simultaneously
        attacker_tokens: list[str] = [demo_token]
        run_tag = uuid.uuid4().hex[:6]
        for i in range(args.attackers - 1):
            reg = await client.post(
                "/api/auth/register",
                json={
                    "username": f"stress_{run_tag}_{i}",
                    "password": "stress_password",
                    "dungeon_name": f"Stress Vault {run_tag}-{i}",
                    "pathway_id": "crimson_vanguard",
                    "origin_id": "nighthawk_defector",
                    "trait_id": "blood_oath",
                    "crest_id": "scarlet_eye",
                    "starter_artifact_id": "clockwork_monocle",
                },
            )
            reg.raise_for_status()
            attacker_tokens.append(reg.json()["access_token"])

        print(
            f"Launching {args.attackers} concurrent raids + {args.edits} concurrent owner edits "
            f"against '{target['name']}' ({target_id})..."
        )

        # Fire simultaneous burst: attackers carry X-Test-Siege-Delay-Ms so TX1->TX2 overlaps cleanly
        async def fire_raid(idx: int, tok: str) -> tuple[str, int, str]:
            r = await client.post(
                "/api/raids",
                json={"dungeon_id": target_id, "equipped_consumables": [], "seed": 5000 + idx},
                headers={
                    "Authorization": f"Bearer {tok}",
                    "X-Test-Siege-Delay-Ms": str(args.delay_ms),
                },
            )
            code = ""
            if r.status_code >= 400:
                try:
                    code = r.json().get("detail", {}).get("code", "")
                except Exception:
                    code = r.text
            return ("RAID", r.status_code, code)

        async def fire_edit(idx: int) -> tuple[str, int, str]:
            # Stagger slightly by 40ms so TX1 has started, ensuring we contend directly with UNDER_SIEGE
            await asyncio.sleep(0.04)
            r = await client.post(
                f"/api/dungeons/{target_id}/rebuild",
                headers={"Authorization": f"Bearer {owner_token}"},
            )
            code = ""
            if r.status_code >= 400:
                try:
                    code = r.json().get("detail", {}).get("code", "")
                except Exception:
                    code = r.text
            return ("EDIT", r.status_code, code)

        tasks = [fire_raid(i, tok) for i, tok in enumerate(attacker_tokens)] + [
            fire_edit(j) for j in range(args.edits)
        ]
        results = await asyncio.gather(*tasks)

        raid_200 = [r for r in results if r[0] == "RAID" and r[1] == 200]
        raid_409 = [r for r in results if r[0] == "RAID" and r[1] == 409]
        edit_409 = [r for r in results if r[0] == "EDIT" and r[1] == 409]
        errors_500 = [r for r in results if r[1] >= 500]

        print("\n=== CONCURRENCY STRESS TEST RESULTS ===")
        print(f"  Concurrent Raid Requests     : {args.attackers}")
        print(f"  Raids Accepted (200 OK)      : {len(raid_200)}")
        print(f"  Raids Locked/Rejected (409)  : {len(raid_409)}")
        print(f"  Concurrent Owner Edits       : {args.edits}")
        print(f"  Edits Rejected (409)         : {len(edit_409)}")
        print(f"  Server Errors (500+)         : {len(errors_500)}")

        # Restore pristine seeded world after stress test
        await client.post("/api/auth/demo/reset")

        ok = (
            len(raid_200) == 1
            and len(raid_409) == args.attackers - 1
            and len(edit_409) == args.edits
            and len(errors_500) == 0
        )
        if not ok:
            print("UNEXPECTED RESULTS:", results, file=sys.stderr)
            return 1
        print("\nPASS: Strictly 1 raid acquired siege lock; all double-sieges & edits rejected cleanly.")
        return 0


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
