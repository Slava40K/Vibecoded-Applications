"""Flächen und Linien der Kartenbeschreibung (Terrain-Builder).

Alle Koordinaten in Metern, Ursprung in der Kartenmitte, x nach Osten, z nach
Süden (Godot-Konvention: Spieler im Süden = +z, Gegner im Norden = -z).

Entwurfsmuster: **Strategy** – :class:`Area` ist die gemeinsame Schnittstelle
für Rechteck und Vieleck; Generator-Schritte fragen nur ``contains``,
``distance`` und ``random_point`` ab und kennen die konkrete Form nicht.
**Factory Method** – :func:`area_from_spec` erzeugt die passende Form aus
der Beschreibungsdatei.
"""
from __future__ import annotations

import math
from abc import ABC, abstractmethod

import numpy as np


class SpecError(ValueError):
    """Fehler in der Kartenbeschreibung, mit verständlicher deutscher Meldung."""


def _segment_distance(xs, zs, ax, az, bx, bz):
    """Abstand der Punkte (xs, zs) zur Strecke a–b (numpy, elementweise)."""
    dx, dz = bx - ax, bz - az
    ll = dx * dx + dz * dz
    if ll < 1e-12:
        return np.hypot(xs - ax, zs - az)
    t = np.clip(((xs - ax) * dx + (zs - az) * dz) / ll, 0.0, 1.0)
    return np.hypot(xs - (ax + t * dx), zs - (az + t * dz))


class Area(ABC):
    """Abstrakte Fläche auf der Karte (Strategy)."""

    @abstractmethod
    def contains(self, x: float, z: float) -> bool:
        """Liegt der Punkt (x, z) in der Fläche?"""

    @abstractmethod
    def distance(self, xs: np.ndarray, zs: np.ndarray) -> np.ndarray:
        """Abstand jedes Punkts zur Fläche in Metern (0 innerhalb)."""

    @abstractmethod
    def bounds(self) -> tuple[float, float, float, float]:
        """Umschließendes Rechteck (x0, x1, z0, z1)."""

    def random_point(self, rng) -> tuple[float, float]:
        """Zufälliger Punkt in der Fläche (Verwerfungsverfahren über ``bounds``).

        Für Rechtecke werden genau zwei Zufallszahlen gezogen (x, dann z)."""
        x0, x1, z0, z1 = self.bounds()
        for _ in range(200):
            x, z = rng.uniform(x0, x1), rng.uniform(z0, z1)
            if self.contains(x, z):
                return x, z
        return (x0 + x1) / 2, (z0 + z1) / 2

    def grown(self, margin: float) -> "Area":
        """Gleiche Fläche, um ``margin`` Meter vergrößert (für Sperrzonen)."""
        return _GrownArea(self, margin)


class RectArea(Area):
    """Achsparalleles Rechteck ``[x0, x1, z0, z1]``."""

    def __init__(self, x0: float, x1: float, z0: float, z1: float):
        if x1 < x0 or z1 < z0:
            raise SpecError("Rechteck [%s, %s, %s, %s]: x0 ≤ x1 und z0 ≤ z1 nötig" % (x0, x1, z0, z1))
        self.x0, self.x1, self.z0, self.z1 = float(x0), float(x1), float(z0), float(z1)

    def contains(self, x, z):
        return self.x0 < x < self.x1 and self.z0 < z < self.z1

    def distance(self, xs, zs):
        dx = np.maximum(np.maximum(self.x0 - xs, xs - self.x1), 0.0)
        dz = np.maximum(np.maximum(self.z0 - zs, zs - self.z1), 0.0)
        return np.hypot(dx, dz)

    def bounds(self):
        return self.x0, self.x1, self.z0, self.z1

    def grown(self, margin):
        return RectArea(self.x0 - margin, self.x1 + margin, self.z0 - margin, self.z1 + margin)


