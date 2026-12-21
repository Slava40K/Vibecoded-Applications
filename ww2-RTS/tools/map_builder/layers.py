"""Generator-Schritte: je ein Abschnitt der Kartenbeschreibung (Terrain-Builder).

Jeder Schritt ist eine Unterklasse von :class:`MapLayer` und liest nur seinen
eigenen Abschnitt aus ``karte.json`` (Einzelverantwortung). Der
:class:`~director.MapDirector` ruft für alle Schritte nacheinander die drei
Phasen auf (**Template Method**):

1. ``plan``  – Merkmale anmelden, die andere Schritte kennen müssen
   (ebene Zonen, Häuser, Grabenverlauf, Sperrflächen),
2. ``shape`` – Gelände formen (Relief, Farbmasken, Krater, Gräben eingraben),
3. ``place`` – Objekte auf das fertige Gelände setzen (Häuser, Zäune,
   Bäume, Deckungspunkte, Marker).

Neue Merkmale (z. B. Flüsse, Brücken) kommen als neue Unterklasse dazu,
ohne bestehende Schritte zu ändern (Offen-Geschlossen-Prinzip).
"""
from __future__ import annotations

import math

import numpy as np

import trenches
from geometry import BandArea, Polyline, SpecError, area_from_spec
from model import CoverSpot, MapModel, Marker, Placed, Road, SmokeColumn, rot_from_direction
from relief import relief_from_spec
from spec import MapSpec, direction_to_rot

#: Richtung zum Feind als Vektor (x, z).
ENEMY_VECTORS = {"nord": (0.0, -1.0), "sued": (0.0, 1.0), "süd": (0.0, 1.0), "ost": (1.0, 0.0), "west": (-1.0, 0.0)}


class MapLayer:
    """Basisklasse eines Generator-Schritts. Alle Hooks sind optional."""

    #: Abschnitt in karte.json, den dieser Schritt liest (für Meldungen).
    key = ""

    def __init__(self, spec: MapSpec):
        self.spec = spec

    def plan(self, model: MapModel):
        """Phase 1: Merkmale anmelden."""

    def shape(self, model: MapModel):
        """Phase 2: Gelände formen."""

    def place(self, model: MapModel):
        """Phase 3: Objekte platzieren."""

    def _where(self, i=None) -> str:
        return self.key if i is None else "%s[%d]" % (self.key, i)


# ---------------------------------------------------------------- Gelände

class FlatZoneLayer(MapLayer):
    """Zusätzliche ebene Flächen (``eben``)."""
    key = "eben"

    def plan(self, model):
        model.flat_areas += self.spec.areas("eben")


class StartZoneLayer(MapLayer):
    """Startzonen der Parteien: eben, ohne Bäume und Krater (``startzonen``)."""
    key = "startzonen"

    def plan(self, model):
        for i, z in enumerate(self.spec.section("startzonen", [])):
            area = area_from_spec(z.get("bereich"), self._where(i))
            model.flat_areas.append(area)
            free = area.grown(float(z.get("freihalten_m", 10.0)))
            model.rules.tree_free_areas.append(free)
            model.rules.crater_free_areas.append(free)
            model.start_zones.append((z.get("seite", "?"), area))


class RoadLayer(MapLayer):
    """Straßen als Linienzüge: ebnen, Wegemaske malen, baumfreies Band (``strassen``)."""
    key = "strassen"

    def plan(self, model):
        for i, r in enumerate(self.spec.section("strassen", [])):
            line = Polyline(r.get("punkte", []))
            width = float(r.get("breite_m", 6.0))
            flat = float(r.get("eben_m", width / 2 + 4))
            free = float(r.get("baumfrei_m", width / 2 + 6))
            model.roads.append(Road(r.get("name", "Straße %d" % i), line, width, free))
            if flat > 0:
                model.flat_areas.append(BandArea(line, flat))
            model.rules.tree_free_areas.append(BandArea(line, free))

    def shape(self, model):
        t = model.terrain
        for road in model.roads:
            t.paint_mask("road", road.line.distance(t.x, t.z) <= road.width / 2)


