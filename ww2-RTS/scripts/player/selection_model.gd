class_name SelectionModel
extends RefCounted
## Hält die aktuelle Auswahl des Spielers: ganze Trupps und/oder einzelne
## Soldaten (Einzelauswahl per Doppelklick).
##
## Entwurfsmuster: [b]Observer[/b]. Ansichten (Trupp-Leiste, Befehlsleiste,
## Icons, Auswahlringe) hören auf [signal changed], statt die Auswahl ständig
## abzufragen. Außerdem liefert die Auswahl über [method as_order_receiver]
## ein [OrderGroup] (Muster [b]Composite[/b]), sodass ein Befehl alle
## ausgewählten Trupps und Soldaten auf einmal erreicht.

## Die Auswahl hat sich geändert.
signal changed

## Seitlicher Abstand zwischen mehreren ausgewählten Trupps bei Bewegungsbefehlen (m).
const MULTI_SQUAD_SPACING: float = 18.0
## Seitlicher Abstand zwischen mehreren einzeln ausgewählten Soldaten (m).
const SOLDIER_SPACING: float = 2.5

## Ausgewählte Trupps in Auswahlreihenfolge.
var _squads: Array[Squad] = []
## Einzeln ausgewählte Soldaten in Auswahlreihenfolge.
var _soldiers: Array[Soldier] = []


## Wählt nur [param squad] aus.
func select_only(squad: Squad) -> void:
	set_squads([squad])


## Fügt [param squad] hinzu oder entfernt ihn, falls schon ausgewählt.
func toggle(squad: Squad) -> void:
	var list := _squads.duplicate()
	if list.has(squad):
		list.erase(squad)
	else:
		list.append(squad)
	_apply(list, _soldiers.duplicate())


## Hebt die Auswahl auf.
func clear() -> void:
	_apply([], [])


## Ersetzt die Auswahl durch die Trupps [param squads] (Einzelauswahl entfällt).
func set_squads(squads: Array[Squad]) -> void:
	_apply(squads, [])


## Ersetzt die Auswahl durch die Trupps [param squads] und die einzelnen
## Soldaten [param soldiers].
func set_selection(squads: Array[Squad], soldiers: Array[Soldier]) -> void:
	_apply(squads, soldiers)


## Wählt nur den einzelnen Soldaten [param soldier] aus.
func select_soldier_only(soldier: Soldier) -> void:
	_apply([], [soldier])


## Fügt [param soldier] einzeln hinzu oder entfernt ihn. Ist sein ganzer
## Trupp ausgewählt (und der Soldat nicht eigenständig), wird der Trupp in
## Einzelsoldaten aufgelöst und [param soldier] daraus entfernt.
func toggle_soldier(soldier: Soldier) -> void:
	var squads := _squads.duplicate()
	var soldiers := _soldiers.duplicate()
	var squad := soldier.get_squad()
	if squads.has(squad) and not soldier.is_detached():
		squads.erase(squad)
		for member in squad.attached_soldiers():
			if member != soldier:
				soldiers.append(member)
	elif soldiers.has(soldier):
		soldiers.erase(soldier)
	else:
		soldiers.append(soldier)
	_apply(squads, soldiers)


## Gliedert einzeln ausgewählte, eigenständige Soldaten wieder ein, deren
## Trupp ebenfalls ausgewählt ist; sie zählen danach zum Trupp.
func rejoin_members_of_selected_squads() -> void:
	var merged := false
	for soldier in get_soldiers():
		var squad := soldier.get_squad()
		if _squads.has(squad):
			squad.set_member_detached(soldier, false)
			merged = true
	if merged:
		_apply(_squads.duplicate(), _soldiers.filter(func(s: Soldier) -> bool: return not _squads.has(s.get_squad())))


## Liefert eine Kopie der ausgewählten Trupps (ungültige werden ausgelassen).
func get_squads() -> Array[Squad]:
	var result: Array[Squad] = []
	for squad in _squads:
		if is_instance_valid(squad):
			result.append(squad)
	return result


## Liefert die einzeln ausgewählten, lebenden Soldaten.
func get_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for soldier in _soldiers:
		if is_instance_valid(soldier) and soldier.is_alive():
			result.append(soldier)
	return result


## Liefert [code]true[/code], wenn [param squad] als ganzer Trupp ausgewählt ist.
func has(squad: Squad) -> bool:
	return _squads.has(squad)


## Liefert [code]true[/code], wenn mindestens ein Soldat von [param squad]
## einzeln ausgewählt ist.
func has_members_of(squad: Squad) -> bool:
	for soldier in get_soldiers():
		if soldier.get_squad() == squad:
			return true
	return false


## Liefert [code]true[/code], wenn nichts ausgewählt ist.
func is_empty() -> bool:
	return get_squads().is_empty() and get_soldiers().is_empty()


## Liefert eine kurze Beschreibung für die Oberfläche, z. B. "1. Trupp",
## "2 Trupps", "Truppführer (1. Trupp)" (ein einzelner Soldat: Rolle und
## Trupp), "3 einzelne Soldaten" oder "Nichts ausgewählt". Trupps und
## einzelne Soldaten zugleich werden mit " + " verbunden.
func describe() -> String:
	var squads := get_squads()
	var soldiers := get_soldiers()
	var parts: PackedStringArray = []
	if squads.size() == 1:
		parts.append(squads[0].get_display_name())
	elif squads.size() > 1:
		parts.append("%d Trupps" % squads.size())
	if soldiers.size() == 1:
		parts.append("%s (%s)" % [SoldierRole.display_name(soldiers[0].get_role()), soldiers[0].get_squad().get_display_name()])
	elif soldiers.size() > 1:
		parts.append("%d einzelne Soldaten" % soldiers.size())
	return " + ".join(parts) if not parts.is_empty() else "Nichts ausgewählt"


## Liefert alle ausgewählten Trupps und Soldaten als einen einzigen
## Befehlsempfänger. Einzelne Soldaten bilden eine eigene, enger gefächerte
## Untergruppe (verschachteltes Composite).
func as_order_receiver() -> OrderReceiver:
	var group := OrderGroup.new(MULTI_SQUAD_SPACING)
	for squad in get_squads():
		group.add(squad.as_order_receiver())
	var soldiers := get_soldiers()
	if not soldiers.is_empty():
		var singles := OrderGroup.new(SOLDIER_SPACING)
		for soldier in soldiers:
			singles.add(SoldierOrderAdapter.new(soldier))
		group.add(singles)
	return group


## Übernimmt die neue Auswahl, schaltet die Auswahlringe um und
## benachrichtigt Beobachter.
func _apply(squads: Array, soldiers: Array) -> void:
	for squad in _squads:
		if is_instance_valid(squad):
			squad.set_selected(false)
	for soldier in _soldiers:
		if is_instance_valid(soldier):
			soldier.set_selected(false)
	_squads.clear()
	_soldiers.clear()
	for squad: Squad in squads:
		if is_instance_valid(squad) and not _squads.has(squad):
			_squads.append(squad)
			squad.set_selected(true)
	for soldier: Soldier in soldiers:
		if is_instance_valid(soldier) and soldier.is_alive() and not _soldiers.has(soldier) \
				and (soldier.is_detached() or not _squads.has(soldier.get_squad())):
			_soldiers.append(soldier)
			soldier.set_selected(true)
	changed.emit()
