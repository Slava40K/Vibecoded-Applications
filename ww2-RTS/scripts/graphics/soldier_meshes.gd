class_name SoldierMeshes
extends RefCounted
## Detaillierte Soldatenmodelle (Graphics-Modelling), aus MeshKit-Formen gebaut.
## Je Fraktion und Körperteil ein ArrayMesh, einmal gebaut und von allen
## Soldaten geteilt. Die Teile passen zu den Gelenken in SoldierModel:
##   hips     Hüfte (Ursprung im Hüftgelenk)
##   torso    Oberkörper ab Hüfte, Hals bei y 0.52, Kopfgelenk bei y 0.55
##   head     Kopf mit Helm (Ursprung im Kopfgelenk)
##   thigh    Oberschenkel entlang -Y (0.46 m), Knie unten
##   shin     Unterschenkel mit Stiefel und Fuß, Sohle bei y -0.46
##   upper_arm, forearm (mit Hand am Ende, y -0.28)
## Modelle schauen nach -Z.

## Modelllängen (m) für Waffen, die in den Spieldaten noch fehlen könnten.
const WEAPON_LENGTHS := {
	&"mg42": 1.22, &"stg44": 0.94, &"g43": 1.13, &"fg42": 0.975, &"pps43": 0.82,
	&"panzerfaust": 1.04, &"ptrd41": 2.0, &"kar98k_scope": 1.11, &"mosin_scope": 1.23,
}
const SKIN := Color(0.74, 0.57, 0.46)
const WOOD := Color(0.40, 0.25, 0.13)
const WOOD_DARK := Color(0.28, 0.17, 0.09)
const METAL := Color(0.13, 0.13, 0.14)
const LEATHER := Color(0.12, 0.09, 0.07)
const FLESH := Color(0.42, 0.05, 0.04)
const BONE := Color(0.82, 0.76, 0.64)
const EYE := Color(0.08, 0.07, 0.06)

const GRIME_SHADER: Shader = preload("res://assets/shaders/grime.gdshader")

static var _cache: Dictionary = {}
static var _materials: Dictionary = {}


## Material für eine Farbe (von allen Soldaten, Waffen und Granaten geteilt):
## Schmutz-Shader mit Pixel-Look, siehe assets/shaders/grime.gdshader.
static func material_for(c: Color) -> ShaderMaterial:
	var key := c.to_html()
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = GRIME_SHADER
		m.set_shader_parameter(&"albedo", Color(c.r, c.g, c.b))
		m.set_shader_parameter(&"dirt_height", 0.0)  # Schlamm-Höhe passt nicht zu bewegten Figuren
		m.set_shader_parameter(&"grime_amount", 0.3)
		m.set_shader_parameter(&"grime_scale", 4.0)
		m.set_shader_parameter(&"streak_strength", 0.0)
		m.set_shader_parameter(&"saturation", 0.85)
		m.set_shader_parameter(&"brightness", 1.0)
		m.set_shader_parameter(&"self_light", 0.2)  # besser vom Boden abheben
		m.set_shader_parameter(&"local_pattern", true)
		m.set_shader_parameter(&"texel_density", 28.0)
		m.set_shader_parameter(&"min_texel_px", 2.5)  # Pixel-Look auch aus der Ferne sichtbar
		m.set_shader_parameter(&"vertex_tone", 0.45)  # Falten und Nähte aus den Vertex-Farben
		_materials[key] = m
	return _materials[key]


## Mesh für ein Körperteil. material_for: Callable(Color) -> Material.
static func part(faction: int, name: StringName, u: Dictionary, material_for: Callable) -> ArrayMesh:
	var key := "%d_%s" % [faction, name]
	if not _cache.has(key):
		var k := MeshKit.new()
		match name:
			&"hips": _hips(k, u)
			&"torso": _torso(k, u, faction)
			&"head": _head(k, u, faction)
			&"thigh": _thigh(k, u)
			&"shin": _shin(k, u, faction)
			&"upper_arm": _upper_arm(k, u)
			&"forearm": _forearm(k, u)
			&"stump": _stump(k)
		_cache[key] = k.commit(material_for)
	return _cache[key]


## Waffe im Raum des Waffenhalters: Kolbenende bei z +0.25, Mündung bei z 0.25 - length.
static func weapon(weapon_id: StringName, length: float, material_for: Callable) -> ArrayMesh:
	var key := "w_%s" % weapon_id
	if not _cache.has(key):
		var k := MeshKit.new()
		_weapon(k, weapon_id, length)
		_cache[key] = k.commit(material_for)
	return _cache[key]


## Handgranate: 0 = Stielhandgranate M24, 1 = F-1. Ursprung im Schwerpunkt, Achse +Y.
static func grenade(kind: int, material_for: Callable) -> ArrayMesh:
	var key := "g_%d" % kind
	if not _cache.has(key):
		var k := MeshKit.new()
		if kind == 0:
			_m24(k)
		else:
			_f1(k)
		_cache[key] = k.commit(material_for)
	return _cache[key]


# ---------------------------------------------------------------- Körper

static func _hips(k: MeshKit, u: Dictionary) -> void:
	k.tube(u["trousers"], [
		[-0.16, 0.13, 0.10, 0.0, 0.6],
		[-0.10, 0.165, 0.115, 0.0, 0.8],
		[0.0, 0.172, 0.12, 0.0, 1.0],
		[0.08, 0.168, 0.118, 0.0, 1.0],
	], Transform3D.IDENTITY, 16, 2.4)


static func _torso(k: MeshKit, u: Dictionary, faction: int) -> void:
	var tunic: Color = u["tunic"]
	var gear: Color = u["gear"]
	# Feldbluse: Rock über der Hüfte, Brust, Schultern
	k.tube(tunic, [
		[-0.11, 0.178, 0.128, 0.0, 0.7],
		[-0.02, 0.176, 0.126, 0.0, 0.9],
		[0.10, 0.172, 0.122, 0.0, 0.85],
		[0.18, 0.18, 0.126, -0.004, 1.0],
		[0.29, 0.195, 0.132, -0.008, 1.0],
		[0.40, 0.205, 0.128, -0.004, 1.0],
		[0.46, 0.2, 0.112, 0.0, 0.95],
		[0.505, 0.15, 0.09, 0.0, 0.85],
		[0.53, 0.08, 0.065, 0.0, 0.8],
	], Transform3D.IDENTITY, 18, 2.6)
	# Kragen und Hals
	k.tube(u.get("collar", tunic), [
		[0.49, 0.072, 0.066, 0.0, 0.7], [0.56, 0.068, 0.062, 0.0, 0.9], [0.57, 0.06, 0.055, 0.0, 0.8],
	], Transform3D.IDENTITY, 14)
	k.tube(SKIN, [[0.52, 0.048, 0.046], [0.62, 0.044, 0.044]], Transform3D.IDENTITY, 12)
	# Knopfleiste und Brusttaschen
	for i in 5:
		k.ellipsoid(METAL if faction == 0 else gear, Vector3(0.0, 0.14 + 0.075 * i, -0.13), Vector3(0.008, 0.008, 0.005), Transform3D.IDENTITY, 6, 3)
	for side: float in [-1.0, 1.0]:
		k.rbox(tunic, Vector3(0.09 * side, 0.36, -0.124), Vector3(0.08, 0.09, 0.016), Transform3D.IDENTITY, 0.15, 0.8, 8)
		k.rbox(tunic, Vector3(0.09 * side, 0.4, -0.129), Vector3(0.084, 0.024, 0.012), Transform3D.IDENTITY, 0.15, 0.6, 8)
		k.rbox(u.get("boards", tunic), Vector3(0.15 * side, 0.475, 0.0), Vector3(0.05, 0.012, 0.11), Transform3D.IDENTITY, 0.3, 0.8, 8)
	# Koppel mit Schloss
	k.tube(gear, [
		[0.035, 0.183, 0.133, 0.0, 0.7], [0.04, 0.186, 0.136], [0.085, 0.186, 0.136], [0.09, 0.183, 0.133, 0.0, 0.7],
	], Transform3D.IDENTITY, 18, 2.6)
	k.rbox(METAL, Vector3(0.0, 0.063, -0.138), Vector3(0.06, 0.048, 0.014), Transform3D.IDENTITY, 0.3, 1.0, 8)

	if faction == 0:
		_wehrmacht_gear(k, u)
	else:
		_soviet_gear(k, u)


