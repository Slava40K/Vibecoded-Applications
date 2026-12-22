class_name SquadBuilder
extends RefCounted
## Baut einen [Squad] Schritt für Schritt auf.
##
## Entwurfsmuster: [b]Builder[/b]. Der Aufrufer (Director, hier [GameSetup])
## setzt nur die Teile, die er braucht, über verkettbare Methoden; alle
## anderen haben sinnvolle Standardwerte. [method build] erzeugt dann Trupp
## und Soldaten in der richtigen Reihenfolge. Die Soldaten selbst liefert
## die [FactionFactory] der Partei (Muster [b]Abstract Factory[/b]).
##
## Mit [method of_type] entsteht ein Trupp eines Trupptyps ([SquadTypes]):
## Stärke, Bewaffnung je Soldat und Granaten kommen dann aus dem Typ und der
## Fabrik der Partei; [method with_size] wird dabei nicht beachtet.
##
## Beispiel:
## [codeblock]
## var squad := SquadBuilder.new() \
##     .named("1. Trupp").of_faction(Faction.Id.GERMAN).player_controlled(true) \
##     .facing(Vector3.FORWARD).of_type(SquadTypes.get_type(&"rifle")) \
##     .at(Vector3(0, 0, 100)).build(units_root)
## [/codeblock]

## Kleinste erlaubte Truppstärke.
const MIN_SIZE: int = 8
## Größte erlaubte Truppstärke.
const MAX_SIZE: int = 12
## So weit über und unter dem Formationsplatz (m) wird zuerst der Boden
## gesucht, auf den der Soldat gestellt wird: klein genug, dass ein Soldat in
## einem Haus nicht auf dem Dach landet, genug für Hänge in der Formation.
const GROUND_SEARCH: float = 1.5
## Liegt der Platz tiefer im Gelände (Truppmitte im Graben oder Krater, Platz
## auf dem Rand), wird von so weit oben (m) noch einmal gesucht.
const GROUND_SEARCH_FAR: float = 8.0

var _name: String = "Trupp"
var _faction: Faction.Id = Faction.Id.GERMAN
var _player_controlled: bool = false
var _enemy_direction: Vector3 = Vector3.FORWARD
var _size: int = 10
var _position: Vector3 = Vector3.ZERO
var _formation: FormationStrategy = null
var _cover_selection: CoverSelectionStrategy = null
var _type: SquadType = null
var _garrison: bool = false


## Setzt den Anzeigenamen.
func named(display_name: String) -> SquadBuilder:
	_name = display_name
	return self


## Setzt die Partei.
func of_faction(faction: Faction.Id) -> SquadBuilder:
	_faction = faction
	return self


## Legt fest, ob der Spieler den Trupp steuert.
func player_controlled(value: bool) -> SquadBuilder:
	_player_controlled = value
	return self


## Setzt die Richtung zum Feind; danach richten sich Aufstellung und Blick.
func facing(enemy_direction: Vector3) -> SquadBuilder:
	_enemy_direction = enemy_direction
	return self


## Setzt die Truppstärke (wird auf [constant MIN_SIZE] bis [constant MAX_SIZE] begrenzt).
func with_size(size: int) -> SquadBuilder:
	_size = clampi(size, MIN_SIZE, MAX_SIZE)
	return self


## Setzt den Trupptyp; Stärke und Bewaffnung kommen dann aus dem Typ.
func of_type(type: SquadType) -> SquadBuilder:
	_type = type
	return self


## Macht den Trupp zur festen Besatzung ([method Squad.is_garrison]). Gesetzt
## wird das vor dem Einhängen, damit alle, die auf neue Trupps hören
## ([signal SquadRegistry.squad_registered]), es schon wissen.
func as_garrison(value: bool = true) -> SquadBuilder:
	_garrison = value
	return self


## Setzt den Mittelpunkt der Startaufstellung.
func at(position: Vector3) -> SquadBuilder:
	_position = position
	return self


## Setzt eine eigene Formationsstrategie (sonst [LineFormation]).
func with_formation(strategy: FormationStrategy) -> SquadBuilder:
	_formation = strategy
	return self


## Setzt eine eigene Strategie der Deckungsauswahl (sonst [ScoredCoverSelection]).
func with_cover_selection(strategy: CoverSelectionStrategy) -> SquadBuilder:
	_cover_selection = strategy
	return self


## Erzeugt den Trupp unter [param parent], stellt die Soldaten in Formation
## auf und liefert den fertigen Trupp.
func build(parent: Node) -> Squad:
	var squad := Squad.new()
	squad.configure(_name, _faction, _player_controlled, _enemy_direction)
	squad.set_squad_type(_type)
	squad.set_garrison(_garrison)
	if _formation:
		squad.set_formation(_formation)
	if _cover_selection:
		squad.set_cover_selection(_cover_selection)
	parent.add_child(squad)
	_spawn_soldiers(squad)
	return squad


## Erzeugt die Soldaten über die Fabrik der Partei und stellt sie auf.
func _spawn_soldiers(squad: Squad) -> void:
	var factory := FactionFactory.for_faction(_faction)
	var facing_dir := squad.get_enemy_direction()
	var loadout: Array = factory.loadout_for(_type.id) if _type else []
	var count := loadout.size() if _type else _size
	var slots := squad.compute_formation(_position, facing_dir, count, false)
	for i in count:
		var soldier: Soldier
		if _type:
			soldier = factory.create_armed_soldier(loadout[i][0], loadout[i][1], squad)
			soldier.set_starting_grenades(_type.grenades_per_soldier, _type.smoke_per_soldier)
		else:
			soldier = factory.create_soldier(role_for_index(i), squad)
		soldier.name = "Soldat%d" % (i + 1)
		soldier.position = _on_ground(squad, slots[i])
		soldier.rotation.y = atan2(-facing_dir.x, -facing_dir.z)
		squad.add_soldier(soldier)


## Stellt [param slot] auf den Boden darunter oder darüber. Die Plätze der
## Formation liegen auf der Höhe des Truppmittelpunkts; am Hang steckte ein
## Soldat sonst bis zu den Knien im Gelände und fiel durch den Boden.
## Ohne Boden in Reichweite (oder außerhalb des Szenenbaums) bleibt der Platz.
static func _on_ground(squad: Squad, slot: Vector3) -> Vector3:
	if not squad.is_inside_tree():
		return slot
	var space := squad.get_world_3d().direct_space_state
	for reach: float in [GROUND_SEARCH, GROUND_SEARCH_FAR]:
		var query := PhysicsRayQueryParameters3D.create(slot + Vector3.UP * reach,
				slot + Vector3.DOWN * GROUND_SEARCH, PhysicsLayers.WORLD)
		var hit := space.intersect_ray(query)
		if hit:
			return hit.position
	return slot


## Liefert die Rolle des [param index]-ten Soldaten im klassischen Trupp
## ohne Typ: 1. Truppführer, 2. MG-Schütze, alle weiteren Schützen.
static func role_for_index(index: int) -> SoldierRole.Id:
	match index:
		0:
			return SoldierRole.Id.LEADER
		1:
			return SoldierRole.Id.MACHINE_GUNNER
		_:
			return SoldierRole.Id.RIFLEMAN
