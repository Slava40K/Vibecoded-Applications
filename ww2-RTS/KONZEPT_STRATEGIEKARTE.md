# Konzept: Strategiekarte, Kampagnen und Schnittstelle zum 3D-Gefecht

Stand: 21.12.2026, zweite Fassung (Strategieebene im Total-War-Stil). Status: **Entwurf zur Abstimmung**. Dieses Dokument enthält keinen Spielcode und ändert nichts am Spiel. Die Codeausschnitte sind Vorschläge für Schnittstellen.

Grundlage sind `HANDOFF.md`, `docs/ARCHITEKTUR.md`, `docs/KARTENFORMAT.md` sowie der noch nicht gemergte Zweig `gameplay/trupps-verstaerkung` (Trupptypen, `ReinforcementManager`, drei Flaggen) und die Panzermodelle aus `PANZER_MODELLE.md`.

Hinweis zur Geschichte: Daten, Orte und Ausrüstung sind nach bestem Wissen zusammengestellt, aber in diesem Arbeitsschritt **nicht gegen Quellen geprüft**. Vor der Umsetzung gehört zu jeder Kampagne eine `QUELLEN.md` (Vorschläge in Abschnitt 12). Alle Zahlen für Kosten, Erträge und Kapazitäten sind Platzhalter für das spätere Balancing.

**Geändert gegenüber der ersten Fassung:** Statt fest vorgegebener Verbände stellt der Spieler seine Armeen selbst zusammen, rekrutiert mit Ressourcen, zahlt Unterhalt und bewegt die Armeen frei über die Karte. Die Karte von Stalingrad reicht deshalb über die Stadt hinaus bis an den Don, damit es Raum zum Manövrieren gibt. Datenformat und Schnittstelle zum 3D-Gefecht bleiben im Kern gleich.

## Inhalt

1. Kurzfassung
2. Ziel und Abgrenzung
3. Spielablauf im Überblick
4. Die Strategieebene im Total-War-Stil
5. Kampagnen als Daten
6. Erste Kampagne: Stalingrad
7. Prüfsteine für das Format: Kursk und Pazifik
8. Schnittstelle zwischen Strategieebene und 3D-Gefecht
9. Architektur, Entwurfsmuster und Zuständigkeiten
10. Empfohlene Umsetzungsreihenfolge
11. Offene Fragen an den Nutzer
12. Risiken und Quellen

---

## 1. Kurzfassung

- Das Spiel bekommt zwei Ebenen. Auf einer **2D-Strategiekarte** führt man rundenweise Armeen. Treffen eine eigene und eine feindliche Armee aufeinander, entsteht ein **3D-Gefecht** auf der Karte dieses Sektors, mit dem bekannten Spielgefühl (Trupps, Deckung, Flaggen, Verstärkung).
- **Armeen stellt der Spieler selbst zusammen.** Er rekrutiert Trupps und Fahrzeuge gegen Ressourcen, fasst sie unter einem Kommandeur zusammen, teilt und vereinigt Armeen und zieht sie mit Bewegungspunkten über die Karte.
- **Wirtschaft mit Einkommen und Unterhalt.** Gehaltene Sektoren und Nachschubquellen bringen jede Runde Ressourcen. Jede Einheit kostet Unterhalt. Wer mehr unterhält, als er einnimmt, kann nicht mehr auffrischen und verliert Kampfkraft.
- **Versorgungslinien entscheiden.** Eine Armee ohne Verbindung zu einer eigenen Quelle bekommt weder Unterhalt noch Ersatz und schwindet. Ein Kessel entsteht dadurch von selbst aus den Regeln, er muss nicht als Ereignis geskriptet werden.
- **Eine Kampagne ist ein Ordner mit Daten**, kein Code. Stalingrad ist die erste, Kursk und der Pazifik (Japan gegen USA) sind weitere Ordner. Der Code kennt nur Sektoren, Verbindungen, Armeen, Einheiten, Ressourcen, Einrichtungen und Zeitabschnitte.
- **Ausrüstung hängt am Datum.** Jede Fraktion hat Listen von Waffen, Fahrzeugen und Truppausstattungen mit Gültigkeitszeitraum. Was man rekrutieren kann, ergibt sich aus dem Datum der Kampagne. Befund dazu: Einige heutige Trupps passen nicht in den Herbst 1942 (Panzerfaust, FG 42, MG 42 als Standard, PPS-43). Im freien Gefecht bleiben sie, in der Kampagne Stalingrad sperrt sie der Zeitraum.
- **Verluste sind dauerhaft.** Jede Einheit hat eine Ist-Stärke, die nach dem Gefecht zurückgeschrieben wird. Auffrischen kostet Ressourcen und geht nur in versorgten Sektoren.
- **Stalingrad:** 40 Sektoren (30 in und an der Stadt, 10 im Umland bis zum Don), September 1942 bis Februar 1943. Die Wolga ist für die sowjetische Seite eine Nachschubroute mit Kapazität und Verlustrisiko, die Luftbrücke die letzte Quelle einer eingeschlossenen deutschen Seite.
- **Das bestehende Verstärkungssystem bleibt** und bekommt in der Kampagne eine andere Quelle: statt eines freien Katalogs die Einheiten der eigenen Armee, die noch nicht auf dem Feld stehen.
- **Die Schnittstelle besteht aus zwei Datenobjekten:** Der *Gefechtsauftrag* (Karte, Bedingungen, Aufstellung, Reserve, Ziele) geht hinein, das *Gefechtsergebnis* (Sieger, Verluste je Einheit, Flaggenstand) kommt heraus. Beide lassen sich als JSON speichern. Dadurch kann man die Strategieebene ohne 3D und das 3D-Gefecht ohne Strategiekarte testen.
- **Reihenfolge:** zuerst die Schnittstelle am 3D-Gefecht, dann Datenformat und Regeln ohne Oberfläche, dann die 2D-Karte, dann die Stalingrad-Inhalte. Die neuen Fraktionen für den Pazifik sind der letzte und größte Schritt.

---

## 2. Ziel und Abgrenzung

**Ziel:** Ein Rahmen, in dem einzelne Gefechte Bedeutung bekommen. Der Spieler baut über Wochen eigene Armeen auf, haushaltet mit Ressourcen, Verlusten und Versorgung und entscheidet, wo er angreift und wo er hält.

**Vorbilder (nur als Richtung, keine Kopie):**
- *Total War:* Armeen aus Einheiten zusammenstellen, mit Geld rekrutieren, Unterhalt zahlen, auf der Karte ziehen. Das Zusammentreffen löst die Schlacht aus, man schlägt sie selbst oder lässt sie berechnen. Nachbararmeen greifen als Verstärkung ein.
- *Gates of Hell, Men of War:* das 3D-Gefecht selbst. Daran ändert dieses Konzept nichts.

**Was aus Total War bewusst nicht übernommen wird:**
- *Forschung:* Neue Ausrüstung kommt mit dem Kalender, nicht durch einen Technologiebaum. Das hält die Kampagne historisch plausibel.
- *Diplomatie:* Es gibt genau zwei Seiten.
- *Stadtausbau in vielen Stufen:* Sektoren haben wenige Einrichtungen mit klarer militärischer Wirkung (Abschnitt 4.4).

**Nicht Teil des Konzepts:** Spiellogik für Panzer, Häuserkampf in Gebäuden, Mehrspieler, Luftwaffe und Artillerie als eigene Einheiten auf der Strategiekarte. Wo das Konzept davon abhängt, steht es unter „Risiken“.

**Vorgaben, die gelten (aus `HANDOFF.md`):** Godot 4.8, GDScript mit Typangaben, streng objektorientiert mit GoF-Entwurfsmustern, Doc-Kommentare an allem, lose Kopplung über Signale, feste Zuständigkeiten der Agenten, Karten nur über den Kartengenerator, keine Kosten, „historisch plausibel“ statt jedes Detail zu erzwingen.

---

## 3. Spielablauf im Überblick

```mermaid
flowchart TD
    A["Kampagne und Seite wählen"] --> B["Rundenbeginn: Datum, Ereignisse,<br/>Einkommen, Unterhalt, Versorgung"]
    B --> C["Eigener Zug in beliebiger Reihenfolge:<br/>rekrutieren, auffrischen, bauen,<br/>Armeen teilen, vereinigen, bewegen"]
    C --> D{"Armee zieht in einen Sektor<br/>mit feindlicher Armee oder Garnison?"}
    D -- nein --> C2{"Zug beenden?"}
    C2 -- nein --> C
    D -- ja --> E{"Selbst spielen?"}
    E -- ja --> E1["3D-Gefecht auf der Sektorkarte"]
    E -- nein --> E2["Gefecht wird berechnet"]
    E1 --> F["Auswertung: Besitz, Rückzug,<br/>dauerhafte Verluste, Erfahrung"]
    E2 --> F
    F --> C2
    C2 -- ja --> G["Zug der KI<br/>(greift sie an, verteidigt der Spieler)"]
    G --> H{"Kampagnenziel erreicht<br/>oder Zeit abgelaufen?"}
    H -- nein --> B
    H -- ja --> I["Kampagnenende mit Wertung"]
```

---

## 4. Die Strategieebene im Total-War-Stil

### 4.1 Begriffe

| Begriff | Bedeutung |
|---|---|
| **Kampagne** | Ein Schauplatz mit eigener Strategiekarte, Zeitraum, zwei Seiten, Startlage, Rekrutierungslisten und Sonderregeln. Liegt vollständig in Daten. |
| **Sektor** | Ein Gebiet der Strategiekarte, in der Stadt ein Häuserblock oder Werk, im Umland ein Landstrich. Hat Besitzer, Ertrag, Einrichtungen, Befestigung, Siegpunkte, Merkmale und eine 3D-Karte. |
| **Verbindung** | Weg zwischen zwei Sektoren mit Art (Land, Fluss, Luft, See) und Bewegungskosten. Routen für Nachschub haben Kapazität und Risiko. |
| **Armee** | Die Spielfigur auf der Strategiekarte: ein Kommandeur und bis zu 12 Einheiten. Der Anzeigename kommt aus der Kampagne („Kampfgruppe“, „Sturmgruppe“). |
| **Einheit** | Ein Trupp (`SquadType`), später auch ein Fahrzeug oder Geschütz. Hat Ist-Stärke, Erfahrung und eine kampagnenweit eindeutige Kennung. |
| **Garnison** | Einheiten, die ohne Kommandeur in einem Sektor stehen. Sie verteidigen ihn, können aber nicht ziehen. |
| **Ressourcen** | Was man einnimmt und ausgibt: Nachschub, Personal, Treibstoff (Abschnitt 4.4). |
| **Einrichtung** | Ausbau eines Sektors mit militärischer Wirkung: Depot, Lazarett, Werkstatt, Stellungen und andere. |
| **Runde** | Ein Zeitschritt der Kampagne, zum Beispiel drei Tage. |
| **Zeitabschnitt** | Datumsbereich, in dem eine Ausrüstungsliste gilt. |
| **Szenario** | Gefechtsvorlage: welche 3D-Karte, welche Ziele, wer wo beginnt. |
| **Seite** | Eine der beiden Parteien einer Kampagne. Eine Seite hat eine Fraktion (später möglich: mehrere, etwa Rumänen neben der Wehrmacht). |

### 4.2 Armeen

- **Zusammensetzung:** Eine Armee hat einen Kommandeur und bis zu 12 Plätze. Jeder Platz ist eine Einheit. Das passt zum heutigen Gefecht mit höchstens 6 Trupps je Seite gleichzeitig (`ReinforcementManager.max_squads`): Ein Teil beginnt auf der Karte, der Rest kommt als Verstärkung.
- **Aufstellen:** Eine neue Armee entsteht, indem man in einem Sektor mit Hauptquartier oder Depot einen Kommandeur ernennt (kostet Nachschub) und ihm Einheiten zuweist.
- **Umgliedern:** Stehen zwei eigene Armeen im selben Sektor, kann man Einheiten tauschen, die Armeen vereinigen oder eine teilen. Einheiten lassen sich als Garnison zurücklassen und später wieder aufnehmen.
- **Kommandeur:** Sammelt Erfahrung aus Gefechten und gibt der Armee einen kleinen Vorteil (zum Beispiel ein Bewegungspunkt mehr, schnelleres Eintreffen der Verstärkung im Gefecht, mehr Nachschubpunkte zu Beginn). Ob Kommandeure darüber hinaus Eigenschaften und Namen bekommen, ist eine offene Frage.
- **Zahl der Armeen:** keine feste Obergrenze. Der Unterhalt begrenzt sie, wie in Total War.
- **Haltung** (eine je Armee, wechselbar zu Beginn des eigenen Zugs):

