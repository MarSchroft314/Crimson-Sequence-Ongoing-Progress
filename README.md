# Crimson Sequence

**Crimson Sequence** is a full-stack, server-authoritative **2D Roguelike & PvP Occult Dungeon Master Conquest** game built with **Godot 4.7.2**, **FastAPI**, **PostgreSQL 16**, **Redis**, and a **data-driven YAML power engine**, inspired by *Lord of the Mysteries* (Pathways, Sequences 9 → 7, Sealed Artifacts with mandatory drawbacks, and Corruption instability).

---

## Core Gameplay Loop

1. **Create Your Beyonder (or Demo Login):** Enter immediately via one-click **DEMO LOGIN · Enter as Klein Moretti**, pick one of **3 Lore Presets** (*Klein Moretti*, *Audrey Hall*, *Alger Wilson*), or forge a custom 48×48 animated chibi hero choosing **Hat, Coat & Starter Weapon** (with live `Test Weapon Attack!` VFX stage), **House Crest** (6), **Pathway** (3), **Origin** (4), **Innate Trait** (4), and **Starter Sealed Artifact** (3).
2. **Living 2D Sanctum Hub & 6 Interactive NPCs:** Walk smoothly around your torch-lit Victorian hall (`WASD`, Arrows, or click), test attacks & abilities on the **Sparring Dummy** alongside your stationed **Army Squad**, and converse with 6 reactive NPCs (typewriter dialogue + framed 64×64 chibi portraits):
   - **Old Neil** (*Apothecary Counter*): Brew/buy **8 Potions** & perform **Sequence Advancement Rituals (`9 → 8 → 7`)**.
   - **Captain Dunn** (*Barracks War Table*): Recruit and manage a **4-unit Army Squad** across **6 Operative Types** (*Clockwork Vanguard*, *Nighthawk Rifleman*, *Sanguine Acolyte*, *Fog Assassin*, *Runic Arcanist*, *Iron Templar*).
   - **Madame Daly** (*Gilded Armory*): Buy and equip **8 Weapons, Coats & Charms**.
   - **Archivist Roselle** (*Drafting Lectern*): Open the pixel-art **Dungeon Rebuild Editor**.
   - **Mr. Azik** (*Grand World Chart*): Survey rivals on the **World Conquest Map**.
   - **Miss Sharron** (*Candlelit Alcove*): Claim **4 Spirit World Bounties** for Spirit Echoes, Potions & Relic Gear.
3. **Real-Time Soul-Knight-Style Roguelike Delve (60 FPS Action Combat):** Invade rival sanctums with free `WASD` movement, cursor aiming, melee slashes that **parry enemy bullets** (`LMB / J`) or silver-bullet revolver gunfire, i-frame Dodge Dash (`Space / RMB`), animated multi-frame Pathway & War Cry VFX (`Q / E`), throwable AoE Firebombs & Potions (`1–4`), and 4 live allied Army operatives (`[F]` toggles `ADVANCE / ESCORT / HOLD`) against **10 Monsters**, **5 Traps**, and the **Dungeon Core**.
4. **Auto-Raid Replay Viewer & Rebuild Mode:** Launch asynchronous server-resolved sieges, watch deterministic **Raid Replays**, seize ownership (`OCCUPIED`), and enter **Rebuild Mode** (`REBUILDING`) with server-side BFS path validation.

---

## Architecture & State Machine

```mermaid
flowchart LR
    Client["Godot 4.7.2 Client (2D Hub + Roguelike Delve + Editor)"]
    API["FastAPI Backend (HTTP/JSON + JWT)"]
    YAML["YAML Ruleset (config/*.yaml)"]
    PG["PostgreSQL 16 (SELECT ... FOR UPDATE)"]
    Redis["Redis (Replay Cache / fakeredis fallback)"]

    Client <-->|REST + JWT| API
    API -->|Loaded at startup| YAML
    API <-->|ACID Row Locks + JSONB| PG
    API <-->|replay:id TTL 3600s| Redis
```

### Dungeon Lifecycle State Machine

