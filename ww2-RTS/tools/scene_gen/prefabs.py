import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from scene import *

OUT = sys.argv[1]
CP = "res://scripts/world/cover_point.gd"
DS = "res://scripts/world/destructible.gd"
WALL = (0.82, 0.76, 0.62); ROOF = (0.45, 0.22, 0.16); WOOD = (0.42, 0.30, 0.18)
FLOOR = (0.35, 0.27, 0.2); EARTH = (0.40, 0.31, 0.21); DIRT = (0.30, 0.23, 0.16)
BAG = (0.62, 0.56, 0.40); TRUNK = (0.33, 0.24, 0.16); LEAF = (0.20, 0.38, 0.17); LEAF2 = (0.25, 0.44, 0.2)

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
            sc.box("%s%d" % (tag, i), "Walls", size, pos, "wall", WALL)
    win = lambda c: (c, 1.0, 0.9, 1.9)
    inner = W - 2 * T
    wall("Front", True, D / 2 - T / 2, inner, [(0.0, 1.6, 0.0, 2.1), win(-1.8), win(1.8)], (0, 1))
    wall("Back", True, -D / 2 + T / 2, inner, [win(-1.4), win(1.4)], (0, -1))
    wall("Left", False, -W / 2 + T / 2, D, [win(-2.0), win(2.0)], (-1, 0))
    wall("Right", False, W / 2 - T / 2, D, [win(-2.0), win(2.0)], (1, 0))
    sc.box("Floor", "Walls", (W, 0.1, D), (0, 0.05, 0), "floor", FLOOR)
    roof = sc.add_sub("PrismMesh", {"material": 'SubResource("%s")' % sc.mat("roof", ROOF),
                                     "size": "Vector3(%s, 2.2, %s)" % (f(W + 0.6), f(D + 0.6))})
    sc.node("Roof", "MeshInstance3D", ".", {"transform": tf(0, H + 1.1, 0), "mesh": 'SubResource("%s")' % roof})
    sc.node("CoverPoints", "Node3D", ".")
    for i, (x, z, d) in enumerate(cps):
        cover(sc, "Window%d" % i, "CoverPoints", x, 0.1, z, d[0], d[1], 2, 0.8)
    sc.save(os.path.join(OUT, "house.tscn"))

# ---------------- Tree ----------------
def tree():
    sc = Scene()
    sc.grime_params = {'dirt_height': 1.0, 'streak_strength': 0.05}
    ds = sc.add_ext("Script", DS)
    sc.node("Tree", "StaticBody3D", props={"script": 'ExtResource("%s")' % ds}, groups=["trees"])
    trunk = sc.add_sub("CylinderMesh", {"material": 'SubResource("%s")' % sc.mat("trunk", TRUNK),
        "top_radius": "0.16", "bottom_radius": "0.26", "height": "4.0", "radial_segments": "6", "rings": "0"})
    low = sc.add_sub("CylinderMesh", {"material": 'SubResource("%s")' % sc.mat("leaf", LEAF),
        "top_radius": "0.0", "bottom_radius": "2.2", "height": "4.5", "radial_segments": "7", "rings": "0"})
    high = sc.add_sub("CylinderMesh", {"material": 'SubResource("%s")' % sc.mat("leaf2", LEAF2),
        "top_radius": "0.0", "bottom_radius": "1.5", "height": "3.5", "radial_segments": "7", "rings": "0"})
    sc.node("Trunk", "MeshInstance3D", ".", {"transform": tf(0, 2, 0), "mesh": 'SubResource("%s")' % trunk})
    sc.node("Crown", "MeshInstance3D", ".", {"transform": tf(0, 5.5, 0), "mesh": 'SubResource("%s")' % low})
    sc.node("Top", "MeshInstance3D", ".", {"transform": tf(0, 7.8, 0, 25), "mesh": 'SubResource("%s")' % high})
    shape = sc.add_sub("CylinderShape3D", {"height": "4.0", "radius": "0.3"})
    sc.node("Collision", "CollisionShape3D", ".", {"transform": tf(0, 2, 0), "shape": 'SubResource("%s")' % shape})
    sc.save(os.path.join(OUT, "tree.tscn"))

