@tool
class_name TrenchProps
extends Node3D
## Ausbau der Gräben (Graphics-Modelling): Laufroste, Bretterverschalung,
## Sandsäcke, Stacheldraht, Spanische Reiter und Unterstand-Eingänge.
## Reine Optik ohne Kollision, als MultiMesh je Typ und Kartenkachel
## ([constant CHUNK_SIZE]). Die Positionen erzeugt tools/map_builder/trenches.py;
## [member instances] enthält je Typ 12 Zahlen pro Exemplar
## (MultiMesh-Pufferformat: Zeilen der Basis plus Ursprung). Die Knoten werden
## beim Start gebaut und nicht gespeichert.
##
## Warum Kacheln: Godot blendet ein MultiMesh nur als Ganzes aus. Ein MultiMesh
## je Typ über die ganze Karte lag immer im Bild und in allen Schattenstufen,
## also wurden in jedem Bild alle Exemplare aller Gräben gezeichnet (auf der
## Testkarte rund 11 von 14 Millionen Dreiecken je Bild), auch wenn kein
## Graben zu sehen war. Mit Kacheln zeichnet Godot nur die Gräben in Sicht.

const GRIME_SHADER: Shader = preload("res://assets/shaders/grime.gdshader")
const WOOD := Color(0.44, 0.33, 0.21)
const WOOD_DARK := Color(0.3, 0.22, 0.14)
const BAG := Color(0.52, 0.45, 0.32)
const BAG_DARK := Color(0.42, 0.36, 0.25)
const WIRE := Color(0.2, 0.18, 0.16)
const VOID := Color(0.02, 0.02, 0.02)

## Kantenlänge (m) der Kacheln, in die die Exemplare eines Typs aufgeteilt werden.
const CHUNK_SIZE: float = 50.0
## Zahlen je Exemplar in [member instances] und die Stellen von x und z des Ursprungs.
const FLOATS_PER_INSTANCE: int = 12
const ORIGIN_X: int = 3
const ORIGIN_Z: int = 11

@export var instances: Dictionary = {}

static var _materials: Dictionary = {}
var _built: Array[Node] = []


func _ready() -> void:
	for n in _built:
		n.queue_free()
	_built.clear()
	for key: String in instances:
		var buf: PackedFloat32Array = instances[key]
		if buf.size() < FLOATS_PER_INSTANCE:
			continue
		var mesh := _mesh(key)
		if mesh == null:
			continue
		var chunks := split_by_chunk(buf)
		for cell: Vector2i in chunks:
			var chunk: PackedFloat32Array = chunks[cell]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = chunk.size() / FLOATS_PER_INSTANCE
			mm.buffer = chunk
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Props_%s_%d_%d" % [key, cell.x, cell.y]
			mmi.multimesh = mm
			if key == "wire":
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)  # ohne owner: wird nicht gespeichert
			_built.append(mmi)


## Teilt den Puffer [param buffer] (12 Zahlen je Exemplar) nach der Kachel
## auf, in der der Ursprung jedes Exemplars liegt: Kachel (x, z) -> Puffer.
## Jedes Exemplar landet unverändert in genau einer Kachel.
static func split_by_chunk(buffer: PackedFloat32Array) -> Dictionary[Vector2i, PackedFloat32Array]:
	var chunks: Dictionary[Vector2i, PackedFloat32Array] = {}
	var count := buffer.size() / FLOATS_PER_INSTANCE
	for i in count:
		var at := i * FLOATS_PER_INSTANCE
		var cell := Vector2i(floori(buffer[at + ORIGIN_X] / CHUNK_SIZE), floori(buffer[at + ORIGIN_Z] / CHUNK_SIZE))
		var chunk: PackedFloat32Array = chunks.get(cell, PackedFloat32Array())
		chunk.append_array(buffer.slice(at, at + FLOATS_PER_INSTANCE))
		chunks[cell] = chunk
	return chunks


static func material_for(c: Color) -> ShaderMaterial:
	var key := c.to_html()
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = GRIME_SHADER
		m.set_shader_parameter(&"albedo", Color(c.r, c.g, c.b))
		m.set_shader_parameter(&"saturation", 0.75)
		m.set_shader_parameter(&"brightness", 0.95)
		m.set_shader_parameter(&"dirt_height", 0.0)
		m.set_shader_parameter(&"grime_amount", 0.45)
		m.set_shader_parameter(&"grime_scale", 2.0)
		m.set_shader_parameter(&"streak_strength", 0.25)
		m.set_shader_parameter(&"texel_density", 10.0)
		m.set_shader_parameter(&"vertex_tone", 0.4)
		_materials[key] = m
	return _materials[key]


