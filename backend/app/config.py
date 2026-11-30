from __future__ import annotations

from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    database_url: str = (
        "postgresql+psycopg://crimson:crimson_secret@localhost:5432/crimson_sequence"
    )
    redis_url: str = "redis://localhost:6379/0"
    redis_fallback_inmemory: bool = True

    jwt_secret: str = "crimson-sequence-occult-secret-change-in-prod"
    jwt_algorithm: str = "HS256"
    jwt_expire_minutes: int = 1440

    seed_on_startup: bool = True
    config_dir: str = "../config"
    cors_origins: str = "http://localhost:5173,http://127.0.0.1:5173,http://localhost:3000"

    @property
    def resolved_config_dir(self) -> Path:
        raw = Path(self.config_dir)
        if raw.is_absolute() and raw.exists():
            return raw
        backend_root = Path(__file__).resolve().parents[1]
        candidate = (backend_root / raw).resolve()
        if candidate.exists():
            return candidate
        repo_root_candidate = (backend_root.parent / "config").resolve()
        if repo_root_candidate.exists():
            return repo_root_candidate
        return candidate

    @property
    def cors_origins_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    return Settings()
