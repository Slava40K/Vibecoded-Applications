"""Vorschaubild einer Karte im Stil der Zeichenlegende (Terrain-Builder).

So lässt sich eine erzeugte Karte direkt mit der Skizze vergleichen, ohne
Godot zu starten: Schummerung und Höhenlinien (alle 2 m), Felder, Wälder,
Straßen, Häuser, Zäune, Gräben, Krater, Marker und das 100-m-Raster mit
denselben Spalten- und Zeilennamen wie auf der Skizzenvorlage.
"""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw

from exporters import MapExporter
from legend import COLORS, LEGEND, draw_grid, draw_symbol, font
from model import MapModel
from spec import MapSpec


class PreviewExporter(MapExporter):
    """Schreibt ``vorschau.png`` neben die Kartenbeschreibung."""

    def __init__(self, path: str, px_per_m: float = 1.2, cell_m: int = 100):
        self.path, self.k, self.cell_m = path, px_per_m, cell_m

    def export(self, spec: MapSpec, model: MapModel):
        k = self.k
        half = model.size / 2
        n = int(model.size * k)
        margin, legend_w = 60, 330
        img = Image.new("RGB", (n + 2 * margin + legend_w, n + 2 * margin + 20), "white")
        img.paste(self._ground(model, n), (margin, margin))
        d = ImageDraw.Draw(img, "RGBA")
        P = lambda x, z: (margin + (x + half) * k, margin + (z + half) * k)

        for _name, area in model.forests:
            self._area(d, area, P, COLORS["wald"] + (70,))
        for road in model.roads:
            d.line([P(*p) for p in road.line.pts], fill=COLORS["strasse"] + (255,), width=max(2, int(road.width * k)), joint="curve")
        for (cx, cz, r, _d) in model.terrain.craters:
            x, z = P(cx, cz)
            d.ellipse([x - r * k, z - r * k, x + r * k, z + r * k], outline=COLORS["krater"] + (255,), width=1)
        for t in model.trees:
            x, z = P(t.x, t.z)
            d.ellipse([x - 1.6, z - 1.6, x + 1.6, z + 1.6], fill=COLORS["wald"] + (255,))
        for f in model.fences:
            a = math.radians(f.rot)
            dx, dz = math.cos(a) * 1.5, -math.sin(a) * 1.5
            d.line([P(f.x - dx, f.z - dz), P(f.x + dx, f.z + dz)], fill=(0, 0, 0, 255), width=1)
        for h in model.houses:
            self._box(d, P, h.x, h.z, h.rot, 3.0, 4.0, COLORS["haus"] + (255,))
        for b in model.sandbags:
            self._box(d, P, b.x, b.z, b.rot, 1.6, 0.5, COLORS["sandsack"] + (255,))
        self._trenches(d, model, P)
        self._markers(d, model, P)
        draw_grid(d, margin, margin, self.cell_m * k, int(model.size // self.cell_m), self.cell_m, font(14, True))
        d.text((margin, n + margin + 18), "%s · %d × %d m · 1 Kästchen = %d m · Norden oben"
               % (spec.name, model.size, model.size, self.cell_m), fill=(0, 0, 0), font=font(16, True))
        self._legend(d, n + 2 * margin, margin)
        img.save(self.path)
        return [self.path]

    # ------------------------------------------------------------ Teile
    def _ground(self, model, n):
        h = model.terrain.h
        step = max(1, int(round(1 / self.k)))
        hz, hx = np.gradient(h)
        shade = np.clip(0.78 + (hx * -0.7 + hz * -0.7) * 0.35, 0.45, 1.0)
        base = np.stack([np.full_like(h, 226.0), np.full_like(h, 224.0), np.full_like(h, 206.0)], axis=-1)
        hill = np.clip(h / 10.0, 0, 1)[..., None]
        dip = np.clip(-h / 5.0, 0, 1)[..., None]
        base = base * (1 - 0.35 * hill) + np.array(COLORS["huegel"]) * 0.35 * hill
        base = base * (1 - 0.4 * dip) + np.array(COLORS["senke"]) * 0.4 * dip
        field = np.clip(model.terrain.field, 0, 1)[..., None]
        base = base * (1 - 0.55 * field) + np.array(COLORS["feld"]) * 0.55 * field
        rgb = base * shade[..., None]
        contour = (np.floor(h / 2.0) != np.floor(np.roll(h, 1, axis=0) / 2.0)) | (np.floor(h / 2.0) != np.floor(np.roll(h, 1, axis=1) / 2.0))
        rgb[contour] = rgb[contour] * 0.6 + np.array(COLORS["huegel"]) * 0.4
        img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)[::step, ::step])
        return img.resize((n, n), Image.BILINEAR)

    @staticmethod
    def _area(d, area, P, fill):
        if hasattr(area, "pts"):
            d.polygon([P(*p) for p in area.pts], fill=fill, outline=fill[:3] + (200,))
        else:
            x0, x1, z0, z1 = area.bounds()
            d.rectangle([P(x0, z0), P(x1, z1)], fill=fill, outline=fill[:3] + (200,))

    @staticmethod
    def _box(d, P, x, z, rot, hw, hd, fill):
        a = math.radians(rot)
        c, s = math.cos(a), math.sin(a)
        pts = []
        for lx, lz in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)):
            pts.append(P(x + c * lx + s * lz, z - s * lx + c * lz))
        d.polygon(pts, fill=fill)

    def _trenches(self, d, model, P):
        net = model.network
        if net is None:
            return
        red = COLORS["graben"] + (255,)
        for s in net.segs:
            w = max(1, int(s.hw * 2 * self.k)) if s.kind != "comm" else 1
            d.line([P(*s.a), P(*s.b)], fill=red, width=w + 1)
        for p in net.pits:
            x, z = P(*p.c)
            r = p.r * self.k
            d.ellipse([x - r, z - r, x + r, z + r], fill=red)
        for belt in net.wire:
            for (x, z) in belt[::2]:
                px, pz = P(x, z)
                d.line([px - 1.5, pz - 1.5, px + 1.5, pz + 1.5], fill=red)
                d.line([px - 1.5, pz + 1.5, px + 1.5, pz - 1.5], fill=red)

    def _markers(self, d, model, P):
        f = font(15, True)
        for name, m in model.markers.items():
            x, z = P(m.x, m.z)
            if name.startswith("Flag"):
                c = COLORS["flagge"]
                d.ellipse([x - 13, z - 13, x + 13, z + 13], outline=c, width=3)
                d.text((x, z), "F" + name[4:], fill=c, font=font(13, True), anchor="mm")
                continue
            if name.startswith("EnemyPosition"):
                c = COLORS["rueckzug"]
                d.line([x - 7, z - 7, x + 7, z + 7], fill=c, width=3)
                d.line([x - 7, z + 7, x + 7, z - 7], fill=c, width=3)
                d.text((x + 10, z), "R", fill=c, font=f, anchor="lm")
                continue
            c = COLORS["spieler"] if name.startswith("Player") else COLORS["gegner"]
            a = math.radians(m.rot)
            fx, fz = -math.sin(a), -math.cos(a)           # lokale −Z in Weltrichtung
            tip = (x + fx * 16, z + fz * 16)
            d.line([x - fx * 6, z - fz * 6, tip[0], tip[1]], fill=c, width=4)
            d.polygon([tip, (tip[0] - fx * 7 + fz * 6, tip[1] - fz * 7 - fx * 6),
                       (tip[0] - fx * 7 - fz * 6, tip[1] - fz * 7 + fx * 6)], fill=c)
            d.text((x + 9, z + 6), "S" if name.startswith("Player") else "G", fill=c, font=f, anchor="lm")

    @staticmethod
    def _legend(d, x, y):
        d.text((x, y - 6), "Legende", fill=(0, 0, 0), font=font(20, True), anchor="ls")
        for i, e in enumerate(LEGEND):
            yy = y + i * 34
            draw_symbol(d, e, x, yy + 2, 60, 26)
            d.text((x + 70, yy + 8), e.label, fill=(0, 0, 0), font=font(13, True))
