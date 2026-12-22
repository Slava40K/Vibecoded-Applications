import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from scene import *

OUT = sys.argv[1]
CP = "res://scripts/world/cover_point.gd"
DS = "res://scripts/world/destructible.gd"
WALL = (0.82, 0.76, 0.62); ROOF = (0.45, 0.22, 0.16); WOOD = (0.42, 0.30, 0.18)
FLOOR = (0.35, 0.27, 0.2); EARTH = (0.40, 0.31, 0.21); DIRT = (0.30, 0.23, 0.16)
BAG = (0.62, 0.56, 0.40); TRUNK = (0.33, 0.24, 0.16); LEAF = (0.20, 0.38, 0.17); LEAF2 = (0.25, 0.44, 0.2)
# Sichtbare Modelle von Haus, Baum, Zaun und Sandsäcken entstehen seit der
# Grafik-Überarbeitung im Spiel: Der Knoten "Visual" wählt Bauweise, Wuchsform
# und Schaden aus der Position (scripts/graphics/props). Diese Datei erzeugt für
# diese Bausteine nur noch Kollision, Deckungspunkte, Gruppen und Skripte.
# Die Maße hier und in house_mesh_builder.gd müssen übereinstimmen.
VIS = "res://scripts/graphics/props/%s_visual.gd"

def cover(sc, name, parent, x, y, z, fx, fz, ctype, prot):
    cp = sc.add_ext("Script", CP)
    sc.node(name, "Marker3D", parent, {
        "transform": tf(x, y, z, facing_rot(fx, fz)),
        "script": 'ExtResource("%s")' % cp,
        "cover_type": str(ctype), "protection": f(prot)})

# ---------------- House ----------------
def house():
    sc = Scene()
    sc.grime_params = {'streak_strength': 0.3, 'grime_amount': 0.45}
    W, D, H, T = 6.0, 8.0, 3.0, 0.3
    sc.node("House", "Node3D", groups=["buildings"])
    sc.node("Walls", "StaticBody3D", ".")
    cps = []
    # wall(axis, fixed coordinate, length, openings, facing outward)
    def wall(tag, along_x, fixed, length, openings, out_dir):
        segs = []; cur = -length / 2
        for (c, w, b, t) in sorted(openings):
            lo, hi = c - w / 2, c + w / 2
            if lo > cur: segs.append((cur, lo, 0, H))
            if b > 0: segs.append((lo, hi, 0, b))
            segs.append((lo, hi, t, H))
            cur = hi
            if b > 0:  # window -> cover point inside
                inward = 0.6
                if along_x: cps.append((c, fixed - out_dir[1] * inward, out_dir))
                else: cps.append((fixed - out_dir[0] * inward, c, out_dir))
        if cur < length / 2: segs.append((cur, length / 2, 0, H))
        for i, (a, b2, y0, y1) in enumerate(segs):
            l = b2 - a; m = (a + b2) / 2; h = y1 - y0
            if along_x:
                size, pos = (l, h, T), (m, y0 + h / 2, fixed)
            else:
                size, pos = (T, h, l), (fixed, y0 + h / 2, m)
            sc.box("%s%d" % (tag, i), "Walls", size, pos, "wall", WALL, visual=False)
    win = lambda c: (c, 1.0, 0.9, 1.9)
    inner = W - 2 * T
    wall("Front", True, D / 2 - T / 2, inner, [(0.0, 1.6, 0.0, 2.1), win(-1.8), win(1.8)], (0, 1))
    wall("Back", True, -D / 2 + T / 2, inner, [win(-1.4), win(1.4)], (0, -1))
    wall("Left", False, -W / 2 + T / 2, D, [win(-2.0), win(2.0)], (-1, 0))
    wall("Right", False, W / 2 - T / 2, D, [win(-2.0), win(2.0)], (1, 0))
    sc.box("Floor", "Walls", (W, 0.1, D), (0, 0.05, 0), "floor", FLOOR, visual=False)
    sc.visual(VIS % "house")
    sc.node("CoverPoints", "Node3D", ".")
    for i, (x, z, d) in enumerate(cps):
        cover(sc, "Window%d" % i, "CoverPoints", x, 0.1, z, d[0], d[1], 2, 0.8)
    sc.save(os.path.join(OUT, "house.tscn"))

# ---------------- Tree ----------------
def tree():
    sc = Scene()
    ds = sc.add_ext("Script", DS)
    sc.node("Tree", "StaticBody3D", props={"script": 'ExtResource("%s")' % ds}, groups=["trees"])
    sc.visual(VIS % "tree")
    shape = sc.add_sub("CylinderShape3D", {"height": "4.0", "radius": "0.3"})
    sc.node("Collision", "CollisionShape3D", ".", {"transform": tf(0, 2, 0), "shape": 'SubResource("%s")' % shape})
    sc.save(os.path.join(OUT, "tree.tscn"))

# ---------------- Fence ----------------
def fence():
    sc = Scene()
    ds = sc.add_ext("Script", DS)
    sc.node("Fence", "StaticBody3D", props={"script": 'ExtResource("%s")' % ds, "fall_duration": "0.6"}, groups=["fences"])
    sc.visual(VIS % "fence")
    shape = sc.add_sub("BoxShape3D", {"size": "Vector3(3, 1.2, 0.15)"})
    sc.node("Collision", "CollisionShape3D", ".", {"transform": tf(0, 0.6, 0), "shape": 'SubResource("%s")' % shape})
    sc.save(os.path.join(OUT, "fence.tscn"))

# ---------------- Sandbag wall (3 m, front = -Z) ----------------
def sandbags():
    sc = Scene()
    sc.node("Sandbags", "StaticBody3D", groups=["sandbags"])
    sc.visual(VIS % "sandbag")
    shape = sc.add_sub("BoxShape3D", {"size": "Vector3(3, 0.9, 0.6)"})
    sc.node("Collision", "CollisionShape3D", ".", {"transform": tf(0, 0.45, 0), "shape": 'SubResource("%s")' % shape})
    sc.node("CoverPoints", "Node3D", ".")
    for i, x in enumerate((-1.0, 0.0, 1.0)):
        cover(sc, "Pos%d" % i, "CoverPoints", x, 0.0, 0.65, 0, -1, 0, 0.7)
    sc.save(os.path.join(OUT, "sandbags.tscn"))

house(); tree(); fence(); sandbags()
print("prefabs ok")
