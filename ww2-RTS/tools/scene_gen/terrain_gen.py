"""Gelände für die Testkarte: Höhen (1-m-Raster) und Farbmasken (Weg, Feld, Krater).

Ergebnis wird als TerrainData-Ressource (assets/terrain/*.tres) gespeichert und
von scripts/graphics/terrain.gd zur Laufzeit zu Mesh und Kollision gebaut.
"""
import math
import numpy as np

SIZE = 400.0
RES = 401                      # Punkte pro Seite (1 m Abstand)
STEP = SIZE / (RES - 1)
HALF = SIZE / 2.0


def _value_noise(x, z, freq, seed):
    """Glattes Wertrauschen auf numpy-Gittern."""
    rng = np.random.default_rng(seed)
    n = int(SIZE * freq) + 3
    lattice = rng.random((n, n))
    gx = (x + HALF) * freq
    gz = (z + HALF) * freq
    ix = np.floor(gx).astype(int); iz = np.floor(gz).astype(int)
    fx = gx - ix; fz = gz - iz
    ux = fx * fx * (3 - 2 * fx); uz = fz * fz * (3 - 2 * fz)
    a = lattice[iz, ix]; b = lattice[iz, ix + 1]
    c = lattice[iz + 1, ix]; d = lattice[iz + 1, ix + 1]
    return (a * (1 - ux) + b * ux) * (1 - uz) + (c * (1 - ux) + d * ux) * uz


