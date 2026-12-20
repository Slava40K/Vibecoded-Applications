"""Grabensystem: Verlauf, Eingraben ins Gelände, Ausbau.

Entworfen von Graphics-Modelling, seit 20.12.2026 beim Terrain-Builder (tools/map_builder).
Das Format der Ausbau-Daten (TrenchProps: Typ → PackedFloat32Array, 12 Zahlen je Exemplar)
ist mit Graphics vereinbart (scripts/graphics/trench_props.gd) und nur nach Absprache zu ändern.

Ein Graben ist eine Folge von Punkten (x, z, Tiefe). Daraus entstehen
Segmente, die im feinen 0,5-m-Raster ins Gelände gegraben werden (Sohle 1,2 m
tief, steile Wände, vorne Brustwehr, hinten Rückenwehr). Der Ausbau (Laufroste,
Verschalung, Sandsäcke, Stacheldraht, Unterstände) entsteht als Liste von
Transformationen für MultiMesh (scripts/graphics/trench_props.gd).

Historisches Vorbild: Feuerlinie in Zinnenform (Feuerbuchten mit Querwällen
dazwischen, gegen Splitter und Flankenfeuer), MG-Nester in vorgeschobenen
Sappen, Ausfallsappen, zweite Linie dahinter, Verbindungsgräben im Zickzack
nach hinten, Stacheldrahtgürtel vor der Front.
"""
import math
import numpy as np

TILE = 20.0          # Kantenlänge der feinen Kacheln (Meter), Vielfaches von 2
FINE = 0.5           # Rasterabstand fein
WALL = 0.45          # waagerechte Breite der Grabenwand
REACH = 6.0          # bis hierhin verändert ein Graben das Gelände (Wand, Brustwehr)
DEPTH = 1.2


