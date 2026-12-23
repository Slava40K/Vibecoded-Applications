class_name FieldHQVisual
extends Node3D
## Sichtbares Modell des befestigten Feldquartiers (Graphics-Modelling),
## Optik zu [FieldHQ] (Gameplay-Logic). Szene:
## [code]res://scenes/objectives/field_hq.tscn[/code].
##
## Entwurf vom 22.12.2026, vergrößert am 23.12.2026: ein langes Backsteinhaus
## mit zwei Flügeln und der Fahne der Partei auf dem First, Sandsäcke direkt an
## der Hauswand, zwei MG-Nester im Dach, darum ein Viereck aus Sandsäcken mit
## MG-Nestern und zwei erhöhten Geschützständen. Wo was steht, legt der
## [FieldHQLayout] fest (dieselbe Quelle wie für die Kollision).
##
## Aufbau (entsteht beim Betreten der Szene):
## [codeblock]
## FieldHQVisual
## ├─ House (MeshInstance3D)       langes Haus mit Dachöffnung
## ├─ Wing … (MeshInstance3D)      Flügel nach hinten
## ├─ Attic (MeshInstance3D)       Dachboden und Balkenrahmen der Öffnung
## ├─ Sandbags (MeshInstance3D)    alle Wälle in einem Mesh
## ├─ Dressing (MeshInstance3D)    Munitionskisten, Spanische Reiter am Eingang
## ├─ Platforms (MeshInstance3D)   Geschützstände mit Rampen
## ├─ Flag (Node3D)                Mast auf dem First und Tuch im Wind
## └─ ProgressBar                  Fortschritt der Einnahme (CaptureProgressBar)
## [/codeblock]
## Die Meshes hängen nicht von der Partei ab und werden einmal gebaut und von
## beiden Feldquartieren geteilt (Muster [b]Flyweight[/b]).
##
## Vertrag mit [FieldHQ] (siehe [code]konzepte/field_hq.md[/code], Abschnitt
## 8.2): [method set_faction], [method set_progress], [method set_contested].
## Reine Optik: Kollision, Deckung, Besatzung, Panzerabwehrkanonen und Stacheldraht
## stellt die Spiellogik auf ([HQFortification]).

## Skript der Fahne am Eroberungspunkt (für die Farben und Abzeichen).
const FlagStyles := preload("res://scripts/graphics/flag_visual.gd")
const CLOTH_SHADER: Shader = preload("res://assets/shaders/flag_cloth.gdshader")
## Größe des Fahnentuchs in Metern.
const CLOTH_SIZE: Vector2 = Vector2(3.0, 1.9)
## So tief (m unter der Mastspitze) hängt das Tuch, wenn das Feldquartier
## fast eingenommen ist.
const CLOTH_DROP: float = 2.6
## Höhe des Fortschrittsbalkens über dem Boden in Metern.
const BAR_HEIGHT: float = 11.5
## Farben der Parteien für den Balken: feldgrau bzw. rot.
const FACTION_COLORS: Dictionary = {
	0: Color(0.42, 0.45, 0.38),
	1: Color(0.7, 0.1, 0.08),
}

## Partei des Feldquartiers ([enum Faction.Id]).
var _faction: int = 0
## Fortschritt der Einnahme (0 … 1) und Partei, die gerade einnimmt.
var _progress: float = 0.0
var _attacker: int = 1
## Bauteile.
var _cloth: MeshInstance3D
var _cloth_material: ShaderMaterial
var _bar: CaptureProgressBar

## Gemeinsame Meshes (Bauteil -> [ArrayMesh]) und Zahl der Sandsäcke.
static var _meshes: Dictionary = {}
static var _bag_count: int = 0