class ReliefLayer(MapLayer):
    """Natürliches Relief aus Höhenbild oder Rauschen, ebene Zonen eingeebnet (``relief``)."""
    key = "relief"

    def shape(self, model):
        cfg = self.spec.section("relief", {})
        t = model.terrain
        src = relief_from_spec(cfg, self.spec.folder, self.spec.size)
        raw = src.heights(t.x, t.z)
        model.relief_raw = raw
        dist = np.full_like(raw, 1e9)
        for a in model.flat_areas:
            dist = np.minimum(dist, a.distance(t.x, t.z))
        t.set_relief(raw, dist, float(cfg.get("eben_uebergang_m", 25.0)), float(cfg.get("rand_abflachung_m", 40.0)))
        model.note("Relief: %s, %d ebene Zonen, Höhen %.1f … %.1f m" % (src.describe(), len(model.flat_areas), t.h.min(), t.h.max()))


class FieldLayer(MapLayer):
    """Felder und Äcker: Farbmaske, keine Bäume (``felder``)."""
    key = "felder"

    def plan(self, model):
        model.fields = self.spec.areas("felder")
        model.rules.tree_free_areas += model.fields

    def shape(self, model):
        t = model.terrain
        for a in model.fields:
            t.paint_mask("field", a.distance(t.x, t.z) <= 0.0)


class CraterLayer(MapLayer):
    """Granattrichter in Gebieten, mit Deckungspunkten in großen Kratern (``krater``)."""
    key = "krater"

    def shape(self, model):
        cfg = self.spec.section("krater", {})
        total = 0
        for i, f in enumerate(cfg.get("felder", [])):
            area = area_from_spec(f.get("bereich"), "krater.felder[%d]" % i)
            rmin, rmax = f.get("radius_m", [2.0, 3.0])
            count = int(f.get("anzahl", 10))
            rng = self.spec.rng("krater", i)
            tries = 0
            while count > 0 and tries < 5000:
                tries += 1
                r = rng.uniform(rmin, rmax)
                x, z = area.random_point(rng)
                if model.rules.crater_free(x, z, r):
                    model.terrain.add_crater(x, z, r, r * rng.uniform(0.2, 0.28))
                    count -= 1
                    total += 1
            if count > 0:
                model.note("Hinweis: krater.felder[%d]: %d Krater fanden keinen Platz" % (i, count))
        model.note("Krater: %d" % total)

    def place(self, model):
        cfg = self.spec.section("krater", {})
        rmin = float(cfg.get("deckung_ab_radius_m", 2.5))
        prot = float(cfg.get("deckung_schutz", 0.5))
        for (cx, cz, r, _d) in model.terrain.craters:
            if r < rmin:
                continue
            for (dz, rot) in ((-0.7 * r, 0.0), (0.7 * r, 180.0)):
                x, z = cx, cz + dz
                model.add_cover("Craters", CoverSpot(x, model.height_at(x, z), z, rot, 0, prot))


