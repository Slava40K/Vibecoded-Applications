class_name FieldHQPlaceholder
extends Node3D
## Platzhalter-Optik für das Feldquartier ([FieldHQ]), solange es die Szene
## [constant FieldHQ.VISUAL_SCENE] von "Graphics-Modelling" noch nicht gibt.
##
## Aus Grundformen: Stabszelt mit Dachfirst, daneben ein Funkmast, der das
## Zelt deutlich überragt, am Mast ein Tuch in der Farbe der Partei. Über dem
## Zelt schwebt der Fortschrittsbalken der Einnahme: immer zur Kamera gedreht
## und in fester Bildschirmgröße, damit er auch weit herausgezoomt lesbar
## bleibt. Er ist nur sichtbar, solange der Fortschritt über 0 liegt; die
## Füllung hat die Farbe des Angreifers, der Hintergrund die des Verteidigers.
## Umkämpft blinkt er langsam.
##
## Erfüllt denselben Vertrag wie die spätere Szene (siehe
## [code]konzepte/field_hq.md[/code], Abschnitt 8.2): [method set_faction],
## [method set_progress], [method set_contested]. Keine Kollision, keine
## Spiellogik.

## Farben der Parteien (Zelt, Tuch, Balken): feldgrau bzw. rot.
const FACTION_COLORS: Dictionary = {
	Faction.Id.GERMAN: Color(0.42, 0.45, 0.38),
	Faction.Id.SOVIET: Color(0.7, 0.1, 0.08),
}
## Zeltfarben: feldgrau bzw. olivgrün.
const TENT_COLORS: Dictionary = {
	Faction.Id.GERMAN: Color(0.36, 0.39, 0.33),
	Faction.Id.SOVIET: Color(0.3, 0.33, 0.2),
}
## Grundfläche (Breite, Länge) und Höhen des Zelts in Metern.
const TENT_SIZE: Vector2 = Vector2(5.0, 7.0)
const TENT_WALL_HEIGHT: float = 1.4
const TENT_ROOF_HEIGHT: float = 1.6
## Höhe des Funkmasts in Metern (deutlich höher als das Zelt).
const MAST_HEIGHT: float = 9.0
## Höhe des Balkens über dem Boden in Metern.
const BAR_HEIGHT: float = 11.0
## Größe des Balkens in Pixeln der Textur und Meter je Pixel bei fester
## Bildschirmgröße (ergibt etwa ein Achtel der Bildbreite).
const BAR_PIXELS: Vector2i = Vector2i(128, 14)
const BAR_PIXEL_SIZE: float = 0.0016
## Dauer eines Blinkens im umkämpften Zustand (s).
const BLINK_PERIOD: float = 1.2

## Partei des Feldquartiers.
var _faction: int = Faction.Id.GERMAN
## Fortschritt der Einnahme (0 … 1).
var _progress: float = 0.0
## Partei, die gerade einnimmt.
var _attacker: int = Faction.Id.SOVIET
## Umkämpft?
var _contested: bool = false
## Laufzeit für das Blinken (s).
var _blink_time: float = 0.0
## Zeltwände und Dach.
var _tent_walls: MeshInstance3D
var _tent_roof: MeshInstance3D
## Tuch am Funkmast.
var _cloth: MeshInstance3D
## Hintergrund und Füllung des Fortschrittsbalkens.
var _bar_back: Sprite3D
var _bar_fill: Sprite3D


