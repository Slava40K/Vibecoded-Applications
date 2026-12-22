class_name SoldierMeshes
extends RefCounted
## Detaillierte Soldatenmodelle (Graphics-Modelling), aus MeshKit-Formen gebaut.
## Je Fraktion und Körperteil ein ArrayMesh, einmal gebaut und von allen
## Soldaten geteilt. Die Teile passen zu den Gelenken in SoldierModel:
##   hips     Hüfte (Ursprung im Hüftgelenk)
##   torso    Oberkörper ab Hüfte, Hals bei y 0.52, Kopfgelenk bei y 0.55
##   head     Kopf mit Gesicht, Ohren, Haaransatz und Helm (Ursprung im Kopfgelenk)
##   thigh    Oberschenkel entlang -Y (0.46 m), Knie unten
##   shin     Unterschenkel mit Stiefel und Fuß, Sohle bei y -0.46
##   upper_arm, forearm_l / forearm_r (Ärmel mit Hand am Ende, y -0.28;
##            die Hände sind gespiegelt, der Daumen liegt jeweils innen am Griff;
##            forearm ohne Seite ist die rechte Hand)
## Modelle schauen nach -Z.
##
## Überarbeitung 21.12.2026 (mehr Polygone und Details):
## - Kopf als eine verformte Fläche mit Stirn, Brauenbogen, Augenhöhlen, Wangenknochen,
##   Kiefer und Kinn, dazu Nase, Augen mit Lidern, Brauen, Lippen, geformte Ohren und
##   Haaransatz. Helme mit feinerem Rund, Bördelrand, Futter und Nieten.
## - Hände als geschlossene Faust mit vier gekrümmten Fingern, Knöcheln, Daumenballen
##   und Daumen, linke und rechte Hand gespiegelt.
## - Uniformen mit Taschen, Patten, Knöpfen, Kragenspiegeln, Hoheitsabzeichen,
##   Ärmelaufschlägen, Falten; Stiefel mit Schaftfalten, Absatz und Sohlenrand.
## - Waffen mit Visier, Korn, Laufringen, Riemenbügeln, Abzug, Kühlöffnungen, Schrauben.
##
## Überarbeitung 22.12.2026 (Uniform-Variation und Helm):
## - Stahlhelm M35 neu geformt ([method _helmet_m35]): schmalere, hohe Glocke mit Knick,
##   kurzer Schirm auf Brauenhöhe, Rand über den Ohren, ausgestellter Nackenschutz, Tarnband.
## - Ausrüstung je Waffe ([code]u["kit"][/code]): Patronentaschen, MP-Magazintaschen oder
##   Pistolen- und Werkzeugtasche; dazu wahlweise Kochgeschirr, Zeltbahn, Gamaschen,
##   bei der Roten Armee mit oder ohne Mantelrolle. Die Ausprägung kommt aus
##   [method SoldierModel.uniform_for]; der Cache unterscheidet Teile nur nach den Feldern,
##   die sie wirklich verändern ([constant PART_FIELDS]).
##
## Performance: Jedes Teil ist eine einzige Fläche (Farbe in der Vertex-Farbe, ein
## gemeinsames Material, also ein Draw-Call je Teil statt einem je Farbe) und hat drei
## Detailstufen (LOD, siehe [constant LOD_LEVELS]), die Godot nach der Bildschirmgröße
## wählt: aus RTS-Entfernung zeichnet die Grafikkarte weniger Dreiecke als vor der
## Überarbeitung, nur in der Nahansicht die volle Stufe.

## Felder des Uniform-Wörterbuchs, von denen jedes Teil abhängt (für den Cache-Schlüssel,
## siehe [method _variant_key]). Ändert ein Bauplan ein weiteres Feld, muss es hier stehen.
const PART_FIELDS := {
	&"hips": ["trousers"],
	&"torso": ["tunic", "collar", "boards", "gear", "bag", "canister", "roll", "roll_on", "kit", "pouch",
			"flask", "mess_tin", "zeltbahn", "zeltbahn_color", "style", "camo", "bandolier", "bandolier_color", "gasmask"],
	&"head": ["helmet", "helmet_band", "hair", "headgear", "cap", "helmet_camo", "helmet_foliage"],
	&"thigh": ["trousers", "style"],
	&"shin": ["trousers", "boots", "puttees", "gaiters", "gaiter_color", "boot_style"],
	&"upper_arm": ["tunic", "camo", "medic_band"],
	&"forearm": ["tunic", "camo"],
	&"forearm_l": ["tunic", "camo"],
	&"forearm_r": ["tunic", "camo"],
}

## Heller Kennring der Rauchgranate.
const SMOKE_BAND := Color(0.72, 0.7, 0.62)
## Armbinde der Sanitäter: verschmutztes Weiß und dunkles Rot.
const MEDIC_WHITE := Color(0.74, 0.71, 0.64)
const MEDIC_RED := Color(0.72, 0.1, 0.08)

## Modelllängen (m) für Waffen, die in den Spieldaten noch fehlen könnten.
const WEAPON_LENGTHS := {
	&"mg42": 1.22, &"stg44": 0.94, &"g43": 1.13, &"fg42": 0.975, &"pps43": 0.82,
	&"panzerfaust": 1.04, &"ptrd41": 2.0, &"kar98k_scope": 1.11, &"mosin_scope": 1.23,
}
## Detailstufen: [Qualität (Faktor auf Segmente und Ringe), kleine Einzelheiten, Fehler in m].
## Der Fehler ist die größte Abweichung der Stufe von der feinsten; Godot nimmt eine Stufe,
## sobald dieser Fehler auf dem Bildschirm kleiner als ein Pixel ist (bei 1080p etwa ab 6 m
## bzw. 20 m Abstand).
const LOD_LEVELS := [[1.0, true, 0.0], [0.55, true, 0.006], [0.3, false, 0.02]]
## Faust: Mitte des Griffs im Bauplan von [method _fist], Lage dieser Mitte im Unterarm und
## Drehung um die Unterarmachse (links, rechts), gemessen an den Haltungen in SoldierModel.
const FIST_CENTER := Vector3(0.0, -0.318, -0.016)
const FIST_GRIP := Vector3(0.0, -0.293, -0.002)
const FIST_TWIST: Array[float] = [0.38, -0.69]
## Seite des Daumens (Vorzeichen in lokalem X des Unterarms) für linke und rechte Hand.
const THUMB_SIDE := {&"forearm_l": -1.0, &"forearm_r": 1.0, &"forearm": 1.0}

const SKIN := Color(0.74, 0.57, 0.46)
const LIP := Color(0.67, 0.48, 0.41)
const EYE_WHITE := Color(0.72, 0.68, 0.62)
const EYE := Color(0.08, 0.07, 0.06)
const WOOD := Color(0.40, 0.25, 0.13)
const WOOD_DARK := Color(0.28, 0.17, 0.09)
const METAL := Color(0.13, 0.13, 0.14)
const METAL_DARK := Color(0.08, 0.08, 0.085)
const BAKELITE := Color(0.1, 0.08, 0.07)
const LEATHER := Color(0.12, 0.09, 0.07)
const SOLE := Color(0.05, 0.045, 0.04)
const FLESH := Color(0.42, 0.05, 0.04)
const BONE := Color(0.82, 0.76, 0.64)
## Haarfarbe je Fraktion (Nacken und Schläfen unter dem Helm).
const HAIR := [Color(0.27, 0.2, 0.12), Color(0.19, 0.14, 0.1)]

## Kopfform: Mittelpunkt und Halbachse in der Höhe, Radien Seite/vorne/hinten und je Höhe
## ein Faktor darauf [y, Seite, vorne, hinten] (Kiefer schmaler, Kinn vorne, Nacken eingezogen).
const HEAD_CY := 0.09
const HEAD_RY := 0.125
const HEAD_R := Vector3(0.088, 0.098, 0.103)
## Halbachsen des Koppels (x seitlich, z vorne/hinten) für [method _belt_xf].
const BELT_R := Vector2(0.187, 0.137)
## Stahlhelm M35: Scheitelhöhe, Lage des Knicks im Profil (0..1) und Sitz auf dem Kopf.
const M35_TOP := 0.248
const M35_KNICK := 0.7
const M35_OFFSET := Vector3(0.0, 0.002, 0.004)
const HEAD_MOD := [
	[0.215, 1.0, 1.0, 1.0], [0.14, 1.0, 1.0, 1.03], [0.1, 1.0, 1.0, 1.0], [0.07, 0.97, 1.0, 0.93],
	[0.035, 0.82, 1.06, 0.76], [0.0, 0.74, 1.03, 0.56], [-0.035, 0.7, 0.9, 0.5],
]

const GRIME_SHADER: Shader = preload("res://assets/shaders/grime.gdshader")

static var _cache: Dictionary = {}
static var _materials: Dictionary = {}
static var _vertex_material: ShaderMaterial


## Material für eine Farbe (für Bauteile, die noch eine Fläche je Farbe haben, z. B. den
## Fahnenmast): Schmutz-Shader mit Pixel-Look, siehe assets/shaders/grime.gdshader.
static func material_for(c: Color) -> ShaderMaterial:
	var key := c.to_html()
	if not _materials.has(key):
		var m := _grime_material()
		m.set_shader_parameter(&"albedo", Color(c.r, c.g, c.b))
		_materials[key] = m
	return _materials[key]


## Gemeinsames Material aller Soldaten, Waffen und Granaten: wie [method material_for], die
## Farbe kommt aber aus der Vertex-Farbe (eine Fläche je Teil, siehe MeshKit.vertex_albedo).
static func vertex_material() -> ShaderMaterial:
	if _vertex_material == null:
		_vertex_material = _grime_material()
		_vertex_material.set_shader_parameter(&"vertex_albedo", true)
	return _vertex_material


static func _grime_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GRIME_SHADER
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
	return m


## Mesh für ein Körperteil (eine Fläche mit drei LODs). [param material_for] wird nicht mehr
## gebraucht (gemeinsames [method vertex_material]) und bleibt nur für bestehende Aufrufer.
static func part(faction: int, name: StringName, u: Dictionary, _material_for: Callable = Callable()) -> ArrayMesh:
	var key := "%d_%s%s" % [faction, name, _variant_key(name, u)]
	if not _cache.has(key):
		var builder: Callable
		match name:
			&"hips": builder = func(k: MeshKit) -> void: _hips(k, u)
			&"torso": builder = func(k: MeshKit) -> void: _torso(k, u, faction)
			&"head": builder = func(k: MeshKit) -> void: _head(k, u, faction)
			&"thigh": builder = func(k: MeshKit) -> void: _thigh(k, u, faction)
			&"shin": builder = func(k: MeshKit) -> void: _shin(k, u, faction)
			&"upper_arm": builder = func(k: MeshKit) -> void: _upper_arm(k, u)
			&"forearm", &"forearm_l", &"forearm_r":
				var side: float = THUMB_SIDE[name]
				builder = func(k: MeshKit) -> void: _forearm(k, u, faction, side)
			&"stump": builder = func(k: MeshKit) -> void: _stump(k)
			_: builder = func(_k: MeshKit) -> void: pass
		var body := builder
		builder = func(k: MeshKit) -> void:
			_setup_paint(k, u)
			body.call(k)
		_cache[key] = _lod(builder)
	return _cache[key]


## Schlüssel der Ausprägung eines Teils: nur die Felder aus [constant PART_FIELDS], die das
## Teil wirklich verändern. So teilen sich Soldaten mit gleicher Hose dieselben Beine, auch
## wenn Helm oder Ausrüstung verschieden sind (weniger Meshes im Speicher).
static func _variant_key(name: StringName, u: Dictionary) -> String:
	var fields: Array = PART_FIELDS.get(name, [])
	var parts := PackedStringArray()
	for f: String in fields:
		if u.has(f):
			parts.append("%s=%s" % [f, u[f]])
	return "" if parts.is_empty() else "_" + str(hash(",".join(parts)))


## Waffe im Raum des Waffenhalters: Kolbenende bei z +0.25, Mündung bei z 0.25 - length.
## [param material_for] wird nicht mehr gebraucht (siehe [method part]).
static func weapon(weapon_id: StringName, length: float, _material_for: Callable = Callable()) -> ArrayMesh:
	var key := "w_%s" % weapon_id
	if not _cache.has(key):
		_cache[key] = _lod(func(k: MeshKit) -> void: _weapon(k, weapon_id, length))
	return _cache[key]


## Handgranate: 0 = Stielhandgranate M24, 1 = F-1, 2 = Rauchgranate (Stiel, heller
## Ring am Kopf). Ursprung im Schwerpunkt, Achse +Y.
## [param material_for] wird nicht mehr gebraucht (siehe [method part]).
static func grenade(kind: int, _material_for: Callable = Callable()) -> ArrayMesh:
	var key := "g_%d" % kind
	if not _cache.has(key):
		_cache[key] = _lod(func(k: MeshKit) -> void:
			if kind == 0:
				_m24(k)
			elif kind == 1:
				_f1(k)
			else:
				_m24(k)
				k.lathe(SMOKE_BAND, [[0.0, 0.037], [0.022, 0.037]], Vector3(0.0, 0.012, 0.0), Vector3.UP, Transform3D.IDENTITY, 20))
	return _cache[key]


