from __future__ import annotations

from collections.abc import Generator
import logging
from typing import Any

import fakeredis
import redis
from sqlalchemy import create_engine
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from app.config import get_settings

logger = logging.getLogger(__name__)


class Base(DeclarativeBase):
    pass


_settings = get_settings()

engine = create_engine(
    _settings.database_url,
    pool_pre_ping=True,
    pool_size=25,
    max_overflow=25,
    future=True,
)

SessionLocal = sessionmaker(
    bind=engine,
    autocommit=False,
    autoflush=False,
    expire_on_commit=False,
    class_=Session,
)

_redis_client: Any = None


def get_db() -> Generator[Session, None, None]:
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def get_redis_client() -> Any:
    global _redis_client
    if _redis_client is not None:
        return _redis_client

    settings = get_settings()
    try:
        client = redis.from_url(
            settings.redis_url,
            decode_responses=True,
            socket_connect_timeout=1.5,
            socket_timeout=1.5,
        )
        client.ping()
        _redis_client = client
        logger.info("Connected to Redis at %s", settings.redis_url)
    except Exception as exc:
        if not settings.redis_fallback_inmemory:
            raise
        logger.warning("Redis unavailable (%s); using fakeredis fallback.", exc)
        _redis_client = fakeredis.FakeRedis(decode_responses=True)
    return _redis_client


def reset_redis_client() -> None:
    global _redis_client
    _redis_client = None