| Haltung | Wirkung |
|---|---|
| Marsch | Normale Bewegung |
| Gewaltmarsch | Mehr Bewegungspunkte, aber kein Angriff in dieser Runde und Erschöpfung |
| Eingraben | Keine Bewegung. Die Armee beginnt ein Gefecht in vorbereiteten Stellungen und verteidigt in der Berechnung stärker |
| Ruhe | Keine Bewegung, schnellere Auffrischung, Erschöpfung sinkt |

### 4.3 Rekrutierung und Auffrischung

- **Wo:** in eigenen, versorgten Sektoren mit der passenden Einrichtung (Hauptquartier oder Depot für Infanterie, Werkstatt für Fahrzeuge). Die neue Einheit geht in die Garnison des Sektors oder direkt in eine Armee, die dort steht.
- **Was:** Die Liste ergibt sich aus drei Filtern: Was die Kampagne für die Seite erlaubt, was die Ausrüstungsliste der Fraktion zum aktuellen Datum hergibt, und was die Einrichtungen des Sektors zulassen.
- **Kosten:** Nachschub, Personal und bei Fahrzeugen Treibstoff. Richtwert für Trupps: Nachschub wie die heutigen Kosten in `SquadTypes` (100 bis 220), Personal wie die Sollstärke. Die Kampagne kann Faktoren setzen.
- **Dauer:** eine bis drei Runden. Jeder Sektor hat eine begrenzte Zahl von Rekrutierungsplätzen je Runde.
- **Obergrenzen:** Die Kampagne kann einzelne Typen deckeln (zum Beispiel höchstens zwei Scharfschützentrupps je Armee, Elite nur wenige je Seite). Das hält freie Rekrutierung historisch plausibel.
- **Namen:** Neue Einheiten bekommen Namen aus Listen der Kampagne.
- **Auffrischung:** Einheiten in versorgten eigenen Sektoren füllen sich jede Runde um einen Anteil ihrer Sollstärke auf. Das verbraucht Personal und Nachschub. In Ruhe oder mit Lazarett geht es schneller, im Gefecht dieser Runde und ohne Versorgung gar nicht.
- **Auflösen:** Eine Einheit lässt sich auflösen. Ein Teil des Personals fließt zurück.

Beispiel für eine Rekrutierungsliste (Platzhalterwerte):

| Einheit | Nachschub | Personal | Treibstoff | Unterhalt je Runde | Dauer | Voraussetzung |
|---|---|---|---|---|---|---|
| Schützentrupp | 100 | 10 | 0 | 10 | 1 Runde | Depot |
| Sturmtrupp | 120 | 6 | 0 | 12 | 1 | Depot |
| MG-Trupp | 140 | 4 | 0 | 14 | 1 | Depot |
| Scharfschützentrupp | 150 | 2 | 0 | 15 | 2 | Hauptquartier |
| Pioniertrupp | 160 | 6 | 0 | 16 | 2 | Depot |
| Panzerabwehrtrupp | 170 | 3 | 0 | 17 | 1 | Depot |
| Eliteinfanterie | 220 | 8 | 0 | 22 | 2 | Hauptquartier, gedeckelt |
| Panzer (später) | 400 | 5 | 40 | 40 und 10 Treibstoff | 3 | Werkstatt |

### 4.4 Wirtschaft

**Ressourcen** (Empfehlung: mit den ersten beiden beginnen, Treibstoff zusammen mit der Panzer-Spiellogik einführen):

| Ressource | Rolle | Wofür |
|---|---|---|
| **Nachschub** | Das „Geld“. Dieselbe Währung wie die Nachschubpunkte im Gefecht | Rekrutierung, Unterhalt, Einrichtungen, Auffrischung, Start-Nachschub im Gefecht |
| **Personal** | Begrenzt die Menge an Soldaten | Rekrutierung und Auffrischung |
| **Treibstoff** | Begrenzt Fahrzeuge | Rekrutierung, Unterhalt und Bewegung motorisierter Einheiten |

**Einnahmen je Runde:**
- *Nachschubquellen:* Sektoren mit dem Merkmal `basis` stehen für die Heimat (Bahnendpunkt, Hafen). Sie liefern den größten Teil und ändern sich über die Zeit (Daten der Kampagne).
- *Sektorerträge:* Jeder gehaltene Sektor bringt einen Ertrag. In einem Krieg ist das weniger Steuer als Zuteilung: Wer Schlüsselorte hält, bekommt vom Oberkommando mehr. Fabriken, Bahnhöfe und Flugplätze bringen mehr als Wohnviertel.
- *Ereignisse:* einmalige Zuteilungen zu festen Daten (zum Beispiel Reserven vor einer Offensive).
- *Beute:* Ein gewonnenes Gefecht bringt einen kleinen Anteil des Nachschubs, den der Verlierer eingesetzt hat.

Einnahmen zählen nur, wenn der Sektor mit einer eigenen Quelle verbunden ist (Abschnitt 4.5).

**Ausgaben:** Rekrutierung, Unterhalt, Auffrischung, Einrichtungen, Kommandeure, Transport über Routen mit Kapazität.

**Einrichtungen** (wenige Arten, je Sektor ein bis drei Bauplätze, Bauzeit eine bis drei Runden):

| Einrichtung | Wirkung auf der Strategiekarte | Wirkung im 3D-Gefecht |
|---|---|---|
| Hauptquartier | Rekrutierung aller Infanterietypen, Kommandeure ernennen. Verlust kostet Siegpunkte | |
| Depot | Rekrutierung der Grundtypen, mehr Ertrag, Lager für Nachschub | Mehr Nachschubpunkte zu Beginn für den Verteidiger |
| Lazarett | Schnellere Auffrischung, Verwundete kehren früher zurück | |
| Werkstatt | Rekrutierung und Instandsetzung von Fahrzeugen | |
| Stellungen (Stufe 1 bis 3) | Verteidiger ist in der Berechnung stärker | Vorbereitete Feldstellungen und Sandsäcke an den Flaggen |
| Anlegestelle | Endpunkt einer Flussroute, Ausbau erhöht die Kapazität | |
| Flugplatz | Endpunkt einer Luftroute | |
| Beobachtungsstelle | Zeigt Stärke und Zusammensetzung in Nachbarsektoren | |

Für die erste spielbare Fassung genügt es, die Einrichtungen fest aus den Kampagnendaten zu lesen und nur „Stellungen“ ausbauen zu lassen. Der freie Bau kommt danach.

### 4.5 Unterhalt und Versorgung

- **Unterhalt:** Jede Einheit kostet jede Runde Nachschub (Richtwert 10 % der Rekrutierungskosten), Fahrzeuge zusätzlich Treibstoff. Garnisonen kosten die Hälfte.
- **Defizit:** Reichen die Einnahmen nicht, wird zuerst nicht mehr aufgefrischt und rekrutiert. Hält das Defizit an, steigt die Erschöpfung aller Armeen, danach verlieren Einheiten jede Runde Stärke.
- **Versorgt** ist ein Sektor, wenn es einen Weg über eigene Sektoren und offene Routen zu einer eigenen Quelle gibt. Umkämpfte Sektoren unterbrechen den Weg nicht, feindliche schon.
- **Abgeschnitten:** Armeen in nicht versorgten Sektoren erhalten keinen Unterhalt und keinen Ersatz. Sie zehren zwei Runden von ihren Vorräten, danach verlieren sie jede Runde Stärke und beginnen Gefechte mit weniger Nachschubpunkten und Granaten.
- **Routen mit Kapazität** (Fluss, Luft, See): Über sie kommt je Runde nur eine begrenzte Menge. Stehen hinter der Route mehr Einheiten, als sie versorgen kann, gelten die Sektoren dahinter als „knapp versorgt“ (halbe Auffrischung, weniger Nachschub im Gefecht).
- **Folge:** Einkesseln lohnt sich. Wer die Wege zur Quelle des Gegners nimmt, schwächt dessen Armeen, ohne sie anzugreifen. Umgekehrt muss man die eigenen Wege sichern.

### 4.6 Bewegung

Empfehlung: Bewegung von Sektor zu Sektor mit Bewegungspunkten, wie in den frühen Total-War-Teilen. Das ist übersichtlich, für die KI gut zu rechnen und passt zum Datenformat. Auf dem Kartenbild stehen die Armeen trotzdem als Figuren an ihrem Ort. Freie Bewegung über eine durchgehende Karte wie in den späteren Teilen wäre ein eigener, deutlich größerer Baustein (Wegfindung auf der Karte, Einflusszonen, eine andere KI).

- **Bewegungspunkte** je Runde: Infanterie 2, motorisierte Armeen 4 (Platzhalter). Die langsamste Einheit bestimmt die Armee. Gewaltmarsch gibt 50 % mehr.
- **Kosten** stehen an der Verbindung: Straße 1, Gelände oder Stadtkampfgebiet 2, Flussübergang eine ganze Runde.
- **Eigene Sektoren** durchquert man frei. Der Zug in einen feindlichen oder umkämpften Sektor beendet die Bewegung.
- **Unbesetzte feindliche Sektoren** werden beim Betreten besetzt. Der Ertrag wechselt in der nächsten Runde.
- **Transport über Routen** (Fähre, Flugzeug, Schiff): braucht freie Kapazität der Route und kann Verluste kosten.
- **Aufklärung:** Man sieht fremde Armeen in Nachbarsektoren eigener Armeen nur als Figur. Stärke und Zusammensetzung zeigen Aufklärungstrupps in der Armee, eine Beobachtungsstelle oder ein Sektor mit dem Merkmal `beobachtung`.

### 4.7 Kampfauslösung bei Kontakt

1. **Kontakt:** Eine Armee zieht in einen Sektor, in dem eine feindliche Armee oder Garnison steht. Wer hineinzieht, ist Angreifer.
2. **Dialog vor dem Gefecht:** zeigt beide Seiten, soweit aufgeklärt, mit einem Kräftevergleich. Der Angreifer wählt: selbst spielen, berechnen lassen oder abbrechen (die Armee bleibt im Ausgangssektor, die Bewegungspunkte sind verbraucht).
3. **Ausweichen:** Der Verteidiger kann sich einmal je Runde vor dem Gefecht in einen eigenen Nachbarsektor zurückziehen, wenn er nicht eingegraben ist. Der Sektor fällt dann kampflos.
4. **Verstärkung:** Eigene Armeen im selben Sektor und in Nachbarsektoren, die in dieser Runde noch Bewegungspunkte haben, nehmen teil. Ihre Einheiten stehen als Reserve bereit und treffen an einem eigenen Kartenrand ein. Das gilt für beide Seiten.
5. **Aufstellung:** Der Spieler wählt, welche Einheiten seiner Armee zu Beginn auf der Karte stehen (bis zur Höchstzahl des Szenarios). Der Rest ist Reserve.
6. **Gefecht:** in 3D oder berechnet (Abschnitt 8).
7. **Mehrere Gefechte in einer Runde** entstehen nacheinander, jeweils in dem Moment, in dem eine Armee Kontakt bekommt. Im Zug der KI verteidigt der Spieler.

**Abriegeln statt stürmen:** Ein stark befestigter Sektor muss nicht angegriffen werden. Nimmt man ihm alle Wege zur Quelle, greift die Regel „abgeschnitten“ aus 4.5. Das ist die Entsprechung zur Belagerung in Total War und kommt ohne eigene Regel aus.

### 4.8 Rundenablauf

1. **Rundenbeginn:** Das Datum rückt vor. Ereignisse treten ein. Versorgung wird geprüft, Einnahmen gutgeschrieben, Unterhalt abgezogen. Einheiten frischen auf. Fertige Rekruten und Einrichtungen erscheinen. Routen mit Risiko werden ausgewürfelt.
2. **Zug des Spielers:** in beliebiger Reihenfolge rekrutieren, bauen, umgliedern, Haltung wählen, bewegen, angreifen. Gefechte werden sofort ausgetragen.
3. **Zug der KI:** nach denselben Regeln.
4. **Rundenende:** Siegprüfung, Speichern.

### 4.9 Vom Gefecht zurück auf die Karte

| Ausgang im Gefecht | Folge auf der Strategiekarte |
|---|---|
| Angreifer hält am Ende alle Flaggen oder gewinnt nach Punkten | Sektor wechselt den Besitzer. Der Verteidiger zieht sich in einen eigenen Nachbarsektor zurück. Gibt es keinen, ist die Armee aufgerieben. Einrichtungen fallen beschädigt an den Sieger. |
| Verteidiger gewinnt | Sektor bleibt. Der Angreifer geht in seinen Ausgangssektor zurück. |
| Unentschieden, Zeit abgelaufen, oder beide halten Flaggen | Sektor ist **umkämpft**. Beide Armeen bleiben. Der Flaggenstand wird am Sektor gespeichert, das nächste Gefecht dort beginnt mit dieser Frontlinie. Niemand erhält den Ertrag. |
| Rückzug (neuer Befehl im Gefecht) | Wie eine Niederlage, aber die Überlebenden bleiben erhalten. |

