from __future__ import annotations

from datetime import datetime, timezone
from enum import StrEnum
import uuid

from sqlalchemy import BigInteger, DateTime, Enum, ForeignKey, Integer
from sqlalchemy.dialects.postgresql import JSONB, UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class RaidStatus(StrEnum):
    IN_PROGRESS = "IN_PROGRESS"
    COMPLETED = "COMPLETED"
    FAILED = "FAILED"


class RaidOutcome(StrEnum):
    VICTORY = "VICTORY"
    DEFEAT = "DEFEAT"


class Raid(Base):
    __tablename__ = "raids"

    id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4
    )
    attacker_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("players.id"), index=True, nullable=False
    )
    defender_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("players.id"), index=True, nullable=False
    )
    dungeon_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("dungeons.id"), index=True, nullable=False
    )
    seed: Mapped[int] = mapped_column(BigInteger, nullable=False)
    status: Mapped[RaidStatus] = mapped_column(
        Enum(
            RaidStatus,
            name="raid_status",
            values_callable=lambda obj: [e.value for e in obj],
        ),
        default=RaidStatus.IN_PROGRESS,
        nullable=False,
    )
    outcome: Mapped[RaidOutcome | None] = mapped_column(
        Enum(
            RaidOutcome,
            name="raid_outcome",
            values_callable=lambda obj: [e.value for e in obj],
        ),
        nullable=True,
    )
    turns_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    equipped_consumables: Mapped[list[str]] = mapped_column(
        JSONB, default=list, nullable=False
    )
    replay_log_json: Mapped[list[dict]] = mapped_column(
        JSONB, default=list, nullable=False
    )
    rewards_json: Mapped[dict] = mapped_column(JSONB, default=dict, nullable=False)
    started_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )
    finished_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
