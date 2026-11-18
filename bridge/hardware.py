"""The connected console units, left to right, and the strips they add up to. A new surface (e.g. D-Control) is a
new UNIT_STRIPS entry."""

from __future__ import annotations

from dataclasses import dataclass
from functools import cached_property

from bridge.constants import DEFAULT_UNITS, MAIN_UNIT_MODELS, UNIT_STRIPS

Strip = tuple[str, int]                                   # (unit, strip on that unit)


@dataclass(frozen=True)
class Hardware:
    units: tuple[str, ...] = DEFAULT_UNITS

    def __post_init__(self) -> None:
        if unknown := [u for u in self.units if u not in UNIT_STRIPS]:
            raise ValueError(f"unknown console units {unknown}; known: {sorted(UNIT_STRIPS)}")

    @cached_property
    def strips(self) -> list[Strip]:
        return [(unit, s) for unit in self.units for s in range(UNIT_STRIPS[unit])]

    @cached_property
    def main(self) -> str | None:
        """The unit with the global controls, sections and soft keys, if any."""
        return next((u for u in self.units if u in MAIN_UNIT_MODELS), None)

    def strips_on(self, unit: str) -> int:
        return UNIT_STRIPS[unit] if unit in self.units else 0

    def index(self, unit: str, strip: int) -> int:
        return self.strips.index((unit, strip))