Der gespeicherte Flaggenstand bildet den Stellungskampf ab: Ein Sektor wie der Mamajew-Hügel kann über viele Runden umkämpft sein, ohne dass man jedes Mal von vorn beginnt.

### 4.10 Dauerhafte Verluste, Erfahrung, Erschöpfung

- **Gefallene** fehlen der Einheit dauerhaft, bis sie aufgefrischt wird. Die Ist-Stärke wird nach jedem Gefecht zurückgeschrieben.
- **Verwundete** (im Gefecht der Zustand nach dem ersten Treffer) fallen für einige Runden aus und kehren dann zurück. Vorschlag: zwei Runden, mit Lazarett eine, in abgeschnittenen Sektoren gar nicht.
- **Aufgeriebene Einheiten** (unter einem Drittel der Sollstärke) kann man zusammenlegen oder auflösen.
- **Erfahrung:** Einheiten, die Gefechte überleben, steigen in bis zu drei Stufen auf. Die Stufen wirken über Faktoren, die es schon gibt (`accuracy`, `suppression` in `SquadType`). Auffrischung verwässert die Erfahrung. Das macht alte Einheiten wertvoller als neu rekrutierte.
- **Erschöpfung** der Armee: steigt durch Gefechte, Gewaltmarsch und fehlende Versorgung, sinkt in Ruhe. Sie mindert im Gefecht den Start-Nachschub und in der Berechnung die Kampfkraft.

### 4.11 Sektormerkmale

Merkmale sind Schlagworte am Sektor, deren Wirkung im Code einmal festgelegt wird. Kampagnen kombinieren sie nur.

| Merkmal | Wirkung |
|---|---|
| `basis` | Nachschubquelle der Seite, nicht angreifbar |
| `fabrik` | Hohe Grundbefestigung, Fahrzeuge nur eingeschränkt, höherer Ertrag |
| `hoehe`, `beobachtung` | Besitzer sieht Stärke und Zusammensetzung in Nachbarsektoren und erhöht das Risiko beobachteter Routen |
| `schlucht` | Keine Fahrzeuge, Angreifer beginnt näher am Ziel |
| `stuetzpunkt` | Kleine Karte, wenige Verteidiger halten lange |
| `bahnhof`, `bruecke` | Höherer Ertrag, günstige Bewegung für den Besitzer |
| `steppe` | Offene Karte, Fahrzeuge im Vorteil |

Anlegestellen, Flugplätze, Hauptquartiere und Depots sind Einrichtungen (4.4), keine Merkmale, weil man sie bauen, verlieren und zerstören kann.

### 4.12 Strategische KI

Die KI nutzt dieselben Befehle wie der Spieler (wie im Gefecht, wo sie dieselben `UnitCommand`-Objekte erzeugt). Für den Anfang genügen drei einfache Teile:

- **Haushalt:** Unterhalt decken, dann nach einer Wunschzusammensetzung je Phase rekrutieren (Daten der Kampagne).
- **Ziele:** Bewertung je möglichem Zug aus Wert des Sektors (Siegpunkte, Ertrag, Einrichtungen, Lage an einer Versorgungslinie) mal geschätztem Kräfteverhältnis, abzüglich Risiko für die eigene Versorgung.
- **Rahmen je Phase:** Vorgaben wie „im Oktober die Fabriken angreifen“ oder „Reserven an den Flanken sammeln“ sorgen für historisch plausibles Verhalten.

---

## 5. Kampagnen als Daten

### 5.1 Grundsatz

- Was sich von Schauplatz zu Schauplatz unterscheidet, steht in Dateien. Was das Spiel damit tut, steht im Code. Eine neue Kampagne mit vorhandenen Fraktionen braucht keine Zeile Code.
- **Empfohlenes Format: JSON mit `//`-Kommentaren und deutschen Schlüsseln**, wie `maps_src/<karte>/karte.json`. Gründe: Beide Rechner und alle Agenten können die Dateien ohne Godot bearbeiten, Unterschiede sind in GitHub lesbar, und ein Prüfwerkzeug kann im Cloud-Container laufen. Die Alternative (Godot-Ressourcen `.tres`) ist im Editor bequemer, aber von Hand und im Vergleich zweier Stände schlechter lesbar.
- Kennungen bleiben wie bisher englisch und stabil (`rifle`, `kar98k`, `mg34`), weil sie Vertrag mit Grafik und Audio sind.
- **Kampfwerte bleiben, wo sie sind** (`Weapons`, `SquadTypes`, `Grenades`). Die Kampagnendaten verweisen nur auf Kennungen und ergänzen Zeitraum, Zusammensetzung und Preise auf der Strategiekarte. So gibt es für jeden Wert genau eine Stelle.
- Beim Laden werden die Dateien geprüft und in unveränderliche, typisierte Objekte überführt (Fliegengewicht wie `WeaponData`). Der veränderliche Spielstand liegt getrennt davon.

### 5.2 Ordner

```
data/
  catalog/                       gilt für alle Kampagnen
    fraktionen.json              Fraktionen
    einrichtungen.json           Arten von Einrichtungen mit Kosten und Wirkung
    ausruestung/
      wehrmacht.json             Waffen, Fahrzeuge, Truppausstattungen je Zeitabschnitt
      rote_armee.json
      us_marines.json            (später)
      japan_heer.json            (später)
  campaigns/
    stalingrad/
      kampagne.json              Grunddaten, Seiten, Zeitraum, Phasen, Ereignisse, Armeeregeln, Sieg
      strategiekarte.json        Sektoren und Verbindungen
      strategiekarte.png         Kartenbild (aus den Sektordaten erzeugt)
      wirtschaft.json            Startkasse, Quellen, Unterhalt, Auffrischung
      rekrutierung.json          Was jede Seite rekrutieren kann, mit Preisen und Obergrenzen
      armeen.json                Startarmeen, Garnisonen, Namenslisten
      szenarien.json             Gefechtsvorlagen
      QUELLEN.md                 Belege für Orte, Daten, Ausrüstung
    kursk/ ...
    guadalcanal/ ...
```

`strategiekarte.json` heißt bewusst nicht `karte.json`, weil dieser Name schon die Quelle einer 3D-Karte bezeichnet.

### 5.3 Fraktionen

```jsonc
// data/catalog/fraktionen.json
{
  "format": 1,
  "fraktionen": [
    {"id": "wehrmacht",  "name": "Wehrmacht",  "code_id": 0, "stimmen": "de", "farbe": "#6b6f62"},
    {"id": "rote_armee", "name": "Rote Armee", "code_id": 1, "stimmen": "ru", "farbe": "#8a2f2a"}
    // später: {"id": "us_marines", "code_id": 2, "stimmen": "en"}, {"id": "japan_heer", "code_id": 3, "stimmen": "ja"}
  ]
}
```

`code_id` ist der Zahlenwert von `Faction.Id`, der Vertrag mit `SoldierModel.build` ist (0 deutsch, 1 sowjetisch). `stimmen` ist der Ordner unter `assets/audio/voices/` und `radio/`.

### 5.4 Ausrüstung je Zeitabschnitt

Jeder Eintrag hat `von` und optional `bis` (Jahr-Monat). Für ein Datum gilt der Eintrag, dessen Zeitraum es enthält. Gibt es mehrere, gewinnt der mit dem spätesten `von`.

```jsonc
// data/catalog/ausruestung/wehrmacht.json (Auszug)
{
  "format": 1,
  "fraktion": "wehrmacht",
  "waffen": [
    {"id": "kar98k",      "von": "1935-01"},
    {"id": "mp40",        "von": "1940-06"},
    {"id": "mg34",        "von": "1936-01"},
    {"id": "mg42",        "von": "1943-01"},     // 1942 erst in Einführung
    {"id": "pzb39",       "von": "1940-01", "bis": "1943-12"},   // neue Waffe, noch nicht im Spiel
    {"id": "panzerfaust", "von": "1943-09"},
    {"id": "g43",         "von": "1943-10"},
    {"id": "stg44",       "von": "1944-01"}
  ],
  "fahrzeuge": [
    {"id": "panzer3_l", "modell": "panzer3", "von": "1942-06", "bis": "1943-12"},
    {"id": "panzer4_g", "modell": "panzer4", "von": "1942-05", "bis": "1943-12"}
  ],
  "trupps": [
    {"typ": "mg", "von": "1939-09", "bis": "1942-12", "name": "MG-Trupp",
     "soldaten": [["leader", "kar98k"], ["machine_gunner", "mg34"], ["rifleman", "kar98k"], ["rifleman", "kar98k"]]},
    {"typ": "mg", "von": "1943-01", "name": "MG-Trupp",
     "soldaten": [["leader", "kar98k"], ["machine_gunner", "mg42"], ["rifleman", "kar98k"], ["rifleman", "kar98k"]]},
    {"typ": "at", "von": "1940-01", "bis": "1943-08", "name": "Panzernahkampftrupp",
     "soldaten": [["leader", "mp40"], ["anti_tank", "pzb39"], ["pioneer", "kar98k"]]},
    {"typ": "at", "von": "1943-09", "name": "Panzerabwehrtrupp",
     "soldaten": [["leader", "kar98k"], ["anti_tank", "panzerfaust"], ["rifleman", "kar98k"]]}
  ]
}
```

`soldaten` hat dieselbe Form wie heute `FactionFactory.loadout_for` (Rolle und Waffe je Soldat, der erste ist der Truppführer). Die Rollennamen entsprechen `SoldierRole.Id`.

### 5.5 Kampagne

```jsonc
// data/campaigns/stalingrad/kampagne.json (Auszug)
{
  "format": 1,
  "id": "stalingrad",
  "name": "Stalingrad",
  "untertitel": "Vom Sturm auf die Stadt bis zum Ende des Kessels",
  "zeitraum": {"von": "1942-09-13", "bis": "1943-02-02", "tage_pro_runde": 3},
  "seiten": [
    {"id": "achse",   "fraktion": "wehrmacht",  "spielbar": true, "armee_name": "Kampfgruppe"},
    {"id": "sowjets", "fraktion": "rote_armee", "spielbar": true, "armee_name": "Sturmgruppe"}
  ],
  "armeen": {"einheiten_max": 12, "bewegungspunkte": {"infanterie": 2, "motorisiert": 4},
             "kommandeur_kosten": 150, "verstaerkung_aus_nachbarsektoren": true},
  "phasen": [
    {"id": "sturm",    "name": "Sturm auf die Stadt",            "von": "1942-09-13", "bis": "1942-09-26"},
    {"id": "siedlung", "name": "Kampf um die Arbeitersiedlungen", "von": "1942-09-27", "bis": "1942-10-13"},
    {"id": "fabriken", "name": "Kampf um die Fabriken",          "von": "1942-10-14", "bis": "1942-11-18"},
    {"id": "uranus",   "name": "Gegenoffensive",                 "von": "1942-11-19", "bis": "1943-01-09"},
    {"id": "ring",     "name": "Operation Ring",                 "von": "1943-01-10", "bis": "1943-02-02"}
  ],
  "ereignisse": [
    {"datum": "1942-11-05", "id": "eisgang", "text": "Treibeis auf der Wolga.",
     "wirkung": [{"art": "routenfaktor", "routenart": "fluss", "kapazitaet": 0.3, "risiko": 1.5}]},
    {"datum": "1942-11-10", "id": "stawka_reserven", "text": "Das Oberkommando gibt Reserven für die Gegenoffensive frei.",
     "wirkung": [{"art": "zuteilung", "seite": "sowjets", "nachschub": 3000, "personal": 400, "treibstoff": 300},
                 {"art": "quellenfaktor", "quelle": "don_front", "faktor": 3.0}]},
    {"datum": "1942-12-10", "id": "entsatz", "text": "Eine Entsatzarmee sammelt sich bei Kotelnikowo.",
     "wirkung": [{"art": "armee_trifft_ein", "armee": "de_entsatz", "sektor": "kotelnikowo"}]},
    {"datum": "1942-12-17", "id": "eisdecke", "text": "Die Wolga ist zugefroren.",
     "wirkung": [{"art": "routenfaktor", "routenart": "fluss", "kapazitaet": 2.0, "risiko": 0.3}]}
  ],
  "sieg": {
    "art": "siegpunkte",
    "wertung_am": "ende",          // oder "phase" für Kapitel
    "sofort": [{"seite": "achse", "bedingung": "haelt_alle",
                "sektoren": ["uebergang_62", "zentrale_anlegestelle", "ljudnikow_insel", "rynok_spartanowka"]}]
  }
}
```

Die Arten von `wirkung` sind eine kleine, feste Liste im Code (Zuteilung, Quellenfaktor, Routenfaktor, Armee trifft ein, Einrichtung oder Merkmal ändern, Wetter). Jede Art ist eine eigene Klasse, neue Arten kommen als neue Klassen hinzu.

### 5.6 Strategiekarte

