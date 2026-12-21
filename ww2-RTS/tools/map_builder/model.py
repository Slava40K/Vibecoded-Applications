"""Zwischenergebnis des Generators: alles, was auf der Karte liegt (Terrain-Builder).

:class:`MapModel` ist das „Produkt“ des Builder-Musters: Der
:class:`~director.MapDirector` lässt die Generator-Schritte es füllen, danach
schreiben Exporter daraus die Godot-Szene oder das Vorschaubild. So kennt
kein Generator-Schritt das Ausgabeformat.

:class:`PlacementRules` bündelt die Regeln, wo Bäume und Krater stehen
dürfen (Abstand zu Straßen, Häusern, Gräben, Feldern, Startzonen).
"""
from __future__ import annotations

import math
from collections import defaultdict
from dataclasses import dataclass, field

import numpy as np


@dataclass
class Placed:
    """Ein platziertes Objekt: Position am Boden, Drehung um Y (Grad), Skalierung."""
    x: float
    z: float
    rot: float = 0.0
    scale: tuple = (1.0, 1.0, 1.0)
    y_offset: float = 0.0


@dataclass
class CoverSpot:
    """Deckungspunkt (CoverPoint): lokale −Z zeigt zum Feind. ``kind``: 0 LOW, 1 HIGH, 2 WINDOW."""
    x: float
    y: float
    z: float
    rot: float
    kind: int
    protection: float


@dataclass
class Marker:
    """Startmarker oder Flagge unter ``SpawnPoints``."""
    x: float
    y: float
    z: float
    rot: float


@dataclass
class SmokeColumn:
    """Rauchsäule (Stimmung)."""
    name: str
    x: float
    z: float
    scale: float = 1.0


@dataclass
class Road:
    """Straße für Vorschau und Regeln."""
    name: str
    line: object
    width: float
    tree_free: float


class PlacementRules:
    """Regeln für freie Plätze (Bäume, Krater). Wird von den Generator-Schritten gefüllt."""

    def __init__(self, model: "MapModel"):
        self.model = model
        self.tree_free_areas: list = []      # Flächen ohne Bäume (Straßenbänder, Felder, Startzonen)
        self.crater_free_areas: list = []    # Flächen ohne Krater (Startzonen)
        self.house_pad_tree = 10.0
        self.trench_pad_tree = 6.0
        self.tree_spacing = 3.0
        self._grid = defaultdict(list)

    def _near_house(self, x, z, pad):
        return any(abs(x - h.x) < pad and abs(z - h.z) < pad for h in self.model.houses)

    def tree_free(self, x: float, z: float) -> bool:
        """Darf hier ein Baum stehen?"""
        m = self.model
        lim = m.size / 2 - 10
        if abs(x) > lim or abs(z) > lim:
            return False
        for a in self.tree_free_areas:
            if a.contains(x, z):
                return False
        if self._near_house(x, z, self.house_pad_tree):
            return False
        if m.network is not None and m.network.segs and m.network.near(x, z, self.trench_pad_tree):
            return False
        if m.terrain.crater_at(x, z):
            return False
        gx, gz = int(x // 4), int(z // 4)
        s2 = self.tree_spacing ** 2
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for (px, pz) in self._grid[(gx + dx, gz + dz)]:
                    if (px - x) ** 2 + (pz - z) ** 2 < s2:
                        return False
        return True

    def occupy_tree(self, x: float, z: float):
        """Merkt einen Baum für den Mindestabstand."""
        self._grid[(int(x // 4), int(z // 4))].append((x, z))

    def crater_free(self, x: float, z: float, r: float) -> bool:
        """Darf hier ein Krater mit Radius r liegen?"""
        m = self.model
        if m.network is not None and m.network.segs and m.network.near(x, z, r + 6):
            return False
        for a in self.crater_free_areas:
            if a.contains(x, z):
                return False
        if self._near_house(x, z, 9 + r):
            return False
        if any((b.x - x) ** 2 + (b.z - z) ** 2 < (r + 2.5) ** 2 for b in m.sandbags):
            return False                     # Sandsäcke nicht in Krater kippen
        for (cx, cz, cr, _) in m.terrain.craters:
            if (x - cx) ** 2 + (z - cz) ** 2 < (r + cr + 1.0) ** 2:
                return False
        return True


@dataclass
class MapModel:
    """Alles, was die Generator-Schritte über die Karte festlegen."""
    size: float
    terrain: object                       # terrain_gen.Terrain
    network: object = None                # trenches.Network oder None
    relief_raw: np.ndarray = None         # Rohhöhen vor dem Einebnen (für relief.png)
    flat_areas: list = field(default_factory=list)
    roads: list = field(default_factory=list)
    fields: list = field(default_factory=list)
    forests: list = field(default_factory=list)
    villages: list = field(default_factory=list)
    houses: list = field(default_factory=list)
    fences: list = field(default_factory=list)
    sandbags: list = field(default_factory=list)
    trees: list = field(default_factory=list)
    smoke: list = field(default_factory=list)
    markers: dict = field(default_factory=dict)
    covers: dict = field(default_factory=dict)       # Gruppenname → [CoverSpot]
    trench_props: dict = field(default_factory=dict)
    start_zones: list = field(default_factory=list)  # (Seite, Fläche)
    camera: tuple = (0.0, 0.0)
    rules: PlacementRules = None
    log: list = field(default_factory=list)

    def __post_init__(self):
        self.rules = PlacementRules(self)

    def height_at(self, x: float, z: float) -> float:
        """Bodenhöhe inklusive Krater und Gräben."""
        return self.terrain.height_at(x, z)

    def add_cover(self, group: str, spot: CoverSpot):
        self.covers.setdefault(group, []).append(spot)

    def note(self, text: str):
        """Zeile für den Bericht des Generators."""
        self.log.append(text)


def rot_from_direction(dx: float, dz: float) -> float:
    """Drehung, bei der die Modell-X-Achse entlang (dx, dz) zeigt (wie bisher bei Zäunen)."""
    return math.degrees(math.atan2(-dz, dx))
