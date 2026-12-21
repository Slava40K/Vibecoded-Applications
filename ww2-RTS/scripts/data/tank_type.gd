class_name TankType
extends RefCounted
## Unveränderliche Kenndaten eines Panzers, den eine Partei als Verstärkung
## anfordern kann (Panzer III, Panzer IV, T-34).
##
## Entwurfsmuster: [b]Flyweight[/b] wie [SquadType]. Jeder Panzertyp existiert
## genau einmal (verwaltet von [TankTypes]). Partei und Anzeigename stammen
## aus dem Bauplan des Modells ([TankBlueprint]), damit es dafür nur eine
## Quelle gibt; die Kampfwerte stehen in [TankSpec].

## Kennung, z. B. [code]&"panzer4"[/code] (gleich [member TankBlueprint.id]).
## Teil des Vertrags mit Audio ([signal GameEvents.reinforcement_requested]).
var id: StringName:
	get:
		return _id

## Typ des Modells und der Kampfwerte ([method Tank.create]).
var kind: TankBlueprint.Kind:
	get:
		return _kind

## Partei, die diesen Panzer anfordern kann (aus dem Bauplan).
var faction: Faction.Id:
	get:
		return TankBlueprint.for_kind(_kind).faction as Faction.Id

## Anzeigename, z. B. "Panzer IV Ausf. G" (aus dem Bauplan).
var display_name: String:
	get:
		return TankBlueprint.for_kind(_kind).display_name

## Kurzer Name für Knöpfe, z. B. "Panzer IV".
var short_name: String:
	get:
		return _short_name

## Kosten in Nachschubpunkten.
var cost: int:
	get:
		return _cost

## Rolle in einem Satz für Tooltip und Hilfe.
var description: String:
	get:
		return _description

var _id: StringName
var _kind: TankBlueprint.Kind
var _short_name: String
var _cost: int
var _description: String


## Erzeugt einen Panzertyp aus [param p_id] und dem Datensatz [param data]
## (Schlüssel siehe [TankTypes]).
func _init(p_id: StringName, data: Dictionary) -> void:
	_id = p_id
	_kind = data["kind"]
	_short_name = data.get("short", String(p_id))
	_cost = data["cost"]
	_description = data.get("description", "")
