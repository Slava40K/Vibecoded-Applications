"""Relief (natürliche Geländehöhen) einer Karte (Terrain-Builder).

Das Relief enthält nur Hügel, Höhenzüge und Senken. Ebene Zonen (Dörfer,
Straßen, Startzonen), Krater und Gräben legt der Generator danach darüber.

Entwurfsmuster: **Strategy** – :class:`ReliefSource` mit
:class:`ImageRelief` (16-Bit-Höhenbild) und :class:`ProceduralRelief`
(Rauschen plus Hügel aus der Beschreibung). **Decorator** –
:class:`HillsDecorator` legt beschriebene Hügel auf eine beliebige Quelle.
**Factory Method** – :func:`relief_from_spec`.

Höhenbild: Graustufen-PNG mit 16 Bit, ein Pixel je Meter, also
(Kartengröße + 1)² Pixel; Zeile 0 = Norden (z = −Größe/2), Spalte 0 = Westen.
Grauwert 0 = ``min_m``, 65535 = ``max_m``.
"""
from __future__ import annotations

import math
import os
from abc import ABC, abstractmethod

import numpy as np

from geometry import SpecError


def _smoothstep(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


class ReliefSource(ABC):
    """Liefert Rohhöhen im 1-m-Raster der Karte (Strategy)."""

    @abstractmethod
    def heights(self, xs: np.ndarray, zs: np.ndarray) -> np.ndarray:
        """Höhen für das Raster (xs, zs aus numpy.meshgrid, Zeile = z)."""

    def describe(self) -> str:
        """Kurzbeschreibung für die Ausgabe des Generators."""
        return type(self).__name__


class ImageRelief(ReliefSource):
    """Relief aus einem 16-Bit-Höhenbild."""

    def __init__(self, path: str, min_m: float, max_m: float):
        if not os.path.exists(path):
            raise SpecError("Höhenbild %s fehlt" % path)
        self.path, self.min_m, self.max_m = path, float(min_m), float(max_m)

    def heights(self, xs, zs):
        from PIL import Image
        img = Image.open(self.path)
        raw = np.array(img).astype(np.float64)
        if raw.ndim == 3:                      # farbig gespeichert: Mittel der Kanäle
            raw = raw[..., :3].mean(axis=2)
        full = 65535.0 if raw.max() > 255 or img.mode.startswith("I") else 255.0
        if raw.shape != xs.shape:
            raise SpecError("Höhenbild %s hat %d × %d Pixel, erwartet %d × %d (1 px je Meter plus 1)"
                            % (self.path, raw.shape[1], raw.shape[0], xs.shape[1], xs.shape[0]))
        return self.min_m + raw / full * (self.max_m - self.min_m)

    def describe(self):
        return "Höhenbild %s (%.1f … %.1f m)" % (os.path.basename(self.path), self.min_m, self.max_m)


class ProceduralRelief(ReliefSource):
    """Sanftes Rauschen in vier Frequenzen (wie bisher im Kartengenerator)."""

    def __init__(self, size: float, amplitude: float = 14.0, seed: int = 11):
        self.size, self.amplitude, self.seed = float(size), float(amplitude), int(seed)

    def _value_noise(self, xs, zs, freq, seed):
        rng = np.random.default_rng(seed)
        half = self.size / 2
        n = int(self.size * freq) + 3
        lattice = rng.random((n, n))
        gx = (xs + half) * freq
        gz = (zs + half) * freq
        ix = np.floor(gx).astype(int); iz = np.floor(gz).astype(int)
        fx = gx - ix; fz = gz - iz
        ux = fx * fx * (3 - 2 * fx); uz = fz * fz * (3 - 2 * fz)
        a = lattice[iz, ix]; b = lattice[iz, ix + 1]
        c = lattice[iz + 1, ix]; d = lattice[iz + 1, ix + 1]
        return (a * (1 - ux) + b * ux) * (1 - uz) + (c * (1 - ux) + d * ux) * uz

    def heights(self, xs, zs):
        a, s = self.amplitude, self.seed
        h = (self._value_noise(xs, zs, 1 / 220.0, s) - 0.45) * a
        h += (self._value_noise(xs, zs, 1 / 80.0, s + 1) - 0.5) * a * 0.35
        h += (self._value_noise(xs, zs, 1 / 30.0, s + 2) - 0.5) * 1.6
        h += (self._value_noise(xs, zs, 1 / 12.0, s + 3) - 0.5) * 0.4
        return h

    def describe(self):
        return "Rauschen (Amplitude %.1f m, Seed %d)" % (self.amplitude, self.seed)


class Hill:
    """Ein Hügel oder Höhenzug (negative Höhe = Senke), Gauß-Querschnitt.

    x, z: Mitte; laenge_m: Länge entlang der Achse (0 = runder Hügel);
    breite_m: Breite quer zur Achse; hoehe_m: Höhe über der Umgebung;
    winkel: Richtung der Achse in Grad (0 = Ost-West, 90 = Nord-Süd)."""

    def __init__(self, spec: dict, where: str):
        try:
            self.x, self.z = float(spec["x"]), float(spec["z"])
            self.height = float(spec["hoehe_m"])
            self.width = float(spec.get("breite_m", 40.0))
            self.length = float(spec.get("laenge_m", 0.0))
            self.angle = float(spec.get("winkel", 0.0))
        except KeyError as e:
            raise SpecError("%s: Angabe %s fehlt" % (where, e))

    def add_to(self, h, xs, zs):
        """Addiert den Hügel auf das Höhenfeld h (in place)."""
        t = math.radians(self.angle)
        along = (xs - self.x) * math.cos(t) + (zs - self.z) * math.sin(t)
        across = -(xs - self.x) * math.sin(t) + (zs - self.z) * math.cos(t)
        if self.length <= 0:
            h += self.height * np.exp(-(along ** 2 + across ** 2) / self.width ** 2)
        else:
            fade = 1 - _smoothstep(self.length * 0.35, self.length * 0.5, np.abs(along))
            h += self.height * np.exp(-(across / self.width) ** 2) * fade


class HillsDecorator(ReliefSource):
    """Decorator: legt beschriebene Hügel und Senken auf eine andere Quelle."""

    def __init__(self, inner: ReliefSource, hills: list[Hill]):
        self.inner, self.hills = inner, hills

    def heights(self, xs, zs):
        h = self.inner.heights(xs, zs)
        for hill in self.hills:
            hill.add_to(h, xs, zs)
        return h

    def describe(self):
        return "%s + %d Hügel/Senken" % (self.inner.describe(), len(self.hills))


def relief_from_spec(spec: dict, folder: str, size: float) -> ReliefSource:
    """Factory Method: baut die Reliefquelle aus dem Abschnitt ``relief`` der Beschreibung."""
    if spec.get("bild"):
        if "min_m" not in spec or "max_m" not in spec:
            raise SpecError("relief: zu 'bild' gehören 'min_m' und 'max_m'")
        src: ReliefSource = ImageRelief(os.path.join(folder, spec["bild"]), spec["min_m"], spec["max_m"])
    else:
        noise = spec.get("rauschen", {})
        src = ProceduralRelief(size, noise.get("amplitude_m", 14.0), noise.get("seed", 11))
    hills = [Hill(h, "relief.huegel[%d]" % i) for i, h in enumerate(spec.get("huegel", []))]
    return HillsDecorator(src, hills) if hills else src


def save_height_image(path: str, h: np.ndarray) -> tuple[float, float]:
    """Speichert Rohhöhen als 16-Bit-PNG. Liefert (min_m, max_m) für die Beschreibung."""
    from PIL import Image
    lo, hi = float(np.floor(h.min() * 10) / 10), float(np.ceil(h.max() * 10) / 10)
    if hi - lo < 0.1:
        hi = lo + 0.1
    v = np.round((h - lo) / (hi - lo) * 65535).astype(np.uint16)
    Image.fromarray(v).save(path)     # numpy uint16 → PNG mit 16 Bit Graustufen
    return lo, hi
