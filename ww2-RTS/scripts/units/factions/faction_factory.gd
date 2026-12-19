@abstract
class_name FactionFactory
extends RefCounted
## Abstrakte Fabrik für alles, was von der Kriegspartei abhängt.
##
## Entwurfsmuster: [b]Abstract Factory[/b]. Jede Partei hat eine konkrete
## Fabrik ([GermanFactory], [SovietFactory]), die zueinander passende
## Produkte liefert: Soldaten mit der richtigen Partei und der
## historisch passenden Bewaffnung je Rolle. Der Aufrufer ([SquadBuilder])
## kennt nur diese Schnittstelle.
##
## [method create_soldier] ist zugleich eine [b]Template Method[/b]: der
## Ablauf ist fest, nur [method get_faction] und [method weapon_id_for]
## unterscheiden sich je Partei.
##
## [method for_faction] liefert die passende Fabrik; jede Fabrik existiert
## nur einmal (zustandslos, daher gemeinsam nutzbar).

## Zwischenspeicher der Fabriken (Partei -> FactionFactory).
static var _instances: Dictionary = {}


## Liefert die Fabrik für [param faction].
static func for_faction(faction: Faction.Id) -> FactionFactory:
	if not _instances.has(faction):
		_instances[faction] = _create_for(faction)
	return _instances[faction]


## Erzeugt die konkrete Fabrik für [param faction].
static func _create_for(faction: Faction.Id) -> FactionFactory:
	match faction:
		Faction.Id.SOVIET:
			return SovietFactory.new()
		_:
			return GermanFactory.new()


## Liefert die Partei, für die diese Fabrik produziert.
@abstract func get_faction() -> Faction.Id


## Liefert die Waffenkennung (siehe [Weapons]) für [param role].
@abstract func weapon_id_for(role: SoldierRole.Id) -> StringName


## Liefert die geteilten Waffendaten für [param role].
func create_weapon(role: SoldierRole.Id) -> WeaponData:
	return Weapons.get_weapon(weapon_id_for(role))


## Erzeugt einen fertig konfigurierten, noch nicht eingefügten Soldaten mit
## der Rolle [param role] für den Trupp [param squad].
func create_soldier(role: SoldierRole.Id, squad: Squad) -> Soldier:
	var soldier := Soldier.new()
	soldier.configure(get_faction(), role, create_weapon(role), squad)
	return soldier