## Baut Haus, Wälle, Fahne und Balken.
func _ready() -> void:
	var house := _add_mesh(&"House", _shared(&"house"))
	house.rotation.y = FieldHQLayout.HOUSE_YAW
	for wing in FieldHQLayout.WINGS:
		_add_mesh(&"Wing", _shared(&"wing")).position = Vector3(wing.x, 0.0, wing.y)
	_add_mesh(&"Attic", _shared(&"attic"))
	_add_mesh(&"Sandbags", _shared(&"sandbags"))
	_add_mesh(&"Dressing", _shared(&"dressing"))
	_add_mesh(&"Platforms", _shared(&"platforms"))
	_build_flag()
	_bar = CaptureProgressBar.new()
	_bar.name = "ProgressBar"
	_bar.position = Vector3(0.0, BAR_HEIGHT, 0.0)
	add_child(_bar)
	_apply()


## Setzt die Partei des Feldquartiers ([enum Faction.Id]): Fahne und Farben.
func set_faction(faction: int) -> void:
	_faction = faction
	_apply()


## Setzt den Fortschritt der Einnahme ([param progress] 0 … 1) und die
## Partei [param attacker], die gerade einnimmt. Mit dem Fortschritt sinkt
## die Fahne am Mast.
func set_progress(progress: float, attacker: int) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	_attacker = attacker
	_apply()


## Setzt den Zustand „umkämpft" (der Balken blinkt dann).
func set_contested(contested: bool) -> void:
	if _bar:
		_bar.set_contested(contested)


## Liefert [code]true[/code], wenn der Fortschrittsbalken gerade zu sehen ist.
func is_bar_visible() -> bool:
	return _bar != null and _bar.is_bar_visible()


## Liefert den Fortschrittsbalken.
func get_bar() -> CaptureProgressBar:
	return _bar


## Liefert die Partei, deren Fahne gerade weht.
func get_flag_faction() -> int:
	return _faction


## Liefert die Höhe der Tuchmitte über dem Boden in Metern.
func get_cloth_height() -> float:
	return _cloth.position.y if _cloth else 0.0


## Liefert die Zahl der Sandsäcke im Modell.
static func bag_count() -> int:
	_shared(&"sandbags")
	return _bag_count


## Liefert die Höhe der Mastspitze über dem Boden in Metern.
static func mast_top() -> float:
	return FieldHQLayout.ATTIC_HEIGHT + HouseMeshBuilder.RIDGE_HEIGHT + FieldHQLayout.FLAG_MAST_HEIGHT


## Überträgt Partei und Fortschritt auf Fahne und Balken.
func _apply() -> void:
	if _bar == null:
		return  # noch nicht gebaut; _ready ruft erneut auf
	var style: Dictionary = FlagStyles.STYLES.get(_faction, FlagStyles.STYLES[-1])
	_cloth_material.set_shader_parameter(&"base_color", style["base"])
	_cloth_material.set_shader_parameter(&"emblem", style["emblem"])
	_cloth_material.set_shader_parameter(&"emblem_color", style["fg"])
	_cloth_material.set_shader_parameter(&"border_color", style["rim"])
	_cloth.position.y = mast_top() - 0.1 - CLOTH_SIZE.y * 0.5 - CLOTH_DROP * _progress
	_bar.set_progress(_progress)
	_bar.set_colors(FACTION_COLORS.get(_faction, Color.WHITE), (FACTION_COLORS.get(_attacker, Color.WHITE) as Color).lightened(0.25))


## Baut den Fahnenmast auf dem First und das Tuch.
func _build_flag() -> void:
	var flag := Node3D.new()
	flag.name = "Flag"
	flag.position = Vector3(FieldHQLayout.FLAG_X, 0.0, 0.0)
	add_child(flag)
	var mast := MeshInstance3D.new()
	mast.name = "Mast"
	mast.mesh = _shared(&"mast")
	flag.add_child(mast)
	var plane := PlaneMesh.new()
	plane.size = CLOTH_SIZE
	plane.orientation = PlaneMesh.FACE_Z
	plane.subdivide_width = 16
	plane.subdivide_depth = 8
	_cloth_material = ShaderMaterial.new()
	_cloth_material.shader = CLOTH_SHADER
	plane.material = _cloth_material
	_cloth = MeshInstance3D.new()
	_cloth.name = "Cloth"
	_cloth.mesh = plane
	_cloth.position.x = 0.05 + CLOTH_SIZE.x * 0.5
	flag.add_child(_cloth)


