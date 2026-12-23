class_name FieldHQ
extends ObjectiveZone
## Feldquartier einer Seite. Wer das Feldquartier des Gegners einnimmt,
## gewinnt die Runde ([code]konzepte/field_hq.md[/code]).
##
## Das Feldquartier fällt durch Anwesenheit, nicht durch Schaden: Es hat
## keine Trefferpunkte. Der Fortschritt der Einnahme läuft von 0 (sicher) bis
## 1 (eingenommen). Geprüft wird [constant TICK_RATE_HZ]-mal je Sekunde, wer
## im Einnahmebereich (innerhalb des Drahtverhaus, [method contains]) steht:
## - Nur Angreifer: Der Fortschritt steigt. Mit einem Soldaten dauert es
##   [member capture_time] Sekunden, jeder weitere Soldat beschleunigt um
##   [constant EXTRA_CAPTURER_SPEED] (bis [constant MAX_CAPTURERS]).
## - Angreifer und Verteidiger: umkämpft, der Fortschritt steht still.
## - Nur Verteidiger: Der Fortschritt sinkt, und zwar
##   [member defender_recovery_factor]-mal so schnell, wie er mit ebenso
##   vielen Angreifern steigen würde.
## - Niemand: Der Fortschritt sinkt langsam ([member empty_decay_factor] der
##   Geschwindigkeit eines einzelnen Angreifers). Eine Flagge bleibt in dem
##   Fall stehen; das Feldquartier soll sich aber nicht in mehreren kurzen
##   Vorstößen Stück für Stück füllen lassen.
## Panzer zählen nicht als Anwesende, Infanterie muss hinein.
##
## Anders als eine Flagge wechselt das Feldquartier nie den Besitzer. Es gibt
## nur "gehört [member faction], Fortschritt x" und "eingenommen". Danach
## ändert sich nichts mehr.
##
## Entwurfsmuster: [b]Observer[/b]. Spielregeln ([ConquestRules]), HUD, KI und
## Ton hören auf die Signale hier und auf [signal GameEvents.hq_attacked],
## [signal GameEvents.hq_alert] und [signal GameEvents.hq_captured].
## Die Optik kommt von "Graphics-Modelling" ([constant VISUAL_SCENE]); fehlt
## die Szene, steht ein [FieldHQPlaceholder].

## Der Fortschritt der Einnahme hat sich geändert (0 sicher … 1 eingenommen).
signal progress_changed(progress: float)
## Das Feldquartier ist umkämpft oder nicht mehr.
signal contested_changed(contested: bool)
## Das Feldquartier ist eingenommen; [param by_faction] hat damit gewonnen.
signal captured(by_faction: Faction.Id)

## Gruppe, in der alle Feldquartiere stehen.
const GROUP: StringName = &"field_hqs"
## Prüfungen je Sekunde.
const TICK_RATE_HZ: float = 4.0
## Höchstens so viele Soldaten beschleunigen Einnahme und Rückgewinn.
const MAX_CAPTURERS: int = 4
## Zusätzliche Geschwindigkeit je weiterem Soldaten (Anteil).
const EXTRA_CAPTURER_SPEED: float = 0.25
## Fortschritt, bei dem erneut und dringlicher gewarnt wird
## ([signal GameEvents.hq_alert]).
const ALERT_THRESHOLDS: Array[float] = [0.5, 0.75]
## Optik von "Graphics-Modelling": set_faction(int),
## set_progress(float, int), set_contested(bool).
const VISUAL_SCENE: String = "res://scenes/objectives/field_hq.tscn"

## Partei, der das Feldquartier gehört (die Verteidiger).
@export var faction: Faction.Id = Faction.Id.GERMAN
## Sekunden von 0 bis eingenommen mit einem einzelnen Angreifer.
@export var capture_time: float = 90.0
## So viel schneller, als der Fortschritt steigt, drehen ihn Verteidiger
## allein zurück.
@export var defender_recovery_factor: float = 2.0
## Anteil der Einnahmegeschwindigkeit, mit dem der Fortschritt sinkt, wenn
## niemand im Bereich steht.
@export var empty_decay_factor: float = 0.5

## Fortschritt der Einnahme (0 sicher … 1 eingenommen).
var _progress: float = 0.0
## Umkämpft?
var _contested: bool = false
## Eingenommen? (Danach ändert sich nichts mehr.)
var _captured: bool = false
## Höchste Warnstufe seit dem letzten sicheren Zustand: 0 ruhig, 1 angegriffen,
## danach je eine Stufe pro überschrittenem Wert aus [constant ALERT_THRESHOLDS].
var _alert_level: int = 0
## Zeit bis zur nächsten Prüfung (s).
var _tick_left: float = 0.0
## Optik (Szene von "Graphics-Modelling" oder Platzhalter).
var _visual: Node3D


## Setzt die Vorgaben des Feldquartiers: Radius (nur für die Annäherung der KI,
## gezählt wird nach [method contains]) und Anzeigename.
func _init() -> void:
	radius = 20.0
	display_name = "Feldquartier"


## Baut die Optik und meldet das Feldquartier in der Gruppe [constant GROUP] an.
func _ready() -> void:
	add_to_group(GROUP)
	_visual = _build_visual()
	add_child(_visual)
	if _visual.has_method(&"set_faction"):
		_visual.call(&"set_faction", faction)
	_update_visual()