static func _wehrmacht_gear(k: MeshKit, u: Dictionary) -> void:
	var gear: Color = u["gear"]
	# Patronentaschen, je drei Fächer
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var x := side * (0.055 + 0.036 * i)
			k.rbox(gear, Vector3(x, 0.095, -0.15 + 0.004 * i), Vector3(0.034, 0.065, 0.036), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(gear, Vector3(x, 0.13, -0.152 + 0.004 * i), Vector3(0.036, 0.012, 0.04), Transform3D.IDENTITY, 0.3, 0.6, 8)
	# Koppeltraggestell (Y-Riemen)
	for side: float in [-1.0, 1.0]:
		k.sweep(gear, PackedVector3Array([
			Vector3(0.1 * side, 0.09, -0.138), Vector3(0.11 * side, 0.25, -0.14), Vector3(0.115 * side, 0.4, -0.135),
			Vector3(0.11 * side, 0.475, -0.08), Vector3(0.1 * side, 0.48, 0.02), Vector3(0.07 * side, 0.42, 0.125),
			Vector3(0.0, 0.3, 0.135),
		]), 0.017, 0.004, Vector3.UP, Transform3D.IDENTITY, 6, 4.0)
	k.sweep(gear, PackedVector3Array([Vector3(0.0, 0.3, 0.135), Vector3(0.0, 0.18, 0.132), Vector3(0.0, 0.09, 0.14)]),
		0.017, 0.004, Vector3.UP, Transform3D.IDENTITY, 6, 4.0)
	# Brotbeutel rechts hinten, Feldflasche mit Becher daran
	k.rbox(u["bag"], Vector3(0.15, -0.01, 0.1), Vector3(0.07, 0.17, 0.19), Transform3D.IDENTITY, 0.35, 0.9, 10)
	k.rbox(u["bag"], Vector3(0.188, 0.04, 0.1), Vector3(0.012, 0.08, 0.19), Transform3D.IDENTITY, 0.35, 0.7, 8)
	k.tube(Color(0.25, 0.22, 0.16), [
		[-0.1, 0.03, 0.022, 0.0, 0.7], [-0.08, 0.045, 0.03], [0.02, 0.045, 0.03], [0.045, 0.02, 0.016],
	], Transform3D(Basis.IDENTITY, Vector3(0.2, 0.0, 0.17)), 12)
	k.lathe(Color(0.08, 0.08, 0.07), [[0.0, 0.03], [0.04, 0.032]], Vector3(0.2, 0.0, 0.17), Vector3(0.2, -0.1, 0.17), Transform3D.IDENTITY, 12)
	# Gasmaskenbüchse (geriffelt) hinten links
	var rings := []
	for i in 9:
		var y := -0.12 + 0.03 * i
		var r := 0.055 if i % 2 == 0 else 0.051
		rings.append([y, r, r, 0.0, 1.0 if i % 2 == 0 else 0.7])
	k.tube(u["canister"], rings, Transform3D(Basis.from_euler(Vector3(0.12, 0.0, 0.0)), Vector3(-0.1, 0.06, 0.2)), 14)
	# Klappspaten links an der Hüfte
	k.rbox(LEATHER, Vector3(-0.19, -0.08, 0.06), Vector3(0.025, 0.17, 0.14), Transform3D.IDENTITY, 0.4, 0.9, 8)
	k.cylinder(WOOD, Vector3(-0.19, 0.0, 0.06), Vector3(-0.19, 0.12, 0.08), 0.012, Transform3D.IDENTITY, 8)
	# Seitengewehr
	k.rbox(METAL, Vector3(-0.17, -0.06, -0.02), Vector3(0.018, 0.26, 0.03), Transform3D(Basis.from_euler(Vector3(0.2, 0.0, 0.0)), Vector3.ZERO), 0.4, 1.0, 8)


static func _soviet_gear(k: MeshKit, u: Dictionary) -> void:
	var gear: Color = u["gear"]
	# Patronentaschen vorne
	for side: float in [-1.0, 1.0]:
		k.rbox(gear, Vector3(0.08 * side, 0.095, -0.15), Vector3(0.07, 0.07, 0.04), Transform3D.IDENTITY, 0.3, 0.9, 8)
		k.rbox(gear, Vector3(0.08 * side, 0.133, -0.155), Vector3(0.074, 0.014, 0.044), Transform3D.IDENTITY, 0.3, 0.6, 8)
	# Mantelrolle (Skatka) von der linken Schulter zur rechten Hüfte
	var path := PackedVector3Array()
	var n := 18
	var tilt := Basis.from_euler(Vector3(0.0, 0.0, -0.75))
	for i in n:
		var a := TAU * float(i) / float(n)
		path.append(Vector3(0.0, 0.27, 0.0) + tilt * Vector3(cos(a) * 0.29, 0.0, sin(a) * 0.17))
	k.sweep(u["roll"], path, 0.05, 0.045, Vector3.UP, Transform3D.IDENTITY, 10, 2.0, true, 0.9)
	# Riemen um die Rolle (dunkle Ringe)
	for a: float in [0.6, 2.5, 3.8, 5.6]:
		var c := Vector3(0.0, 0.27, 0.0) + tilt * Vector3(cos(a) * 0.29, 0.0, sin(a) * 0.17)
		var t := (tilt * Vector3(-sin(a) * 0.29, 0.0, cos(a) * 0.17)).normalized()
		k.cylinder(LEATHER, c - t * 0.012, c + t * 0.012, 0.054, Transform3D.IDENTITY, 10)
	# Brotbeutel (Sidor) auf dem Rücken
	k.ellipsoid(u["bag"], Vector3(0.0, 0.27, 0.17), Vector3(0.13, 0.14, 0.065), Transform3D.IDENTITY, 14, 8, 1.0, 0.7)
	k.ellipsoid(u["bag"], Vector3(0.0, 0.41, 0.16), Vector3(0.04, 0.03, 0.03), Transform3D.IDENTITY, 8, 4, 0.7)
	for side: float in [-1.0, 1.0]:
		k.sweep(gear, PackedVector3Array([
			Vector3(0.06 * side, 0.41, 0.16), Vector3(0.11 * side, 0.48, 0.0), Vector3(0.12 * side, 0.4, -0.12),
			Vector3(0.13 * side, 0.18, -0.12),
		]), 0.012, 0.004, Vector3.UP, Transform3D.IDENTITY, 6, 4.0)
	# Feldflasche rechts, Spaten links
	k.tube(Color(0.3, 0.27, 0.18), [
		[-0.1, 0.03, 0.022, 0.0, 0.7], [-0.08, 0.045, 0.03], [0.02, 0.045, 0.03], [0.045, 0.02, 0.016],
	], Transform3D(Basis.IDENTITY, Vector3(0.19, 0.0, 0.06)), 12)
	k.rbox(Color(0.3, 0.28, 0.24), Vector3(-0.19, -0.08, 0.06), Vector3(0.02, 0.17, 0.14), Transform3D.IDENTITY, 0.4, 0.9, 8)
	k.cylinder(WOOD, Vector3(-0.19, 0.0, 0.06), Vector3(-0.19, 0.12, 0.08), 0.012, Transform3D.IDENTITY, 8)


static func _head(k: MeshKit, u: Dictionary, faction: int) -> void:
	# Schädel, Kiefer, Nase, Ohren, Augen, Brauen
	k.ellipsoid(SKIN, Vector3(0.0, 0.1, 0.0), Vector3(0.092, 0.112, 0.102), Transform3D.IDENTITY, 16, 10, 1.0, 0.8)
	k.ellipsoid(SKIN, Vector3(0.0, 0.035, -0.03), Vector3(0.072, 0.058, 0.072), Transform3D.IDENTITY, 14, 8, 1.0, 0.75)
	k.ellipsoid(SKIN, Vector3(0.0, 0.08, -0.104), Vector3(0.016, 0.028, 0.022), Transform3D.IDENTITY, 8, 5, 0.9)
	k.ellipsoid(SKIN, Vector3(0.0, 0.128, -0.09), Vector3(0.068, 0.016, 0.026), Transform3D.IDENTITY, 10, 5, 0.75)
	for side: float in [-1.0, 1.0]:
		k.ellipsoid(SKIN, Vector3(0.094 * side, 0.09, 0.008), Vector3(0.014, 0.032, 0.022), Transform3D.IDENTITY, 8, 5, 0.85)
		k.ellipsoid(EYE, Vector3(0.034 * side, 0.108, -0.094), Vector3(0.012, 0.008, 0.008), Transform3D.IDENTITY, 6, 3)
	k.ellipsoid(Color(0.55, 0.36, 0.3), Vector3(0.0, 0.04, -0.093), Vector3(0.028, 0.006, 0.01), Transform3D.IDENTITY, 8, 3)
	if faction == 0:
		_helmet_m35(k, u["helmet"])
	else:
		_helmet_ssh40(k, u["helmet"])


## Stahlhelm M35: hohe Glocke, Schirm vorne, ausgestellter Nackenschutz.
static func _helmet_m35(k: MeshKit, c: Color) -> void:
	var segs := 20
	var outer: Array[PackedVector3Array] = []
	var inner: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	var cy := 0.135
	for j in 9:
		var v := float(j) / 8.0
		var ring := PackedVector3Array()
		var ring_in := PackedVector3Array()
		for i in segs:
			var th := TAU * float(i) / float(segs)
			var front := maxf(0.0, -sin(th))  # 1 vorne (-Z)
			var back := maxf(0.0, sin(th))
			var p: Vector3
			if v <= 0.7:
				var a := v / 0.7 * PI / 2.0
				var r := 0.128 * sin(a)
				p = Vector3(cos(th) * r, cy + 0.11 * cos(a), sin(th) * r * 1.08)
			else:
				var t := (v - 0.7) / 0.3
				var r_rim := lerpf(0.128, lerpf(0.158, 0.148, front) + 0.012 * back, t)
				var y_rim := lerpf(cy, cy - lerpf(0.075, 0.04, front) - 0.02 * back, t)
				p = Vector3(cos(th) * r_rim, y_rim, sin(th) * r_rim * 1.08)
			ring.append(p)
			ring_in.append(Vector3(p.x * 0.93, p.y - 0.006, p.z * 0.93))
		outer.append(ring)
		inner.append(ring_in)
		tones.append(lerpf(1.0, 0.75, v))
	# Ringe laufen von oben nach unten, deshalb umgekehrte Reihenfolge der Dreiecke
	k.grid(c, outer, tones, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.015, 0.008)), true, false, false, true)
	# Innenseite, damit der Rand von unten nicht hohl wirkt
	k.grid(c * 0.6, inner.slice(5), tones.slice(5), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.015, 0.008)))
	# Lüftungsniete und Kinnriemen
	for side: float in [-1.0, 1.0]:
		k.ellipsoid(c * 0.7, Vector3(0.122 * side, 0.15, 0.0), Vector3(0.006, 0.008, 0.008), Transform3D.IDENTITY, 6, 3)
		k.sweep(LEATHER, PackedVector3Array([
			Vector3(0.1 * side, 0.08, 0.0), Vector3(0.085 * side, 0.02, -0.03), Vector3(0.05 * side, -0.02, -0.06), Vector3(0.0, -0.03, -0.07),
		]), 0.008, 0.002, Vector3.UP, Transform3D.IDENTITY, 4, 4.0)