```mermaid
stateDiagram-v2
    [*] --> PEACEFUL: Seed / Register / Finalize
    PEACEFUL --> UNDER_SIEGE: POST /api/raids or /interactive/start (TX1 FOR UPDATE)
    UNDER_SIEGE --> OCCUPIED: TX2 Victory (Transfer Owner + Loot + Spirit Echoes)
    UNDER_SIEGE --> PEACEFUL: TX2 Defeat or /abort Recovery
    OCCUPIED --> REBUILDING: POST /api/dungeons/{id}/rebuild
    PEACEFUL --> REBUILDING: POST /api/dungeons/{id}/rebuild
    REBUILDING --> PEACEFUL: PUT /layout (finalize=true) or POST /finalize
```

---

## Engineering Trade-offs & Hard Requirements

### 1. Two-Phase PostgreSQL `SELECT ... FOR UPDATE` Locking
- **Design:** Both automated sieges (`acquire_siege_lock`) and live playable delves (`acquire_interactive_siege_lock`) lock the target `dungeons` row (`with_for_update()`), reject self-raids (`400`) and non-`PEACEFUL` states (`409 Conflict`), and commit `UNDER_SIEGE`. `complete_siege` / `complete_interactive_siege` / `abort_siege` atomically persist replays, award Spirit Echoes + Beyonder Characteristics + looted artifacts, transfer `owner_id`, and transition back to `OCCUPIED` or `PEACEFUL`. Shop purchases, gear equipping, army recruitment, and bounty claims likewise execute inside `SELECT ... FOR UPDATE` transactions.
- **Trade-off:** Using PostgreSQL row locks as the single source of truth eliminates Redis/DB split-brain drift during variable interactive delve durations, paired with explicit `/abort` recovery and automatic cleanup when retreating from a delve.

### 2. Server-Authoritative Seeded Determinism
- **Design:** `simulate_raid` (`backend/app/engine/simulator.py`) accepts an explicit `seed` and immutable snapshots (`AttackerSnapshot` including equipped gear modifiers, `DungeonSnapshot`), using an isolated `random.Random(seed)` instance and deterministic A* tie-breaking `(y, x)`.
- **Trade-off:** Auto-raid outcomes are strictly reproducible byte-for-byte on the server, while playable Roguelike delves fetch authoritative starting snapshots/corruption rolls from PostgreSQL and commit structured delve chronicles on completion.

### 3. Server-Side Orthogonal BFS Graph Validation
- **Design:** Every `PUT /api/dungeons/{id}/layout` (and `/validate` dry run) executes 4-directional orthogonal BFS (`backend/app/engine/validator.py`) from the unique `ENTRANCE` to the unique `CORE`, rejecting blocked cores, diagonal-only gaps, entity cap violations, or unowned artifacts with HTTP `422` (`UNREACHABLE_CORE`) and reachable tile coordinates for visual editor highlighting.

### 4. Data-Driven Power Engine (Zero Hardcoded Ability Branches)
- **Design:** All 3 Pathways (Sequences 9–7), 4 Origins, 4 Traits, 6 Crests, 10 Monsters/Guardians, 5 Traps, 8 Sealed Artifacts (Pydantic-validated to forbid empty `drawbacks`), 8 Potions, 8 Equippable Gear items, 6 Army Units, 6 Hub NPCs, and 4 Bounties live in `config/*.yaml`. Composable effect primitives (`damage`, `heal`, `lifesteal`, `apply_status`, `cleanse`, `stat_mod`, `self_damage`, `core_damage`, `disarm_trap`, `on_kill_heal`) execute uniformly via `EffectRegistry` (`backend/app/engine/effects.py`).

---

## Quickstart

### Option A: One-Click Windows Launcher (Recommended)
Starts local PostgreSQL 16, applies Alembic migrations, runs FastAPI (`http://127.0.0.1:8000`), launches the Godot 4.7.2 client, and cleanly stops the backend when you close the game:
```powershell
.\play.ps1
```

### Option B: Docker Compose (PostgreSQL + Redis + FastAPI)
```bash
docker compose up --build
```
The API listens on `http://127.0.0.1:8000` (health check: `GET /health`, OpenAPI docs: `http://127.0.0.1:8000/docs`).

