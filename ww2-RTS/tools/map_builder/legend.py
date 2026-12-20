"""Zeichenlegende für Kartenskizzen und Vorlage zum Ausdrucken (Terrain-Builder).

:data:`LEGEND` ist die einzige Quelle für Farben und Symbole: Die Skizzenvorlage
(:func:`render_template`) und das Vorschaubild des Generators (``preview.py``)
benutzen dieselben Einträge, damit Skizze und Ergebnis gleich aussehen.

Aufruf: ``python3 tools/map_builder/legend.py <Ausgabe.png> [Kartengröße_m]``
"""
from __future__ import annotations

import os
import sys
from dataclasses import dataclass

from PIL import Image, ImageDraw, ImageFont


@dataclass(frozen=True)
class LegendEntry:
    """Ein Eintrag der Legende: Kennung, Beschriftung, Farbe (RGB), Symbolart, Erklärung."""
    key: str
    label: str
    color: tuple
    symbol: str          # area, dots, line, thin, rect, zigzag, wire, arc, number, circles, flag, arrow, cross, text
    hint: str


LEGEND = [
    LegendEntry("wald", "Wald", (34, 110, 40), "area", "Fläche grün ausmalen oder schraffieren"),
    LegendEntry("baum", "Baumreihe / Einzelbaum", (60, 160, 60), "dots", "grüne Punkte, als Reihe oder einzeln"),
    LegendEntry("feld", "Feld / Acker", (235, 205, 60), "area", "gelbe Fläche (keine Bäume)"),
    LegendEntry("strasse", "Straße", (130, 80, 40), "line", "dicke braune Linie (6 m), dünn = Feldweg (3 m)"),
    LegendEntry("haus", "Haus", (0, 0, 0), "rect", "schwarzes Rechteck (6 × 8 m), lange Seite = Firstrichtung"),
    LegendEntry("dorf", "Dorf (Häuser verteile ich)", (150, 150, 150), "area", "graue Fläche mit Zahl = Anzahl Häuser"),
    LegendEntry("zaun", "Zaun / Hecke", (0, 0, 0), "thin", "dünne schwarze Linie"),
    LegendEntry("sandsack", "Sandsackstellung", (170, 120, 60), "arc", "brauner Bogen, Wölbung zeigt zum Feind"),
    LegendEntry("graben", "Schützengraben", (210, 30, 30), "zigzag", "rote Linie; ich baue Zinnen, Rampen, Zubehör"),
    LegendEntry("graben2", "Verbindungsgraben", (210, 30, 30), "thin", "dünne rote Linie nach hinten"),
    LegendEntry("mg", "MG-Nest", (210, 30, 30), "text", "\"MG\" an den Graben schreiben"),
    LegendEntry("draht", "Stacheldraht", (210, 30, 30), "wire", "rote Linie mit x x x"),
    LegendEntry("huegel", "Hügel / Höhenzug", (240, 140, 30), "number", "orange umranden, Zahl = Höhe in m (z. B. +8)"),
    LegendEntry("senke", "Senke / Mulde", (90, 170, 230), "number", "hellblau umranden, Zahl = Tiefe (z. B. -4)"),
    LegendEntry("krater", "Kraterfeld", (100, 100, 100), "circles", "kleine graue Kreise; viele = dichtes Feld"),
    LegendEntry("flagge", "Flagge (Eroberungspunkt)", (210, 30, 30), "flag", "Kreis mit F"),
    LegendEntry("spieler", "Start Spieler", (30, 70, 220), "arrow", "blauer Pfeil Richtung Feind, S daneben"),
    LegendEntry("gegner", "Start Gegner (KI)", (130, 50, 170), "arrow", "lila Pfeil Richtung Feind, G daneben"),
    LegendEntry("rueckzug", "Sammelpunkt KI", (130, 50, 170), "cross", "lila Kreuz mit R"),
    LegendEntry("wasser", "Bach / Teich (folgt später)", (40, 90, 200), "area", "blau; bis dahin wird es eine Senke"),
]

COLORS = {e.key: e.color for e in LEGEND}

_FONT_DIRS = ["/usr/share/fonts/truetype/dejavu", "C:/Windows/Fonts"]


