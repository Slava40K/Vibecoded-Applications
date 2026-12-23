# Changelog

Alle Änderungen, die auf GitHub gepusht werden, neueste zuerst.

## 23.12.2026: Tageszeiten

Jeder Kartenstart würfelt jetzt zum Wetter auch die Tageszeit. Spielregeln sind unverändert: Die Tageszeit ändert weder Sicht noch Trefferchancen.

- Vier Tageszeiten, alle gleich häufig: Morgen (tiefe Sonne im Osten, blasses Licht, Bodendunst), Mittag (hohe Sonne im Süden, fast weißes Licht, kurze Schatten), später Nachmittag (der bisherige Stand) und Abend (Sonne tief im Westen, oranges Licht, lange Schatten, Abendrot am Himmel).
- Die Tageszeit stellt die Sonne: Stand, Farbe, Stärke. Schatten und Himmel folgen von selbst, weil der Himmel aus dem Sonnenstand gerechnet wird. Dunst und Aufhelllicht des Wetters werden passend gefärbt; am Morgen und am Abend ist das Bild heller belichtet, damit das Gefecht lesbar bleibt.
- Tageszeit und Wetter würfeln unabhängig: Jede Tageszeit kommt mit jedem Wetter vor. Auch die Sonne steht bei jedem Start etwas anders (±10° in der Himmelsrichtung).
- Die Tageszeit bleibt während der Runde stehen, die Sonne wandert nicht.
- Taste F5 (nur Debug) wechselt zur nächsten Tageszeit; die Sonne wandert in 4 Sekunden dorthin.
- Für Messläufe und Vergleichsbilder lässt sich die Tageszeit am Knoten `Daytime` der Karte festlegen (`start_time`, `fixed_seed`).
- Das Schachbrettmuster, das der Boden bei tiefer Sonne zeigte, ist behoben: Im Dunkeln gibt es feinere Lichtstufen. Der späte Nachmittag sieht aus wie vorher (nachgemessen).
- Noch offen: keine Nacht, keine wandernde Sonne. Unter geschlossener Wolkendecke trifft am Abend weiter oranges Sonnenlicht auf Hauswände. Auf einer echten Grafikkarte ist nichts gemessen. Einzelheiten stehen in `HANDOFF.md`, Abschnitt „Tageszeiten“.

## 23.12.2026: Dynamisches Wetter mit leichtem Regen

Jeder Kartenstart hat jetzt sein eigenes Wetter, und im Lauf der Runde ändert es sich langsam. Spielregeln sind unverändert: Das Wetter ändert weder Sicht noch Trefferchancen.

- Sechs Wetterlagen: heiter, aufgelockert, bedeckt, trüb mit Bodennebel, leichter Regen, düster. Beim Start wird eine gewürfelt (aufgelockert am häufigsten, Regen in rund jedem sechsten Spiel).
- Dieselbe Wetterlage sieht nie zweimal gleich aus: Bewölkung, Dunst, Windrichtung, Windstärke und das Wolkenbild streuen bei jedem Start.
- Nach 4 bis 9 Minuten geht das Wetter in zweieinhalb Minuten weich in eine passende Nachbarlage über. Auf heiteres Wetter folgt nie direkt Regen.
- Leichter Regen: fallende Tropfen, die mit dem Wind treiben, unter geschlossener grauer Decke. Boden, Häuser, Soldaten und Panzer werden in gut einer Minute nass und dunkel, auf den Wegen stehen mehr Pfützen. Nach dem Regen trocknet alles in rund 7 Minuten ab.
- Taste F6 (nur Debug) wechselt sofort zur nächsten Wetterlage.
- Für Messläufe und Vergleichsbilder lässt sich das Wetter am Knoten `Weather` der Karte festlegen (`start_weather`, `fixed_seed`, `changes_during_match`).
- Der Regen hat noch keinen Klang und keine Spritzer am Boden. Was er auf einer echten Grafikkarte kostet, ist nicht gemessen. Einzelheiten stehen in `HANDOFF.md`, Abschnitt „Wetter“.

## 23.12.2026: Realistischer Himmel

Der beige Farbverlauf am Himmel ist durch einen gerechneten Himmel ersetzt. Spielregeln sind unverändert. Die normale Spielsicht von oben ist so hell und kontrastreich wie vorher (nach der Grauschleier-Korrektur gemessen, Abweichung unter 5 %).