## Helm SSch-40: runde Glocke mit schmaler, fast gleich hoher Krempe.
static func _helmet_ssh40(k: MeshKit, c: Color) -> void:
	var segs := 20
	var outer: Array[PackedVector3Array] = []
	var inner: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	var cy := 0.12
	for j in 9:
		var v := float(j) / 8.0
		var ring := PackedVector3Array()
		var ring_in := PackedVector3Array()
		for i in segs:
			var th := TAU * float(i) / float(segs)
			var back := maxf(0.0, sin(th))
			var p: Vector3
			if v <= 0.8:
				var a := v / 0.8 * PI / 2.0
				var r := 0.13 * sin(a)
				p = Vector3(cos(th) * r, cy + 0.115 * cos(a), sin(th) * r * 1.06)
			else:
				var t := (v - 0.8) / 0.2
				var r_rim := lerpf(0.13, 0.15, t)
				var y_rim := lerpf(cy, cy - 0.018 - 0.025 * back, t)
				p = Vector3(cos(th) * r_rim, y_rim, sin(th) * r_rim * 1.06)
			ring.append(p)
			ring_in.append(Vector3(p.x * 0.93, p.y - 0.005, p.z * 0.93))
		outer.append(ring)
		inner.append(ring_in)
		tones.append(lerpf(1.0, 0.8, v))
	k.grid(c, outer, tones, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.01, 0.005)), true, false, false, true)
	k.grid(c * 0.6, inner.slice(6), tones.slice(6), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.01, 0.005)))
	for side: float in [-1.0, 1.0]:
		k.sweep(LEATHER, PackedVector3Array([
			Vector3(0.11 * side, 0.1, 0.0), Vector3(0.09 * side, 0.03, -0.03), Vector3(0.05 * side, -0.02, -0.06), Vector3(0.0, -0.03, -0.07),
		]), 0.008, 0.002, Vector3.UP, Transform3D.IDENTITY, 4, 4.0)


static func _thigh(k: MeshKit, u: Dictionary) -> void:
	k.tube(u["trousers"], [
		[0.07, 0.07, 0.08, 0.0, 0.8],
		[0.0, 0.088, 0.095, 0.0, 0.9],
		[-0.12, 0.086, 0.094, -0.004, 1.0],
		[-0.25, 0.078, 0.084, -0.006, 1.0],
		[-0.36, 0.068, 0.072, -0.004, 0.9],
		[-0.44, 0.06, 0.064, -0.002, 0.85],
		[-0.48, 0.05, 0.054, 0.0, 0.7],
	], Transform3D.IDENTITY, 14)
	# Knie und Falten
	k.ellipsoid(u["trousers"], Vector3(0.0, -0.46, 0.0), Vector3(0.05, 0.05, 0.053), Transform3D.IDENTITY, 12, 6, 0.9)


