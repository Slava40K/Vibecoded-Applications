class_name EngineSoundModel
extends RefCounted
## Rechenmodell des Motorklangs eines Panzers: aus Tempo und Drehung wird
## eine geglättete Drehzahl und daraus die Mischung der Klangschichten.
##
## Zuständig: Agent "Audio-Design". Reine Logik ohne Knoten und ohne Ton,
## damit sie sich ohne Szene prüfen lässt; [TankEngineVoice] überträgt die
## Werte auf die Abspieler.
##
## Begriffe (alle Werte 0 bis 1):
## [br]- [b]Drehzahl[/b] ([method get_rpm]): 0 = Leerlauf, 1 = Volllast. Sie folgt
##   der Last träge (Motoren drehen nicht sprunghaft hoch) und schießt beim
##   Anfahren kurz über das Tempo hinaus, wie ein Fahrer, der Gas gibt.
## [br]- [b]Last[/b]: Anteil am Höchsttempo; Drehen auf der Stelle zählt mit
##   [constant TURN_LOAD], weil die Ketten dann gegeneinander arbeiten.
## [br]- [b]Kettenlauf[/b] ([method get_track_motion]): wie schnell die Ketten
##   laufen, schneller geglättet als die Drehzahl.
## [br]Leerlauf- und Fahrschicht blenden mit gleicher Leistung ineinander
## ([method get_idle_gain], [method get_drive_gain]), damit die Lautstärke in
## der Mitte nicht einbricht.

## Anstieg der Drehzahl je Sekunde (Anteil von Leerlauf bis Volllast).
const RPM_RISE: float = 0.9
## Abfall der Drehzahl je Sekunde (Motoren laufen langsamer aus als sie hochdrehen).
const RPM_FALL: float = 0.5
## Änderung des Kettenlaufs je Sekunde.
const MOTION_RATE: float = 3.0
## Gewicht des Drehens auf der Stelle als Motorlast.
const TURN_LOAD: float = 0.6
## Gewicht des Drehens für den Kettenlauf.
const TURN_MOTION: float = 0.5
## Zusätzliche Drehzahl beim Beschleunigen.
const ACCEL_BOOST: float = 0.25
## Ab dieser Tempozunahme (Anteil je Sekunde) gilt der Panzer als beschleunigend.
const ACCEL_THRESHOLD: float = 0.05
## Drehzahl, ab der die Fahrschicht einsetzt, und Drehzahl, ab der nur noch sie spielt.
const CROSSFADE_FROM: float = 0.08
const CROSSFADE_TO: float = 0.6
## Zuschlag in Dezibel bei Volllast gegenüber dem Leerlauf.
const FULL_LOAD_DB: float = 4.0

## Geglättete Drehzahl.
var _rpm: float = 0.0
## Geglätteter Kettenlauf.
var _motion: float = 0.0
## Tempo-Anteil des letzten Schritts (für die Beschleunigung).
var _last_speed: float = 0.0


## Ein Schritt von [param delta] Sekunden. [param speed_fraction] ist das
## Tempo als Anteil am Höchsttempo, [param turn_fraction] die Drehrate als
## Anteil an der höchsten Drehrate (beide werden auf 0 bis 1 begrenzt).
func update(speed_fraction: float, turn_fraction: float, delta: float) -> void:
	if delta <= 0.0:
		return
	var speed := clampf(absf(speed_fraction), 0.0, 1.0)
	var turn := clampf(absf(turn_fraction), 0.0, 1.0)
	var accelerating := (speed - _last_speed) / delta > ACCEL_THRESHOLD
	_last_speed = speed
	var load := maxf(speed, turn * TURN_LOAD)
	var target := clampf(load + (ACCEL_BOOST if accelerating else 0.0), 0.0, 1.0)
	_rpm = move_toward(_rpm, target, (RPM_RISE if target > _rpm else RPM_FALL) * delta)
	_motion = move_toward(_motion, maxf(speed, turn * TURN_MOTION), MOTION_RATE * delta)


## Setzt Drehzahl und Kettenlauf sofort (z. B. wenn ein fahrender Panzer
## in Hörweite kommt, damit er nicht erst aus dem Leerlauf hochdreht).
func reset(speed_fraction: float) -> void:
	_last_speed = clampf(absf(speed_fraction), 0.0, 1.0)
	_rpm = _last_speed
	_motion = _last_speed


## Liefert die geglättete Drehzahl (0 Leerlauf bis 1 Volllast).
func get_rpm() -> float:
	return _rpm


## Liefert den geglätteten Kettenlauf (0 Stillstand bis 1 Höchsttempo).
func get_track_motion() -> float:
	return _motion


## Liefert den Überblendanteil der Fahrschicht (0 nur Leerlauf, 1 nur Fahrt).
func get_crossfade() -> float:
	return smoothstep(CROSSFADE_FROM, CROSSFADE_TO, _rpm)


## Liefert die lineare Lautstärke der Leerlaufschicht.
func get_idle_gain() -> float:
	return cos(get_crossfade() * PI * 0.5)


## Liefert die lineare Lautstärke der Fahrschicht.
func get_drive_gain() -> float:
	return sin(get_crossfade() * PI * 0.5)


## Liefert die lineare Lautstärke des Kettenrasselns (Wurzel: schon langsame
## Fahrt ist deutlich zu hören).
func get_tracks_gain() -> float:
	return sqrt(_motion)


## Liefert den Lautstärkezuschlag des Motors in Dezibel je nach Drehzahl.
func get_load_db() -> float:
	return FULL_LOAD_DB * _rpm