Then open **`godot_client/project.godot`** in **Godot 4.7.2** and press **F5** (Play), or run from terminal:
```powershell
Start-Process "C:\Path\To\Godot_v4.7.2-stable_win64.exe" -WorkingDirectory ".\godot_client"
```

### Option C: Manual Local Host Development
1. Start PostgreSQL 16 (configured via `backend/.env` or `DATABASE_URL`; Redis falls back automatically to `fakeredis` when `REDIS_FALLBACK_INMEMORY=true`).
2. Run migrations and start FastAPI:
   ```powershell
   cd backend
   .\.venv\Scripts\python.exe -m alembic upgrade head
   .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
   ```
3. Launch Godot 4.7.2 on `godot_client/` and click **DEMO LOGIN · Enter as Klein Moretti**.

---

## Verification & Test Commands

### 1. Backend Pytest Suite (Concurrency Locks, BFS Validation, YAML Engine, Determinism, RPG Progression, Monte Carlo Balance)
```powershell
cd backend
.\.venv\Scripts\pytest.exe -v
```

### 2. Live 25-Way Concurrency Stress Test (20 Simultaneous Raids + 5 Concurrent Edits)
With FastAPI running on `127.0.0.1:8000`:
```powershell
cd backend
.\.venv\Scripts\python.exe scripts\stress_test_concurrency.py
```

### 3. Godot 4.7.2 Headless Live End-to-End Test (Hub, NPCs, Potions, Army, Gear, Interactive Delve, Replay, BFS 422, Rebuild, Advancement, Bounties)
With FastAPI running on `127.0.0.1:8000`:
```powershell
Start-Process "C:\Users\ASUS TUF\Desktop\Godot_v4.7.2-stable_win64.exe" -WorkingDirectory ".\godot_client" -ArgumentList "--headless --script res://tests/test_godot_e2e.gd --log-file godot_e2e.log" -Wait
```

---

## Project Layout

```text
├── config/
│   ├── pathways.yaml            # 3 Pathways (Seq 9→7)
│   ├── character_creation.yaml  # Origins, Traits, Crests, Appearances, 3 Presets, Rival Lore
│   ├── entities.yaml            # 10 Guardians/Monsters, 5 Traps, Placement Rules
│   ├── artifacts.yaml           # 8 Sealed Artifacts (Buff + Drawback) & Corruption Tiers
│   ├── items.yaml               # 8 Potions + 8 Equippable Gear Items (Weapons/Coats/Charms)
│   ├── army.yaml                # 6 Recruitable Army Unit Types (Squad Cap 4)
│   └── npcs.yaml                # 6 Sanctum Hub NPCs + 4 Spirit World Bounties
├── tools/
│   └── generate_pixel_assets.py # Generates 71 crisp pixel-art sprites & portraits
├── backend/
│   ├── alembic/                 # PostgreSQL schema migrations (0001..0002)
│   ├── app/
│   │   ├── api/                 # auth, rules, dungeons, raids, players, rpg routers
│   │   ├── engine/              # YAML loader, EffectRegistry, BFS validator, simulator
│   │   ├── models/              # SQLAlchemy 2.0 Player, Dungeon, Raid models
│   │   ├── services/            # FOR UPDATE state machine, raid, advancement & RPG services
│   │   └── seed.py              # Demo DM + 3 Rival Dungeon Masters seeder
│   ├── scripts/stress_test_concurrency.py
│   └── tests/                   # Pytest unit, concurrency, RPG & integration suites
├── godot_client/
│   ├── project.godot            # Godot 4.7.2 GL Compatibility project (Nearest pixel filter)
│   ├── assets/sprites/          # 71 pixel-art sprites (hero, army, monsters, npcs, items, tiles)
│   ├── shaders/                 # Occult crimson vignette & combat hit-flash shaders
│   ├── scenes/                  # Main, Auth/Creator, Sanctum Hub, World Map, Editor, Delve, Replay, Grimoire
│   ├── scripts/                 # Autoloads (OccultTheme, SpriteBank, ApiClient, GameState), visuals & UI
│   └── tests/                   # Headless SceneTree E2E & screenshot verification scripts
├── play.ps1                     # One-click Windows launcher
└── docker-compose.yml           # Single-command db + redis + backend orchestration
```