```jsonc
// data/campaigns/stalingrad/strategiekarte.json (Auszug)
{
  "format": 1,
  "bild": "strategiekarte.png",
  "sektoren": [
    {"id": "mamajew_huegel", "name": "Mamajew-Hügel (Höhe 102,0)", "art": "hoehe",
     "flaeche": [[1010, 640], [1100, 650], [1120, 730], [1020, 740]],   // Vieleck auf dem Kartenbild
     "besitzer": "sowjets", "siegpunkte": 3,
     "ertrag": {"nachschub": 40},
     "einrichtungen": [{"art": "stellungen", "stufe": 2}], "bauplaetze": 2,
     "merkmale": ["hoehe", "beobachtung"],
     "szenario": "hoehe", "karte": "res://scenes/maps/stalingrad_mamajew.tscn"},
    {"id": "achtuba", "name": "Achtuba und Leninsk (Hinterland Ostufer)", "art": "basis",
     "flaeche": [[1700, 400], [1950, 400], [1950, 1000], [1700, 1000]],
     "besitzer": "sowjets", "merkmale": ["basis"],
     "einrichtungen": [{"art": "hauptquartier"}, {"art": "depot"}, {"art": "lazarett"}]}
  ],
  "verbindungen": [
    {"a": "mamajew_huegel", "b": "tennisschlaeger", "art": "land", "kosten": 2},
    {"a": "kalatsch", "b": "karpowka", "art": "land", "kosten": 1},
    {"a": "krasnaja_sloboda", "b": "uebergang_62", "art": "fluss", "kosten": "runde",
     "kapazitaet": 6, "risiko": 0.15, "beobachtet_von": ["mamajew_huegel", "roter_oktober"]}
  ]
}
```

### 5.7 Wirtschaft, Rekrutierung, Startarmeen, Szenarien

```jsonc
// wirtschaft.json (Auszug, Zahlen sind Platzhalter)
{
  "start": {"achse":   {"nachschub": 1500, "personal": 200, "treibstoff": 200},
            "sowjets": {"nachschub": 800,  "personal": 300, "treibstoff": 50}},
  "quellen": [
    {"id": "bahn_tschir", "seite": "achse",   "sektor": "tschir",    "ertrag": {"nachschub": 900, "personal": 60, "treibstoff": 80}},
    {"id": "luftbruecke", "seite": "achse",   "art": "luft", "ziel": "flugplatz",
     "nur_wenn_abgeschnitten": true,          "ertrag": {"nachschub": 150, "treibstoff": 10}},
    {"id": "ostufer",     "seite": "sowjets", "sektor": "achtuba",   "ertrag": {"nachschub": 600, "personal": 120, "treibstoff": 30}},
    {"id": "don_front",   "seite": "sowjets", "sektor": "kletskaja", "ertrag": {"nachschub": 200, "personal": 40,  "treibstoff": 20}}
  ],
  "unterhalt": {"anteil_der_kosten": 0.1, "garnison_faktor": 0.5},
  "auffrischung": {"anteil_pro_runde": 0.2, "ruhe_faktor": 2.0},
  "abgeschnitten": {"vorrat_runden": 2, "verlust_pro_runde": 0.1}
}

// rekrutierung.json (Auszug)
{"angebote": [
  {"seite": "achse", "typ": "rifle",   "dauer": 1, "braucht": "depot"},
  {"seite": "achse", "typ": "elite",   "name": "Sturmpioniertrupp", "dauer": 2, "braucht": "hauptquartier",
   "obergrenze_seite": 4, "von": "1942-10-20"},
  {"seite": "achse", "typ": "sniper",  "dauer": 2, "braucht": "hauptquartier", "obergrenze_armee": 2},
  {"seite": "sowjets", "typ": "assault", "name": "Sturmgruppe", "dauer": 1, "braucht": "depot"},
  {"seite": "sowjets", "fahrzeug": "t34_76", "dauer": 3, "braucht": "werkstatt",
   "kosten": {"nachschub": 400, "personal": 5, "treibstoff": 40}}
]}
// Ohne "kosten" gilt: Nachschub = Kosten des Typs in SquadTypes, Personal = Sollstärke.

// armeen.json (Auszug)
{"armeen": [
  {"id": "su_13gsd", "seite": "sowjets", "name": "Sturmgruppe 13. Garde-Schützendivision", "kommandeur": "Rodimzew",
   "sektor": "krasnaja_sloboda", "erfahrung": 1,
   "einheiten": [{"typ": "rifle", "anzahl": 5}, {"typ": "assault", "anzahl": 2}, {"typ": "mg", "anzahl": 2}, {"typ": "at", "anzahl": 1}]},
  {"id": "de_entsatz", "seite": "achse", "name": "Entsatzgruppe", "sektor": null,      // trifft per Ereignis ein
   "einheiten": [{"typ": "rifle", "anzahl": 4}, {"fahrzeug": "panzer4_g", "anzahl": 4}]}
 ],
 "garnisonen": [
  {"sektor": "getreidesilo", "seite": "sowjets", "einheiten": [{"typ": "rifle", "anzahl": 1}, {"typ": "mg", "anzahl": 1}]}
 ]}

// szenarien.json (Auszug)
{"szenarien": [
  {"id": "fabrik", "ziel": "flaggen", "siegpunkte": 500, "zeitlimit_min": 30,
   "trupps_max": 6, "angreifer_start": "rand", "verteidiger_start": "stellung"}
]}
```

Die Startarmeen geben der Kampagne ihren historischen Ausgangspunkt. Alles Weitere stellt der Spieler selbst auf.

### 5.8 Prüfung der Daten

Ein Prüfer (als GDScript-Klasse, die auch die Tests benutzen) meldet beim Laden und im Testlauf unter anderem:

- unbekannte Kennungen (Waffe nicht in `Weapons`, Trupptyp nicht in `SquadTypes`, Fahrzeug ohne Modell, Sektor in einer Verbindung nicht vorhanden, Einrichtung nicht im Katalog)
- doppelte Kennungen und Verbindungen von einem Sektor zu sich selbst
- Seiten ohne Quelle oder ohne Sektor, in dem sie rekrutieren können
- Sektoren, die von keiner Quelle aus erreichbar sind
- Rekrutierungsangebote, deren Typ im Zeitraum der Kampagne keine gültige Ausstattung hat
- Waffen in einer Ausstattung, die im Zeitraum der Kampagne nicht verfügbar sind
- Startarmeen mit mehr Einheiten als erlaubt, oder mit Unterhalt über den Starteinnahmen
- 3D-Karten, die es nicht gibt, oder denen Marker fehlen, die das Szenario braucht
- Ereignisse außerhalb des Kampagnenzeitraums

---

## 6. Erste Kampagne: Stalingrad

### 6.1 Rahmen

- **Zeitraum:** 13. September 1942 (Beginn des Sturms auf die Stadt) bis 2. Februar 1943 (Kapitulation des Nordkessels). Das sind 143 Tage, bei drei Tagen je Runde 48 Runden.
- **Karte:** der Raum Stalingrad in zwei Ringen. Innen die Stadt mit 30 kleinen Sektoren, außen das Umland bis zum Don mit 10 großen. Die Stadt ist das Ziel, das Umland der Raum zum Manövrieren und der Ort, an dem über die Versorgung entschieden wird.
- **Seiten:** Wehrmacht gegen Rote Armee. Beide Seiten sollten spielbar sein, die jeweils andere führt die KI.
- **Startlage:** historische Startarmeen und Garnisonen am 13. September. Danach rekrutiert und führt jede Seite frei.
- **Bogen:** Die deutsche Seite beginnt mit mehr Einnahmen und kürzeren Wegen und greift die Stadt an. Die sowjetische Seite muss jede Einheit über die Wolga bringen. Ab November bekommt sie große Zuteilungen an den Flanken. Ob daraus eine Einschließung wird, entscheidet das Spiel: Die deutsche Versorgung läuft über Kalatsch und Abganerowo, wer diese Wege nimmt, schneidet die Stadt ab.
- **Kapitel:** Jede der fünf Phasen ist auch einzeln spielbar (8 bis 12 Runden), mit einer historischen Ausgangslage. Das macht frühe Tests und kürzere Partien möglich.

### 6.2 Zeitleiste (Anker für Ereignisse und Kapitel)

| Datum | Historisch | Im Spiel |
|---|---|---|
| 13.9.1942 | Erster Großangriff auf die Innenstadt | Kampagnenbeginn, Startarmeen |
| 14./15.9. | 13. Garde-Schützendivision setzt nachts über | Sowjetische Startarmee steht am Ostufer bereit |
| ca. 17. bis 22.9. | Kampf um das Getreidesilo | Garnison im Stützpunkt |
| 27.9. | Angriff auf Arbeitersiedlungen und Mamajew-Hügel | Beginn Kapitel 2 |
| Ende September | Pawlows Gruppe besetzt das Haus am Platz des 9. Januar | Sektor erhält das Merkmal `stuetzpunkt` |
| 14.10. | Großangriff auf das Traktorenwerk | Beginn Kapitel 3, Zuteilung für die deutsche Seite |
| ab ca. 23.10. | Kampf im Stahlwerk „Roter Oktober“ | |
| Anfang November | Treibeis auf der Wolga | Flussrouten: Kapazität stark gesenkt |
| 11.11. | Operation „Hubertus“, letzter deutscher Großangriff | Sturmpioniere werden rekrutierbar |
| 19. bis 23.11. | Operation „Uranus“, Einschließung | Vorher große Zuteilung für die sowjetische Seite an Don und Sarpa-Seen. Die Einschließung selbst muss erspielt werden |
| 12. bis 23.12. | Entsatzversuch „Wintergewitter“ scheitert | Deutsche Entsatzarmee trifft bei Kotelnikowo ein |
| Mitte Dezember | Wolga zugefroren | Flussrouten: hohe Kapazität, geringes Risiko |
| 10.1.1943 | Operation „Ring“ | Beginn Kapitel 5, weitere sowjetische Zuteilung |
| 16.1. und um den 22.1. | Flugplätze Pitomnik und Gumrak gehen verloren | Im Spiel endet die Luftbrücke, wenn kein Flugplatz mehr gehalten wird |
| 26.1. | Sowjetische Armeen vereinigen sich am Mamajew-Hügel | |
| 31.1. und 2.2. | Kapitulation im Südkessel (Kaufhaus) und im Nordkessel | Kampagnenende |

Empfehlung: Fest zum Datum treten nur Dinge ein, die außerhalb der Karte entschieden wurden (Zuteilungen, Entsatzarmee, Wetter). Was auf der Karte geschieht, ist offen. So bleibt der Rahmen historisch und das Spiel trotzdem nicht vorherbestimmt.

### 6.3 Sektoren

„Start“ ist der Besitz am 13.9.1942 (D deutsch, S sowjetisch). Die neun **fett** gesetzten Sektoren (die acht bekannten Schauplätze, das Wolga-Ufer mit zwei Anlegestellen) bilden zusammen mit je einer Quelle die Karte für den ersten Prototyp. Dort werden sie vereinfacht direkt miteinander verbunden, weil die Zwischensektoren fehlen.

**Stadt und Stadtrand, von Norden nach Süden:**