class TrenchLayer(MapLayer):
    """Grabensysteme: Stellungen (Zinnenform mit allem Zubehör) und freie Grabenlinien (``graeben``)."""
    key = "graeben"

    def plan(self, model):
        cfg = self.spec.section("graeben", {})
        net = trenches.Network()
        for i, s in enumerate(cfg.get("stellungen", [])):
            side = str(s.get("seite", "sued")).lower()
            back = {"sued": 1, "süd": 1, "nord": -1}.get(side)
            if back is None:
                raise SpecError("graeben.stellungen[%d]: seite muss 'sued' oder 'nord' sein" % i)
            try:
                net.position(back, [tuple(f) for f in s["feuerlinie"]], mg_bays=s.get("mg_buchten", []),
                             sally_bays=s.get("ausfall_buchten", []), comm_x=s.get("verbindungsgraeben_x", []),
                             support=tuple(s["zweite_linie"]))
            except KeyError as e:
                raise SpecError("graeben.stellungen[%d]: Angabe %s fehlt" % (i, e))
        for i, ln in enumerate(cfg.get("linien", [])):
            self._free_line(net, ln, i)
        model.network = net if net.segs else None
        if net.segs:
            model.note("Gräben: %d Abschnitte, %d MG-Nester, %d Feuerbuchten" % (len(net.segs), len(net.pits), len(net.bays)))

    @staticmethod
    def _free_line(net, ln, i):
        """Freie Grabenlinie entlang beliebiger Punkte (z. B. aus einer Skizze)."""
        where = "graeben.linien[%d]" % i
        pts = [(float(p[0]), float(p[1]), trenches.DEPTH) for p in ln.get("punkte", [])]
        if len(pts) < 2:
            raise SpecError("%s: mindestens zwei Punkte nötig" % where)
        ramps = ln.get("rampen", "beide")
        if ramps in ("beide", "ende"):
            pts = trenches.Network.ramp_out(pts)
        if ramps in ("beide", "anfang"):
            pts = list(reversed(trenches.Network.ramp_out(list(reversed(pts)))))
        art = ln.get("art", "feuerlinie")
        kind = {"feuerlinie": "support", "verbindung": "comm"}.get(art)
        if kind is None:
            raise SpecError("%s: art muss 'feuerlinie' oder 'verbindung' sein" % where)
        enemy = ENEMY_VECTORS.get(str(ln.get("feind", "nord")).lower())
        if enemy is None:
            raise SpecError("%s: feind muss nord, sued, ost oder west sein" % where)
        hw = float(ln.get("breite_m", 2.2)) / 2
        for p, q in zip(pts[:-1], pts[1:]):
            dx, dz = q[0] - p[0], q[1] - p[1]
            n = math.hypot(dx, dz)
            if n < 1e-6:
                continue
            nx, nz = -dz / n, dx / n
            if nx * enemy[0] + nz * enemy[1] < 0:
                nx, nz = -nx, -nz
            front = (nx, nz) if kind == "support" else None
            net.line([p, q], hw, kind, front)

    def shape(self, model):
        if model.network is not None:
            model.terrain.dig_network(model.network)

    def place(self, model):
        if model.network is None:
            return
        seed = self.spec.section("graeben", {}).get("seed", 1916)
        import random
        props, covers = trenches.build_props(model.network, model.height_at, random.Random(seed))
        model.trench_props = props
        moved = dropped = 0
        for (x, y, z, rot, kind, prot) in covers:
            spot = CoverSpot(x, y, z, rot, kind, prot)
            if kind == 1 and not self._wall_in_front(model, spot):
                spot = self._shift_to_wall(model, spot)
                if spot is None:
                    dropped += 1
                    continue
                moved += 1
            model.add_cover("TrenchCover", spot)
        if moved or dropped:
            model.note("Grabendeckung: %d Punkte zur Wand verschoben, %d ohne Wand entfernt" % (moved, dropped))

    #: Ein hoher Deckungspunkt braucht in Blickrichtung bis zu dieser Entfernung (m) …
    WALL_REACH = 4.0
    #: … Gelände, das so hoch über seiner Sohle liegt (m) (QA-Befunde K4, K5).
    WALL_HEIGHT = 1.25

    @classmethod
    def _wall_in_front(cls, model, c) -> bool:
        """Liegt vor dem Deckungspunkt (lokale −Z) eine Grabenwand, die einen Stehenden deckt?"""
        a = math.radians(c.rot)
        fx, fz = -math.sin(a), -math.cos(a)
        d = 0.5
        while d <= cls.WALL_REACH + 1e-6:
            if model.height_at(c.x + fx * d, c.z + fz * d) >= c.y + cls.WALL_HEIGHT:
                return True
            d += 0.25
        return False

    @classmethod
    def _shift_to_wall(cls, model, c):
        """Schiebt den Punkt seitlich entlang des Grabens (bis 3 m), bis eine Wand davor liegt; sonst None."""
        a = math.radians(c.rot)
        sx, sz = math.cos(a), -math.sin(a)          # lokale +X: quer zur Blickrichtung
        for off in (1.0, -1.0, 1.5, -1.5, 2.0, -2.0, 2.5, -2.5, 3.0, -3.0):
            x, z = c.x + sx * off, c.z + sz * off
            y = model.height_at(x, z)
            if abs(y - c.y) > 0.15:                 # nicht auf Rampe oder Wand
                continue
            cand = CoverSpot(x, y, z, c.rot, c.kind, c.protection)
            if cls._wall_in_front(model, cand):
                return cand
        return None


# ---------------------------------------------------------------- Objekte

class VillageLayer(MapLayer):
    """Dörfer: ebene Fläche und Häuser ``[x, z, Drehung]`` (``doerfer``)."""
    key = "doerfer"

    def plan(self, model):
        for i, d in enumerate(self.spec.section("doerfer", [])):
            if "eben" in d:
                model.flat_areas.append(area_from_spec(d["eben"], self._where(i) + ".eben"))
            for h in d.get("haeuser", []):
                model.houses.append(Placed(float(h[0]), float(h[1]), float(h[2]) if len(h) > 2 else 0.0))
            model.villages.append(d.get("name", "Dorf %d" % i))