## Zahl der Dreiecke eines Meshes in der feinsten Stufe (lod = 0) oder in LOD lod (1, 2;
## fehlt die Stufe, zählt die gröbste vorhandene). Für Tests und Performance-Messungen.
static func triangle_count(mesh: Mesh, lod := 0) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var main := (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var d := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
		var lods: Array = d.get("lods", [])
		if lod <= 0 or lods.is_empty():
			n += main
			continue
		var level: Dictionary = lods[mini(lod, lods.size()) - 1]
		var bytes := 2 if int(d.get("vertex_count", 0)) <= 65535 else 4
		n += (level["index_data"] as PackedByteArray).size() / bytes / 3
	return n


## Zahl der Detailstufen der ersten Fläche (ohne die feinste).
static func lod_count(mesh: Mesh) -> int:
	if mesh.get_surface_count() == 0:
		return 0
	return (RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", []) as Array).size()


static func _lod(builder: Callable) -> ArrayMesh:
	return MeshKit.build_lod_mesh(builder, LOD_LEVELS, vertex_material())


## Glockenkurve für Beulen und Dellen im Gesicht.
static func _g(dx: float, dy: float, sx: float, sy: float) -> float:
	return exp(-(dx * dx) / (sx * sx) - (dy * dy) / (sy * sy))


# ---------------------------------------------------------------- Körper

static func _hips(k: MeshKit, u: Dictionary) -> void:
	var trousers: Color = u["trousers"]
	k.tube(trousers, [
		[-0.17, 0.12, 0.095, 0.0, 0.55],
		[-0.14, 0.15, 0.108, 0.0, 0.7],
		[-0.1, 0.165, 0.116, 0.0, 0.82],
		[-0.05, 0.171, 0.12, 0.0, 0.92],
		[0.0, 0.173, 0.121, 0.0, 1.0],
		[0.05, 0.171, 0.12, 0.0, 1.0],
		[0.085, 0.167, 0.117, 0.0, 0.95],
	], Transform3D.IDENTITY, 28, 2.4)
	if k.fine:
		# Hosenschlitz und Gesäßnaht als dunkle Leisten
		k.rbox(trousers, Vector3(0.0, -0.09, -0.118), Vector3(0.022, 0.1, 0.008), Transform3D.IDENTITY, 0.3, 0.7, 8)
		k.rbox(trousers, Vector3(0.0, -0.07, 0.117), Vector3(0.006, 0.12, 0.006), Transform3D.IDENTITY, 0.3, 0.65, 8)


static func _torso(k: MeshKit, u: Dictionary, faction: int) -> void:
	var tunic: Color = u["tunic"]
	var gear: Color = u["gear"]
	# Feldbluse: Rock über der Hüfte, Brust, Schulterlinie bis zu den Armgelenken
	k.tube(tunic, [
		[-0.115, 0.181, 0.13, 0.0, 0.6],
		[-0.1, 0.18, 0.13, 0.0, 0.78],
		[-0.05, 0.178, 0.128, 0.0, 0.92],
		[0.02, 0.175, 0.125, 0.0, 0.88],
		[0.1, 0.172, 0.122, 0.0, 0.85],
		[0.15, 0.176, 0.124, -0.003, 0.95],
		[0.22, 0.186, 0.13, -0.006, 1.0],
		[0.29, 0.196, 0.134, -0.008, 1.0],
		[0.35, 0.205, 0.133, -0.007, 1.0],
		[0.4, 0.216, 0.13, -0.005, 1.0],
		[0.44, 0.228, 0.124, -0.003, 0.98],
		[0.47, 0.226, 0.115, 0.0, 0.95],
		[0.495, 0.196, 0.101, 0.0, 0.9],
		[0.515, 0.14, 0.086, 0.0, 0.85],
		[0.535, 0.08, 0.066, 0.0, 0.8],
	], Transform3D.IDENTITY, 32, 2.6)
	# Kragen und Hals mit Kehlkopf
	k.tube(u.get("collar", tunic), [
		[0.49, 0.074, 0.068, 0.0, 0.7], [0.53, 0.071, 0.066, -0.002, 0.85], [0.565, 0.068, 0.062, -0.003, 0.95],
		[0.578, 0.064, 0.058, -0.003, 0.75],
	], Transform3D.IDENTITY, 24)
	k.tube(SKIN, [[0.52, 0.049, 0.047, 0.0, 0.7], [0.57, 0.046, 0.045, 0.0, 0.85], [0.625, 0.044, 0.044]], Transform3D.IDENTITY, 18)
	if k.fine:
		k.ellipsoid(SKIN, Vector3(0.0, 0.59, -0.04), Vector3(0.011, 0.014, 0.008), Transform3D.IDENTITY, 8, 5, 0.9)
	# Schulterklappen mit Knopf
	for side: float in [-1.0, 1.0]:
		k.rbox(u.get("boards", tunic), Vector3(0.15 * side, 0.488, -0.004), Vector3(0.05, 0.012, 0.12),
				Transform3D(Basis(Vector3.FORWARD, -0.32 * side), Vector3.ZERO), 0.3, 0.85, 10)
		if k.fine:
			k.ellipsoid(METAL if faction == 0 else gear, Vector3(0.112 * side, 0.51, -0.04), Vector3(0.007, 0.004, 0.007), Transform3D.IDENTITY, 8, 3)
	# Koppel mit Schloss
	k.tube(gear, [
		[0.035, 0.184, 0.134, 0.0, 0.6], [0.04, 0.187, 0.137], [0.085, 0.187, 0.137], [0.09, 0.184, 0.134, 0.0, 0.6],
	], Transform3D.IDENTITY, 32, 2.6)
	if faction == 0 and u.get("style", &"line") == &"fj":
		_fj_smock(k, u)
		if u.get("bandolier", false):
			_fj_bandolier(k, u.get("bandolier_color", Color(0.36, 0.38, 0.29)))
		_wehrmacht_gear(k, u)
	elif faction == 0:
		_wehrmacht_tunic(k, u)
		_wehrmacht_gear(k, u)
	else:
		_soviet_tunic(k, u)
		_soviet_gear(k, u)


## Feldbluse M40: fünf Knöpfe, vier aufgesetzte Taschen mit Patten, Kragenspiegel, Adler.
static func _wehrmacht_tunic(k: MeshKit, u: Dictionary) -> void:
	var tunic: Color = u["tunic"]
	# Koppelschloss
	k.rbox(Color(0.3, 0.31, 0.29), Vector3(0.0, 0.063, -0.139), Vector3(0.062, 0.05, 0.012), Transform3D.IDENTITY, 0.3, 1.0, 10)
	if k.fine:
		k.ellipsoid(Color(0.2, 0.21, 0.2), Vector3(0.0, 0.064, -0.146), Vector3(0.017, 0.017, 0.003), Transform3D.IDENTITY, 10, 4)
	# Knopfleiste
	k.rbox(tunic, Vector3(0.0, 0.3, -0.131), Vector3(0.03, 0.4, 0.006), Transform3D.IDENTITY, 0.3, 0.8, 8)
	if k.fine:
		for i in 5:
			k.ellipsoid(Color(0.22, 0.23, 0.21), Vector3(0.0, 0.13 + 0.078 * i, -0.137), Vector3(0.008, 0.008, 0.004), Transform3D.IDENTITY, 8, 3)
	for side: float in [-1.0, 1.0]:
		# Brusttaschen mit Falte und gezackter Patte
		k.rbox(tunic, Vector3(0.09 * side, 0.355, -0.127), Vector3(0.085, 0.095, 0.016), Transform3D.IDENTITY, 0.15, 0.85, 10)
		k.rbox(tunic, Vector3(0.09 * side, 0.4, -0.133), Vector3(0.09, 0.03, 0.012), Transform3D.IDENTITY, 0.2, 0.7, 10)
		# Rocktaschen unter dem Koppel
		k.rbox(tunic, Vector3(0.115 * side, -0.045, -0.127), Vector3(0.09, 0.1, 0.018), Transform3D(Basis(Vector3.UP, 0.25 * side), Vector3.ZERO), 0.15, 0.85, 10)
		k.rbox(tunic, Vector3(0.115 * side, 0.005, -0.134), Vector3(0.095, 0.028, 0.012), Transform3D(Basis(Vector3.UP, 0.25 * side), Vector3.ZERO), 0.2, 0.7, 10)
		if k.fine:
			k.ellipsoid(Color(0.22, 0.23, 0.21), Vector3(0.09 * side, 0.392, -0.141), Vector3(0.007, 0.007, 0.004), Transform3D.IDENTITY, 8, 3)
			k.ellipsoid(tunic, Vector3(0.09 * side, 0.382, -0.137), Vector3(0.018, 0.01, 0.004), Transform3D.IDENTITY, 8, 3, 0.75)
			# Kragenspiegel (Litzen) vorne am Kragen
			k.rbox(Color(0.55, 0.56, 0.5), Vector3(0.042 * side, 0.545, -0.06), Vector3(0.026, 0.012, 0.006),
					Transform3D(Basis(Vector3.UP, -0.6 * side), Vector3.ZERO), 0.3, 1.0, 8)
	if k.fine:
		# Hoheitsadler über der rechten Brusttasche (Träger rechts = +X)
		k.ellipsoid(Color(0.52, 0.53, 0.48), Vector3(0.09, 0.44, -0.135), Vector3(0.03, 0.008, 0.003), Transform3D.IDENTITY, 10, 3)
		k.ellipsoid(Color(0.52, 0.53, 0.48), Vector3(0.09, 0.432, -0.136), Vector3(0.006, 0.01, 0.003), Transform3D.IDENTITY, 6, 3)


## Gimnastjorka M43: Stehkragen, Brustleiste mit drei Knöpfen, braunes Koppel mit Sternschloss.
static func _soviet_tunic(k: MeshKit, u: Dictionary) -> void:
	var tunic: Color = u["tunic"]
	k.rbox(Color(0.42, 0.37, 0.2), Vector3(0.0, 0.063, -0.14), Vector3(0.058, 0.046, 0.01), Transform3D.IDENTITY, 0.3, 1.0, 10)
	if k.fine:
		k.ellipsoid(Color(0.3, 0.27, 0.14), Vector3(0.0, 0.064, -0.146), Vector3(0.014, 0.014, 0.003), Transform3D.IDENTITY, 5, 3)
	k.rbox(tunic, Vector3(0.0, 0.44, -0.124), Vector3(0.034, 0.13, 0.008), Transform3D.IDENTITY, 0.3, 0.8, 8)
	if k.fine:
		for i in 3:
			k.ellipsoid(Color(0.3, 0.3, 0.22), Vector3(0.0, 0.4 + 0.04 * i, -0.13), Vector3(0.007, 0.007, 0.004), Transform3D.IDENTITY, 8, 3)


## Lage eines Ausrüstungsteils am Koppel: [param phi] = Winkel um die Hochachse
## (0 vorne Mitte, positiv zur rechten Seite +X), [param y] Höhe, [param out] Abstand
## nach außen. Lokales -Z zeigt vom Körper weg, lokales +X entlang des Koppels.
static func _belt_xf(phi: float, y: float, out := 0.0) -> Transform3D:
	var p := Vector3(BELT_R.x * sin(phi), y, -BELT_R.y * cos(phi))
	var n := Vector3(p.x / (BELT_R.x * BELT_R.x), 0.0, p.z / (BELT_R.y * BELT_R.y)).normalized()
	var yaw := atan2(-n.x, -n.z)
	return Transform3D(Basis(Vector3.UP, yaw), p + n * out)


## Wehrmacht-Ausrüstung: Koppeltraggestell (Y-Riemen), Taschen je nach Waffe
## ([code]u["kit"][/code]: rifle = Patronentaschen, smg = MP-Magazintaschen, mg = Pistolentasche
## und MG-Werkzeugtasche), Brotbeutel mit Feldflasche (wahlweise mit Kochgeschirr),
## Gasmaskenbüchse, Spaten, Seitengewehr und wahlweise eine gerollte Zeltbahn.
static func _wehrmacht_gear(k: MeshKit, u: Dictionary) -> void:
	var gear: Color = u["gear"]
	var kit: StringName = u.get("kit", &"rifle")
	match kit:
		&"smg": _mp_pouches(k, u.get("pouch", Color(0.42, 0.38, 0.27)), gear)
		&"mg": _mg_belt(k, gear)
		_: _cartridge_pouches(k, gear)
	# Koppeltraggestell (Y-Riemen) mit Ringen, vorne an den Taschen eingehakt
	var low_x := 0.075 if kit == &"smg" else 0.1
	for side: float in [-1.0, 1.0]:
		k.sweep(gear, PackedVector3Array([
			Vector3(low_x * side, 0.1, -0.15), Vector3(0.108 * side, 0.25, -0.142), Vector3(0.115 * side, 0.4, -0.137),
			Vector3(0.112 * side, 0.48, -0.08), Vector3(0.1 * side, 0.49, 0.02), Vector3(0.07 * side, 0.43, 0.127),
			Vector3(0.0, 0.3, 0.137),
		]), 0.02, 0.0045, Vector3.UP, Transform3D.IDENTITY, 8, 4.0)
		k.sweep(Color(0.25, 0.25, 0.24), _ring_path(Vector3(0.112 * side, 0.4, -0.143), 0.012, Vector3.FORWARD, k.seg(10, 6)),
				0.0028, 0.0028, Vector3.UP, Transform3D.IDENTITY, 4, 2.0, true)
	k.sweep(gear, PackedVector3Array([Vector3(0.0, 0.3, 0.137), Vector3(0.0, 0.18, 0.134), Vector3(0.0, 0.09, 0.142)]),
		0.02, 0.0045, Vector3.UP, Transform3D.IDENTITY, 8, 4.0)
	# Brotbeutel rechts hinten mit Klappe und Riemen, Feldflasche mit Becher daran
	var bag: Color = u["bag"]
	k.rbox(bag, Vector3(0.15, -0.015, 0.1), Vector3(0.075, 0.18, 0.2), Transform3D.IDENTITY, 0.35, 0.9, 12)
	k.rbox(bag, Vector3(0.19, 0.035, 0.1), Vector3(0.014, 0.095, 0.202), Transform3D.IDENTITY, 0.35, 0.72, 10)
	for z: float in [0.05, 0.15]:
		k.rbox(LEATHER, Vector3(0.195, 0.03, z), Vector3(0.006, 0.085, 0.013), Transform3D.IDENTITY, 0.3, 0.9, 8)
	var flask := Transform3D(Basis.IDENTITY, Vector3(0.205, -0.005, 0.17))
	k.tube(u.get("flask", Color(0.25, 0.22, 0.16)), [
		[-0.105, 0.025, 0.018, 0.0, 0.6], [-0.095, 0.04, 0.028, 0.0, 0.8], [-0.07, 0.046, 0.031], [0.0, 0.046, 0.031],
		[0.025, 0.04, 0.027, 0.0, 0.9], [0.042, 0.022, 0.016, 0.0, 0.8], [0.05, 0.012, 0.012, 0.0, 0.7],
	], flask, 18)
	k.lathe(Color(0.08, 0.08, 0.07), [[0.0, 0.031, 0.7], [0.004, 0.033], [0.045, 0.034], [0.048, 0.031, 0.7]],
		Vector3(0.205, -0.005, 0.17), Vector3(0.205, -0.105, 0.17), Transform3D.IDENTITY, 18)
	k.sweep(LEATHER, PackedVector3Array([Vector3(0.205, 0.045, 0.141), Vector3(0.205, -0.045, 0.137), Vector3(0.205, -0.105, 0.139)]),
		0.008, 0.002, Vector3.BACK, Transform3D.IDENTITY, 6, 4.0)
	if u.get("mess_tin", false):
		# Kochgeschirr M31 außen auf dem Brotbeutel, mit Riemen
		var tin := Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(0.208, 0.0, 0.055))
		k.tube(Color(0.3, 0.31, 0.24), [
			[-0.07, 0.016, 0.04, 0.0, 0.7], [-0.064, 0.024, 0.048, 0.0, 0.85], [0.04, 0.024, 0.048], [0.05, 0.026, 0.05, 0.0, 0.8],
			[0.07, 0.024, 0.046, 0.0, 0.9], [0.076, 0.016, 0.036, 0.0, 0.8],
		], tin, 16, 2.6)
		k.rbox(LEATHER, Vector3(0.0, 0.0, 0.0), Vector3(0.056, 0.012, 0.104), tin, 0.3, 0.8, 8)
	# Gasmaskenbüchse (geriffelt) hinten links mit Deckel, Trageriemen über die rechte Schulter
	var rings := []
	if k.fine:
		for i in 13:
			var y := -0.12 + 0.02 * i
			var r := 0.055 if i % 3 != 1 else 0.051
			rings.append([y, r, r, 0.0, 1.0 if i % 3 != 1 else 0.7])
	else:
		rings = [[-0.12, 0.055, 0.055, 0.0, 0.8], [0.12, 0.055, 0.055, 0.0, 0.9]]
	rings.append([0.13, 0.057, 0.057, 0.0, 0.8])
	rings.append([0.15, 0.052, 0.052, 0.0, 0.7])
	var canister_xf := Transform3D(Basis.from_euler(Vector3(0.12, 0.0, 0.0)), Vector3(-0.1, 0.06, 0.2))
	k.tube(u["canister"], rings, canister_xf, 20)
	if k.fine:
		k.rbox(LEATHER, Vector3(0.0, 0.1, -0.056), Vector3(0.012, 0.05, 0.006), canister_xf, 0.3, 0.9, 8)
	# Zeltbahn, gerollt quer über dem Koppel am Rücken (wahlweise)
	if u.get("zeltbahn", false):
		var zc: Color = u.get("zeltbahn_color", Color(0.4, 0.39, 0.3))
		k.cylinder(zc, Vector3(-0.15, 0.25, 0.166), Vector3(0.15, 0.25, 0.166), 0.034, Transform3D.IDENTITY, 12)
		for x: float in [-0.09, 0.09]:
			k.cylinder(LEATHER, Vector3(x - 0.007, 0.25, 0.166), Vector3(x + 0.007, 0.25, 0.166), 0.037, Transform3D.IDENTITY, 12)
	# Klappspaten links an der Hüfte: Lederschuh mit Riemen, Holzstiel
	k.rbox(LEATHER, Vector3(-0.19, -0.08, 0.06), Vector3(0.025, 0.17, 0.14), Transform3D.IDENTITY, 0.4, 0.9, 10)
	k.cylinder(WOOD, Vector3(-0.19, 0.0, 0.06), Vector3(-0.19, 0.12, 0.08), 0.012, Transform3D.IDENTITY, 10)
	if k.fine:
		k.rbox(Color(0.2, 0.15, 0.1), Vector3(-0.19, -0.03, 0.06), Vector3(0.029, 0.012, 0.145), Transform3D.IDENTITY, 0.3, 0.8, 8)
	# Seitengewehr in der Scheide mit Griff
	var bayonet := Transform3D(Basis.from_euler(Vector3(0.2, 0.0, 0.0)), Vector3.ZERO)
	k.rbox(METAL, Vector3(-0.175, -0.07, -0.005), Vector3(0.018, 0.24, 0.028), bayonet, 0.4, 0.95, 10)
	k.rbox(WOOD_DARK, Vector3(-0.175, 0.07, -0.005), Vector3(0.02, 0.07, 0.03), bayonet, 0.4, 0.9, 10)
	k.rbox(LEATHER, Vector3(-0.175, 0.0, -0.005), Vector3(0.024, 0.06, 0.034), bayonet, 0.35, 0.85, 10)


## Zwei Patronentaschen 1911 (Gewehrschützen): je drei Fächer mit Deckel und Knopf,
## dem Koppel entlang vom Schloss bis zur Seite (grobe Stufe: ein Block je Seite).
static func _cartridge_pouches(k: MeshKit, gear: Color) -> void:
	for side: float in [-1.0, 1.0]:
		if not k.fine:
			k.rbox(gear, Vector3.ZERO, Vector3(0.15, 0.085, 0.042), _belt_xf(0.56 * side, 0.056, 0.02), 0.3, 0.85, 10)
			continue
		for i in 3:
			var xf := _belt_xf((0.33 + 0.26 * i) * side, 0.056, 0.021)
			k.rbox(gear, Vector3.ZERO, Vector3(0.047, 0.082, 0.04), xf, 0.3, 0.9, 10)
			k.rbox(gear, Vector3(0.0, 0.034, -0.002), Vector3(0.05, 0.02, 0.045), xf, 0.3, 0.62, 10)
			k.rbox(gear, Vector3(0.0, 0.015, -0.022), Vector3(0.012, 0.03, 0.004), xf, 0.3, 0.75, 6)
			k.ellipsoid(Color(0.22, 0.22, 0.2), Vector3(0.0, 0.006, -0.024), Vector3(0.0045, 0.0045, 0.003), xf, 6, 3)


## Zwei Magazintaschen der MP 40 aus Segeltuch, je drei lange Fächer mit Lederlaschen,
## vorne links und rechts am Koppel, unten leicht nach außen gekippt.
static func _mp_pouches(k: MeshKit, canvas: Color, gear: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var xf := _belt_xf(0.6 * side, 0.0, 0.019) * Transform3D(Basis(Vector3.FORWARD, -0.2 * side), Vector3.ZERO)
		# Taschenkörper hängt vom Koppel nach unten (Oberkante bei y 0.1)
		k.rbox(canvas, Vector3(0.0, -0.012, 0.0), Vector3(0.118, 0.22, 0.036), xf, 0.25, 0.92, 10)
		for i in 3:
			var x := (float(i) - 1.0) * 0.038
			# Fächer als Wülste, Deckel mit Lasche und Druckknopf
			if k.fine:
				k.rbox(canvas, Vector3(x, -0.02, -0.018), Vector3(0.034, 0.2, 0.008), xf, 0.4, 1.0, 8)
			k.rbox(canvas * 0.92, Vector3(x, 0.078, -0.004), Vector3(0.038, 0.046, 0.042), xf, 0.3, 0.75, 8)
			k.rbox(LEATHER, Vector3(x, 0.04, -0.024), Vector3(0.011, 0.07, 0.005), xf, 0.3, 0.85, 6)
			if k.fine:
				k.ellipsoid(Color(0.32, 0.31, 0.28), Vector3(x, 0.01, -0.027), Vector3(0.004, 0.004, 0.003), xf, 6, 3)
		# Lederne Gürtelschlaufe oben
		k.rbox(gear, Vector3(0.0, 0.09, 0.0), Vector3(0.09, 0.03, 0.04), xf, 0.3, 0.7, 8)


## MG-Schütze: Pistolentasche P08 vorne links, MG-Werkzeugtasche vorne rechts.
static func _mg_belt(k: MeshKit, gear: Color) -> void:
	var holster := _belt_xf(-0.7, 0.03, 0.026) * Transform3D(Basis(Vector3.FORWARD, 0.3), Vector3.ZERO)
	k.rbox(gear, Vector3(0.0, -0.01, 0.0), Vector3(0.07, 0.13, 0.045), holster, 0.45, 0.9, 10)
	k.rbox(gear, Vector3(0.012, 0.05, -0.004), Vector3(0.08, 0.06, 0.052), holster, 0.45, 0.7, 10)
	k.ellipsoid(Color(0.22, 0.22, 0.2), Vector3(0.015, 0.03, -0.028), Vector3(0.005, 0.005, 0.003), holster, 6, 3)
	var tools := _belt_xf(0.55, 0.05, 0.024)
	k.rbox(gear, Vector3.ZERO, Vector3(0.11, 0.075, 0.042), tools, 0.35, 0.88, 10)
	k.rbox(gear, Vector3(0.0, 0.03, -0.002), Vector3(0.115, 0.022, 0.047), tools, 0.35, 0.65, 10)
	for x: float in [-0.03, 0.03]:
		k.rbox(gear * 1.4, Vector3(x, 0.01, -0.023), Vector3(0.01, 0.04, 0.004), tools, 0.3, 0.8, 6)


## Rote Armee: Patronentaschen (Gewehr), Magazintasche (MP: [code]u["kit"] == &"smg"[/code])
## oder Werkzeugtasche (MG), wahlweise die Mantelrolle ([code]u["roll"][/code]), Brotbeutel,
## Feldflasche und Spaten.
static func _soviet_gear(k: MeshKit, u: Dictionary) -> void:
	var gear: Color = u["gear"]
	var kit: StringName = u.get("kit", &"rifle")
	match kit:
		&"smg":
			# Segeltuchtasche für Trommel- oder Stangenmagazine rechts, Granatentasche links
			var canvas: Color = u.get("pouch", Color(0.44, 0.4, 0.27))
			var drum := _belt_xf(0.6, 0.03, 0.03)
			k.rbox(canvas, Vector3.ZERO, Vector3(0.13, 0.13, 0.058), drum, 0.4, 0.9, 10)
			k.rbox(canvas * 0.9, Vector3(0.0, 0.056, -0.003), Vector3(0.135, 0.03, 0.064), drum, 0.4, 0.7, 10)
			k.rbox(LEATHER, Vector3(0.0, 0.03, -0.031), Vector3(0.014, 0.05, 0.005), drum, 0.3, 0.85, 6)
			var gren := _belt_xf(-0.6, 0.045, 0.024)
			k.rbox(canvas, Vector3.ZERO, Vector3(0.08, 0.09, 0.045), gren, 0.4, 0.9, 10)
			k.rbox(canvas * 0.9, Vector3(0.0, 0.04, -0.002), Vector3(0.084, 0.022, 0.05), gren, 0.4, 0.7, 10)
		&"mg":
			var tools := _belt_xf(0.55, 0.05, 0.024)
			k.rbox(gear, Vector3.ZERO, Vector3(0.11, 0.075, 0.042), tools, 0.35, 0.88, 10)
			k.rbox(gear, Vector3(0.0, 0.03, -0.002), Vector3(0.115, 0.022, 0.047), tools, 0.35, 0.65, 10)
		_:
			# Patronentaschen vorne mit Deckel und Knopf
			for side: float in [-1.0, 1.0]:
				var xf := _belt_xf(0.45 * side, 0.06, 0.022)
				k.rbox(gear, Vector3.ZERO, Vector3(0.075, 0.075, 0.042), xf, 0.3, 0.9, 10)
				k.rbox(gear, Vector3(0.0, 0.036, -0.003), Vector3(0.079, 0.017, 0.048), xf, 0.3, 0.6, 10)
				if k.fine:
					k.ellipsoid(Color(0.3, 0.3, 0.22), Vector3(0.0, 0.018, -0.024), Vector3(0.005, 0.005, 0.003), xf, 6, 3)
	if u.get("roll_on", true):
		# Mantelrolle (Skatka) von der linken Schulter zur rechten Hüfte
		var path := PackedVector3Array()
		var n := k.seg(32, 12)
		var tilt := Basis.from_euler(Vector3(0.0, 0.0, -0.75))
		for i in n:
			var a := TAU * float(i) / float(n)
			path.append(Vector3(0.0, 0.27, 0.0) + tilt * Vector3(cos(a) * 0.29, 0.0, sin(a) * 0.17))
		k.sweep(u["roll"], path, 0.05, 0.045, Vector3.UP, Transform3D.IDENTITY, 16, 2.0, true, 0.9)
		# Riemen um die Rolle (dunkle Ringe), Falten der Rolle
		for a: float in [0.6, 2.5, 3.8, 5.6]:
			var c := Vector3(0.0, 0.27, 0.0) + tilt * Vector3(cos(a) * 0.29, 0.0, sin(a) * 0.17)
			var t := (tilt * Vector3(-sin(a) * 0.29, 0.0, cos(a) * 0.17)).normalized()
			k.cylinder(LEATHER, c - t * 0.012, c + t * 0.012, 0.054, Transform3D.IDENTITY, 16)
		if k.fine:
			for a: float in [1.2, 1.6, 3.1, 4.4, 4.9]:
				var c := Vector3(0.0, 0.27, 0.0) + tilt * Vector3(cos(a) * 0.29, 0.0, sin(a) * 0.17)
				var t := (tilt * Vector3(-sin(a) * 0.29, 0.0, cos(a) * 0.17)).normalized()
				k.cylinder(u["roll"] * 0.85, c - t * 0.004, c + t * 0.004, 0.051, Transform3D.IDENTITY, 12)
	# Brotbeutel (Sidor) auf dem Rücken, zugeschnürt
	k.ellipsoid(u["bag"], Vector3(0.0, 0.27, 0.17), Vector3(0.13, 0.14, 0.065), Transform3D.IDENTITY, 22, 12, 1.0, 0.7)
	k.ellipsoid(u["bag"], Vector3(0.0, 0.41, 0.16), Vector3(0.04, 0.03, 0.03), Transform3D.IDENTITY, 12, 6, 0.7)
	if k.fine:
		k.tube(gear, [[0.385, 0.026, 0.024, 0.0, 0.7], [0.395, 0.027, 0.025, 0.0, 0.7]], Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.16)), 12)
	for side: float in [-1.0, 1.0]:
		k.sweep(gear, PackedVector3Array([
			Vector3(0.06 * side, 0.41, 0.16), Vector3(0.11 * side, 0.48, 0.0), Vector3(0.12 * side, 0.4, -0.12),
			Vector3(0.13 * side, 0.18, -0.12),
		]), 0.014, 0.004, Vector3.UP, Transform3D.IDENTITY, 8, 4.0)
	# Feldflasche rechts im Bezug, Spaten links
	var flask := Transform3D(Basis.IDENTITY, Vector3(0.19, 0.0, 0.06))
	k.tube(Color(0.3, 0.27, 0.18), [
		[-0.105, 0.025, 0.018, 0.0, 0.6], [-0.095, 0.04, 0.028, 0.0, 0.8], [-0.07, 0.046, 0.031], [0.0, 0.046, 0.031],
		[0.025, 0.04, 0.027, 0.0, 0.9], [0.042, 0.022, 0.016, 0.0, 0.8], [0.05, 0.012, 0.012, 0.0, 0.7],
	], flask, 18)
	if k.fine:
		k.lathe(METAL, [[0.0, 0.011], [0.016, 0.011, 0.8]], Vector3(0.19, 0.05, 0.06), Vector3(0.19, 0.1, 0.06), Transform3D.IDENTITY, 10)
	k.rbox(Color(0.3, 0.28, 0.24), Vector3(-0.19, -0.08, 0.06), Vector3(0.02, 0.17, 0.14), Transform3D.IDENTITY, 0.4, 0.9, 10)
	k.cylinder(WOOD, Vector3(-0.19, 0.0, 0.06), Vector3(-0.19, 0.12, 0.08), 0.012, Transform3D.IDENTITY, 10)
	if u.get("gasmask", false):
		# Gasmaskentasche aus Segeltuch links an der Hüfte, Trageriemen über die rechte Schulter
		var bag_c: Color = u.get("pouch", Color(0.44, 0.4, 0.27))
		k.rbox(bag_c, Vector3(-0.21, -0.03, -0.075), Vector3(0.075, 0.15, 0.135), Transform3D.IDENTITY, 0.45, 0.9, 10)
		k.rbox(bag_c * 0.9, Vector3(-0.247, 0.01, -0.075), Vector3(0.012, 0.07, 0.138), Transform3D.IDENTITY, 0.4, 0.7, 8)
		k.rbox(LEATHER, Vector3(-0.252, -0.005, -0.075), Vector3(0.005, 0.05, 0.014), Transform3D.IDENTITY, 0.3, 0.85, 6)
		k.sweep(bag_c * 0.85, PackedVector3Array([
			Vector3(-0.2, 0.04, -0.09), Vector3(-0.14, 0.2, -0.14), Vector3(0.05, 0.42, -0.13), Vector3(0.16, 0.5, -0.03),
			Vector3(0.15, 0.45, 0.13), Vector3(0.0, 0.25, 0.155), Vector3(-0.15, 0.08, 0.13),
		]), 0.013, 0.003, Vector3.UP, Transform3D.IDENTITY, 6, 4.0)


