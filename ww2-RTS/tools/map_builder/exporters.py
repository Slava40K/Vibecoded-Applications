"""Ausgaben des Generators (Terrain-Builder).

Entwurfsmuster: **Strategy** – :class:`MapExporter` ist die gemeinsame
Schnittstelle; :class:`GodotSceneExporter` schreibt Gelände-Ressourcen und die
.tscn-Szene, :class:`PreviewExporter` (``preview.py``) ein Vorschaubild im Stil
der Zeichenlegende. Beide lesen nur das fertige :class:`~model.MapModel`.

Knoten, die anderen Agenten gehören, übernimmt der Szenen-Exporter
unverändert aus der Vorlage (siehe :data:`PRESERVED`), damit ein neuer
Generatorlauf keine Arbeit von Gameplay-Logic oder Graphics überschreibt.
"""
from __future__ import annotations

import os
from abc import ABC, abstractmethod

from geometry import SpecError
from model import MapModel
from spec import MapSpec, res_to_path
from tscn import SceneWriter, TscnDocument, fmt, transform

#: Knoten (mit allen Kindern), die aus der Vorlage übernommen werden, und wem sie gehören.
PRESERVED_BEFORE = ("WorldEnvironment", "Sun")              # Graphics: Himmel, Licht
PRESERVED_POSTFX = ("PostFX",)                              # Graphics: Farbkorrektur
PRESERVED_AFTER = ("Units", "HUD", "PlayerController", "GameSetup", "DebugTools")   # Gameplay-Logic
PRESERVED_NAVIGATION = "Navigation"                         # Gameplay: NavigationMesh-Einstellungen, Skript


class MapExporter(ABC):
    """Schreibt ein fertiges Kartenmodell in ein Ausgabeformat."""

    @abstractmethod
    def export(self, spec: MapSpec, model: MapModel) -> list[str]:
        """Schreibt die Ausgabe; liefert die geschriebenen Dateien (für den Bericht)."""


