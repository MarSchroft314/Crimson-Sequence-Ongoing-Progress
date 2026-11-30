from __future__ import annotations

from contextlib import asynccontextmanager
import logging

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text

from app.api import auth, dungeons, players, raids, rpg, rules
from app.config import get_settings
from app.database import SessionLocal, get_redis_client
from app.engine.loader import reload_rules_registry
from app.engine.validator import LayoutValidationError
from app.seed import seed_world_if_needed
from app.services.state_machine import ServiceError

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_: FastAPI):
    settings = get_settings()
    loaded_rules = reload_rules_registry(settings.resolved_config_dir)
    logger.info(
        "Loaded occult ruleset: %d pathways, %d guardians, %d traps, %d artifacts.",
        len(loaded_rules.pathways),
        len(loaded_rules.guardians),
        len(loaded_rules.traps),
        len(loaded_rules.artifacts),
    )

    if settings.seed_on_startup:
        db = SessionLocal()
        try:
            seed_world_if_needed(db, loaded_rules)
        except Exception as exc:
            logger.warning("Startup seeding skipped or deferred: %s", exc)
        finally:
            db.close()

    get_redis_client()
    yield


app = FastAPI(
    title="Crimson Sequence API",
    description="Server-authoritative PvP Occult Dungeon Master conquest backend",
    version="0.1.0",
    lifespan=lifespan,
)

settings = get_settings()
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(ServiceError)
async def service_error_handler(_: Request, exc: ServiceError) -> JSONResponse:
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "detail": {
                "code": exc.code,
                "message": exc.message,
                "details": exc.details,
            }
        },
    )


@app.exception_handler(LayoutValidationError)
async def layout_error_handler(
    _: Request, exc: LayoutValidationError
) -> JSONResponse:
    return JSONResponse(
        status_code=422,
        content={
            "detail": {
                "code": exc.code,
                "message": exc.message,
                "details": exc.details,
            }
        },
    )


@app.get("/health")
def health_check() -> dict[str, str]:
    with SessionLocal() as db:
        db.execute(text("SELECT 1"))
    get_redis_client().ping()
    return {"status": "ok"}


app.include_router(auth.router)
app.include_router(rules.router)
app.include_router(dungeons.router)
app.include_router(raids.router)
app.include_router(players.router)
app.include_router(rpg.router)
