import sys, os, random, math
sys.path.insert(0, os.path.dirname(__file__))
from scene import *
import terrain_gen
ROOT = sys.argv[1]
rng = random.Random(1944)

# ---------------- Camera rig ----------------
cam = Scene()
cs = cam.add_ext("Script", "res://scripts/camera/rts_camera.gd")
cam.node("RTSCamera", "Node3D", props={"script": 'ExtResource("%s")' % cs})
cam.node("Pivot", "Node3D", ".")
cam.node("Camera3D", "Camera3D", "Pivot", {"transform": tf(0, 0, 60), "fov": "50.0", "near": "0.1", "far": "2000.0", "current": "true"})
cam.save(os.path.join(ROOT, "scenes/camera/rts_camera.tscn"))

# ---------------- Test map ----------------
sc = Scene()
E = lambda n: sc.add_ext("PackedScene", "res://scenes/environment/%s.tscn" % n)
house, tree, fence, trench, bags = E("house"), E("tree"), E("fence"), E("trench"), E("sandbags")
camscene = sc.add_ext("PackedScene", "res://scenes/camera/rts_camera.tscn")
dbg = sc.add_ext("Script", "res://scripts/debug/debug_tools.gd")
helpscript = sc.add_ext("Script", "res://scripts/ui/help_panel.gd")

# Licht und Stimmung liegen in eigenen Dateien unter assets/ (Graphics-Modelling).
env = sc.add_ext("Environment", "res://assets/environment/world_environment.tres")
terrain_mat = sc.add_ext("Material", "res://assets/materials/terrain.tres")

sc.node("TestMap", "Node3D")
sc.node("WorldEnvironment", "WorldEnvironment", ".", {"environment": 'ExtResource("%s")' % env})
sc.node("Sun", "DirectionalLight3D", ".", {
    "transform": "Transform3D(0.8762, -0.3098, 0.3692, 0, 0.766, 0.6428, -0.4819, -0.5632, 0.6712, 0, 50, 0)",
    "light_color": color(0.95, 0.93, 0.88), "light_energy": "1.15", "light_angular_distance": "2.0",
    "shadow_enabled": "true", "shadow_opacity": "0.8", "shadow_blur": "1.2", "directional_shadow_blend_splits": "true",
    "directional_shadow_max_distance": "250.0"})

# Navigation region: everything static under it is used to bake the walkable area
navmesh = sc.add_sub("NavigationMesh", {
    "geometry_parsed_geometry_type": "1",      # static colliders
    "geometry_collision_mask": "5",            # layer 1 (world) + layer 3 (destructibles)
    "cell_size": "0.25", "cell_height": "0.25",
    "agent_height": "1.75", "agent_radius": "0.3",
    "agent_max_climb": "0.3", "agent_max_slope": "40.0"})
navscript = sc.add_ext("Script", "res://scripts/world/nav_region.gd")
sc.node("Navigation", "NavigationRegion3D", ".", {"navigation_mesh": 'SubResource("%s")' % navmesh, "script": 'ExtResource("%s")' % navscript})

# ---------------- Gelände (Höhen, Krater, Gräben, Farbmasken) ----------------
SIZE = 1000.0
T = terrain_gen.Terrain(SIZE)
houses = [(-18, -12, 90), (16, -14, -90), (-16, 14, 90), (17, 13, -90), (-40, -4, 0), (40, 2, 180),   # Dorf Mitte
          (238, -270, 90), (262, -268, -90), (238, -240, 90), (262, -238, -90),                     # Weiler Nordost
          (-262, 240, 90), (-238, 238, -90), (-262, 212, 90), (-238, 214, -90)]                     # Weiler Südwest
trench_lines = {
    "PlayerTrench": [(-20 + i * 10, 150, 0) for i in range(5)],
    "EnemyTrench": [(-20 + i * 10, -160, 180) for i in range(5)],
    "EnemyTrenchNorth": [(230 + i * 10, -330, 180) for i in range(5)],
}
FINE = [(-30, 30, 120, 180), (-30, 30, -190, -130), (220, 280, -360, -300)]   # 1-m-Kacheln an den Gräben
FLAT = [(-60, 60, -35, 35), (210, 290, -370, -210), (-290, -210, 190, 300),     # Dorf, Weiler (mit Graben)
        (-7, 7, -500, 500), (-450, 450, -6, 6), (-7, 257, -256, -244), (243, 257, -256, 6), (-257, -243, -6, 262),  # Straßen
        (-60, 60, 385, 485), (-60, 60, -485, -385),                              # Spawnzonen
        (-42, 42, 108, 192), (-42, 42, -202, -118)]                              # Grabenzonen