static func _shin(k: MeshKit, u: Dictionary, faction: int) -> void:
	var boots: Color = u["boots"]
	if faction == 0:
		# Hose, darüber Marschstiefel bis unters Knie
		k.tube(u["trousers"], [[0.03, 0.058, 0.062], [-0.06, 0.06, 0.064, 0.0, 0.8]], Transform3D.IDENTITY, 14)
		k.tube(boots, [
			[-0.04, 0.064, 0.068, 0.0, 0.7],
			[-0.05, 0.066, 0.07, 0.0, 1.0],
			[-0.16, 0.06, 0.066, 0.006, 1.0],
			[-0.28, 0.05, 0.054, 0.002, 0.95],
			[-0.36, 0.046, 0.05, 0.0, 0.85],
			[-0.4, 0.048, 0.056, -0.005, 0.8],
		], Transform3D.IDENTITY, 14)
		# Knautschfalten am Schaft
		for y: float in [-0.3, -0.34]:
			k.tube(boots, [[y, 0.052, 0.057, 0.0, 0.6], [y + 0.012, 0.052, 0.057, 0.0, 0.6]], Transform3D.IDENTITY, 12, 2.0, false, false)
	else:
		# Hose, Wickelgamaschen, Schnürschuhe
		k.tube(u["trousers"], [[0.03, 0.058, 0.062], [-0.12, 0.062, 0.066, 0.004], [-0.14, 0.05, 0.054]], Transform3D.IDENTITY, 14)
		var wrap := []
		for i in 12:
			var y := -0.12 - 0.022 * i
			var r := lerpf(0.056, 0.044, float(i) / 11.0)
			wrap.append([y, r, r * 1.06, 0.004, 0.75 if i % 2 == 0 else 1.0])
		k.tube(u["puttees"], wrap, Transform3D.IDENTITY, 14)
		k.tube(boots, [[-0.35, 0.047, 0.052], [-0.4, 0.05, 0.057, -0.005, 0.85]], Transform3D.IDENTITY, 14)
	# Fuß von der Ferse zur Spitze (entlang -Z), flache Sohle
	var foot_xf := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
	k.tube(boots, [
		[-0.07, 0.04, 0.045, -0.41, 0.8],
		[-0.05, 0.048, 0.055, -0.405, 0.9],
		[0.03, 0.05, 0.05, -0.41, 1.0],
		[0.1, 0.048, 0.04, -0.42, 1.0],
		[0.16, 0.044, 0.03, -0.43, 0.9],
		[0.19, 0.03, 0.02, -0.437, 0.8],
	], foot_xf, 12, 3.0)
	# Sohle mit Absatz
	k.rbox(Color(0.05, 0.045, 0.04), Vector3(0.0, -0.452, -0.05), Vector3(0.1, 0.016, 0.26), Transform3D.IDENTITY, 0.3, 0.7, 10)
	k.rbox(Color(0.05, 0.045, 0.04), Vector3(0.0, -0.445, 0.04), Vector3(0.085, 0.03, 0.07), Transform3D.IDENTITY, 0.3, 0.7, 8)


static func _upper_arm(k: MeshKit, u: Dictionary) -> void:
	var tunic: Color = u["tunic"]
	k.ellipsoid(tunic, Vector3(0.0, -0.035, 0.0), Vector3(0.062, 0.058, 0.062), Transform3D.IDENTITY, 12, 7)
	k.tube(tunic, [
		[-0.02, 0.064, 0.066, 0.0, 1.0],
		[-0.14, 0.058, 0.062, 0.003, 1.0],
		[-0.24, 0.052, 0.055, 0.0, 0.9],
		[-0.3, 0.048, 0.05, 0.0, 0.75],
	], Transform3D.IDENTITY, 12)
	k.ellipsoid(tunic, Vector3(0.0, -0.29, 0.0), Vector3(0.044, 0.044, 0.044), Transform3D.IDENTITY, 10, 6, 0.85)


static func _forearm(k: MeshKit, u: Dictionary) -> void:
	var tunic: Color = u["tunic"]
	k.tube(tunic, [
		[0.01, 0.048, 0.05, 0.0, 0.8],
		[-0.08, 0.052, 0.05, 0.0, 1.0],
		[-0.19, 0.046, 0.043, 0.0, 0.95],
		[-0.235, 0.05, 0.047, 0.0, 0.8],
		[-0.25, 0.048, 0.045, 0.0, 0.6],
	], Transform3D.IDENTITY, 12)
	k.tube(SKIN, [[-0.24, 0.03, 0.026], [-0.265, 0.028, 0.024]], Transform3D.IDENTITY, 10)
	# Faust mit Daumen und Fingerknöcheln
	k.rbox(SKIN, Vector3(0.0, -0.295, 0.0), Vector3(0.05, 0.07, 0.07), Transform3D.IDENTITY, 0.45, 1.0, 10)
	k.ellipsoid(SKIN, Vector3(0.0, -0.3, -0.04), Vector3(0.018, 0.03, 0.016), Transform3D.IDENTITY, 8, 5, 0.85)
	for i in 4:
		k.ellipsoid(SKIN, Vector3(-0.018 + 0.012 * i, -0.33, 0.012), Vector3(0.008, 0.012, 0.016), Transform3D.IDENTITY, 6, 4, 0.8)


## Wundfläche: Fleisch mit Knochen in der Mitte (Ursprung in der Mitte, zeigt nach +Y).
static func _stump(k: MeshKit) -> void:
	k.ellipsoid(FLESH, Vector3.ZERO, Vector3(0.05, 0.02, 0.05), Transform3D.IDENTITY, 12, 5, 1.0, 0.6)
	k.ellipsoid(BONE, Vector3(0.0, 0.012, 0.0), Vector3(0.016, 0.014, 0.016), Transform3D.IDENTITY, 8, 4)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.4
		k.ellipsoid(FLESH * 0.7, Vector3(cos(a) * 0.035, 0.01, sin(a) * 0.035), Vector3(0.014, 0.018, 0.012), Transform3D.IDENTITY, 6, 3)


# ---------------------------------------------------------------- Waffen

static func _z(k: MeshKit, c: Color, rings: Array, segs := 10, e := 2.0, y := 0.0, x := 0.0) -> void:
	# Röhre entlang -Z: Ring [z, Breite/2, Höhe/2, Versatz y, Ton]
	var conv := []
	for r: Array in rings:
		conv.append([-float(r[0]), r[1], r[2], r[3] if r.size() > 3 else 0.0, r[4] if r.size() > 4 else 1.0])
	k.tube(c, conv, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(x, y, 0.0)), segs, e)


static func _barrel(k: MeshKit, z0: float, z1: float, r: float, y := 0.015, c := METAL) -> void:
	k.cylinder(c, Vector3(0.0, y, z0), Vector3(0.0, y, z1), r, Transform3D.IDENTITY, 10)