- Blauer Himmel mit hellem Dunst am Horizont; bei tiefer Sonne wird er von selbst gelb und rot. Die Sonne ist als Scheibe zu sehen.
- Haufenwolken mit Tiefe: helle Sonnenseiten, graue Unterseiten, leuchtende Ränder gegen die Sonne. Dazu Schleierwolken in großer Höhe. Beim Schwenken über die Karte verschieben sich die Wolken wie echte.
- Fernes Gelände geht in die Farbe des Horizonts über. Pfützen spiegeln den Himmel.
- Vier Stimmungen liegen bereit: aufgelockert (Vorgabe), heiter, bedeckt, düster. Der Himmel kann weich von einer zur anderen überblenden; das spätere Wetter braucht dafür nur `SkyDirector.transition_to`.
- Wolken und Wolkenschatten ziehen mit demselben Wind. Die Schatten am Boden ziehen dadurch schneller als bisher (3,0 statt 1,6 m/s) und folgen der Bewölkung: unter bedecktem Himmel liegt fast alles im Schatten.
- Alle Karten und Vorschauszenen teilen sich einen Himmel (`scenes/environment/sky.tscn`).
- Schaut die Kamera nach unten, kostet der Himmel keine Rechenzeit. Beim flachen Blick zum Horizont rechnet er mit; auf einer echten Grafikkarte ist das nicht gemessen. Einzelheiten und Stellschrauben stehen in `HANDOFF.md`, Abschnitt „Himmel“.

## 23.12.2026: Grauschleier im Licht behoben

- Im Wolkenschatten und in den Schatten wirkte das Bild flach und grau. Die Aufhellung dunkler Stellen hatte dunkle und mittlere Töne auf fast denselben Wert gehoben. Jetzt bleibt der Kontrast erhalten, und Gräben und Hausinneres bleiben erkennbar (`post_grade.gdshader`).

## 23.12.2026: Feldquartier zur Festung ausgebaut

- Das Feldquartier ist 44 × 34 m groß (vorher 27 × 18 m). Das Haus ist 24 m lang und hat zwei Seitenflügel.
- Zwei Panzerabwehrkanonen stehen erhöht an den vorderen Ecken und drehen sich um 360°. Die Kanoniere laufen beim Drehen mit. Vorher schwenkte die einzige Kanone nur rund 30° zu jeder Seite.
- Sechs MGs (zwei im Dach, vier am Wall) und 24 Mann Besatzung, vorher zwei MGs und 8 Mann.
- Stacheldraht um den ganzen Sandsackring, Eingang hinten (`BarbedWire`). Soldaten kommen nicht hindurch. Panzer walzen ihn nieder, Granaten und Pioniere (Taste N) reißen Lücken.
- Eingenommen wird das Feldquartier nur noch innerhalb des Stacheldrahts, nicht mehr im Umkreis von 20 m.
- Hilfetext, README und Dokumentation angepasst; Tests für Grundriss, Geschütze, Draht und Wege angepasst und ergänzt.

## 23.12.2026: Gräben und Hausinneres heller

- Dunkle Stellen in Gräben und Häusern sind nicht mehr schwarz: Bretterwände, Balken, Schutt und Soldaten bleiben im Schatten erkennbar. Ursache war vor allem die Farbkorrektur, die dunkle Töne ganz auf Schwarz abschnitt (`post_grade.gdshader`). Neuer Regler dafür: `shadow_gain` am Knoten PostFX/Grade.
- Mehr Umgebungslicht von unten und schwächere Eckenverdunkelung (`world_environment.tres`), hellere Grabenwände (`terrain.gdshader`) und helleres verkohltes Holz (`prop_materials.gd`).

## 23.12.2026: Licht und Shader

Das Bild bekommt warmes Seitenlicht, sichtbare Schatten an Soldaten und Zäunen, einen ruhigeren Boden und ziehende Wolkenschatten. Spielregeln sind unverändert.

- Die Sonne steht jetzt im Südwesten und tiefer. Schatten liegen seitlich im Bild statt hinter den Häusern. Das Sonnenlicht ist wärmer, die Schatten sind kühler, die Farben etwas kräftiger.
- Soldaten, Zäune und Sandsäcke werfen einen sichtbaren Schatten. Vorher ging er verloren, weil die Schatten fest 250 m weit reichten. Jetzt folgt die Schattenweite dem Zoom der Kamera (60 bis 300 m), und die Kante ist scharf.
- Dadurch wird das Bild nah und mittel herangezoomt billiger: im Dorfblick 1462 statt 2425 Draw-Calls und 1,5 statt 3,3 Mio. Dreiecke. Ganz herausgezoomt sind es mehr als vorher (2111 statt 1520 Draw-Calls).
- Der Boden ist weniger körnig, hat große helle und dunkle Felder und ein feines Relief, das auf den Sonnenstand reagiert. In der Ferne sind die Pixel feiner.
- Große Wolkenschatten ziehen langsam über die Karte und dunkeln Boden, Häuser, Bäume und Soldaten gemeinsam ab.
- Alle Karten und Vorschauszenen teilen sich eine Sonne (`scenes/environment/sun.tscn`).
- Auf einer echten Grafikkarte ist die Bildrate nicht gemessen. Einzelheiten und Stellschrauben stehen in `HANDOFF.md`, Abschnitt „Licht und Shader“.

