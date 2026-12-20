"""Trupp-Icons (Graphics-Modelling): weiß auf transparent, 80x56 (2x HUD-Größe 40x28).
Rechteck = eigener Trupp, Raute = Feind, Zeichen angelehnt an militärische Kartensymbole.
Aufruf: python3 make_icons.py <Zielordner> [Übersichtsbild]"""
import sys, os
from PIL import Image, ImageDraw
W, H = 80, 56
WHITE = (255, 255, 255, 255)
FILL = (255, 255, 255, 60)
LW = 3
KINDS = ["rifle", "assault", "mg", "at", "sniper", "pioneer", "elite", "recon"]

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
    cross(d, r, kind == "recon")
    symbol(d, kind, r, hostile, FILL, 4)
    symbol(d, kind, r, hostile, WHITE, 0)
    return im

out = sys.argv[1]
for kind in KINDS:
    for hostile in (False, True):
        icon(kind, hostile).save(os.path.join(out, "squad_%s_%s.png" % (kind, "hostile" if hostile else "friendly")))
icon("rifle", False).save(os.path.join(out, "squad_friendly.png"))
icon("rifle", True).save(os.path.join(out, "squad_hostile.png"))
if len(sys.argv) > 2:
    sheet = Image.new("RGBA", (W * 8 + 90, H * 2 + 30), (60, 66, 52, 255))
    for i, kind in enumerate(KINDS):
        for j, hostile in enumerate((False, True)):
            im = icon(kind, hostile)
            tint = Image.new("RGBA", im.size, (120, 170, 255, 255) if not hostile else (255, 110, 100, 255))
            tint.putalpha(im.getchannel("A"))
            sheet.alpha_composite(tint, (10 + i * (W + 10), 10 + j * (H + 10)))
    sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save(sys.argv[2])