RIDGES = [(-390, 0, 800, 45, 13, 90), (360, -260, 260, 60, 10, 30), (-180, 380, 300, 50, 7, 0), (150, 330, 260, 40, 6, 120)]
T.hills(FLAT, RIDGES)
T.fine_rects = FINE
# Wege und Felder als Farbmasken
for r in [(-3, 3, -500, 500), (-450, 450, -2.5, 2.5), (0, 250, -252.5, -247.5), (247, 253, -250, 0), (-253, -247, 0, 260)]:
    T.paint_rect("road", *r)
FIELDS = [(-150, -60, 30, 120), (60, 160, 40, 110), (40, 140, -120, -50), (-160, -80, -140, -60),
          (170, 235, -200, -140), (-200, -140, 150, 210), (-120, -30, 250, 330), (40, 150, 280, 360), (300, 420, -420, -330)]
for r in FIELDS:
    T.paint_rect("field", *r)
# Krater
crng = random.Random(1943)
def near_trench(x, z, pad):
    for line in trench_lines.values():
        for (tx, tz, _r) in line:
            if abs(x - tx) < 5 + pad and abs(z - tz) < 4 + pad:
                return True
    return False
def crater_ok(x, z, r):
    if near_trench(x, z, r + 6): return False
    if abs(z) > 380 and abs(x) < 70: return False                         # Spawnzonen
    for (hx, hz, _) in houses:
        if abs(x - hx) < 9 + r and abs(z - hz) < 9 + r: return False
    for (cx, cz, cr, _) in T.craters:
        if (x - cx) ** 2 + (z - cz) ** 2 < (r + cr + 1.0) ** 2: return False
    return True
def place_craters(count, rmin, rmax, x0, x1, z0, z1):
    tries = 0
    while count > 0 and tries < 5000:
        tries += 1
        r = crng.uniform(rmin, rmax); x = crng.uniform(x0, x1); z = crng.uniform(z0, z1)
        if crater_ok(x, z, r):
            T.add_crater(x, z, r, r * crng.uniform(0.2, 0.28)); count -= 1
place_craters(45, 3.0, 4.5, -380, 380, -145, 135)    # Artillerie im Niemandsland
place_craters(130, 1.8, 2.6, -400, 400, -150, 140)   # Mörser im Niemandsland
place_craters(15, 1.8, 2.6, -60, 60, -35, 35)        # Mörser im Dorf
place_craters(25, 1.8, 2.6, 200, 300, -380, -200)    # um den Nordost-Weiler
place_craters(25, 2.5, 4.0, -460, 460, -460, 460)    # vereinzelt
for line in trench_lines.values():
    for (x, z, r) in line:
        T.carve_trench(x, z, r)
terrain_files = T.save(os.path.join(ROOT, "assets/terrain"), "test_map_terrain")
H = T.height_at

terrain_script = sc.add_ext("Script", "res://scripts/graphics/terrain.gd")
terrain_data = sc.add_ext("Resource", "res://assets/terrain/" + terrain_files[0])
patch_refs = ", ".join('ExtResource("%s")' % sc.add_ext("Resource", "res://assets/terrain/" + fn) for fn in terrain_files[1:])
sc.node("Ground", "StaticBody3D", "Navigation", {"script": 'ExtResource("%s")' % terrain_script,
    "data": 'ExtResource("%s")' % terrain_data, "patches": "Array[ExtResource(\"%s\")]([%s])" % (sc.add_ext("Script", "res://scripts/graphics/terrain_data.gd"), patch_refs),
    "material": 'ExtResource("%s")' % terrain_mat}, groups=["ground"])

# Häuser
sc.node("Village", "Node3D", "Navigation")
for i, (x, z, r) in enumerate(houses):
    sc.node("House%d" % i, None, "Navigation/Village", {"transform": tf(x, H(x, z), z, r)}, instance=house)