def font(size: int, bold: bool = False):
    """Schrift mit Umlauten (DejaVu), sonst die eingebaute Schrift."""
    names = ["DejaVuSans-Bold.ttf", "arialbd.ttf"] if bold else ["DejaVuSans.ttf", "arial.ttf"]
    for d in _FONT_DIRS:
        for n in names:
            p = os.path.join(d, n)
            if os.path.exists(p):
                return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def draw_symbol(d: ImageDraw.ImageDraw, e: LegendEntry, x: int, y: int, w: int, h: int):
    """Zeichnet das Symbol eines Eintrags in das Kästchen (x, y, w, h)."""
    c = e.color
    cx, cy = x + w // 2, y + h // 2
    if e.symbol == "area":
        d.rectangle([x, y, x + w, y + h], fill=c + (255,) if len(c) == 3 else c, outline=(0, 0, 0))
        if e.key == "dorf":
            d.text((cx, cy), "6", fill=(0, 0, 0), font=font(h // 2, True), anchor="mm")
    elif e.symbol == "dots":
        for k in range(5):
            px = x + 6 + k * (w - 12) // 4
            d.ellipse([px - 5, cy - 5, px + 5, cy + 5], fill=c)
    elif e.symbol == "line":
        d.line([x, cy - 6, x + w, cy - 6], fill=c, width=10)
        d.line([x, cy + 10, x + w, cy + 10], fill=c, width=4)
    elif e.symbol == "thin":
        d.line([x, cy, x + w, cy], fill=c, width=3)
    elif e.symbol == "rect":
        d.rectangle([cx - 10, y + 2, cx + 10, y + h - 2], fill=c)
    elif e.symbol == "zigzag":
        pts = [(x, cy), (x + w * 0.2, cy), (x + w * 0.3, cy + 10), (x + w * 0.5, cy + 10), (x + w * 0.6, cy), (x + w, cy)]
        d.line(pts, fill=c, width=5)
    elif e.symbol == "wire":
        d.line([x, cy, x + w, cy], fill=c, width=2)
        for k in range(4):
            px = x + 10 + k * (w - 20) // 3
            d.line([px - 6, cy - 6, px + 6, cy + 6], fill=c, width=3)
            d.line([px - 6, cy + 6, px + 6, cy - 6], fill=c, width=3)
    elif e.symbol == "arc":
        d.arc([cx - 22, cy - 14, cx + 22, cy + 22], 200, 340, fill=c, width=6)
        d.text((cx, y + h), "Feind ↑", fill=(80, 80, 80), font=font(12), anchor="md")
    elif e.symbol == "number":
        d.ellipse([x + 4, y + 2, x + w - 4, y + h - 2], outline=c, width=5)
        d.text((cx, cy), "+8" if e.key == "huegel" else "-4", fill=c, font=font(h // 2, True), anchor="mm")
    elif e.symbol == "circles":
        for (px, py, r) in ((x + 12, cy - 6, 6), (x + 34, cy + 8, 9), (x + 58, cy - 4, 5), (x + 76, cy + 6, 7)):
            if px + r < x + w:
                d.ellipse([px - r, py - r, px + r, py + r], outline=c, width=3)
    elif e.symbol == "flag":
        d.ellipse([cx - 18, cy - 18, cx + 18, cy + 18], outline=c, width=5)
        d.text((cx, cy), "F", fill=c, font=font(22, True), anchor="mm")
    elif e.symbol == "arrow":
        d.line([cx, y + h, cx, y + 8], fill=c, width=7)
        d.polygon([(cx - 13, y + 16), (cx + 13, y + 16), (cx, y)], fill=c)
        d.text((cx + 24, cy + 6), "S" if e.key == "spieler" else "G", fill=c, font=font(22, True), anchor="mm")
    elif e.symbol == "cross":
        d.line([cx - 14, cy - 14, cx + 14, cy + 14], fill=c, width=6)
        d.line([cx - 14, cy + 14, cx + 14, cy - 14], fill=c, width=6)
        d.text((cx + 28, cy), "R", fill=c, font=font(22, True), anchor="mm")
    elif e.symbol == "text":
        d.text((cx, cy), "MG", fill=c, font=font(24, True), anchor="mm")


def column_label(i: int) -> str:
    """A, B, …, Z, AA, … für die Spalten des Rasters."""
    s = ""
    i += 1
    while i:
        i, r = divmod(i - 1, 26)
        s = chr(65 + r) + s
    return s


def draw_grid(d, ox, oy, px, cells, cell_m, fnt):
    """Raster mit Spaltenbuchstaben (oben) und Zeilennummern (links)."""
    for k in range(cells + 1):
        wdt = 3 if k in (0, cells) or k * 2 == cells else 1
        d.line([ox + k * px, oy, ox + k * px, oy + cells * px], fill=(120, 120, 120), width=wdt)
        d.line([ox, oy + k * px, ox + cells * px, oy + k * px], fill=(120, 120, 120), width=wdt)
    for k in range(cells):
        d.text((ox + k * px + px / 2, oy - 6), column_label(k), fill=(60, 60, 60), font=fnt, anchor="md")
        d.text((ox - 8, oy + k * px + px / 2), str(k + 1), fill=(60, 60, 60), font=fnt, anchor="rm")


def render_template(path: str, size_m: int = 1000, cell_m: int = 100):
    """Skizzenvorlage (A4 quer, 150 dpi): Raster links, Legende rechts."""
    W, H = 1754, 1290
    img = Image.new("RGB", (W, H), "white")
    d = ImageDraw.Draw(img)
    cells = size_m // cell_m
    px = 1000 // cells
    ox, oy = 90, 170
    d.text((40, 30), "WW2-RTS · Kartenskizze", fill=(0, 0, 0), font=font(40, True))
    d.text((40, 82), "Name der Karte: ____________________   Größe: %d × %d m   1 Kästchen = %d m   Norden ist oben"
           % (size_m, size_m, cell_m), fill=(40, 40, 40), font=font(22))
    draw_grid(d, ox, oy, px, cells, cell_m, font(22, True))
    # Nordpfeil und Maßstab
    nx, ny = ox + cells * px + 40, oy + 10
    d.polygon([(nx, ny), (nx - 14, ny + 40), (nx + 14, ny + 40)], fill=(0, 0, 0))
    d.text((nx, ny + 62), "N", fill=(0, 0, 0), font=font(26, True), anchor="mm")
    sy = oy + cells * px + 30
    d.rectangle([ox, sy, ox + px, sy + 12], fill=(0, 0, 0))
    d.rectangle([ox + px, sy, ox + 2 * px, sy + 12], outline=(0, 0, 0), width=2)
    d.text((ox, sy + 20), "0", fill=(0, 0, 0), font=font(18))
    d.text((ox + px, sy + 20), "%d m" % cell_m, fill=(0, 0, 0), font=font(18), anchor="ma")
    d.text((ox + 2 * px, sy + 20), "%d m" % (2 * cell_m), fill=(0, 0, 0), font=font(18), anchor="ma")
    d.text((ox + 3 * px, sy - 2), "Spieler üblicherweise unten (Süden), Gegner oben (Norden).",
           fill=(60, 60, 60), font=font(18))
    # Legende
    lx, ly = 1240, 170
    d.text((lx, ly - 50), "Legende", fill=(0, 0, 0), font=font(30, True))
    row = 50
    for i, e in enumerate(LEGEND):
        y = ly + i * row
        draw_symbol(d, e, lx, y + 4, 90, row - 14)
        d.text((lx + 105, y + 2), e.label, fill=(0, 0, 0), font=font(19, True))
        d.text((lx + 105, y + 24), e.hint, fill=(70, 70, 70), font=font(14))
    d.text((lx, ly + len(LEGEND) * row + 6), "Beschriftungen sind immer erlaubt und gehen vor:\n"
           "z. B. „Kirche“, „steiler Hang“, „Brücke“, „hier 2. Linie“.\n"
           "Papier und Buntstift reichen, Foto genügt.", fill=(40, 40, 40), font=font(16))
    img.save(path)
    return path


if __name__ == "__main__":
    render_template(sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 1000)
