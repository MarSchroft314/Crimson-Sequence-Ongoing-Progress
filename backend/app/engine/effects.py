from __future__ import annotations

from dataclasses import dataclass, field
import random
from typing import Any, Callable

from app.engine.schemas import EffectOpcode, EffectSpec

# Ratio defense scaling constant (K=35): prevents armor immunity while keeping DEF impactful.
ARMOR_MITIGATION_K = 35.0


@dataclass(frozen=True)
class StatModifier:
    source_id: str
    stat: str
    kind: str  # "flat" | "pct"
    value: float


@dataclass
class StatusInstance:
    name: str
    remaining_ticks: int
    potency: float


@dataclass(frozen=True)
class DamageData:
    raw_amount: float
    damage_type: str
    bypass_armor: bool = False
    can_crit: bool = False
    can_dodge: bool = False
    source_name: str = ""


@dataclass
class CombatActor:
    actor_id: str
    name: str
    x: int
    y: int
    base_stats: dict[str, float]
    hp: int = 0
    modifiers: list[StatModifier] = field(default_factory=list)
    statuses: dict[str, StatusInstance] = field(default_factory=dict)
    disarm_charges: int = 0
    on_kill_heal_amount: int = 0
    cooldowns: dict[str, int] = field(default_factory=dict)
    tier: str = "player"

    def __post_init__(self) -> None:
        if self.hp <= 0:
            self.hp = self.max_hp

    @property
    def max_hp(self) -> int:
        return max(1, int(round(self.stat("max_hp"))))

    @property
    def is_alive(self) -> bool:
        return self.hp > 0

    @property
    def is_stunned(self) -> bool:
        return "STUNNED" in self.statuses and self.statuses["STUNNED"].remaining_ticks > 0

    def add_modifier(self, source_id: str, stat: str, kind: str, value: float) -> None:
        self.modifiers.append(StatModifier(source_id=source_id, stat=stat, kind=kind, value=value))

    def remove_modifiers_by_source(self, source_id: str) -> None:
        self.modifiers = [m for m in self.modifiers if m.source_id != source_id]

    def stat(self, name: str) -> float:
        base = float(self.base_stats.get(name, 0.0))
        flat = sum(m.value for m in self.modifiers if m.stat == name and m.kind == "flat")
        pct = sum(m.value for m in self.modifiers if m.stat == name and m.kind == "pct")
        val = (base + flat) * (1.0 + pct)

        # Active status stat hooks
        if name == "dodge_chance" and "DODGE_VEIL" in self.statuses:
            val += self.statuses["DODGE_VEIL"].potency
        elif name == "def" and "ARMOR_SUNDER" in self.statuses:
            val -= self.statuses["ARMOR_SUNDER"].potency
        elif name == "atk" and "SANITY_SHATTER" in self.statuses:
            val -= self.statuses["SANITY_SHATTER"].potency * 0.5

        if name in {"max_hp", "atk", "speed"}:
            return max(1.0, val)
        if name == "def":
            return max(0.0, val)
        if name in {"crit_chance", "dodge_chance", "trap_resist"}:
            return max(0.0, min(0.75, val))
        return val


@dataclass
class EffectResult:
    damage_dealt: int = 0
    self_damage_dealt: int = 0
    heal_amount: int = 0
    core_damage: int = 0
    is_crit: bool = False
    dodged: bool = False
    status_applied: str | None = None
    cleansed: list[str] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)


def resolve_damage(
    damage: DamageData,
    defender: CombatActor,
    attacker: CombatActor | None,
    rng: random.Random,
) -> tuple[int, bool, bool]:
    """Resolve typed DamageData against defender with dodge, crit, and ratio armor mitigation."""
    if damage.can_dodge and rng.random() < defender.stat("dodge_chance"):
        return 0, False, True

    is_crit = False
    amount = float(damage.raw_amount)
    if damage.can_crit and attacker is not None and rng.random() < attacker.stat("crit_chance"):
        is_crit = True
        amount *= 1.5

    if not damage.bypass_armor:
        defense = defender.stat("def")
        amount = amount * (ARMOR_MITIGATION_K / (ARMOR_MITIGATION_K + max(0.0, defense)))

    final_dmg = max(1, int(round(amount)))
    defender.hp = max(0, defender.hp - final_dmg)
    return final_dmg, is_crit, False