class PolygonArea(Area):
    """Beliebiges Vieleck aus Eckpunkten ``[[x, z], ...]`` (geschlossen gedacht)."""

    def __init__(self, points):
        if len(points) < 3:
            raise SpecError("Vieleck braucht mindestens drei Punkte")
        self.pts = [(float(p[0]), float(p[1])) for p in points]

    def contains(self, x, z):
        inside = False
        n = len(self.pts)
        for i in range(n):
            (ax, az), (bx, bz) = self.pts[i], self.pts[(i + 1) % n]
            if (az > z) != (bz > z) and x < ax + (z - az) * (bx - ax) / (bz - az):
                inside = not inside
        return inside

    def _inside_mask(self, xs, zs):
        inside = np.zeros(np.shape(xs), dtype=bool)
        n = len(self.pts)
        for i in range(n):
            (ax, az), (bx, bz) = self.pts[i], self.pts[(i + 1) % n]
            if az == bz:
                continue
            cross = (az > zs) != (bz > zs)
            xint = ax + (zs - az) * (bx - ax) / (bz - az)
            inside ^= cross & (xs < xint)
        return inside

    def distance(self, xs, zs):
        d = np.full(np.shape(xs), np.inf)
        n = len(self.pts)
        for i in range(n):
            (ax, az), (bx, bz) = self.pts[i], self.pts[(i + 1) % n]
            d = np.minimum(d, _segment_distance(xs, zs, ax, az, bx, bz))
        return np.where(self._inside_mask(xs, zs), 0.0, d)

    def bounds(self):
        xs = [p[0] for p in self.pts]
        zs = [p[1] for p in self.pts]
        return min(xs), max(xs), min(zs), max(zs)


class _GrownArea(Area):
    """Decorator: vergrößert eine beliebige Fläche um einen Rand."""

    def __init__(self, inner: Area, margin: float):
        self.inner, self.margin = inner, float(margin)

    def contains(self, x, z):
        return float(self.inner.distance(np.array([x]), np.array([z]))[0]) < self.margin

    def distance(self, xs, zs):
        return np.maximum(self.inner.distance(xs, zs) - self.margin, 0.0)

    def bounds(self):
        x0, x1, z0, z1 = self.inner.bounds()
        m = self.margin
        return x0 - m, x1 + m, z0 - m, z1 + m


class Polyline:
    """Linienzug ``[[x, z], ...]`` (Straßen, Zäune, Baumreihen, Gräben)."""

    def __init__(self, points):
        if len(points) < 2:
            raise SpecError("Linie braucht mindestens zwei Punkte")
        self.pts = [(float(p[0]), float(p[1])) for p in points]

    def segments(self):
        """Paare aufeinanderfolgender Punkte."""
        return list(zip(self.pts[:-1], self.pts[1:]))

    @property
    def length(self) -> float:
        """Gesamtlänge in Metern."""
        return sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in self.segments())

    def distance(self, xs, zs):
        """Abstand jedes Punkts zur Mittellinie (numpy)."""
        d = np.full(np.shape(xs), np.inf)
        for (ax, az), (bx, bz) in self.segments():
            d = np.minimum(d, _segment_distance(xs, zs, ax, az, bx, bz))
        return d

    def distance_at(self, x: float, z: float) -> float:
        """Abstand eines einzelnen Punkts zur Mittellinie."""
        return float(self.distance(np.array([x]), np.array([z]))[0])

    def bounds(self):
        xs = [p[0] for p in self.pts]
        zs = [p[1] for p in self.pts]
        return min(xs), max(xs), min(zs), max(zs)


class BandArea(Area):
    """Fläche aus allen Punkten näher als ``half_width`` an einem Linienzug (z. B. Straße)."""

    def __init__(self, line: Polyline, half_width: float):
        self.line, self.hw = line, float(half_width)

    def contains(self, x, z):
        return self.line.distance_at(x, z) < self.hw

    def distance(self, xs, zs):
        return np.maximum(self.line.distance(xs, zs) - self.hw, 0.0)

    def bounds(self):
        x0, x1, z0, z1 = self.line.bounds()
        return x0 - self.hw, x1 + self.hw, z0 - self.hw, z1 + self.hw


def area_from_spec(value, where: str) -> Area:
    """Factory Method: ``[x0, x1, z0, z1]`` → Rechteck, ``{"rechteck": [...]}`` → Rechteck,
    ``{"vieleck": [[x, z], ...]}`` oder eine Liste von Punkten → Vieleck."""
    if isinstance(value, dict):
        if "rechteck" in value:
            return area_from_spec(value["rechteck"], where)
        if "vieleck" in value:
            return PolygonArea(value["vieleck"])
        raise SpecError("%s: Fläche braucht 'rechteck' oder 'vieleck'" % where)
    if isinstance(value, (list, tuple)):
        if len(value) == 4 and all(isinstance(v, (int, float)) for v in value):
            return RectArea(*value)
        if value and all(isinstance(p, (list, tuple)) and len(p) == 2 for p in value):
            return PolygonArea(value)
    raise SpecError("%s: unbekannte Fläche %r" % (where, value))
