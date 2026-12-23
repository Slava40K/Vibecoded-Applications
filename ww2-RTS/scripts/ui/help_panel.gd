class_name HelpPanel
extends PanelContainer
## Hilfefenster mit der Tastenbelegung; F1 blendet es ein und aus.
##
## Der Text steht hier im Code und nicht in der Karte: Karten erzeugt der
## Kartengenerator ([code]tools/map_builder[/code]), dort ginge er bei jedem
## Neubau verloren. Das [Label] im Panel (sonst ein neues) bekommt ihn beim Start.

## Hilfetext (Spielziel, Verstärkung, Kamera, Trupps, Kampf, Handgranaten, Test).
const HELP_TEXT: String = "Ziel\n" \
	+ "  Das feindliche Feldquartier einnehmen: Wer es einnimmt, gewinnt sofort\n" \
	+ "  Einnahme durch Infanterie innerhalb des Stacheldrahts, 90 s mit einem Soldaten (bis 4 beschleunigen);\n" \
	+ "    Verteidiger dort halten sie an, ohne Angreifer geht der Fortschritt zurück\n" \
	+ "  Jedes Feldquartier hat eine feste Besatzung, die man nicht wegschicken kann\n" \
	+ "  Der Eingang liegt hinten; Panzer, Granaten und Pioniere (N) reißen Lücken in den Stacheldraht\n" \
	+ "  Drei Flaggen A, B, C einnehmen und halten (allein im Umkreis von 15 m):\n" \
	+ "    Sie bringen Punkte für Verstärkung, entscheiden die Runde aber nicht; Anzeige oben in der Mitte\n" \
	+ "  Wer alle Einheiten verliert, ist noch nicht besiegt: Punkte sammeln und Verstärkung anfordern\n" \
	+ "  Die Gegner steuert eine KI, die nur weiß, was ihre Soldaten sehen\n" \
	+ "\n" \
	+ "Verstärkung (oben rechts)\n" \
	+ "  Beide Seiten beginnen mit einem Schützentrupp\n" \
	+ "  Punkte: 0,5 je Sekunde, dazu 1 je gehaltener Flagge (bei großem Vorsprung weniger)\n" \
	+ "  Trupp anklicken zum Anfordern; er trifft nach 15 s am eigenen Kartenrand ein\n" \
	+ "  Höchstens 6 Trupps zugleich; Tooltip zeigt Rolle, Bewaffnung und Granaten\n" \
	+ "  Pioniere: B = Feldstellung bauen (20 s), J = Schützengraben ausheben (40 s, offenes Gelände),\n" \
	+ "    zusammen höchstens 3; N = Bäume, Zäune und Stacheldraht räumen\n" \
	+ "  Sanitätstrupp: versorgt schwer Verwundete im Umkreis von 40 m von selbst, wirft Rauchgranaten (F)\n" \
	+ "  Panzer (unter den Trupps): trifft nach 25 s ein, höchstens 3 zugleich\n" \
	+ "  Panzer: Linksklick wählen, Rechtsklick fahren oder Gegner angreifen, H Feuer halten\n" \
	+ "\n" \
	+ "Kamera\n" \
	+ "  WASD / Pfeiltasten / Bildschirmrand: verschieben (Shift = schneller)\n" \
	+ "  Q / E oder mittlere Maustaste: drehen und neigen,  Mausrad: zoomen\n" \
	+ "\n" \
	+ "Trupps\n" \
	+ "  Linksklick auf Soldat oder Rahmen ziehen: Trupp wählen (Shift = dazu)\n" \
	+ "  Doppelklick oder Alt + Klick auf Soldat: nur diesen Soldaten wählen (Shift = dazu)\n" \
	+ "  Mehrere Einzelne behalten beim Bewegen ihre Aufstellung zueinander\n" \
	+ "  Eigenständige Soldaten haben ein kleines blass blaues Icon: anklicken zum Auswählen\n" \
	+ "  R: eigenständige Soldaten wieder eingliedern\n" \
	+ "  1 bis 6: Trupp wählen (Reihenfolge der Truppleiste unten links)\n" \
	+ "  Rechtsklick: hingehen, Deckung in der Nähe wird automatisch besetzt\n" \
	+ "  Doppel-Rechtsklick: hinrennen\n" \
	+ "  Rechte Maustaste ziehen: Blickrichtung festlegen\n" \
	+ "  Alt + Rechtsklick: ohne Deckung, nur Formation\n" \
	+ "  Strg + Rechtsklick oder T: auf der Stelle zum Punkt ausrichten\n" \
	+ "  V / C / X: stehen / hocken / liegen\n" \
	+ "  Befehlsleiste unten rechts: alle Befehle per Klick (Esc bricht ab)\n" \
	+ "\n" \
	+ "Kampf\n" \
	+ "  Soldaten schießen selbst auf entdeckte Gegner in Reichweite\n" \
	+ "  Gezielt trifft man im Stand: MGs schießen nur im Stand, MPs auch in Bewegung,\n" \
	+ "  Gewehre in Bewegung kaum (nur bis ca. 100 m)\n" \
	+ "  Sicht höchstens 120 m: Stehende werden ab ca. 85 m entdeckt, Hockende 40 m, Liegende 17 m\n" \
	+ "  Hügel und Gebäude verdecken, Bäume dämpfen; Schießen verrät die Stellung\n" \
	+ "  Unentdeckte Gegner sind ausgeblendet (Nebel des Krieges)\n" \
	+ "  Panzerabwehr (Panzerfaust bis 60 m, PTRD-41) schießt selbst auf feindliche Panzer;\n" \
	+ "  Rechtsklick auf einen feindlichen Panzer: gezielt bekämpfen\n" \
	+ "  Schwer Verwundete tragen ein rotes Zeichen mit weißem Kreuz; der Ring zeigt die Zeit bis zum\n" \
	+ "  Verbluten (90 s) und ist grün, wenn ein Sanitäter kommt. Halt unterbricht Sanitäter für 10 s\n" \
	+ "\n" \
	+ "Handgranaten\n" \
	+ "  Jeder Soldat hat eine (Sturmtrupp drei, Pioniere und Elite zwei) und wirft sie\n" \
	+ "  selbst auf bekannte Gegner in 8 bis 35 m\n" \
	+ "  (nicht bei Feuer halten, nicht im Lauf, nie nahe an Kameraden)\n" \
	+ "  G, dann Linksklick: Granate auf den Punkt (je Trupp einer, Einzelne selbst; läuft heran)\n" \
	+ "  F, dann Linksklick: Rauchgranate (nur Sanitätstrupp, zwei je Mann); der Rauch sperrt rund 40 s\n" \
	+ "  beiden Seiten die Sicht, Kugeln fliegen hindurch\n" \
	+ "  Wer eine Granate landen sieht, sucht von selbst Deckung\n" \
	+ "  Rechtsklick auf Gegner: Feuer auf diesen Trupp konzentrieren\n" \
	+ "  H: Feuer halten ein/aus (zum Anschleichen)\n" \
	+ "\n" \
	+ "Test\n" \
	+ "  Strg + Linksklick auf Baum/Zaun: umwerfen\n" \
	+ "  F8: Nebel des Krieges aus/an (nur Debug)\n" \
	+ "  F7: Testmap (Sandbox) öffnen bzw. zur Hauptkarte zurück\n" \
	+ "  F6: zur nächsten Wetterlage wechseln (nur Debug)\n" \
	+ "  F5: zur nächsten Tageszeit wechseln (nur Debug)\n" \
	+ "  F1: diese Hilfe ein-/ausblenden"


## Setzt den Hilfetext in das Label des Panels.
func _ready() -> void:
	var label: Label = null
	for child in get_children():
		if child is Label:
			label = child
			break
	if label == null:
		label = Label.new()
		add_child(label)
	label.text = HELP_TEXT


## Schaltet die Sichtbarkeit bei der Aktion "toggle_help" um.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		visible = not visible
		get_viewport().set_input_as_handled()
