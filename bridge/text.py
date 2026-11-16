"""Fit Pro Tools names into the D-Command's 6-character cells."""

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
