from __future__ import annotations

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.auth import serialize_player
from app.auth import get_current_player
from app.database import get_db
from app.engine.loader import RulesRegistry, get_rules_registry
from app.models.player import Player
from app.schemas.api import AdvanceResponse
from app.services.advancement import advance_player_sequence

router = APIRouter(prefix="/api/players", tags=["players"])


@router.post("/advance", response_model=AdvanceResponse)
def advance_sequence(
    db: Session = Depends(get_db),
    current_player: Player = Depends(get_current_player),
    rules: RulesRegistry = Depends(get_rules_registry),
) -> AdvanceResponse:
    res = advance_player_sequence(db, player_id=current_player.id, rules=rules)
    return AdvanceResponse(
        player=serialize_player(res["player"]),
        previous_sequence=res["previous_sequence"],
        new_sequence=res["new_sequence"],
        new_title=res["new_title"],
        characteristics_spent=res["characteristics_spent"],
    )