func _mesh(key: String) -> ArrayMesh:
	var k := MeshKit.new()
	var I := Transform3D.IDENTITY
	match key:
		"duckboard":
			# Laufrost 2 m lang (X), 0,6 m breit: zwei Längsbalken, Querlatten
			for z: float in [-0.22, 0.22]:
				k.rbox(WOOD_DARK, Vector3(0.0, 0.05, z), Vector3(2.0, 0.08, 0.08), I, 0.2, 0.8, 6)
			for i in 9:
				k.rbox(WOOD, Vector3(-0.9 + i * 0.225, 0.11, 0.0), Vector3(0.13, 0.03, 0.62), I, 0.2, 0.75 + 0.25 * float(i % 2), 6)
		"revetment":
			# Bretterwand 2 m lang, 1 m hoch (wird auf Grabentiefe skaliert), Vorderseite +Z, Pfosten an den Enden
			for i in 6:
				k.rbox(WOOD, Vector3(0.0, 0.08 + i * 0.165, 0.0), Vector3(2.0, 0.15, 0.04), I, 0.2, 0.7 + 0.3 * float((i * 7) % 3) / 2.0, 6)
			for x: float in [-0.95, 0.95]:
				k.cylinder(WOOD_DARK, Vector3(x, -0.1, 0.05), Vector3(x, 1.15, 0.05), 0.05, I, 6)
		"sandbags":
			# 1 m Reihe, zwei Lagen versetzt
			for i in 2:
				k.ellipsoid(BAG, Vector3(-0.25 + i * 0.5, 0.08, 0.0), Vector3(0.25, 0.09, 0.17), I, 8, 4, 1.0, 0.6)
			k.ellipsoid(BAG_DARK, Vector3(0.0, 0.24, 0.0), Vector3(0.25, 0.085, 0.16), I, 8, 4, 1.0, 0.6)
			k.ellipsoid(BAG, Vector3(0.48, 0.24, 0.02), Vector3(0.2, 0.08, 0.15), I, 8, 4, 1.0, 0.6)
		"picket":
			# Pfahl mit Querholz
			k.cylinder(WOOD_DARK, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 1.35, 0.0), 0.04, I, 6, 0.03)
			k.cylinder(WOOD_DARK, Vector3(-0.15, 1.1, 0.0), Vector3(0.15, 1.15, 0.0), 0.02, I, 5)
		"wire":
			# Drahtfeld 1 m lang entlang X (wird auf den Pfahlabstand skaliert): mehrere Drähte, durchhängend, gekreuzt
			for h: float in [0.3, 0.65, 1.0, 1.25]:
				var pts := PackedVector3Array()
				for i in 6:
					var t := float(i) / 5.0
					pts.append(Vector3(t, h - 0.08 * sin(t * PI), 0.03 * sin(t * PI * 3.0 + h * 9.0)))
				k.sweep(WIRE, pts, 0.007, 0.007, Vector3.UP, I, 4)
			for d: float in [-1.0, 1.0]:
				var pts2 := PackedVector3Array()
				for i in 6:
					var t := float(i) / 5.0
					pts2.append(Vector3(t, 0.65 + d * (0.55 - t * 1.1) * 0.9, 0.05 * sin(t * 7.0)))
				k.sweep(WIRE, pts2, 0.007, 0.007, Vector3.UP, I, 4)
		"knife_rest":
			# Spanischer Reiter: Längsbalken mit X-Böcken, mit Draht bespannt
			k.cylinder(WOOD, Vector3(-1.5, 0.6, 0.0), Vector3(1.5, 0.6, 0.0), 0.05, I, 6)
			for x: float in [-1.3, 0.0, 1.3]:
				k.cylinder(WOOD_DARK, Vector3(x, 0.0, -0.6), Vector3(x, 1.2, 0.6), 0.04, I, 6)
				k.cylinder(WOOD_DARK, Vector3(x, 0.0, 0.6), Vector3(x, 1.2, -0.6), 0.04, I, 6)
			for h: float in [0.25, 0.6, 0.95]:
				for zz: float in [-0.4, 0.4]:
					k.cylinder(WIRE, Vector3(-1.5, h, zz), Vector3(1.5, h + 0.05, zz * 0.8), 0.008, I, 4)
		"dugout":
			# Eingang eines Unterstands in der Grabenwand: Rahmen aus Balken, dunkle Öffnung (öffnet nach +Z)
			k.rbox(VOID, Vector3(0.0, 0.65, -0.15), Vector3(0.9, 1.3, 0.3), I, 0.1, 1.0, 6)
			for x: float in [-0.52, 0.52]:
				k.rbox(WOOD_DARK, Vector3(x, 0.7, 0.0), Vector3(0.14, 1.4, 0.14), I, 0.2, 0.9, 6)
			k.rbox(WOOD, Vector3(0.0, 1.43, 0.0), Vector3(1.4, 0.16, 0.18), I, 0.2, 1.0, 6)
			k.rbox(WOOD, Vector3(0.0, 1.43, -0.25), Vector3(1.4, 0.16, 0.18), I, 0.2, 0.8, 6)
			for i in 3:
				k.ellipsoid(BAG, Vector3(-0.5 + i * 0.5, 1.6, -0.05), Vector3(0.25, 0.09, 0.16), I, 8, 4, 1.0, 0.6)
		_:
			return null
	return k.commit(material_for)
