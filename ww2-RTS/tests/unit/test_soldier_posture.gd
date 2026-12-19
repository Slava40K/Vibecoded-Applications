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
	# Ohne Befehl: Die Vorschau liefert die automatische Haltung, übernimmt sie aber nicht.
	var w := watch(p.stance_changed)
	assert_eq(p.preview(Stance.Id.CROUCH), Stance.Id.CROUCH, "Vorschau ohne Befehl")
	assert_eq(p.get_current(), Stance.Id.STAND, "aktuell unverändert")
	assert_eq(w["count"], 0, "kein Signal")
	# Mit Befehl: Seit dem Sichtsystem gilt set_override sofort (siehe test_override_applies_immediately);
	# die Vorschau selbst ändert danach weiterhin nichts.
	p.set_override(Stance.Id.PRONE)
	var after_override: int = w["count"]
	assert_eq(p.preview(Stance.Id.STAND), Stance.Id.PRONE, "Vorschau mit Befehl")
	assert_eq(p.get_current(), Stance.Id.PRONE, "aktuell durch Vorschau unverändert")
	assert_eq(w["count"], after_override, "Vorschau sendet kein Signal")


func test_override_applies_immediately() -> void:
	# Spezifikation (Doc-Kommentar SoldierPosture.set_override): Eine gültige Vorgabe gilt sofort,
	# nicht erst beim nächsten resolve(), damit das Sichtsystem einen frisch hockend aufgestellten
	# Soldaten nicht noch einen Physikschritt lang als stehend sieht.
	var w := watch(p.stance_changed)
	p.set_override(Stance.Id.PRONE)
	assert_eq(p.get_current(), Stance.Id.PRONE, "Vorgabe gilt sofort")
	assert_eq(w["count"], 1, "genau ein Signal")
	assert_eq(w["args"][0][0], Stance.Id.PRONE, "Argument")
	p.set_override(Stance.Id.PRONE)
	assert_eq(w["count"], 1, "gleiche Vorgabe erneut: kein weiteres Signal")
	assert_eq(p.resolve(Stance.Id.STAND), Stance.Id.PRONE, "resolve bestätigt")
	assert_eq(w["count"], 1, "resolve sendet kein zweites Signal")
	p.set_override(Stance.AUTOMATIC)
	assert_eq(p.get_current(), Stance.Id.PRONE, "AUTOMATIC ändert erst beim nächsten resolve")
	assert_eq(w["count"], 1, "AUTOMATIC allein sendet kein Signal")
	assert_eq(p.resolve(Stance.Id.STAND), Stance.Id.STAND, "danach gilt die Automatik")
	assert_eq(w["count"], 2, "Signal beim Wechsel zurück")


func test_sprinting_forces_standing() -> void:
	# Spezifikation (Doc-Kommentar SoldierPosture.resolve, ARCHITEKTUR „Rennen“): Rennende sind
	# aufrecht, die Vorgabe ruht so lange.
	p.set_override(Stance.Id.PRONE)
	assert_eq(p.resolve(Stance.Id.CROUCH, false, true), Stance.Id.STAND, "rennend aufrecht trotz Befehl liegen")
	assert_eq(p.resolve(Stance.Id.CROUCH, true, true), Stance.Id.STAND, "rennend aufrecht auch festgenagelt")
	assert_true(p.has_override(), "Vorgabe bleibt gespeichert")
	assert_eq(p.resolve(Stance.Id.CROUCH, false, false), Stance.Id.PRONE, "nach dem Rennen gilt die Vorgabe wieder")


func test_invalid_override_rejected() -> void:
	# Edge-Case: StanceCommand/OrderReceiver nehmen int ohne Prüfung an. Ein ungültiger
	# Wert (z. B. 3 oder 99 aus einer künftigen KI) darf keine ungültige Haltung erzeugen,
	# sonst stürzt Stance.speed_of() bzw. das Modell ab.
	p.set_override(99)
	var resolved := p.resolve(Stance.Id.STAND)
	assert_true(Stance.Id.values().has(resolved), "aufgelöste Haltung ist gültig (erhalten %d)" % resolved)