static func _ring_path(center: Vector3, r: float, normal: Vector3, n: int) -> PackedVector3Array:
	var a := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := normal.cross(a).normalized()
	var path := PackedVector3Array()
	for i in n:
		var t := TAU * float(i) / float(n)
		path.append(center + (a * cos(t) + b * sin(t)) * r)
	return path


# ---------------------------------------------------------------- Kopf

## Glatter Verlauf der Kopf-Faktoren über die Höhe (Catmull-Rom durch HEAD_MOD).
static func _head_mod(y: float) -> Vector3:
	var n := HEAD_MOD.size()
	if y >= HEAD_MOD[0][0]:
		return Vector3(HEAD_MOD[0][1], HEAD_MOD[0][2], HEAD_MOD[0][3])
	for i in n - 1:
		var a: Array = HEAD_MOD[i]
		var b: Array = HEAD_MOD[i + 1]
		if y <= a[0] and y >= b[0]:
			var t: float = (y - float(a[0])) / (float(b[0]) - float(a[0]))
			var p0: Array = HEAD_MOD[maxi(i - 1, 0)]
			var p3: Array = HEAD_MOD[mini(i + 2, n - 1)]
			var r := Vector3.ZERO
			for c in 3:
				r[c] = _catmull(p0[c + 1], a[c + 1], b[c + 1], p3[c + 1], t)
			return r
	var last: Array = HEAD_MOD[n - 1]
	return Vector3(last[1], last[2], last[3])


static func _catmull(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
			+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)


## Punkt auf der Haut: th = Winkel um die Hochachse (-PI/2 vorne, 0 rechts, PI/2 hinten),
## y = Höhe im Kopfraum. extra schiebt den Punkt waagerecht nach außen (Haare, Brauen).
static func _head_point(th: float, y: float, extra := 0.0) -> Vector3:
	var v := (y - HEAD_CY) / HEAD_RY
	var b := sqrt(maxf(1.0 - v * v, 0.0))
	var m := _head_mod(y)
	var s := sin(th)
	var front := s < 0.0
	var rx := maxf(HEAD_R.x * b * m.x, 0.0004)
	var rz := maxf((HEAD_R.y * m.y if front else HEAD_R.z * m.z) * b, 0.0004)
	var q := MeshKit.superellipse(rx, rz, th, 2.35 if front else 2.0)
	var p := Vector3(q.x, y, q.y)
	var fw := smoothstep(0.25, 0.75, -s)
	var ax := absf(p.x)
	var d := extra
	d += 0.006 * fw * _g(ax - 0.03, y - 0.12, 0.028, 0.009)    # Brauenbogen
	d -= 0.010 * fw * _g(ax - 0.033, y - 0.097, 0.014, 0.011)   # Augenhöhlen
	d += 0.004 * fw * _g(ax - 0.052, y - 0.074, 0.018, 0.016)    # Wangenknochen
	d -= 0.003 * fw * _g(ax - 0.054, y - 0.045, 0.016, 0.012)   # Wangen eingefallen
	d += 0.007 * fw * _g(p.x, y - 0.01, 0.022, 0.013)           # Kinn
	d += 0.003 * _g(absf(cos(th)) - 1.0, y - 0.025, 0.25, 0.015) * (1.0 - fw)  # Kieferwinkel
	d -= 0.002 * fw * _g(ax - 0.026, y - 0.034, 0.008, 0.008)   # Mundwinkel
	return p + Vector3(cos(th), 0.0, s) * d


## Helligkeit der Haut: Augenhöhlen, Nasenseiten, Kinn- und Nackenschatten, Bartschatten.
static func _head_tone(p: Vector3, th: float) -> float:
	var fw := smoothstep(0.25, 0.75, -sin(th))
	var ax := absf(p.x)
	var y := p.y
	var t := 1.0
	t -= 0.3 * fw * _g(ax - 0.033, y - 0.097, 0.016, 0.012)
	t -= 0.1 * fw * _g(ax - 0.014, y - 0.075, 0.008, 0.02)
	t -= 0.3 * smoothstep(0.025, -0.025, y)
	t -= 0.1 * fw * smoothstep(0.066, 0.036, y) * smoothstep(-0.01, 0.02, y)
	t -= 0.08 * smoothstep(0.3, 1.0, sin(th)) * smoothstep(0.09, 0.03, y)
	return t


## Hautpunkt vorne im Gesicht mit der gegebenen Breite x in Höhe y.
static func _face_at(x: float, y: float, extra := 0.0) -> Vector3:
	var best := _head_point(-PI / 2.0, y, extra)
	var best_d := absf(best.x - x)
	for i in 48:
		var th := -PI / 2.0 + (float(i) / 47.0 - 0.5) * PI * 0.9
		var p := _head_point(th, y, extra)
		if absf(p.x - x) < best_d:
			best_d = absf(p.x - x)
			best = p
	return best


static func _head(k: MeshKit, u: Dictionary, faction: int) -> void:
	# Schädel und Gesicht als eine Fläche, Ringe von oben nach unten
	var sn := k.seg(36, 10)
	sn += sn % 2
	var rn := k.seg(24, 8)
	var rings: Array[PackedVector3Array] = []
	var tones: Array[PackedFloat32Array] = []
	for j in rn + 1:
		var ph := PI * float(j) / float(rn)
		var y := HEAD_CY + HEAD_RY * cos(ph)
		var ring := PackedVector3Array()
		var tone := PackedFloat32Array()
		for i in sn:
			var th := -PI / 2.0 + TAU * float(i) / float(sn)
			var p := _head_point(th, y)
			ring.append(p)
			tone.append(_head_tone(p, th))
		rings.append(ring)
		tones.append(tone)
	k.grid_toned(SKIN, rings, tones, Transform3D.IDENTITY, true, true)

	# Nase: Rücken von der Nasenwurzel zur Spitze, Nasenflügel, Nasenlöcher
	var nose := PackedVector3Array()
	var nose_scale := PackedFloat32Array()
	var nose_y: Array[float] = [0.117, 0.105, 0.091, 0.077, 0.065, 0.057]
	var nose_out: Array[float] = [0.0, 0.004, 0.01, 0.017, 0.022, 0.016]
	var nose_w: Array[float] = [0.55, 0.62, 0.72, 0.85, 1.0, 0.75]
	for i in nose_y.size():
		nose.append(_head_point(-PI / 2.0, nose_y[i]) + Vector3(0.0, 0.0, 0.004 - nose_out[i]))
		nose_scale.append(nose_w[i])
	k.sweep(SKIN, nose, 0.0095, 0.011, Vector3.FORWARD, Transform3D.IDENTITY, 10, 2.0, false, 0.97, nose_scale)
	k.ellipsoid(SKIN, nose[4] + Vector3(0.0, -0.002, -0.003), Vector3(0.009, 0.008, 0.008), Transform3D.IDENTITY, 10, 6, 1.0, 0.75)
	for side: float in [-1.0, 1.0]:
		k.ellipsoid(SKIN, _face_at(0.012 * side, 0.059) + Vector3(0.0, 0.0, -0.006), Vector3(0.0075, 0.007, 0.008), Transform3D.IDENTITY, 8, 5, 0.92, 0.7)
		if k.fine:
			k.ellipsoid(Color(0.3, 0.18, 0.15), nose[5] + Vector3(0.0055 * side, -0.006, 0.0), Vector3(0.0035, 0.002, 0.004), Transform3D.IDENTITY, 6, 3)

	# Augen: Augapfel, Iris, Ober- und Unterlid; Brauen
	for side: float in [-1.0, 1.0]:
		var eye := _face_at(0.033 * side, 0.098)
		if k.fine:
			k.ellipsoid(EYE_WHITE, eye + Vector3(0.0, 0.0, 0.003), Vector3(0.012, 0.0085, 0.009), Transform3D.IDENTITY, 10, 6)
			k.ellipsoid(EYE, eye + Vector3(-0.0015 * side, 0.0, -0.005), Vector3(0.0052, 0.0055, 0.0025), Transform3D.IDENTITY, 8, 4)
			k.ellipsoid(SKIN, eye + Vector3(0.0, 0.0055, -0.0025), Vector3(0.0135, 0.005, 0.0085), Transform3D.IDENTITY, 10, 5, 0.82)
			k.ellipsoid(SKIN, eye + Vector3(0.0, -0.0068, -0.0015), Vector3(0.012, 0.0035, 0.007), Transform3D.IDENTITY, 10, 4, 0.85)
			var brow := PackedVector3Array()
			var brow_s := PackedFloat32Array()
			for i in 5:
				var t := float(i) / 4.0
				brow.append(_face_at((0.016 + 0.036 * t) * side, 0.115 + 0.006 * sin(t * PI) - 0.004 * t, 0.003))
				brow_s.append(lerpf(1.0, 0.55, t))
			k.sweep(u.get("hair", HAIR[faction]), brow, 0.0035, 0.0045, Vector3.UP, Transform3D.IDENTITY, 6, 2.0, false, 0.9, brow_s)
		else:
			k.ellipsoid(EYE, eye + Vector3(0.0, 0.0, -0.002), Vector3(0.011, 0.007, 0.006), Transform3D.IDENTITY, 6, 3)

	# Mund: Ober- und Unterlippe, Mundspalt
	var mouth := _head_point(-PI / 2.0, 0.034)
	k.ellipsoid(LIP, mouth + Vector3(0.0, 0.004, 0.0015), Vector3(0.019, 0.0042, 0.0065), Transform3D.IDENTITY, 12, 5, 0.95, 0.8)
	k.ellipsoid(LIP, mouth + Vector3(0.0, -0.0045, 0.0015), Vector3(0.017, 0.005, 0.007), Transform3D.IDENTITY, 12, 5, 1.0, 0.75)
	if k.fine:
		k.ellipsoid(Color(0.36, 0.2, 0.17), mouth + Vector3(0.0, 0.0, -0.0035), Vector3(0.0165, 0.001, 0.003), Transform3D.IDENTITY, 10, 3)

	# Ohren: Muschel mit Krempe, Ohrläppchen und dunklem Inneren
	for side: float in [-1.0, 1.0]:
		var base := _head_point(0.0 if side > 0.0 else PI, 0.08)
		var c := base + Vector3(0.006 * side, 0.0, 0.012)
		var ear_xf := Transform3D(Basis.from_euler(Vector3(-0.18, 0.25 * side, 0.12 * side)), c)
		k.ellipsoid(SKIN, Vector3.ZERO, Vector3(0.008, 0.03, 0.019), ear_xf, 12, 8, 0.95, 0.8)
		if k.fine:
			var rim := PackedVector3Array()
			for i in 10:
				var a := lerpf(-0.9, 3.9, float(i) / 9.0)
				rim.append(Vector3(0.006 * side, sin(a) * 0.026, -cos(a) * 0.016))
			k.sweep(SKIN, rim, 0.0035, 0.0035, Vector3.RIGHT, ear_xf, 6, 2.0, false, 0.9)
			k.ellipsoid(Color(0.5, 0.33, 0.27), Vector3(0.0045 * side, 0.002, -0.002), Vector3(0.0035, 0.013, 0.008), ear_xf, 8, 5, 0.6)

	# Haaransatz an Nacken und Schläfen (unter dem Helm sichtbar)
	if k.fine:
		var hc := k.seg(28, 10)
		var hr := k.seg(8, 3)
		var hair: Array[PackedVector3Array] = []
		var htones := PackedFloat32Array()
		for j in hr + 1:
			var v := float(j) / float(hr)
			var hring := PackedVector3Array()
			for i in hc:
				var th := lerpf(-0.12, PI + 0.12, float(i) / float(hc - 1))
				var bottom := lerpf(0.032, 0.1, smoothstep(0.6, 0.97, absf(cos(th))))
				hring.append(_head_point(th, lerpf(0.17, bottom, v), 0.0032))
			hair.append(hring)
			htones.append(lerpf(1.0, 0.8, v))
		k.grid(u.get("hair", HAIR[faction]), hair, htones, Transform3D.IDENTITY, false, false, false, true)  # Ringe von oben nach unten: Wicklung umkehren

	var headgear: StringName = u.get("headgear", &"m35" if faction == 0 else &"ssh40")
	if headgear == &"cap_m43" or headgear == &"pilotka":
		# Kurzes Haar auf dem Schädel, unter der Mütze und an den Schläfen sichtbar
		var hn := k.seg(28, 10)
		var hrc := k.seg(8, 4)
		var top_hair: Array[PackedVector3Array] = []
		var top_tones := PackedFloat32Array()
		for j in hrc + 1:
			var v := float(j) / float(hrc)
			var hring := PackedVector3Array()
			for i in hn:
				var th := -PI / 2.0 + TAU * float(i) / float(hn)
				var front := smoothstep(0.2, 0.9, -sin(th))
				var bottom := lerpf(0.15, 0.158, front)
				var y := lerpf(HEAD_CY + HEAD_RY * 0.999, bottom, sqrt(v))
				var hp := _head_point(th, y)
				hring.append(hp + (hp - Vector3(0.0, HEAD_CY, 0.0)).normalized() * 0.0045)
			top_hair.append(hring)
			top_tones.append(lerpf(1.0, 0.85, v))
		k.grid(u.get("hair", HAIR[faction]), top_hair, top_tones, Transform3D.IDENTITY, true, false, false, true)
	match headgear:
		&"m35":
			_helmet_m35(k, u["helmet"], u.get("helmet_band", false))
			if u.get("helmet_foliage", false):
				_foliage(k, func(th: float) -> Vector3: return M35_OFFSET + _m35_point(th, 0.57), 10)
		&"m38": _helmet_m38(k, u["helmet"], u.get("helmet_band", false), u.get("helmet_foliage", false))
		&"cap_m43": _cap_m43(k, u.get("cap", Color(0.38, 0.41, 0.34)))
		&"pilotka": _pilotka(k, u.get("cap", Color(0.56, 0.52, 0.38)))
		_: _helmet_ssh40(k, u["helmet"])


