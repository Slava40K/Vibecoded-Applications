class_name SquadType
extends RefCounted
## Unveränderliche Kenndaten eines Trupptyps (Schützentrupp, Sturmtrupp …).
##
## Entwurfsmuster: [b]Flyweight[/b]. Jeder Trupptyp existiert genau einmal
## (verwaltet von [SquadTypes]); alle Trupps desselben Typs teilen sich
## dieses Objekt. Was von der Partei abhängt (Bewaffnung je Soldat,
## Truppname), liefert die [FactionFactory] der Partei
## ([method FactionFactory.loadout_for], [method FactionFactory.squad_name_for]).
##
## Die Bedeutung der einzelnen Werte ist in [SquadTypes] beschrieben.

## Kennung, z. B. [code]&"rifle"[/code]. Teil des Vertrags mit Grafik
## (Icon-Dateien) und Audio ([signal GameEvents.reinforcement_requested]).
var id: StringName:
	get:
		return _id

## Allgemeiner Anzeigename, z. B. "Sturmtrupp".
var display_name: String:
	get:
		return _display_name

## Kurzer Name für Knöpfe, z. B. "Sturm".
var short_name: String:
	get:
		return _short_name

## Kosten in Nachschubpunkten.
var cost: int:
	get:
		return _cost

## Handgranaten je Soldat beim Eintreffen.
var grenades_per_soldier: int:
	get:
		return _grenades_per_soldier

## Rauchgranaten je Soldat beim Eintreffen (geworfen nur auf Befehl).
var smoke_per_soldier: int:
	get:
		return _smoke_per_soldier

## Kürzester Abstand (s) zwischen zwei Granatenwürfen des Trupps.
var grenade_interval: float:
	get:
		return _grenade_interval

## Faktor auf die eigene Entdeckungsreichweite (Fernglas, geübte Beobachter).
var spotting: float:
	get:
		return _spotting

## Faktor auf die Entfernung, auf die der Trupp entdeckt wird (Tarnung; kleiner = besser getarnt).
var concealment: float:
	get:
		return _concealment

## Faktor auf die Trefferchance (Ausbildung).
var accuracy_factor: float:
	get:
		return _accuracy_factor

## Faktor auf erlittene Niederhaltung (kleiner = standhafter).
var suppression_factor: float:
	get:
		return _suppression_factor

## Kann Feldstellungen bauen und Hindernisse räumen (Pioniere).
var can_build: bool:
	get:
		return _can_build

## Rolle in einem Satz für Tooltip und Hilfe.
var description: String:
	get:
		return _description

var _id: StringName
var _display_name: String
var _short_name: String
var _cost: int
var _grenades_per_soldier: int
var _smoke_per_soldier: int
var _grenade_interval: float
var _spotting: float
var _concealment: float
var _accuracy_factor: float
var _suppression_factor: float
var _can_build: bool
var _description: String


## Erzeugt einen Trupptyp aus [param p_id] und dem Datensatz [param data]
## (Schlüssel siehe [SquadTypes]).
func _init(p_id: StringName, data: Dictionary) -> void:
	_id = p_id
	_display_name = data["name"]
	_short_name = data.get("short", data["name"])
	_cost = data["cost"]
	_grenades_per_soldier = data.get("grenades", 1)
	_smoke_per_soldier = data.get("smoke", 0)
	_grenade_interval = data.get("grenade_interval", Squad.GRENADE_INTERVAL)
	_spotting = data.get("spotting", 1.0)
	_concealment = data.get("concealment", 1.0)
	_accuracy_factor = data.get("accuracy", 1.0)
	_suppression_factor = data.get("suppression", 1.0)
	_can_build = data.get("can_build", false)
	_description = data.get("description", "")
