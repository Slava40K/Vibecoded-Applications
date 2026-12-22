class_name CaptureProgressBar
extends Node3D
## Fortschrittsbalken einer Einnahme über einem Ziel in der Spielwelt
## (Graphics-Modelling).
##
## Der Balken ist immer zur Kamera gedreht und hat eine feste
## Bildschirmgröße, damit er auch weit herausgezoomt lesbar bleibt. Er ist
## nur sichtbar, solange der Fortschritt über 0 liegt. Der Hintergrund hat
## die Farbe des Verteidigers, die Füllung die des Angreifers; umkämpft
## blinkt er langsam. Genutzt vom Feldquartier ([FieldHQVisual] und
## [FieldHQPlaceholder]).

## Größe des Balkens in Pixeln der Textur und Meter je Pixel bei fester
## Bildschirmgröße (ergibt etwa ein Achtel der Bildbreite).
const PIXELS: Vector2i = Vector2i(128, 14)
const PIXEL_SIZE: float = 0.0016
## Rand des Hintergrunds um die Füllung in Pixeln (oben und unten zusammen).
const BORDER: int = 4
## Dauer eines Blinkens im umkämpften Zustand (s).
const BLINK_PERIOD: float = 1.2

## Fortschritt (0 … 1).
var _progress: float = 0.0
## Umkämpft?
var _contested: bool = false
## Laufzeit für das Blinken (s).
var _blink_time: float = 0.0
## Hintergrund und Füllung.
var _back: Sprite3D
var _fill: Sprite3D

## Gemeinsame weiße Textur (die Farbe kommt über modulate).
static var _texture: Texture2D


## Baut die beiden Flächen.
func _ready() -> void:
	_back = _add_sprite(0)
	_fill = _add_sprite(1)
	_fill.region_enabled = true
	_apply()


## Lässt den Balken im umkämpften Zustand langsam blinken.
func _process(delta: float) -> void:
	if not _contested or _back == null or not _back.visible:
		return
	_blink_time += delta
	var alpha := 0.55 + 0.45 * cos(_blink_time * TAU / BLINK_PERIOD)
	_back.modulate.a = alpha
	_fill.modulate.a = alpha


## Setzt die Farben von Hintergrund ([param defender]) und Füllung
## ([param attacker]).
func set_colors(defender: Color, attacker: Color) -> void:
	if _back == null:
		return
	var alpha := _back.modulate.a
	_back.modulate = Color(defender, alpha)
	_fill.modulate = Color(attacker, alpha)


## Setzt den Fortschritt ([param progress] 0 … 1).
func set_progress(progress: float) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	_apply()


## Liefert den gezeigten Fortschritt (0 … 1).
func get_progress() -> float:
	return _progress


## Setzt den Zustand „umkämpft" (der Balken blinkt dann).
func set_contested(contested: bool) -> void:
	_contested = contested
	_blink_time = 0.0
	if _back and not contested:
		_back.modulate.a = 1.0
		_fill.modulate.a = 1.0


## Liefert [code]true[/code], wenn der Balken gerade zu sehen ist.
func is_bar_visible() -> bool:
	return _back != null and _back.visible


## Liefert die Breite der Füllung in Pixeln der Textur.
func get_fill_width() -> float:
	return _fill.region_rect.size.x if _fill else 0.0


## Überträgt den Fortschritt auf die Flächen.
func _apply() -> void:
	if _back == null:
		return  # noch nicht gebaut; _ready ruft erneut auf
	var shown := _progress > 0.0
	_back.visible = shown
	_fill.visible = shown
	# Die Füllung wächst von links: Ausschnitt der Textur, linksbündig versetzt.
	var width := maxf(1.0, PIXELS.x * _progress)
	_fill.region_rect = Rect2(0, 0, width, PIXELS.y - BORDER)
	_fill.offset = Vector2(-PIXELS.x * 0.5 + width * 0.5, 0)


## Hängt eine Fläche an ([param layer] 0 = Hintergrund, 1 = Füllung).
func _add_sprite(layer: int) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.name = "Fill" if layer == 1 else "Back"
	sprite.texture = _shared_texture()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.fixed_size = true
	sprite.no_depth_test = true
	sprite.shaded = false
	sprite.pixel_size = PIXEL_SIZE
	sprite.render_priority = layer
	add_child(sprite)
	return sprite


## Liefert die gemeinsame weiße Textur des Balkens.
static func _shared_texture() -> Texture2D:
	if _texture == null:
		var image := Image.create_empty(PIXELS.x, PIXELS.y, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_texture = ImageTexture.create_from_image(image)
	return _texture
