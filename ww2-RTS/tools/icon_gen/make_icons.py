"""Trupp- und Panzer-Icons (Graphics-Modelling): weiß auf transparent, 80x56 (2x HUD-Größe 40x28).
Rechteck = eigene Einheit, Raute = Feind, Zeichen angelehnt an militärische Kartensymbole.
Panzer tragen das Zeichen der Panzertruppe (Kettenoval) und darin ihre Typbezeichnung.
Aufruf: python3 make_icons.py <Zielordner> [Übersichtsbild]"""
import sys, os
from PIL import Image, ImageDraw, ImageFont
W, H = 80, 56
WHITE = (255, 255, 255, 255)
FILL = (255, 255, 255, 60)
LW = 3
KINDS = ["rifle", "assault", "mg", "at", "sniper", "pioneer", "elite", "recon", "medic"]
# Panzer: Kennung aus TankTypes -> Beschriftung im Kettenoval.
TANKS = {"panzer3": "III", "panzer4": "IV", "t34": "T-34"}

def frame(d, hostile):
    if hostile:
        c = (W / 2, H / 2)
        pts = [(c[0], 2), (W - 3, c[1]), (c[0], H - 3), (2, c[1])]
        d.polygon(pts, fill=FILL)
        d.line(pts + [pts[0]], fill=WHITE, width=LW, joint="curve")
        return (W * 0.34, H * 0.27, W * 0.66, H * 0.73)
    d.rectangle((3, 3, W - 4, H - 4), fill=FILL, outline=WHITE, width=LW)
    return (4, 4, W - 5, H - 5)

def cross(d, r, single):
    x0, y0, x1, y1 = r
    d.line((x0, y1, x1, y0), fill=WHITE, width=LW)
    if not single:
        d.line((x0, y0, x1, y1), fill=WHITE, width=LW)

def symbol(d, kind, r, hostile, col, extra):
    """Zeichnet das Zusatzzeichen; erst mit Hintergrundfarbe und breiter (Lichthof), dann weiß."""
    x0, y0, x1, y1 = r
    cx, cy = W / 2, H / 2
    s = 0.75 if hostile else 1.0
    lw = LW + extra
    if kind == "assault":
        ax, ay = (W - 11, 11) if not hostile else (cx + 15, cy)
        d.polygon([(ax - 9 * s - extra, ay - 6 * s - extra), (ax + extra, ay), (ax - 9 * s - extra, ay + 6 * s + extra)], fill=col)
        d.line((ax - 20 * s, ay, ax - 4 * s, ay), fill=col, width=lw)
    elif kind == "mg":
        top, bot = cy - 13 * s, cy + 13 * s
        d.line((cx, bot, cx, top + 4), fill=col, width=lw + 1)
        d.polygon([(cx - 6 * s - extra, top + 7 * s + extra / 2), (cx, top - 2 - extra), (cx + 6 * s + extra, top + 7 * s + extra / 2)], fill=col)
        for yy in (bot - 2 * s, bot - 8 * s):
            d.line((cx - 7 * s - extra / 2, yy, cx + 7 * s + extra / 2, yy), fill=col, width=lw)
    elif kind == "at":
        by = (y1 - 6) if not hostile else cy + 13
        d.line((cx - 14 * s, by, cx, by - 13 * s, cx + 14 * s, by), fill=col, width=lw + 1, joint="curve")
    elif kind == "sniper":
        rr = 8 * s
        d.ellipse((cx - rr - extra / 2, cy - rr - extra / 2, cx + rr + extra / 2, cy + rr + extra / 2), outline=col, width=lw)
        d.ellipse((cx - 2 - extra / 2, cy - 2 - extra / 2, cx + 2 + extra / 2, cy + 2 + extra / 2), fill=col)
    elif kind == "pioneer":
        by = (y1 - 3) if not hostile else cy + 12
        ww, hh = 14 * s, 8 * s
        d.line((cx - ww - extra / 2, by - hh, cx + ww + extra / 2, by - hh), fill=col, width=lw)
        for x in (cx - ww, cx, cx + ww):
            d.line((x, by - hh, x, by + extra / 2), fill=col, width=lw)
    elif kind == "elite":
        by = (y1 - 3) if not hostile else cy + 13
        ww = 14 * s
        for a, b in ((cx - ww, cx), (cx, cx + ww)):
            d.arc((a - extra / 2, by - ww - extra / 2, b + extra / 2, by + ww * 0.1 + extra / 2), 180, 360, fill=col, width=lw)

