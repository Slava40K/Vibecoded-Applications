class_name AmbiencePlayer
extends AudioStreamPlayer
## Spielt einen Umgebungsteppich (Wind, Vögel, fernes Gefecht) endlos.
##
## Nach jedem Durchlauf startet der Klang neu; bei einem
## [AudioStreamRandomizer] mit mehreren Dateien wechselt dabei die Variante,
## so wiederholt sich der Teppich nicht hörbar.


## Verbindet das Neustarten nach Ende des Klangs.
func _ready() -> void:
	finished.connect(play)


## Startet [param cue] mit [param fade_in] Sekunden Einblendung.
## [code]null[/code] stoppt den Teppich.
func start(cue: SoundCue, fade_in: float = 2.0) -> void:
	if cue == null:
		stop()
		return
	cue.configure_2d(self)
	var target_db := volume_db
	volume_db = -60.0
	play()
	create_tween().tween_property(self, ^"volume_db", target_db, fade_in)
