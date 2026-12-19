class_name WeaponData
extends RefCounted
## Unveränderliche Kenndaten eines Waffentyps.
##
## Entwurfsmuster: [b]Flyweight[/b]. Jeder Waffentyp existiert genau einmal
## (verwaltet von [Weapons]); alle Soldaten mit derselben Waffe teilen sich
## dieses Objekt (intrinsischer Zustand). Was pro Soldat verschieden ist
## (Patronen im Magazin, Nachladen, Feuerstoß), hält der [WeaponHandler]
## des Soldaten (extrinsischer Zustand).
##
## Die Bedeutung der einzelnen Werte ist in [Weapons] beschrieben.

## Kennung, z. B. [code]&"kar98k"[/code]. Teil des Vertrags mit dem Soldatenmodell.
var id: StringName:
	get:
		return _id

## Anzeigename, z. B. "Karabiner 98k".
var display_name: String:
	get:
		return _display_name

## Waffengattung: [code]&"rifle"[/code], [code]&"smg"[/code] oder [code]&"mg"[/code].
var kind: StringName:
	get:
		return _kind

## Länge der Waffe in Metern (historisch); das Modell richtet sich danach.
var length: float:
	get:
		return _length

## Wirksame Reichweite in Metern: bis hierhin trifft der Schütze noch gezielt
## (Trefferchance fällt sanft auf die Hälfte).
var effective_range: float:
	get:
		return _effective_range

## Größte Reichweite in Metern: weiter wird nicht geschossen; kurz davor ist
## die Trefferchance sehr gering.
var max_range: float:
	get:
		return _max_range

## Zeit zwischen zwei Schüssen in Sekunden.
var fire_interval: float:
	get:
		return _fire_interval

## Patronen pro Magazin, Ladestreifen bzw. Gurt.
var magazine_size: int:
	get:
		return _magazine_size

## Nachladezeit in Sekunden.
var reload_time: float:
	get:
		return _reload_time

## Grundtrefferchance je Schuss auf kürzeste Distanz (0–1).
var accuracy: float:
	get:
		return _accuracy

## Kleinste Zahl Schüsse je Feuerstoß.
var burst_min: int:
	get:
		return _burst_min

## Größte Zahl Schüsse je Feuerstoß.
var burst_max: int:
	get:
		return _burst_max

## Pause nach einem Feuerstoß in Sekunden.
var burst_pause: float:
	get:
		return _burst_pause

## Niederhaltewirkung eines knappen Fehlschusses (0–1).
var suppression_power: float:
	get:
		return _suppression_power

## Jede wievielte Kugel als Leuchtspur gezeigt wird.
var tracer_every: int:
	get:
		return _tracer_every

## [code]true[/code] bei Waffen mit Feuerstößen (MP, MG).
var is_automatic: bool:
	get:
		return _burst_max > 1

var _id: StringName
var _display_name: String
var _kind: StringName
var _length: float
var _effective_range: float
var _max_range: float
var _fire_interval: float
var _magazine_size: int
var _reload_time: float
var _accuracy: float
var _burst_min: int
var _burst_max: int
var _burst_pause: float
var _suppression_power: float
var _tracer_every: int


## Erzeugt einen Waffentyp aus [param p_id] und dem Datensatz [param data]
## (Schlüssel siehe [Weapons]).
func _init(p_id: StringName, data: Dictionary) -> void:
	_id = p_id
	_display_name = data["name"]
	_kind = data["kind"]
	_length = data["length"]
	_effective_range = data["effective_range"]
	_max_range = data["max_range"]
	_fire_interval = data["fire_interval"]
	_magazine_size = data["magazine"]
	_reload_time = data["reload_time"]
	_accuracy = data["accuracy"]
	_burst_min = data["burst_min"]
	_burst_max = data["burst_max"]
	_burst_pause = data["burst_pause"]
	_suppression_power = data["suppression"]
	_tracer_every = data["tracer_every"]
