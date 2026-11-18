"""EuControl's soft keys as it reports them (label, light), so a console switch maps to a key by name and its LED
follows that key's light. Keys are (bank, key): bank 03 = the 12-key set, bank 02 = the 24-key grid's current page."""

from __future__ import annotations

Key = tuple[int, int]


def normalize(label: str) -> str:
    return " ".join(label.split()).casefold()


class SoftKeys:
    def __init__(self) -> None:
        self.labels: dict[Key, str] = {}
        self.unlit: dict[Key, bool] = {}
        self.grid_page: int | None = None

    def find(self, label: str) -> Key | None:
        wanted = normalize(label)
        return next((k for k, text in self.labels.items() if normalize(text) == wanted), None)

    def lit(self, label: str) -> bool:
        key = self.find(label)
        return key is not None and self.unlit.get(key) is False
