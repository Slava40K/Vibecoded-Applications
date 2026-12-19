class_name CoverReservation
extends RefCounted
## Verwaltet den Deckungsplatz eines Soldaten.
##
## Ein Platz wird beim Befehl reserviert ([method reserve]), damit kein
## anderer Soldat ihn ansteuert, und bei Ankunft bezogen ([method occupy]).
## Kapselt damit die gesamte Belegungslogik von [CoverPoint].

## Soldat, für den reserviert wird.
var _owner: Node3D
## Reservierter, aber noch nicht erreichter Platz.
var _reserved: CoverPoint = null
## Bezogener Platz.
var _occupied: CoverPoint = null


## Erzeugt die Verwaltung für [param owner].
func _init(owner: Node3D) -> void:
	_owner = owner


## Reserviert [param cover] (gibt vorher alle eigenen Plätze frei).
## [code]null[/code] bedeutet "keine Deckung".
func reserve(cover: CoverPoint) -> void:
	release()
	if cover and cover.claim(_owner):
		_reserved = cover


## Bezieht den reservierten Platz, falls vorhanden.
func occupy() -> void:
	if _reserved:
		_occupied = _reserved
		_reserved = null


## Gibt reservierte und bezogene Plätze frei.
func release() -> void:
	# Untypisiert durchlaufen: Ein Platz kann bereits gelöscht sein.
	for entry: Variant in [_reserved, _occupied]:
		if entry != null and is_instance_valid(entry):
			(entry as CoverPoint).release(_owner)
	_reserved = null
	_occupied = null


## Liefert den bezogenen Platz oder [code]null[/code] (auch wenn er gelöscht wurde).
func get_occupied() -> CoverPoint:
	return _occupied if is_instance_valid(_occupied) else null


## Liefert den reservierten, noch nicht erreichten Platz oder [code]null[/code].
func get_reserved() -> CoverPoint:
	return _reserved if is_instance_valid(_reserved) else null