## Baut Zelt, Mast, Tuch und Balken.
func _ready() -> void:
	_tent_walls = _add_mesh(_box(Vector3(TENT_SIZE.x, TENT_WALL_HEIGHT, TENT_SIZE.y)), Vector3(0, TENT_WALL_HEIGHT * 0.5, 0))
	var roof := PrismMesh.new()
	roof.size = Vector3(TENT_SIZE.x + 0.4, TENT_ROOF_HEIGHT, TENT_SIZE.y + 0.4)
	_tent_roof = _add_mesh(roof, Vector3(0, TENT_WALL_HEIGHT + TENT_ROOF_HEIGHT * 0.5, 0))
	var mast := CylinderMesh.new()
	mast.top_radius = 0.04
	mast.bottom_radius = 0.09
	mast.height = MAST_HEIGHT
	var mast_x := TENT_SIZE.x * 0.5 + 1.5
	var mast_node := _add_mesh(mast, Vector3(mast_x, MAST_HEIGHT * 0.5, 0))
	mast_node.material_override = _material(Color(0.2, 0.2, 0.2))
	_cloth = _add_mesh(_box(Vector3(1.6, 1.0, 0.03)), Vector3(mast_x + 0.85, MAST_HEIGHT - 2.2, 0))
	var texture := _bar_texture()
	_bar_back = _add_bar(texture, 0)
	_bar_fill = _add_bar(texture, 1)
	_bar_fill.region_enabled = true
	_apply()


## Lässt den Balken im umkämpften Zustand langsam blinken.
func _process(delta: float) -> void:
	if not _contested or _bar_back == null or not _bar_back.visible:
		return
	_blink_time += delta
	var alpha := 0.55 + 0.45 * cos(_blink_time * TAU / BLINK_PERIOD)
	_bar_back.modulate.a = alpha
	_bar_fill.modulate.a = alpha


## Setzt die Partei des Feldquartiers ([enum Faction.Id]).
func set_faction(faction: int) -> void:
	_faction = faction
	_apply()


## Setzt den Fortschritt der Einnahme ([param progress] 0 … 1) und die
## Partei [param attacker], die gerade einnimmt.
func set_progress(progress: float, attacker: int) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	_attacker = attacker
	_apply()


## Setzt den Zustand "umkämpft" (der Balken blinkt dann).
func set_contested(contested: bool) -> void:
	_contested = contested
	_blink_time = 0.0
	_apply()


## Liefert [code]true[/code], wenn der Fortschrittsbalken gerade zu sehen ist.
func is_bar_visible() -> bool:
	return _bar_back != null and _bar_back.visible


## Überträgt Partei, Fortschritt und Zustand auf die Bauteile.
func _apply() -> void:
	if _bar_back == null:
		return  # noch nicht gebaut; _ready ruft erneut auf
	_tent_walls.material_override = _material(TENT_COLORS.get(_faction, Color.GRAY))
	_tent_roof.material_override = _material((TENT_COLORS.get(_faction, Color.GRAY) as Color).darkened(0.15))
	_cloth.material_override = _material(FACTION_COLORS.get(_faction, Color.WHITE))
	var shown := _progress > 0.0
	_bar_back.visible = shown
	_bar_fill.visible = shown
	_bar_back.modulate = FACTION_COLORS.get(_faction, Color.WHITE)
	_bar_fill.modulate = (FACTION_COLORS.get(_attacker, Color.WHITE) as Color).lightened(0.25)
	# Die Füllung wächst von links: Ausschnitt der Textur, linksbündig versetzt.
	var width := maxf(1.0, BAR_PIXELS.x * _progress)
	_bar_fill.region_rect = Rect2(0, 0, width, BAR_PIXELS.y - 4)
	_bar_fill.offset = Vector2(-BAR_PIXELS.x * 0.5 + width * 0.5, 0)


## Hängt ein Bauteil mit [param mesh] an der Stelle [param at] an.
func _add_mesh(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)
	return node


## Hängt einen Balken-Sprite an ([param layer] 0 = Hintergrund, 1 = Füllung).
func _add_bar(texture: Texture2D, layer: int) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.fixed_size = true
	sprite.no_depth_test = true
	sprite.shaded = false
	sprite.pixel_size = BAR_PIXEL_SIZE
	sprite.render_priority = layer
	sprite.position = Vector3(0, BAR_HEIGHT, 0)
	add_child(sprite)
	return sprite


## Liefert einen Quader der Größe [param size].
static func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


## Liefert ein mattes Material in [param color].
static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material


## Liefert die weiße Textur des Balkens (die Farbe kommt über modulate).
static func _bar_texture() -> Texture2D:
	var image := Image.create_empty(BAR_PIXELS.x, BAR_PIXELS.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)