def icon(kind, hostile):
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    r = frame(d, hostile)
    if kind == "medic":
        # Sanitätstruppe: gerades Kreuz über das ganze Feld statt der Infanterie-Diagonalen
        d.line((W / 2, r[1], W / 2, r[3]), fill=WHITE, width=LW + 2)
        d.line((r[0], H / 2, r[2], H / 2), fill=WHITE, width=LW + 2)
        return im
    cross(d, r, kind == "recon")
    symbol(d, kind, r, hostile, FILL, 4)
    symbol(d, kind, r, hostile, WHITE, 0)
    return im

def tank_icon(label, hostile):
    """Panzer: Rahmen wie bei den Trupps, darin das Kettenoval der Panzertruppe
    und die Typbezeichnung (leer = allgemeines Panzerzeichen)."""
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    frame(d, hostile)
    if hostile:
        box = (W * 0.24, H * 0.32, W * 0.76, H * 0.68)
    else:
        box = (12, 12, W - 13, H - 13)
    d.rounded_rectangle(box, radius=(box[3] - box[1]) / 2, outline=WHITE, width=LW)
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    h = (box[3] - box[1]) * (0.55 if hostile else 0.5)
    lw = 2 if hostile else LW
    if label in ("III", "IV"):
        # Römische Ziffern als Striche: in HUD-Größe schärfer als Schrift.
        gap = 5 if hostile else 7
        top, bot = cy - h / 2, cy + h / 2
        if label == "III":
            for x in (cx - gap, cx, cx + gap):
                d.line((x, top, x, bot), fill=WHITE, width=lw)
        else:
            x = cx - gap * 0.9
            d.line((x, top, x, bot), fill=WHITE, width=lw)
            v = gap * 0.7
            d.line((cx + v * 0.4 - v, top, cx + v * 0.4, bot, cx + v * 0.4 + v, top), fill=WHITE, width=lw, joint="curve")
    elif label:
        font = ImageFont.load_default(size=12 if hostile else 17)
        d.text((cx, cy + 1), label, fill=WHITE, font=font, anchor="mm", stroke_width=1, stroke_fill=WHITE)
    return im

out = sys.argv[1]
for kind in KINDS:
    for hostile in (False, True):
        icon(kind, hostile).save(os.path.join(out, "squad_%s_%s.png" % (kind, "hostile" if hostile else "friendly")))
icon("rifle", False).save(os.path.join(out, "squad_friendly.png"))
icon("rifle", True).save(os.path.join(out, "squad_hostile.png"))
for kind, label in TANKS.items():
    for hostile in (False, True):
        tank_icon(label, hostile).save(os.path.join(out, "tank_%s_%s.png" % (kind, "hostile" if hostile else "friendly")))
tank_icon("", False).save(os.path.join(out, "tank_friendly.png"))
tank_icon("", True).save(os.path.join(out, "tank_hostile.png"))
if len(sys.argv) > 2:
    sheet = Image.new("RGBA", (W * 8 + 90, H * 4 + 50), (60, 66, 52, 255))
    cells = [(i, j, icon(kind, hostile)) for i, kind in enumerate(KINDS) for j, hostile in enumerate((False, True))]
    cells += [(i, 2 + j, tank_icon(label, hostile)) for i, label in enumerate(list(TANKS.values()) + [""])
              for j, hostile in enumerate((False, True))]
    for i, j, im in cells:
        hostile = j % 2 == 1
        tint = Image.new("RGBA", im.size, (120, 170, 255, 255) if not hostile else (255, 110, 100, 255))
        tint.putalpha(im.getchannel("A"))
        sheet.alpha_composite(tint, (10 + i * (W + 10), 10 + j * (H + 10)))
    sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save(sys.argv[2])