class FenceLayer(MapLayer):
    """Zäune entlang von Linien, ein Element alle 3 m, zufällige Lücken (``zaeune``).

    Kein Zaunelement näher als :attr:`SANDBAG_CLEARANCE` an einer Sandsackstellung,
    sonst steht der Zaun auf den Säcken statt auf dem Boden (QA-Befund K1)."""
    key = "zaeune"
    SANDBAG_CLEARANCE = 2.0

    @classmethod
    def _near_sandbags(cls, model, x, z):
        r2 = cls.SANDBAG_CLEARANCE ** 2
        return any((b.x - x) ** 2 + (b.z - z) ** 2 < r2 for b in model.sandbags)

    def place(self, model):
        for i, f in enumerate(self.spec.section("zaeune", [])):
            line = Polyline(f.get("punkte", []))
            gap = float(f.get("luecken", 0.12))
            rng = self.spec.rng("zaeune", i)
            for (x0, z0), (x1, z1) in line.segments():
                length = math.hypot(x1 - x0, z1 - z0)
                steps = int(length // 3)
                rot = rot_from_direction(x1 - x0, z1 - z0)
                for k in range(steps + 1):
                    t = k / max(steps, 1)
                    x = x0 + (x1 - x0) * t
                    z = z0 + (z1 - z0) * t
                    if rng.random() > gap and not model.terrain.crater_at(x, z, 1.0) and not self._near_sandbags(model, x, z):
                        model.fences.append(Placed(x, z, rot + rng.uniform(-3, 3)))


class SandbagLayer(MapLayer):
    """Sandsackstellungen ``[x, z, Drehung]``; die Wölbung (lokale −Z) zeigt zum Feind (``sandsaecke``).

    Deckungspunkte bringt der Baustein ``scenes/environment/sandbags.tscn`` selbst mit;
    eigene Punkte daneben würden dieselben Plätze verdoppeln (QA-Befund K3, 20.12.2026)."""
    key = "sandsaecke"

    def plan(self, model):
        for i, b in enumerate(self.spec.section("sandsaecke", [])):
            if not 2 <= len(b) <= 3:
                raise SpecError("sandsaecke[%d]: erwartet [x, z] oder [x, z, Drehung]" % i)
            model.sandbags.append(Placed(float(b[0]), float(b[1]), float(b[2]) if len(b) > 2 else 0.0))


class ForestLayer(MapLayer):
    """Wälder (Anzahl Bäume je Fläche), Baumreihen und Einzelbäume (``waelder``, ``baumreihen``, ``einzelbaeume``)."""
    key = "waelder"

    def _add(self, model, rng, x, z):
        if not model.rules.tree_free(x, z):
            return False
        model.rules.occupy_tree(x, z)
        s = rng.uniform(0.8, 1.35)
        model.trees.append(Placed(x, z, rng.uniform(0, 360), (s, s * rng.uniform(0.9, 1.15), s), -0.15))
        return True

    def place(self, model):
        before = len(model.trees)
        for i, w in enumerate(self.spec.section("waelder", [])):
            area = area_from_spec(w.get("bereich"), "waelder[%d]" % i)
            rng = self.spec.rng("waelder", i)
            model.forests.append((w.get("name", "Wald %d" % i), area))
            for _ in range(int(w.get("anzahl", 50))):
                x, z = area.random_point(rng)
                self._add(model, rng, x, z)
        for i, r in enumerate(self.spec.section("baumreihen", [])):
            line = Polyline(r.get("punkte", []))
            step = float(r.get("abstand_m", 7.0))
            jit = float(r.get("streuung_m", 1.0))
            rng = self.spec.rng("baumreihen", i)
            for (x0, z0), (x1, z1) in line.segments():
                length = math.hypot(x1 - x0, z1 - z0)
                for k in range(int(length // step) + 1):
                    t = k * step / length if length > 0 else 0
                    self._add(model, rng, x0 + (x1 - x0) * t + rng.uniform(-jit, jit), z0 + (z1 - z0) * t + rng.uniform(-jit, jit))
        for i, e in enumerate(self.spec.section("einzelbaeume", [])):
            area = area_from_spec(e.get("bereich"), "einzelbaeume[%d]" % i)
            rng = self.spec.rng("einzelbaeume", i)
            for _ in range(int(e.get("anzahl", 20))):
                x, z = area.random_point(rng)
                self._add(model, rng, x, z)
        model.note("Bäume: %d, Zäune: %d, Häuser: %d, Sandsackstellungen: %d"
                   % (len(model.trees) - before, len(model.fences), len(model.houses), len(model.sandbags)))


class AtmosphereLayer(MapLayer):
    """Rauchsäulen (``rauch``)."""
    key = "rauch"

    def place(self, model):
        for i, r in enumerate(self.spec.section("rauch", [])):
            model.smoke.append(SmokeColumn(r.get("name", "Smoke%d" % i), float(r["x"]), float(r["z"]), float(r.get("skala", 1.0))))


class MarkerLayer(MapLayer):
    """Startmarker, Sammelpunkte und Flagge unter ``SpawnPoints`` (``marker``).

    Vertrag mit Gameplay-Logic (Stand 20.12.2026): ``PlayerSquad1``, ``EnemySquad1``
    (Start je eines Schützentrupps), ``PlayerReinforcement<n>``/``EnemyReinforcement<n>``
    (Verstärkungen), ``EnemyPosition1/2`` (Sammelpunkte der KI), ``Flag1``, ``Flag2``, …
    (Eroberungspunkte); Blickrichtung = lokale −Z des Markers.
    Ein Marker ist ``{"x", "z", "blick"}`` oder ``{"graben": "nord", "nahe_x": x}``
    (in der nächstgelegenen Feuerbucht der genannten Stellung)."""
    key = "marker"
    REQUIRED = ("PlayerSquad1", "EnemySquad1")

    def place(self, model):
        cfg = self.spec.section("marker", {})
        for name in self.REQUIRED:
            if name not in cfg:
                raise SpecError("marker.%s fehlt (Vertrag mit Gameplay-Logic)" % name)
        if not any(n.startswith("Flag") for n in cfg):
            raise SpecError("marker: mindestens eine Flagge (Flag1, Flag2, …) nötig")
        for name, m in cfg.items():
            where = "marker.%s" % name
            if "graben" in m:
                model.markers[name] = self._bay_marker(model, m, where)
                continue
            x, z = float(m["x"]), float(m["z"])
            rot = direction_to_rot(m.get("blick", "nord"), where)
            model.markers[name] = Marker(x, model.height_at(x, z), z, rot)
        cam = self.spec.section("kamera", {})
        model.camera = (float(cam.get("x", 0.0)), float(cam.get("z", self.spec.size * 0.44)))

    @staticmethod
    def _bay_marker(model, m, where):
        if model.network is None:
            raise SpecError("%s: keine Gräben vorhanden" % where)
        side = str(m["graben"]).lower()
        want = 1.0 if side == "nord" else -1.0          # Nordstellung schaut nach Süden (+z)
        bays = [b for b in model.network.bays if b[2][1] * want > 0]
        if not bays:
            raise SpecError("%s: keine Feuerbucht der Stellung %s" % (where, side))
        bx, zf, front, _xa, _xb = min(bays, key=lambda b: abs(b[0] - float(m.get("nahe_x", 0.0))))
        z = zf + front[1] * 0.3
        rot = 180.0 if front[1] > 0 else 0.0
        return Marker(bx, model.height_at(bx, z), z, rot)


def default_layers(spec: MapSpec) -> list[MapLayer]:
    """Factory Method: alle Schritte in der Reihenfolge, in der sie laufen.

    Die Phase ``plan`` läuft für alle Schritte vor ``shape``; deshalb kennen
    die Krater den Grabenverlauf schon. In ``shape`` kommt das Relief zuerst,
    dann die Krater, zuletzt werden die Gräben in das verkraterte Gelände gegraben."""
    return [FlatZoneLayer(spec), StartZoneLayer(spec), VillageLayer(spec), RoadLayer(spec), FieldLayer(spec),
            ReliefLayer(spec), CraterLayer(spec), TrenchLayer(spec),
            SandbagLayer(spec), FenceLayer(spec), ForestLayer(spec), AtmosphereLayer(spec), MarkerLayer(spec)]
