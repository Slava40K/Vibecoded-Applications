class_name SquadKnowledge
extends RefCounted
## Gemeinsames Lagebild eines Trupps: welche Gegner gerade gesehen werden und
## wo verlorene Kontakte zuletzt waren.
##
## Was ein Soldat entdeckt, weiß der ganze Trupp (Funk und Zuruf). Ob ein
## anderer Soldat des Trupps das Ziel auch beschießen kann, prüft die
## Zielauswahl mit einer eigenen Sichtlinie.

## Kontakte nach Instanz-ID des Gegners.
var _contacts: Dictionary = {}
## Spielzeit der jüngsten Sichtung überhaupt. Liegt sie länger zurück als
## [constant VisionConfig.CONTACT_TIMEOUT], ist kein Kontakt mehr aktuell, und
## die Abfragen müssen die Kontakte nicht einzeln durchgehen (die meisten
## Trupps sehen die meiste Zeit niemanden, werden aber in jedem Bild gefragt).
var _latest_seen: float = -INF


## Vermerkt, dass [param enemy] zur Spielzeit [param now] gesehen wurde.
## Liefert [code]true[/code], wenn der Gegner neu oder nach Verlust wieder
## entdeckt wurde (für Meldungen wie "Feind gesichtet").
func report_seen(enemy: Soldier, now: float) -> bool:
	_latest_seen = maxf(_latest_seen, now)
	var id := enemy.get_instance_id()
	var contact: Contact = _contacts.get(id)
	if contact == null:
		_contacts[id] = Contact.new(enemy, now)
		return true
	var was_current := contact.is_current(now)
	contact.refresh(now)
	return not was_current


## Liefert [code]true[/code], wenn [param enemy] gerade gesehen wird.
## [param enemy] ist ein [Variant], weil er bereits freigegeben sein kann.
func is_current(enemy: Variant, now: float) -> bool:
	if not _may_have_current(now) or not is_instance_valid(enemy):
		return false
	var contact: Contact = _contacts.get((enemy as Object).get_instance_id())
	return contact != null and contact.is_current(now)


## Liefert alle Gegner, die gerade gesehen werden (lebend).
func current_contacts(now: float) -> Array[Soldier]:
	var result: Array[Soldier] = []
	if not _may_have_current(now):
		return result
	for contact: Contact in _contacts.values():
		if contact.is_current(now):
			result.append(contact.get_enemy())
	return result


## Liefert die letzten Positionen verlorener, aber noch gemerkter Kontakte.
## Räumt dabei vergessene und gefallene Kontakte auf.
func last_known_positions(now: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for id: int in _contacts.keys():
		var contact: Contact = _contacts[id]
		var enemy := contact.get_enemy()
		if enemy == null or not enemy.is_alive() or not contact.is_remembered(now):
			_contacts.erase(id)
		elif not contact.is_current(now):
			result.append(contact.get_last_position())
	return result


## Liefert [code]false[/code], wenn zur Spielzeit [param now] sicher kein
## Kontakt aktuell ist, weil auch die jüngste Sichtung zu lange her ist.
func _may_have_current(now: float) -> bool:
	return now - _latest_seen <= VisionConfig.CONTACT_TIMEOUT
