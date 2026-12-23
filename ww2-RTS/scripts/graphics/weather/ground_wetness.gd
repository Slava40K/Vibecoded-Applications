class_name GroundWetness
extends WeatherEffect
## Nässe von Boden und Oberflächen (Graphics-Modelling).
##
## Bei Regen wird der Boden über [member soak_seconds] nass: dunkler, satter,
## in den Fahrspuren stehen mehr Pfützen. Hört der Regen auf, trocknet er über
## [member dry_seconds] wieder ab. Die Nässe ist ein globaler Shader-Parameter
## ([constant GLOBAL]), den [code]assets/shaders/wetness.gdshaderinc[/code]
## für Gelände, Bausteine und Soldaten auswertet; diese Klasse braucht deshalb
## kein Material.

## Globaler Shader-Parameter: Nässe von 0 (trocken) bis 1 (durchnässt).
const GLOBAL: StringName = &"ground_wetness"

## Regenstärke, ab der der Boden ganz nass wird. Leichter Regen (0,35, mit
## Streuung mindestens 0,26) reicht dafür aus; noch schwächerer Regen lässt
## ihn nur anfeuchten.
@export_range(0.05, 1.0) var soaking_rain: float = 0.25
## Sekunden, bis trockener Boden im Regen ganz nass ist.
@export_range(1.0, 1200.0) var soak_seconds: float = 75.0
## Sekunden, bis nasser Boden ohne Regen wieder trocken ist.
@export_range(1.0, 3600.0) var dry_seconds: float = 420.0

## Aktuelle Nässe von 0 bis 1.
var _wetness: float = 0.0
## Nässe, auf die der Boden beim aktuellen Wetter zuläuft.
var _target: float = 0.0


## Gibt die Nässe beim Start an die Shader weiter.
func _ready() -> void:
	_publish()


## Lässt den Boden nass werden oder trocknen.
func _process(delta: float) -> void:
	advance(delta)


## Stellt die Shader wieder auf trocken, wenn das Wetter die Szene verlässt.
func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL, 0.0)


## Übernimmt aus [param mood], wie nass der Boden bei diesem Wetter wird.
func apply_mood(mood: SkyMood) -> void:
	_target = clampf(mood.rain / soaking_rain, 0.0, 1.0)


## Setzt die Nässe sofort auf den Wert, auf den sie beim aktuellen Wetter
## zuläuft.
func settle() -> void:
	_wetness = _target
	_publish()


## Rechnet [param delta] Sekunden weiter. [method _process] ruft das je Bild
## auf.
func advance(delta: float) -> void:
	if is_equal_approx(_wetness, _target):
		return
	var seconds := soak_seconds if _target > _wetness else dry_seconds
	_wetness = move_toward(_wetness, _target, delta / seconds)
	_publish()


## Liefert die aktuelle Nässe von 0 (trocken) bis 1 (durchnässt).
func get_wetness() -> float:
	return _wetness


## Gibt die Nässe an alle Shader weiter.
func _publish() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL, _wetness)