## Stahlhelm M35/M40 (Überarbeitung 22.12.2026, nach Vorlagen des Nutzers): hohe, an den
## Seiten fast senkrechte Glocke, darunter ein deutlicher Knick, ab dem der Schirm ausstellt.
## Vorne kurzer, schräg nach unten zeigender Schirm auf Brauenhöhe (die Augen bleiben
## sichtbar), an den Seiten fällt der Rand über die Ohren, hinten ein weit ausgestellter
## Nackenschutz. Dazu Bördelrand, Lüftungsniete, Futterniete, Kinnriemen und auf Wunsch
## ein Tarnband ([param band]).
static func _helmet_m35(k: MeshKit, c: Color, band := false) -> void:
	var segs := k.seg(48, 12)
	var rc := k.seg(22, 8)
	var outer: Array[PackedVector3Array] = []
	var inner: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	var xf := Transform3D(Basis.IDENTITY, M35_OFFSET)
	for j in rc + 1:
		var v := float(j) / float(rc)
		var ring := PackedVector3Array()
		var ring_in := PackedVector3Array()
		for i in segs:
			var th := TAU * float(i) / float(segs)
			var p := _m35_point(th, v)
			ring.append(p)
			var radial := Vector3(p.x, 0.0, p.z).normalized()
			ring_in.append(p - radial * 0.0045 + Vector3(0.0, -0.002, 0.0))
		outer.append(ring)
		inner.append(ring_in)
		# Knick als dunklere Linie, Schirm etwas heller als die Glocke
		var kn := 1.0 - 0.22 * _g(v - M35_KNICK, 0.0, 0.05, 1.0)
		tones.append(lerpf(1.0, 0.82, v) * kn)
	# Ringe laufen von oben nach unten, deshalb umgekehrte Reihenfolge der Dreiecke
	k.grid(c, outer, tones, xf, true, false, false, true)
	# Innenseite, damit der Rand von unten nicht hohl wirkt
	var start := int(round(rc * 0.5))
	k.grid(c * 0.55, inner.slice(start), tones.slice(start), xf)
	# Bördelrand
	var lip := PackedVector3Array()
	for p in outer[rc]:
		var radial := Vector3(p.x, 0.0, p.z).normalized()
		lip.append(p - radial * 0.0018 + Vector3(0.0, 0.0008, 0.0))
	k.sweep(c * 0.85, lip, 0.003, 0.003, Vector3.UP, xf, 6, 2.0, true)
	# Lüftungsniete hoch an den Seiten, Futterniete an den Seiten und hinten im Schirm
	for side: float in [-1.0, 1.0]:
		var th := 0.0 if side > 0.0 else PI
		var vent := xf * _m35_point(th - 0.08 * side, 0.5)
		k.ellipsoid(c * 0.72, vent, Vector3(0.004, 0.0085, 0.0085), Transform3D.IDENTITY, 8, 4)
		if k.fine:
			k.ellipsoid(c * 0.45, vent + Vector3(0.003 * side, 0.0, 0.0), Vector3(0.0018, 0.0038, 0.0038), Transform3D.IDENTITY, 6, 3)
			k.ellipsoid(c * 0.75, xf * _m35_point(th, M35_KNICK + 0.07) + Vector3(0.002 * side, 0.0, 0.0),
					Vector3(0.003, 0.0055, 0.0055), Transform3D.IDENTITY, 6, 3)
		var anchor := xf * _m35_point(th, M35_KNICK + 0.07) - Vector3(0.01 * side, 0.0, 0.0)
		k.sweep(LEATHER, PackedVector3Array([
			anchor, Vector3(0.094 * side, 0.03, -0.022), Vector3(0.068 * side, -0.012, -0.05),
			Vector3(0.03 * side, -0.03, -0.066), Vector3(0.0, -0.033, -0.07),
		]), 0.007, 0.002, Vector3.UP, Transform3D.IDENTITY, 6, 4.0)
	if k.fine:
		k.ellipsoid(c * 0.75, xf * _m35_point(PI / 2.0, M35_KNICK + 0.06) + Vector3(0.0, 0.0, 0.002),
				Vector3(0.0055, 0.0055, 0.003), Transform3D.IDENTITY, 6, 3)
		k.rbox(Color(0.3, 0.3, 0.28), Vector3(0.042, -0.026, -0.064), Vector3(0.012, 0.01, 0.004), Transform3D(Basis(Vector3.UP, 0.6), Vector3.ZERO), 0.3, 1.0, 8)
	if band:
		# Tarnband (Gummiband für Zweige und Gras) um die Glocke
		var ring := PackedVector3Array()
		for i in segs:
			var p := _m35_point(TAU * float(i) / float(segs), 0.57)
			var radial := Vector3(p.x, 0.0, p.z).normalized()
			ring.append(xf * (p + radial * 0.002))
		k.sweep(Color(0.11, 0.11, 0.09), ring, 0.0032, 0.009, Vector3.UP, Transform3D.IDENTITY, 6, 3.0, true, 0.85)


## Punkt auf der Außenhaut des M35 (Helmraum, vor [constant M35_OFFSET]):
## th = Winkel um die Hochachse (-PI/2 vorne, 0 rechts, PI/2 hinten),
## v = 0 Scheitel .. [constant M35_KNICK] Knick .. 1 Schirmrand.
static func _m35_point(th: float, v: float) -> Vector3:
	var fz := -sin(th)
	var wf := smoothstep(0.3, 0.95, fz)      # vorne
	var wb := smoothstep(0.2, 0.95, -fz)     # hinten
	var rx := 0.11
	var rz := lerpf(0.118, 0.124, smoothstep(0.0, 1.0, -fz * 0.5 + 0.5))
	var y_knick := 0.126 + 0.016 * wf + 0.004 * wb
	var dir := Vector2(cos(th) * rx, sin(th) * rz)
	if v <= M35_KNICK:
		# Glocke: Superellipse im Längsschnitt, damit die Seiten steil abfallen
		var a := v / M35_KNICK * PI / 2.0
		var s := pow(sin(a), 2.0 / 2.6)
		var h := pow(cos(a), 2.0 / 2.6)
		return Vector3(dir.x * s, y_knick + (M35_TOP - y_knick) * h, dir.y * s)
	# Schirm: vom Knick aus erst senkrecht, dann immer stärker nach außen
	var t := (v - M35_KNICK) / (1.0 - M35_KNICK)
	var drop := lerpf(lerpf(0.052, 0.016, wf), 0.066, wb)
	var out := lerpf(lerpf(0.017, 0.026, wf), 0.033, wb)
	var radial := Vector2(cos(th), sin(th))
	var flare := out * pow(t, 1.8)
	return Vector3(dir.x + radial.x * flare, y_knick - drop * t, dir.y + radial.y * flare)


## Helm SSch-40: runde Glocke mit schmaler, fast gleich hoher Krempe und sechs Nieten.
static func _helmet_ssh40(k: MeshKit, c: Color) -> void:
	var segs := k.seg(44, 12)
	var rc := k.seg(18, 7)
	var outer: Array[PackedVector3Array] = []
	var inner: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	var cy := 0.12
	var xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.008, 0.005))
	for j in rc + 1:
		var v := float(j) / float(rc)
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
	k.grid(c, outer, tones, xf, true, false, false, true)
	var start := int(round(rc * 0.62))
	k.grid(c * 0.6, inner.slice(start), tones.slice(start), xf)
	var lip := PackedVector3Array()
	for p in outer[rc]:
		lip.append(Vector3(p.x * 0.99, p.y + 0.0008, p.z * 0.99))
	k.sweep(c * 0.85, lip, 0.0028, 0.0028, Vector3.UP, xf, 6, 2.0, true)
	if k.fine:
		# Nieten des Innenfutters, drei je Seite
		for i in 6:
			var th := -PI / 2.0 + TAU * (float(i) + 0.5) / 6.0
			var a := 0.72 * PI / 2.0
			var r := 0.13 * sin(a) + 0.002
			k.ellipsoid(c * 0.75, Vector3(cos(th) * r, cy + 0.115 * cos(a) + 0.008, sin(th) * r * 1.06 + 0.005),
					Vector3(0.0055, 0.0055, 0.0055), Transform3D.IDENTITY, 6, 3)
	for side: float in [-1.0, 1.0]:
		k.sweep(LEATHER, PackedVector3Array([
			Vector3(0.112 * side, 0.118, 0.0), Vector3(0.094 * side, 0.035, -0.028), Vector3(0.06 * side, -0.015, -0.055),
			Vector3(0.025 * side, -0.03, -0.068), Vector3(0.0, -0.032, -0.07),
		]), 0.008, 0.002, Vector3.UP, Transform3D.IDENTITY, 6, 4.0)


# ---------------------------------------------------------------- Tarnmuster

## Tarnmuster (22.12.2026) als Vertex-Farben: [Grundton, Flecken 1, Flecken 2].
## 0 = Splittertarn, 1 = Sumpftarn (Knochensack der Fallschirmjäger), 2 = dunkler
## Helmbezug. Der Grundton dient zugleich als Erkennungsfarbe für [member MeshKit.paint].
const CAMO := [
	[Color(0.5, 0.49, 0.37), Color(0.3, 0.36, 0.22), Color(0.42, 0.31, 0.2)],
	[Color(0.53, 0.5, 0.36), Color(0.35, 0.39, 0.24), Color(0.45, 0.35, 0.23)],
	[Color(0.44, 0.41, 0.28), Color(0.28, 0.32, 0.19), Color(0.37, 0.28, 0.18)],
]


## Farbe des Tarnmusters [param scheme] an der Stelle p (Raum des Teils): zwei
## Rauschfelder, scharf abgeschnitten, damit Flecken und keine Verläufe entstehen.
## Splittertarn ist waagerecht gestreckt (eckigere, schräge Splitter).
static func camo_color(p: Vector3, scheme: int) -> Color:
	var pal: Array = CAMO[clampi(scheme, 0, CAMO.size() - 1)]
	var q := p * Vector3(13.0, 20.0, 13.0) if scheme == 0 else p * 16.0
	var a := _vnoise(q + Vector3(1.3 * scheme, 0.0, 0.0))
	var b := _vnoise(q * 1.2 + Vector3(7.3, 1.7, 2.9))
	if a > 0.6:
		return pal[1]
	if b > 0.63:
		return pal[2]
	return pal[0]


## Werte-Rauschen 0..1 auf einem ganzzahligen Gitter, weich interpoliert.
static func _vnoise(p: Vector3) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector3.ONE * 3.0 - f * 2.0)
	var r := 0.0
	for c in 8:
		var o := Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1)
		var w := (f.x if o.x > 0.0 else 1.0 - f.x) * (f.y if o.y > 0.0 else 1.0 - f.y) * (f.z if o.z > 0.0 else 1.0 - f.z)
		var h := i + o
		r += w * fposmod(sin(h.dot(Vector3(127.1, 311.7, 74.7))) * 43758.5453, 1.0)
	return r


## Meldet die Tarnmuster eines Teils bei [param k] an: Rock und Ärmel ([code]u["camo"][/code])
## und Helmbezug ([code]u["helmet_camo"][/code]).
static func _setup_paint(k: MeshKit, u: Dictionary) -> void:
	var camo: int = u.get("camo", -1)
	if camo >= 0 and u.has("tunic"):
		k.paint[(u["tunic"] as Color).to_html()] = func(p: Vector3) -> Color: return camo_color(p, camo)
	var hc: int = u.get("helmet_camo", -1)
	if hc >= 0 and u.has("helmet"):
		k.paint[(u["helmet"] as Color).to_html()] = func(p: Vector3) -> Color: return camo_color(p * 1.6, hc)


# ---------------------------------------------------------------- Fallschirmjäger

## Blaugrau der Fliegerbluse (Kragen unter dem Knochensack).
const FLIEGERBLUSE := Color(0.38, 0.4, 0.42)


## Knochensack der Fallschirmjäger: weiter Tarnkittel mit Beinansätzen über der Hüfte,
## Reißverschlussleiste, zwei schräge Brust- und zwei Bauchtaschen, Kragen der Fliegerbluse.
static func _fj_smock(k: MeshKit, u: Dictionary) -> void:
	var smock: Color = u["tunic"]
	k.tube(smock, [
		[-0.25, 0.165, 0.128, 0.0, 0.7], [-0.235, 0.178, 0.137, 0.0, 0.85], [-0.17, 0.188, 0.142, 0.0, 0.95],
		[-0.11, 0.191, 0.141, 0.0, 1.0], [-0.07, 0.186, 0.136, 0.0, 0.95],
	], Transform3D.IDENTITY, 28, 2.4, false, false)
	# Koppelschloss der Luftwaffe
	k.rbox(Color(0.32, 0.33, 0.32), Vector3(0.0, 0.063, -0.139), Vector3(0.06, 0.05, 0.012), Transform3D.IDENTITY, 0.3, 1.0, 10)
	# Reißverschlussleiste von der Brust bis zum Saum
	k.rbox(smock, Vector3(0.0, 0.25, -0.132), Vector3(0.026, 0.5, 0.006), Transform3D.IDENTITY, 0.3, 0.75, 8)
	for side: float in [-1.0, 1.0]:
		# Schräge Brusttaschen mit Reißverschluss
		var chest := Transform3D(Basis(Vector3.FORWARD, 0.35 * side), Vector3(0.09 * side, 0.37, -0.13))
		k.rbox(smock, Vector3.ZERO, Vector3(0.085, 0.07, 0.012), chest, 0.2, 0.85, 8)
		k.rbox(Color(0.22, 0.22, 0.2), Vector3(0.0, 0.03, -0.007), Vector3(0.075, 0.004, 0.003), chest, 0.3, 0.9, 6)
		# Bauchtaschen unter dem Koppel
		var low := Transform3D(Basis(Vector3.UP, 0.25 * side), Vector3(0.115 * side, -0.07, -0.14))
		k.rbox(smock, Vector3.ZERO, Vector3(0.09, 0.09, 0.014), low, 0.2, 0.85, 8)
		k.rbox(smock, Vector3(0.0, 0.04, -0.006), Vector3(0.095, 0.022, 0.01), low, 0.2, 0.7, 8)
	# Kragen der Fliegerbluse über dem Kittel
	for side: float in [-1.0, 1.0]:
		k.rbox(FLIEGERBLUSE, Vector3.ZERO, Vector3(0.045, 0.032, 0.008),
				Transform3D(Basis(Vector3.UP, -0.6 * side) * Basis(Vector3.RIGHT, 0.5), Vector3(0.042 * side, 0.515, -0.066)), 0.3, 0.9, 8)


## Bandelier der Fallschirmjäger: Riemen um den Nacken, je Seite sechs Patronentaschen
## von der Schulter bis zum Koppel.
static func _fj_bandolier(k: MeshKit, c: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var top := Vector3(0.085 * side, 0.47, -0.118)
		var bottom := Vector3(0.065 * side, 0.12, -0.148)
		k.sweep(c, PackedVector3Array([Vector3(0.0, 0.53, 0.06), Vector3(0.06 * side, 0.52, -0.02), top, bottom]),
			0.016, 0.004, Vector3.UP, Transform3D.IDENTITY, 6, 4.0)
		for i in 6:
			var t := (float(i) + 0.5) / 6.0
			var p := top.lerp(bottom, t) + Vector3(0.0, 0.0, -0.012 - 0.004 * sin(t * PI))
			k.rbox(c, p, Vector3(0.04, 0.05, 0.022), Transform3D.IDENTITY, 0.35, 0.92 if i % 2 == 0 else 0.82, 8)
			if k.fine:
				k.rbox(c * 0.85, p + Vector3(0.0, 0.02, -0.011), Vector3(0.042, 0.012, 0.004), Transform3D.IDENTITY, 0.3, 0.8, 6)


## Fallschirmschützenhelm M38: runde, tiefe Glocke ohne ausgestellten Schirm, Rand rundum
## fast gleich hoch über den Ohren, Y-Kinnriemen. Mit Tarnbezug ([code]u["helmet_camo"][/code]),
## Netz und Laub ([param foliage]).
static func _helmet_m38(k: MeshKit, c: Color, band: bool, foliage: bool) -> void:
	var segs := k.seg(44, 12)
	var rc := k.seg(18, 7)
	var outer: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	var xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.004))
	for j in rc + 1:
		var v := float(j) / float(rc)
		var ring := PackedVector3Array()
		for i in segs:
			ring.append(_m38_point(TAU * float(i) / float(segs), v))
		outer.append(ring)
		tones.append(lerpf(1.0, 0.8, v))
	k.grid(c, outer, tones, xf, true, false, false, true)
	var inner: Array[PackedVector3Array] = []
	for j in range(int(rc * 0.6), rc + 1):
		var ring_in := PackedVector3Array()
		for p in outer[j]:
			var radial := Vector3(p.x, 0.0, p.z).normalized()
			ring_in.append(p - radial * 0.004)
		inner.append(ring_in)
	k.grid(c * 0.55, inner, tones.slice(int(rc * 0.6)), xf)
	var lip := PackedVector3Array()
	for p in outer[rc]:
		lip.append(p + Vector3(0.0, 0.001, 0.0))
	k.sweep(c * 0.8, lip, 0.0035, 0.0035, Vector3.UP, xf, 6, 2.0, true)
	# Y-Kinnriemen: vor und hinter dem Ohr, unter dem Ohr vereint
	for side: float in [-1.0, 1.0]:
		var th := 0.0 if side > 0.0 else PI
		var front := xf * _m38_point(th - 0.45 * side, 0.92) - Vector3(0.006 * side, 0.0, 0.0)
		var back := xf * _m38_point(th + 0.5 * side, 0.92) - Vector3(0.006 * side, 0.0, 0.0)
		var join := Vector3(0.096 * side, 0.03, 0.005)
		k.sweep(LEATHER, PackedVector3Array([front, join]), 0.006, 0.002, Vector3.UP, Transform3D.IDENTITY, 4, 4.0)
		k.sweep(LEATHER, PackedVector3Array([back, join]), 0.006, 0.002, Vector3.UP, Transform3D.IDENTITY, 4, 4.0)
		k.sweep(LEATHER, PackedVector3Array([join, Vector3(0.07 * side, -0.012, -0.045), Vector3(0.03 * side, -0.03, -0.064), Vector3(0.0, -0.033, -0.068)]),
			0.007, 0.002, Vector3.UP, Transform3D.IDENTITY, 4, 4.0)
	if band:
		_helmet_band(k, func(th: float) -> Vector3: return xf * _m38_point(th, 0.55), segs)
	if foliage:
		_foliage(k, func(th: float) -> Vector3: return xf * _m38_point(th, 0.5), 11)


## Punkt auf dem M38 (wie [method _m35_point], aber ohne Knick und ohne Schirm): bis
## v 0.8 die Glocke, darunter fast senkrecht bis zum Rand, der vorne höher liegt.
static func _m38_point(th: float, v: float) -> Vector3:
	var fz := -sin(th)
	var wf := smoothstep(0.3, 0.95, fz)
	var wb := smoothstep(0.3, 0.95, -fz)
	var rx := 0.108
	var rz := lerpf(0.116, 0.12, smoothstep(0.0, 1.0, -fz * 0.5 + 0.5))
	var y_base := 0.135
	var top := 0.242
	if v < 0.8:
		var a := v / 0.8 * PI / 2.0
		var s := pow(sin(a), 2.0 / 2.3)
		var h := pow(cos(a), 2.0 / 2.3)
		return Vector3(cos(th) * rx * s, y_base + (top - y_base) * h, sin(th) * rz * s)
	var t := (v - 0.8) / 0.2
	var rim := minf(0.082 + 0.05 * wf + 0.004 * wb, y_base - 0.004)
	var flare := 0.006 * t * t
	return Vector3(cos(th) * (rx + flare), lerpf(y_base, rim, t), sin(th) * (rz + flare))


