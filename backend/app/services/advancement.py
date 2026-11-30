from __future__ import annotations

import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.engine.loader import RulesRegistry
from app.models.player import Player
from app.services.state_machine import ServiceError


def advance_player_sequence(
    db: Session, *, player_id: uuid.UUID, rules: RulesRegistry
) -> dict:
    """Consume Beyonder Characteristics under row lock to advance Sequence 9 -> 8 -> 7."""
    player = db.scalar(select(Player).where(Player.id == player_id).with_for_update())
    if player is None:
        raise ServiceError(404, "PLAYER_NOT_FOUND", "Player not found.")

    if player.sequence_level <= 7:
        raise ServiceError(
            400,
            "MAX_SEQUENCE_REACHED",
            "You have already reached Sequence 7 (the apex of the MVP occult hierarchy).",
        )

    pathway = rules.pathways.get(player.pathway_id)
    if pathway is None:
        raise ServiceError(400, "INVALID_PATHWAY", f"Unknown pathway '{player.pathway_id}'.")

    next_level = player.sequence_level - 1
    next_seq = pathway.sequences.get(next_level)
    if next_seq is None:
        raise ServiceError(400, "SEQUENCE_UNAVAILABLE", f"Sequence {next_level} not defined.")

    cost = next_seq.characteristics_required
    if player.characteristics_count < cost:
        raise ServiceError(
            400,
            "INSUFFICIENT_CHARACTERISTICS",
            f"Advancing to Sequence {next_level} ({next_seq.title}) requires {cost} Beyonder Characteristics (you have {player.characteristics_count}).",
            {
                "required": cost,
                "available": player.characteristics_count,
                "next_sequence": next_level,
            },
        )

    player.characteristics_count -= cost
    player.sequence_level = next_level
    db.commit()
    db.refresh(player)

    return {
        "player": player,
        "previous_sequence": next_level + 1,
        "new_sequence": next_level,
        "new_title": next_seq.title,
        "characteristics_spent": cost,
    }
