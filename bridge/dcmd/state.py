"""Desired console state per unit. Setters queue only real changes; redraw() rebuilds everything
(the console blanks displays/LEDs when a claim ends, so a reclaim must repaint)."""

from __future__ import annotations

from dataclasses import dataclass, field

from bridge.dcmd import codec

MeterWords = tuple[int, int, int, int]      # left bar, left peak, right bar, right peak


@dataclass
class UnitState:
    faders: dict[int, int] = field(default_factory=dict)
    leds: dict[tuple[int, int], bool] = field(default_factory=dict)
    rings: dict[tuple[int, int], int | None] = field(default_factory=dict)
    texts: dict[tuple[int, int], str] = field(default_factory=dict)
    meters: dict[int, MeterWords] = field(default_factory=dict)
    pending: list[bytes] = field(default_factory=list)

    def _set(self, table: dict, key, value, rec: bytes) -> None:
        if table.get(key) != value:
            table[key] = value
            self.pending.append(rec)

    def set_fader(self, strip: int, position: int) -> None:
        self._set(self.faders, strip, position, codec.motor(strip, position))

    def set_led(self, a: int, b: int, on: bool) -> None:
        self._set(self.leds, (a, b), on, codec.led(a, b, on))

    def set_ring(self, a: int, b: int, bit: int | None) -> None:
        self._set(self.rings, (a, b), bit, codec.ring(a, b, bit))

    def set_text(self, a: int, b: int, text: str) -> None:
        self._set(self.texts, (a, b), text, codec.text(a, b, text))

    def set_meter(self, strip: int, words: MeterWords) -> None:
        self.meters[strip] = words      # meters go out as a whole frame, not as records

    def take_pending(self) -> list[bytes]:
        recs, self.pending = self.pending, []
        return recs

    def redraw(self) -> list[bytes]:
        """Every known output, e.g. after a (re)claim. Clears the pending queue."""
        self.pending = []
        return ([codec.motor(s, p) for s, p in self.faders.items()]
                + [codec.led(a, b, on) for (a, b), on in self.leds.items()]
                + [codec.ring(a, b, bit) for (a, b), bit in self.rings.items()]
                + [codec.text(a, b, t) for (a, b), t in self.texts.items()])

    def meter_body(self) -> bytes:
        return codec.meter_body(self.meters)