| Nr. | Kennung | Name | Art | Start | Historischer Anker | Besonderheit im Spiel |
|---|---|---|---|---|---|---|
| 1 | `rynok_spartanowka` | Rynok und Spartanowka | Vorort, Ufer | S | Nördlicher Brückenkopf, bis zum Ende gehalten | Kleine Anlegestelle |
| 2 | **`traktorenwerk`** | Traktorenwerk „Dserschinski“ | Fabrik | S | Großangriff 14.10., wenige Tage später gefallen. Letzter deutscher Widerstand am 2.2.1943 | Werkstatt, hoher Ertrag |
| 3 | `siedlung_traktorenwerk` | Arbeitersiedlung Traktorenwerk | Wohnviertel | S | Anmarschweg des Angriffs vom 14.10. | Holzhäuser, hoher Zerstörungsgrad |
| 4 | `ziegelei` | Ziegelei am Ufer | Ufer | S | Hier erreichte der Angriff Mitte Oktober die Wolga und spaltete die 62. Armee | Besitz trennt Nord und Mitte |
| 5 | **`barrikady`** | Geschützfabrik „Barrikady“ | Fabrik | S | Ab Mitte Oktober umkämpft, Ziel von „Hubertus“ | Hoher Ertrag |
| 6 | `ljudnikow_insel` | „Ljudnikow-Insel“ (Uferstreifen hinter Barrikady) | Ufer | S | 138. Schützendivision ab 11.11. eingeschlossen | Winzige Anlegestelle, Steilufer als Stellungen Stufe 3 |
| 7 | `siedlung_barrikady` | Siedlung Barrikady und Skulpturny-Park | Wohnviertel | S | Kämpfe ab 27.9. | |
| 8 | `brotfabrik` | Brotfabrik | Fabrik | S | Zwischen Barrikady und Roter Oktober, Ende Oktober | Kleine Karte |
| 9 | **`roter_oktober`** | Stahlwerk „Roter Oktober“ | Fabrik | S | Ab etwa 23.10., Martinofenhalle nie ganz genommen | Hoher Ertrag |
| 10 | `siedlung_roter_oktober` | Siedlung Roter Oktober | Wohnviertel | S | Angriff vom 27.9. | |
| 11 | **`uebergang_62`** | Übersetzstelle 62 (Wolga-Ufer Nord) | Ufer | S | Hauptübersetzstelle der 62. Armee | Große Anlegestelle, Depot |
| 12 | **`mamajew_huegel`** | Mamajew-Hügel (Höhe 102,0) | Höhe | S | Ab 13.9. mehrfach den Besitzer gewechselt, 26.1.1943 Vereinigung der sowjetischen Armeen | `beobachtung` über den Fluss |
| 13 | `tennisschlaeger` | Chemiewerk „Lazur“ und Gleisschleife („Tennisschläger“) | Fabrik | S | Lange umkämpft | |
| 14 | `flugplatz_siedlung` | Fliegerschule und Flugplatzsiedlung | Stadtrand | D | Deutscher Anmarsch auf die Innenstadt | |
| 15 | `dolgi_krutoi` | Dolgi- und Krutoi-Schlucht | Schlucht | S | Nordflanke der 13. Garde-Schützendivision | `schlucht` |
| 16 | **`platz_9_januar`** | Platz des 9. Januar mit Pawlow-Haus und Mühle | Wohnblock | S | Pawlow-Haus von Ende September rund zwei Monate gehalten | Ab Ende September `stuetzpunkt` |
| 17 | **`hauptbahnhof`** | Hauptbahnhof und Nagelfabrik | Bahnhof | S | Mitte September mehrfach den Besitzer gewechselt | `bahnhof` |
| 18 | `roter_platz` | Roter Platz mit Kaufhaus | Zentrum | S | 31.1.1943 Gefangennahme des Armeestabs im Kaufhaus | Bauplatz für ein Hauptquartier, viele Siegpunkte |
| 19 | **`zentrale_anlegestelle`** | Zentrale Anlegestelle (Wolga-Ufer Mitte) | Ufer | S | Landung der 13. Garde-Schützendivision 14./15.9., ab Ende September unter deutschem Feuer | Große Anlegestelle |
| 20 | `zariza` | Zariza-Schlucht | Schlucht | S | Erster Gefechtsstand der 62. Armee, trennt Mitte und Süd | `schlucht`, sowjetisches Hauptquartier zu Beginn |
| 21 | `suedbahnhof` | Südbahnhof | Bahnhof | S | Mitte September | `bahnhof` |
| 22 | **`getreidesilo`** | Getreidesilo | Stützpunkt | S | Etwa 17. bis 22.9., kleine Besatzung hielt gegen große Übermacht | `stuetzpunkt`, kleine Karte |
| 23 | `minina` | Vorstadt Minina und Konservenfabrik | Wohnviertel | S | Kämpfe im September | |
| 24 | `kuporosnoje` | Jelschanka und Kuporosnoje | Vorort, Ufer | D | Hier erreichte der Angriff vor dem 13.9. die Wolga und trennte 62. und 64. Armee | |
| 25 | `beketowka` | Beketowka | Vorort | S | Brückenkopf der 64. Armee, blieb sowjetisch | Depot, Anlegestelle nach Süden |
| 26 | `krasnaja_sloboda` | Krasnaja Sloboda (Ostufer) | Ufer | S | Fähr- und Artilleriebasis | Abfahrt aller Fähren, nicht angreifbar |
| 27 | `gorodischtsche` | Gorodischtsche | Hinterland | D | Aufmarschraum Nord | Depot |
| 28 | `gumrak` | Gumrak (Flugplatz, Bahnhof) | Hinterland | D | Später Armeegefechtsstand, verloren um den 22.1.1943 | Deutsches Hauptquartier, Flugplatz, Lazarett |
| 29 | `pitomnik` | Pitomnik (Flugplatz) | Hinterland | D | Hauptflugplatz der Luftbrücke, verloren 16.1.1943 | Flugplatz |
| 30 | `woroponowo` | Woroponowo und Pestschanka | Hinterland | D | Aufmarschraum Süd | Depot, `bahnhof` |

**Umland:**

| Nr. | Kennung | Name | Art | Start | Historischer Anker | Besonderheit im Spiel |
|---|---|---|---|---|---|---|
| 31 | `kotluban` | Kotluban und Jersowka | Steppe | S | Sowjetische Entlastungsangriffe von Norden im September und Oktober | Sowjetisches Depot Nord |
| 32 | `wertjatschi` | Wertjatschi und Peskowatka | Don-Übergang | D | Deutsche Don-Brücken nordwestlich der Stadt | `bruecke` |
| 33 | `kletskaja` | Don-Brückenköpfe Kletskaja und Serafimowitsch | Brückenkopf | S | Ausgangsstellung des nördlichen Angriffs am 19.11. | `basis`, sowjetische Quelle „Don-Front“ |
| 34 | `kalatsch` | Kalatsch am Don | Don-Übergang | D | Brücke am 22.11. genommen, Ring am 23.11. geschlossen | `bruecke`, Schlüssel der deutschen Versorgung |
| 35 | `karpowka` | Karpowka und Marinowka | Steppe | D | Westteil des späteren Kessels | `bahnhof` |
| 36 | `tschir` | Tschir-Bahnhof und Nischne-Tschirskaja | Basis | D | Deutscher Bahnendpunkt westlich des Don | `basis`, deutsche Hauptquelle |
| 37 | `abganerowo` | Abganerowo und Tinguta | Steppe | D | Südlicher Anmarsch auf die Stadt | `bahnhof`, zweiter deutscher Versorgungsweg |
| 38 | `sarpa_seen` | Sarpa-Seen | Steppe | S | Ausgangsstellung des südlichen Angriffs am 20.11. | Sowjetisches Depot Süd |
| 39 | `kotelnikowo` | Kotelnikowo | Steppe | D | Ausgangspunkt von „Wintergewitter“ am 12.12. | `bahnhof`, Eintreffen der Entsatzarmee |
| 40 | `achtuba` | Achtuba und Leninsk (Hinterland Ostufer) | Basis | S | Bahnendpunkt der sowjetischen Seite | `basis`, sowjetische Hauptquelle, Hauptquartier |

Vereinfachungen: Der Orlowka-Bogen im Nordwesten, die Wolga-Inseln, die verbündeten Armeen an den Flanken und die Front westlich des Don sind weggelassen oder in Nachbarsektoren aufgegangen.

**Verbindungen** (jede gilt in beide Richtungen, `~` ist eine Flussroute):

| Sektor | Nachbarn |
|---|---|
| `rynok_spartanowka` | `traktorenwerk`, `siedlung_traktorenwerk`, `kotluban`, `~krasnaja_sloboda` |
| `traktorenwerk` | `rynok_spartanowka`, `siedlung_traktorenwerk`, `ziegelei` |
| `siedlung_traktorenwerk` | `rynok_spartanowka`, `traktorenwerk`, `ziegelei`, `siedlung_barrikady`, `gorodischtsche` |
| `ziegelei` | `traktorenwerk`, `siedlung_traktorenwerk`, `barrikady` |
| `barrikady` | `ziegelei`, `siedlung_barrikady`, `ljudnikow_insel`, `brotfabrik` |
| `ljudnikow_insel` | `barrikady`, `~krasnaja_sloboda` |
| `siedlung_barrikady` | `siedlung_traktorenwerk`, `barrikady`, `brotfabrik`, `siedlung_roter_oktober`, `gorodischtsche` |
| `brotfabrik` | `barrikady`, `siedlung_barrikady`, `roter_oktober` |
| `roter_oktober` | `brotfabrik`, `siedlung_roter_oktober`, `uebergang_62`, `tennisschlaeger` |
| `siedlung_roter_oktober` | `siedlung_barrikady`, `roter_oktober`, `mamajew_huegel`, `flugplatz_siedlung` |
| `uebergang_62` | `roter_oktober`, `tennisschlaeger`, `~krasnaja_sloboda` |
| `mamajew_huegel` | `siedlung_roter_oktober`, `tennisschlaeger`, `flugplatz_siedlung`, `dolgi_krutoi` |
| `tennisschlaeger` | `roter_oktober`, `uebergang_62`, `mamajew_huegel`, `dolgi_krutoi` |
| `flugplatz_siedlung` | `siedlung_roter_oktober`, `mamajew_huegel`, `hauptbahnhof`, `gumrak` |
| `dolgi_krutoi` | `mamajew_huegel`, `tennisschlaeger`, `platz_9_januar` |
| `platz_9_januar` | `dolgi_krutoi`, `hauptbahnhof`, `roter_platz`, `zentrale_anlegestelle` |
| `hauptbahnhof` | `flugplatz_siedlung`, `platz_9_januar`, `roter_platz` |
| `roter_platz` | `platz_9_januar`, `hauptbahnhof`, `zentrale_anlegestelle`, `zariza` |
| `zentrale_anlegestelle` | `platz_9_januar`, `roter_platz`, `~krasnaja_sloboda` |
| `zariza` | `roter_platz`, `suedbahnhof`, `woroponowo` |
| `suedbahnhof` | `zariza`, `getreidesilo`, `minina`, `woroponowo` |
| `getreidesilo` | `suedbahnhof`, `minina` |
| `minina` | `suedbahnhof`, `getreidesilo`, `kuporosnoje` |
| `kuporosnoje` | `minina`, `beketowka`, `woroponowo` |
| `beketowka` | `kuporosnoje`, `abganerowo`, `sarpa_seen`, `~achtuba` |
| `krasnaja_sloboda` | `achtuba`, `~rynok_spartanowka`, `~ljudnikow_insel`, `~uebergang_62`, `~zentrale_anlegestelle` |
| `gorodischtsche` | `siedlung_traktorenwerk`, `siedlung_barrikady`, `gumrak`, `kotluban`, `wertjatschi` |
| `gumrak` | `gorodischtsche`, `flugplatz_siedlung`, `pitomnik`, `woroponowo` |
| `pitomnik` | `gumrak`, `woroponowo`, `karpowka` |
| `woroponowo` | `gumrak`, `pitomnik`, `zariza`, `suedbahnhof`, `kuporosnoje`, `karpowka`, `abganerowo` |
| `kotluban` | `rynok_spartanowka`, `gorodischtsche`, `wertjatschi` |
| `wertjatschi` | `kotluban`, `gorodischtsche`, `kletskaja`, `kalatsch` |
| `kletskaja` | `wertjatschi`, `kalatsch` |
| `kalatsch` | `wertjatschi`, `kletskaja`, `karpowka`, `tschir` |
| `karpowka` | `kalatsch`, `pitomnik`, `woroponowo` |
| `tschir` | `kalatsch`, `kotelnikowo` |
| `abganerowo` | `woroponowo`, `beketowka`, `sarpa_seen`, `kotelnikowo` |
| `sarpa_seen` | `abganerowo`, `beketowka`, `~achtuba` |
| `kotelnikowo` | `abganerowo`, `tschir` |
| `achtuba` | `krasnaja_sloboda`, `~beketowka`, `~sarpa_seen` |

### 6.4 Wirtschaft und Rekrutierung in Stalingrad

| | Deutsche Seite | Sowjetische Seite |
|---|---|---|
| Hauptquelle | Bahn bei `tschir` | Ostufer bei `achtuba` |
| Weitere Quellen | Luftbrücke, nur wenn abgeschnitten und solange ein Flugplatz gehalten wird | Don-Front bei `kletskaja`, ab November stark |
| Wege in die Stadt | Über `kalatsch` und über `kotelnikowo` und `abganerowo` | Über die Wolga (Routen mit Kapazität und Risiko) |
| Rekrutierung zu Beginn | `gumrak` (Hauptquartier), `gorodischtsche`, `woroponowo` (Depots) | `achtuba` (Hauptquartier), `zariza`, `beketowka`, `kotluban`, `sarpa_seen` |
| Stärke | Mehr Nachschub und Treibstoff, kurze Wege bis zur Stadt | Mehr Personal, ab November große Zuteilungen |
| Schwäche | Zwei lange Versorgungswege durch offene Steppe | Jede Einheit für die Stadt muss über den Fluss |

Erträge in der Stadt sind klein, weil Ruinen nichts erwirtschaften. Fabriken, Bahnhöfe und Flugplätze bringen spürbar mehr, die Hauptlast tragen aber die Quellen. Der Wert eines Stadtsektors liegt in Siegpunkten, Einrichtungen und seiner Lage zu den Anlegestellen.

### 6.5 Nachschub: Übersetzen über die Wolga

Alles, was die sowjetische Seite in der Stadt braucht, kommt vom Ostufer. Wer dort rekrutiert, hat die Einheit noch nicht in der Stadt. Das macht jede Anlegestelle zu einem Ziel, das man nicht verlieren darf.

