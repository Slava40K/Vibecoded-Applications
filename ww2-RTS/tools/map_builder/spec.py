"""Kartenbeschreibung ``karte.json`` laden (Terrain-Builder).

Die Datei ist JSON; Zeilenkommentare mit ``//`` sind erlaubt (werden vor dem
Einlesen entfernt). Der Aufbau ist in ``docs/KARTENFORMAT.md`` beschrieben.
:class:`MapSpec` kapselt die Rohdaten und bietet geprüfte Zugriffe; die
einzelnen Generator-Schritte (``layers.py``) lesen jeweils nur ihren
eigenen Abschnitt.
"""
from __future__ import annotations

import json
import os
import random
import re

from geometry import SpecError, area_from_spec

FORMAT_VERSION = 1

#: Blickrichtungen als Drehung um Y in Grad (lokale −Z zeigt dorthin).
DIRECTIONS = {"nord": 0.0, "west": 90.0, "sued": 180.0, "süd": 180.0, "ost": -90.0}


def _strip_comments(text: str) -> str:
    """Entfernt ``// ...`` außerhalb von Zeichenketten."""
    out = []
    for line in text.split("\n"):
        in_str = False
        esc = False
        cut = len(line)
        for i, ch in enumerate(line):
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = not in_str
            elif not in_str and line.startswith("//", i):
                cut = i
                break
        out.append(line[:cut])
    return "\n".join(out)


class MapSpec:
    """Geprüfte Sicht auf eine Kartenbeschreibung."""

    def __init__(self, data: dict, folder: str):
        self.data = data
        self.folder = folder
        if data.get("format", FORMAT_VERSION) != FORMAT_VERSION:
            raise SpecError("Kartenformat %s wird nicht unterstützt (erwartet %d)" % (data.get("format"), FORMAT_VERSION))
        self.name: str = self.require("name")
        self.size: float = float(data.get("groesse_m", 1000))
        if self.size % 20 != 0:
            raise SpecError("groesse_m muss ein Vielfaches von 20 sein (Grabenkacheln)")
        self.seed = data.get("seed", 1)

    @classmethod
    def load(cls, folder: str) -> "MapSpec":
        """Liest ``<folder>/karte.json``."""
        path = os.path.join(folder, "karte.json")
        with open(path, encoding="utf-8") as fh:
            text = _strip_comments(fh.read())
        try:
            data = json.loads(text)
        except json.JSONDecodeError as e:
            raise SpecError("%s, Zeile %d, Spalte %d: %s" % (path, e.lineno, e.colno, e.msg))
        return cls(data, folder)

    # ------------------------------------------------------------ Zugriffe
    def require(self, key: str):
        if key not in self.data:
            raise SpecError("Angabe '%s' fehlt in karte.json" % key)
        return self.data[key]

    def section(self, key: str, default=None):
        """Abschnitt der Beschreibung (oder ``default``)."""
        return self.data.get(key, default)

    def areas(self, key: str) -> list:
        """Liste von Flächen eines Abschnitts (Rechtecke oder Vielecke)."""
        return [area_from_spec(a, "%s[%d]" % (key, i)) for i, a in enumerate(self.data.get(key, []))]

    def rng(self, category: str, index: int = 0) -> random.Random:
        """Eigener, reproduzierbarer Zufallsgenerator je Merkmal.

        Ändert man ein Merkmal (z. B. einen Wald), bleiben alle anderen gleich."""
        return random.Random("%s/%s/%d" % (self.seed, category, index))

    @property
    def scene_path(self) -> str:
        """Ziel-Szene als res://-Pfad."""
        return self.data.get("szene", "res://scenes/maps/%s.tscn" % self.name)

    @property
    def template_path(self) -> str:
        """Szene, aus der Licht, HUD und Spiellogik-Knoten übernommen werden."""
        return self.data.get("vorlage", "res://scenes/maps/test_map.tscn")

    @property
    def terrain_name(self) -> str:
        """Dateiname (ohne Endung) der Gelände-Ressourcen in assets/terrain/."""
        return self.data.get("gelaende_datei", "%s_terrain" % self.name)


def direction_to_rot(value, where: str) -> float:
    """``"nord"``/``"sued"``/``"ost"``/``"west"`` oder Grad → Drehung um Y."""
    if isinstance(value, (int, float)):
        return float(value)
    key = str(value).lower()
    if key not in DIRECTIONS:
        raise SpecError("%s: unbekannte Richtung %r (nord, sued, ost, west oder Grad)" % (where, value))
    return DIRECTIONS[key]


def res_to_path(project_root: str, res_path: str) -> str:
    """res://… → Dateipfad im Projekt."""
    return os.path.join(project_root, re.sub(r"^res://", "", res_path))
