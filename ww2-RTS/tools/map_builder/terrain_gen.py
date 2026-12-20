"""Gelände: Höhen und Farbmasken (Weg/Schlamm, Feld, Krater) für eine Karte.

Gehört zum Terrain-Builder (tools/map_builder, übernommen aus tools/scene_gen am
20.12.2026). Das Datenformat der erzeugten TerrainData-Ressourcen (Höhen, Masken,
Kacheln) ist mit Graphics-Modelling vereinbart und darf nur nach Absprache
geändert werden (scripts/graphics/terrain.gd, terrain_data.gd, Gelände-Shader).

Gerechnet wird im 1-m-Raster. Gespeichert wird ein grobes 2-m-Raster für die ganze
Karte (mit Löchern) und feine 0,5-m-Kacheln (20 m) für Bereiche mit Gräben, als
TerrainData-Ressourcen. Die Gräben selbst gräbt tools/scene_gen/trenches.py in die
feinen Kacheln. scripts/graphics/terrain.gd baut daraus Meshes und Kollision.
"""
import math
import numpy as np


def _smoothstep(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _rect_dist(x, z, x0, x1, z0, z1):
    dx = np.maximum(np.maximum(x0 - x, x - x1), 0.0)
    dz = np.maximum(np.maximum(z0 - z, z - z1), 0.0)
    return np.hypot(dx, dz)


def _fmt(v):
    s = ("%.2f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


class Terrain:
    def __init__(self, size=1000.0):
        self.size = float(size)
        self.half = self.size / 2.0
        self.res = int(self.size) + 1
        c = np.linspace(-self.half, self.half, self.res)
        self.x, self.z = np.meshgrid(c, c)      # [zeile = z, spalte = x]
        shape = (self.res, self.res)
        self.h = np.zeros(shape)
        self.road = np.zeros(shape)
        self.field = np.zeros(shape)
        self.crater = np.zeros(shape)
        self.craters = []                        # (x, z, radius, tiefe)
        self.fine_rects = []                     # Bereiche mit 1-m-Kacheln (x0, x1, z0, z1), alt
        self.fine_tiles = {}                     # (i, j) -> (Höhen, Masken) im 0,5-m-Raster
        self.network = None

    def _value_noise(self, freq, seed):
        rng = np.random.default_rng(seed)
        n = int(self.size * freq) + 3
        lattice = rng.random((n, n))
        gx = (self.x + self.half) * freq
        gz = (self.z + self.half) * freq
        ix = np.floor(gx).astype(int); iz = np.floor(gz).astype(int)
        fx = gx - ix; fz = gz - iz
        ux = fx * fx * (3 - 2 * fx); uz = fz * fz * (3 - 2 * fz)
        a = lattice[iz, ix]; b = lattice[iz, ix + 1]
        c = lattice[iz + 1, ix]; d = lattice[iz + 1, ix + 1]
        return (a * (1 - ux) + b * ux) * (1 - uz) + (c * (1 - ux) + d * ux) * uz

    # ------------------------------------------------------------ Hügel
    def hills(self, flat_rects, ridges=(), amplitude=14.0, blend=25.0):
        x, z = self.x, self.z
        base = (self._value_noise(1 / 220.0, 11) - 0.45) * amplitude
        base += (self._value_noise(1 / 80.0, 12) - 0.5) * amplitude * 0.35
        base += (self._value_noise(1 / 30.0, 13) - 0.5) * 1.6
        base += (self._value_noise(1 / 12.0, 14) - 0.5) * 0.4
        for (rx, rz, rlen, rwidth, height, ang) in ridges:
            t = math.radians(ang)
            along = (x - rx) * math.cos(t) + (z - rz) * math.sin(t)
            across = -(x - rx) * math.sin(t) + (z - rz) * math.cos(t)
            base += height * np.exp(-(across / rwidth) ** 2) * (1 - _smoothstep(rlen * 0.35, rlen * 0.5, np.abs(along)))
        dist = np.full_like(x, 1e9)
        for r in flat_rects:
            dist = np.minimum(dist, _rect_dist(x, z, *r))
        keep = _smoothstep(0.0, blend, dist)
        edge = np.minimum(self.half - np.abs(x), self.half - np.abs(z))
        self.h = base * keep * _smoothstep(0.0, 40.0, edge)

    # ------------------------------------------------------------ Relief (Terrain-Builder)
    def set_relief(self, base, flat_distance, blend=25.0, edge_falloff=40.0):
        """Setzt die Höhen aus einem Relief.

        base: Rohhöhen im 1-m-Raster (Zeile = z, Spalte = x), z. B. aus dem Höhenbild.
        flat_distance: Abstand jedes Rasterpunkts zur nächsten ebenen Zone (Dorf, Straße, ...);
        innerhalb (Abstand 0) wird das Gelände auf 0 gezogen, über ``blend`` Meter weich überblendet.
        edge_falloff: zum Kartenrand hin auf 0 auslaufen lassen (Meter, 0 = aus).
        """
        if base.shape != self.h.shape:
            raise ValueError("Relief hat %s Punkte, erwartet %s" % (base.shape, self.h.shape))
        keep = _smoothstep(0.0, blend, flat_distance) if blend > 0 else (flat_distance > 0).astype(float)
        if edge_falloff > 0:
            edge = np.minimum(self.half - np.abs(self.x), self.half - np.abs(self.z))
            keep = keep * _smoothstep(0.0, edge_falloff, edge)
        self.h = base * keep

    def paint_mask(self, layer, mask, value=1.0):
        """Malt ``value`` in die Farbmaske ``layer`` ("road", "field", "crater") überall, wo ``mask`` wahr ist."""
        arr = getattr(self, layer)
        arr[mask] = np.maximum(arr[mask], value)

    # ------------------------------------------------------------ Masken
    def paint_rect(self, layer, x0, x1, z0, z1, value=1.0):
        m = (self.x >= x0) & (self.x <= x1) & (self.z >= z0) & (self.z <= z1)
        arr = getattr(self, layer)
        arr[m] = np.maximum(arr[m], value)

    # ------------------------------------------------------------ Krater
    def add_crater(self, cx, cz, radius, depth):
        i0 = max(int(cx - radius * 2 + self.half), 0); i1 = min(int(cx + radius * 2 + self.half) + 2, self.res)
        j0 = max(int(cz - radius * 2 + self.half), 0); j1 = min(int(cz + radius * 2 + self.half) + 2, self.res)
        xs = self.x[j0:j1, i0:i1]; zs = self.z[j0:j1, i0:i1]
        r = np.hypot(xs - cx, zs - cz) / radius
        bowl = np.where(r < 1.0, -depth * (1 - r * r), 0.0)
        rim = np.where((r >= 0.8) & (r < 1.5), 0.25 * depth * np.sin(np.clip((r - 0.8) / 0.7, 0, 1) * math.pi), 0.0)
        self.h[j0:j1, i0:i1] += bowl + np.minimum(rim, 0.3)
        np.maximum(self.crater[j0:j1, i0:i1], 1 - _smoothstep(0.9, 1.35, r), out=self.crater[j0:j1, i0:i1])
        self.craters.append((cx, cz, radius, depth))

    # ------------------------------------------------------------ Gräben
    def carve_trench(self, cx, cz, rot_deg):
        """Ein 10-m-Segment wie scenes/environment/trench.tscn (vorne = lokal -Z).
        cx, cz müssen ganzzahlig sein, damit Rasterpunkte auf Wand- und Rampenkanten liegen."""
        t = math.radians(rot_deg)
        c, s = math.cos(t), math.sin(t)
        i0 = max(int(cx - 9 + self.half), 0); i1 = min(int(cx + 9 + self.half) + 2, self.res)
        j0 = max(int(cz - 9 + self.half), 0); j1 = min(int(cz + 9 + self.half) + 2, self.res)
        sl = (slice(j0, j1), slice(i0, i1))
        dx, dz = self.x[sl] - cx, self.z[sl] - cz
        lx = c * dx - s * dz
        lz = s * dx + c * dz
        ax, az = np.abs(lx), np.abs(lz)
        fx = np.clip(1 - np.maximum(ax - 5.0, 0) / 1.4, 0, 1)
        fz = np.clip(1 - np.maximum(az - 0.8, 0) / 1.2, 0, 1)
        target = np.where(fx * fz > 0, -1.45 * fx * fz, np.inf)
        rz = np.clip(lz, 0.8, 4.0)
        margin = 0.3 * np.clip(4.0 - rz, 0, 1)
        ramp_y = -1.2 + (rz - 0.8) / 3.2 * 1.2 - margin
        rfx = np.clip(1 - np.maximum(ax - 0.8, 0) / 1.2, 0, 1)
        rfz = ((lz > 0.0) & (lz <= 4.0)).astype(float)
        ramp = np.where(rfx * rfz > 0, ramp_y * rfx * rfz, np.inf)
        self.h[sl] = np.minimum(self.h[sl], np.minimum(target, ramp))
        near = (ax < 7.0) & (az < 5.0)
        sub = self.road[sl]
        sub[near] = np.maximum(sub[near], 0.55)

    # ------------------------------------------------------------ Abfrage
    def sample(self, xs, zs):
        """Höhe ohne Gräben (1-m-Raster, bilinear), für numpy-Arrays."""
        gx = np.clip(xs + self.half, 0, self.res - 1.0001); gz = np.clip(zs + self.half, 0, self.res - 1.0001)
        i = np.floor(gx).astype(int); j = np.floor(gz).astype(int)
        fx = gx - i; fz = gz - j
        h = self.h
        a = h[j, i] * (1 - fx) + h[j, i + 1] * fx
        b = h[j + 1, i] * (1 - fx) + h[j + 1, i + 1] * fx
        return a * (1 - fz) + b * fz

    def height_at(self, x, z):
        """Höhe mit Gräben (feine Kacheln, sonst 1-m-Raster)."""
        if self.fine_tiles:
            from trenches import TILE, FINE
            key = (int(math.floor(x / TILE)), int(math.floor(z / TILE)))
            if key in self.fine_tiles:
                h = self.fine_tiles[key][0]
                gx = (x - key[0] * TILE) / FINE; gz = (z - key[1] * TILE) / FINE
                n = h.shape[0]
                i = min(max(int(gx), 0), n - 2); j = min(max(int(gz), 0), n - 2)
                fx = gx - i; fz = gz - j
                a = h[j, i] * (1 - fx) + h[j, i + 1] * fx
                b = h[j + 1, i] * (1 - fx) + h[j + 1, i + 1] * fx
                return float(a * (1 - fz) + b * fz)
        return float(self.sample(np.array([x]), np.array([z]))[0])

    # ------------------------------------------------------------ Gräben (fein)
    def dig_network(self, net):
        """Gräbt das Grabensystem in feine 0,5-m-Kacheln (siehe trenches.py)."""
        from trenches import TILE, FINE
        self.network = net
        keys = net.tiles()
        keyset = set(keys)
        n = int(TILE / FINE) + 1
        lin = np.linspace(0.0, TILE, n)
        masks = np.stack([self.road, self.field, self.crater], axis=-1)
        for (ti, tj) in keys:
            x0, z0 = ti * TILE, tj * TILE
            xs, zs = np.meshgrid(x0 + lin, z0 + lin)
            base = self.sample(xs, zs)
            # Ränder zu groben Nachbarn: linear zwischen den 2-m-Punkten, sonst entstehen Risse
            for side, nb in (("w", (ti - 1, tj)), ("e", (ti + 1, tj)), ("n", (ti, tj - 1)), ("s", (ti, tj + 1))):
                if nb in keyset:
                    continue
                if side in ("w", "e"):
                    col = 0 if side == "w" else n - 1
                    zz = zs[:, col]; xx = xs[:, col]
                    za = np.floor(zz / 2) * 2; zb = za + 2
                    ha = self.sample(xx, za); hb = self.sample(xx, zb)
                    base[:, col] = ha + (hb - ha) * (zz - za) / 2
                else:
                    row = 0 if side == "n" else n - 1
                    xx = xs[row, :]; zz = zs[row, :]
                    xa = np.floor(xx / 2) * 2; xb = xa + 2
                    ha = self.sample(xa, zz); hb = self.sample(xb, zz)
                    base[row, :] = ha + (hb - ha) * (xx - xa) / 2
            h, dug, wall, mound = net.carve(self.sample, xs, zs, base)
            # Masken bilinear aus dem 1-m-Raster, dann Graben darüber
            gx = np.clip(xs + self.half, 0, self.res - 1.0001); gz = np.clip(zs + self.half, 0, self.res - 1.0001)
            i = np.floor(gx).astype(int); j = np.floor(gz).astype(int)
            m = masks[j, i]
            road = np.maximum(m[..., 0], np.maximum(dug * 0.9, mound * 0.45))
            field = m[..., 1] * (1 - dug)
            crater = m[..., 2] * (1 - dug)
            self.fine_tiles[(ti, tj)] = (h, np.stack([road, field, crater, wall], axis=-1))

    def crater_at(self, x, z, margin=1.3):
        for (cx, cz, r, _d) in self.craters:
            if (x - cx) ** 2 + (z - cz) ** 2 < (r * margin) ** 2:
                return True
        return False

    # ------------------------------------------------------------ Speichern
    def _write(self, path, h, masks, size, origin, holes=()):
        res = h.shape[0]
        m = np.clip(np.round(masks * 15), 0, 15).astype(int) * 17
        with open(path, "w", encoding="utf-8") as fh:
            fh.write('[gd_resource type="Resource" script_class="TerrainData" format=3]\n\n')
            fh.write('[ext_resource type="Script" path="res://scripts/graphics/terrain_data.gd" id="1"]\n\n')
            fh.write('[resource]\nscript = ExtResource("1")\n')
            fh.write('size = %s\nresolution = %d\norigin = Vector2(%s, %s)\n' % (_fmt(size), res, _fmt(origin[0]), _fmt(origin[1])))
            if holes:
                fh.write('holes = Array[Rect2]([%s])\n' % ", ".join(
                    "Rect2(%s, %s, %s, %s)" % (_fmt(x0), _fmt(z0), _fmt(x1 - x0), _fmt(z1 - z0)) for (x0, x1, z0, z1) in holes))
            fh.write('heights = PackedFloat32Array(%s)\n' % ", ".join(_fmt(v) for v in h.ravel()))
            fh.write('masks = PackedByteArray(%s)\n' % ", ".join(str(v) for v in m.ravel()))

    def save(self, folder, name):
        """Speichert <name>.tres (2-m-Raster), <name>_fine<i>.tres (1-m-Kacheln, alt) und
        <name>_g<i>.tres (0,5-m-Grabenkacheln, 4 Masken). Liefert die Dateinamen."""
        masks = np.stack([self.road, self.field, self.crater], axis=-1)
        paths = []
        holes = list(self.fine_rects)
        if self.fine_tiles:
            from trenches import TILE
            holes += [(i * TILE, (i + 1) * TILE, j * TILE, (j + 1) * TILE) for (i, j) in sorted(self.fine_tiles)]
        self._write("%s/%s.tres" % (folder, name), self.h[::2, ::2], masks[::2, ::2], self.size, (0, 0), holes)
        paths.append("%s.tres" % name)
        if self.fine_tiles:
            from trenches import TILE
            for k, (i, j) in enumerate(sorted(self.fine_tiles)):
                h, m = self.fine_tiles[(i, j)]
                self._write("%s/%s_g%d.tres" % (folder, name, k), h, m, TILE, ((i + 0.5) * TILE, (j + 0.5) * TILE))
                paths.append("%s_g%d.tres" % (name, k))
        for k, (x0, x1, z0, z1) in enumerate(self.fine_rects):
            i0, i1 = int(x0 + self.half), int(x1 + self.half) + 1
            j0, j1 = int(z0 + self.half), int(z1 + self.half) + 1
            assert (i1 - i0) == (j1 - j0), "Feine Kacheln müssen quadratisch sein"
            self._write("%s/%s_fine%d.tres" % (folder, name, k), self.h[j0:j1, i0:i1], masks[j0:j1, i0:i1],
                        x1 - x0, ((x0 + x1) / 2, (z0 + z1) / 2))
            paths.append("%s_fine%d.tres" % (name, k))
        return paths
