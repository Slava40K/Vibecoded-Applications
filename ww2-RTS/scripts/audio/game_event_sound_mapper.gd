class_name GameEventSoundMapper
extends RefCounted
## Übersetzt Spielereignisse aus [code]GameEvents[/code] in Klänge.
##
## Entwurfsmuster: [b]Observer[/b]. Der Mapper meldet sich an den Signalen des
## Ereignisbusses an und kennt weder Soldat noch Trupp als Sender. Er
## entscheidet nur, [i]welcher[/i] Cue zu einem Ereignis gehört, und
## übergibt das Abspielen der Fassade [AudioFacade].
##
## Vertrag mit "Gameplay-Logic" (siehe HANDOFF.md, Abschnitt Audio):
## [codeblock]
## shot_fired(weapon_id: StringName, muzzle_position: Vector3, direction: Vector3, faction: Faction.Id)
## bullet_path(from: Vector3, to: Vector3, weapon_id: StringName, tracer: bool)
## bullet_impact(position: Vector3, surface: StringName)   # ground, earth, wood, stone, metal, water, flesh
## soldier_hit(soldier: Soldier, position: Vector3)
## soldier_died(soldier: Soldier, position: Vector3)
## soldier_suppressed(soldier: Soldier, position: Vector3)
## order_issued(order_kind: StringName, faction: Faction.Id, position: Vector3)
##     # move, run, stop, rejoin, stance, attack, hold_fire, fire_at_will, später retreat
## enemy_spotted(spotter_squad: Squad, enemy: Soldier, position: Vector3)
## tree_or_fence_fallen(object: Destructible)
## [/codeblock]
## Signale, die es (noch) nicht gibt, werden übersprungen; so läuft der
## Dienst schon vor Schritt 3 der Spiellogik ohne Fehler.

## Wahrscheinlichkeit, dass ein sterbender Soldat schreit (sonst stilles Fallen).
const DEATH_CRY_CHANCE: float = 0.6
## Abstand in Metern zwischen Flugbahn und Ohr, bis zu dem ein Vorbeiflug zu hören ist.
const FLYBY_RADIUS: float = 15.0
## Mindestabstand in Metern zwischen Mündung und Ohr; näher hört man den Schuss, nicht den Vorbeiflug.
const FLYBY_MIN_FROM_MUZZLE: float = 10.0
## Cue des Vorbeiflugs.
const FLYBY_ID: StringName = &"flyby"
## Ersatz-Oberfläche, wenn es für eine gemeldete keinen Klang gibt.
const FALLBACK_SURFACE: StringName = &"ground"
## Letzter Ordner des Zurufs bei einer Sichtung ([code]voices/<Sprache>/enemy_spotted[/code]).
const ENEMY_SPOTTED_KIND: StringName = &"enemy_spotted"
## Sperrzeit in Sekunden, in der derselbe Trupp keine weitere Sichtung ausruft.
## Ein Trupp, der eine ganze Gruppe entdeckt, meldet sonst jeden Gegner einzeln.
const ENEMY_SPOTTED_COOLDOWN: float = 8.0

## Signalname → Methode dieses Objekts.
const _BINDINGS: Dictionary[StringName, StringName] = {
	&"shot_fired": &"_on_shot_fired",
	&"bullet_path": &"_on_bullet_path",
	&"bullet_impact": &"_on_bullet_impact",
	&"soldier_hit": &"_on_soldier_hit",
	&"soldier_died": &"_on_soldier_died",
	&"soldier_suppressed": &"_on_soldier_suppressed",
	&"order_issued": &"_on_order_issued",
	&"enemy_spotted": &"_on_enemy_spotted",
	&"tree_or_fence_fallen": &"_on_tree_or_fence_fallen",
}

## Fassade, die die Klänge abspielt.
var _service: AudioFacade
## Instanz-ID des Trupps → Zeitpunkt (ms) seines letzten Zurufs "Feind gesichtet".
var _last_spotted_call: Dictionary[int, int] = {}


## Erzeugt den Mapper für [param service].
func _init(service: AudioFacade) -> void:
	_service = service


## Meldet sich an allen vorhandenen Signalen von [param events] an.
## Liefert die Namen der verbundenen Signale (für die Startmeldung).
func bind(events: Object) -> PackedStringArray:
	var connected := PackedStringArray()
	for signal_name: StringName in _BINDINGS:
		if events.has_signal(signal_name):
			events.connect(signal_name, Callable(self, _BINDINGS[signal_name]))
			connected.append(signal_name)
	return connected


