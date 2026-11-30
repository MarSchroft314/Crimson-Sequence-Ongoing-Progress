from __future__ import annotations

from datetime import datetime, timezone
import uuid

from sqlalchemy import Boolean, CheckConstraint, DateTime, Integer, String
from sqlalchemy.dialects.postgresql import JSONB, UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class Player(Base):
    __tablename__ = "players"
    __table_args__ = (
        CheckConstraint(
            "sequence_level BETWEEN 7 AND 9",
            name="ck_players_sequence_level_range",
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4
    )
    username: Mapped[str] = mapped_column(
        String(64), unique=True, index=True, nullable=False
    )
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    is_demo: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)

    pathway_id: Mapped[str] = mapped_column(String(64), nullable=False)
    sequence_level: Mapped[int] = mapped_column(Integer, default=9, nullable=False)
    origin_id: Mapped[str] = mapped_column(
        String(64), default="nighthawk_defector", nullable=False
    )
    trait_id: Mapped[str] = mapped_column(
        String(64), default="blood_oath", nullable=False
    )
    crest_id: Mapped[str] = mapped_column(
        String(64), default="scarlet_eye", nullable=False
    )

    characteristics_count: Mapped[int] = mapped_column(
        Integer, default=0, nullable=False
    )
    gold: Mapped[int] = mapped_column(Integer, default=250, nullable=False)

    appearance_json: Mapped[dict] = mapped_column(
        JSONB,
        default=lambda: {
            "hat": "top_hat",
            "coat": "crimson",
            "weapon": "silver_cane_sword",
        },
        nullable=False,
    )
    equipped_gear_json: Mapped[dict] = mapped_column(
        JSONB,
        default=lambda: {
            "weapon": "silver_cane_sword",
            "coat": "victorian_trenchcoat",
            "charm": None,
        },
        nullable=False,
    )
    owned_gear: Mapped[list[str]] = mapped_column(
        JSONB,
        default=lambda: ["silver_cane_sword", "victorian_trenchcoat"],
        nullable=False,
    )
    army_roster: Mapped[list[str]] = mapped_column(
        JSONB,
        default=lambda: [
            "clockwork_vanguard",
            "nighthawk_rifleman",
            "sanguine_acolyte",
        ],
        nullable=False,
    )
    completed_bounties: Mapped[list[str]] = mapped_column(
        JSONB, default=list, nullable=False
    )

    artifact_inventory: Mapped[list[str]] = mapped_column(
        JSONB, default=list, nullable=False
    )
    consumable_inventory: Mapped[dict[str, int]] = mapped_column(
        JSONB, default=dict, nullable=False
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )
