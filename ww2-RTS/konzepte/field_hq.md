# Konzept: Field HQ (Feldquartier) als neue Siegbedingung

Stand: 22.12.2026, erste Fassung. Status: **Entwurf, erste Stufe umgesetzt** (siehe „Stand der Umsetzung“). Dieses Dokument enthält keinen Spielcode. Codeausschnitte sind Vorschläge für Schnittstellen.

Grundlage ist der Stand auf `main` vom 22.12.2026 (nach PR #18): `scripts/objectives/conquest_rules.gd`, `scripts/objectives/capture_point.gd`, `scripts/objectives/reinforcement_manager.gd`, `scripts/core/game_setup.gd`, `scripts/ui/objective_hud.gd` sowie `docs/KARTENFORMAT.md` und `tools/map_builder`.

Kennzeichnung im Text:
- **Entscheidung des Nutzers:** so festgelegt, nicht mehr zur Diskussion.
- **Vorschlag:** Empfehlung, die der Nutzer noch bestätigen soll.
- **Offen:** muss vor oder während der Umsetzung geklärt werden (Abschnitt 9).

Alle Zahlen sind Platzhalter für das spätere Balancing.

## Stand der Umsetzung (22.12.2026)

Die erste spielbare Fassung ist umgesetzt: Schritte 1 bis 5 der Reihenfolge in Abschnitt 8.4, mit Platzhalter-Optik. Der Rest dieses Dokuments beschreibt weiter den Entwurf; wo die Umsetzung davon abweicht, steht es hier.

- **Entscheidung des Nutzers (22.12.2026): Die Siegpunkte sind komplett entfernt** (Frage 1). Es gibt nur noch die Punkte für Verstärkung. Das gilt für alle Karten, auch ohne Feldquartier; dort endet die Runde nur durch Vernichtung. Die Aussagen in den Abschnitten 3 und 8.3, alte Karten behielten den Punktesieg, gelten damit nicht mehr.
- **Auftrag vom 22.12.2026: Die Einnahme des Feldquartiers ist die einzige Siegbedingung.** Vernichtung (Abschnitt 3.2) beendet die Runde nur noch auf Karten ohne Feldquartier.
- **Lage auf der Testkarte (22.12.2026):** `PlayerHQ` (100; 450), `EnemyHQ` (−100; −450), punktsymmetrisch zur Kartenmitte wie die Flaggen A und C. Vorher stand `EnemyHQ` bei (100; −450) und damit nur 289 m Laufweg von Flagge C, `PlayerHQ` aber 465 m von Flagge A. Jetzt sind es 453 m und 465 m.
- Umgesetzt: Einnahme durch Anwesenheit (Abschnitt 4), ein Punktestand mit Grundertrag und Vorsprungsbremse (Abschnitte 3 und 7), Besatzung und Sandsäcke als erste Stufe der Verteidigung (Abschnitt 5.2), Platzhalter-Optik mit dem Vertrag aus Abschnitt 8.2, Anzeige und Meldungen (Abschnitt 5.4), Marker `PlayerHQ` und `EnemyHQ` auf der Testkarte, Gegner-KI (Abschnitt 6).
- Als Vorgabe übernommen, vom Nutzer noch zu bestätigen: alle Werte der Fragen 2, 3 und 7, die Besatzung als MG-Trupp, den der Spieler nicht steuern kann (Frage 5), gleichzeitiger Fall beider Feldquartiere als Unentschieden (Frage 4), Feldquartier immer angreifbar (Frage 6).
- **Entscheidung des Nutzers (22.12.2026): neue Optik und Befestigung.** Statt Zelt und Funkmast (Abschnitt 7.1) steht jetzt ein befestigtes Haus mit Fahne, Sandsackwällen, zwei MG-Nestern und einer Panzerabwehrkanone. Der Entwurf und der Stand stehen in Abschnitt 11. Damit sind Grafik (Schritt 6) und die Pak aus Schritt 7 umgesetzt.
- Noch nicht umgesetzt: MG-Nester als eigene feste Waffen (heute Stellungen für die MG-Schützen der Besatzung), Panzersperren, Marke am Bildschirmrand, Klänge, Zeitlimit (Frage 4), Balancing nach Testrunden (Schritt 8), Strategiekarte (Frage 8).
- Klassen, Verträge und Tests: `HANDOFF.md`, Abschnitt „Feldquartier als Siegbedingung“, und `docs/ARCHITEKTUR.md`.

## Inhalt

1. Kurzfassung
2. Ausgangslage im Code
3. Neue Siegbedingung
4. Das Field HQ
5. Verteidigung des HQ
6. Ausgleich bei großem Vorsprung
7. Optik
8. Architektur und Umsetzung
9. Offene Fragen
10. Risiken
11. Befestigtes Feldquartier (umgesetzt)

---

## 1. Kurzfassung

- **Kein Sieg mehr bei 1000 Punkten** (Entscheidung des Nutzers). Punkte laufen weiter, entscheiden die Runde aber nicht mehr.
- **Punkte:** Jede Seite bekommt pro Sekunde eine kleine Grundmenge. Jede gehaltene Flagge bringt zusätzlich einen Punkt pro Sekunde (Entscheidung des Nutzers).
- **Sieg durch das Field HQ:** Jede Seite hat ein Feldquartier. Wer das gegnerische HQ einnimmt, gewinnt (Entscheidung des Nutzers).
- **Einnahme statt Zerstörung** (Entscheidung des Nutzers). Das HQ fällt durch Anwesenheit, nicht durch Schaden.
- **Einnahme braucht Anwesenheit:** Ein Fortschrittsbalken steigt nur, solange Angreifer im Einnahmebereich stehen und keine Verteidiger dort sind. Verteidiger im Bereich halten den Balken an oder drehen ihn zurück.
- **Belagerung statt Handstreich** (Vorschlag): Die Einnahme dauert deutlich länger als bei einer Flagge, damit das HQ erst nach einer echten Belagerung fällt und nicht durch einen einzelnen durchgebrochenen Soldaten.
- **Feste Verteidigung auf der Karte:** MG-Nester, Panzerabwehrkanonen, Stacheldraht, Panzersperren und eine Besatzung. Ohne sie wäre ein früher Rush auf das HQ der einfachste Weg zum Sieg.
- **Warum überhaupt ein HQ:** Wenn Punkte nicht mehr gewinnen, braucht ein Spieler, der alle drei Flaggen hält, ein Ziel, auf das er hinarbeitet. Das HQ ist dieses Ziel. Die Flaggen werden zum Mittel: Sie bringen Punkte und damit Verstärkung für den Angriff auf das HQ.
- **Ausgleich:** Bei großem Vorsprung können die Flaggenpunkte langsamer laufen, damit die Gegenseite aufholen kann. Feintuning später.
- **Optik:** Stabszelt mit Dachfirst, Funkmast mit Antenne, Sandsackring. Deutsche Seite feldgrau mit Balkenkreuz-Standarte, sowjetische Seite mit roter Fahne und Stern und Tarnnetz. Über dem HQ ein großer Fortschrittsbalken, der bei der Einnahme die Farbe wechselt und gut von Weitem erkennbar ist.

---

## 2. Ausgangslage im Code

Heute gibt es zwei getrennte Punktesysteme:

| System | Klasse | Ertrag | Zweck |
|---|---|---|---|
| Siegpunkte | `ConquestRules` | 1 Punkt je Sekunde und gehaltener Flagge (`points_per_second`), kein Grundertrag | Sieg bei `score_to_win` = 1000 |
| Verstärkungspunkte | `ReinforcementManager` | 0,5 je Sekunde Grundertrag (`base_points_per_second`) plus 1,25 je Flagge (`points_per_flag`), höchstens 1000 | Trupps und Panzer anfordern |

Weitere Siegbedingung heute: Eine Seite ohne lebende Soldaten, ohne fahrbereiten Panzer und ohne Aussicht auf Verstärkung verliert sofort (`ConquestRules._check_elimination`, Grund `elimination`). Fallen beide zugleich, ist es unentschieden (`draw`).

Flaggen (`CapturePoint`) werden durch Anwesenheit erobert: Radius 15 m, 20 s mit einem Soldaten, bis zu 4 Soldaten beschleunigen, umkämpft heißt Stillstand. Diese Mechanik ist die Vorlage für das HQ.

Das HUD (`ObjectiveHud`) zeigt die Siegpunkte als Balken „x / 1000 Siegpunkte“. Die Hilfe (`HelpPanel`) nennt „1000 Siegpunkte gewinnen“. Beides muss mit der neuen Regel angepasst werden.

Feste MG-Nester und Panzerabwehrkanonen gibt es im Spiel noch nicht. Stacheldraht und Sandsäcke erzeugt der Kartengenerator bereits (`tools/map_builder/trenches.py`, `scripts/graphics/trench_props.gd`), Panzersperren noch nicht.

---

## 3. Neue Siegbedingung

### 3.1 Punkte

**Entscheidung des Nutzers:**
- Jede Seite bekommt pro Sekunde eine kleine Grundmenge Punkte, auch ohne Flagge.
- Jede gehaltene Flagge bringt zusätzlich **1 Punkt pro Sekunde**.
- Es gibt **keinen Sieg mehr bei 1000 Punkten**.

**Vorschlag, wofür die Punkte dann da sind:** Die Siegpunkte und die Verstärkungspunkte werden zu **einem** Punktestand zusammengelegt. Punkte sind dann die Währung für Verstärkung. Wer Flaggen hält, kann mehr Trupps und Panzer anfordern und hat damit die Mittel für den Angriff auf das gegnerische HQ. So haben Flaggen weiterhin einen klaren Wert, obwohl sie nicht mehr direkt gewinnen.

Vorschlag für die Startwerte:

| Wert | Vorschlag | Heute |
|---|---|---|
| Grundertrag je Sekunde | 0,5 | 0,5 (Verstärkung) / 0 (Sieg) |
| Ertrag je Flagge und Sekunde | 1,0 | 1,25 (Verstärkung) / 1,0 (Sieg) |
| Höchststand | 1000 (Deckel, kein Sieg) | 1000 |

Wenn der Nutzer die beiden Systeme getrennt lassen möchte, bleibt der Siegpunktestand als reine Anzeige der Lage und als Entscheidung bei Zeitablauf (Abschnitt 3.3). Das ist Frage 1 in Abschnitt 9.

### 3.2 Wie eine Runde endet

| Ende | Bedingung | Status |
|---|---|---|
| Sieg durch HQ | Eine Seite nimmt das HQ der Gegenseite ein | Entscheidung des Nutzers |
| Sieg durch Vernichtung | Gegenseite hat keine Soldaten, keine Panzer und keine Verstärkung mehr | Nur auf Karten ohne Feldquartier (Auftrag vom 22.12.2026) |
| Unentschieden | Beide Feldquartiere fallen zugleich; auf Karten ohne Feldquartier: beide Seiten zugleich vernichtet | umgesetzt |
| Kein Sieg durch Punkte | Punktestand erreicht 1000 | Entscheidung des Nutzers: entfällt |

### 3.3 Zeitlimit und Gleichstand

Ohne Punktesieg kann eine Runde theoretisch endlos laufen, wenn beide HQs gut verteidigt sind. **Offen:** Soll es ein Zeitlimit geben? Vorschlag, falls ja: nach z. B. 45 Minuten gewinnt, wer mehr Punkte gesammelt hat (über die ganze Runde gezählt, nicht der aktuelle Kontostand, der durch Ausgaben sinkt). Bei gleicher Summe unentschieden. Siehe Frage 4 in Abschnitt 9.

---

## 4. Das Field HQ

### 4.1 Grundregel

**Entscheidung des Nutzers:** Jede Seite hat genau ein Feldquartier. Es fällt durch **Einnahme**, nicht durch Zerstörung. Wer das gegnerische HQ einnimmt, gewinnt die Runde sofort.

Das HQ ist kein Ziel für Granaten oder Panzergranaten. Beschuss kann Verteidiger töten und Stellungen beschädigen, das HQ selbst hat aber keine Trefferpunkte.

### 4.2 Einnahme durch Anwesenheit

Der Einnahmebereich ist ein Kreis um das Zelt (Vorschlag: 20 m Radius, etwas größer als bei Flaggen, weil der Sandsackring Platz braucht). Gezählt werden wie bei Flaggen lebende Soldaten im Kreis mit höchstens 6 m Höhenunterschied.

Der Fortschritt läuft von 0 (sicher) bis 1 (eingenommen). Mehrmals pro Sekunde wird geprüft:

| Lage im Einnahmebereich | Wirkung auf den Fortschritt |
|---|---|
| Nur Angreifer | steigt |
| Angreifer und Verteidiger | steht still (umkämpft) |
| Nur Verteidiger | sinkt zurück |
| Niemand | **Vorschlag:** sinkt langsam zurück (halbe Geschwindigkeit) |

Der Unterschied zur Flagge: Bei einer Flagge bleibt der Fortschritt ohne Anwesende stehen. Beim HQ soll er langsam zurückgehen. Sonst könnte ein Angreifer den Balken in mehreren kurzen Vorstößen Stück für Stück füllen, ohne das HQ je zu halten. Das widerspricht dem Gedanken der Belagerung.

**Vorschlag zur Geschwindigkeit:**
- Mit einem Angreifer dauert die Einnahme von 0 bis 1 **90 Sekunden** (Flagge: 20 s).
- Mehr Angreifer beschleunigen, wie bei Flaggen bis höchstens 4 Soldaten mit je +25 %. Mit 4 Angreifern sind es dann etwa 51 Sekunden.
- Verteidiger allein drehen den Balken doppelt so schnell zurück, wie er steigt.
- Panzer zählen nicht als Anwesende (wie heute bei Flaggen). Infanterie muss hinein.

So reicht ein einzelner durchgebrochener Soldat nicht. Ein Angriff muss die Verteidigung ausschalten und den Bereich über eine Minute lang halten.

### 4.3 Nur eine Richtung

Anders als eine Flagge wechselt das HQ nie den Besitzer. Es gibt nur „gehört der eigenen Seite, Fortschritt x“ und „eingenommen, Runde vorbei“. Die eigene Seite kann ihr HQ nicht „erobern“, sie kann nur den Fortschritt des Gegners zurückdrehen.

### 4.4 Meldungen

- Sobald der Fortschritt über 0 steigt: Meldung „Unser Feldquartier wird angegriffen!“ (Text und Funkspruch, Ton über `GameEvents`) und eine Markierung auf dem Bildschirmrand, wenn das HQ nicht im Bild ist.
- Bei 50 % und bei 75 %: erneute, dringlichere Meldung.
- Für den Angreifer entsprechend „Wir nehmen das feindliche Feldquartier ein.“

### 4.5 Lage auf der Karte

Jedes HQ steht hinter der eigenen Startzone, weit weg von den Flaggen. Der Weg vom gegnerischen Startpunkt zum HQ führt durch die Flaggenzone oder an ihr vorbei. Die Kartengenerierung bekommt dafür neue Marker (Abschnitt 8.3).

**Vorschlag (optional, später):** Das HQ wird erst angreifbar, wenn der Angreifer mindestens eine Flagge hält. Das verhindert, dass ein Spieler die Flaggen ganz ignoriert und alles auf das HQ wirft. Wenn die Verteidigung stark genug ist, ist diese Regel nicht nötig. Siehe Frage 6.

---

## 5. Verteidigung des HQ

**Begründung:** Ohne Verteidigung wäre ein Rush auf das HQ in den ersten Minuten der schnellste Sieg, bevor die Gegenseite überhaupt Verstärkung angefordert hat. Die feste Verteidigung soll einen Angreifer mit wenigen Trupps zuverlässig aufhalten und erst einen vorbereiteten Angriff mit Unterstützung (Panzer, Granaten, Rauch, mehrere Trupps) durchlassen.

Die Verteidigung steht von Anfang an auf der Karte und wird nicht mit Punkten gekauft.

| Element | Aufgabe | Vorschlag Anzahl | Im Spiel heute |
|---|---|---|---|
| MG-Nester | Infanterie auf den Zugängen niederhalten | 2, mit überlappenden Schussfeldern | neu |
| Panzerabwehrkanonen (deutsch: 3,7 cm oder 5 cm Pak, sowjetisch: 45 mm M1937) | Panzer an den Zufahrten stoppen | 1–2 | neu |
| Stacheldraht | Infanterie in die Schussfelder der MGs lenken | Gürtel mit Lücken an den Wegen | vorhanden im Generator |
| Panzersperren (Tschechenigel) | Panzer von der direkten Zufahrt abhalten, auf die Pak lenken | Reihe an den Zufahrten | neu |
| Sandsackring | Deckung für die Besatzung rund um das Zelt | 1 Ring | vorhanden (wie an Flaggen) |
| Besatzung | Hält den Einnahmebereich und bedient MG und Pak | 1 Trupp, der nicht verstärkt werden muss | Trupps vorhanden, Verhalten neu |

### 5.1 Verhalten der Verteidigung

- **MG-Nester und Pak** sind fest eingebaute Waffen mit eigener Bedienung (2 Mann). Sie drehen sich in einem begrenzten Schusswinkel, sie bewegen sich nicht. Fällt die Bedienung, schweigt die Waffe. **Vorschlag:** Ein eigener Trupp, der in die Nähe kommt, kann eine verwaiste Waffe wieder besetzen (auch der Angreifer, wenn er die Stellung erobert).
- **Besatzung:** ein Trupp, der beim HQ bleibt und nicht vom Spieler weggeschickt werden kann (Vorschlag), damit die Verteidigung nicht für einen eigenen Angriff abgezogen wird. Fällt die Besatzung, kommt sie nicht automatisch wieder. Der Spieler muss mit eigenen Trupps nachrücken.
- **Die KI** (`EnemyCommander`) bekommt eine neue Aufgabe: Wenn ihr HQ angegriffen wird, schickt sie die nächsten freien Trupps zurück. Wenn sie stark genug ist, greift sie das HQ des Spielers an.

### 5.2 Erste Stufe ohne neue Waffen

Falls MG-Nester und Pak als eigene Einheiten zu groß für den ersten Schritt sind, reicht für die erste spielbare Fassung:
- ein Besatzungstrupp mit MG (vorhandener Trupptyp) in Grabenstellung am HQ,
- Stacheldraht und Sandsäcke aus dem Generator,
- Panzersperren als einfache, unzerstörbare Hindernisse.

MG-Nester und Pak kommen dann im zweiten Schritt.

---

## 6. Ausgleich bei großem Vorsprung

Wer alle Flaggen hält, bekommt mehr Punkte, kauft mehr Verstärkung, hält die Flaggen leichter und so weiter. Damit die Gegenseite eine Chance zum Aufholen hat, kann der Flaggenertrag bei großem Vorsprung gebremst werden.

**Vorschlag:**
- Maßgeblich ist der Unterschied der Punkte, die beide Seiten seit Rundenbeginn insgesamt verdient haben.
- Bis zu einem Vorsprung von 150 Punkten gibt es keine Bremse.
- Darüber sinkt der Flaggenertrag der führenden Seite stufenlos, bei 400 Punkten Vorsprung auf die Hälfte. Weiter sinkt er nicht.
- Der Grundertrag wird nie gebremst.
- Die zurückliegende Seite bekommt keinen Bonus, damit Zurückfallen kein Vorteil wird.

Die genauen Werte stimmen wir nach den ersten Testrunden ab (Entscheidung des Nutzers: Feintuning später). Technisch ist das eine austauschbare Regel (Abschnitt 8.1), so dass man sie auch ganz abschalten kann.

---

## 7. Optik

### 7.1 Aufbau

Das Feldquartier besteht aus:
- **Stabszelt** mit deutlichem **Dachfirst**, groß genug, dass es von Weitem als wichtigstes Gebäude erkennbar ist.
- **Funkmast mit Antenne** neben dem Zelt, deutlich höher als das Zelt. Er ist das Erkennungsmerkmal aus der Ferne.
- **Sandsackring** um Zelt und Mast, mit Lücken als Zugängen.
- Kleinteile: Kartentisch, Kisten, Feldtelefon-Kabel, Kanister.

### 7.2 Unterschiede der Seiten

| | Deutsch | Sowjetisch |
|---|---|---|
| Zelt | feldgrau | olivgrün, mit Tarnnetz über dem Zelt |
| Kennzeichen | Standarte mit Balkenkreuz | rote Fahne mit Stern |
| Funkgerät | Tornisterfunkgerät auf Kiste | Funkgerät auf Kiste |

Grundsatz wie im übrigen Spiel: historisch plausibel, nicht jedes Detail erzwingen. Es werden keine verbotenen Symbole verwendet, die Balkenkreuz-Standarte ist das militärische Hoheitszeichen.

### 7.3 Fortschrittsbalken

- Ein großer Balken schwebt über dem HQ, als Billboard immer zur Kamera gedreht und in fester Bildschirmgröße, damit er auch bei weit herausgezoomter Kamera lesbar bleibt.
- Er ist nur sichtbar, wenn der Fortschritt über 0 liegt.
- Die Füllung hat die Farbe des Angreifers (feldgrau oder rot), der Hintergrund die des Verteidigers. Je weiter die Einnahme, desto mehr wechselt die Farbe des Balkens zur Farbe des Angreifers.
- Umkämpft: Der Balken blinkt langsam.
- Sinkt der Fortschritt, läuft die Füllung sichtbar zurück.
- Zusätzlich im HUD oben in der Mitte: ein kleiner Balken je HQ unter den Flaggen, damit man den Stand auch sieht, wenn das HQ nicht im Bild ist.

Zuständig für Modelle und Balkenoptik ist der Grafik-Agent („Graphics-Modelling“), wie bei der Flagge über eine eigene Szene mit festen Methoden (Abschnitt 8.2).

---

## 8. Architektur und Umsetzung

Es gelten die Vorgaben aus `HANDOFF.md`: Godot 4.8, GDScript mit Typangaben, objektorientiert mit GoF-Entwurfsmustern, Doc-Kommentare an allem, lose Kopplung über Signale, Karten nur über den Kartengenerator.

### 8.1 Neue und geänderte Klassen

| Klasse | Art | Aufgabe | Muster |
|---|---|---|---|
| `FieldHQ` (neu, `scripts/objectives/field_hq.gd`) | `Node3D` | Einnahmebereich, Fortschritt, Signale `progress_changed`, `contested_changed`, `captured` | Observer |
| `CaptureCounter` (neu, herausgelöst aus `CapturePoint`) | `RefCounted` | Zählt Soldaten je Partei im Radius. Wird von `CapturePoint` und `FieldHQ` gemeinsam benutzt | Extract Class |
| `ScoreIncomeRule` (neu) | `RefCounted` | Berechnet den Ertrag je Sekunde einer Seite (Grundertrag, Flaggen, Ausgleich) | Strategy |
| `ConquestRules` (geändert) | `Node` | Kein Sieg mehr bei `score_to_win`. Hört auf `FieldHQ.captured` und beendet die Runde mit Grund `hq_captured`. Vernichtung bleibt | Observer |
| `ReinforcementManager` (geändert) | `Node` | Bezieht seinen Ertrag aus `ScoreIncomeRule`, falls die Punkte zusammengelegt werden | Strategy |
| `HQDefenseBuilder` (neu) | `RefCounted` | Stellt MG-Nester, Pak und Besatzung an den Markern auf | Builder |
| `FixedWeapon` (neu, zweiter Schritt) | `Node3D` | MG-Nest oder Pak mit Bedienung und Schusswinkel | Template Method für MG und Pak |
| `ObjectiveHud`, `HelpPanel` (geändert) | UI | Anzeige ohne „x / 1000“, HQ-Balken, neuer Hilfetext | |
| `EnemyCommander` (geändert) | KI | Aufgaben „HQ verteidigen“ und „HQ angreifen“ | State |

Skizze der Schnittstelle von `FieldHQ`:

```gdscript
class_name FieldHQ
extends Node3D

signal progress_changed(progress: float)
signal contested_changed(contested: bool)
signal captured(by_faction: Faction.Id)

@export var faction: Faction.Id
@export var radius: float = 20.0
@export var capture_time: float = 90.0
@export var defender_recovery_factor: float = 2.0
@export var empty_decay_factor: float = 0.5

func get_progress() -> float: ...
func is_contested() -> bool: ...
func set_present(defenders: int, attackers: int) -> void: ...  # für Tests
func advance(seconds: float) -> void: ...                     # für Tests
```

`GameEvents` bekommt die Signale `hq_attacked(faction)` und `hq_captured(faction)`, damit Ton, KI und HUD lose gekoppelt bleiben.

### 8.2 Schnittstelle zur Optik

Wie bei der Flagge (`CapturePoint.VISUAL_SCENE`) lädt `FieldHQ` eine Szene `res://scenes/objectives/field_hq.tscn` vom Grafik-Agenten mit den Methoden:
- `set_faction(faction: int)`
- `set_progress(progress: float, attacker: int)`
- `set_contested(contested: bool)`

Fehlt die Szene, zeigt `FieldHQ` einen Platzhalter (Würfel als Zelt, Stab als Mast, Balken als `Label3D` oder `Sprite3D`).

### 8.3 Karte

Neue Marker im Kartenformat (`docs/KARTENFORMAT.md`, `tools/map_builder`, `tools/scene_gen`):
- `PlayerHQ`, `EnemyHQ`: Lage und Blickrichtung des Zelts.
- `PlayerHQMG<n>`, `EnemyHQMG<n>`: MG-Nester.
- `PlayerHQAT<n>`, `EnemyHQAT<n>`: Panzerabwehrkanonen.
- Neue Linienart für Panzersperren in der Skizzenlegende, analog zum Stacheldraht.

Ohne HQ-Marker verhält sich eine Karte wie heute (`game_setup.gd` baut dann kein HQ). So bleiben alte Karten und die Testkarte spielbar. **Vorschlag:** Auf Karten ohne HQ gilt weiter der Sieg bei 1000 Punkten, damit sie nicht endlos laufen.

### 8.4 Reihenfolge

1. `CaptureCounter` aus `CapturePoint` herauslösen, ohne das Verhalten zu ändern (vorhandene Tests müssen grün bleiben).
2. `FieldHQ` mit Platzhalteroptik, Marker in der Testkarte, Sieg über `ConquestRules`. Tests für die Regeln aus Abschnitt 4.2.
3. Punkte umstellen (Grundertrag, kein Punktesieg, ggf. Zusammenlegung), HUD und Hilfe anpassen.
4. Verteidigung erste Stufe (Abschnitt 5.2): Besatzung, Draht, Sandsäcke, Panzersperren.
5. KI: HQ verteidigen und angreifen.
6. Optik vom Grafik-Agenten.
7. `FixedWeapon`: MG-Nester und Pak.
8. Ausgleichsregel und Balancing nach Testrunden.

Tests liegen nach den Projektregeln nur im Repository. Vor neuen Tests wird geprüft, welche es auf GitHub schon gibt, und nur die Lücken werden gefüllt.

---

## 9. Offene Fragen

1. **Punkte zusammenlegen?** Werden Siegpunkte und Verstärkungspunkte zu einem Punktestand (Vorschlag), oder bleiben Siegpunkte als reine Anzeige getrennt?
2. **Balance-Werte:** Grundertrag je Sekunde (Vorschlag 0,5), Einnahmezeit des HQ (Vorschlag 90 s mit einem Soldaten), Rücklauf durch Verteidiger (Vorschlag doppelt so schnell), Rücklauf ohne Anwesende (Vorschlag halb so schnell).
3. **Größe des Einnahmebereichs:** Vorschlag 20 m Radius. Größer macht die Verteidigung schwerer, kleiner macht Granaten und MG-Feuer auf den Bereich stärker.
4. **Gleichstand und Zeitlimit:** Gibt es ein Zeitlimit? Wenn ja, wie lang, und entscheidet dann die Summe der verdienten Punkte? Was passiert, wenn beide HQs zur gleichen Zeit fallen (Vorschlag: unentschieden)?
5. **Verteidigung:** Wie stark soll sie sein? Darf der Spieler die Besatzung abziehen? Kann man verwaiste MGs und Pak wieder besetzen, auch als Angreifer?
6. **Angreifbarkeit:** Ist das HQ immer angreifbar, oder erst, wenn der Angreifer mindestens eine Flagge hält?
7. **Ausgleich:** Ab welchem Vorsprung und wie stark wird der Flaggenertrag gebremst? (Feintuning nach Testrunden.)
8. **Strategiekarte:** Soll das HQ später im Kampagnenmodus (`KONZEPT_STRATEGIEKARTE.md`) als Ziel im Gefechtsauftrag auftauchen, z. B. nur bei Angriffen auf einen Sektor mit Stab?

---

## 10. Risiken

- **Endlose Runden:** Ohne Punktesieg kann eine Runde zwischen zwei gut verteidigten HQs festfahren. Abhilfe: Zeitlimit (Frage 4) und Ausgleichsregel.
- **Neue Einheitenart:** Feste Waffen (MG-Nest, Pak) brauchen Zielauswahl, Schusswinkel, Bedienung und Sichtprüfung. Das ist der größte Einzelschritt. Deshalb die erste Stufe ohne sie (Abschnitt 5.2).
- **Panzersperren und Wegfindung:** Panzer müssen die Sperren in ihrer Wegfindung beachten, Infanterie nicht. Das kann eine eigene Navigationsschicht für Panzer erfordern.
- **KI:** Die KI muss zwischen Flaggen, Verteidigung des HQ und Angriff abwägen. Ohne diese Abwägung verliert sie gegen einen Spieler, der früh das HQ angreift, oder greift selbst nie an.
- **Leistung:** Zusätzliche Kleinteile am HQ und mehr Einheiten auf der Karte kosten Bildrate. Die Optik sollte wenige Drawcalls haben (zusammengefasste Meshes wie bei den übrigen Prefabs).
- **Vorhandene Tests:** Tests, die den Sieg bei `score_to_win` prüfen, müssen angepasst werden. Das gilt nur für Karten mit HQ (Abschnitt 8.3).

---

## 11. Befestigtes Feldquartier (umgesetzt am 22.12.2026)

Der Nutzer fand das Zelt mit Funkmast aus Abschnitt 7.1 unansehnlich und hat einen neuen Entwurf vorgegeben. Er ersetzt Abschnitt 7.1 und die erste Stufe der Verteidigung aus Abschnitt 5.2.

### 11.1 Entwurf des Nutzers

- Eines der Hausmodelle, in der Länge verdoppelt (16 m statt 8 m).
- Eine Fahne auf dem Dach.
- Sandsäcke direkt an der Hauswand, rund um das Haus.
- Ein Loch im Dach mit einem MG-Nest, mit Sandsäcken verstärkt.
- Um das Ganze ein Viereck aus brusthohen Sandsäcken. An der Vorderseite sind die Sandsäcke nur halb so hoch; dort liegen ein weiteres MG-Nest und eine Panzerabwehrkanone.

### 11.2 Umsetzung

| Teil | Maße und Lage (lokal, vorn = −Z) |
|---|---|
| Haus | Backstein, 16 × 6 m, First entlang der Front, Tür am Ostgiebel, je 4 Fenster vorn und hinten |
| Fahne | Mast auf dem First, 4,2 m hoch, Fahne der Partei; sie sinkt mit dem Fortschritt der Einnahme |
| Sandsäcke am Haus | 3 Lagen rundum, Lücke vor der Tür |
| MG-Nest im Dach | Öffnung von 3,3 × 2 m in der vorderen Dachfläche, Brüstung aus Sandsäcken, Dachboden als Standfläche |
| Viereck | 27 × 18 m, Seiten und Rückseite 5 Lagen (1,44 m), unten doppelt dick; Eingang hinten 3,6 m breit, dahinter ein Splitterwall |
| Vorderseite | 3 Lagen (0,86 m) |
| MG-Nest vorn | Halbkreis mit 2 m Radius links vor dem Wall, 4 Lagen, in der Mitte eine Scharte |
| Pak-Stellung | rechts vorn: 2 Lagen Brustwehr vor dem Rohr, 4 Lagen an den Seiten, Pak 40 bzw. ZiS-3 |

Die Besatzung besteht aus zwei MG-Trupps (8 Mann): MG-Schütze und ein Mann im Nest vorn, MG-Schütze und ein Mann im Dach, zwei Mann an der Pak, zwei an der Brustwehr. Hinter allen Wällen liegen weitere Deckungsplätze für Trupps, die das Feldquartier verstärken, dazu Fensterplätze im Haus.

Die Panzerabwehrkanone ist in `PANZERABWEHRKANONE.md` beschrieben: Sie bekämpft zuerst Panzer, sonst Infanterie, und schweigt, wenn ihre Bedienung gefallen ist.

### 11.3 Was das für den Angreifer heißt

- Von vorn trifft er auf zwei MGs und die Pak. Die Pak schwenkt nur rund 30° nach jeder Seite: Panzer, die von der Flanke kommen, bekämpft sie nicht.
- Die Seiten und die Rückseite sind höher, aber dort stehen anfangs keine Schützen. Der Eingang liegt hinten.
- Granaten und Sprenggranaten wirken auf die Besatzung in den Nestern wie auf jede Stellung.

### 11.4 Offen

- Balance: Die Befestigung ist viel stärker als die erste Stufe. Ob 8 Mann, zwei MGs und eine Pak richtig sind, zeigen Testrunden.
- MG-Nester als eigene feste Waffen mit begrenztem Schwenkbereich (Abschnitt 5.1), Wiederbesetzen durch den Angreifer, Zerstören der Pak und Panzersperren.

## 12. Ausbau zur Festung (umgesetzt am 23.12.2026)

Auftrag des Nutzers: viel größer, mehr Verteidigung, drehbare Panzerabwehrkanone, Stacheldraht um den äußeren Sandsackring. Er ersetzt die Maße und die Besatzung aus Abschnitt 11.

| Teil | Maße und Lage (lokal, vorn = −Z) |
|---|---|
| Haus | 24 × 6 m, dazu zwei Flügel nach hinten; zwei MG-Nester im Dach |
| Viereck | 44 × 34 m, Eingang hinten 3,6 m breit mit Splitterwall |
| MG-Nester am Ring | zwei vorn, je eines links und rechts |
| Geschützstände | zwei runde Stände an den vorderen Ecken, 1,44 m hoch, Radius 4,2 m, Rampe in den Hof; die Kanonen drehen sich im ganzen Kreis |
| Drahtverhau | rund 4 m vor dem Ring, zwei Pfahlreihen mit Drahtrolle, Lücke hinten 5,2 m breit |
| Besatzung | sechs MG-Trupps, 24 Mann |

Regeln:

- Eingenommen wird das Feldquartier nur innerhalb des Drahts (50 × 40 m), nicht mehr im Kreis von 20 m.
- Soldaten kommen nicht durch den Draht. Panzer walzen ihn nieder, Handgranaten und Panzergranaten reißen Lücken, Pioniere räumen ihn (Taste N).
- Die Kanonen brauchen eine freie Sichtlinie. Genau vor der Front liegt eine Senke, in der sie einen Panzer in rund 100 m nicht sehen. Der Nutzer hat das so bestätigt (23.12.2026).
