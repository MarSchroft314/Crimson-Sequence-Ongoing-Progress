from __future__ import annotations

import os
from pathlib import Path

from fastapi.testclient import TestClient
import pytest
from sqlalchemy import text

from app.config import get_settings
from app.database import Base, SessionLocal, engine
from app.engine.loader import reload_rules_registry
from app.main import app
from app.seed import reset_demo_world

TEST_DB_URL = os.environ.get(
    "DATABASE_URL",
    "postgresql+psycopg://crimson:crimson_secret@localhost:5432/crimson_sequence",
)


@pytest.fixture(scope="session")
def rules():
    config_dir = Path(__file__).resolve().parents[2] / "config"
    return reload_rules_registry(config_dir)


@pytest.fixture(scope="session", autouse=True)
def verify_postgres_schema():
    assert "postgresql" in str(engine.url), "Tests MUST run against real PostgreSQL."
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    Base.metadata.create_all(bind=engine)
    yield


@pytest.fixture()
def db_session(rules):
    with SessionLocal() as db:
        reset_demo_world(db, rules)
        yield db


@pytest.fixture()
def client(rules):
    get_settings()
    with TestClient(app) as c:
        c.post("/api/auth/demo/reset")
        yield c
