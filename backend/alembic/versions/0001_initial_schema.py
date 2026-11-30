"""initial schema

Revision ID: 0001_initial
Revises:
Create Date: 2026-11-30 00:50:00
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = "0001_initial"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    dungeon_state_enum = postgresql.ENUM(
        "PEACEFUL", "UNDER_SIEGE", "OCCUPIED", "REBUILDING", name="dungeon_state"
    )
    raid_status_enum = postgresql.ENUM(
        "IN_PROGRESS", "COMPLETED", "FAILED", name="raid_status"
    )
    raid_outcome_enum = postgresql.ENUM("VICTORY", "DEFEAT", name="raid_outcome")

    op.create_table(
        "players",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("username", sa.String(length=64), nullable=False),
        sa.Column("password_hash", sa.String(length=255), nullable=False),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("pathway_id", sa.String(length=64), nullable=False),
        sa.Column("sequence_level", sa.Integer(), nullable=False, server_default="9"),
        sa.Column(
            "origin_id",
            sa.String(length=64),
            nullable=False,
            server_default="nighthawk_defector",
        ),
        sa.Column(
            "trait_id", sa.String(length=64), nullable=False, server_default="blood_oath"
        ),
        sa.Column(
            "crest_id",
            sa.String(length=64),
            nullable=False,
            server_default="scarlet_eye",
        ),
        sa.Column(
            "characteristics_count", sa.Integer(), nullable=False, server_default="0"
        ),
        sa.Column(
            "artifact_inventory",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default="[]",
        ),
        sa.Column(
            "consumable_inventory",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default="{}",
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.CheckConstraint(
            "sequence_level BETWEEN 7 AND 9", name="ck_players_sequence_level_range"
        ),
    )
    op.create_index("ix_players_username", "players", ["username"], unique=True)

    op.create_table(
        "dungeons",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column(
            "owner_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("players.id"),
            nullable=False,
        ),
        sa.Column(
            "original_owner_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("players.id"),
            nullable=False,
        ),
        sa.Column(
            "state", dungeon_state_enum, nullable=False, server_default="PEACEFUL"
        ),
        sa.Column("grid_width", sa.Integer(), nullable=False, server_default="10"),
        sa.Column("grid_height", sa.Integer(), nullable=False, server_default="10"),
        sa.Column(
            "layout_json", postgresql.JSONB(astext_type=sa.Text()), nullable=False
        ),
        sa.Column("corruption_score", sa.Integer(), nullable=False, server_default="0"),
        sa.Column(
            "corruption_tier",
            sa.String(length=32),
            nullable=False,
            server_default="STABLE",
        ),
        sa.Column("active_raid_id", postgresql.UUID(as_uuid=True), nullable=True),
        sa.Column("version", sa.Integer(), nullable=False, server_default="1"),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
    )
    op.create_index("ix_dungeons_owner_id", "dungeons", ["owner_id"])
    op.create_index("ix_dungeons_state", "dungeons", ["state"])

    op.create_table(
        "raids",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True, nullable=False),
        sa.Column(
            "attacker_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("players.id"),
            nullable=False,
        ),
        sa.Column(
            "defender_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("players.id"),
            nullable=False,
        ),
        sa.Column(
            "dungeon_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("dungeons.id"),
            nullable=False,
        ),
        sa.Column("seed", sa.BigInteger(), nullable=False),
        sa.Column(
            "status", raid_status_enum, nullable=False, server_default="IN_PROGRESS"
        ),
        sa.Column("outcome", raid_outcome_enum, nullable=True),
        sa.Column("turns_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column(
            "equipped_consumables",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default="[]",
        ),
        sa.Column(
            "replay_log_json",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default="[]",
        ),
        sa.Column(
            "rewards_json",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default="{}",
        ),
        sa.Column(
            "started_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.func.now(),
        ),
        sa.Column("finished_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index("ix_raids_attacker_id", "raids", ["attacker_id"])
    op.create_index("ix_raids_defender_id", "raids", ["defender_id"])
    op.create_index("ix_raids_dungeon_id", "raids", ["dungeon_id"])


def downgrade() -> None:
    op.drop_index("ix_raids_dungeon_id", table_name="raids")
    op.drop_index("ix_raids_defender_id", table_name="raids")
    op.drop_index("ix_raids_attacker_id", table_name="raids")
    op.drop_table("raids")

    op.drop_index("ix_dungeons_state", table_name="dungeons")
    op.drop_index("ix_dungeons_owner_id", table_name="dungeons")
    op.drop_table("dungeons")

    op.drop_index("ix_players_username", table_name="players")
    op.drop_table("players")

    postgresql.ENUM(name="raid_outcome").drop(op.get_bind(), checkfirst=True)
    postgresql.ENUM(name="raid_status").drop(op.get_bind(), checkfirst=True)
    postgresql.ENUM(name="dungeon_state").drop(op.get_bind(), checkfirst=True)