class EffectRegistry:
    """Generic opcode dispatcher for all YAML-authored powers, traps, artifacts, and consumables."""

    def __init__(self) -> None:
        self._handlers: dict[EffectOpcode, Callable[..., None]] = {
            EffectOpcode.DAMAGE: self._op_damage,
            EffectOpcode.HEAL: self._op_heal,
            EffectOpcode.LIFESTEAL: self._op_lifesteal,
            EffectOpcode.APPLY_STATUS: self._op_apply_status,
            EffectOpcode.CLEANSE: self._op_cleanse,
            EffectOpcode.STAT_MOD: self._op_stat_mod,
            EffectOpcode.SELF_DAMAGE: self._op_self_damage,
            EffectOpcode.CORE_DAMAGE: self._op_core_damage,
            EffectOpcode.DISARM_TRAP: self._op_disarm_trap,
            EffectOpcode.ON_KILL_HEAL: self._op_on_kill_heal,
        }

    def apply_effects(
        self,
        effects: list[EffectSpec],
        *,
        source_id: str,
        source_name: str,
        caster: CombatActor | None,
        target: CombatActor | None,
        all_defenders: list[CombatActor],
        core_state: dict[str, Any],
        rng: random.Random,
        allow_crit_and_dodge: bool = True,
    ) -> EffectResult:
        agg = EffectResult()
        for eff in effects:
            handler = self._handlers.get(eff.opcode)
            if handler is None:
                raise ValueError(f"Unsupported effect opcode: {eff.opcode}")
            handler(
                eff,
                source_id=source_id,
                source_name=source_name,
                caster=caster,
                target=target,
                all_defenders=all_defenders,
                core_state=core_state,
                rng=rng,
                allow_crit_and_dodge=allow_crit_and_dodge,
                agg=agg,
            )
        return agg

    def _resolve_actor_targets(
        self,
        eff: EffectSpec,
        caster: CombatActor | None,
        target: CombatActor | None,
        all_defenders: list[CombatActor],
    ) -> list[CombatActor]:
        if eff.target == "self":
            return [caster] if caster is not None else []
        if eff.target == "all_defenders":
            return [d for d in all_defenders if d.is_alive]
        if target is not None:
            return [target]
        if caster is not None:
            return [caster]
        return []

    def _op_damage(
        self,
        eff: EffectSpec,
        *,
        source_name: str,
        caster: CombatActor | None,
        target: CombatActor | None,
        all_defenders: list[CombatActor],
        rng: random.Random,
        allow_crit_and_dodge: bool,
        agg: EffectResult,
        **_: Any,
    ) -> None:
        raw = float(eff.amount)
        if caster is not None and eff.scale_atk > 0:
            raw += caster.stat("atk") * eff.scale_atk
        for recipient in self._resolve_actor_targets(eff, caster, target, all_defenders):
            dmg_data = DamageData(
                raw_amount=raw,
                damage_type=eff.damage_type,
                bypass_armor=eff.bypass_armor,
                can_crit=allow_crit_and_dodge and caster is not None,
                can_dodge=allow_crit_and_dodge,
                source_name=source_name,
            )
            dealt, is_crit, dodged = resolve_damage(dmg_data, recipient, caster, rng)
            agg.damage_dealt += dealt
            agg.is_crit = agg.is_crit or is_crit
            agg.dodged = agg.dodged or dodged
            if dodged:
                agg.notes.append(f"{recipient.name} evaded {source_name}!")
            elif is_crit:
                agg.notes.append(f"CRIT! {source_name} struck {recipient.name} for {dealt} {eff.damage_type}.")
            else:
                agg.notes.append(f"{source_name} dealt {dealt} {eff.damage_type} to {recipient.name}.")

    def _op_heal(
        self,
        eff: EffectSpec,
        *,
        source_name: str,
        caster: CombatActor | None,
        target: CombatActor | None,
        all_defenders: list[CombatActor],
        core_state: dict[str, Any],
        agg: EffectResult,
        **_: Any,
    ) -> None:
        if eff.target == "core":
            before = core_state["hp"]
            core_state["hp"] = min(core_state["max_hp"], core_state["hp"] + eff.amount)
            healed = core_state["hp"] - before
            agg.heal_amount += healed
            agg.notes.append(f"{source_name} restored {healed} Core HP.")
            return
        for recipient in self._resolve_actor_targets(eff, caster, target, all_defenders):
            before = recipient.hp
            recipient.hp = min(recipient.max_hp, recipient.hp + eff.amount)
            healed = recipient.hp - before
            agg.heal_amount += healed
            agg.notes.append(f"{recipient.name} healed {healed} HP via {source_name}.")

    def _op_lifesteal(
        self,
        eff: EffectSpec,
        *,
        source_name: str,
        caster: CombatActor | None,
        target: CombatActor | None,
        all_defenders: list[CombatActor],
        rng: random.Random,
        allow_crit_and_dodge: bool,
        agg: EffectResult,
        **_: Any,
    ) -> None:
        if target is None:
            return
        raw = float(eff.amount)
        if caster is not None and eff.scale_atk > 0:
            raw += caster.stat("atk") * eff.scale_atk
        dmg_data = DamageData(
            raw_amount=raw,
            damage_type=eff.damage_type,
            bypass_armor=eff.bypass_armor,
            can_crit=allow_crit_and_dodge and caster is not None,
            can_dodge=allow_crit_and_dodge,
            source_name=source_name,
        )
        dealt, is_crit, dodged = resolve_damage(dmg_data, target, caster, rng)
        agg.damage_dealt += dealt
        agg.is_crit = agg.is_crit or is_crit
        agg.dodged = agg.dodged or dodged
        if dealt > 0 and caster is not None and eff.ratio > 0:
            drain = max(1, int(round(dealt * eff.ratio)))
            before = caster.hp
            caster.hp = min(caster.max_hp, caster.hp + drain)
            healed = caster.hp - before
            agg.heal_amount += healed
            agg.notes.append(
                f"{source_name} dealt {dealt} {eff.damage_type} and siphoned {healed} HP."
            )
        elif dodged:
            agg.notes.append(f"{target.name} evaded {source_name}!")

    def _op_apply_status(
        self,
        eff: EffectSpec,
        *,
        caster: CombatActor | None,
        target: CombatActor | None,
        all_defenders: list[CombatActor],
        agg: EffectResult,
        **_: Any,
    ) -> None:
        if not eff.status:
            return
        for recipient in self._resolve_actor_targets(eff, caster, target, all_defenders):
            if not recipient.is_alive:
                continue
            existing = recipient.statuses.get(eff.status)
            if existing:
                existing.remaining_ticks = max(existing.remaining_ticks, eff.duration)
                existing.potency = max(existing.potency, eff.potency)
            else:
                recipient.statuses[eff.status] = StatusInstance(
                    name=eff.status,
                    remaining_ticks=eff.duration,
                    potency=eff.potency,
                )
            agg.status_applied = eff.status
            agg.notes.append(f"{recipient.name} afflicted with {eff.status} ({eff.duration}t).")

    def _op_cleanse(
        self,
        eff: EffectSpec,
        *,
        caster: CombatActor | None,
        target: CombatActor | None,
        agg: EffectResult,
        **_: Any,
    ) -> None:
        recipient = caster or target
        if recipient is None:
            return
        to_remove = eff.statuses or list(recipient.statuses.keys())
        for st in to_remove:
            if st in recipient.statuses:
                del recipient.statuses[st]
                agg.cleansed.append(st)
        if agg.cleansed:
            agg.notes.append(f"{recipient.name} cleansed {', '.join(agg.cleansed)}.")

    def _op_stat_mod(
        self,
        eff: EffectSpec,
        *,
        source_id: str,
        caster: CombatActor | None,
        target: CombatActor | None,
        all_defenders: list[CombatActor],
        agg: EffectResult,
        **_: Any,
    ) -> None:
        if not eff.stat:
            return
        for recipient in self._resolve_actor_targets(eff, caster, target, all_defenders):
            prev_max = recipient.max_hp
            recipient.add_modifier(source_id, eff.stat, eff.kind, eff.value)
            if eff.stat == "max_hp":
                delta = recipient.max_hp - prev_max
                if delta > 0:
                    recipient.hp = min(recipient.max_hp, recipient.hp + delta)
                else:
                    recipient.hp = min(recipient.max_hp, recipient.hp)

    def _op_self_damage(
        self,
        eff: EffectSpec,
        *,
        source_name: str,
        caster: CombatActor | None,
        all_defenders: list[CombatActor],
        rng: random.Random,
        agg: EffectResult,
        **_: Any,
    ) -> None:
        recipients = [caster] if caster is not None else [d for d in all_defenders if d.is_alive]
        for recipient in recipients:
            dmg_data = DamageData(
                raw_amount=float(eff.amount),
                damage_type=eff.damage_type,
                bypass_armor=True,
                can_crit=False,
                can_dodge=False,
                source_name=source_name,
            )
            dealt, _, _ = resolve_damage(dmg_data, recipient, None, rng)
            agg.self_damage_dealt += dealt
            agg.notes.append(f"{source_name} backlash hit {recipient.name} for {dealt} {eff.damage_type}.")

    def _op_core_damage(
        self,
        eff: EffectSpec,
        *,
        source_name: str,
        core_state: dict[str, Any],
        agg: EffectResult,
        **_: Any,
    ) -> None:
        before = core_state["hp"]
        core_state["hp"] = max(1, core_state["hp"] - eff.amount) if before > 1 else before
        dealt = before - core_state["hp"]
        agg.core_damage += dealt
        if dealt > 0:
            agg.notes.append(f"{source_name} fractured the Dungeon Core for {dealt} HP.")

    def _op_disarm_trap(
        self,
        eff: EffectSpec,
        *,
        caster: CombatActor | None,
        target: CombatActor | None,
        agg: EffectResult,
        **_: Any,
    ) -> None:
        recipient = caster or target
        if recipient is not None:
            recipient.disarm_charges += max(1, eff.charges)
            agg.notes.append(f"{recipient.name} gained {eff.charges} Trap Disarm charge(s).")

    def _op_on_kill_heal(
        self,
        eff: EffectSpec,
        *,
        caster: CombatActor | None,
        target: CombatActor | None,
        **_: Any,
    ) -> None:
        recipient = caster or target
        if recipient is not None:
            recipient.on_kill_heal_amount += eff.amount


EFFECT_REGISTRY = EffectRegistry()
