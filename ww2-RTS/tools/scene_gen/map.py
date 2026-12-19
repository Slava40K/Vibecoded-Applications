import sys, os, random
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
SIZE = 400.0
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
houses = [(-18, -12, 90), (16, -14, -90), (-16, 14, 90), (17, 13, -90), (-40, -4, 0), (40, 2, 180)]
player_trenches = [(-20 + i * 10, 75, 0) for i in range(5)]
enemy_trenches = [(-20 + i * 10, -80, 180) for i in range(5)]
T = terrain_gen.Terrain()
FLAT = [(-55, 55, -30, 30),        # Dorf
        (-7, 7, -200, 200),        # Straße Nord-Süd
        (-75, 95, -6, 6),          # Straße Ost-West
        (-40, 40, 155, 200),       # Spawn Spieler
        (-40, 40, -108, -68),      # Spawn Gegner und Gegnergraben
        (-36, 36, 66, 86)]         # Spielergraben
T.hills(FLAT)
# Wege und Felder als Farbmasken
T.paint_rect("road", -3, 3, -200, 200)
T.paint_rect("road", -70, 90, -2.5, 2.5)
T.paint_rect("field", -70, -20, 20, 90)
T.paint_rect("field", 30, 90, 37.5, 82.5)
T.paint_rect("field", 15, 85, -80, -40)
# Krater: Artillerie (groß) und Mörser (klein), vor allem im Niemandsland
crng = random.Random(1943)
def crater_ok(x, z, r):
    # Eben auf y = 0 bleiben Dorf, Straßen, Spawnzonen und Grabenlinien (alle Rechtecke in FLAT).
    # Ein Krater reicht mit Randwulst bis 1,5 r; dazu 1 m Abstand wegen des 1-m-Rasters.
    reach = 1.5 * r + 1.0
    for (x0, x1, z0, z1) in FLAT:
        if x0 - reach < x < x1 + reach and z0 - reach < z < z1 + reach: return False
    if abs(z - 75) < 8 + r or abs(z + 80) < 8 + r: return False          # Grabenlinien
    if z > 150 or (-110 < z < -66 and abs(x) < 45): return False         # Spawnzonen
    for (hx, hz, _) in houses:
        if abs(x - hx) < 9 + r and abs(z - hz) < 9 + r: return False
    for (cx, cz, cr, _) in T.craters:
        if (x - cx) ** 2 + (z - cz) ** 2 < (r + cr + 1.0) ** 2: return False
    return True
def place_craters(count, rmin, rmax, x0, x1, z0, z1):
    tries = 0
    while count > 0 and tries < 2000:
        tries += 1
        r = crng.uniform(rmin, rmax); x = crng.uniform(x0, x1); z = crng.uniform(z0, z1)
        if not crater_ok(x, z, r): continue
        depth = r * crng.uniform(0.2, 0.28)
        # Große Krater bekommen Deckungspunkte am Nord- und Südhang. An einem steilen Hang läge
        # der talseitige Punkt tiefer als die Kratermitte und hätte keinen Rand vor sich.
        if r >= 2.5 and abs(T.height_at(x, z - 0.7 * r) - T.height_at(x, z + 0.7 * r)) > 0.3 * depth: continue
        T.add_crater(x, z, r, depth); count -= 1
place_craters(12, 3.0, 4.5, -60, 70, -65, 62)    # Artillerie im Niemandsland
place_craters(30, 1.4, 2.2, -70, 80, -70, 68)    # Mörser im Niemandsland
place_craters(8, 1.4, 2.2, -75, 75, -48, 48)     # Mörser rund um das Dorf (das Dorf selbst bleibt eben)
place_craters(6, 2.5, 4.0, -165, 160, -165, 140) # vereinzelt im Rest der Karte
for (x, z, r) in player_trenches + enemy_trenches:
    T.carve_trench(x, z, r)
T.check(FLAT[:3], player_trenches + enemy_trenches)   # Hänge ≤ 40°, Dorf und Straßen eben
T.save(os.path.join(ROOT, "assets/terrain/test_map_terrain.tres"))
H = T.height_at

terrain_script = sc.add_ext("Script", "res://scripts/graphics/terrain.gd")
terrain_data = sc.add_ext("Resource", "res://assets/terrain/test_map_terrain.tres")
sc.node("Ground", "StaticBody3D", "Navigation", {"script": 'ExtResource("%s")' % terrain_script,
    "data": 'ExtResource("%s")' % terrain_data, "material": 'ExtResource("%s")' % terrain_mat}, groups=["ground"])

# Village
sc.node("Village", "Node3D", "Navigation")
for i, (x, z, r) in enumerate(houses):
    sc.node("House%d" % i, None, "Navigation/Village", {"transform": tf(x, H(x, z), z, r)}, instance=house)

# Fences: along the main road and around gardens
sc.node("Fences", "Node3D", "Navigation")
n = 0
for side in (-5.5, 5.5):
    z = -45.0
    while z <= 45.0:
        if not (-5 < z < 5) and rng.random() > 0.12:   # gap at crossroads, random gaps
            sc.node("Fence%d" % n, None, "Navigation/Fences", {"transform": tf(side, H(side, z), z, 90 + rng.uniform(-3, 3))}, instance=fence); n += 1
        z += 3.0