## Tarnband rund um eine Helmglocke; [param at] liefert den Punkt für den Winkel th.
static func _helmet_band(k: MeshKit, at: Callable, segs: int) -> void:
	var ring := PackedVector3Array()
	for i in segs:
		var p: Vector3 = at.call(TAU * float(i) / float(segs))
		var radial := Vector3(p.x, 0.0, p.z - 0.004).normalized()
		ring.append(p + radial * 0.002)
	k.sweep(Color(0.11, 0.11, 0.09), ring, 0.0032, 0.009, Vector3.UP, Transform3D.IDENTITY, 6, 3.0, true, 0.85)


## Laub und Gras im Helmband: flache Büschel rund um die Glocke.
static func _foliage(k: MeshKit, at: Callable, n: int) -> void:
	var greens := [Color(0.3, 0.36, 0.18), Color(0.38, 0.4, 0.22), Color(0.26, 0.3, 0.16)]
	for i in n:
		var th := TAU * (float(i) + 0.37 * float(i % 3)) / float(n)
		var p: Vector3 = at.call(th)
		var radial := Vector3(p.x, 0.0, p.z).normalized()
		var basis := Basis(Vector3.UP, -th + PI / 2.0) * Basis(Vector3.RIGHT, -0.5 - 0.25 * float(i % 2))
		k.ellipsoid(greens[i % 3], p + radial * 0.012 + Vector3(0.0, 0.012, 0.0), Vector3(0.018, 0.04, 0.006),
				Transform3D(basis, Vector3.ZERO), 6, 4, 0.9)


# ---------------------------------------------------------------- Mützen

## Einheitsfeldmütze M43: Mützenkopf mit flachem Deckel, umgeschlagener Schirmmützen-Rand
## (Klappe) mit zwei Knöpfen, kurzer Stoffschirm, Adler und Kokarde.
static func _cap_m43(k: MeshKit, c: Color) -> void:
	var xf := Transform3D(Basis(Vector3.FORWARD, -0.05) * Basis(Vector3.RIGHT, -0.09), Vector3(0.0, -0.004, 0.006))
	var rx := 0.097
	var rz := 0.111
	# Mützenkopf: vorne niedriger, Deckel etwas größer als der Bund
	k.tube(c, [
		[0.138, rx, rz, 0.0, 0.75], [0.168, rx * 1.0, rz * 1.0, 0.0, 0.9], [0.195, rx * 1.03, rz * 1.04, 0.004, 1.0],
		[0.214, rx * 1.05, rz * 1.06, 0.006, 1.0], [0.221, rx * 0.97, rz * 0.98, 0.006, 0.95], [0.224, rx * 0.6, rz * 0.62, 0.006, 0.95],
		[0.2245, rx * 0.02, rz * 0.02, 0.006, 0.95],
	], xf, 32, 2.3, false, false)
	# Klappe: etwas dicker, dunkler, vorne mit zwei Knöpfen
	k.tube(c, [[0.135, rx * 1.035, rz * 1.035, 0.0, 0.6], [0.14, rx * 1.05, rz * 1.05, 0.0, 0.7],
			[0.172, rx * 1.045, rz * 1.045, 0.0, 0.72], [0.176, rx * 1.02, rz * 1.02, 0.0, 0.6]], xf, 32, 2.3, false, false)
	for side: float in [-1.0, 1.0]:
		k.ellipsoid(Color(0.24, 0.25, 0.23), Vector3(0.012 * side, 0.158, -rz * 1.05 - 0.002), Vector3(0.006, 0.006, 0.003), xf, 6, 3)
	# Schirm: flache Platte vorne, nach unten geneigt (oben und unten je eine Fläche)
	var n := k.seg(12, 5)
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	for i in n:
		var th := -PI / 2.0 + lerpf(-0.95, 0.95, float(i) / float(n - 1))
		var base := Vector3(cos(th) * rx * 1.05, 0.138, sin(th) * rz * 1.05)
		var reach := 0.058 * pow(maxf(cos(th + PI / 2.0), 0.0), 1.3)
		inner.append(base)
		outer.append(base + Vector3(cos(th), 0.0, sin(th)) * reach + Vector3(0.0, -0.018 * reach / 0.058, 0.0))
	var top: Array[PackedVector3Array] = [inner, outer]
	k.grid(c * 0.9, top, PackedFloat32Array([0.8, 0.9]), xf, false, false, false, true)
	var under: Array[PackedVector3Array] = [inner, outer]
	k.grid(c * 0.6, under, PackedFloat32Array([0.6, 0.7]), xf * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.003, 0.0)), false)
	# Adler und Kokarde
	k.ellipsoid(Color(0.55, 0.55, 0.5), Vector3(0.0, 0.198, -rz * 1.04 - 0.002), Vector3(0.018, 0.006, 0.003), xf, 8, 3)
	k.ellipsoid(Color(0.5, 0.45, 0.4), Vector3(0.0, 0.184, -rz * 1.03 - 0.002), Vector3(0.007, 0.007, 0.003), xf, 8, 3)


## Pilotka der Roten Armee: Schiffchen mit umgeschlagenem Rand, oben zu einem Grat
## zusammenlaufend, vorne und hinten etwas höher, leicht nach rechts geneigt, roter Stern.
static func _pilotka(k: MeshKit, c: Color) -> void:
	var xf := Transform3D(Basis(Vector3.FORWARD, 0.06), Vector3(0.003, 0.0, 0.004))
	var segs := k.seg(32, 12)
	var rc := k.seg(7, 4)
	var rings: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	for j in rc + 1:
		var t := float(j) / float(rc)
		var ring := PackedVector3Array()
		var flap := 1.035 if t < 0.4 else 1.0
		for i in segs:
			var th := TAU * float(i) / float(segs)
			var fb := pow(absf(sin(th)), 4.0)
			var y := 0.142 + 0.014 * fb + (0.085 + 0.01 * fb) * t
			ring.append(Vector3(cos(th) * 0.098 * lerpf(1.0, 0.06, t * t * t) * flap, y, sin(th) * 0.116 * lerpf(1.0, 0.94, t) * flap))
		rings.append(ring)
		tones.append(0.72 if t < 0.4 else lerpf(1.0, 0.9, t))
	k.grid(c, rings, tones, xf, true, false, true, false)
	k.ellipsoid(Color(0.6, 0.1, 0.08), Vector3(0.0, 0.168, -0.123), Vector3(0.011, 0.011, 0.003), xf, 5, 3)


# ---------------------------------------------------------------- Beine und Arme

static func _thigh(k: MeshKit, u: Dictionary, faction: int) -> void:
	var trousers: Color = u["trousers"]
	# Sowjetische Hose (Scharowary) weit über dem Oberschenkel, deutsche gerade geschnitten
	var fj: bool = u.get("style", &"line") == &"fj"
	var flare := 1.0 if faction == 1 or fj else 0.0
	k.tube(trousers, [
		[0.075, 0.072, 0.082, 0.0, 0.75],
		[0.035, 0.084, 0.092, 0.0, 0.88],
		[0.0, 0.089, 0.096, 0.0, 1.0],
		[-0.06, 0.09 + 0.006 * flare, 0.096 + 0.002 * flare, -0.003, 1.0],
		[-0.12, 0.087 + 0.012 * flare, 0.094 + 0.004 * flare, -0.004, 0.97],
		[-0.19, 0.083 + 0.014 * flare, 0.089 + 0.004 * flare, -0.005, 1.0],
		[-0.25, 0.078 + 0.01 * flare, 0.084 + 0.002 * flare, -0.006, 0.93],
		[-0.31, 0.073 + 0.004 * flare, 0.077, -0.005, 0.97],
		[-0.36, 0.068, 0.071, -0.004, 0.9],
		[-0.41, 0.063, 0.066, -0.003, 0.88],
		[-0.445, 0.06, 0.063, -0.002, 0.82],
		[-0.48, 0.05, 0.054, 0.0, 0.7],
	], Transform3D.IDENTITY, 24)
	# Knie
	k.ellipsoid(trousers, Vector3(0.0, -0.46, -0.004), Vector3(0.05, 0.052, 0.054), Transform3D.IDENTITY, 16, 8, 0.9)
	if fj:
		# Sprunghose: aufgesetzte Tasche mit Patte vorne am Oberschenkel
		var pocket := Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(0.0, -0.17, -0.094))
		k.rbox(trousers, Vector3.ZERO, Vector3(0.085, 0.11, 0.014), pocket, 0.2, 0.85, 8)
		k.rbox(trousers, Vector3(0.0, 0.05, -0.006), Vector3(0.09, 0.024, 0.01), pocket, 0.2, 0.7, 8)


static func _shin(k: MeshKit, u: Dictionary, faction: int) -> void:
	var boots: Color = u["boots"]
	var style: String = u.get("boot_style", "march" if faction == 0 else "puttees")
	if u.get("gaiters", false):
		style = "gaiters"
	if style == "jump":
		# Fallschirmjäger: weite Hose über seitlich geschnürte Springerstiefel gebauscht
		k.tube(u["trousers"], [[0.03, 0.058, 0.062], [-0.2, 0.064, 0.068, 0.004], [-0.27, 0.07, 0.073, 0.004, 0.9],
				[-0.3, 0.064, 0.067, 0.002, 0.75], [-0.31, 0.05, 0.054]], Transform3D.IDENTITY, 22)
		k.tube(boots, [[-0.29, 0.05, 0.054, 0.0, 0.75], [-0.3, 0.052, 0.056, 0.0, 0.95], [-0.37, 0.049, 0.054, 0.0, 1.0],
				[-0.4, 0.051, 0.058, -0.005, 0.85]], Transform3D.IDENTITY, 22)
		if k.fine:
			for i in 4:
				k.rbox(Color(0.08, 0.06, 0.05), Vector3(0.051, -0.305 - 0.022 * i, 0.0), Vector3(0.004, 0.005, 0.03), Transform3D.IDENTITY, 0.3, 0.9, 6)
	elif style == "gaiters":
		# Spätere Ausführung: Hose in kurze Segeltuchgamaschen gesteckt, Schnürschuhe
		var gaiter: Color = u.get("gaiter_color", Color(0.36, 0.35, 0.28))
		k.tube(u["trousers"], [[0.03, 0.058, 0.062], [-0.17, 0.062, 0.066, 0.004], [-0.2, 0.064, 0.068, 0.004, 0.8], [-0.22, 0.05, 0.054]],
				Transform3D.IDENTITY, 22)
		k.tube(gaiter, [
			[-0.2, 0.053, 0.057, 0.003, 0.7], [-0.21, 0.055, 0.059, 0.003, 0.95], [-0.29, 0.049, 0.054, 0.0, 1.0],
			[-0.35, 0.047, 0.052, -0.002, 0.9], [-0.365, 0.049, 0.054, -0.002, 0.75],
		], Transform3D.IDENTITY, 22)
		for y: float in [-0.235, -0.3]:
			k.tube(LEATHER, [[y, 0.056, 0.06, 0.002, 0.8], [y - 0.012, 0.055, 0.059, 0.002, 0.8]], Transform3D.IDENTITY, 18, 2.0, false, false)
			if k.fine:
				k.rbox(Color(0.3, 0.3, 0.28), Vector3(0.056, y - 0.006, 0.0), Vector3(0.006, 0.014, 0.012), Transform3D.IDENTITY, 0.3, 0.9, 6)
		k.tube(boots, [[-0.35, 0.046, 0.051, 0.0, 0.8], [-0.37, 0.049, 0.054, 0.0, 1.0], [-0.4, 0.051, 0.058, -0.005, 0.85]], Transform3D.IDENTITY, 22)
	elif style == "march":
		# Hose, darüber Marschstiefel (oder sowjetische Kirsa-Stiefel) bis unters Knie mit Schaftfalten
		k.tube(u["trousers"], [[0.03, 0.058, 0.062], [-0.06, 0.06, 0.064, 0.0, 0.8]], Transform3D.IDENTITY, 22)
		k.tube(boots, [
			[-0.04, 0.062, 0.066, 0.0, 0.6],
			[-0.045, 0.067, 0.071, 0.0, 0.85],
			[-0.055, 0.067, 0.071, 0.0, 1.0],
			[-0.12, 0.063, 0.068, 0.004, 1.0],
			[-0.18, 0.059, 0.065, 0.006, 1.0],
			[-0.24, 0.054, 0.058, 0.004, 0.97],
			[-0.29, 0.05, 0.054, 0.002, 0.92],
			[-0.33, 0.047, 0.051, 0.0, 0.88],
			[-0.37, 0.046, 0.051, -0.002, 0.85],
			[-0.4, 0.048, 0.056, -0.005, 0.8],
		], Transform3D.IDENTITY, 22)
		# Knautschfalten am Schaft
		for y: float in ([-0.27, -0.305, -0.34] if k.fine else []):
			k.tube(boots, [[y, 0.053, 0.057, 0.0, 0.55], [y + 0.008, 0.055, 0.059, 0.0, 0.75], [y + 0.016, 0.053, 0.057, 0.0, 0.55]],
					Transform3D.IDENTITY, 18, 2.0, false, false)
		if k.fine:
			# Schlaufen am Schaftrand
			for side: float in [-1.0, 1.0]:
				k.rbox(boots, Vector3(0.064 * side, -0.05, 0.0), Vector3(0.006, 0.03, 0.014), Transform3D.IDENTITY, 0.3, 0.7, 8)
	else:
		# Hose, Wickelgamaschen, Schnürschuhe
		k.tube(u["trousers"], [[0.03, 0.058, 0.062], [-0.12, 0.062, 0.066, 0.004], [-0.14, 0.05, 0.054]], Transform3D.IDENTITY, 22)
		var wrap := []
		var bands := 18 if k.fine else 4
		for i in bands:
			var y := -0.12 - 0.0145 * 17.0 * float(i) / float(bands - 1)
			var r := lerpf(0.056, 0.044, float(i) / float(bands - 1))
			wrap.append([y, r, r * 1.06, 0.004, 0.72 if i % 2 == 0 else 1.0])
		k.tube(u["puttees"], wrap, Transform3D.IDENTITY, 22)
		if k.fine:
			# Bandende mit Schnur oben
			k.sweep(u["puttees"] * 0.8, _ring_path(Vector3(0.0, -0.125, 0.004), 0.0575, Vector3.UP, 16), 0.0025, 0.0025,
					Vector3.UP, Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3.ZERO), 4, 2.0, true)
		k.tube(boots, [[-0.35, 0.046, 0.051, 0.0, 0.8], [-0.37, 0.049, 0.054, 0.0, 1.0], [-0.4, 0.051, 0.058, -0.005, 0.85]], Transform3D.IDENTITY, 22)
		if k.fine:
			# Schnürung vorne
			for i in 3:
				var y := -0.37 - 0.012 * i
				k.rbox(Color(0.08, 0.06, 0.05), Vector3(0.0, y, -0.06 - 0.004 * i), Vector3(0.03, 0.004, 0.006), Transform3D.IDENTITY, 0.3, 0.9, 8)
	# Fuß von der Ferse zur Spitze (entlang -Z), flache Sohle, Kappe
	var foot_xf := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
	k.tube(boots, [
		[-0.075, 0.036, 0.04, -0.41, 0.7],
		[-0.065, 0.045, 0.051, -0.406, 0.85],
		[-0.04, 0.049, 0.056, -0.405, 0.95],
		[0.0, 0.05, 0.053, -0.408, 1.0],
		[0.05, 0.05, 0.048, -0.412, 1.0],
		[0.1, 0.049, 0.041, -0.42, 1.0],
		[0.14, 0.046, 0.034, -0.427, 0.95],
		[0.17, 0.04, 0.027, -0.433, 0.9],
		[0.19, 0.03, 0.02, -0.437, 0.8],
		[0.2, 0.016, 0.012, -0.44, 0.7],
	], foot_xf, 20, 3.0)
	# Sohle mit Rand und Absatz
	k.rbox(SOLE, Vector3(0.0, -0.451, -0.055), Vector3(0.104, 0.017, 0.27), Transform3D.IDENTITY, 0.3, 0.7, 14)
	k.rbox(SOLE, Vector3(0.0, -0.443, 0.038), Vector3(0.088, 0.032, 0.072), Transform3D.IDENTITY, 0.3, 0.7, 12)
	if k.fine:
		k.rbox(SOLE, Vector3(0.0, -0.441, -0.085), Vector3(0.106, 0.006, 0.18), Transform3D.IDENTITY, 0.3, 0.55, 12)


static func _upper_arm(k: MeshKit, u: Dictionary) -> void:
	var tunic: Color = u["tunic"]
	# Ärmel mit rundem Schulteransatz (Deltamuskel), zum Ellbogen schmaler
	k.tube(tunic, [
		[-0.315, 0.039, 0.039, 0.0, 0.65],
		[-0.29, 0.044, 0.045, 0.0, 0.75],
		[-0.25, 0.046, 0.048, 0.0, 0.82],
		[-0.2, 0.049, 0.051, 0.002, 0.95],
		[-0.14, 0.052, 0.054, 0.003, 1.0],
		[-0.08, 0.055, 0.057, 0.002, 1.0],
		[-0.035, 0.057, 0.058, 0.0, 1.0],
		[-0.008, 0.055, 0.056, 0.0, 1.0],
		[0.005, 0.049, 0.05, 0.0, 0.98],
		[0.013, 0.036, 0.037, 0.0, 0.96],
		[0.017, 0.016, 0.017, 0.0, 0.95],
	], Transform3D.IDENTITY, 22)
	if u.get("medic_band", false):
		# Armbinde mit rotem Kreuz außen, vorn und hinten
		k.tube(MEDIC_WHITE, [
			[-0.2, 0.055, 0.057, 0.002, 0.9],
			[-0.195, 0.057, 0.059, 0.002, 1.0],
			[-0.105, 0.061, 0.063, 0.002, 1.0],
			[-0.1, 0.059, 0.061, 0.002, 0.9],
		], Transform3D.IDENTITY, 22)
		for i in 4:
			var side := Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3.ZERO)
			k.rbox(MEDIC_RED, Vector3(0.0, -0.15, 0.061), Vector3(0.018, 0.062, 0.008), side, 0.2, 1.0, 8)
			k.rbox(MEDIC_RED, Vector3(0.0, -0.15, 0.061), Vector3(0.054, 0.02, 0.009), side, 0.2, 1.0, 8)
	# Ellbogen
	k.ellipsoid(tunic, Vector3(0.0, -0.29, 0.003), Vector3(0.043, 0.043, 0.044), Transform3D.IDENTITY, 14, 8, 0.85)
	if k.fine:
		# Falten in der Armbeuge (innen = -Z)
		for y: float in [-0.24, -0.26]:
			k.rbox(tunic, Vector3(0.0, y, -0.044), Vector3(0.048, 0.006, 0.01), Transform3D.IDENTITY, 0.4, 0.7, 8)


static func _forearm(k: MeshKit, u: Dictionary, faction: int, thumb: float) -> void:
	var tunic: Color = u["tunic"]
	# Ärmel mit Aufschlag
	k.tube(tunic, [
		[0.012, 0.044, 0.046, 0.0, 0.75],
		[-0.03, 0.048, 0.048, 0.0, 0.95],
		[-0.09, 0.049, 0.048, 0.0, 1.0],
		[-0.15, 0.046, 0.044, 0.0, 0.97],
		[-0.19, 0.043, 0.041, 0.0, 0.92],
		[-0.2, 0.047, 0.045, 0.0, 0.8],
		[-0.232, 0.048, 0.046, 0.0, 0.85],
		[-0.24, 0.044, 0.042, 0.0, 0.55],
	], Transform3D.IDENTITY, 20)
	if k.fine and faction == 1:
		k.ellipsoid(Color(0.3, 0.3, 0.22), Vector3(0.0, -0.216, 0.047), Vector3(0.006, 0.006, 0.003), Transform3D.IDENTITY, 6, 3)
	# Handgelenk
	k.tube(SKIN, [[-0.222, 0.026, 0.022, 0.0, 0.8], [-0.238, 0.024, 0.02, 0.0, 0.9], [-0.25, 0.025, 0.02, -0.002]], Transform3D.IDENTITY, 14)
	# Faust: Griff kurz hinter dem Ende des Unterarms (IK-Ziel bei y -0.28), um die Längsachse
	# des Unterarms so gedreht, dass die Finger in den üblichen Haltungen um die Waffe greifen.
	var twist: float = FIST_TWIST[0 if thumb < 0.0 else 1]
	_fist(k, thumb, Transform3D(Basis(Vector3.UP, twist), FIST_GRIP) * Transform3D(Basis.IDENTITY, -FIST_CENTER))


