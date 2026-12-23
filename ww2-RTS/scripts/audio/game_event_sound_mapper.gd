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
##     # move, stance, attack, hold_fire, fire_at_will, später retreat
## tree_or_fence_fallen(object: Destructible)
## grenade_thrown(thrower: Soldier, from: Vector3, target: Vector3)
## grenade_landed(position: Vector3, surface: StringName)
## grenade_warning(soldier: Soldier, position: Vector3)   # einmal je Soldat, der Deckung sucht
## explosion(position: Vector3, power: float)              # 1.0 = Handgranate
## soldier_dismembered(soldier: Soldier, position: Vector3, part: StringName)
## flag_captured(faction: int, position: Vector3)          # -1 neutralisiert, sonst Faction.Id
## flag_contested(contested: bool, position: Vector3)
## match_ended(winner: int, reason: StringName)            # -1 + &"draw" = Unentschieden; danach Pause
## reinforcement_requested(squad_type: StringName, faction: int)
## reinforcement_arrived(squad: Squad, position: Vector3)
## reinforcement_denied(squad_type: StringName, faction: int)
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
## Lautstärke-Aufschlag in dB für abgetrennte Körperteile (gegenüber einem Treffer).
const DISMEMBER_GAIN_DB: float = 4.0
## Ersatz-Waffe je Waffen-ID, falls es für eine ID (noch) keine eigenen Klänge gibt.
## Unbekannte IDs ohne Eintrag klingen wie [constant DEFAULT_WEAPON].
const WEAPON_FALLBACK: Dictionary[StringName, StringName] = {
	&"stg44": &"mp40", &"fg42": &"mp40", &"g43": &"kar98k", &"mg42": &"mg34",
	&"kar98k_scope": &"kar98k", &"pps43": &"ppsh41", &"mosin_scope": &"mosin",
	&"ptrd41": &"mosin", &"panzerfaust": &"kar98k",
}
## Waffe, deren Klang für völlig unbekannte IDs verwendet wird.
const DEFAULT_WEAPON: StringName = &"kar98k"
## Ersatz-Oberfläche, wenn es für eine gemeldete keinen Klang gibt.
const FALLBACK_SURFACE: StringName = &"ground"

## Signalname → Methode dieses Objekts.
const _BINDINGS: Dictionary[StringName, StringName] = {
	&"shot_fired": &"_on_shot_fired",
	&"bullet_path": &"_on_bullet_path",
	&"bullet_impact": &"_on_bullet_impact",
	&"soldier_hit": &"_on_soldier_hit",
	&"soldier_died": &"_on_soldier_died",
	&"soldier_suppressed": &"_on_soldier_suppressed",
	&"order_issued": &"_on_order_issued",
	&"tree_or_fence_fallen": &"_on_tree_or_fence_fallen",
	&"grenade_thrown": &"_on_grenade_thrown",
	&"grenade_landed": &"_on_grenade_landed",
	&"grenade_warning": &"_on_grenade_warning",
	&"explosion": &"_on_explosion",
	&"soldier_dismembered": &"_on_soldier_dismembered",
	&"flag_captured": &"_on_flag_captured",
	&"flag_contested": &"_on_flag_contested",
	&"match_ended": &"_on_match_ended",
	&"reinforcement_requested": &"_on_reinforcement_requested",
	&"reinforcement_arrived": &"_on_reinforcement_arrived",
	&"reinforcement_denied": &"_on_reinforcement_denied",
}

## Fassade, die die Klänge abspielt.
var _service: AudioFacade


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


## Trennt alle Verbindungen, die [method bind] zu [param events] hergestellt hat.
## Signale, die es nicht gibt oder die nicht verbunden sind, werden übersprungen
## (sicher für Tests und für ältere Stände von [code]GameEvents[/code]).
func unbind(events: Object) -> void:
	for signal_name: StringName in _BINDINGS:
		var callable := Callable(self, _BINDINGS[signal_name])
		if events.has_signal(signal_name) and events.is_connected(signal_name, callable):
			events.disconnect(signal_name, callable)


## Liefert das Sprachkürzel der Ordner unter [code]voices/[/code] für [param faction].
static func language_of(faction: Faction.Id) -> String:
	return "de" if faction == Faction.Id.GERMAN else "ru"


## Schuss: nahe und ferne Schicht, verzögert nach Entfernung.
func _on_shot_fired(weapon_id: StringName, muzzle_position: Vector3, _direction: Vector3, _faction: Faction.Id) -> void:
	var sound_weapon := resolve_weapon(weapon_id)
	_service.play_layered(StringName("weapons/%s/near" % sound_weapon), StringName("weapons/%s/far" % sound_weapon), muzzle_position)