# ---------------- Fence ----------------
def fence():
    sc = Scene()
    sc.grime_params = {'grime_amount': 0.5}
    ds = sc.add_ext("Script", DS)
    sc.node("Fence", "StaticBody3D", props={"script": 'ExtResource("%s")' % ds, "fall_duration": "0.6"}, groups=["fences"])
    for i, x in enumerate((-1.45, 1.45)):
        sc.box("Post%d" % i, ".", (0.12, 1.2, 0.12), (x, 0.6, 0), "wood", WOOD, collision=False)
    for i, y in enumerate((0.45, 0.95)):
        sc.box("Rail%d" % i, ".", (3.0, 0.1, 0.05), (0, y, 0), "wood", WOOD, collision=False)
    shape = sc.add_sub("BoxShape3D", {"size": "Vector3(3, 1.2, 0.15)"})
    sc.node("Collision", "CollisionShape3D", ".", {"transform": tf(0, 0.6, 0), "shape": 'SubResource("%s")' % shape})
    sc.save(os.path.join(OUT, "fence.tscn"))

# ---------------- Trench segment (10 m, front = -Z), in die Erde eingelassen ----------------
# Das Gelände (tools/scene_gen/terrain_gen.py, carve_trench) wird unter dem Segment
# ausgehoben; diese Szene liefert Sohle, senkrechte Wände mit Brettern, Brustwehr und
# eine Rampe nach hinten. Sohle y = -1.2, Brustwehr +0.3 (Augenhöhe stehend +0.4).
FLOOR_Y = -1.2
# Hellere Farben, damit Gräben von oben gut zu erkennen sind: frischer Lehm-Aushub, helles Holz
T_EARTH = (0.4, 0.32, 0.23); T_DIRT = (0.34, 0.27, 0.2); T_WOOD = (0.46, 0.35, 0.23); T_SPOIL = (0.52, 0.43, 0.3)
def trench():
    sc = Scene()
    sc.grime_params = {'dirt_height': 0.3, 'grime_amount': 0.35, 'brightness': 0.95, 'saturation': 0.75}
    sc.node("Trench", "Node3D", groups=["trenches"])
    sc.node("Earthworks", "StaticBody3D", ".")
    # Sohle 1,6 m breit (z -0.8 .. 0.8)
    sc.box("Floor", "Earthworks", (10.0, 0.2, 1.6), (0, FLOOR_Y - 0.1, 0), "tdirt", T_DIRT)
    # Vordere Wand bis zur Brustwehr (+0.3), hintere Wand bis +0.1, mit Lücke für die Rampe
    sc.box("FrontWall", "Earthworks", (10.0, 1.7, 1.4), (0, -0.55, -1.5), "tearth", T_EARTH)
    sc.box("BackWallL", "Earthworks", (4.2, 1.5, 1.4), (-2.9, -0.65, 1.5), "tearth", T_EARTH)
    sc.box("BackWallR", "Earthworks", (4.2, 1.5, 1.4), (2.9, -0.65, 1.5), "tearth", T_EARTH)
    # Rampe nach hinten: von (z 0.8, y -1.2) bis (z 4.0, y 0), etwa 21 Grad
    ang = math.atan2(1.2, 3.2)
    ca, sa = math.cos(-ang), math.sin(-ang)
    cy = -0.6 - 0.15 * math.cos(ang); cz = 2.4 + 0.15 * math.sin(ang)
    rx = "Transform3D(1, 0, 0, 0, %s, %s, 0, %s, %s, 0, %s, %s)" % (f(ca), f(-sa), f(sa), f(ca), f(cy), f(cz))
    ramp_mesh = sc.add_sub("BoxMesh", {"material": 'SubResource("%s")' % sc.mat("tdirt", T_DIRT), "size": "Vector3(1.6, 0.3, 3.5)"})
    ramp_shape = sc.add_sub("BoxShape3D", {"size": "Vector3(1.6, 0.3, 3.5)"})
    sc.node("RampMesh", "MeshInstance3D", "Earthworks", {"transform": rx, "mesh": 'SubResource("%s")' % ramp_mesh})
    sc.node("RampCol", "CollisionShape3D", "Earthworks", {"transform": rx, "shape": 'SubResource("%s")' % ramp_shape})
    for side, x in (("L", -1.4), ("R", 1.4)):
        sc.box("RampWall" + side, "Earthworks", (1.2, 1.45, 1.8), (x, -0.675, 3.1), "tearth", T_EARTH)
    # Bretter an den Innenwänden und Laufroste (nur Optik)
    sc.box("PlanksFront", "Earthworks", (10.0, 1.3, 0.06), (0, FLOOR_Y + 0.65, -0.83), "twood", T_WOOD, collision=False)
    sc.box("PlanksBackL", "Earthworks", (4.2, 1.1, 0.06), (-2.9, FLOOR_Y + 0.55, 0.83), "twood", T_WOOD, collision=False)
    sc.box("PlanksBackR", "Earthworks", (4.2, 1.1, 0.06), (2.9, FLOOR_Y + 0.55, 0.83), "twood", T_WOOD, collision=False)
    for i in range(6):
        x = -5.0 + i * 2.0
        sc.box("PostF%d" % i, "Earthworks", (0.12, 1.5, 0.12), (x + 0.06, FLOOR_Y + 0.75, -0.78), "twood", T_WOOD, collision=False)
    for i in range(9):
        sc.box("Duckboard%d" % i, "Earthworks", (0.9, 0.04, 1.1), (-4.4 + i * 1.1, FLOOR_Y + 0.02, 0), "twood", T_WOOD, collision=False)
    # Sandsack-Reihe auf der Brustwehr (Optik, flach, Brustwehr bleibt unter +0.4)
    sc.box("Spoil", "Earthworks", (10.0, 0.08, 1.2), (0, 0.33, -1.5), "spoil", T_SPOIL, collision=False)
    sc.box("SpoilBack", "Earthworks", (10.0, 0.04, 0.5), (0, 0.12, 1.95), "spoil", T_SPOIL, collision=False)
    sc.node("CoverPoints", "Node3D", ".")
    for i in range(7):
        cover(sc, "Pos%d" % i, "CoverPoints", -4.5 + i * 1.5, FLOOR_Y, -0.45, 0, -1, 1, 0.9)
    sc.save(os.path.join(OUT, "trench.tscn"))

