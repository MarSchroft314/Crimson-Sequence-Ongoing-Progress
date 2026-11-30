# Crimson Sequence — Multi-Agent Engineering & Game Design Guide

This workspace builds **Crimson Sequence**, a full-stack PvP Occult Dungeon Master conquest game powered by a Lord of the Mysteries-style occult system (Pathways, Sequences 9→7, Sealed Artifacts with mandatory drawbacks, and Corruption), pairing a **Godot 4.7.2** client with a **FastAPI + PostgreSQL + Redis** server-authoritative backend.

## Orchestration & Installed Game-Dev Skills (All Models)
The following 4 game-dev skill packs (328 skills total) have been installed across **every model skill directory** (`~/.gemini/config/skills`, `~/.claude/skills`, `~/.codex/skills`, `~/.agents/skills`, `~/.cursor/skills`):
1. `awesome-gamedev-agent-skills`
2. `GodotPrompter`
3. `Game-Dev-Agentic-Skills`
4. `godot-skills`

Every model or subagent working on this repo MUST apply these core architectural & design rules from those skills:
- **Data-Driven Content (`rpg`, `godot-ability-system`, `godot-rpg-stats`):** Never hardcode ability, trap, monster, artifact, or consumable behavior in `if/elif` chains. Define all stats, triggers, and composable effect primitives in `config/*.yaml` and dispatch via `backend/app/engine/effects.py` (`EffectRegistry`). Use modifier stacks keyed by source ID so buffs/drawbacks add and remove cleanly.
- **Strict State Machine (`state-machine`):** Dungeon lifecycle (`PEACEFUL`, `UNDER_SIEGE`, `OCCUPIED`, `REBUILDING`) uses an explicit transition matrix enforced inside PostgreSQL `SELECT ... FOR UPDATE` ACID transactions (`backend/app/services/state_machine.py`).
- **Deterministic Turn & Combat Resolution (`godot-turn-system`, `roguelike`, `godot-combat-system`):** All raid simulations run server-side with isolated `random.Random(seed)`, deterministic A* tie-breaking `(y, x)`, and immutable input snapshots. Damage routes through typed `DamageData` / `CombatResolver` — never direct HP subtraction without mitigation/status hooks.
- **Reachability & Level Validation (`level-design`, `tower-defense`):** Every layout edit validates Entrance-to-Core orthogonal connectivity via server-side BFS (`backend/app/engine/validator.py`) before persisting.
- **Monte Carlo Balance Verification (`godot-monte-carlo-balancer`):** Automated tests verify multi-seed win-rate bands across rival tiers (Demo DM reliably conquers Rival 1; Rival 3 showcases `ABYSSAL_BREACH` instability backfires).
- **Godot 4.7.2 Craft & Game Feel (`godot-4-api-pitfalls`, `godot-verify`, `godot-gdscript-headless-testing`, `game-feel`, `game-ui-ux`, `godot-ui-theming`):** Use strict Godot 4.7 APIs (`create_tween()`, `queue_redraw()`, typed signals, `StyleBoxFlat` shared `Theme`). Replay viewer subscribes to server-emitted discrete tick events for trauma shake, crimson vignette shaders, hit-flash, floating combat text, HP bar transitions, and accessible non-color indicators alongside crimson/gold palettes.

## Project Architecture
- `config/` — Runtime YAML ruleset (`pathways.yaml`, `character_creation.yaml`, `entities.yaml`, `artifacts.yaml`, `items.yaml`).
- `backend/` — Python 3.14, FastAPI, SQLAlchemy 2.0, Alembic, PostgreSQL (`psycopg`), Redis (+ `fakeredis` fallback for host dev), Pytest.
- `godot_client/` — Godot 4.7.2 (`GL Compatibility`) GDScript client (Auth & Character Creation, World Map, Dungeon Editor, Animated Raid Replay Viewer, Advancement Ritual, Grimoire Codex).
- `docker-compose.yml` — Backend stack deployment (`db`, `redis`, `backend`).