static func _weapon(k: MeshKit, id: StringName, length: float) -> void:
	var rear := 0.25
	var front := rear - length
	match id:
		&"kar98k", &"mosin":
			var wood := WOOD if id == &"kar98k" else Color(0.45, 0.28, 0.14)
			# Schaft mit Kolben, Kolbenhals und Vorderschaft
			_z(k, wood, [
				[rear, 0.022, 0.06, -0.045, 0.8],
				[rear - 0.02, 0.024, 0.065, -0.045],
				[rear - 0.2, 0.021, 0.045, -0.03],
				[rear - 0.27, 0.017, 0.028, -0.01, 0.85],
				[rear - 0.33, 0.02, 0.03, -0.008],
				[rear - 0.5, 0.02, 0.025, -0.004],
				[front + 0.12, 0.016, 0.02, 0.0, 0.85],
				[front + 0.1, 0.012, 0.014, 0.004, 0.7],
			], 10, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.065, rear - 0.005), Vector3(0.048, 0.13, 0.012), Transform3D.IDENTITY, 0.3, 0.7, 8)
			# Lauf, Hülse, Kammer mit Kammerstängel, Abzugsbügel
			_barrel(k, rear - 0.3, front, 0.011, 0.018)
			k.cylinder(METAL, Vector3(0.0, 0.02, rear - 0.28), Vector3(0.0, 0.02, rear - 0.5), 0.016, Transform3D.IDENTITY, 10)
			k.cylinder(METAL, Vector3(0.0, 0.026, rear - 0.25), Vector3(0.0, 0.026, rear - 0.33), 0.012, Transform3D.IDENTITY, 8)
			k.sweep(METAL, PackedVector3Array([Vector3(0.01, 0.026, rear - 0.27), Vector3(0.045, 0.012, rear - 0.27), Vector3(0.055, -0.01, rear - 0.26)]),
				0.005, 0.005, Vector3.FORWARD, Transform3D.IDENTITY, 6)
			k.ellipsoid(METAL, Vector3(0.057, -0.015, rear - 0.26), Vector3(0.01, 0.01, 0.01), Transform3D.IDENTITY, 6, 4)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.02, rear - 0.36), Vector3(0.0, -0.055, rear - 0.33), Vector3(0.0, -0.05, rear - 0.27), Vector3(0.0, -0.028, rear - 0.25)]),
				0.004, 0.004, Vector3.RIGHT, Transform3D.IDENTITY, 6)
			# Laufringe, Korn, Riemen
			for z: float in [front + 0.2, rear - 0.75]:
				k.tube(METAL, [[-0.004, 0.022, 0.026, 0.0], [0.004, 0.022, 0.026, 0.0]], Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, 0.0, z)), 10, 3.0)
			k.rbox(METAL, Vector3(0.0, 0.034, front + 0.02), Vector3(0.008, 0.016, 0.012), Transform3D.IDENTITY, 0.3, 1.0, 6)
			k.sweep(LEATHER, PackedVector3Array([Vector3(0.0, -0.09, rear - 0.12), Vector3(0.0, -0.12, rear - 0.45), Vector3(0.0, -0.08, front + 0.25), Vector3(0.0, -0.025, front + 0.2)]),
				0.012, 0.002, Vector3.RIGHT, Transform3D.IDENTITY, 4, 4.0)
		&"mp40":
			k.cylinder(METAL, Vector3(0.0, 0.0, rear - 0.17), Vector3(0.0, 0.0, front + 0.2), 0.021, Transform3D.IDENTITY, 12)
			_barrel(k, front + 0.22, front, 0.011, 0.0)
			k.rbox(METAL, Vector3(0.0, -0.035, rear - 0.22), Vector3(0.036, 0.04, 0.16), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(Color(0.1, 0.08, 0.07), Vector3(0.0, -0.09, rear - 0.2), Vector3(0.03, 0.1, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO), 0.4, 1.0, 8)
			k.rbox(METAL, Vector3(0.0, -0.13, front + 0.3), Vector3(0.024, 0.22, 0.034), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(METAL, Vector3(0.0, -0.03, front + 0.3), Vector3(0.04, 0.05, 0.05), Transform3D.IDENTITY, 0.3, 0.8, 8)
			# Klappschaft
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.014 * side, -0.02, rear - 0.17), Vector3(0.014 * side, -0.035, rear - 0.01), 0.005, Transform3D.IDENTITY, 6)
			k.rbox(METAL, Vector3(0.0, -0.05, rear - 0.01), Vector3(0.04, 0.08, 0.012), Transform3D.IDENTITY, 0.3, 0.8, 6)
			k.cylinder(METAL, Vector3(0.0, 0.025, rear - 0.25), Vector3(0.025, 0.025, rear - 0.25), 0.006, Transform3D.IDENTITY, 6)
		&"ppsh41":
			_z(k, WOOD, [
				[rear, 0.022, 0.055, -0.04, 0.8], [rear - 0.02, 0.024, 0.06, -0.04],
				[rear - 0.2, 0.019, 0.032, -0.012], [rear - 0.32, 0.024, 0.035, -0.008], [rear - 0.42, 0.022, 0.03, -0.005, 0.8],
			], 10, 2.6)
			k.cylinder(METAL, Vector3(0.0, 0.012, rear - 0.4), Vector3(0.0, 0.012, rear - 0.55), 0.022, Transform3D.IDENTITY, 12)
			# Laufmantel mit Kühlschlitzen (dunkle Ringe)
			var jacket := []
			for i in 10:
				var z := rear - 0.55 - (front + 0.02 - (rear - 0.55)) * -float(i) / 9.0
				jacket.append([z, 0.021, 0.021, 0.012, 1.0 if i % 2 == 0 else 0.55])
			_z(k, METAL, jacket, 12)
			k.lathe(METAL, [[0.0, 0.1, 0.8], [0.005, 0.105], [0.06, 0.105], [0.065, 0.1, 0.8]], Vector3(-0.03, -0.1, rear - 0.5), Vector3(0.03, -0.1, rear - 0.5), Transform3D.IDENTITY, 18)
			k.lathe(METAL, [[0.0, 0.03, 0.6], [0.075, 0.03, 0.6]], Vector3(-0.04, -0.1, rear - 0.5), Vector3(0.04, -0.1, rear - 0.5), Transform3D.IDENTITY, 10)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.02, rear - 0.33), Vector3(0.0, -0.05, rear - 0.3), Vector3(0.0, -0.045, rear - 0.24), Vector3(0.0, -0.025, rear - 0.22)]),
				0.004, 0.004, Vector3.RIGHT, Transform3D.IDENTITY, 6)
		&"mg34":
			_z(k, Color(0.1, 0.08, 0.07), [
				[rear, 0.022, 0.06, -0.035, 0.8], [rear - 0.02, 0.024, 0.065, -0.035], [rear - 0.2, 0.016, 0.03, -0.01],
			], 10, 2.6)
			k.cylinder(METAL, Vector3(0.0, 0.0, rear - 0.18), Vector3(0.0, 0.0, rear - 0.48), 0.028, Transform3D.IDENTITY, 12)
			k.rbox(METAL, Vector3(0.0, 0.03, rear - 0.33), Vector3(0.05, 0.02, 0.2), Transform3D.IDENTITY, 0.3, 0.8, 8)
			var jk := []
			for i in 14:
				var z := lerpf(rear - 0.48, front + 0.14, float(i) / 13.0)
				jk.append([z, 0.026, 0.026, 0.0, 1.0 if i % 2 == 0 else 0.5])
			_z(k, METAL, jk, 12)
			k.lathe(METAL, [[0.0, 0.03, 0.9], [0.13, 0.032], [0.14, 0.022, 0.7]], Vector3(0.0, 0.0, front + 0.14), Vector3(0.0, 0.0, front), Transform3D.IDENTITY, 12)
			k.rbox(Color(0.1, 0.08, 0.07), Vector3(0.0, -0.08, rear - 0.25), Vector3(0.03, 0.1, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO), 0.4, 1.0, 8)
			k.lathe(METAL, [[0.0, 0.06, 0.8], [0.004, 0.065], [0.076, 0.065], [0.08, 0.06, 0.8]], Vector3(0.03, -0.04, rear - 0.5), Vector3(0.11, -0.04, rear - 0.5), Transform3D.IDENTITY, 16)
			# Zweibein (angeklappt)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.015 * side, -0.01, front + 0.3), Vector3(0.025 * side, -0.03, front + 0.62), 0.006, Transform3D.IDENTITY, 6)
		&"dp28":
			_z(k, WOOD, [
				[rear, 0.022, 0.06, -0.04, 0.8], [rear - 0.02, 0.024, 0.065, -0.04], [rear - 0.22, 0.017, 0.03, -0.012], [rear - 0.3, 0.02, 0.03, -0.01],
			], 10, 2.6)
			k.cylinder(METAL, Vector3(0.0, 0.0, rear - 0.3), Vector3(0.0, 0.0, rear - 0.6), 0.026, Transform3D.IDENTITY, 12)
			var rib := []
			for i in 16:
				var z := lerpf(rear - 0.6, front + 0.2, float(i) / 15.0)
				rib.append([z, 0.032 if i % 2 == 0 else 0.028, 0.032 if i % 2 == 0 else 0.028, 0.0, 1.0 if i % 2 == 0 else 0.6])
			_z(k, METAL, rib, 12)
			_barrel(k, front + 0.2, front, 0.012, 0.0)
			k.lathe(METAL, [[0.0, 0.03, 0.9], [0.012, 0.13, 0.8], [0.03, 0.13], [0.04, 0.05, 0.7]], Vector3(0.0, 0.035, rear - 0.5), Vector3(0.0, 0.08, rear - 0.5), Transform3D.IDENTITY, 22)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.0, -0.02, front + 0.35), Vector3(0.12 * side, -0.32, front + 0.3), 0.007, Transform3D.IDENTITY, 6)
		&"kar98k_scope", &"mosin_scope":
			_weapon(k, &"kar98k" if id == &"kar98k_scope" else &"mosin", length)
			_scope(k, rear, id == &"mosin_scope")
		&"g43":
			_z(k, WOOD, [
				[rear, 0.022, 0.058, -0.045, 0.8], [rear - 0.02, 0.024, 0.062, -0.045],
				[rear - 0.2, 0.02, 0.042, -0.03], [rear - 0.27, 0.017, 0.028, -0.01, 0.85],
				[rear - 0.33, 0.021, 0.032, -0.008], [rear - 0.6, 0.02, 0.026, -0.004],
				[front + 0.2, 0.017, 0.022, 0.0, 0.85], [front + 0.18, 0.013, 0.015, 0.004, 0.7],
			], 10, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.065, rear - 0.005), Vector3(0.046, 0.12, 0.012), Transform3D.IDENTITY, 0.3, 0.7, 8)
			k.rbox(METAL, Vector3(0.0, 0.024, rear - 0.4), Vector3(0.034, 0.03, 0.2), Transform3D.IDENTITY, 0.3, 0.9, 8)
			_barrel(k, rear - 0.5, front, 0.011, 0.018)
			# Gaszylinder über dem Lauf, Kastenmagazin, Abzugsbügel
			k.cylinder(METAL, Vector3(0.0, 0.045, rear - 0.5), Vector3(0.0, 0.045, front + 0.12), 0.008, Transform3D.IDENTITY, 8)
			k.rbox(METAL, Vector3(0.0, -0.06, rear - 0.42), Vector3(0.03, 0.08, 0.07), Transform3D.IDENTITY, 0.25, 0.75, 8)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.02, rear - 0.34), Vector3(0.0, -0.055, rear - 0.31), Vector3(0.0, -0.05, rear - 0.26), Vector3(0.0, -0.028, rear - 0.24)]),
				0.004, 0.004, Vector3.RIGHT, Transform3D.IDENTITY, 6)
			k.rbox(METAL, Vector3(0.0, 0.034, front + 0.02), Vector3(0.008, 0.016, 0.012), Transform3D.IDENTITY, 0.3, 1.0, 6)
			k.sweep(LEATHER, PackedVector3Array([Vector3(0.0, -0.09, rear - 0.12), Vector3(0.0, -0.12, rear - 0.45), Vector3(0.0, -0.06, front + 0.3), Vector3(0.0, -0.025, front + 0.25)]),
				0.012, 0.002, Vector3.RIGHT, Transform3D.IDENTITY, 4, 4.0)
		&"stg44":
			_z(k, WOOD, [
				[rear, 0.022, 0.052, -0.04, 0.8], [rear - 0.02, 0.024, 0.056, -0.04], [rear - 0.2, 0.018, 0.03, -0.012, 0.85],
			], 10, 2.6)
			# Gehäuse (Blechprägung), Verschlussdeckel, Pistolengriff
			_z(k, METAL, [
				[rear - 0.2, 0.02, 0.026, -0.005, 0.8], [rear - 0.22, 0.022, 0.03, -0.004],
				[rear - 0.52, 0.022, 0.03, -0.004], [rear - 0.54, 0.02, 0.026, -0.002, 0.8],
			], 10, 4.0)
			k.rbox(Color(0.1, 0.08, 0.07), Vector3(0.0, -0.075, rear - 0.25), Vector3(0.03, 0.09, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO), 0.4, 1.0, 8)
			# Gebogenes 30-Schuss-Magazin
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.03, rear - 0.37), Vector3(0.0, -0.12, rear - 0.39), Vector3(0.0, -0.2, rear - 0.44), Vector3(0.0, -0.26, rear - 0.51)]),
				0.014, 0.034, Vector3.FORWARD, Transform3D.IDENTITY, 6, 5.0, false, 0.85)
			# Handschutz, Gasrohr, Lauf, Korn
			k.rbox(WOOD, Vector3(0.0, 0.0, rear - 0.62), Vector3(0.04, 0.045, 0.14), Transform3D.IDENTITY, 0.35, 0.9, 8)
			k.cylinder(METAL, Vector3(0.0, 0.03, rear - 0.54), Vector3(0.0, 0.03, front + 0.1), 0.009, Transform3D.IDENTITY, 8)
			_barrel(k, rear - 0.54, front, 0.01, 0.0)
			k.rbox(METAL, Vector3(0.0, 0.03, front + 0.05), Vector3(0.012, 0.03, 0.02), Transform3D.IDENTITY, 0.3, 1.0, 6)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.02, rear - 0.34), Vector3(0.0, -0.055, rear - 0.31), Vector3(0.0, -0.05, rear - 0.27), Vector3(0.0, -0.03, rear - 0.25)]),
				0.004, 0.004, Vector3.RIGHT, Transform3D.IDENTITY, 6)
			k.sweep(LEATHER, PackedVector3Array([Vector3(0.0, -0.08, rear - 0.05), Vector3(0.0, -0.11, rear - 0.35), Vector3(0.0, -0.05, front + 0.2), Vector3(0.0, 0.0, front + 0.15)]),
				0.012, 0.002, Vector3.RIGHT, Transform3D.IDENTITY, 4, 4.0)
		&"fg42":
			# Schmaler Blechschaft, schräger Pistolengriff, seitliches Magazin links
			_z(k, METAL, [
				[rear, 0.02, 0.05, -0.03, 0.8], [rear - 0.015, 0.022, 0.054, -0.03], [rear - 0.18, 0.012, 0.022, -0.005, 0.85], [rear - 0.22, 0.02, 0.028, 0.0],
			], 8, 3.0)
			_z(k, METAL, [[rear - 0.22, 0.022, 0.03, 0.0], [rear - 0.55, 0.022, 0.03, 0.0], [rear - 0.57, 0.018, 0.024, 0.0, 0.8]], 10, 4.0)
			k.rbox(Color(0.1, 0.08, 0.07), Vector3(0.0, -0.08, rear - 0.33), Vector3(0.03, 0.1, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.55), Vector3.ZERO), 0.4, 1.0, 8)
			k.rbox(METAL, Vector3(-0.1, 0.0, rear - 0.38), Vector3(0.16, 0.05, 0.026), Transform3D.IDENTITY, 0.25, 0.8, 8)
			k.rbox(WOOD, Vector3(0.0, -0.01, rear - 0.65), Vector3(0.042, 0.05, 0.16), Transform3D.IDENTITY, 0.35, 0.9, 8)
			_barrel(k, rear - 0.57, front + 0.06, 0.011, 0.005)
			k.lathe(METAL, [[0.0, 0.016, 0.8], [0.06, 0.016], [0.065, 0.012, 0.7]], Vector3(0.0, 0.005, front + 0.065), Vector3(0.0, 0.005, front), Transform3D.IDENTITY, 10)
			# Zweibein (angeklappt unter dem Lauf)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.012 * side, -0.02, front + 0.12), Vector3(0.016 * side, -0.035, rear - 0.6), 0.005, Transform3D.IDENTITY, 6)
			k.rbox(METAL, Vector3(0.0, 0.05, rear - 0.3), Vector3(0.01, 0.03, 0.02), Transform3D.IDENTITY, 0.3, 1.0, 6)
			k.rbox(METAL, Vector3(0.0, 0.04, front + 0.12), Vector3(0.01, 0.03, 0.02), Transform3D.IDENTITY, 0.3, 1.0, 6)
		&"pps43":
			# Klappschaft aus Draht, gestanztes Gehäuse, Laufmantel, gebogenes Magazin
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.012 * side, 0.0, rear - 0.22), Vector3(0.012 * side, -0.03, rear - 0.02), 0.005, Transform3D.IDENTITY, 6)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.01, rear - 0.01), Vector3(0.0, -0.06, rear), Vector3(0.0, -0.08, rear - 0.01)]),
				0.02, 0.005, Vector3.FORWARD, Transform3D.IDENTITY, 6)
			_z(k, METAL, [[rear - 0.22, 0.02, 0.028, -0.005, 0.8], [rear - 0.24, 0.022, 0.032, -0.005], [rear - 0.5, 0.022, 0.032, -0.005], [rear - 0.52, 0.02, 0.028, -0.005, 0.8]], 8, 4.0)
			var shroud := []
			for i in 8:
				shroud.append([lerpf(rear - 0.52, front + 0.03, float(i) / 7.0), 0.019, 0.02, 0.005, 1.0 if i % 2 == 0 else 0.55])
			_z(k, METAL, shroud, 10, 3.0)
			_barrel(k, front + 0.04, front, 0.01, 0.005)
			k.rbox(WOOD_DARK, Vector3(0.0, -0.075, rear - 0.27), Vector3(0.03, 0.09, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO), 0.4, 1.0, 8)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.035, rear - 0.4), Vector3(0.0, -0.12, rear - 0.42), Vector3(0.0, -0.2, rear - 0.47)]),
				0.012, 0.03, Vector3.FORWARD, Transform3D.IDENTITY, 6, 5.0, false, 0.85)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.025, rear - 0.33), Vector3(0.0, -0.055, rear - 0.31), Vector3(0.0, -0.05, rear - 0.27), Vector3(0.0, -0.035, rear - 0.25)]),
				0.004, 0.004, Vector3.RIGHT, Transform3D.IDENTITY, 6)
		&"panzerfaust":
			# Abschussrohr (dunkelgelb), Kopf mit Leitwerkschaft (oliv), Klappvisier und Abzugshebel
			var tube_c := Color(0.36, 0.33, 0.21)
			var head_c := Color(0.25, 0.27, 0.19)
			k.cylinder(tube_c, Vector3(0.0, 0.0, rear), Vector3(0.0, 0.0, front + 0.24), 0.025, Transform3D.IDENTITY, 12)
			k.lathe(head_c, [[0.0, 0.026, 0.8], [0.03, 0.05], [0.07, 0.072], [0.12, 0.074], [0.17, 0.06], [0.22, 0.03, 0.8], [0.24, 0.01, 0.7]],
				Vector3(0.0, 0.0, front + 0.24), Vector3(0.0, 0.0, front), Transform3D.IDENTITY, 16)
			k.rbox(tube_c, Vector3(0.0, 0.045, rear - 0.55), Vector3(0.012, 0.045, 0.012), Transform3D.IDENTITY, 0.3, 0.9, 6)
			k.rbox(tube_c, Vector3(0.0, 0.03, rear - 0.65), Vector3(0.012, 0.05, 0.05), Transform3D.IDENTITY, 0.3, 0.8, 6)
			k.rbox(Color(0.55, 0.12, 0.08), Vector3(0.0, -0.028, front + 0.4), Vector3(0.04, 0.008, 0.05), Transform3D.IDENTITY, 0.3, 1.0, 6)
		&"ptrd41":
			# Sehr langer Lauf mit Mündungsbremse, Rohrkörper, gepolsterte Schulterstütze,
			# Holzgriff, Zweibein (angeklappt) und Tragegriff
			_barrel(k, rear - 0.6, front + 0.1, 0.014, 0.0)
			k.rbox(METAL, Vector3(0.0, 0.0, front + 0.05), Vector3(0.06, 0.035, 0.1), Transform3D.IDENTITY, 0.25, 0.85, 8)
			k.cylinder(METAL, Vector3(0.0, 0.0, rear - 0.1), Vector3(0.0, 0.0, rear - 0.6), 0.028, Transform3D.IDENTITY, 12)
			k.rbox(METAL, Vector3(0.0, -0.035, rear - 0.02), Vector3(0.05, 0.12, 0.03), Transform3D.IDENTITY, 0.3, 0.8, 8)
			k.rbox(Color(0.3, 0.27, 0.2), Vector3(0.0, -0.035, rear + 0.01), Vector3(0.06, 0.14, 0.03), Transform3D.IDENTITY, 0.5, 0.9, 8)
			k.rbox(WOOD, Vector3(0.0, -0.06, rear - 0.2), Vector3(0.035, 0.06, 0.18), Transform3D.IDENTITY, 0.4, 1.0, 8)
			k.rbox(WOOD_DARK, Vector3(0.0, -0.08, rear - 0.32), Vector3(0.03, 0.09, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO), 0.4, 1.0, 8)
			k.cylinder(METAL, Vector3(0.0, 0.04, rear - 0.45), Vector3(0.05, 0.03, rear - 0.45), 0.01, Transform3D.IDENTITY, 6)
			var mid := lerpf(rear, front, 0.55)
			k.lathe(METAL, [[0.0, 0.022], [0.04, 0.022]], Vector3(0.0, 0.0, mid + 0.02), Vector3(0.0, 0.0, mid - 0.02), Transform3D.IDENTITY, 10)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.015 * side, -0.02, mid), Vector3(0.02 * side, -0.03, mid + 0.55), 0.007, Transform3D.IDENTITY, 6)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, 0.015, mid + 0.35), Vector3(0.0, 0.07, mid + 0.3), Vector3(0.0, 0.07, mid + 0.18), Vector3(0.0, 0.015, mid + 0.13)]),
				0.006, 0.006, Vector3.RIGHT, Transform3D.IDENTITY, 6)
			k.rbox(METAL, Vector3(-0.035, 0.03, rear - 0.5), Vector3(0.02, 0.03, 0.04), Transform3D.IDENTITY, 0.3, 1.0, 6)
		&"mg42":
			_z(k, Color(0.1, 0.08, 0.07), [
				[rear, 0.022, 0.058, -0.04, 0.8], [rear - 0.02, 0.024, 0.062, -0.04], [rear - 0.18, 0.017, 0.032, -0.012], [rear - 0.2, 0.02, 0.03, -0.005],
			], 10, 2.6)
			# Kastenförmiges Gehäuse mit Zuführerdeckel
			k.rbox(METAL, Vector3(0.0, 0.005, rear - 0.33), Vector3(0.052, 0.065, 0.27), Transform3D.IDENTITY, 0.2, 0.9, 8)
			k.rbox(METAL, Vector3(0.0, 0.045, rear - 0.32), Vector3(0.056, 0.02, 0.2), Transform3D.IDENTITY, 0.25, 0.75, 8)
			k.rbox(Color(0.1, 0.08, 0.07), Vector3(0.0, -0.08, rear - 0.25), Vector3(0.03, 0.1, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO), 0.4, 1.0, 8)
			# Eckiger Laufmantel mit ovalen Kühlöffnungen (dunkle Ringe), großer Rückstoßverstärker
			var jacket42 := []
			for i in 16:
				jacket42.append([lerpf(rear - 0.46, front + 0.12, float(i) / 15.0), 0.027, 0.03, 0.0, 1.0 if i % 2 == 0 else 0.5])
			_z(k, METAL, jacket42, 10, 4.0)
			k.lathe(METAL, [[0.0, 0.03, 0.9], [0.06, 0.034], [0.1, 0.03], [0.12, 0.02, 0.7]], Vector3(0.0, 0.0, front + 0.12), Vector3(0.0, 0.0, front), Transform3D.IDENTITY, 12)
			# Tragegriff seitlich, Zweibein angeklappt, Gurtstück links
			k.sweep(METAL, PackedVector3Array([Vector3(0.03, 0.0, rear - 0.5), Vector3(0.08, 0.02, rear - 0.52), Vector3(0.08, 0.02, rear - 0.6), Vector3(0.03, 0.0, rear - 0.62)]),
				0.007, 0.007, Vector3.UP, Transform3D.IDENTITY, 6)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.015 * side, -0.02, front + 0.16), Vector3(0.025 * side, -0.035, front + 0.5), 0.006, Transform3D.IDENTITY, 6)
			k.sweep(Color(0.55, 0.45, 0.2), PackedVector3Array([Vector3(-0.03, 0.0, rear - 0.3), Vector3(-0.09, -0.04, rear - 0.3), Vector3(-0.12, -0.12, rear - 0.31)]),
				0.025, 0.006, Vector3.FORWARD, Transform3D.IDENTITY, 4, 4.0)
		_:
			_z(k, WOOD, [[rear, 0.022, 0.05, -0.03], [front + 0.1, 0.018, 0.02]], 10, 2.6)
			_barrel(k, rear - 0.3, front, 0.011, 0.018)


