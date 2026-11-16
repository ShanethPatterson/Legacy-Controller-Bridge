"""Fit Pro Tools names and parameter values into the D-Command's 6-character cells."""

import re

from bridge.constants import TEXT_CELL_CHARS

VOWELS = set("aeiou")


def abbreviate(name: str, width: int = TEXT_CELL_CHARS) -> str:
    """Drop spaces/punctuation, then lowercase vowels from the right (keeping the first letter), then truncate.
    Matches PT's own D-Command abbreviation where we have samples ("Audio10" -> "Audi10", S2)."""
    chars = [c for c in name if c.isalnum()] if len(name) > width else list(name)
    i = len(chars) - 1
    while len(chars) > width and i > 0:
        if chars[i] in VOWELS:
            del chars[i]
        i -= 1
    return "".join(chars[:width])


UNIT_SUFFIX = re.compile(r"(?<=[\d.k])(dB|Hz|ms|s|%)$")    # keep a "k" multiplier, drop the unit itself
TRAILING_ZERO = re.compile(r"\.0+(?=\D*$)")                # "200.0Hz" -> "200Hz"


def fit_value(text: str, width: int = TEXT_CELL_CHARS) -> str:
    """Values keep their sign and decimal point: drop spaces, then a trailing .0, then the unit, then truncate."""
    value = text.replace(" ", "")
    for shorten in (lambda v: TRAILING_ZERO.sub("", v), lambda v: UNIT_SUFFIX.sub("", v)):
        if len(value) > width:
            value = shorten(value)
    return value[:width]