## Prüft regelmäßig die Anwesenheit und verschiebt den Fortschritt.
func _physics_process(delta: float) -> void:
	if _captured:
		return
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	var step := 1.0 / TICK_RATE_HZ - _tick_left
	_tick_left = 1.0 / TICK_RATE_HZ
	_count_present()
	advance(step)


## Verschiebt den Fortschritt um [param seconds] Sekunden nach der zuletzt
## gezählten Anwesenheit (siehe Klassenbeschreibung).
func advance(seconds: float) -> void:
	if _captured:
		return
	var defenders := get_present(faction)
	var attackers := get_present(get_attacker_faction())
	_set_contested(defenders > 0 and attackers > 0)
	if _contested:
		return
	var rate := 0.0
	if attackers > 0:
		rate = _speed_of(attackers)
	elif defenders > 0:
		rate = -_speed_of(defenders) * defender_recovery_factor
	else:
		rate = -_speed_of(1) * empty_decay_factor
	_set_progress(_progress + rate * seconds)


## Der Einnahmebereich ist das Rechteck der Befestigung bis an den Drahtverhau
## ([constant FieldHQLayout.ZONE]): Wer nur vor dem Draht steht, nimmt nichts ein,
## und die ganze Besatzung zählt als Verteidiger.
func contains(point: Vector3) -> bool:
	var local := to_local(point)
	return absf(local.x) <= FieldHQLayout.ZONE.x and absf(local.z) <= FieldHQLayout.ZONE.y \
		and absf(local.y) <= CaptureCounter.MAX_HEIGHT_DIFFERENCE


## Setzt die Anwesenden von Hand: [param defenders] Soldaten der eigenen
## Partei und [param attackers] der Gegenseite (für Tests).
func set_present(defenders: int, attackers: int) -> void:
	if faction == Faction.Id.GERMAN:
		_counter.set_present(defenders, attackers)
	else:
		_counter.set_present(attackers, defenders)


## Liefert den Fortschritt der Einnahme (0 sicher … 1 eingenommen).
func get_progress() -> float:
	return _progress


## Liefert [code]true[/code], wenn Angreifer und Verteidiger im Bereich sind.
func is_contested() -> bool:
	return _contested


## Liefert [code]true[/code], wenn das Feldquartier eingenommen ist.
func is_captured() -> bool:
	return _captured


## Liefert [code]true[/code], solange das Feldquartier bedrängt wird: Der
## Fortschritt liegt über 0 oder es stehen Angreifer im Bereich.
func is_under_attack() -> bool:
	return not _captured and (_progress > 0.0 or get_present(get_attacker_faction()) > 0)


## Liefert die Partei, die dieses Feldquartier einnehmen will.
func get_attacker_faction() -> Faction.Id:
	return Faction.opponent_of(faction)


## Für die eigene Partei ist das Feldquartier sicher, solange es nicht
## bedrängt wird. Für den Angreifer ist es nie sicher: Er bleibt im Bereich,
## bis es fällt.
func is_secure_for(asking_faction: Faction.Id) -> bool:
	return asking_faction == faction and not _captured and not is_under_attack()


## Liefert die Einnahmegeschwindigkeit (Fortschritt je Sekunde) mit
## [param count] Soldaten.
func _speed_of(count: int) -> float:
	return (1.0 + EXTRA_CAPTURER_SPEED * (mini(count, MAX_CAPTURERS) - 1)) / capture_time


## Setzt den Fortschritt (begrenzt auf 0 … 1), meldet Änderungen und Warnungen
## und schließt bei 1 die Einnahme ab.
func _set_progress(value: float) -> void:
	var next := clampf(value, 0.0, 1.0)
	if is_equal_approx(next, _progress):
		return
	_progress = next
	progress_changed.emit(_progress)
	_update_alerts()
	_update_visual()
	if _progress >= 1.0:
		_captured = true
		_set_contested(false)
		captured.emit(get_attacker_faction())
		GameEvents.hq_captured.emit(faction)


## Meldet den Beginn eines Angriffs und jede neu erreichte Warnstufe. Erst
## wenn der Fortschritt wieder ganz auf 0 steht, beginnt die Zählung neu.
func _update_alerts() -> void:
	if _progress <= 0.0:
		_alert_level = 0
		return
	if _alert_level == 0:
		_alert_level = 1
		GameEvents.hq_attacked.emit(faction)
	for i in ALERT_THRESHOLDS.size():
		if _progress >= ALERT_THRESHOLDS[i] and _alert_level < i + 2:
			_alert_level = i + 2
			GameEvents.hq_alert.emit(faction, ALERT_THRESHOLDS[i])


## Setzt den Zustand "umkämpft" und meldet Wechsel.
func _set_contested(value: bool) -> void:
	if value == _contested:
		return
	_contested = value
	contested_changed.emit(value)
	if _visual and _visual.has_method(&"set_contested"):
		_visual.call(&"set_contested", value)


## Liefert die Optik: Szene von "Graphics-Modelling" oder den Platzhalter.
func _build_visual() -> Node3D:
	if ResourceLoader.exists(VISUAL_SCENE):
		var scene := load(VISUAL_SCENE) as PackedScene
		if scene:
			return scene.instantiate() as Node3D
	return FieldHQPlaceholder.new()


## Bringt die Optik auf den Stand des Fortschritts.
func _update_visual() -> void:
	if _visual and _visual.has_method(&"set_progress"):
		_visual.call(&"set_progress", _progress, get_attacker_faction())