def _smoothstep(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _rect_dist(x, z, x0, x1, z0, z1):
    dx = np.maximum(np.maximum(x0 - x, x - x1), 0.0)
    dz = np.maximum(np.maximum(z0 - z, z - z1), 0.0)
    return np.hypot(dx, dz)


class Terrain:
    def __init__(self):
        c = np.linspace(-HALF, HALF, RES)
        self.x, self.z = np.meshgrid(c, c)      # [zeile = z, spalte = x]
        self.h = np.zeros((RES, RES))
        self.road = np.zeros((RES, RES))
        self.field = np.zeros((RES, RES))
        self.crater = np.zeros((RES, RES))
        self.craters = []                         # (x, z, radius, tiefe)

    # ------------------------------------------------------------ Hügel
    def hills(self, flat_rects, blend=18.0):
        x, z = self.x, self.z
        base = (_value_noise(x, z, 1 / 110.0, 11) - 0.45) * 9.0
        base += (_value_noise(x, z, 1 / 45.0, 12) - 0.5) * 3.0
        base += (_value_noise(x, z, 1 / 18.0, 13) - 0.5) * 0.8
        # Westlicher Höhenzug für Übersicht und Sichtschutz
        base += 5.0 * np.exp(-((x + 150) / 35.0) ** 2) * _smoothstep(-200, -60, -np.abs(z))
        dist = np.full_like(x, 1e9)
        for r in flat_rects:
            dist = np.minimum(dist, _rect_dist(x, z, *r))
        keep = _smoothstep(0.0, blend, dist)
        # Zum Kartenrand hin auf 0 auslaufen, dort schließt die Randfläche an
        edge = np.minimum(HALF - np.abs(x), HALF - np.abs(z))
        self.h = base * keep * _smoothstep(0.0, 30.0, edge)

    # ------------------------------------------------------------ Masken
    def paint_rect(self, layer, x0, x1, z0, z1, value=1.0):
        m = (self.x >= x0) & (self.x <= x1) & (self.z >= z0) & (self.z <= z1)
        arr = getattr(self, layer)
        arr[m] = np.maximum(arr[m], value)

    def paint_around(self, layer, cx, cz, radius, value):
        d = np.hypot(self.x - cx, self.z - cz)
        arr = getattr(self, layer)
        np.maximum(arr, value * (1 - _smoothstep(radius * 0.5, radius, d)), out=arr)

    # ------------------------------------------------------------ Krater
    def add_crater(self, cx, cz, radius, depth):
        r = np.hypot(self.x - cx, self.z - cz) / radius
        bowl = np.where(r < 1.0, -depth * (1 - r * r), 0.0)
        rim = np.where((r >= 0.8) & (r < 1.5), 0.25 * depth * np.sin(np.clip((r - 0.8) / 0.7, 0, 1) * math.pi), 0.0)
        rim = np.minimum(rim, 0.3)
        self.h += bowl + rim
        np.maximum(self.crater, 1 - _smoothstep(0.9, 1.35, r), out=self.crater)
        self.craters.append((cx, cz, radius, depth))

    # ------------------------------------------------------------ Gräben
    def carve_trench(self, cx, cz, rot_deg):
        """Ein 10-m-Segment wie scenes/environment/trench.tscn (vorne = lokal -Z)."""
        t = math.radians(rot_deg)
        c, s = math.cos(t), math.sin(t)
        dx, dz = self.x - cx, self.z - cz
        # Godot: lokal -> welt mit Y-Drehung; welt -> lokal umgekehrt
        lx = c * dx - s * dz
        lz = s * dx + c * dz
        ax, az = np.abs(lx), np.abs(lz)
        fx = np.clip(1 - np.maximum(ax - 5.0, 0) / 1.4, 0, 1)
        # Absenkung endet spätestens bei |z| = 2,0 (innerhalb der Wände bis 2,2), sonst Mulde hinter den Wänden
        fz = np.clip(1 - np.maximum(az - 0.8, 0) / 1.2, 0, 1)
        target = -1.45 * fx * fz
        # Rampe nach hinten (+Z), 1,6 m breit, von z 0,8 (y -1,2) bis z 4,0 (y 0)
        # Gelände knapp unter der Rampenfläche, am oberen Ende (z 4,0) bündig auf 0, dahinter unverändert.
        rz = np.clip(lz, 0.8, 4.0)
        margin = 0.3 * np.clip(4.0 - rz, 0, 1)
        ramp_y = -1.2 + (rz - 0.8) / 3.2 * 1.2 - margin
        rfx = np.clip(1 - np.maximum(ax - 0.8, 0) / 1.2, 0, 1)
        rfz = ((lz > 0.0) & (lz <= 4.0)).astype(float)
        ramp = ramp_y * rfx * rfz
        target = np.where(fx * fz > 0, target, np.inf)
        ramp = np.where(rfx * rfz > 0, ramp, np.inf)
        self.h = np.minimum(self.h, np.minimum(target, ramp))
        near = (ax < 7.0) & (az < 5.0)
        self.road[near] = np.maximum(self.road[near], 0.55)   # zertrampelter Schlamm

    # ------------------------------------------------------------ Abfrage
    def height_at(self, x, z):
        gx = (x + HALF) / STEP; gz = (z + HALF) / STEP
        i = min(max(int(math.floor(gx)), 0), RES - 2); j = min(max(int(math.floor(gz)), 0), RES - 2)
        fx = gx - i; fz = gz - j
        h = self.h
        a = h[j, i] * (1 - fx) + h[j, i + 1] * fx
        b = h[j + 1, i] * (1 - fx) + h[j + 1, i + 1] * fx
        return float(a * (1 - fz) + b * fz)

    def crater_at(self, x, z):
        for (cx, cz, r, _d) in self.craters:
            if (x - cx) ** 2 + (z - cz) ** 2 < (r * 1.3) ** 2:
                return True
        return False

    # ------------------------------------------------------------ Speichern
    def save(self, path, script_path="res://scripts/graphics/terrain_data.gd"):
        def fmt(v):
            s = ("%.2f" % v).rstrip("0").rstrip(".")
            return "0" if s in ("-0", "") else s
        heights = ", ".join(fmt(v) for v in self.h.ravel())
        m = np.stack([self.road, self.field, self.crater], axis=-1)
        m = np.clip(np.round(m * 15), 0, 15).astype(int) * 17      # 16 Stufen genügen
        masks = ", ".join(str(v) for v in m.ravel())
        with open(path, "w", encoding="utf-8") as fh:
            fh.write('[gd_resource type="Resource" script_class="TerrainData" format=3]\n\n')
            fh.write('[ext_resource type="Script" path="%s" id="1"]\n\n' % script_path)
            fh.write('[resource]\nscript = ExtResource("1")\n')
            fh.write('size = %s\nresolution = %d\n' % (fmt(SIZE), RES))
            fh.write('heights = PackedFloat32Array(%s)\n' % heights)
            fh.write('masks = PackedByteArray(%s)\n' % masks)