for (hx, hz, r) in houses[:4]:
    # small garden fence behind each house (away from road)
    gx = hx + (-9 if hx < 0 else 9)
    for k in range(-2, 3):
        sc.node("Fence%d" % n, None, "Navigation/Fences", {"transform": tf(gx, H(gx, hz + k * 3), hz + k * 3, 90)}, instance=fence); n += 1

# Trench lines: player south (faces north), enemy north (faces south)
sc.node("Fortifications", "Node3D", "Navigation")
for i, (x, z, r) in enumerate(player_trenches):
    sc.node("PlayerTrench%d" % i, None, "Navigation/Fortifications", {"transform": tf(x, 0, z, r)}, instance=trench)
for i, (x, z, r) in enumerate(enemy_trenches):
    sc.node("EnemyTrench%d" % i, None, "Navigation/Fortifications", {"transform": tf(x, 0, z, r)}, instance=trench)
bag_spots = [(-8, 28, 0), (8, 30, 0), (-25, -30, 180), (25, -32, 180), (3, -6, 180), (-3, 6, 0)]
for i, (x, z, r) in enumerate(bag_spots):
    sc.node("Sandbags%d" % i, None, "Navigation/Fortifications", {"transform": tf(x, H(x, z), z, r)}, instance=bags)

# Trees: two woods + tree lines
sc.node("Trees", "Node3D", "Navigation")
placed = []
def free(x, z):
    if abs(x) < 8: return False                      # road
    if abs(z) < 5 and -70 < x < 90: return False      # east-west road
    for (hx, hz, _) in houses:
        if abs(x - hx) < 9 and abs(z - hz) < 9: return False
    if -30 < x < 30 and (70 < z < 80 or -85 < z < -75): return False  # trenches
    if T.crater_at(x, z): return False
    for (px, pz) in placed:
        if (px - x) ** 2 + (pz - z) ** 2 < 9: return False
    return True
def add_tree(x, z):
    if not free(x, z): return
    placed.append((x, z))
    s = rng.uniform(0.8, 1.3)
    sc.node("Tree%d" % len(placed), None, "Navigation/Trees", {"transform": tf(x, H(x, z) - 0.15, z, rng.uniform(0, 360), (s, s * rng.uniform(0.9, 1.15), s))}, instance=tree)
for _ in range(140):   # west forest
    add_tree(rng.uniform(-170, -75), rng.uniform(-120, 110))
for _ in range(60):    # north-east wood
    add_tree(rng.uniform(70, 140), rng.uniform(-110, -20))
for k in range(25):    # tree line along the east-west road
    add_tree(-60 + k * 6 + rng.uniform(-1, 1), 9 + rng.uniform(-1, 1))
for k in range(12):    # scattered
    add_tree(rng.uniform(-60, 160), rng.uniform(-170, 170))

# Stimmung: Rauchsäulen und Farbkorrektur über das ganze Bild
smoke = sc.add_ext("PackedScene", "res://scenes/environment/smoke_column.tscn")
postfx = sc.add_ext("PackedScene", "res://scenes/environment/post_fx.tscn")
sc.node("Atmosphere", "Node3D", ".")
sc.node("SmokeHouse1", None, "Atmosphere", {"transform": tf(16, H(16, -14) + 2, -14)}, instance=smoke)
sc.node("SmokeHouse5", None, "Atmosphere", {"transform": tf(40, H(40, 2) + 2, 2)}, instance=smoke)
sc.node("SmokeFar", None, "Atmosphere", {"transform": tf(110, H(110, -150), -150, 0, (1.6, 1.6, 1.6))}, instance=smoke)
sc.node("PostFX", None, ".", instance=postfx)

# Randfläche rund um das 400-m-Gelände bis zum Horizont (nur Optik, keine Kollision)
outer_mat = sc.add_ext("Material", "res://assets/materials/terrain_outer.tres")
sc.node("OuterGround", "Node3D", ".")
for name, sx, sz, x, z in (("North", 3400, 1500, 0, -950), ("South", 3400, 1500, 0, 950),
                           ("West", 1500, 400, -950, 0), ("East", 1500, 400, 950, 0)):
    pm = sc.add_sub("PlaneMesh", {"material": 'ExtResource("%s")' % outer_mat, "size": "Vector2(%s, %s)" % (f(sx), f(sz))})
    sc.node(name, "MeshInstance3D", "OuterGround", {"transform": tf(x, 0, z), "mesh": 'SubResource("%s")' % pm, "cast_shadow": "0"})

# Deckungspunkte in großen Kratern: am inneren Hang, einer schaut nach Norden, einer nach Süden
cp_script = sc.add_ext("Script", "res://scripts/world/cover_point.gd")
sc.node("Craters", "Node3D", ".")
k = 0
for (cx, cz, r, d) in T.craters:
    if r < 2.5: continue
    assert H(cx, cz) < min(H(cx, cz - 0.7 * r), H(cx, cz + 0.7 * r)), "Krater (%.0f, %.0f) liegt zu schräg für Deckungspunkte" % (cx, cz)
    for (dz, rot) in ((-0.7 * r, 0), (0.7 * r, 180)):
        x, z = cx, cz + dz
        sc.node("Cover%d" % k, "Marker3D", "Craters", {"transform": tf(x, H(x, z), z, rot),
            "script": 'ExtResource("%s")' % cp_script, "cover_type": "0", "protection": "0.5"})
        k += 1

# Camera
sc.node("RTSCamera", None, ".", {"transform": tf(0, 0, 160)}, instance=camscene)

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
