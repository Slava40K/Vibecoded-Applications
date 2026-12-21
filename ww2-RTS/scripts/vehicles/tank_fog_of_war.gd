class_name TankFogOfWar
extends FogOfWar
## Nebel des Krieges für Karten mit Panzern: zeigt zusätzlich die Gegner, die
## ein eigener Panzer gerade sieht.
##
## Der [FogOfWar] der Trupps kennt nur das Lagebild der Trupps
## ([method VisionSystem.is_known_to_faction]). Diese Unterklasse blendet
## danach die Soldaten wieder ein, die im Lagebild eines Panzers der Partei
## stehen ([method TankObserver.known_soldiers]). Reine Darstellung; die
## Spiellogik hängt nicht davon ab. Gegnerische Panzer verbirgt der Nebel nicht.


## Erzeugt den Nebel aus Sicht der Partei [param viewer_faction].
func _init(viewer_faction: Faction.Id) -> void:
	super(viewer_faction)


## Wendet zuerst den Nebel der Trupps an und zeigt dann, was die Panzer sehen.
func _process(delta: float) -> void:
	super(delta)
	if not _enabled:
		return
	for node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank == null or not tank.is_alive() or tank.get_faction() != _viewer_faction:
			continue
		for soldier in tank.get_observer().known_soldiers():
			soldier.visible = true