## Liefert das Sprachkürzel der Ordner unter [code]voices/[/code] für [param faction].
static func language_of(faction: Faction.Id) -> String:
	return "de" if faction == Faction.Id.GERMAN else "ru"


## Schuss: nahe und ferne Schicht, verzögert nach Entfernung.
func _on_shot_fired(weapon_id: StringName, muzzle_position: Vector3, _direction: Vector3, _faction: Faction.Id) -> void:
	_service.play_layered(StringName("weapons/%s/near" % weapon_id), StringName("weapons/%s/far" % weapon_id), muzzle_position)


## Flugbahn: Zischen am Punkt der Bahn, der dem Ohr am nächsten liegt,
## wenn die Kugel innerhalb von [constant FLYBY_RADIUS] vorbeifliegt.
func _on_bullet_path(from: Vector3, to: Vector3, _weapon_id: StringName, _tracer: bool) -> void:
	var ear := _service.get_listener_position()
	var closest := Geometry3D.get_closest_point_to_segment(ear, from, to)
	if closest.distance_to(ear) <= FLYBY_RADIUS and closest.distance_to(from) >= FLYBY_MIN_FROM_MUZZLE:
		_service.play_at(FLYBY_ID, closest)


## Einschlag: Klang der Oberfläche, notfalls Erdboden.
func _on_bullet_impact(position: Vector3, surface: StringName) -> void:
	var id := StringName("impacts/%s" % surface)
	if not _service.has_sound(id):
		id = StringName("impacts/%s" % FALLBACK_SURFACE)
	_service.play_at(id, position)


## Treffer: Schmerzensruf in der Sprache der Partei.
func _on_soldier_hit(soldier: Soldier, position: Vector3) -> void:
	_service.play_at(StringName("voices/%s/hit" % language_of(soldier.get_faction())), position)


## Tod: mit [constant DEATH_CRY_CHANCE] ein Todesschrei.
func _on_soldier_died(soldier: Soldier, position: Vector3) -> void:
	if randf() < DEATH_CRY_CHANCE:
		_service.play_at(StringName("voices/%s/death" % language_of(soldier.get_faction())), position)


## Niedergehalten: panischer Ruf in der Sprache der Partei.
func _on_soldier_suppressed(soldier: Soldier, position: Vector3) -> void:
	_service.play_at(StringName("voices/%s/suppressed" % language_of(soldier.get_faction())), position)


## Befehl: Bestätigung des Truppführers in der Sprache der Partei.
func _on_order_issued(order_kind: StringName, faction: Faction.Id, position: Vector3) -> void:
	_service.play_at(StringName("voices/%s/%s" % [language_of(faction), order_kind]), position)


## Sichtung: Zuruf "Feind gesichtet" in der Sprache des entdeckenden Trupps,
## aus der Mitte dieses Trupps (hängt er nicht im Szenenbaum: von seiner
## lokalen Position). Je Trupp höchstens ein Zuruf in
## [constant ENEMY_SPOTTED_COOLDOWN] Sekunden; [param _position] ist der Ort
## des Gegners und für den Klang ohne Belang.
func _on_enemy_spotted(spotter_squad: Squad, _enemy: Soldier, _position: Vector3) -> void:
	if not is_instance_valid(spotter_squad):
		return
	var now := Time.get_ticks_msec()
	var cooldown_ms := int(ENEMY_SPOTTED_COOLDOWN * 1000.0)
	for squad_id: int in _last_spotted_call.keys():
		if now - _last_spotted_call[squad_id] >= cooldown_ms:
			_last_spotted_call.erase(squad_id)
	var key := spotter_squad.get_instance_id()
	if _last_spotted_call.has(key):
		return
	_last_spotted_call[key] = now
	var id := StringName("voices/%s/%s" % [language_of(spotter_squad.get_faction()), ENEMY_SPOTTED_KIND])
	var origin := spotter_squad.get_center() if spotter_squad.is_inside_tree() else spotter_squad.position
	_service.play_at(id, origin)


## Baum oder Zaun fällt. Die Art wird am Szenenpfad erkannt (tree / fence).
func _on_tree_or_fence_fallen(object: Destructible) -> void:
	var is_fence := object.scene_file_path.to_lower().contains("fence")
	_service.play_at(&"world/fence_break" if is_fence else &"world/tree_fall", object.global_position)