## Geschlossene Faust um einen Griff (Achse parallel zu X, Mitte y -0.318, z -0.016).
## Handrücken zeigt nach +Z, Finger krümmen sich nach -Z, der Daumen liegt auf der Seite
## thumb (±1) und legt sich vorne über Zeige- und Mittelfinger.
static func _fist(k: MeshKit, thumb: float, xf: Transform3D) -> void:
	# Mittelhand
	k.tube(SKIN, [
		[-0.32, 0.026, 0.012, -0.003, 0.85],
		[-0.313, 0.031, 0.016, -0.004, 0.95],
		[-0.298, 0.033, 0.019, -0.005, 1.0],
		[-0.282, 0.032, 0.019, -0.004, 1.0],
		[-0.268, 0.028, 0.017, -0.002, 0.95],
		[-0.258, 0.023, 0.015, 0.0, 0.85],
	], xf, 16, 2.6)
	# Daumenballen
	k.ellipsoid(SKIN, Vector3(0.02 * thumb, -0.283, -0.015), Vector3(0.012, 0.019, 0.011), xf, 12, 7, 0.95, 0.85)
	if not k.fine:
		# Grobe Stufe: Fäustling statt einzelner Finger
		k.rbox(SKIN, Vector3(0.0, -0.318, -0.016), Vector3(0.056, 0.044, 0.05), xf, 0.45, 0.95, 10)
		k.ellipsoid(SKIN, Vector3(0.012 * thumb, -0.306, -0.038), Vector3(0.016, 0.009, 0.008), xf, 8, 4, 0.9)
		return
	# Finger: Zeige-, Mittel-, Ring-, kleiner Finger (von der Daumenseite aus)
	var fingers := [[0.0185, 0.0073, 1.0], [0.006, 0.0076, 1.04], [-0.0065, 0.0071, 0.98], [-0.018, 0.0061, 0.88]]
	var n := k.seg(9, 5)
	for f: Array in fingers:
		var x: float = f[0] * thumb
		var r: float = f[1]
		var curl: float = 0.019 * float(f[2])
		var path := PackedVector3Array()
		var scales := PackedFloat32Array()
		for i in n:
			var t := float(i) / float(n - 1)
			var a := lerpf(-0.35, 4.05, t)
			path.append(Vector3(x, -0.318 - sin(a) * curl, -0.016 + cos(a) * curl))
			scales.append(lerpf(1.0, 0.78, t) * (0.6 if i == n - 1 else 1.0))
		k.sweep(SKIN, path, r, r * 0.92, Vector3.RIGHT, xf, 8, 2.0, false, 0.97, scales)
		# Knöchel und Fingergelenke
		k.ellipsoid(SKIN, Vector3(x, -0.316, 0.002), Vector3(r * 1.05, r, r * 0.95), xf, 8, 5, 1.0)
		var mid := Vector3(x, -0.318 - sin(1.5) * curl, -0.016 + cos(1.5) * curl)
		k.ellipsoid(SKIN, mid, Vector3(r * 1.02, r * 0.95, r * 0.95), xf, 8, 5, 0.9)
	# Daumen: zwei Glieder, legt sich vorne über die Finger
	var thumb_path := PackedVector3Array([
		Vector3(0.024 * thumb, -0.279, -0.013), Vector3(0.028 * thumb, -0.293, -0.025),
		Vector3(0.022 * thumb, -0.305, -0.036), Vector3(0.012 * thumb, -0.311, -0.042),
		Vector3(0.002 * thumb, -0.312, -0.044),
	])
	k.sweep(SKIN, thumb_path, 0.0086, 0.0078, Vector3.RIGHT, xf, 8, 2.0, false, 0.96,
			PackedFloat32Array([1.0, 0.98, 0.9, 0.8, 0.55]))
	# Fingernagel des Daumens
	k.ellipsoid(Color(0.8, 0.66, 0.56), Vector3(0.006 * thumb, -0.31, -0.05), Vector3(0.005, 0.0015, 0.004), xf, 6, 3)


## Wundfläche: Fleisch mit Knochen in der Mitte (Ursprung in der Mitte, zeigt nach +Y).
static func _stump(k: MeshKit) -> void:
	k.ellipsoid(FLESH, Vector3.ZERO, Vector3(0.05, 0.02, 0.05), Transform3D.IDENTITY, 16, 6, 1.0, 0.6)
	k.ellipsoid(BONE, Vector3(0.0, 0.012, 0.0), Vector3(0.016, 0.014, 0.016), Transform3D.IDENTITY, 10, 5)
	for i in 7:
		var a := TAU * float(i) / 7.0 + 0.4
		k.ellipsoid(FLESH * 0.7, Vector3(cos(a) * 0.035, 0.01, sin(a) * 0.035), Vector3(0.014, 0.018, 0.012), Transform3D.IDENTITY, 8, 4)


# ---------------------------------------------------------------- Waffen

static func _z(k: MeshKit, c: Color, rings: Array, segs := 16, e := 2.0, y := 0.0, x := 0.0) -> void:
	# Röhre entlang -Z: Ring [z, Breite/2, Höhe/2, Versatz y, Ton]
	var conv := []
	for r: Array in rings:
		conv.append([-float(r[0]), r[1], r[2], r[3] if r.size() > 3 else 0.0, r[4] if r.size() > 4 else 1.0])
	k.tube(c, conv, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(x, y, 0.0)), segs, e)


## Lauf von z0 nach z1 (z1 vorne) mit Mündung: leicht verjüngt, vorne gefaste Krone.
static func _barrel(k: MeshKit, z0: float, z1: float, r: float, y := 0.015, c := METAL) -> void:
	var len := z0 - z1
	k.lathe(c, [[0.0, r * 1.08, 0.85], [len * 0.25, r * 1.04], [len - 0.012, r * 0.96], [len - 0.003, r * 0.96, 0.8], [len, r * 0.7, 0.5]],
		Vector3(0.0, y, z0), Vector3(0.0, y, z1), Transform3D.IDENTITY, 14)
	if k.fine:
		# Bohrung als dunkler Punkt
		k.ellipsoid(Color(0.02, 0.02, 0.02), Vector3(0.0, y, z1 + 0.0005), Vector3(r * 0.45, r * 0.45, 0.0015), Transform3D.IDENTITY, 8, 3)


## Ring um Lauf und Schaft (Laufring, Oberring). r: halbe Breite/Höhe, y: Mitte.
static func _band(k: MeshKit, z: float, w: float, h: float, y: float, depth := 0.012, c := METAL) -> void:
	k.tube(c, [[-depth * 0.5, w, h, 0.0, 0.75], [-depth * 0.35, w * 1.04, h * 1.04], [depth * 0.35, w * 1.04, h * 1.04], [depth * 0.5, w, h, 0.0, 0.75]],
		Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, y, z)), 16, 3.0)


## Abzugsbügel mit Abzug; z vorne/hinten des Bügels, y Unterkante des Schafts.
static func _trigger(k: MeshKit, z_front: float, z_back: float, y: float) -> void:
	var mid := (z_front + z_back) * 0.5
	k.sweep(METAL, PackedVector3Array([
		Vector3(0.0, y + 0.004, z_front), Vector3(0.0, y - 0.022, z_front + 0.008), Vector3(0.0, y - 0.032, mid),
		Vector3(0.0, y - 0.026, z_back - 0.008), Vector3(0.0, y + 0.002, z_back),
	]), 0.0045, 0.0035, Vector3.RIGHT, Transform3D.IDENTITY, 8)
	if k.fine:
		k.sweep(METAL, PackedVector3Array([Vector3(0.0, y + 0.002, mid - 0.004), Vector3(0.0, y - 0.012, mid), Vector3(0.0, y - 0.019, mid + 0.006)]),
			0.0025, 0.0018, Vector3.RIGHT, Transform3D.IDENTITY, 6)


## Riemenbügel (kleiner Ring) quer zur Waffe.
static func _swivel(k: MeshKit, at: Vector3) -> void:
	if k.fine:
		k.sweep(METAL, _ring_path(at, 0.008, Vector3.RIGHT, 10), 0.0018, 0.0018, Vector3.UP, Transform3D.IDENTITY, 4, 2.0, true)


## Schraube oder Niete seitlich (beide Seiten), x = halbe Breite an der Stelle.
static func _screws(k: MeshKit, x: float, y: float, z: float, r := 0.004, c := METAL) -> void:
	if k.fine:
		for side: float in [-1.0, 1.0]:
			k.ellipsoid(c, Vector3(x * side, y, z), Vector3(0.0015, r, r), Transform3D.IDENTITY, 8, 3)


## Repetiergewehr Kar98k bzw. Mosin-Nagant 1891/30.
static func _bolt_rifle(k: MeshKit, rear: float, front: float, mosin: bool) -> void:
	var wood := Color(0.45, 0.28, 0.14) if mosin else WOOD
	# Schaft mit Kolben, Kolbenhals, Magazinkasten und Vorderschaft
	_z(k, wood, [
		[rear, 0.021, 0.058, -0.047, 0.75],
		[rear - 0.008, 0.023, 0.064, -0.045, 0.95],
		[rear - 0.06, 0.023, 0.063, -0.043],
		[rear - 0.14, 0.022, 0.054, -0.037],
		[rear - 0.2, 0.02, 0.042, -0.029],
		[rear - 0.24, 0.017, 0.03, -0.016, 0.9],
		[rear - 0.27, 0.017, 0.028, -0.011, 0.85],
		[rear - 0.3, 0.02, 0.033, -0.013],
		[rear - 0.42, 0.021, 0.035, -0.015],
		[rear - 0.47, 0.02, 0.028, -0.008],
		[rear - 0.56, 0.019, 0.024, -0.004],
		[front + 0.26, 0.017, 0.021, -0.001, 0.95],
		[front + 0.12, 0.015, 0.019, 0.0, 0.85],
		[front + 0.1, 0.012, 0.014, 0.004, 0.7],
	], 18, 2.6)
	# Kolbenkappe, Oberer Handschutz
	k.rbox(METAL, Vector3(0.0, -0.065, rear - 0.004), Vector3(0.047, 0.126, 0.01), Transform3D.IDENTITY, 0.3, 0.7, 10)
	_z(k, wood, [[rear - 0.53, 0.01, 0.006, 0.026, 0.8], [rear - 0.55, 0.013, 0.009, 0.027], [front + 0.24, 0.012, 0.008, 0.026], [front + 0.22, 0.009, 0.006, 0.025, 0.8]], 12, 2.6)
	if k.fine:
		# Riemenschlitz im Kolben, Kolbenscheibe, Griffmulden am Vorderschaft
		for side: float in [-1.0, 1.0]:
			k.ellipsoid(Color(0.08, 0.05, 0.03), Vector3(0.022 * side, -0.06, rear - 0.17), Vector3(0.002, 0.007, 0.018), Transform3D.IDENTITY, 8, 4)
			if not mosin:
				k.rbox(wood * 0.7, Vector3(0.019 * side, -0.004, rear - 0.64), Vector3(0.004, 0.006, 0.22), Transform3D.IDENTITY, 0.3, 0.7, 8)
		if not mosin:
			k.lathe(METAL, [[0.0, 0.012, 0.8], [0.002, 0.012, 0.8]], Vector3(0.023, -0.045, rear - 0.11), Vector3(0.03, -0.045, rear - 0.11), Transform3D.IDENTITY, 12)
	# Hülse (Mosin sechskantig), Kammer mit Kammerstängel, Abzugsbügel, Bodenplatte
	if mosin:
		k.cylinder(METAL, Vector3(0.0, 0.02, rear - 0.28), Vector3(0.0, 0.02, rear - 0.52), 0.017, Transform3D.IDENTITY, 6)
	else:
		k.cylinder(METAL, Vector3(0.0, 0.02, rear - 0.28), Vector3(0.0, 0.02, rear - 0.46), 0.016, Transform3D.IDENTITY, 16)
		k.cylinder(METAL, Vector3(0.0, 0.02, rear - 0.46), Vector3(0.0, 0.02, rear - 0.52), 0.018, Transform3D.IDENTITY, 16)
	k.cylinder(METAL, Vector3(0.0, 0.026, rear - 0.24), Vector3(0.0, 0.026, rear - 0.34), 0.012, Transform3D.IDENTITY, 14)
	k.lathe(METAL, [[0.0, 0.009, 0.8], [0.012, 0.013], [0.03, 0.012, 0.9]], Vector3(0.0, 0.028, rear - 0.21), Vector3(0.0, 0.028, rear - 0.3), Transform3D.IDENTITY, 12)
	if mosin:
		k.sweep(METAL, PackedVector3Array([Vector3(0.01, 0.026, rear - 0.27), Vector3(0.035, 0.024, rear - 0.27), Vector3(0.052, 0.022, rear - 0.268)]),
			0.0048, 0.0048, Vector3.FORWARD, Transform3D.IDENTITY, 8)
		k.ellipsoid(METAL, Vector3(0.056, 0.022, rear - 0.268), Vector3(0.009, 0.009, 0.009), Transform3D.IDENTITY, 10, 6)
	else:
		k.sweep(METAL, PackedVector3Array([Vector3(0.01, 0.026, rear - 0.27), Vector3(0.032, 0.018, rear - 0.27), Vector3(0.046, 0.004, rear - 0.265), Vector3(0.052, -0.012, rear - 0.258)]),
			0.0048, 0.0048, Vector3.FORWARD, Transform3D.IDENTITY, 8)
		k.ellipsoid(METAL, Vector3(0.054, -0.016, rear - 0.257), Vector3(0.0105, 0.0105, 0.0105), Transform3D.IDENTITY, 10, 6)
		if k.fine:
			# Sicherungsflügel hinten an der Kammer
			k.rbox(METAL, Vector3(0.006, 0.042, rear - 0.215), Vector3(0.006, 0.014, 0.008), Transform3D.IDENTITY, 0.3, 0.9, 8)
	_trigger(k, rear - 0.36, rear - 0.25, -0.03)
	k.rbox(METAL, Vector3(0.0, -0.052, rear - 0.4), Vector3(0.024, 0.006, 0.085), Transform3D.IDENTITY, 0.3, 0.8, 10)
	_screws(k, 0.021, -0.02, rear - 0.33)
	_screws(k, 0.021, -0.02, rear - 0.45)
	# Lauf, Visier, Ringe, Korn mit Kornschutz, Seitengewehrhalter, Putzstock
	_barrel(k, rear - 0.3, front, 0.0105, 0.018)
	k.rbox(METAL, Vector3(0.0, 0.032, rear - 0.56), Vector3(0.02, 0.012, 0.06), Transform3D.IDENTITY, 0.3, 0.9, 10)
	k.rbox(METAL, Vector3(0.0, 0.04, rear - 0.555), Vector3(0.016, 0.004, 0.05), Transform3D(Basis(Vector3.RIGHT, 0.06), Vector3.ZERO), 0.3, 0.8, 8)
	var band_rear := rear - (0.82 if mosin else 0.76)
	_band(k, band_rear, 0.021, 0.024, 0.004)
	_band(k, front + 0.115, 0.017, 0.022, 0.006, 0.02 if not mosin else 0.012)
	if mosin:
		_band(k, front + 0.2, 0.019, 0.023, 0.005)
	_swivel(k, Vector3(0.0, -0.026, band_rear))
	_swivel(k, Vector3(0.0, -0.11, rear - 0.12))
	k.lathe(METAL, [[0.0, 0.012, 0.8], [0.025, 0.012, 0.8]], Vector3(0.0, 0.018, front + 0.03), Vector3(0.0, 0.018, front), Transform3D.IDENTITY, 12)
	k.rbox(METAL, Vector3(0.0, 0.035, front + 0.016), Vector3(0.004, 0.016, 0.01), Transform3D.IDENTITY, 0.3, 1.0, 8)
	if k.fine:
		var hood := PackedVector3Array()
		for i in 7:
			var a := PI * float(i) / 6.0
			hood.append(Vector3(cos(a) * 0.011, 0.031 + sin(a) * 0.011, front + 0.016))
		k.sweep(METAL, hood, 0.002, 0.009, Vector3.FORWARD, Transform3D.IDENTITY, 4, 4.0)
		if not mosin:
			k.rbox(METAL, Vector3(0.0, -0.004, front + 0.06), Vector3(0.01, 0.01, 0.05), Transform3D.IDENTITY, 0.3, 0.85, 8)
		k.cylinder(METAL, Vector3(0.0, -0.006, front + 0.1), Vector3(0.0, -0.006, front + 0.008), 0.003, Transform3D.IDENTITY, 6)
	# Riemen
	k.sweep(LEATHER, PackedVector3Array([Vector3(0.0, -0.11, rear - 0.12), Vector3(0.0, -0.13, rear - 0.35), Vector3(0.0, -0.12, rear - 0.55),
			Vector3(0.0, -0.08, band_rear + 0.12), Vector3(0.0, -0.028, band_rear)]),
		0.012, 0.002, Vector3.RIGHT, Transform3D.IDENTITY, 4, 4.0)