# ---------------- Sandbag wall (3 m, front = -Z) ----------------
def sandbags():
    sc = Scene()
    sc.grime_params = {'grime_amount': 0.5}
    sc.node("Sandbags", "StaticBody3D", groups=["sandbags"])
    for row in range(3):
        n = 5 if row < 2 else 4
        off = 0.0 if row % 2 == 0 else 0.0
        width = 0.58
        start = -(n - 1) * 0.6 / 2
        for k in range(n):
            x = start + k * 0.6 + (0.3 if row == 1 else 0) - (0.15 if row == 1 else 0)
            sc.box("Bag%d_%d" % (row, k), ".", (width, 0.3, 0.55), (x, 0.15 + row * 0.3, 0), "bag", BAG,
                   collision=False, rot=(4 if (row + k) % 2 else -4))
    shape = sc.add_sub("BoxShape3D", {"size": "Vector3(3, 0.9, 0.6)"})
    sc.node("Collision", "CollisionShape3D", ".", {"transform": tf(0, 0.45, 0), "shape": 'SubResource("%s")' % shape})
    sc.node("CoverPoints", "Node3D", ".")
    for i, x in enumerate((-1.0, 0.0, 1.0)):
        cover(sc, "Pos%d" % i, "CoverPoints", x, 0.0, 0.65, 0, -1, 0, 0.7)
    sc.save(os.path.join(OUT, "sandbags.tscn"))

house(); tree(); fence(); trench(); sandbags()
print("prefabs ok")
