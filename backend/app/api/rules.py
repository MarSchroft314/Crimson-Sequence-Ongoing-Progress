from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends

from app.engine.loader import RulesRegistry, get_rules_registry

router = APIRouter(prefix="/api/rules", tags=["rules"])


@router.get("")
def get_rules(rules: RulesRegistry = Depends(get_rules_registry)) -> dict[str, Any]:
    return rules.to_public_dict()