## Zielfernrohr über der Hülse: ZF39 (deutsch, mittig auf Montage) bzw.
## PU (sowjetisch, kürzer, leicht nach links versetzt).
static func _scope(k: MeshKit, rear: float, pu: bool) -> void:
	var x := -0.012 if pu else 0.0
	var y := 0.075 if pu else 0.08
	var z0 := rear - (0.22 if pu else 0.18)
	var z1 := rear - (0.4 if pu else 0.5)
	var r := 0.012 if pu else 0.014
	k.lathe(METAL, [[0.0, r * 1.5, 0.7], [0.04, r * 1.5], [0.06, r], [(z0 - z1) - 0.06, r], [(z0 - z1) - 0.03, r * 1.35], [(z0 - z1), r * 1.35, 0.7]],
		Vector3(x, y, z0), Vector3(x, y, z1), Transform3D.IDENTITY, 12)
	k.cylinder(METAL, Vector3(x, y + r, (z0 + z1) * 0.5 + 0.01), Vector3(x, y + r + 0.012, (z0 + z1) * 0.5 + 0.01), 0.007, Transform3D.IDENTITY, 8)
	for z: float in [z0 - 0.06, z1 + 0.06]:
		k.rbox(METAL, Vector3(x * 0.5, (y + 0.03) * 0.5, z), Vector3(0.016, y - 0.03, 0.016), Transform3D.IDENTITY, 0.3, 0.8, 6)