static func _weapon(k: MeshKit, id: StringName, length: float) -> void:
	var rear := 0.25
	var front := rear - length
	match id:
		&"kar98k", &"mosin":
			_bolt_rifle(k, rear, front, id == &"mosin")
		&"mp40":
			# Gehäuse mit Rillen, Lauf mit Auflageschiene, Magazinschacht und Stangenmagazin,
			# Griffstück aus Bakelit, Klappschaft, Kammerstängel, Visier und Kornschutz
			var ribs := []
			for i in 14:
				var z := lerpf(rear - 0.17, front + 0.22, float(i) / 13.0)
				ribs.append([z, 0.021 if i % 2 == 0 else 0.0195, 0.021 if i % 2 == 0 else 0.0195, 0.0, 1.0 if i % 2 == 0 else 0.7])
			_z(k, METAL, ribs if k.fine else [[rear - 0.17, 0.021, 0.021], [front + 0.22, 0.021, 0.021]], 16)
			k.lathe(METAL, [[0.0, 0.017, 0.8], [0.012, 0.021], [0.02, 0.021, 0.8]], Vector3(0.0, 0.0, rear - 0.15), Vector3(0.0, 0.0, rear - 0.19), Transform3D.IDENTITY, 14)
			_barrel(k, front + 0.22, front, 0.0105, 0.0)
			k.rbox(BAKELITE, Vector3(0.0, -0.018, front + 0.17), Vector3(0.018, 0.01, 0.1), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(METAL, Vector3(0.0, -0.016, front + 0.035), Vector3(0.01, 0.022, 0.03), Transform3D.IDENTITY, 0.3, 0.85, 8)
			k.rbox(METAL, Vector3(0.0, -0.036, rear - 0.22), Vector3(0.036, 0.042, 0.17), Transform3D.IDENTITY, 0.3, 0.9, 10)
			k.rbox(BAKELITE, Vector3(0.0, -0.09, rear - 0.2), Vector3(0.03, 0.1, 0.042), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO), 0.4, 1.0, 10)
			if k.fine:
				for i in 5:
					k.rbox(BAKELITE * 0.7, Vector3(0.0, -0.06 - 0.016 * i, rear - 0.19 - 0.004 * i), Vector3(0.032, 0.004, 0.044), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO), 0.3, 0.8, 8)
			_trigger(k, rear - 0.265, rear - 0.2, -0.056)
			# Magazinschacht und Magazin
			k.rbox(METAL, Vector3(0.0, -0.045, front + 0.3), Vector3(0.042, 0.055, 0.052), Transform3D.IDENTITY, 0.25, 0.85, 10)
			if k.fine:
				for i in 3:
					k.rbox(METAL, Vector3(0.0, -0.04 + 0.012 * i, front + 0.3), Vector3(0.045, 0.004, 0.055), Transform3D.IDENTITY, 0.3, 0.7, 8)
			k.rbox(METAL, Vector3(0.0, -0.165, front + 0.3), Vector3(0.024, 0.2, 0.036), Transform3D.IDENTITY, 0.3, 0.9, 10)
			k.rbox(METAL, Vector3(0.0, -0.268, front + 0.3), Vector3(0.028, 0.012, 0.04), Transform3D.IDENTITY, 0.3, 0.75, 8)
			# Klappschaft mit Schulterstütze
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.014 * side, -0.02, rear - 0.17), Vector3(0.014 * side, -0.035, rear - 0.01), 0.005, Transform3D.IDENTITY, 8)
			k.rbox(METAL, Vector3(0.0, -0.05, rear - 0.01), Vector3(0.04, 0.085, 0.012), Transform3D.IDENTITY, 0.3, 0.8, 10)
			if k.fine:
				k.rbox(METAL_DARK, Vector3(0.0, -0.05, rear - 0.004), Vector3(0.03, 0.07, 0.004), Transform3D.IDENTITY, 0.3, 0.7, 8)
			# Kammerstängel links, Visier, Korn mit Schutz
			k.cylinder(METAL, Vector3(-0.018, 0.01, rear - 0.26), Vector3(-0.045, 0.01, rear - 0.26), 0.005, Transform3D.IDENTITY, 8)
			k.ellipsoid(METAL, Vector3(-0.048, 0.01, rear - 0.26), Vector3(0.008, 0.008, 0.008), Transform3D.IDENTITY, 8, 5)
			k.rbox(METAL, Vector3(0.0, 0.027, rear - 0.25), Vector3(0.014, 0.012, 0.03), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(METAL, Vector3(0.0, 0.025, front + 0.03), Vector3(0.004, 0.02, 0.008), Transform3D.IDENTITY, 0.3, 1.0, 6)
			if k.fine:
				var hood := PackedVector3Array()
				for i in 7:
					var a := PI * float(i) / 6.0
					hood.append(Vector3(cos(a) * 0.012, 0.022 + sin(a) * 0.011, front + 0.03))
				k.sweep(METAL, hood, 0.002, 0.008, Vector3.FORWARD, Transform3D.IDENTITY, 4, 4.0)
				_swivel(k, Vector3(0.0, -0.02, rear - 0.08))
		&"ppsh41":
			# Holzschaft, Gehäuse mit Klappdeckel, Laufmantel mit Kühlschlitzen und
			# Mündungsbremse, Trommelmagazin, Abzugsbügel, Kippvisier
			_z(k, WOOD, [
				[rear, 0.022, 0.055, -0.042, 0.75], [rear - 0.008, 0.024, 0.06, -0.041],
				[rear - 0.1, 0.022, 0.05, -0.034], [rear - 0.2, 0.018, 0.031, -0.013, 0.9],
				[rear - 0.25, 0.019, 0.03, -0.011], [rear - 0.32, 0.024, 0.036, -0.009],
				[rear - 0.42, 0.023, 0.032, -0.006], [rear - 0.44, 0.02, 0.026, -0.004, 0.8],
			], 16, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.06, rear - 0.003), Vector3(0.046, 0.11, 0.008), Transform3D.IDENTITY, 0.3, 0.75, 10)
			k.cylinder(METAL, Vector3(0.0, 0.012, rear - 0.38), Vector3(0.0, 0.012, rear - 0.56), 0.022, Transform3D.IDENTITY, 16)
			k.rbox(METAL, Vector3(0.0, 0.03, rear - 0.46), Vector3(0.036, 0.012, 0.15), Transform3D.IDENTITY, 0.3, 0.85, 10)
			var jacket := []
			var jn := 14 if k.fine else 2
			for i in jn:
				var z := lerpf(rear - 0.56, front + 0.035, float(i) / float(jn - 1))
				jacket.append([z, 0.021, 0.021, 0.012, 1.0 if i % 2 == 0 else 0.6])
			_z(k, METAL, jacket, 16)
			if k.fine:
				# Kühlschlitze seitlich und oben
				for i in 6:
					var z := lerpf(rear - 0.6, front + 0.09, float(i) / 5.0)
					for a: float in [0.0, PI * 0.5, PI]:
						var n := Vector3(cos(a), sin(a), 0.0)
						k.ellipsoid(METAL_DARK, Vector3(0.0, 0.012, z) + n * 0.0205, Vector3(0.004 + absf(n.y) * 0.002, 0.004, 0.012), Transform3D.IDENTITY, 6, 3)
			# Mündungsbremse: schräg abgeschnittene Kappe
			k.rbox(METAL, Vector3(0.0, 0.016, front + 0.02), Vector3(0.044, 0.04, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO), 0.35, 0.85, 10)
			_barrel(k, front + 0.04, front - 0.002, 0.009, 0.006)
			# Trommelmagazin mit Rippen und Deckel
			k.lathe(METAL, [[0.0, 0.098, 0.75], [0.004, 0.105], [0.018, 0.106], [0.02, 0.1, 0.8], [0.024, 0.106], [0.058, 0.106], [0.062, 0.1, 0.75]],
				Vector3(-0.031, -0.1, rear - 0.5), Vector3(0.031, -0.1, rear - 0.5), Transform3D.IDENTITY, 28)
			k.lathe(METAL, [[0.0, 0.03, 0.6], [0.075, 0.03, 0.6]], Vector3(-0.038, -0.1, rear - 0.5), Vector3(0.038, -0.1, rear - 0.5), Transform3D.IDENTITY, 14)
			if k.fine:
				k.lathe(METAL_DARK, [[0.0, 0.012], [0.08, 0.012]], Vector3(-0.04, -0.1, rear - 0.5), Vector3(0.04, -0.1, rear - 0.5), Transform3D.IDENTITY, 10)
			k.rbox(METAL, Vector3(0.0, -0.01, rear - 0.5), Vector3(0.03, 0.03, 0.06), Transform3D.IDENTITY, 0.3, 0.8, 8)
			_trigger(k, rear - 0.335, rear - 0.24, -0.022)
			k.rbox(METAL, Vector3(0.0, 0.034, rear - 0.38), Vector3(0.016, 0.01, 0.025), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(METAL, Vector3(0.0, 0.036, front + 0.05), Vector3(0.004, 0.014, 0.008), Transform3D.IDENTITY, 0.3, 1.0, 6)
			_screws(k, 0.024, -0.005, rear - 0.36)
			_swivel(k, Vector3(0.0, -0.09, rear - 0.1))
		&"mg34":
			# Kolben, Gehäuse mit Zuführerdeckel, Laufmantel mit runden Kühllöchern,
			# Rückstoßverstärker, Griffstück, Gurttrommel links, Zweibein
			_z(k, BAKELITE, [
				[rear, 0.022, 0.058, -0.035, 0.75], [rear - 0.008, 0.024, 0.063, -0.035], [rear - 0.08, 0.022, 0.054, -0.03],
				[rear - 0.16, 0.017, 0.032, -0.012], [rear - 0.2, 0.017, 0.028, -0.008, 0.85],
			], 16, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.035, rear - 0.003), Vector3(0.046, 0.12, 0.008), Transform3D.IDENTITY, 0.3, 0.75, 10)
			k.cylinder(METAL, Vector3(0.0, 0.0, rear - 0.18), Vector3(0.0, 0.0, rear - 0.48), 0.028, Transform3D.IDENTITY, 18)
			k.rbox(METAL, Vector3(0.0, 0.03, rear - 0.33), Vector3(0.052, 0.022, 0.2), Transform3D.IDENTITY, 0.3, 0.8, 10)
			if k.fine:
				k.cylinder(METAL, Vector3(-0.028, 0.035, rear - 0.24), Vector3(0.028, 0.035, rear - 0.24), 0.006, Transform3D.IDENTITY, 8)
				k.rbox(METAL, Vector3(0.0, 0.047, rear - 0.42), Vector3(0.01, 0.018, 0.02), Transform3D.IDENTITY, 0.3, 0.9, 8)
			var jk := []
			var jn := 16 if k.fine else 2
			for i in jn:
				var z := lerpf(rear - 0.48, front + 0.14, float(i) / float(jn - 1))
				jk.append([z, 0.026, 0.026, 0.0, 1.0 if i % 2 == 0 else 0.55])
			_z(k, METAL, jk, 16)
			if k.fine:
				for i in 7:
					var z := lerpf(rear - 0.52, front + 0.2, float(i) / 6.0)
					for a: float in [0.0, PI * 0.5, PI, PI * 1.5]:
						var n := Vector3(cos(a), sin(a), 0.0)
						k.ellipsoid(METAL_DARK, n * 0.0255 + Vector3(0.0, 0.0, z), Vector3(0.006, 0.006, 0.006) - n.abs() * 0.0045, Transform3D.IDENTITY, 6, 3)
			k.lathe(METAL, [[0.0, 0.03, 0.9], [0.06, 0.033], [0.11, 0.033], [0.13, 0.026], [0.14, 0.02, 0.7]], Vector3(0.0, 0.0, front + 0.14), Vector3(0.0, 0.0, front), Transform3D.IDENTITY, 16)
			k.rbox(BAKELITE, Vector3(0.0, -0.08, rear - 0.25), Vector3(0.03, 0.1, 0.042), Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO), 0.4, 1.0, 10)
			_trigger(k, rear - 0.3, rear - 0.22, -0.03)
			# Gurttrommel 50 Schuss links am Gehäuse
			k.lathe(METAL, [[0.0, 0.058, 0.8], [0.004, 0.064], [0.04, 0.064, 0.9], [0.044, 0.06], [0.076, 0.064], [0.08, 0.058, 0.8]],
				Vector3(-0.03, -0.04, rear - 0.5), Vector3(-0.11, -0.04, rear - 0.5), Transform3D.IDENTITY, 24)
			if k.fine:
				k.sweep(METAL, PackedVector3Array([Vector3(-0.07, 0.025, rear - 0.53), Vector3(-0.07, 0.045, rear - 0.5), Vector3(-0.07, 0.025, rear - 0.47)]),
					0.003, 0.003, Vector3.RIGHT, Transform3D.IDENTITY, 6)
			# Zweibein (angeklappt) mit Füßen
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.015 * side, -0.01, front + 0.3), Vector3(0.025 * side, -0.03, front + 0.62), 0.006, Transform3D.IDENTITY, 8)
				k.rbox(METAL, Vector3(0.026 * side, -0.032, front + 0.63), Vector3(0.01, 0.006, 0.03), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(METAL, Vector3(0.0, -0.005, front + 0.3), Vector3(0.05, 0.018, 0.025), Transform3D.IDENTITY, 0.3, 0.85, 8)
			k.rbox(METAL, Vector3(0.0, 0.035, front + 0.05), Vector3(0.004, 0.018, 0.008), Transform3D.IDENTITY, 0.3, 1.0, 6)
		&"dp28":
			# Holzkolben, Gehäuse, Laufmantel mit Längsrippen und Schlitzen, konischer
			# Feuerdämpfer, Tellermagazin mit Rippen und Mittelnabe, Zweibein
			_z(k, WOOD, [
				[rear, 0.022, 0.06, -0.042, 0.75], [rear - 0.008, 0.024, 0.065, -0.041], [rear - 0.1, 0.022, 0.054, -0.034],
				[rear - 0.22, 0.017, 0.03, -0.012, 0.9], [rear - 0.3, 0.02, 0.031, -0.01],
			], 16, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.042, rear - 0.003), Vector3(0.047, 0.125, 0.008), Transform3D.IDENTITY, 0.3, 0.75, 10)
			k.cylinder(METAL, Vector3(0.0, 0.0, rear - 0.3), Vector3(0.0, 0.0, rear - 0.6), 0.026, Transform3D.IDENTITY, 16)
			k.rbox(METAL, Vector3(0.0, -0.03, rear - 0.42), Vector3(0.04, 0.03, 0.2), Transform3D.IDENTITY, 0.3, 0.85, 10)
			var rib := []
			var rn := 18 if k.fine else 2
			for i in rn:
				var z := lerpf(rear - 0.6, front + 0.2, float(i) / float(rn - 1))
				rib.append([z, 0.032 if i % 2 == 0 else 0.029, 0.032 if i % 2 == 0 else 0.029, 0.0, 1.0 if i % 2 == 0 else 0.6])
			_z(k, METAL, rib, 16)
			if k.fine:
				for i in 5:
					var z := lerpf(rear - 0.66, front + 0.26, float(i) / 4.0)
					for side: float in [-1.0, 1.0]:
						k.ellipsoid(METAL_DARK, Vector3(0.031 * side, 0.0, z), Vector3(0.002, 0.007, 0.022), Transform3D.IDENTITY, 6, 3)
			_barrel(k, front + 0.2, front + 0.07, 0.012, 0.0)
			k.lathe(METAL, [[0.0, 0.013, 0.8], [0.07, 0.022], [0.075, 0.02, 0.6]], Vector3(0.0, 0.0, front + 0.075), Vector3(0.0, 0.0, front), Transform3D.IDENTITY, 14)
			k.lathe(METAL, [[0.0, 0.03, 0.9], [0.008, 0.13, 0.8], [0.012, 0.132], [0.028, 0.132], [0.032, 0.125, 0.85], [0.04, 0.05, 0.7], [0.05, 0.03, 0.8]],
				Vector3(0.0, 0.032, rear - 0.5), Vector3(0.0, 0.082, rear - 0.5), Transform3D.IDENTITY, 32)
			if k.fine:
				for i in 12:
					var a := TAU * float(i) / 12.0
					var d := Vector3(cos(a), 0.0, sin(a))
					k.sweep(METAL_DARK, PackedVector3Array([Vector3(0.0, 0.068, rear - 0.5) + d * 0.045, Vector3(0.0, 0.066, rear - 0.5) + d * 0.122]),
						0.004, 0.002, Vector3.UP, Transform3D.IDENTITY, 4, 4.0)
			k.lathe(METAL, [[0.0, 0.016], [0.012, 0.012, 0.8]], Vector3(0.0, 0.08, rear - 0.5), Vector3(0.0, 0.095, rear - 0.5), Transform3D.IDENTITY, 10)
			_trigger(k, rear - 0.33, rear - 0.24, -0.028)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.0, -0.02, front + 0.35), Vector3(0.12 * side, -0.32, front + 0.3), 0.007, Transform3D.IDENTITY, 8)
				k.rbox(METAL, Vector3(0.122 * side, -0.326, front + 0.3), Vector3(0.012, 0.006, 0.03), Transform3D.IDENTITY, 0.3, 0.85, 8)
			k.rbox(METAL, Vector3(0.0, 0.045, front + 0.1), Vector3(0.004, 0.02, 0.008), Transform3D.IDENTITY, 0.3, 1.0, 6)
		&"kar98k_scope", &"mosin_scope":
			_weapon(k, &"kar98k" if id == &"kar98k_scope" else &"mosin", length)
			_scope(k, rear, id == &"mosin_scope")
		&"g43":
			_z(k, WOOD, [
				[rear, 0.022, 0.058, -0.045, 0.75], [rear - 0.008, 0.024, 0.062, -0.045],
				[rear - 0.12, 0.022, 0.052, -0.037], [rear - 0.2, 0.02, 0.042, -0.03], [rear - 0.27, 0.017, 0.028, -0.01, 0.85],
				[rear - 0.33, 0.021, 0.032, -0.008], [rear - 0.6, 0.02, 0.026, -0.004],
				[front + 0.2, 0.017, 0.022, 0.0, 0.85], [front + 0.18, 0.013, 0.015, 0.004, 0.7],
			], 16, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.065, rear - 0.004), Vector3(0.046, 0.12, 0.01), Transform3D.IDENTITY, 0.3, 0.7, 10)
			k.rbox(METAL, Vector3(0.0, 0.024, rear - 0.4), Vector3(0.034, 0.03, 0.2), Transform3D.IDENTITY, 0.3, 0.9, 10)
			k.cylinder(METAL, Vector3(0.012, 0.03, rear - 0.34), Vector3(0.04, 0.03, rear - 0.34), 0.005, Transform3D.IDENTITY, 8)
			_barrel(k, rear - 0.5, front, 0.011, 0.018)
			# Gaszylinder über dem Lauf, Kastenmagazin, Abzugsbügel, Ringe
			k.cylinder(METAL, Vector3(0.0, 0.045, rear - 0.5), Vector3(0.0, 0.045, front + 0.12), 0.008, Transform3D.IDENTITY, 12)
			k.rbox(METAL, Vector3(0.0, -0.06, rear - 0.42), Vector3(0.03, 0.08, 0.07), Transform3D.IDENTITY, 0.25, 0.75, 10)
			_trigger(k, rear - 0.34, rear - 0.24, -0.03)
			_band(k, front + 0.2, 0.019, 0.03, 0.012)
			_band(k, rear - 0.62, 0.021, 0.034, 0.012)
			k.rbox(METAL, Vector3(0.0, 0.034, front + 0.02), Vector3(0.008, 0.016, 0.012), Transform3D.IDENTITY, 0.3, 1.0, 8)
			k.rbox(METAL, Vector3(0.0, 0.045, rear - 0.5), Vector3(0.018, 0.014, 0.03), Transform3D.IDENTITY, 0.3, 0.9, 8)
			_swivel(k, Vector3(0.0, -0.11, rear - 0.12))
			k.sweep(LEATHER, PackedVector3Array([Vector3(0.0, -0.11, rear - 0.12), Vector3(0.0, -0.13, rear - 0.45), Vector3(0.0, -0.06, front + 0.3), Vector3(0.0, -0.025, front + 0.25)]),
				0.012, 0.002, Vector3.RIGHT, Transform3D.IDENTITY, 4, 4.0)
		&"stg44":
			_z(k, WOOD, [
				[rear, 0.022, 0.052, -0.04, 0.75], [rear - 0.008, 0.024, 0.056, -0.04], [rear - 0.1, 0.021, 0.045, -0.03],
				[rear - 0.2, 0.018, 0.03, -0.012, 0.85],
			], 16, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.04, rear - 0.003), Vector3(0.046, 0.105, 0.008), Transform3D.IDENTITY, 0.3, 0.75, 10)
			# Gehäuse (Blechprägung), Verschlussdeckel, Pistolengriff
			_z(k, METAL, [
				[rear - 0.2, 0.02, 0.026, -0.005, 0.8], [rear - 0.22, 0.022, 0.03, -0.004],
				[rear - 0.52, 0.022, 0.03, -0.004], [rear - 0.54, 0.02, 0.026, -0.002, 0.8],
			], 12, 4.0)
			if k.fine:
				for side: float in [-1.0, 1.0]:
					k.rbox(METAL_DARK, Vector3(0.022 * side, -0.004, rear - 0.37), Vector3(0.003, 0.03, 0.22), Transform3D.IDENTITY, 0.3, 0.8, 8)
				k.cylinder(METAL, Vector3(-0.02, 0.012, rear - 0.44), Vector3(-0.045, 0.014, rear - 0.44), 0.005, Transform3D.IDENTITY, 8)
				k.rbox(METAL, Vector3(0.0, 0.034, rear - 0.24), Vector3(0.014, 0.012, 0.03), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(BAKELITE, Vector3(0.0, -0.075, rear - 0.25), Vector3(0.03, 0.09, 0.042), Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO), 0.4, 1.0, 10)
			_trigger(k, rear - 0.33, rear - 0.25, -0.032)
			# Gebogenes 30-Schuss-Magazin mit Sicken
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.03, rear - 0.37), Vector3(0.0, -0.08, rear - 0.38), Vector3(0.0, -0.13, rear - 0.4),
					Vector3(0.0, -0.18, rear - 0.43), Vector3(0.0, -0.22, rear - 0.47), Vector3(0.0, -0.26, rear - 0.52)]),
				0.014, 0.034, Vector3.FORWARD, Transform3D.IDENTITY, 8, 5.0, false, 0.85)
			# Handschutz, Gasrohr, Lauf, Korn
			k.rbox(WOOD, Vector3(0.0, 0.0, rear - 0.62), Vector3(0.04, 0.045, 0.14), Transform3D.IDENTITY, 0.35, 0.9, 10)
			k.cylinder(METAL, Vector3(0.0, 0.03, rear - 0.54), Vector3(0.0, 0.03, front + 0.1), 0.009, Transform3D.IDENTITY, 12)
			_barrel(k, rear - 0.54, front, 0.01, 0.0)
			k.rbox(METAL, Vector3(0.0, 0.03, front + 0.05), Vector3(0.012, 0.03, 0.02), Transform3D.IDENTITY, 0.3, 1.0, 8)
			k.sweep(LEATHER, PackedVector3Array([Vector3(0.0, -0.08, rear - 0.05), Vector3(0.0, -0.11, rear - 0.35), Vector3(0.0, -0.05, front + 0.2), Vector3(0.0, 0.0, front + 0.15)]),
				0.012, 0.002, Vector3.RIGHT, Transform3D.IDENTITY, 4, 4.0)
		&"fg42":
			# Schmaler Blechschaft, schräger Pistolengriff, seitliches Magazin links
			_z(k, METAL, [
				[rear, 0.02, 0.05, -0.03, 0.8], [rear - 0.015, 0.022, 0.054, -0.03], [rear - 0.18, 0.012, 0.022, -0.005, 0.85], [rear - 0.22, 0.02, 0.028, 0.0],
			], 12, 3.0)
			_z(k, METAL, [[rear - 0.22, 0.022, 0.03, 0.0], [rear - 0.55, 0.022, 0.03, 0.0], [rear - 0.57, 0.018, 0.024, 0.0, 0.8]], 12, 4.0)
			k.rbox(BAKELITE, Vector3(0.0, -0.08, rear - 0.33), Vector3(0.03, 0.1, 0.042), Transform3D(Basis(Vector3.RIGHT, 0.55), Vector3.ZERO), 0.4, 1.0, 10)
			_trigger(k, rear - 0.36, rear - 0.28, -0.03)
			k.rbox(METAL, Vector3(-0.1, 0.0, rear - 0.38), Vector3(0.16, 0.05, 0.026), Transform3D.IDENTITY, 0.25, 0.8, 10)
			k.rbox(WOOD, Vector3(0.0, -0.01, rear - 0.65), Vector3(0.042, 0.05, 0.16), Transform3D.IDENTITY, 0.35, 0.9, 10)
			_barrel(k, rear - 0.57, front + 0.06, 0.011, 0.005)
			k.lathe(METAL, [[0.0, 0.016, 0.8], [0.06, 0.016], [0.065, 0.012, 0.7]], Vector3(0.0, 0.005, front + 0.065), Vector3(0.0, 0.005, front), Transform3D.IDENTITY, 14)
			# Zweibein (angeklappt unter dem Lauf)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.012 * side, -0.02, front + 0.12), Vector3(0.016 * side, -0.035, rear - 0.6), 0.005, Transform3D.IDENTITY, 8)
			k.rbox(METAL, Vector3(0.0, 0.05, rear - 0.3), Vector3(0.01, 0.03, 0.02), Transform3D.IDENTITY, 0.3, 1.0, 8)
			k.rbox(METAL, Vector3(0.0, 0.04, front + 0.12), Vector3(0.01, 0.03, 0.02), Transform3D.IDENTITY, 0.3, 1.0, 8)
		&"pps43":
			# Klappschaft aus Draht, gestanztes Gehäuse, Laufmantel, gebogenes Magazin
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.012 * side, 0.0, rear - 0.22), Vector3(0.012 * side, -0.03, rear - 0.02), 0.005, Transform3D.IDENTITY, 8)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.01, rear - 0.01), Vector3(0.0, -0.06, rear), Vector3(0.0, -0.08, rear - 0.01)]),
				0.02, 0.005, Vector3.FORWARD, Transform3D.IDENTITY, 8)
			_z(k, METAL, [[rear - 0.22, 0.02, 0.028, -0.005, 0.8], [rear - 0.24, 0.022, 0.032, -0.005], [rear - 0.5, 0.022, 0.032, -0.005], [rear - 0.52, 0.02, 0.028, -0.005, 0.8]], 12, 4.0)
			var shroud := []
			var sn := 10 if k.fine else 2
			for i in sn:
				shroud.append([lerpf(rear - 0.52, front + 0.03, float(i) / float(sn - 1)), 0.019, 0.02, 0.005, 1.0 if i % 2 == 0 else 0.55])
			_z(k, METAL, shroud, 12, 3.0)
			_barrel(k, front + 0.04, front, 0.01, 0.005)
			k.rbox(WOOD_DARK, Vector3(0.0, -0.075, rear - 0.27), Vector3(0.03, 0.09, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO), 0.4, 1.0, 10)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, -0.035, rear - 0.4), Vector3(0.0, -0.08, rear - 0.41), Vector3(0.0, -0.12, rear - 0.42), Vector3(0.0, -0.2, rear - 0.47)]),
				0.012, 0.03, Vector3.FORWARD, Transform3D.IDENTITY, 8, 5.0, false, 0.85)
			_trigger(k, rear - 0.33, rear - 0.25, -0.035)
			k.rbox(METAL, Vector3(0.0, 0.03, rear - 0.3), Vector3(0.014, 0.012, 0.025), Transform3D.IDENTITY, 0.3, 0.9, 8)
		&"panzerfaust":
			# Abschussrohr (dunkelgelb), Kopf mit Leitwerkschaft (oliv), Klappvisier, Abzugshebel, Warnschrift
			var tube_c := Color(0.36, 0.33, 0.21)
			var head_c := Color(0.25, 0.27, 0.19)
			k.cylinder(tube_c, Vector3(0.0, 0.0, rear), Vector3(0.0, 0.0, front + 0.24), 0.025, Transform3D.IDENTITY, 16)
			k.lathe(head_c, [[0.0, 0.026, 0.8], [0.03, 0.05], [0.05, 0.066], [0.07, 0.072], [0.12, 0.074], [0.15, 0.068], [0.17, 0.06], [0.2, 0.044], [0.22, 0.03, 0.8], [0.24, 0.01, 0.7]],
				Vector3(0.0, 0.0, front + 0.24), Vector3(0.0, 0.0, front), Transform3D.IDENTITY, 22)
			k.rbox(tube_c, Vector3(0.0, 0.045, rear - 0.55), Vector3(0.012, 0.045, 0.012), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(tube_c, Vector3(0.0, 0.03, rear - 0.65), Vector3(0.012, 0.05, 0.05), Transform3D.IDENTITY, 0.3, 0.8, 8)
			k.rbox(Color(0.55, 0.12, 0.08), Vector3(0.0, -0.028, front + 0.4), Vector3(0.04, 0.008, 0.05), Transform3D.IDENTITY, 0.3, 1.0, 8)
			if k.fine:
				k.rbox(Color(0.6, 0.15, 0.1), Vector3(0.0, 0.026, rear - 0.2), Vector3(0.02, 0.002, 0.12), Transform3D.IDENTITY, 0.3, 1.0, 8)
				_band(k, rear - 0.05, 0.026, 0.026, 0.0, 0.01, tube_c * 0.8)
		&"ptrd41":
			# Sehr langer Lauf mit Mündungsbremse, Rohrkörper, gepolsterte Schulterstütze,
			# Holzgriff, Zweibein (angeklappt) und Tragegriff
			_barrel(k, rear - 0.6, front + 0.1, 0.014, 0.0)
			k.rbox(METAL, Vector3(0.0, 0.0, front + 0.05), Vector3(0.06, 0.035, 0.1), Transform3D.IDENTITY, 0.25, 0.85, 10)
			if k.fine:
				for side: float in [-1.0, 1.0]:
					for i in 3:
						k.ellipsoid(METAL_DARK, Vector3(0.03 * side, 0.0, front + 0.02 + 0.025 * i), Vector3(0.002, 0.008, 0.006), Transform3D.IDENTITY, 6, 3)
			k.cylinder(METAL, Vector3(0.0, 0.0, rear - 0.1), Vector3(0.0, 0.0, rear - 0.6), 0.028, Transform3D.IDENTITY, 16)
			k.rbox(METAL, Vector3(0.0, -0.035, rear - 0.02), Vector3(0.05, 0.12, 0.03), Transform3D.IDENTITY, 0.3, 0.8, 10)
			k.rbox(Color(0.3, 0.27, 0.2), Vector3(0.0, -0.035, rear + 0.01), Vector3(0.06, 0.14, 0.03), Transform3D.IDENTITY, 0.5, 0.9, 10)
			k.rbox(WOOD, Vector3(0.0, -0.06, rear - 0.2), Vector3(0.035, 0.06, 0.18), Transform3D.IDENTITY, 0.4, 1.0, 10)
			k.rbox(WOOD_DARK, Vector3(0.0, -0.08, rear - 0.32), Vector3(0.03, 0.09, 0.04), Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO), 0.4, 1.0, 10)
			_trigger(k, rear - 0.37, rear - 0.29, -0.03)
			k.cylinder(METAL, Vector3(0.0, 0.04, rear - 0.45), Vector3(0.05, 0.03, rear - 0.45), 0.01, Transform3D.IDENTITY, 8)
			var mid := lerpf(rear, front, 0.55)
			k.lathe(METAL, [[0.0, 0.022], [0.04, 0.022]], Vector3(0.0, 0.0, mid + 0.02), Vector3(0.0, 0.0, mid - 0.02), Transform3D.IDENTITY, 14)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.015 * side, -0.02, mid), Vector3(0.02 * side, -0.03, mid + 0.55), 0.007, Transform3D.IDENTITY, 8)
			k.sweep(METAL, PackedVector3Array([Vector3(0.0, 0.015, mid + 0.35), Vector3(0.0, 0.07, mid + 0.3), Vector3(0.0, 0.07, mid + 0.18), Vector3(0.0, 0.015, mid + 0.13)]),
				0.006, 0.006, Vector3.RIGHT, Transform3D.IDENTITY, 8)
			k.rbox(METAL, Vector3(-0.035, 0.03, rear - 0.5), Vector3(0.02, 0.03, 0.04), Transform3D.IDENTITY, 0.3, 1.0, 8)
			k.rbox(METAL, Vector3(0.0, 0.04, front + 0.2), Vector3(0.006, 0.03, 0.01), Transform3D.IDENTITY, 0.3, 1.0, 6)
		&"mg42":
			_z(k, BAKELITE, [
				[rear, 0.022, 0.058, -0.04, 0.75], [rear - 0.008, 0.024, 0.062, -0.04], [rear - 0.08, 0.022, 0.054, -0.034],
				[rear - 0.18, 0.017, 0.032, -0.012], [rear - 0.2, 0.02, 0.03, -0.005],
			], 16, 2.6)
			k.rbox(METAL, Vector3(0.0, -0.04, rear - 0.003), Vector3(0.046, 0.12, 0.008), Transform3D.IDENTITY, 0.3, 0.75, 10)
			# Kastenförmiges Gehäuse mit Zuführerdeckel, Spannschieber
			k.rbox(METAL, Vector3(0.0, 0.005, rear - 0.33), Vector3(0.052, 0.065, 0.27), Transform3D.IDENTITY, 0.2, 0.9, 10)
			k.rbox(METAL, Vector3(0.0, 0.045, rear - 0.32), Vector3(0.056, 0.02, 0.2), Transform3D.IDENTITY, 0.25, 0.75, 10)
			if k.fine:
				k.rbox(METAL_DARK, Vector3(0.027, 0.0, rear - 0.36), Vector3(0.003, 0.012, 0.15), Transform3D.IDENTITY, 0.3, 0.7, 8)
				k.cylinder(METAL, Vector3(0.028, 0.0, rear - 0.3), Vector3(0.05, 0.0, rear - 0.3), 0.006, Transform3D.IDENTITY, 8)
				k.rbox(METAL, Vector3(0.0, 0.065, rear - 0.24), Vector3(0.01, 0.014, 0.02), Transform3D.IDENTITY, 0.3, 0.9, 8)
			k.rbox(BAKELITE, Vector3(0.0, -0.08, rear - 0.25), Vector3(0.03, 0.1, 0.042), Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO), 0.4, 1.0, 10)
			_trigger(k, rear - 0.3, rear - 0.22, -0.028)
			# Eckiger Laufmantel mit ovalen Kühlöffnungen, großer Rückstoßverstärker
			_z(k, METAL, [[rear - 0.46, 0.027, 0.03], [front + 0.12, 0.027, 0.03]], 12, 4.0)
			if k.fine:
				for i in 8:
					var z := lerpf(rear - 0.5, front + 0.18, float(i) / 7.0)
					for side: float in [-1.0, 1.0]:
						k.ellipsoid(METAL_DARK, Vector3(0.0265 * side, 0.0, z), Vector3(0.002, 0.016, 0.026), Transform3D.IDENTITY, 8, 4)
					k.ellipsoid(METAL_DARK, Vector3(0.0, 0.0295, z), Vector3(0.012, 0.002, 0.02), Transform3D.IDENTITY, 8, 3)
			k.lathe(METAL, [[0.0, 0.03, 0.9], [0.06, 0.034], [0.1, 0.03], [0.12, 0.02, 0.7]], Vector3(0.0, 0.0, front + 0.12), Vector3(0.0, 0.0, front), Transform3D.IDENTITY, 16)
			# Tragegriff seitlich, Zweibein angeklappt, Gurtstück links
			k.sweep(METAL, PackedVector3Array([Vector3(0.03, 0.0, rear - 0.5), Vector3(0.08, 0.02, rear - 0.52), Vector3(0.08, 0.02, rear - 0.6), Vector3(0.03, 0.0, rear - 0.62)]),
				0.007, 0.007, Vector3.UP, Transform3D.IDENTITY, 8)
			for side: float in [-1.0, 1.0]:
				k.cylinder(METAL, Vector3(0.015 * side, -0.02, front + 0.16), Vector3(0.025 * side, -0.035, front + 0.5), 0.006, Transform3D.IDENTITY, 8)
			var belt := Color(0.55, 0.45, 0.2)
			k.sweep(belt, PackedVector3Array([Vector3(-0.03, 0.0, rear - 0.3), Vector3(-0.09, -0.04, rear - 0.3), Vector3(-0.12, -0.12, rear - 0.31)]),
				0.025, 0.006, Vector3.FORWARD, Transform3D.IDENTITY, 8, 4.0)
			if k.fine:
				for i in 4:
					var t := float(i) / 3.0
					var p := Vector3(-0.04, -0.005, rear - 0.3).lerp(Vector3(-0.115, -0.11, rear - 0.31), t)
					k.cylinder(Color(0.6, 0.5, 0.22), p + Vector3(0.0, 0.0, 0.03), p + Vector3(0.0, 0.0, -0.03), 0.0055, Transform3D.IDENTITY, 8)
		_:
			_z(k, WOOD, [[rear, 0.022, 0.05, -0.03], [front + 0.1, 0.018, 0.02]], 12, 2.6)
			_barrel(k, rear - 0.3, front, 0.011, 0.018)