## 22.12.2026: Leistung

Das Spiel rechnet je Bild etwa halb so lange wie vorher, und die großen Ruckler sind weg. Spielregeln sind unverändert.

Gemessen ohne Fenster mit 104 Soldaten und 4 Panzern, alter und neuer Stand gleichzeitig nebeneinander:

| Lage | vorher | nachher |
|---|---|---|
| Rundenbeginn | 11,5 ms je Bild | 3,1 ms |
| stehende Truppen | 22,5 ms | 6,9 ms |
| Marsch | 23,8 ms | 11,4 ms |
| Gefecht | 21,0 ms | 12,0 ms |
| Gefecht, längstes Bild | 151 ms | 60 ms |
| umstürzende Bäume, längstes Bild | 253 ms | 77 ms |

- Grafik: Der Grabenausbau (Bretter, Sandsäcke, Draht) wird je 50-m-Kachel gezeichnet statt immer für die ganze Karte. Mit Blick aufs Dorf sind es 3,6 statt 14,0 Mio. Dreiecke je Bild. Das Bild ist dasselbe.
- Fällt ein Baum oder Zaun, liest die Wegfindung nur noch die Umgebung neu ein statt die ganze Karte, und die Soldaten rechnen ihre Wege danach verteilt über mehrere Bilder neu.
- Soldaten halten über ein Raster Abstand statt durch Vergleich mit allen anderen. Wer steht, spart den Bewegungsschritt. Wer nicht im Bild ist, wird seltener animiert.
- Das Sichtsystem überspringt Ziele außer Reichweite, Nebel und Icons holen die Lagebilder einmal je Bild.
- Die Geländehöhe wird über das Kachelverzeichnis gefunden. Das beschleunigt Bodenbewuchs und Kamera.
- Das Verstärkungsmenü frischt zehnmal je Sekunde auf statt in jedem Bild. Seine Zahlen laufen deshalb in Zehntelsekunden weiter.
- Neu: Messlauf `tests/perf/perf_bench.tscn` mit Anleitung in `tests/perf/README.md`, 18 neue Tests.
- Nicht gemessen ist, wie viele Bilder je Sekunde eine echte Grafikkarte jetzt schafft. Offene Möglichkeiten, vor allem bei den Schatten, stehen in `HANDOFF.md`.

## 22.12.2026: Clean-up des Repositorys

Am Spiel ändert sich nichts. Entfernt ist nur, was nicht mehr gebraucht wird (568 Dateien aus Sicherungen und Altlasten, dazu alte Tests und Dokumente).

- Sicherungs- und Transferordner (`_transfer/`, `_backup_grafik/`, `_backup_vor_refactoring/`, der entfernte Wind-Platzhalter) sind gelöscht und stehen jetzt in `.gitignore`. Das sind rund 84 MB.
- Tote Dateien entfernt: drei alte Geländekacheln, der alte Boden-Shader mit seinen drei Materialien, drei leere Stummel im alten Szenen-Generator.
- Der Baustein `trench.tscn` ist entfernt. Schützengräben entstehen schon länger im Gelände.
- Alte Rauchtests (`tests/smoke_legacy/`) und die QA-Dokumente vom 19. und 20.12. (`tests/BERICHT_SCHRITT3.md`, `docs/QA_AUFTRAG_TESTLUECKEN.md`) sind entfernt.
- Die Kartenvorschau `vorschau.png` wird nicht mehr eingecheckt, der Kartengenerator schreibt sie weiter lokal.
- 19 Funktionen ohne Aufrufer sind aus dem Spielcode entfernt (Liste in `HANDOFF.md`).
- `README.md`, `HANDOFF.md` und `GRAFIK_UPDATE.md` sind von veralteten Stellen befreit.

## 22.12.2026: Feldquartier als einzige Siegbedingung, faire Lage

- Die Einnahme des gegnerischen Feldquartiers ist jetzt die einzige Siegbedingung. Wer alle Einheiten verliert, ist nicht mehr sofort besiegt, sondern sammelt weiter Punkte und kann Verstärkung anfordern. Nur auf Karten ohne Feldquartier endet die Runde weiter durch Vernichtung.
- Das feindliche Feldquartier steht jetzt im Nordwesten bei (−100; −450) statt (100; −450), das eigene bleibt im Südosten bei (100; 450). Beide liegen spiegelbildlich zur Kartenmitte, so wie die Flaggen A und C. Der Weg von der nächsten Flagge zum Feldquartier ist damit für beide Seiten fast gleich lang (453 m und 465 m, vorher 289 m und 465 m). Karte neu gebaut.
- Die Punkteregel mit 1000 Punkten, die Anzeige „0/1000“ und ihre Leiste sind seit PR 20 entfernt. Zusätzlich erscheint der Balken unter den Feldquartier-Zeilen nur noch, solange eine Einnahme läuft oder zurückgeht.
- Hilfe (F1) angepasst.
- Tests: neuer Test für gleich lange Wege beider Seiten, Einnahme auf der echten Karte jetzt mit echten Soldaten, Tests für Vernichtung und Balken in `test_field_hq` angepasst.