# ---------------------------------------------------------------- Granaten

static func _m24(k: MeshKit) -> void:
	var olive := Color(0.24, 0.26, 0.2)
	# Kopf (Sprengkörper) oben, Holzstiel nach unten; Schwerpunkt etwa im unteren Kopfdrittel
	k.lathe(olive, [[0.0, 0.03, 0.7], [0.006, 0.036], [0.07, 0.036], [0.077, 0.03, 0.8], [0.08, 0.012, 0.6]],
		Vector3(0.0, -0.02, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 16)
	k.lathe(METAL, [[0.0, 0.016], [0.016, 0.016]], Vector3(0.0, -0.036, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 10)
	k.lathe(Color(0.47, 0.34, 0.2), [[0.0, 0.0125, 0.9], [0.26, 0.0125, 1.0], [0.265, 0.014, 0.9]],
		Vector3(0.0, -0.3, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 10)
	k.lathe(METAL, [[0.0, 0.015, 0.8], [0.02, 0.015], [0.026, 0.01, 0.7]], Vector3(0.0, -0.326, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 10)


static func _f1(k: MeshKit) -> void:
	var olive := Color(0.26, 0.29, 0.2)
	# "Zitrone" mit Rillen (Ringe hell/dunkel und Längsrillen über die Segmentzahl)
	var prof := []
	for i in 13:
		var t := float(i) / 12.0
		var y := lerpf(-0.045, 0.04, t)
		var r := sin(t * PI) * 0.028 + 0.004
		if i % 3 == 0 and i > 0 and i < 12:
			r *= 0.92
		prof.append([y, r, 0.65 if i % 3 == 0 else 1.0])
	k.lathe(olive, prof, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 16, false, false)
	# Zünder mit Bügel und Ring
	k.lathe(METAL, [[0.0, 0.011], [0.022, 0.009]], Vector3(0.0, 0.038, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 10)
	k.sweep(METAL, PackedVector3Array([Vector3(0.0, 0.058, 0.0), Vector3(0.0, 0.06, 0.02), Vector3(0.0, 0.03, 0.032), Vector3(0.0, -0.01, 0.032)]),
		0.007, 0.0025, Vector3.FORWARD, Transform3D.IDENTITY, 4, 4.0)
	var ring := PackedVector3Array()
	for i in 10:
		var a := TAU * float(i) / 10.0
		ring.append(Vector3(0.016 + cos(a) * 0.014, 0.05 + sin(a) * 0.014, -0.012))
	k.sweep(METAL, ring, 0.0022, 0.0022, Vector3.FORWARD, Transform3D.IDENTITY, 4, 2.0, true)
