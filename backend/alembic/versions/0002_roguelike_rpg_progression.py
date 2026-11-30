"""roguelike rpg progression

Revision ID: 0002_roguelike_rpg
Revises: 0001_initial
Create Date: 2026-11-30 02:45:00
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = "0002_roguelike_rpg"
down_revision = "0001_initial"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "players",
        sa.Column("gold", sa.Integer(), nullable=False, server_default="250"),
    )
    op.add_column(
        "players",
        sa.Column(
            "appearance_json",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default='{"hat":"top_hat","coat":"crimson","weapon":"silver_cane_sword"}',
        ),
    )
    op.add_column(
        "players",
        sa.Column(
            "equipped_gear_json",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default='{"weapon":"silver_cane_sword","coat":"victorian_trenchcoat","charm":null}',
        ),
    )
    op.add_column(
        "players",
        sa.Column(
            "owned_gear",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default='["silver_cane_sword","victorian_trenchcoat"]',
        ),
    )
    op.add_column(
        "players",
        sa.Column(
            "army_roster",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default='["clockwork_vanguard","nighthawk_rifleman","sanguine_acolyte"]',
        ),
    )
    op.add_column(
        "players",
        sa.Column(
            "completed_bounties",
            postgresql.JSONB(astext_type=sa.Text()),
            nullable=False,
            server_default="[]",
        ),
    )


def downgrade() -> None:
    op.drop_column("players", "completed_bounties")
    op.drop_column("players", "army_roster")
    op.drop_column("players", "owned_gear")
    op.drop_column("players", "equipped_gear_json")
    op.drop_column("players", "appearance_json")
    op.drop_column("players", "gold")