def _smooth01(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


class Seg:
    def __init__(self, a, b, da, db, hw, kind, front):
        self.a = np.array(a, float); self.b = np.array(b, float)
        self.da, self.db, self.hw, self.kind = da, db, hw, kind
        self.front = None if front is None else np.array(front, float)
        lo = np.minimum(self.a, self.b) - REACH; hi = np.maximum(self.a, self.b) + REACH
        self.bbox = (lo[0], hi[0], lo[1], hi[1])

    @property
    def length(self):
        return float(np.linalg.norm(self.b - self.a))

    @property
    def dir(self):
        d = self.b - self.a
        n = np.linalg.norm(d)
        return d / n if n > 1e-9 else np.array([1.0, 0.0])


class Pit:
    def __init__(self, c, r, depth, front):
        self.c = np.array(c, float); self.r = r; self.depth = depth
        self.front = np.array(front, float); self.hw = r; self.kind = "pit"
        self.bbox = (c[0] - r - REACH, c[0] + r + REACH, c[1] - r - REACH, c[1] + r + REACH)


class Network:
    def __init__(self):
        self.segs = []
        self.pits = []
        self.bays = []        # (Mitte x, z, Richtung zum Feind, Segment) für Deckungspunkte
        self.dugouts = []     # (x, z, Blickrichtung in den Graben)
        self.wire = []        # Linien (Punktliste) für Stacheldraht
        self.knife_rests = [] # (x, z, Winkel)

    # ------------------------------------------------------------ Bausteine
    def line(self, pts, hw, kind, front=None):
        """pts: [(x, z, Tiefe), ...]"""
        for p, q in zip(pts[:-1], pts[1:]):
            if math.hypot(q[0] - p[0], q[1] - p[1]) < 1e-6:
                continue
            self.segs.append(Seg((p[0], p[1]), (q[0], q[1]), p[2], q[2], hw, kind, front))

    @staticmethod
    def ramp_out(pts, length=7.0):
        """Hängt am Ende eine Rampe an, die in Laufrichtung auf Bodenhöhe führt."""
        (x0, z0, _), (x1, z1, _) = pts[-2], pts[-1]
        d = math.hypot(x1 - x0, z1 - z0)
        ux, uz = (x1 - x0) / d, (z1 - z0) / d
        return pts + [(x1 + ux * length, z1 + uz * length, 0.0)]

    @staticmethod
    def crenellated(x0, x1, zf, back, bay=10.0, trav=5.0, setback=5.0, diag=2.0):
        """Zinnenform von x0 nach x1: Bucht vorne (zf), dahinter um den Querwall herum.
        back = +1, wenn 'hinten' +z ist. Liefert Punkte und Buchten (xa, xb)."""
        pts = [(x0, zf)]
        bays = []
        setbacks = []
        x = x0
        zb = zf + back * setback
        while x + bay <= x1 + 0.01:
            bays.append((x, x + bay))
            x += bay
            pts.append((x, zf))
            if x + diag * 2 + trav + 3 > x1:
                break
            pts += [(x + diag, zb), (x + diag + trav, zb), (x + 2 * diag + trav, zf)]
            setbacks.append((x + diag + trav / 2, zb))
            x += 2 * diag + trav
        return pts, bays, setbacks

    @staticmethod
    def zigzag(p0, p1, seg=10.0, amp=3.0):
        d = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
        ux, uz = (p1[0] - p0[0]) / d, (p1[1] - p0[1]) / d
        nx, nz = -uz, ux
        n = max(int(round(d / seg)), 1)
        pts = [p0]
        for k in range(1, n):
            s = amp * (1 if k % 2 else -1)
            pts.append((p0[0] + ux * d * k / n + nx * s, p0[1] + uz * d * k / n + nz * s))
        pts.append(p1)
        return pts

    # ------------------------------------------------------------ Eine Stellung
    def position(self, back, fire_sections, mg_bays, sally_bays, comm_x, support, wire_off=(24.0, 38.0)):
        """Baut die Stellung einer Seite. back: +1 = hinten ist +z (Süden).
        fire_sections: [(x0, x1, z_front)] von West nach Ost.
        support: (x0, x1, z). comm_x: x der Verbindungsgräben."""
        front = (0.0, -float(back))
        fire_pts = []
        all_bays = []
        all_setbacks = []
        for (x0, x1, zf) in fire_sections:
            pts, bays, setbacks = self.crenellated(x0, x1, zf, back)
            fire_pts += pts
            all_bays += [(xa, xb, zf) for (xa, xb) in bays]
            all_setbacks += setbacks
        # Rampen an beiden Enden, seitlich hinaus
        p3 = [(x, z, DEPTH) for (x, z) in fire_pts]
        p3 = list(reversed(self.ramp_out(list(reversed(self.ramp_out(p3))))))
        self.line(p3, 1.1, "fire", front)
        for i, (xa, xb, zf) in enumerate(all_bays):
            self.bays.append(((xa + xb) / 2, zf, front, xa, xb))
        # MG-Nester in Sappen 6 m vor der Bucht
        for i in mg_bays:
            xa, xb, zf = all_bays[i]
            bx = (xa + xb) / 2
            tip = zf - back * 6.0
            self.line([(bx, zf, DEPTH), (bx, tip, DEPTH)], 0.9, "sap", front)
            self.pits.append(Pit((bx, tip - back * 1.2), 2.3, DEPTH, front))
        # Ausfallsappen: kurz nach vorn, dann Rampe ins Vorfeld
        for i in sally_bays:
            xa, xb, zf = all_bays[i]
            bx = xa + 3.0
            self.line([(bx, zf, DEPTH), (bx, zf - back * 4.0, DEPTH), (bx, zf - back * 11.0, 0.0)], 1.0, "sap", front)
        # Ausgänge nach hinten (hinter jedem dritten Querwall), damit das Gelände zwischen
        # den Linien erreichbar bleibt; Gräben sind sonst unüberwindbar
        for i, (sx, szb) in enumerate(all_setbacks):
            if i % 3 == 1:
                self.line([(sx, szb, DEPTH), (sx, szb + back * 2.5, DEPTH), (sx, szb + back * 9.5, 0.0)], 1.0, "sap", None)
        # Zweite Linie, leicht im Zickzack, Rampen an den Enden
        sx0, sx1, sz = support
        sp = self.zigzag((sx0, sz), (sx1, sz), 12.0, 2.0)
        sp3 = [(x, z, DEPTH) for (x, z) in sp]
        sp3 = list(reversed(self.ramp_out(list(reversed(self.ramp_out(sp3))))))
        self.line(sp3, 1.1, "support", front)
        for k in range(1, int((sx1 - sx0) // 55) + 1):
            self.dugouts.append((sx0 + k * 55 - 20, sz + back * 1.25, back))
        # Ausgänge der zweiten Linie nach vorn und nach hinten
        for k, x in enumerate(np.arange(sx0 + 35, sx1 - 20, 70)):
            for dirn in (-1, 1):
                zz = sz + dirn * back * 0.0
                self.line([(x + dirn * 6, sz, DEPTH), (x + dirn * 6, sz + dirn * back * 3.0, DEPTH), (x + dirn * 6, sz + dirn * back * 10.0, 0.0)], 1.0, "sap", None)
        # Verbindungsgräben: von der Feuerlinie (hinter einem Querwall) nach hinten, Rampe am Ende
        zf_at = lambda x: min(all_bays, key=lambda b: abs((b[0] + b[1]) / 2 - x))[2]
        for cx in comm_x:
            # Startpunkt: hinterster Punkt der Feuerlinie nahe cx
            cand = [p for p in fire_pts if abs(p[0] - cx) < 9]
            start = max(cand, key=lambda p: p[1] * back) if cand else (cx, zf_at(cx) + back * 5)
            mid = (start[0], sz)
            end = (start[0] + 6, sz + back * 42)
            pts = self.zigzag(start, mid, 10.0, 3.0) + self.zigzag(mid, end, 10.0, 3.0)[1:]
            p3 = self.ramp_out([(x, z, DEPTH) for (x, z) in pts], 8.0)
            self.line(p3, 1.0, "comm", None)
        # Stacheldraht: zwei Gürtel vor der Feuerlinie, Lücken an den Ausfallsappen und an der Straße
        xs0 = fire_sections[0][0] - 15; xs1 = fire_sections[-1][1] + 15
        gaps = [all_bays[i][0] + 3.0 for i in sally_bays] + [0.0]
        for off in wire_off:
            belt = []
            x = xs0
            while x <= xs1:
                zf = zf_at(x)
                if any(abs(x - g) < 4.5 for g in gaps):
                    if len(belt) > 1:
                        self.wire.append(belt)
                    belt = []
                else:
                    belt.append((x, zf - back * off))
                x += 3.0
            if len(belt) > 1:
                self.wire.append(belt)
        for g in gaps:
            for off in wire_off:
                zf = zf_at(g)
                self.knife_rests.append((g, zf - back * off, 0.0))

    # ------------------------------------------------------------ Feine Kacheln
    def tiles(self):
        keys = set()
        def mark(x0, x1, z0, z1):
            for i in range(int(math.floor(x0 / TILE)), int(math.floor(x1 / TILE)) + 1):
                for j in range(int(math.floor(z0 / TILE)), int(math.floor(z1 / TILE)) + 1):
                    keys.add((i, j))
        for s in self.segs:
            n = max(int(s.length // 1.0), 1)
            for k in range(n + 1):
                p = s.a + (s.b - s.a) * k / n
                mark(p[0] - REACH, p[0] + REACH, p[1] - REACH, p[1] + REACH)
        for p in self.pits:
            mark(*p.bbox)
        return sorted(keys)

    def near(self, x, z, pad):
        """Liegt (x, z) näher als pad (plus Grabenbreite und Wall) an einem Graben? (für Bäume, Krater)"""
        if not hasattr(self, "_occ"):
            occ = set()
            for s in self.segs:
                n = max(int(s.length // 1.0), 1)
                for k in range(n + 1):
                    p = s.a + (s.b - s.a) * k / n
                    occ.add((int(math.floor(p[0] / 2)), int(math.floor(p[1] / 2))))
            for pt in self.pits:
                for a in range(0, 360, 20):
                    for rr in (0.0, pt.r * 0.5, pt.r):
                        occ.add((int(math.floor((pt.c[0] + math.cos(math.radians(a)) * rr) / 2)),
                                 int(math.floor((pt.c[1] + math.sin(math.radians(a)) * rr) / 2))))
            self._occ = occ
        r = pad + 4.0
        cr = int(math.ceil(r / 2)) + 1
        ix, iz = int(math.floor(x / 2)), int(math.floor(z / 2))
        for dx in range(-cr, cr + 1):
            for dz in range(-cr, cr + 1):
                if (ix + dx, iz + dz) in self._occ:
                    cx, cz = (ix + dx) * 2 + 1, (iz + dz) * 2 + 1
                    if (cx - x) ** 2 + (cz - z) ** 2 <= (r + 1.5) ** 2:
                        return True
        return False

    # ------------------------------------------------------------ Eingraben
    def carve(self, base_sampler, xs, zs, base):
        """Gräbt alle Gräben in eine Kachel. base: Höhen ohne Graben. Liefert (Höhen, Sohle/Wand-Maske, Wand-Maske, Wall-Maske)."""
        carved = np.full_like(base, np.inf)
        wallm = np.zeros_like(base)
        mound = np.zeros_like(base)
        tx0, tx1, tz0, tz1 = xs.min(), xs.max(), zs.min(), zs.max()
        for s in self.segs + self.pits:
            x0, x1, z0, z1 = s.bbox
            if x1 < tx0 or x0 > tx1 or z1 < tz0 or z0 > tz1:
                continue
            if isinstance(s, Pit):
                dx = xs - s.c[0]; dz = zs - s.c[1]
                dist = np.hypot(dx, dz)
                d = np.maximum(dist - s.r, 0.0) + np.minimum(dist, s.r) * 0  # Abstand zur Grubenwand
                d = np.where(dist <= s.r, 0.0, dist - s.r)
                hw = 0.0
                g = base_sampler(np.array([s.c[0]]), np.array([s.c[1]]))[0]
                floor = g - s.depth
                side = dx * s.front[0] + dz * s.front[1]
            else:
                u = s.dir
                L = s.length
                rx = xs - s.a[0]; rz = zs - s.a[1]
                t = np.clip(rx * u[0] + rz * u[1], 0.0, L)
                cx = s.a[0] + u[0] * t; cz = s.a[1] + u[1] * t
                d = np.hypot(xs - cx, zs - cz)
                hw = s.hw
                depth = s.da + (s.db - s.da) * (t / L)
                floor = base_sampler(cx, cz) - depth
                side = ((xs - cx) * s.front[0] + (zs - cz) * s.front[1]) if s.front is not None else None
            k = (d - hw) / WALL
            h = np.where(d <= hw, floor, floor + (base - floor) * _smooth01(k))
            h = np.where(d < hw + WALL, h, np.inf)
            carved = np.minimum(carved, h)
            wallm = np.maximum(wallm, ((d > hw - 0.15) & (d < hw + WALL + 0.1)).astype(float))
            if side is not None:
                u2 = (d - hw - WALL) / 2.6
                bump = np.where((u2 > 0) & (u2 < 1), np.sin(np.clip(u2, 0, 1) * math.pi), 0.0)
                hgt = np.where(side > 0, 0.42, 0.25)
                if s.kind == "comm":
                    hgt = hgt * 0.5
                mound = np.maximum(mound, bump * hgt)
        dug = carved < base - 0.005
        out = np.where(dug, carved, base + mound)
        return out, dug.astype(float), wallm * dug, (mound > 0.02).astype(float) * (~dug)


# ---------------------------------------------------------------- Ausbau (MultiMesh-Transformationen)

def _xf(origin, yaw=0.0, tilt=0.0, scale=(1.0, 1.0, 1.0)):
    """Transform als 12 Zahlen im MultiMesh-Format (Zeilen der Basis plus Ursprung).
    yaw: Drehung um Y (Grad, Modell-X zeigt dann entlang (cos, -sin)), tilt: Neigung um die lokale X-Achse (Grad)."""
    y = math.radians(yaw); t = math.radians(tilt)
    cy, sy = math.cos(y), math.sin(y)
    ct, st = math.cos(t), math.sin(t)
    Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Rx = np.array([[1, 0, 0], [0, ct, -st], [0, st, ct]])
    B = Ry @ Rx @ np.diag(scale)
    o = origin
    return [B[0, 0], B[0, 1], B[0, 2], o[0], B[1, 0], B[1, 1], B[1, 2], o[1], B[2, 0], B[2, 1], B[2, 2], o[2]]


def _yaw_of(u):
    """Gierwinkel (Grad), mit dem die Modell-X-Achse entlang u = (x, z) zeigt."""
    return math.degrees(math.atan2(-u[1], u[0]))


def build_props(net, H, rng):
    """Liefert {Typ: [12 Zahlen je Exemplar]} und die Deckungspunkte [(x, y, z, rot, Typ, Schutz)]."""
    props = {k: [] for k in ("duckboard", "revetment", "sandbags", "picket", "wire", "knife_rest", "dugout")}
    covers = []
    for s in net.segs:
        L = s.length
        if L < 0.5:
            continue
        u = s.dir; n = np.array([-u[1], u[0]])
        yaw = _yaw_of(u)
        # Laufroste alle 2 m auf der Sohle (nicht auf Rampen)
        k = 1.0
        while k < L - 0.5:
            depth = s.da + (s.db - s.da) * k / L
            if depth > 1.0:
                p = s.a + u * k
                props["duckboard"].append(_xf((p[0], H(p[0], p[1]) + 0.01, p[1]), yaw + rng.uniform(-2, 2)))
            k += 2.0
        # Verschalung an beiden Wänden, an den Enden etwas Abstand (Ecken bleiben Erde)
        k = s.hw + 0.9
        while k < L - s.hw - 0.9:
            depth = s.da + (s.db - s.da) * k / L
            if depth > 0.9:
                for sgn in (-1, 1):
                    p = s.a + u * k + n * sgn * (s.hw + 0.06)
                    fl = H(p[0], p[1])
                    top = H(*(s.a + u * k + n * sgn * (s.hw + WALL + 0.3)))
                    hgt = max(top - fl - 0.12, 0.6)
                    # Modell: Bretterwand entlang X, Höhe 1 m nach +Y, Vorderseite +Z. Zur Wand neigen.
                    y = yaw if sgn < 0 else yaw + 180
                    props["revetment"].append(_xf((p[0], fl, p[1]), y + rng.uniform(-1.5, 1.5), -8.0, (1.0, hgt, 1.0)))
            k += 2.0
        # Sandsäcke auf der Brustwehr der Feuerbuchten und MG-Sappen
        if s.kind in ("fire", "support") and s.front is not None:
            facing = float(u @ s.front)
            if abs(facing) < 0.3:
                side = 1 if float(n @ s.front) > 0 else -1
                k = 0.6
                while k < L - 0.5:
                    if rng.random() > 0.12:
                        p = s.a + u * k + n * side * (s.hw + WALL + 0.25)
                        props["sandbags"].append(_xf((p[0], H(p[0], p[1]) - 0.05, p[1]), yaw + rng.uniform(-4, 4)))
                    k += 1.0
    # MG-Nester: Sandsackring auf der Vorderseite, Deckung
    for pit in net.pits:
        f = pit.front
        base = math.atan2(f[1], f[0])
        for a in np.linspace(-1.6, 1.6, 7):
            ang = base + a
            d = np.array([math.cos(ang), math.sin(ang)])
            p = pit.c + d * (pit.r + WALL + 0.3)
            tang = np.array([-d[1], d[0]])
            props["sandbags"].append(_xf((p[0], H(p[0], p[1]) - 0.05, p[1]), _yaw_of(tang)))
            props["sandbags"].append(_xf((p[0], H(p[0], p[1]) + 0.25, p[1]), _yaw_of(tang) + 8))
        for lat in (-1.0, 1.0):
            p = pit.c + f * (pit.r - 0.5) + np.array([-f[1], f[0]]) * lat
            covers.append((p[0], H(p[0], p[1]), p[1], _rot_facing(f), 1, 0.9))
    # Deckungspunkte in den Feuerbuchten: an der Vorderwand
    for (bx, zf, front, xa, xb) in net.bays:
        f = np.array(front)
        for t in (0.25, 0.5, 0.75):
            x = xa + (xb - xa) * t
            p = np.array([x, zf]) + f * 0.65
            covers.append((p[0], H(p[0], p[1]), p[1], _rot_facing(f), 1, 0.9))
    # Zweite Linie: alle 8 m an der Vorderseite
    for s in net.segs:
        if s.kind != "support" or s.front is None or s.length < 4:
            continue
        u = s.dir; n = np.array([-u[1], u[0]])
        side = 1 if float(n @ s.front) > 0 else -1
        k = 2.0
        while k < s.length - 1.5:
            p = s.a + u * k + n * side * (s.hw - 0.45)
            if s.da + (s.db - s.da) * k / s.length < 1.0:     # Rampe am Ende: zu flach (QA K5)
                k += 8.0
                continue
            covers.append((p[0], H(p[0], p[1]), p[1], _rot_facing(s.front), 1, 0.9))
            k += 8.0
    # Unterstände an der Rückwand der zweiten Linie
    for (x, z, back) in net.dugouts:
        # Modell öffnet nach +Z; Öffnung soll in den Graben zeigen (also nach vorne = -back)
        yaw = 0.0 if back < 0 else 180.0
        props["dugout"].append(_xf((x, H(x, z - back * 0.6), z), yaw))
    # Stacheldraht: Pfähle und Drahtfelder zwischen ihnen
    for belt in net.wire:
        prev = None
        for (x, z) in belt:
            x += rng.uniform(-0.4, 0.4); z += rng.uniform(-0.6, 0.6)
            y = H(x, z)
            props["picket"].append(_xf((x, y - 0.1, z), rng.uniform(0, 360), rng.uniform(-6, 6)))
            if prev is not None:
                d = np.array([x - prev[0], z - prev[2]])
                L = float(np.linalg.norm(d))
                props["wire"].append(_xf((prev[0], prev[1], prev[2]), _yaw_of(d / L), 0.0, (L, 1.0 + rng.uniform(-0.15, 0.1), 1.0)))
            prev = (x, y, z)
    for (x, z, a) in net.knife_rests:
        props["knife_rest"].append(_xf((x, H(x, z), z), a + rng.uniform(-10, 10)))
    return props, covers


def _rot_facing(f):
    """Drehung (Grad) eines Markers, dessen lokale -Z-Achse in Richtung f = (x, z) zeigt."""
    return math.degrees(math.atan2(-f[0], -f[1]))