- **Routen:** vier Flussrouten von `krasnaja_sloboda` zu den Ufersektoren, zwei weitere von `achtuba` in den Süden. Jede hat eine Kapazität je Runde und ein Grundrisiko. Der Ausbau der Anlegestelle erhöht die Kapazität.
- **Zwei Dinge teilen sich die Kapazität:** die laufende Versorgung der Armeen auf dem Westufer (Unterhalt und Auffrischung) und der Transport neuer Armeen. Wer eine Armee hinüberschickt, versorgt in dieser Runde weniger.
- **Entscheidung des Spielers je Runde:** was übersetzt, über welche Route, und ob nur nachts (Regelfall) oder auch am Tag (doppelte Kapazität, dreifaches Risiko).
- **Risiko:** Je Überfahrt wird gewürfelt. Ein Teil geht verloren, Soldaten dauerhaft. Das Risiko steigt, wenn die deutsche Seite einen Sektor hält, der die Route beobachtet (`beobachtet_von`, vor allem der Mamajew-Hügel), wenn ein benachbarter Ufersektor deutsch ist, und in den Phasen mit starker Luftwaffe (September, Oktober).
- **Eis:** Ab Anfang November senkt Treibeis die Kapazität stark. Ab Mitte Dezember trägt das Eis, dann sind Kapazität hoch und Risiko gering.
- **Verlust der Anlegestelle:** Die Route ist geschlossen. Hält die deutsche Seite alle vier Ufersektoren der Stadt, hat sie sofort gewonnen.
- **Später möglich:** das Übersetzen selbst als kurzes 3D-Szenario (Landung unter Beschuss).

Im Code ist „Flussübergang“ keine Sonderregel für Stalingrad, sondern eine von mehreren Routenarten mit denselben Schritten (Kapazität, Risiko, Verluste, Ankunft). Landweg, Luftbrücke und später Seeweg unterscheiden sich nur in einzelnen Schritten.

**Die deutsche Seite** hat das spiegelbildliche Problem, sobald ihre Wege über Kalatsch und Abganerowo fallen: Alle Sektoren östlich davon sind abgeschnitten. Dann liefert nur noch die Luftbrücke, mit einem Bruchteil des Bedarfs und nur an gehaltene Flugplätze. Armeen im Kessel lassen sich kaum noch auffrischen und verlieren jede Runde Stärke. Die Entsatzarmee bei Kotelnikowo gibt dem Spieler die Möglichkeit, den Weg wieder zu öffnen.

### 6.6 Verstärkung im Gefecht

Heute (`ReinforcementManager`): Nachschubpunkte fließen laufend (0,5 je Sekunde plus 1,25 je gehaltener Flagge), man fordert beliebige Trupptypen an, sie treffen nach 15 Sekunden am eigenen Kartenrand ein, höchstens 6 Trupps je Seite.

In der Kampagne bleibt der Ablauf gleich, nur die Quelle ändert sich:

| | Freies Gefecht (wie heute) | Kampagne |
|---|---|---|
| Was man anfordern kann | Jeden Trupptyp, beliebig oft | Nur die Einheiten der eigenen Armee und der verstärkenden Armeen, die noch nicht auf dem Feld stehen, jede einmal |
| Stärke beim Eintreffen | Sollstärke | Ist-Stärke der Einheit (ein angeschlagener Trupp kommt mit 6 von 10 Mann) |
| Kosten | Kosten des Typs | Kosten des Typs, anteilig zur Ist-Stärke |
| Punkte zu Beginn und Zufluss | Feste Werte | Aus dem Versorgungszustand des Sektors (versorgt, knapp, abgeschnitten), dem Depot und der Erschöpfung |
| Wo sie eintreffen | Eigener Kartenrand | Eigene Armee am eigenen Rand, verstärkende Armeen an dem Rand, der zu ihrem Sektor zeigt |
| Anzeige | Liste der Typen | Liste der Einheiten mit Namen, Stärke, Erfahrung |

Die Punkte im Gefecht bleiben als Bremse erhalten, damit die Reserve nicht auf einmal erscheint. Sie werden der Kasse der Strategiekarte nicht abgezogen, damit ein Gefecht nicht doppelt kostet. Wer eine Einheit nicht anfordert, setzt sie keinem Risiko aus. Die Gegner-KI fordert auf dieselbe Weise aus ihrer Armee an.

### 6.7 Ausrüstung im Zeitraum und Befund zu den heutigen Trupps

| Trupp (Zweig `gameplay/trupps-verstaerkung`) | Heute | Herbst 1942 | Vorschlag für Stalingrad |
|---|---|---|---|
| MG-Trupp, deutsch | MG 42 | MG 42 erst in Einführung, Standard war das MG 34 | MG 34 |
| Panzerabwehrtrupp, deutsch | Panzerfaust | Erst ab 1943 | Panzerbüchse 39 und geballte Ladung, ab November Hafthohlladung. Braucht neue Waffen |
| Eliteinfanterie, deutsch | Fallschirmjäger mit FG 42 | FG 42 ab 1943, keine Fallschirmjäger in der Stadt | Sturmpioniere mit MP 40, Sprengladungen, Flammenwerfer (neu) |
| Sturmtrupp, sowjetisch | PPSch-41 und PPS-43 | PPS-43 ab 1943 | Nur PPSch-41 |
| Panzerabwehrtrupp, sowjetisch | PTRD-41 | Passt | Unverändert |
| Übrige Trupps | Kar98k, MP 40, Mosin, DP-27, Zielfernrohrgewehre | Passt | Unverändert |
| Waffen `stg44`, `g43` | Im Waffenkatalog vorhanden | Erst 1943 und 1944 | Durch den Zeitraum gesperrt |

Fahrzeuge im Zeitraum: Die drei vorhandenen Modelle passen (T-34/76, Panzer III mit langer 5-cm-Kanone, Panzer IV mit langer 7,5-cm-Kanone). Sinnvolle Ergänzungen später: Sturmgeschütz III, auf sowjetischer Seite T-70 und KW-1, dazu Geschütze (Pak, 45-mm-Panzerabwehrkanone, 76-mm-Kanone).

Folge für das freie Gefecht: keine. Dort bleiben alle Trupps, wie sie sind. Die Kampagne wählt über Datum und `rekrutierung.json` aus.

### 6.8 3D-Karten für die Sektoren

40 handgebaute Karten wären zu viel. Vorschlag in drei Stufen:

1. **Prototyp:** Jeder Sektor verweist auf die vorhandene `test_map`. So läuft die ganze Schleife, bevor es eine einzige Stadtkarte gibt.
2. **Kartentypen:** sieben Karten nach Art des Sektors (Fabrik, Wohnviertel, Höhe, Ufer, Schlucht, Bahnhof, Steppe). Der Kartengenerator erzeugt daraus über `seed` Varianten je Sektor. Die Steppe für das Umland ist nah an der heutigen Testkarte und deshalb am schnellsten fertig.
3. **Schauplätze:** eigene Karten für die bekannten Orte (Pawlow-Haus, Getreidesilo, Mamajew-Hügel, Traktorenwerk, Martinofenhalle).

Für die Stadt braucht es neue Bausteine von Graphics-Modelling (mehrstöckige Ruinen, Fabrikhallen, Schutt, Gleise, Steilufer, Wasser) und Erweiterungen im Kartenformat des Terrain-Builders. Das ist der größte Arbeitsblock der Kampagne. Die Einrichtung „Stellungen“ und die Haltung „Eingraben“ lassen sich über die vorhandenen Feldstellungen der Pioniere und Sandsäcke darstellen.

### 6.9 Sieg

- **Siegpunkte** je gehaltenem Sektor und Runde, gewichtet (Fabriken, Mamajew-Hügel, Anlegestellen, Zentrum zählen mehr). Gewertet wird am Ende der Kampagne oder des Kapitels.
- **Sofortsieg deutsch:** alle vier Ufersektoren der Stadt gehalten.
- **Sofortsieg sowjetisch:** kein deutsches Hauptquartier mehr und alle deutschen Armeen in der Stadt abgeschnitten oder aufgerieben.

---

## 7. Prüfsteine für das Format: Kursk und Pazifik

Die beiden Beispiele zeigen, ob das Format trägt, ohne dass der Code Stalingrad kennt.

### 7.1 Kursk (Juli und August 1943)

| Thema | Umsetzung mit demselben Format |
|---|---|
| Karte | Sektoren sind Dörfer, Höhen und Stellungslinien (zum Beispiel Ponyri, Olchowatka, Prochorowka, Obojan). Größerer Maßstab, gleiche Datenstruktur |
| Zeitraum | 5.7.1943 bis Ende August (Angriff „Zitadelle“, danach die sowjetischen Gegenoffensiven). Kürzere Runden, zum Beispiel ein Tag |
| Seiten | Dieselben Fraktionen wie Stalingrad, also keine neuen Modelle und Stimmen für die Infanterie |
| Rekrutierung | Der Zeitabschnitt schaltet neue Einträge frei: MG 42 als Standard, auf deutscher Seite Tiger, Panther, Ferdinand, auf sowjetischer SU-152, SU-122, SU-76. Neue Fahrzeugmodelle nötig |
| Wirtschaft | Treibstoff wird zur knappen Ressource. Die sowjetische Seite beginnt mit vielen fertigen Einrichtungen „Stellungen“ in drei Linien |
| Versorgung | Landwege (Straße, Bahn). Keine neue Routenart |
| Sektormerkmale | Neu: `minenfeld`, `pak_riegel`. Das sind neue Klassen, keine Änderung am Format |
| 3D-Karten | Offenes Gelände mit Gräben, nahe an der heutigen Testkarte. Deutlich weniger Aufwand als die Stadt |

Kursk ist deshalb die sinnvolle zweite Kampagne: wenig neue Technik, aber ein ganz anderes Spielgefühl (Panzer, weite Sicht), das Panzer-Spiellogik voraussetzt.

### 7.2 Pazifik: Japan gegen USA

Vorschlag für den Schauplatz: Guadalcanal (August 1942 bis Februar 1943). Die Insel hat wenige, klare Schlüsselorte (Flugfeld Henderson Field, die Höhenrücken südlich davon, der Fluss Matanikau) und eine Versorgungslage, die Stalingrad spiegelt: Beide Seiten hängen am Seeweg, die japanische Seite versorgt sich nachts mit schnellen Schiffen.

| Thema | Was neu gebraucht wird |
|---|---|
| Fraktionen | Zwei neue Einträge in `fraktionen.json` und zwei Ausrüstungsdateien. **Code:** `Faction.Id` und alles, was heute von genau zwei Parteien ausgeht (siehe Abschnitt 9.3) |
| Grafik | Soldatenmodelle, Uniformfarben, Waffenmodelle (zum Beispiel Springfield, Garand, BAR, Arisaka, leichtes MG Typ 96), Flaggenoptik, Trupp-Icons |
| Audio | Stimmen in zwei weiteren Sprachen, Schussklänge |
| Karten | Dschungel, Strand, Flussläufe, Wasser. Neue Bausteine und Bewuchs |
| Wirtschaft | Fast alle Einnahmen kommen über See. Der Flugplatz ist die Einrichtung, um die sich alles dreht: Wer ihn hält, erhöht das Risiko der gegnerischen Seeroute |
| Versorgung | Neue Routenart `see` (Konvoi mit Risiko durch gegnerische Luft- und Seeherrschaft). Im Format schon vorgesehen |
| Rekrutierung | Dieselben acht Trupp-Kennungen mit anderen Namen und Ausstattungen. Zusätzliche Typen je Fraktion sind möglich (zum Beispiel Granatwerfertrupp), das Format erlaubt beliebige Kennungen |

Der Pazifik ist am Format gemessen einfach und am Aufwand gemessen der größte Schritt, weil fast alle Arbeit bei Grafik, Audio und Karten liegt.

---

## 8. Schnittstelle zwischen Strategieebene und 3D-Gefecht

### 8.1 Grundsatz

Die Strategieebene weiß nichts über Soldaten, Wegfindung oder Flaggenregeln. Das Gefecht weiß nichts über Sektoren, Armeen, Ressourcen oder Runden. Beide kennen nur zwei reine Datenobjekte und eine kleine abstrakte Klasse:

```mermaid
sequenceDiagram
    participant S as Strategieebene
    participant G as BattleGateway
    participant B as 3D-Gefecht
    S->>G: start(BattleRequest)
    G->>B: Karte laden, Auftrag übergeben
    B->>B: Aufstellen, kämpfen, mitzählen
    B->>G: BattleResult
    G->>S: finished(BattleResult)
    S->>S: Ergebnis auf den Spielstand anwenden
```

### 8.2 Gefechtsauftrag (`BattleRequest`)

Unveränderlich, nur Daten, als Wörterbuch und damit als JSON speicherbar.

