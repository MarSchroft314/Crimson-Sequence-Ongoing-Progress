from __future__ import annotations

from datetime import datetime, timezone
from enum import StrEnum
import uuid

from sqlalchemy import DateTime, Enum, ForeignKey, Integer, String
from sqlalchemy.dialects.postgresql import JSONB, UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class DungeonState(StrEnum):
    PEACEFUL = "PEACEFUL"
    UNDER_SIEGE = "UNDER_SIEGE"
    OCCUPIED = "OCCUPIED"
    REBUILDING = "REBUILDING"


class Dungeon(Base):
    __tablename__ = "dungeons"

    id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    owner_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("players.id"), index=True, nullable=False
    )
    original_owner_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("players.id"), nullable=False
    )
    state: Mapped[DungeonState] = mapped_column(
        Enum(
            DungeonState,
            name="dungeon_state",
            values_callable=lambda obj: [e.value for e in obj],
        ),
        default=DungeonState.PEACEFUL,
        index=True,
        nullable=False,
    )
    grid_width: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    grid_height: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    layout_json: Mapped[dict] = mapped_column(JSONB, nullable=False)
    corruption_score: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    corruption_tier: Mapped[str] = mapped_column(
        String(32), default="STABLE", nullable=False
    )
    active_raid_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), nullable=True
    )
    version: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        onupdate=lambda: datetime.now(timezone.utc),
        nullable=False,
    )