# Zäune: entlang der Straßen in den Dörfern und um Gärten
sc.node("Fences", "Node3D", "Navigation")
n = 0
def fence_line(x0, z0, x1, z1, gap_prob=0.12):
    global n
    length = math.hypot(x1 - x0, z1 - z0); steps = int(length // 3)
    rot = math.degrees(math.atan2(-(z1 - z0), (x1 - x0)))
    for k in range(steps + 1):
        t = k / max(steps, 1)
        x = x0 + (x1 - x0) * t; z = z0 + (z1 - z0) * t
        if rng.random() > gap_prob and not T.crater_at(x, z, 1.0):
            sc.node("Fence%d" % n, None, "Navigation/Fences", {"transform": tf(x, H(x, z), z, rot + rng.uniform(-3, 3))}, instance=fence); n += 1
for side in (-5.5, 5.5):
    fence_line(side, -45, side, -6); fence_line(side, 6, side, 45)
    fence_line(250 + side, -290, 250 + side, -215)
    fence_line(-250 + side, 195, -250 + side, 262)
for (hx, hz, r) in houses:
    if 30 < abs(hx) < 50: continue                     # Häuser am Dorfrand ohne Garten
    road_x = 0 if abs(hx) < 100 else (250 if hx > 0 else -250)
    gx = hx + (-9 if hx < road_x else 9)
    fence_line(gx, hz - 6, gx, hz + 6, 0.2)

# Gräben: Spieler im Süden (schaut nach Norden), Gegner im Norden (schaut nach Süden)
sc.node("Fortifications", "Node3D", "Navigation")
for name, line in trench_lines.items():
    for i, (x, z, r) in enumerate(line):
        sc.node("%s%d" % (name, i), None, "Navigation/Fortifications", {"transform": tf(x, 0, z, r)}, instance=trench)
bag_spots = [(-8, 28, 0), (8, 30, 0), (-25, -30, 180), (25, -32, 180), (3, -6, 180), (-3, 6, 0),
             (245, -215, 180), (255, -290, 180), (-245, 270, 0), (-255, 190, 0), (-60, 140, 0), (60, 142, 0), (-55, -150, 180), (55, -152, 180)]
for i, (x, z, r) in enumerate(bag_spots):
    sc.node("Sandbags%d" % i, None, "Navigation/Fortifications", {"transform": tf(x, H(x, z), z, r)}, instance=bags)

# Bäume: Wälder, Baumreihen, einzelne Bäume
sc.node("Trees", "Node3D", "Navigation")
placed = []
from collections import defaultdict
grid = defaultdict(list)
def free(x, z):
    if abs(x) > 490 or abs(z) > 490: return False
    if abs(x) < 9: return False                                           # Straße Nord-Süd
    if abs(z) < 6 and abs(x) < 455: return False                          # Straße Ost-West
    if abs(z + 250) < 6 and 0 < x < 256: return False
    if abs(x - 250) < 7 and -256 < z < 6: return False
    if abs(x + 250) < 7 and -6 < z < 266: return False
    for (hx, hz, _) in houses:
        if abs(x - hx) < 10 and abs(z - hz) < 10: return False
    if near_trench(x, z, 6): return False
    if abs(z) > 380 and abs(x) < 70: return False
    for (x0, x1, z0, z1) in FIELDS:
        if x0 < x < x1 and z0 < z < z1: return False
    if T.crater_at(x, z): return False
    gx, gz = int(x // 4), int(z // 4)
    for dx in (-1, 0, 1):
        for dz in (-1, 0, 1):
            for (px, pz) in grid[(gx + dx, gz + dz)]:
                if (px - x) ** 2 + (pz - z) ** 2 < 9: return False
    return True
def add_tree(x, z):
    if not free(x, z): return
    placed.append((x, z)); grid[(int(x // 4), int(z // 4))].append((x, z))
    s = rng.uniform(0.8, 1.35)
    sc.node("Tree%d" % len(placed), None, "Navigation/Trees", {"transform": tf(x, H(x, z) - 0.15, z, rng.uniform(0, 360), (s, s * rng.uniform(0.9, 1.15), s))}, instance=tree)
def forest(x0, x1, z0, z1, count):
    for _ in range(count):
        add_tree(rng.uniform(x0, x1), rng.uniform(z0, z1))
forest(-480, -300, -420, 380, 420)    # großer Wald im Westen auf dem Höhenzug
forest(300, 480, -120, 260, 190)      # Wald im Osten
forest(-260, -90, -470, -310, 90)     # Wald im Norden
forest(140, 300, 150, 300, 70)        # Wäldchen im Südosten
forest(60, 200, -440, -330, 60)       # Wäldchen bei den Feldern im Norden
forest(-120, -40, -95, -45, 25)       # Gehölz im Niemandsland
forest(70, 130, 170, 230, 25)         # Gehölz vor der Spielerstellung
for k in range(60):                   # Baumreihe an der Ost-West-Straße
    add_tree(-200 + k * 7 + rng.uniform(-1, 1), 10 + rng.uniform(-1, 1))
for k in range(30):                   # Baumreihe an der Straße zum Nordost-Weiler
    add_tree(256 + 5 + rng.uniform(-1, 1), -240 + k * 8 + rng.uniform(-1, 1))
for k in range(50):                   # einzelne Bäume
    add_tree(rng.uniform(-480, 480), rng.uniform(-480, 480))

# Stimmung: Rauchsäulen und Farbkorrektur über das ganze Bild
smoke = sc.add_ext("PackedScene", "res://scenes/environment/smoke_column.tscn")
postfx = sc.add_ext("PackedScene", "res://scenes/environment/post_fx.tscn")
sc.node("Atmosphere", "Node3D", ".")
for name, x, z, s_ in (("SmokeHouse1", 16, -14, 1.0), ("SmokeHouse5", 40, 2, 1.0), ("SmokeHamletNE", 262, -268, 1.2),
                       ("SmokeFar1", 110, -180, 1.6), ("SmokeFar2", -320, -60, 1.8), ("SmokeFar3", 380, 60, 1.6)):
    sc.node(name, None, "Atmosphere", {"transform": tf(x, H(x, z) + 2, z, 0, (s_, s_, s_))}, instance=smoke)
sc.node("PostFX", None, ".", instance=postfx)

# Randfläche rund um das Gelände bis zum Horizont (nur Optik, keine Kollision)
outer_mat = sc.add_ext("Material", "res://assets/materials/terrain_outer.tres")
sc.node("OuterGround", "Node3D", ".")
for name, sx, sz, x, z in (("North", 5000, 2000, 0, -1500), ("South", 5000, 2000, 0, 1500),
                           ("West", 2000, 1000, -1500, 0), ("East", 2000, 1000, 1500, 0)):
    pm = sc.add_sub("PlaneMesh", {"material": 'ExtResource("%s")' % outer_mat, "size": "Vector2(%s, %s)" % (f(sx), f(sz))})
    sc.node(name, "MeshInstance3D", "OuterGround", {"transform": tf(x, 0, z), "mesh": 'SubResource("%s")' % pm, "cast_shadow": "0"})

# Deckungspunkte in großen Kratern: am inneren Hang, einer schaut nach Norden, einer nach Süden
cp_script = sc.add_ext("Script", "res://scripts/world/cover_point.gd")
sc.node("Craters", "Node3D", ".")
k = 0
for (cx, cz, r, d) in T.craters:
    if r < 2.5: continue
    for (dz, rot) in ((-0.7 * r, 0), (0.7 * r, 180)):
        x, z = cx, cz + dz
        sc.node("Cover%d" % k, "Marker3D", "Craters", {"transform": tf(x, H(x, z), z, rot),
            "script": 'ExtResource("%s")' % cp_script, "cover_type": "0", "protection": "0.5"})
        k += 1

# Startpunkte für GameSetup (lokale -Z zeigt zum Feind)
sc.node("SpawnPoints", "Node3D", ".")
for name, x, z, r in (("PlayerSquad1", -15, 430, 0), ("PlayerSquad2", 15, 430, 0),
                      ("EnemySquad1", -15, -430, 180), ("EnemySquad2", 15, -430, 180),
                      ("EnemyPosition1", -10, -160, 180), ("EnemyPosition2", 10, -160, 180)):
    y = H(x, z) if not name.startswith("EnemyPosition") else -1.2
    sc.node(name, "Marker3D", "SpawnPoints", {"transform": tf(x, y, z, r)})

# Camera
sc.node("RTSCamera", None, ".", {"transform": tf(0, 0, 440), "map_half_extent": "Vector2(500, 500)"}, instance=camscene)

# Units + game logic
sc.node("Units", "Node3D", ".")
setup = sc.add_ext("Script", "res://scripts/core/game_setup.gd")
pc = sc.add_ext("Script", "res://scripts/player/player_controller.gd")
selbox = sc.add_ext("Script", "res://scripts/ui/selection_box.gd")
sqpanel = sc.add_ext("Script", "res://scripts/ui/squad_panel.gd")

# HUD
sc.node("HUD", "CanvasLayer", ".")
sc.node("SelectionBox", "Control", "HUD", {"anchors_preset": "15", "anchor_right": "1.0", "anchor_bottom": "1.0",
    "grow_horizontal": "2", "grow_vertical": "2", "mouse_filter": "2", "script": 'ExtResource("%s")' % selbox})
sc.node("Help", "PanelContainer", "HUD", {"offset_left": "12.0", "offset_top": "12.0", "offset_right": "400.0", "offset_bottom": "200.0", "mouse_filter": "2", "script": 'ExtResource("%s")' % helpscript})
help_text = ("Kamera\\n"
             "  WASD / Pfeiltasten / Bildschirmrand: verschieben (Shift = schneller)\\n"
             "  Q / E oder mittlere Maustaste: drehen und neigen,  Mausrad: zoomen\\n\\n"
             "Trupps\\n"
             "  Linksklick auf Soldat oder Rahmen ziehen: Trupp wählen (Shift = dazu)\\n"
             "  1 / 2: Trupp wählen\\n"
             "  Rechtsklick: hingehen, Deckung in der Nähe wird automatisch besetzt\\n"
             "  Rechte Maustaste ziehen: Blickrichtung festlegen\\n"
             "  Alt + Rechtsklick: ohne Deckung, nur Formation\\n"
             "  V / C / X: stehen / hocken / liegen\\n\\n"
             "Kampf\\n"
             "  Soldaten schießen selbst auf sichtbare Gegner in Reichweite\\n"
             "  Rechtsklick auf Gegner: Feuer auf diesen Trupp konzentrieren\\n"
             "  H: Feuer halten ein/aus (zum Anschleichen)\\n\\n"
             "Test\\n"
             "  Strg + Linksklick auf Baum/Zaun: umwerfen\\n"
             "  F1: diese Hilfe ein-/ausblenden")
# Den Hilfetext pflegt Gameplay-Logic direkt in der Szene: vorhandenen Text übernehmen.
import re as _re
_old = os.path.join(ROOT, "scenes/maps/test_map.tscn")
if os.path.exists(_old):
    _m = _re.search(r'\[node name="Label" type="Label" parent="HUD/Help"\]\ntext = "((?:[^"\\]|\\.)*)"', open(_old, encoding="utf-8").read())
    if _m:
        help_text = _m.group(1)
sc.node("Label", "Label", "HUD/Help", {"text": '"%s"' % help_text})
sc.node("SquadPanel", "HBoxContainer", "HUD", {"anchors_preset": "2", "anchor_top": "1.0", "anchor_bottom": "1.0",
    "offset_left": "12.0", "offset_top": "-56.0", "offset_right": "600.0", "offset_bottom": "-12.0",
    "grow_vertical": "0", "mouse_filter": "2", "script": 'ExtResource("%s")' % sqpanel, "controller_path": 'NodePath("../../PlayerController")'})
sc.node("Status", "Label", "HUD", {"anchors_preset": "5", "anchor_left": "0.5", "anchor_right": "0.5",
    "offset_left": "-200.0", "offset_top": "16.0", "offset_right": "200.0", "offset_bottom": "48.0",
    "grow_horizontal": "2", "horizontal_alignment": "1", "text": '""'})

sc.node("PlayerController", "Node", ".", {"script": 'ExtResource("%s")' % pc, "selection_box_path": 'NodePath("../HUD/SelectionBox")'})
sc.node("GameSetup", "Node", ".", {"script": 'ExtResource("%s")' % setup, "units_root_path": 'NodePath("../Units")',
    "nav_region_path": 'NodePath("../Navigation")', "status_label_path": 'NodePath("../HUD/Status")'})
sc.node("DebugTools", "Node", ".", {"script": 'ExtResource("%s")' % dbg})

sc.save(os.path.join(ROOT, "scenes/maps/test_map.tscn"))
print("trees", len(placed), "fences", n)
