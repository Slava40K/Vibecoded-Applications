extends "res://tests/framework/test_case.gd"
## Unit-Tests für SoldierPosture (befohlene vs. automatische Haltung).

var p: SoldierPosture


func before_each() -> void:
	p = SoldierPosture.new()


func test_default_is_standing_automatic() -> void:
	assert_eq(p.get_current(), Stance.Id.STAND, "Start stehend")
	assert_false(p.has_override(), "kein Befehl")


func test_automatic_used_without_override() -> void:
	assert_eq(p.resolve(Stance.Id.CROUCH), Stance.Id.CROUCH, "automatisch hocken")
	assert_eq(p.get_current(), Stance.Id.CROUCH, "aktuell")


func test_override_wins() -> void:
	p.set_override(Stance.Id.PRONE)
	assert_true(p.has_override(), "Befehl gesetzt")
	assert_eq(p.resolve(Stance.Id.STAND), Stance.Id.PRONE, "Befehl schlägt automatisch")
	p.set_override(Stance.AUTOMATIC)
	assert_eq(p.resolve(Stance.Id.STAND), Stance.Id.STAND, "zurück auf automatisch")


func test_signal_only_on_change() -> void:
	var w := watch(p.stance_changed)
	p.resolve(Stance.Id.STAND)
	assert_eq(w["count"], 0, "keine Änderung, kein Signal")
	p.resolve(Stance.Id.CROUCH)
	p.resolve(Stance.Id.CROUCH)
	assert_eq(w["count"], 1, "ein Signal")
	assert_eq(w["args"][0][0], Stance.Id.CROUCH, "Argument")


func test_preview_has_no_side_effects() -> void:
	# Angepasst in Runde 4: Seit dem Sichtsystem gilt eine gültige Vorgabe sofort (siehe
	# test_override_applies_immediately). Die Vorschau selbst darf weiterhin nichts ändern;
	# geprüft wird sie deshalb ohne Vorgabe und mit einer Vorgabe, die schon gilt.
	var w := watch(p.stance_changed)
	assert_eq(p.preview(Stance.Id.PRONE), Stance.Id.PRONE, "Vorschau ohne Vorgabe = Automatik")
	assert_eq(p.get_current(), Stance.Id.STAND, "aktuell unverändert")
	assert_eq(w["count"], 0, "kein Signal")
	p.set_override(Stance.Id.CROUCH)
	var before: int = w["count"]
	assert_eq(p.preview(Stance.Id.STAND), Stance.Id.CROUCH, "Vorschau mit Vorgabe")
	assert_eq(p.preview(Stance.Id.PRONE), Stance.Id.CROUCH, "Vorgabe schlägt Automatik")
	assert_eq(p.get_current(), Stance.Id.CROUCH, "aktuell unverändert")
	assert_eq(w["count"], before, "Vorschau sendet kein Signal")


func test_override_applies_immediately() -> void:
	# Seit dem Sichtsystem: Eine Vorgabe gilt sofort, nicht erst beim nächsten resolve(),
	# damit ein hockend aufgestellter Soldat nicht einen Physikschritt lang als stehend gilt.
	var w := watch(p.stance_changed)
	p.set_override(Stance.Id.PRONE)
	assert_eq(p.get_current(), Stance.Id.PRONE, "gilt sofort")
	assert_eq(w["count"], 1, "genau ein Signal")
	assert_eq(w["args"][0][0], Stance.Id.PRONE, "Signal nennt die neue Haltung")
	p.set_override(Stance.Id.PRONE)
	assert_eq(w["count"], 1, "gleiche Vorgabe: kein weiteres Signal")
	p.set_override(Stance.AUTOMATIC)
	assert_eq(p.get_current(), Stance.Id.PRONE, "Aufheben ändert erst beim nächsten resolve()")
	assert_eq(w["count"], 1, "Aufheben sendet kein Signal")
	p.set_override(99)
	assert_eq(p.get_current(), Stance.Id.PRONE, "ungültige Vorgabe ändert nichts")
	assert_eq(w["count"], 1, "ungültige Vorgabe sendet kein Signal")


func test_invalid_override_rejected() -> void:
	# Edge-Case: StanceCommand/OrderReceiver nehmen int ohne Prüfung an. Ein ungültiger
	# Wert (z. B. 3 oder 99 aus einer künftigen KI) darf keine ungültige Haltung erzeugen,
	# sonst stürzt Stance.speed_of() bzw. das Modell ab.
	p.set_override(99)
	var resolved := p.resolve(Stance.Id.STAND)
	assert_true(Stance.Id.values().has(resolved), "aufgelöste Haltung ist gültig (erhalten %d)" % resolved)