## Liefert die Waffen-ID, deren Klänge für [param weapon_id] gespielt werden:
## [br]1. die ID selbst, wenn es für sie Klänge gibt,
## [br]2. sonst den Eintrag aus [constant WEAPON_FALLBACK],
## [br]3. sonst [constant DEFAULT_WEAPON], falls dessen Klänge geladen sind,
## [br]4. sonst unverändert die ID (dann bleibt der Schuss stumm, wie vor der Ersatztabelle).
func resolve_weapon(weapon_id: StringName) -> StringName:
	if _service.has_sound(_near_id(weapon_id)):
		return weapon_id
	if WEAPON_FALLBACK.has(weapon_id):
		return WEAPON_FALLBACK[weapon_id]
	if _service.has_sound(_near_id(DEFAULT_WEAPON)):
		return DEFAULT_WEAPON
	return weapon_id


## Kennung der nahen Klangschicht von [param weapon_id].
static func _near_id(weapon_id: StringName) -> StringName:
	return StringName("weapons/%s/near" % weapon_id)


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


## Baum oder Zaun fällt. Die Art wird am Szenenpfad erkannt (tree / fence).
func _on_tree_or_fence_fallen(object: Destructible) -> void:
	var is_fence := object is BarbedWire or object.scene_file_path.to_lower().contains("fence")
	_service.play_at(&"world/fence_break" if is_fence else &"world/tree_fall", object.global_position)


## Granatwurf: Ruf des Werfers ("Handgranate!" / "Граната пошла!").
func _on_grenade_thrown(thrower: Soldier, from: Vector3, _target: Vector3) -> void:
	_service.play_at(StringName("voices/%s/grenade_throw" % language_of(thrower.get_faction())), from)


## Granate schlägt auf. Die Oberfläche ist für spätere Varianten vorgesehen.
func _on_grenade_landed(position: Vector3, _surface: StringName) -> void:
	_service.play_at(&"world/grenade_land", position)


## Ein Soldat sieht die Granate: Warnruf. Gleichzeitige Rufe begrenzt
## [member SoundCue.min_interval] der Stimmen-Voreinstellung.
func _on_grenade_warning(soldier: Soldier, position: Vector3) -> void:
	_service.play_at(StringName("voices/%s/grenade_warning" % language_of(soldier.get_faction())), position)


## Explosion: nahe und ferne Schicht; [param power] 1.0 = Handgranate,
## doppelte Stärke klingt etwa 6 dB lauter.
func _on_explosion(position: Vector3, power: float) -> void:
	var gain_db := linear_to_db(clampf(power, 0.25, 4.0))
	_service.play_layered(&"explosions/grenade/near", &"explosions/grenade/far", position, gain_db)


## Körperteil abgetrennt: kräftigerer Körpertreffer.
func _on_soldier_dismembered(_soldier: Soldier, position: Vector3, _part: StringName) -> void:
	_service.play_at(&"impacts/flesh", position, DISMEMBER_GAIN_DB)


## Liefert die Partei des Spielers (erster vom Spieler gesteuerter Trupp)
## oder -1, wenn es keinen gibt.
static func player_faction() -> int:
	var squads := SquadRegistry.get_player_squads()
	return squads[0].get_faction() if not squads.is_empty() else -1


## Flagge wechselt den Halter: Signal aus Sicht des Spielers (gewonnen, verloren, neutral).
func _on_flag_captured(faction: int, _position: Vector3) -> void:
	if faction < 0:
		_service.play_ui(&"ui/flag_neutral")
	elif faction == player_faction():
		_service.play_ui(&"ui/flag_gained")
	else:
		_service.play_ui(&"ui/flag_lost")


## Flagge wird umkämpft: kurzer Trommelhinweis, nur beim Beginn des Kampfs.
func _on_flag_contested(contested: bool, _position: Vector3) -> void:
	if contested:
		_service.play_ui(&"ui/flag_contested")


## Grund des Rundenendes bei Unentschieden (beide Seiten im selben Bild ausgelöscht).
const DRAW_REASON: StringName = &"draw"


## Rundenende: laufende Gefechtsklänge beenden, dann Sieg- oder Niederlagen-Fanfare.
## Bei Unentschieden ([param winner] < 0 oder [param reason] == [constant DRAW_REASON])
## bleibt es still: weder Sieg noch Niederlage.
func _on_match_ended(winner: int, reason: StringName) -> void:
	_service.stop_combat_sounds()
	if winner < 0 or reason == DRAW_REASON:
		return
	_service.play_ui(&"music/victory" if winner == player_faction() else &"music/defeat")


## Verstärkung angefordert: Funkspruch, nur für die Partei des Spielers.
func _on_reinforcement_requested(_squad_type: StringName, faction: int) -> void:
	if faction == player_faction():
		_service.play_ui(StringName("radio/%s/request" % language_of(faction)))


## Verstärkung trifft ein: Ruf des Truppführers an der Ankunftsstelle.
func _on_reinforcement_arrived(squad: Squad, position: Vector3) -> void:
	_service.play_at(StringName("voices/%s/reinforce_arrived" % language_of(squad.get_faction())), position)


## Anforderung abgelehnt (zu wenig Punkte): dezenter Hinweiston, nur für den Spieler.
func _on_reinforcement_denied(_squad_type: StringName, faction: int) -> void:
	if faction == player_faction():
		_service.play_ui(&"ui/denied")