## 22.12.2026: Explosionen, Verwundete, Sanitätstrupp, Icon-Farben

Setzt auf dem Stand mit dem Feldquartier als Siegbedingung auf. Schwer Verwundete zählen dort weder als Angreifer noch als Verteidiger.

### Icon-Farben nach Seite (22.12.2026)

- Icons eigener Trupps, Panzer und einzeln befehligter Soldaten sind immer blass blau, gegnerische immer blass rot. Vorher waren sie grau und halb durchsichtig.
- Ausgewählte eigene Einheiten bekommen eine kräftige weiße Umrandung um ihr Icon, die Farbe bleibt gleich. Sind nur einzelne Soldaten eines Trupps ausgewählt, ist die Umrandung dünn.
- Die Zeichen in Truppleiste und Befehlsleiste sind ebenfalls blass blau.
- Tests: neue Suite `test_icon_colors`, `test_hud_pictograms` erweitert, `test_controls_and_hud` und `test_tank_map_icons` angepasst.

### Sanitätstrupp, Rauchgranaten und Verwundeten-Markierung (22.12.2026)

- Neuer Trupp im Verstärkungsmenü: Sanitätstrupp, 110 Punkte, vier Mann (Truppführer und drei Sanitäter mit Rotkreuz-Armbinde), für beide Parteien, mit eigenem Icon.
- Sanitäter finden schwer Verwundete der eigenen Seite im Umkreis von 40 m von selbst, rennen hin und versorgen sie in 6 Sekunden. Währenddessen steht die Blutung. Der Verwundete steht danach leicht verwundet wieder auf, der Sanitäter kehrt auf seinen Posten zurück. Befehle des Spielers gehen vor; nach „Halt“ bleibt er 10 Sekunden stehen.
- Rauchgranaten: zwei je Mann im Sanitätstrupp, Taste F oder neuer Knopf in der Befehlsleiste, dann Linksklick. Die Wolke (6,5 m Radius, 40 s) sperrt Soldaten und Panzern beider Seiten die Sicht. Kugeln fliegen hindurch, Schaden macht sie nicht.
- Kleines Zeichen über dem Kopf schwer verwundeter eigener Soldaten (weißes Kreuz auf Rot). Der Ring zeigt die Zeit bis zum Verbluten und ist grün, wenn ein Sanitäter kommt.
- Verstärkungsmenü kompakter, damit es mit dem neuen Trupp nicht über die Befehlsleiste ragt.
- Tests: neue Suiten `test_medic_squad` und `test_smoke_grenades`, `test_hud_layout` erweitert.

### Schwer verwundete Soldaten (22.12.2026)

- Ein Treffer, der bisher sofort getötet hätte, verwundet mit 33 % Chance nur schwer (`SoldierHealth.DOWNED_CHANCE`).
- Schwer Verwundete bleiben liegen, winden sich vor Schmerzen, halten sich die Wunde und verbluten nach 90 Sekunden (`SoldierHealth.BLEED_OUT_TIME`). Die Waffe liegt neben ihnen. Kurz vor dem Tod bewegen sie sich nur noch schwach.
- Sie zählen nicht zur Truppstärke, nehmen keine Befehle an und werden nicht beschossen. Explosionen und Panzergranaten können sie töten.
- Leichte Wunden (langsamer, ungenauer) bleiben wie bisher.
- Anschluss für Sanitäter: `Soldier.treat()`, Gruppe `downed_soldiers`, Signal `GameEvents.soldier_downed`.
- Tests: neue Suiten `test_wounded_soldiers` und `test_wounded_pose`, `test_soldier_health` und `test_field_hq` erweitert (Verwundete am Feldquartier).

### Explosionen zerreißen Soldaten (22.12.2026)

- Eine Explosion bis 1 m vom Körper tötet immer und reißt ein bis drei Körperteile ab, mindestens einen Arm oder ein Bein. Die Blutlache ist doppelt so breit wie sonst.
- Trifft eine Panzergranate einen Soldaten direkt, zerreißt der Körper in Kopf, Arme, Beine, Rumpf und Becken. Sprenggranaten explodieren am Körper, panzerbrechende fliegen weiter. Eigene Soldaten in der Schussbahn werden nicht getroffen.
- Artillerie gibt es noch nicht; die Regel gilt für spätere Artilleriegeschosse mit.
- Tests: neue Suite `test_dismemberment`, beide Suiten `test_grenades` angepasst.