## Zielfernrohr über der Hülse: ZF39 (deutsch, mittig auf Montage) bzw.
## PU (sowjetisch, kürzer, leicht nach links versetzt).
static func _scope(k: MeshKit, rear: float, pu: bool) -> void:
	var x := -0.012 if pu else 0.0
	var y := 0.075 if pu else 0.08
	var z0 := rear - (0.22 if pu else 0.18)
	var z1 := rear - (0.4 if pu else 0.5)
	var r := 0.012 if pu else 0.014
	var len := z0 - z1
	k.lathe(METAL, [[0.0, r * 1.5, 0.7], [0.004, r * 1.55], [0.035, r * 1.5], [0.06, r], [len - 0.06, r], [len - 0.035, r * 1.35],
			[len - 0.004, r * 1.4], [len, r * 1.35, 0.7]],
		Vector3(x, y, z0), Vector3(x, y, z1), Transform3D.IDENTITY, 18)
	if k.fine:
		for z: float in [z0, z1]:
			k.ellipsoid(Color(0.15, 0.2, 0.22), Vector3(x, y, z), Vector3(r * 1.15, r * 1.15, 0.002), Transform3D.IDENTITY, 10, 3)
	k.cylinder(METAL, Vector3(x, y + r, (z0 + z1) * 0.5 + 0.01), Vector3(x, y + r + 0.012, (z0 + z1) * 0.5 + 0.01), 0.007, Transform3D.IDENTITY, 10)
	k.cylinder(METAL, Vector3(x + r, y, (z0 + z1) * 0.5 + 0.01), Vector3(x + r + 0.012, y, (z0 + z1) * 0.5 + 0.01), 0.007, Transform3D.IDENTITY, 10)
	for z: float in [z0 - 0.06, z1 + 0.06]:
		k.rbox(METAL, Vector3(x * 0.5, (y + 0.03) * 0.5, z), Vector3(0.016, y - 0.03, 0.016), Transform3D.IDENTITY, 0.3, 0.8, 8)
		k.tube(METAL, [[-0.008, r * 1.15, r * 1.15], [0.008, r * 1.15, r * 1.15]], Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(x, y, z)), 14)


# ---------------------------------------------------------------- Granaten

static func _m24(k: MeshKit) -> void:
	var olive := Color(0.24, 0.26, 0.2)
	# Kopf (Sprengkörper) oben, Holzstiel nach unten; Schwerpunkt etwa im unteren Kopfdrittel
	k.lathe(olive, [[0.0, 0.03, 0.7], [0.006, 0.036], [0.07, 0.036], [0.077, 0.03, 0.8], [0.08, 0.012, 0.6]],
		Vector3(0.0, -0.02, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 20)
	k.lathe(METAL, [[0.0, 0.016], [0.016, 0.016]], Vector3(0.0, -0.036, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 12)
	k.lathe(Color(0.47, 0.34, 0.2), [[0.0, 0.0125, 0.9], [0.26, 0.0125, 1.0], [0.265, 0.014, 0.9]],
		Vector3(0.0, -0.3, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 12)
	k.lathe(METAL, [[0.0, 0.015, 0.8], [0.02, 0.015], [0.026, 0.01, 0.7]], Vector3(0.0, -0.326, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 12)
	if k.fine:
		k.rbox(Color(0.7, 0.68, 0.6), Vector3(0.0, 0.035, -0.0365), Vector3(0.03, 0.012, 0.002), Transform3D.IDENTITY, 0.3, 1.0, 8)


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
	k.lathe(METAL, [[0.0, 0.011], [0.022, 0.009]], Vector3(0.0, 0.038, 0.0), Vector3(0.0, 1.0, 0.0), Transform3D.IDENTITY, 12)
	k.sweep(METAL, PackedVector3Array([Vector3(0.0, 0.058, 0.0), Vector3(0.0, 0.06, 0.02), Vector3(0.0, 0.03, 0.032), Vector3(0.0, -0.01, 0.032)]),
		0.007, 0.0025, Vector3.FORWARD, Transform3D.IDENTITY, 4, 4.0)
	var ring := PackedVector3Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		ring.append(Vector3(0.016 + cos(a) * 0.014, 0.05 + sin(a) * 0.014, -0.012))
	k.sweep(METAL, ring, 0.0022, 0.0022, Vector3.FORWARD, Transform3D.IDENTITY, 6, 2.0, true)