class GodotSceneExporter(MapExporter):
    """Gelände-Ressourcen in ``assets/terrain/`` und die Kartenszene."""

    def __init__(self, project_root: str):
        self.root = project_root

    def export(self, spec, model):
        template_file = res_to_path(self.root, spec.template_path)
        if not os.path.exists(template_file):
            raise SpecError("Vorlage %s fehlt (Licht, HUD und Spiellogik werden daraus übernommen)" % spec.template_path)
        doc = TscnDocument.load(template_file)
        terrain_files = model.terrain.save(os.path.join(self.root, "assets/terrain"), spec.terrain_name)
        sc = SceneWriter()
        submap: dict = {}
        H = model.height_at

        root = doc.node(".")
        root_name = spec.section("wurzel", root.attrs["name"].strip('"') if root else "Map")
        sc.node(root_name, "Node3D")
        self._copy(sc, doc, PRESERVED_BEFORE, submap)

        nav = doc.node(PRESERVED_NAVIGATION)
        if nav is None:
            raise SpecError("Vorlage hat keinen Knoten 'Navigation'")
        sc.copy_node(doc, nav, submap)

        # Gelände
        terrain_script = sc.add_ext("Script", "res://scripts/graphics/terrain.gd")
        data = sc.add_ext("Resource", "res://assets/terrain/" + terrain_files[0])
        td_script = sc.add_ext("Script", "res://scripts/graphics/terrain_data.gd")
        patch_refs = ", ".join('ExtResource("%s")' % sc.add_ext("Resource", "res://assets/terrain/" + fn) for fn in terrain_files[1:])
        mat = sc.add_ext("Material", "res://assets/materials/terrain.tres")
        sc.node("Ground", "StaticBody3D", "Navigation", {"script": 'ExtResource("%s")' % terrain_script,
                "data": 'ExtResource("%s")' % data, "patches": 'Array[ExtResource("%s")]([%s])' % (td_script, patch_refs),
                "material": 'ExtResource("%s")' % mat}, groups=["ground"])

        # Objekte unter Navigation (fließen in die Wegfindung ein)
        E = lambda n: sc.add_ext("PackedScene", "res://scenes/environment/%s.tscn" % n)
        house, tree, fence, bags = E("house"), E("tree"), E("fence"), E("sandbags")
        self._instances(sc, "Village", "House", house, model.houses, H)
        self._instances(sc, "Fences", "Fence", fence, model.fences, H)
        self._instances(sc, "Fortifications", "Sandbags", bags, model.sandbags, H)
        sc.node("Trees", "Node3D", "Navigation")
        for i, t in enumerate(model.trees):
            sc.node("Tree%d" % (i + 1), None, "Navigation/Trees",
                    {"transform": transform(t.x, H(t.x, t.z) + t.y_offset, t.z, t.rot, t.scale)}, instance=tree)

        # Stimmung
        smoke = sc.add_ext("PackedScene", "res://scenes/environment/smoke_column.tscn")
        sc.node("Atmosphere", "Node3D", ".")
        for s in model.smoke:
            sc.node(s.name, None, "Atmosphere", {"transform": transform(s.x, H(s.x, s.z) + 2, s.z, 0, (s.scale,) * 3)}, instance=smoke)
        self._copy(sc, doc, PRESERVED_POSTFX, submap)
        self._outer_ground(sc, model.size)

        # Deckung, Grabenausbau, Marker
        cp = sc.add_ext("Script", "res://scripts/world/cover_point.gd")
        self._covers(sc, "Craters", model.covers.get("Craters", []), cp)
        if model.trench_props:
            ps = sc.add_ext("Script", "res://scripts/graphics/trench_props.gd")
            inst = ", ".join('"%s": PackedFloat32Array(%s)' % (k, ", ".join(fmt(round(float(v), 3)) for xf in vals for v in xf))
                             for k, vals in model.trench_props.items() if vals)
            sc.node("TrenchProps", "Node3D", ".", {"script": 'ExtResource("%s")' % ps, "instances": "{%s}" % inst})
        self._covers(sc, "TrenchCover", model.covers.get("TrenchCover", []), cp)
        self._covers(sc, "FlagCover", model.covers.get("FlagCover", []), cp)
        sc.node("SpawnPoints", "Node3D", ".")
        for name, m in model.markers.items():
            sc.node(name, "Marker3D", "SpawnPoints", {"transform": transform(m.x, m.y, m.z, m.rot)})

        cam = sc.add_ext("PackedScene", "res://scenes/camera/rts_camera.tscn")
        half = model.size / 2
        sc.node("RTSCamera", None, ".", {"transform": transform(model.camera[0], 0, model.camera[1]),
                "map_half_extent": "Vector2(%s, %s)" % (fmt(half), fmt(half))}, instance=cam)
        self._copy(sc, doc, PRESERVED_AFTER, submap)

        out = res_to_path(self.root, spec.scene_path)
        sc.save(out)
        stale = self._stale_terrain_files(spec.terrain_name, terrain_files)
        if stale:
            model.note("Hinweis: %d alte Gelände-Dateien werden nicht mehr benutzt und können gelöscht werden: %s …"
                       % (len(stale), ", ".join(stale[:3])))
        return [out] + ["assets/terrain/" + f for f in terrain_files[:1]] + ["(+%d Grabenkacheln)" % (len(terrain_files) - 1)]

    # ------------------------------------------------------------ Hilfen
    @staticmethod
    def _copy(sc, doc, names, submap):
        for name in names:
            sections = doc.subtree(name)
            if not sections:
                raise SpecError("Vorlage hat keinen Knoten '%s'" % name)
            for s in sections:
                sc.copy_node(doc, s, submap)

    @staticmethod
    def _instances(sc, group, prefix, scene_id, items, H):
        sc.node(group, "Node3D", "Navigation")
        for i, p in enumerate(items):
            sc.node("%s%d" % (prefix, i), None, "Navigation/" + group,
                    {"transform": transform(p.x, H(p.x, p.z) + p.y_offset, p.z, p.rot, p.scale)}, instance=scene_id)

    @staticmethod
    def _covers(sc, group, spots, script_id):
        sc.node(group, "Node3D", ".")
        for i, c in enumerate(spots):
            sc.node("Cover%d" % i, "Marker3D", group, {"transform": transform(c.x, c.y, c.z, c.rot),
                    "script": 'ExtResource("%s")' % script_id, "cover_type": str(c.kind), "protection": fmt(c.protection)})

    @staticmethod
    def _outer_ground(sc, size):
        """Randfläche bis zum Horizont (nur Optik, keine Kollision)."""
        mat = sc.add_ext("Material", "res://assets/materials/terrain_outer.tres")
        sc.node("OuterGround", "Node3D", ".")
        h = size / 2
        for name, sx, sz, x, z in (("North", 5000, 2000, 0, -(h + 1000)), ("South", 5000, 2000, 0, h + 1000),
                                   ("West", 2000, size, -(h + 1000), 0), ("East", 2000, size, h + 1000, 0)):
            pm = sc.add_sub("PlaneMesh", {"material": 'ExtResource("%s")' % mat, "size": "Vector2(%s, %s)" % (fmt(sx), fmt(sz))})
            sc.node(name, "MeshInstance3D", "OuterGround", {"transform": transform(x, 0, z), "mesh": 'SubResource("%s")' % pm, "cast_shadow": "0"})

    def _stale_terrain_files(self, name, used):
        folder = os.path.join(self.root, "assets/terrain")
        used = set(used)
        return sorted(f for f in os.listdir(folder)
                      if f.startswith(name) and f.endswith(".tres") and f not in used)