## Hängt ein Bauteil [param node_name] mit [param mesh] an.
func _add_mesh(node_name: StringName, mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = String(node_name)
	instance.mesh = mesh
	add_child(instance)
	return instance


## Liefert das gemeinsame Mesh des Bauteils [param part] (beim ersten Zugriff gebaut).
static func _shared(part: StringName) -> ArrayMesh:
	if not _meshes.has(part):
		match part:
			&"house":
				_meshes[part] = _house_builder().build_mesh()
			&"wing":
				_meshes[part] = HouseMeshBuilder.new(HouseStyle.all()[FieldHQLayout.HOUSE_STYLE], HouseMeshBuilder.Damage.INTACT, FieldHQLayout.HOUSE_SEED + 1).build_mesh()
			&"platforms":
				_meshes[part] = _build_platforms().commit(PropMaterials.get_material)
			&"attic":
				_meshes[part] = _build_attic().commit(PropMaterials.get_material)
			&"sandbags":
				var builder := PropMeshBuilder.new()
				var layer := SandbagWallBuilder.new(builder)
				for wall in FieldHQLayout.walls():
					layer.add_wall(wall)
				_bag_count = layer.bag_count()
				_meshes[part] = builder.commit(PropMaterials.get_material)
			&"dressing":
				_meshes[part] = _build_dressing().commit(PropMaterials.get_material)
			_:
				_meshes[part] = _build_mast().commit(PropMaterials.get_material)
	return _meshes[part]


## Liefert den Bauplan des langen Hauses mit Dachöffnung.
static func _house_builder() -> HouseMeshBuilder:
	var style: HouseStyle = HouseStyle.all()[FieldHQLayout.HOUSE_STYLE]
	var house := HouseMeshBuilder.new(style, HouseMeshBuilder.Damage.INTACT, FieldHQLayout.HOUSE_SEED).with_length(FieldHQLayout.HOUSE_BAYS)
	for ridge in FieldHQLayout.ROOF_OPENINGS_RIDGE:
		house.with_roof_opening(FieldHQLayout.ROOF_OPENING_SIDE, FieldHQLayout.ROOF_OPENING_EAVE.x, FieldHQLayout.ROOF_OPENING_EAVE.y, ridge.x, ridge.y)
	return house


## Dachboden (Dielen) und Balkenrahmen um die Dachöffnung.
static func _build_attic() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var floor_size := Vector3(FieldHQLayout.HOUSE_HALF_LENGTH * 2.0 - 0.7, 0.08, FieldHQLayout.HOUSE_HALF_WIDTH * 2.0 - 0.7)
	b.box(&"wood_floor", Vector3(0.0, FieldHQLayout.ATTIC_HEIGHT - 0.04, 0.0), floor_size)
	for index in FieldHQLayout.ROOF_OPENINGS_RIDGE.size():
		var opening := FieldHQLayout.roof_opening(index)
		var front_y := FieldHQLayout.roof_height_at(opening.position.y) - 0.12
		var back_y := FieldHQLayout.roof_height_at(opening.end.y) - 0.12
		var corners: Array[Vector3] = [
			Vector3(opening.position.x, front_y, opening.position.y), Vector3(opening.end.x, front_y, opening.position.y),
			Vector3(opening.end.x, back_y, opening.end.y), Vector3(opening.position.x, back_y, opening.end.y),
		]
		for i in corners.size():
			_beam(b, &"wood_beam", corners[i], corners[(i + 1) % corners.size()], 0.14)
		# Stützen des Rahmens bis auf den Dachboden
		for corner in corners:
			_beam(b, &"wood_beam", Vector3(corner.x, FieldHQLayout.ATTIC_HEIGHT, corner.z), corner, 0.12)
	return b


## Munitionskisten an den Geschützständen und MG-Nestern, Spanische Reiter neben
## der Lücke im Drahtverhau (den Draht selbst stellt [HQFortification] auf).
static func _build_dressing() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var crate := Vector3(0.9, 0.32, 0.4)
	for gun in FieldHQLayout.AT_GUN_POSITIONS:
		# Munitionsstapel im Hof neben der Rampe
		var foot := Vector3(gun.x * 0.72, 0.0, gun.z + 7.6)
		for k in 6:
			b.box(&"shutter_green", foot + Vector3(0.95 * float(k % 2), 0.16 + 0.32 * float(k / 2), 0.05 * float(k % 3)), crate, Transform3D.IDENTITY, 0.88 + 0.04 * float(k % 4))
	for nest in FieldHQLayout.NESTS:
		var out := Vector3(nest.z, 0.0, nest.w)
		var place := Transform3D(Basis.looking_at(out, Vector3.UP), Vector3(nest.x, 0.0, nest.y))
		b.box(&"shutter_green", Vector3(-1.1, 0.13, 0.4), Vector3(0.5, 0.26, 0.3), place)
		b.box(&"shutter_green", Vector3(-0.4, 0.13, 0.7), Vector3(0.5, 0.26, 0.3), place, 0.9)
	for side: float in [-1.0, 1.0]:
		var at := Transform3D(Basis(Vector3.UP, 0.25 * side), Vector3(side * (FieldHQLayout.WIRE_GATE_HALF + 0.4), 0.0, FieldHQLayout.WIRE.y + 1.4))
		b.cylinder(&"fence_post", at * Vector3(-1.5, 0.6, 0.0), at * Vector3(1.5, 0.6, 0.0), 0.05, 0.05, 6)
		for x: float in [-1.3, 0.0, 1.3]:
			for lean: float in [-0.6, 0.6]:
				b.cylinder(&"fence_post", at * Vector3(x, 0.0, -lean), at * Vector3(x, 1.2, lean), 0.04, 0.04, 6)
		for h: float in [0.25, 0.95]:
			for z: float in [-0.4, 0.4]:
				BarbedWire.strand(b, at * Vector3(-1.5, h, z), at * Vector3(1.5, h, z), 0.05)
	return b


## Die Geschützstände: Erdfüllung, Bohlenkranz der Drehbettung und Rampe.
static func _build_platforms() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	for gun in FieldHQLayout.AT_GUN_POSITIONS:
		var foot := Vector3(gun.x, 0.0, gun.z)
		b.cylinder(&"clod", foot, gun - Vector3.UP * 0.05, FieldHQLayout.PLATFORM_RADIUS, FieldHQLayout.PLATFORM_RADIUS, 28)
		b.cylinder(&"wood_floor", gun - Vector3.UP * 0.05, gun, 3.4, 3.4, 28)
		b.box(&"wood_floor", Vector3.ZERO, FieldHQLayout.RAMP_SIZE, FieldHQLayout.ramp_frame(gun))
		for k in 7:
			b.box(&"wood_beam", Vector3(-1.8 + 0.6 * float(k), 0.09, 0.0), Vector3(0.08, 0.06, FieldHQLayout.RAMP_SIZE.z), FieldHQLayout.ramp_frame(gun))
	return b


## Fahnenmast: steht auf dem First und reicht [constant FieldHQLayout.FLAG_MAST_HEIGHT] darüber.
static func _build_mast() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var ridge := FieldHQLayout.ATTIC_HEIGHT + HouseMeshBuilder.RIDGE_HEIGHT
	b.cylinder(&"wood_dark", Vector3(0.0, ridge - 0.3, 0.0), Vector3(0.0, mast_top(), 0.0), 0.05, 0.035, 8)
	b.cylinder(&"wood_dark", Vector3(0.0, mast_top(), 0.0), Vector3(0.0, mast_top() + 0.08, 0.0), 0.06, 0.02, 8)
	return b


## Kantiger Balken von [param from] nach [param to] mit der Kantenlänge [param size].
static func _beam(b: PropMeshBuilder, key: StringName, from: Vector3, to: Vector3, size: float) -> void:
	var along := to - from
	var length := along.length()
	if length < 0.001:
		return
	var up := Vector3.UP if absf(along.normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	b.box(key, Vector3.ZERO, Vector3(size, size, length + size), Transform3D(Basis.looking_at(along / length, up), (from + to) * 0.5), 0.9)
