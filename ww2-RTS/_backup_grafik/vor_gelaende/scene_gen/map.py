import sys, os, random
sys.path.insert(0, os.path.dirname(__file__))
from scene import *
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
grass = sc.add_ext("Material", "res://assets/materials/ground_grass.tres")
road = sc.add_ext("Material", "res://assets/materials/ground_road.tres")
field = sc.add_ext("Material", "res://assets/materials/ground_field.tres")

sc.node("TestMap", "Node3D")
sc.node("WorldEnvironment", "WorldEnvironment", ".", {"environment": 'ExtResource("%s")' % env})
sc.node("Sun", "DirectionalLight3D", ".", {
    "transform": "Transform3D(0.8762, -0.3098, 0.3692, 0, 0.766, 0.6428, -0.4819, -0.5632, 0.6712, 0, 50, 0)",
    "light_color": color(0.86, 0.87, 0.88), "light_energy": "0.8", "light_angular_distance": "2.0",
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

# Ground
gm = sc.add_sub("PlaneMesh", {"material": 'ExtResource("%s")' % grass, "size": "Vector2(%s, %s)" % (f(SIZE), f(SIZE))})
gs = sc.add_sub("BoxShape3D", {"size": "Vector3(%s, 1, %s)" % (f(SIZE), f(SIZE))})
sc.node("Ground", "StaticBody3D", "Navigation", groups=["ground"])
sc.node("Mesh", "MeshInstance3D", "Navigation/Ground", {"cast_shadow": "0", "mesh": 'SubResource("%s")' % gm})
sc.node("Collision", "CollisionShape3D", "Navigation/Ground", {"transform": tf(0, -0.5, 0), "shape": 'SubResource("%s")' % gs})

# Roads and fields (visual only, slightly above ground)
sc.node("Decals", "Node3D", ".")
def plane(name, sx, sz, x, z, m, y=0.02, rot=0.0):
    pm = sc.add_sub("PlaneMesh", {"material": 'ExtResource("%s")' % m, "size": "Vector2(%s, %s)" % (f(sx), f(sz))})
    sc.node(name, "MeshInstance3D", "Decals", {"cast_shadow": "0", "instance_shader_parameters/plane_size": "Vector2(%s, %s)" % (f(sx), f(sz)),
        "transform": tf(x, y, z, rot), "mesh": 'SubResource("%s")' % pm})
plane("RoadNS", 6, SIZE, 0, 0, road)
plane("RoadEW", 160, 5, 10, 0, road, y=0.025)
plane("FieldW", 50, 70, -45, 55, field, y=0.015)
plane("FieldE", 60, 45, 60, 60, field, y=0.015)
plane("FieldN", 70, 40, 50, -60, field, y=0.015)

# Village
sc.node("Village", "Node3D", "Navigation")
houses = [(-18, -12, 90), (16, -14, -90), (-16, 14, 90), (17, 13, -90), (-40, -4, 0), (40, 2, 180)]
for i, (x, z, r) in enumerate(houses):
    sc.node("House%d" % i, None, "Navigation/Village", {"transform": tf(x, 0, z, r)}, instance=house)

# Fences: along the main road and around gardens
sc.node("Fences", "Node3D", "Navigation")
n = 0
for side in (-5.5, 5.5):
    z = -45.0
    while z <= 45.0:
        if not (-5 < z < 5) and rng.random() > 0.12:   # gap at crossroads, random gaps
            sc.node("Fence%d" % n, None, "Navigation/Fences", {"transform": tf(side, 0, z, 90 + rng.uniform(-3, 3))}, instance=fence); n += 1
        z += 3.0
for (hx, hz, r) in houses[:4]:
    # small garden fence behind each house (away from road)
    gx = hx + (-9 if hx < 0 else 9)
    for k in range(-2, 3):
        sc.node("Fence%d" % n, None, "Navigation/Fences", {"transform": tf(gx, 0, hz + k * 3, 90)}, instance=fence); n += 1

# Trench lines: player south (faces north), enemy north (faces south)
sc.node("Fortifications", "Node3D", "Navigation")
for i in range(5):
    sc.node("PlayerTrench%d" % i, None, "Navigation/Fortifications", {"transform": tf(-20 + i * 10, 0, 75, 0)}, instance=trench)
for i in range(5):
    sc.node("EnemyTrench%d" % i, None, "Navigation/Fortifications", {"transform": tf(-20 + i * 10, 0, -80, 180)}, instance=trench)
bag_spots = [(-8, 28, 0), (8, 30, 0), (-25, -30, 180), (25, -32, 180), (3, -6, 180), (-3, 6, 0)]
for i, (x, z, r) in enumerate(bag_spots):
    sc.node("Sandbags%d" % i, None, "Navigation/Fortifications", {"transform": tf(x, 0, z, r)}, instance=bags)

# Trees: two woods + tree lines
sc.node("Trees", "Node3D", "Navigation")
placed = []
def free(x, z):
    if abs(x) < 8: return False                      # road
    if abs(z) < 5 and -70 < x < 90: return False      # east-west road
    for (hx, hz, _) in houses:
        if abs(x - hx) < 9 and abs(z - hz) < 9: return False
    if -30 < x < 30 and (70 < z < 80 or -85 < z < -75): return False  # trenches
    for (px, pz) in placed:
        if (px - x) ** 2 + (pz - z) ** 2 < 9: return False
    return True
def add_tree(x, z):
    if not free(x, z): return
    placed.append((x, z))
    s = rng.uniform(0.8, 1.3)
    sc.node("Tree%d" % len(placed), None, "Navigation/Trees", {"transform": tf(x, 0, z, rng.uniform(0, 360), (s, s * rng.uniform(0.9, 1.15), s))}, instance=tree)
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
sc.node("SmokeHouse1", None, "Atmosphere", {"transform": tf(16, 2, -14)}, instance=smoke)
sc.node("SmokeHouse5", None, "Atmosphere", {"transform": tf(40, 2, 2)}, instance=smoke)
sc.node("SmokeFar", None, "Atmosphere", {"transform": tf(110, 0, -150, 0, (1.6, 1.6, 1.6))}, instance=smoke)
sc.node("PostFX", None, ".", instance=postfx)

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