| Feld | Inhalt |
|---|---|
| `battle_id` | Eindeutige Kennung (Kampagne, Runde, Sektor) |
| `seed` | Startwert für alle Zufallsentscheidungen |
| `map_scene` | Pfad der 3D-Karte |
| `conditions` | Datum, Tageszeit, Wetter, Zerstörungsgrad, Stufe der Stellungen des Verteidigers (für Licht, Sichtweite, Kartenvariante, vorbereitete Feldstellungen) |
| `rules` | Siegpunkte zum Sieg, Zeitlimit, Rückzug erlaubt, Höchstzahl gleichzeitiger Trupps |
| `objectives` | Je Flagge: Marker (`Flag1` …), Besitzer zu Beginn, Stand der Kontrolle |
| `sides` | Genau zwei Einträge, siehe unten |

Je Seite (`BattleSide`):

| Feld | Inhalt |
|---|---|
| `faction` | Fraktion (heute `Faction.Id`) |
| `controller` | Spieler oder KI |
| `role` | Angreifer oder Verteidiger |
| `entry` | Wo die Seite beginnt (Markergruppe der Karte, heute `PlayerSquad1`, `PlayerReinforcement1..n` und die Gegenstücke) |
| `start_units` | Einheiten, die zu Beginn auf der Karte stehen (Auswahl aus der Armee oder die Garnison) |
| `reserve_units` | Einheiten, die über das Verstärkungssystem angefordert werden können: der Rest der Armee und verstärkende Armeen, jeweils mit ihrem Eintreffrand |
| `supply_start`, `supply_factor` | Nachschubpunkte zu Beginn und Faktor auf den Zufluss |

Je Einheit (`BattleUnit`): `unit_id` (kampagnenweit eindeutig), `type_id` (`SquadTypes`), `name`, `soldiers` (Rolle und Waffe je lebendem Soldaten, gleiche Form wie `FactionFactory.loadout_for`), `experience`, `grenades_per_soldier`, `entry` (falls abweichend). Fahrzeuge kommen später als eigene Liste dazu.

Die Strategieebene übersetzt alles, was das Gefecht nicht kennen soll, in diese Felder: Versorgung und Erschöpfung werden zu `supply_start` und `supply_factor`, die Einrichtung „Stellungen“ und die Haltung „Eingraben“ zu einer Stufe in `conditions`, Armeen aus Nachbarsektoren zu Einträgen in `reserve_units`.

Der Auftrag prüft sich selbst (`validate()`): zwei Seiten, eindeutige Kennungen, bekannte Typen und Waffen, mindestens eine Start-Einheit je Seite, Karte vorhanden.

### 8.3 Gefechtsergebnis (`BattleResult`)

| Feld | Inhalt |
|---|---|
| `battle_id` | Wie im Auftrag |
| `winner` | Seite 0 oder 1, −1 bei Unentschieden |
| `reason` | `score`, `elimination`, `draw` (wie heute `GameEvents.match_ended`), neu `time` und `retreat` |
| `duration_s` | Dauer |
| `objectives` | Je Flagge: Besitzer und Kontrolle am Ende |
| `sides[].units` | Je Einheit aus dem Auftrag: `unit_id`, eingesetzt ja oder nein, lebend, gefallen, verwundet |
| `sides[].supply_spent` | Verbrauchte Nachschubpunkte (Grundlage für die Beute) |
| `map_changes` | Später: gefallene Bäume, zerstörte Häuser, neue Krater (für bleibende Zerstörung) |

Zusicherungen, die jeder Test prüfen kann: Jede Einheit aus dem Auftrag kommt genau einmal vor. Lebend plus gefallen ergibt die Stärke aus dem Auftrag. Nicht eingesetzte Einheiten haben keine Verluste. Der Sieger passt zum Flaggenstand und zum Grund.

### 8.4 Tor zum Gefecht (`BattleGateway`)

```gdscript
## Führt ein Gefecht aus und meldet das Ergebnis. Die Strategieebene kennt
## nur diese Klasse (Entwurfsmuster: Strategie).
@abstract
class_name BattleGateway
extends RefCounted

## Das Gefecht zu [param request] ist beendet.
signal finished(result: BattleResult)

## Startet das Gefecht zu [param request].
@abstract func start(request: BattleRequest) -> void
```

| Umsetzung | Zweck |
|---|---|
| `SceneBattleGateway` | Wechselt in die 3D-Karte, wartet auf das Ende, kehrt zur Strategiekarte zurück |
| `AutoResolveGateway` | Berechnet das Ergebnis aus Stärke, Einheitentypen, Erfahrung, Stellungen und Versorgung. Für Gefechte, die der Spieler nicht selbst spielen will, für den Kräftevergleich im Dialog vor dem Gefecht und für die Tests |
| `ScriptedBattleGateway` | Liefert ein vorgegebenes Ergebnis. Nur für Tests |

### 8.5 Einbindung in den bestehenden Code

Ziel ist, dass das freie Gefecht (F5 auf der Testkarte) und die vorhandenen Tests unverändert laufen.

| Stelle heute | Vorschlag |
|---|---|
| `GameSetup` legt fest, was gebaut wird (Starttrupps, Flaggen, Regeln), mit festen Werten und Exporten | `GameSetup` baut aus einem `BattleRequest`. Liegt keiner vor, erzeugt es aus seinen Exporten den heutigen Standardauftrag. Verhalten ohne Kampagne bleibt gleich |
| Keine Übergabe zwischen Szenen | Autoload `BattleSession`: hält den offenen Auftrag über den Szenenwechsel und nimmt das Ergebnis entgegen |
| `ReinforcementManager.request(faction, type_id)` kauft aus dem Katalog | Neue austauschbare Quelle: `CatalogSource` (heute) und `RosterSource` (Reserve aus dem Auftrag, Anforderung über `unit_id`). Signale und Lieferung bleiben, der Vertrag mit Audio (`reinforcement_requested`, `_arrived`, `_denied`) ändert sich nicht |
| Verstärkung trifft an `PlayerReinforcement1..n` ein | Zusätzliche Markergruppen für weitere Kartenränder, damit verstärkende Armeen von ihrer Seite kommen. Abstimmung mit dem Terrain-Builder |
| `SquadBuilder` baut einen Trupp nach Typ in Sollstärke | Zusätzlicher Weg: Trupp aus einer vorgegebenen Soldatenliste bauen (für angeschlagene Trupps) |
| `ConquestRules` und `CapturePoint` beginnen neutral | Startbesitz und Kontrolle je Flagge aus dem Auftrag, Zeitlimit als weitere Endbedingung |
| Feldstellungen entstehen nur durch Pioniere im Gefecht | Bei Stellungen im Auftrag stehen zu Beginn Feldstellungen an den Flaggen des Verteidigers |
| Niemand zählt Verluste je Trupp über das Gefecht hinweg | Neuer Beobachter `BattleRecorder`: hört auf `ReinforcementManager.squad_arrived`, `GameEvents.soldier_died`, `soldier_hit` und `match_ended` und baut daraus das `BattleResult`. Soldat und Trupp werden nicht geändert |
| `match_ended(winner, reason)` kennt drei Gründe | Zwei neue Gründe `time` und `retreat`. Audio muss dafür nichts ändern, kann aber eigene Klänge zuordnen |
| Start nur über die Hauptszene | Zusätzlich Start aus einer Auftragsdatei (`-- --battle=res://…json`), um einen Sektor ohne Strategiekarte zu spielen oder zu testen |

### 8.6 Unabhängig testbar

| Was | Wie | Braucht |
|---|---|---|
| Strategieregeln (Bewegung, Rekrutierung, Einnahmen, Unterhalt, Versorgung, Rundenablauf, Sieg) | Unit-Tests auf dem reinen Modell mit `ScriptedBattleGateway` | Weder Szene noch 3D |
| Ganze Kampagne im Schnelldurchlauf | KI gegen KI mit `AutoResolveGateway`, fester Startwert, Zusicherungen (keine Armee in zwei Sektoren, Kasse nie negativ ohne Defizitfolgen, Kampagne endet) | Kein 3D |
| 3D-Gefecht | Auftragsdateien unter `tests/fixtures/battles/`, Gefecht in der Sandbox oder auf der Testkarte, Prüfung der Zusicherungen aus 8.3 | Keine Strategieebene |
| Vertrag | Auftrag und Ergebnis nach JSON und zurück ohne Verlust, `validate()` erkennt jeden Fehlerfall | Nichts |
| Kampagnendaten | Prüfer aus 5.8 über alle Ordner unter `data/campaigns/` | Nichts |
| Berechnete Gefechte | Gleicher Startwert ergibt gleiches Ergebnis, die stärkere Seite gewinnt häufiger | Nichts |

Alles lässt sich headless im Cloud-Container ausführen, wie die bisherigen Tests. Tests schreibt weiterhin nur Testing-QA auf Anweisung.

---

## 9. Architektur, Entwurfsmuster und Zuständigkeiten

### 9.1 Schichten

```
Oberfläche Strategiekarte       scenes/strategy/, scripts/strategy/ui/
        │  hört auf Signale, erteilt Befehle
Regeln und Ablauf               scripts/strategy/rules/, scripts/strategy/ai/
        │
Spielstand (veränderlich)       scripts/strategy/model/        reine Objekte ohne Knoten
        │  verweist auf
Kampagnendaten (unveränderlich) scripts/strategy/data/  ←  data/catalog/, data/campaigns/
        │
Schnittstelle zum Gefecht       scripts/battle/                BattleRequest, BattleResult, BattleGateway
        │
3D-Gefecht (besteht)            scripts/core/, units/, objectives/, ai/ …
```

Der Spielstand und die Regeln hängen an keinem Szenenknoten. Das macht sie ohne Engine-Fenster testbar und die Oberfläche austauschbar.

### 9.2 Entwurfsmuster

| Muster | Wo | Wozu |
|---|---|---|
| **Fliegengewicht** | `CampaignDefinition`, `SectorDefinition`, `FactionDefinition`, `FacilityType`, `RecruitOffer`, Ausrüstungseinträge. Veränderlicher Zustand getrennt in `SectorState`, `ArmyState`, `UnitState`, `Treasury` | Daten einmal laden und teilen, wie `WeaponData` und `WeaponHandler` |
| **Befehl** | `StrategicCommand` mit `MoveArmyCommand`, `AttackSectorCommand`, `RecruitUnitCommand`, `BuildFacilityCommand`, `TransferUnitsCommand`, `SetStanceCommand`, `ShipAcrossCommand`, `DisbandUnitCommand` | Spieler und KI nutzen dieselben Befehle, Rücknahme vor dem Rundenende, Protokoll |
| **Kompositum** | `Army` und `Garrison` als Gruppen von `UnitState` hinter einer gemeinsamen Schnittstelle (Stärke, Unterhalt, Bewegungspunkte) | Kassen- und Kampfkraftrechnung behandeln eine Einheit, eine Armee und alle Armeen einer Seite gleich |
| **Zustand** | `TurnPhase` mit Rundenbeginn, Zug des Spielers, Zug der KI, Rundenende. Kontext `TurnSequencer` | Was erlaubt ist, hängt von der Phase ab |
| **Strategie** | `SupplyRoute` (Land, Fluss, Luft, See), `BattleGateway` (3D, berechnet, vorgegeben), `ReinforcementSource` (Katalog, Reserve), `StrategicAI`, `ArmyStance` | Austauschbar, ohne den Aufrufer zu ändern |
| **Schablonenmethode** | `SupplyRoute.deliver()` mit den Schritten Kapazität, Risiko, Verluste, Ankunft. `TurnStart.run()` mit Ereignissen, Versorgung, Einnahmen, Unterhalt, Auffrischung | Fester Ablauf, je Routenart andere Einzelschritte |
| **Erbauer** | `BattleRequestBuilder` (Direktor: die Kampfauslösung) | Auftrag Schritt für Schritt aus Sektor, Armeen, Versorgung und Szenario bauen |
| **Abstrakte Fabrik** | `FactionFactory` bleibt. Neue konkrete Fabrik `CatalogFactionFactory`, die Ausstattungen aus dem Katalog zum Datum liefert | Zeitabhängige Bewaffnung ohne Änderung am `SquadBuilder` |
| **Beobachter** | Signale am Spielstand (`sector_owner_changed`, `army_moved`, `treasury_changed`, `turn_started`), `BattleRecorder` an `GameEvents` | Oberfläche und Audio hören zu, die Regeln kennen sie nicht |
| **Vermittler** | `StrategyMapController` | Verbindet Kartenansicht, Auswahl, Armee- und Rekrutierungsfenster, Befehle und Dialoge, wie der `PlayerController` im Gefecht |
| **Memento** | `CampaignState.to_dict()` und `from_dict()` | Spielstand speichern, laden, Befehle zurücknehmen |
| **Fassade** | `CampaignRepository` (lädt und prüft Kampagnen), Autoload `CampaignSession` | Ein Einstieg für alles, was eine Kampagne betrifft |
| **Einzelstück** | Autoloads `CampaignSession`, `BattleSession` | Je eine Instanz, die den Szenenwechsel überlebt |

### 9.3 Mehr als zwei Fraktionen

Für Stalingrad und Kursk muss an den Fraktionen nichts geändert werden. Für den Pazifik gibt es drei Stellen, die heute von genau zwei Parteien ausgehen:

- `Faction.Id` hat zwei Werte und `Faction.opponent_of` rechnet den Gegner aus. Vorschlag: Werte anhängen (0 und 1 bleiben), den Gegner liefert das Gefecht aus dem Auftrag.
- Die Kontrolle einer Flagge läuft von −1 (sowjetisch) bis +1 (deutsch), auch im Vertrag mit der Flaggenoptik. Vorschlag: −1 und +1 stehen für Seite 0 und Seite 1 des Gefechts, die Optik bekommt die Fraktionen dazu.
- Stimmen und Funk liegen unter `de` und `ru`. Der Ordner kommt künftig aus `fraktionen.json`.

Das sind Vertragsänderungen zwischen Gameplay-Logic, Graphics-Modelling und Audio-Design. Sie stehen erst an, wenn der Pazifik angegangen wird.

### 9.4 Zuständigkeiten (Vorschlag)

| Bereich | Vorschlag |
|---|---|
| `scripts/strategy/*`, `scenes/strategy/*`, `data/*`, `docs/KAMPAGNENFORMAT.md` | Neuer Agent „Strategy-Campaign“ |
| `scripts/battle/*` und die Änderungen an `GameSetup`, `ReinforcementManager`, `SquadBuilder`, `ConquestRules` | Gameplay-Logic |
| Kartenbild der Strategiekarte, Figuren der Armeen, Symbole für Einrichtungen und Ressourcen, Stadt-Bausteine | Graphics-Modelling |
| Sektorkarten, Erweiterung des Kartenformats, zusätzliche Eintreffränder | Terrain-Builder |
| Klänge der Strategiekarte, Stimmen neuer Fraktionen | Audio-Design |
| Tests für Datenprüfung, Regeln, Vertrag | Testing-QA, auf Anweisung |

Der Vertrag aus Abschnitt 8 (Felder von `BattleRequest` und `BattleResult`) gehört nach der Abstimmung in `HANDOFF.md` unter „Verträge“.

---

## 10. Empfohlene Umsetzungsreihenfolge

Voraussetzungen außerhalb dieses Konzepts: Der Zweig `gameplay/trupps-verstaerkung` ist gemergt. Spiellogik für Panzer ist für die Meilensteine 1 bis 5 nicht nötig.

| Nr. | Meilenstein | Inhalt | Ergebnis, das der Nutzer prüfen kann |
|---|---|---|---|
| 1 | **Gefechts-Schnittstelle** | `BattleRequest`, `BattleResult`, `BattleSession`, `GameSetup` baut aus dem Auftrag, `BattleRecorder`, `RosterSource`, Start aus Auftragsdatei | Ein Gefecht mit vorgegebenen, angeschlagenen Trupps und begrenzter Reserve auf der Testkarte. Am Ende eine Verlustliste je Trupp |
| 2 | **Datenformat und Katalog** | Laden und Prüfen, Fraktionen, Ausrüstung je Zeitabschnitt für beide Fraktionen 1942 und 1943, `CatalogFactionFactory`, `docs/KAMPAGNENFORMAT.md` | Dasselbe Gefecht mit Datum: im September 1942 kein MG 42 und keine Panzerfaust |
| 3 | **Strategieregeln ohne Oberfläche** | Spielstand, Armeen, Bewegung mit Bewegungspunkten, Kasse mit Einnahmen und Unterhalt, Rekrutierung, Versorgung über Land- und Flussroute, Kampfauslösung, berechnete Gefechte, Speichern. Mini-Kampagne mit den 9 Kernsektoren | Protokoll einer ganzen Mini-Kampagne KI gegen KI im Testlauf, mit Kassenstand je Runde |
| 4 | **Strategiekarte spielbar** | 2D-Karte mit Armeefiguren, Armee- und Rekrutierungsfenster, Kassenanzeige, Rundenende, Dialog vor dem Gefecht, Wechsel in die 3D-Karte und zurück. Jeder Sektor nutzt vorerst die Testkarte | Erste durchgehend spielbare Schleife: rekrutieren, Armee zusammenstellen, ziehen, kämpfen, Verluste bleiben |
| 5 | **Stalingrad-Inhalte** | Alle 40 Sektoren, Startarmeen, Rekrutierungslisten, Ereignisse, Luftbrücke, Einrichtungen bauen, strategische KI mit Phasenrahmen, Kapitel, Quellenliste | Kampagne von September bis Februar auf Platzhalterkarten |
| 6 | **Karten** | Steppe für das Umland, Stadt-Bausteine, die Kartentypen der Stadt, danach die bekannten Schauplätze | Gefechte sehen nach Stalingrad aus |
| 7 | **Ausbau** | Kommandeure mit Eigenschaften, Erfahrung, Verwundete, bleibende Zerstörung, Rückzugsbefehl, Kampagnenauswahl, Übersetzen als 3D-Szenario, Treibstoff und Fahrzeuge | |
| 8 | **Kursk** | Neuer Kampagnenordner, neue Fahrzeuge, neue Sektormerkmale. Setzt Panzer-Spiellogik voraus | Beweis, dass eine zweite Kampagne ohne Umbau geht |
| 9 | **Pazifik** | Mehr als zwei Fraktionen (9.3), neue Modelle, Stimmen, Karten, Seeroute | |

Warum diese Reihenfolge: Meilenstein 1 nützt sofort, auch wenn die Strategiekarte nie käme (frei einstellbare Gefechte, Verlustbilanz). Die Meilensteine 3 und 4 trennen Regeln und Oberfläche, damit Fehler in Wirtschaft und Versorgung ohne Klicken gefunden werden. Die teuren Inhalte (Karten, Modelle) kommen erst, wenn die Schleife nachweislich Spaß macht.

---

## 11. Offene Fragen an den Nutzer

**Vor Meilenstein 1 bis 3 zu klären:**

1. **Bewegung:** Von Sektor zu Sektor mit Bewegungspunkten (Empfehlung, wie die frühen Total-War-Teile), oder freie Bewegung über eine durchgehende Karte wie in den späteren Teilen? Die freie Bewegung ist deutlich aufwendiger.
2. **Kartenausschnitt Stalingrad:** Stadt mit Umland bis zum Don, 40 Sektoren (Empfehlung, gibt Raum für Armeen und macht die Einschließung spielbar), oder nur die Stadt mit 30 Sektoren?
3. **Armeegröße:** Passen bis zu 12 Einheiten je Armee, von denen höchstens 6 gleichzeitig im Gefecht stehen? Sollen Kommandeure Namen, Eigenschaften und Aufstieg bekommen oder nur ein Platzhalter sein?
4. **Ressourcen:** Drei Ressourcen (Nachschub als Geld, Personal, Treibstoff), zunächst die ersten beiden (Empfehlung), oder nur eine einzige Währung?
5. **Freiheit der Rekrutierung:** Frei innerhalb der Liste des Zeitabschnitts mit wenigen Obergrenzen (Empfehlung), oder ganz frei, auch wenn dann zum Beispiel reine Elitearmeen möglich sind?
6. **Einrichtungen:** Soll der Spieler in Sektoren bauen können (Depot, Lazarett, Werkstatt, Stellungen), oder sind Einrichtungen fest vorgegeben und nur Stellungen ausbaubar?
7. **Datenformat:** JSON mit deutschen Schlüsseln wie bei `karte.json` (Empfehlung) oder Godot-Ressourcen, die man im Editor bearbeitet?
8. **Anachronismen:** Einverstanden, dass die Kampagne Stalingrad Panzerfaust, FG 42, MG 42 und PPS-43 sperrt und dafür neue Waffen braucht (Panzerbüchse 39, Sprengladung, Flammenwerfer), während das freie Gefecht alles behält?
9. **Zuständigkeit:** Ein neuer Agent für Strategieebene und Kampagnendaten (Empfehlung), oder übernimmt das Gameplay-Logic?
10. **Berechnete Gefechte:** Darf der Spieler jedes Gefecht berechnen lassen, oder nur kleine?

**Vor Meilenstein 5 zu klären:**

11. **Spielbare Seite:** Beide Seiten spielbar (Empfehlung), oder zunächst nur eine?
12. **Länge:** Drei Tage je Runde und 48 Runden für die ganze Kampagne, dazu einzeln spielbare Kapitel? Oder lieber kürzer?
13. **Historischer Rahmen:** Zuteilungen, Entsatzarmee und Frost treten zum historischen Datum ein, alles auf der Karte ist offen (Empfehlung). Oder soll auch das frei sein?
14. **Verzicht auf Forschung und Diplomatie:** Einverstanden, dass neue Ausrüstung mit dem Kalender kommt und es keinen Technologiebaum gibt?
15. **Verwundete:** Kehren sie nach zwei Runden zurück, oder zählt nur lebend und gefallen?
16. **Speichern:** Freies Speichern oder ein Modus ohne Zurückladen nach verlorenen Gefechten?
17. **Kartenbild:** Gezeichnete Lagekarte im Stil der Zeit, erzeugt aus den Sektordaten (Empfehlung, keine fremden Karten wegen der Rechte)?

**Später:**

18. **Häuserkampf:** Sollen Soldaten Gebäude und Stockwerke betreten können? Für Stalingrad wäre das prägend, es betrifft aber Wegfindung, Deckung, Sicht, Kamera und alle Gebäudemodelle.
19. **Pazifik:** Guadalcanal als Schauplatz, oder ein anderer (Iwo Jima, Peleliu, Okinawa)? Vor oder nach Kursk?
20. **Weitere Fraktionen auf einer Seite:** zum Beispiel rumänische Armeen an den Flanken bei Stalingrad. Das Format lässt es zu, es kostet aber Modelle und Stimmen.

---

## 12. Risiken und Quellen

### 12.1 Risiken

| Risiko | Einschätzung | Gegenmaßnahme |
|---|---|---|
| Umfang der Stadtkarten und Bausteine | Hoch, größter Block | Drei Stufen aus 6.8, Schleife zuerst auf der Testkarte |
| Balance von Wirtschaft und Unterhalt | Hoch. Eine Seite, die einmal vorn liegt, wird leicht immer stärker | Alle Werte in den Daten, Schnelldurchläufe KI gegen KI, Zuteilungen zum Datum als Gegengewicht |
| Freie Rekrutierung gegen historische Plausibilität | Mittel | Zeitabschnitte, Obergrenzen, historische Startarmeen |
| Unterschiedlich große Sektoren auf einer Karte | Stadtblöcke und Landstriche nebeneinander können unstimmig wirken | Bewegungskosten je Verbindung, Stadt im Kartenbild vergrößert darstellen |
| Häuserkampf fehlt | Stalingrad ohne Kampf in Gebäuden wirkt wie Kampf zwischen Ruinen | Früh entscheiden (Frage 18). Bis dahin Ruinen als offene Deckung mit Fensterplätzen |
| Panzer haben noch keine Spiellogik | Für Stalingrad verkraftbar, für Kursk Voraussetzung | Fahrzeuge und Treibstoff im Format vorsehen, erst später füllen |
| Zu viele Gefechte je Runde | Ermüdet | Berechnete Gefechte, Unterhalt begrenzt die Zahl der Armeen |
| Strategische KI | Sie muss jetzt auch haushalten und rekrutieren. Eine schwache KI entwertet die Kampagne | Wunschzusammensetzung und Phasenrahmen aus den Daten, Schnelldurchläufe als Test |
| Zwei Parteien fest im Code | Betrifft erst den Pazifik | Abschnitt 9.3, rechtzeitig als Vertragsänderung abstimmen |
| Historische Fehler | Dieses Dokument ist nicht gegen Quellen geprüft | `QUELLEN.md` je Kampagne, bevor Daten angelegt werden |
| Darstellung | Öffentliches Repository, Thema Zweiter Weltkrieg | Wie bisher Balkenkreuz und roter Stern, keine NS-Symbole |

### 12.2 Vorschläge für die Quellenliste

- Stalingrad: David M. Glantz und Jonathan M. House, Stalingrad-Trilogie. Wassili Tschuikow, Erinnerungen an die Schlacht. Antony Beevor, „Stalingrad“. Jochen Hellbeck, „Die Stalingrad-Protokolle“. Jason D. Mark, „Island of Fire“ (Barrikady).
- Kursk: David M. Glantz und Jonathan M. House, „The Battle of Kursk“. Roman Töppel, „Kursk 1943“. Niklas Zetterling und Anders Frankson, „Kursk 1943: A Statistical Analysis“.
- Guadalcanal: Richard B. Frank, „Guadalcanal“.
