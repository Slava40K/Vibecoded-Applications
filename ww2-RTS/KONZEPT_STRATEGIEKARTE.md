# Konzept: Strategiekarte, Kampagnen und Schnittstelle zum 3D-Gefecht

Stand: 21.12.2026. Status: **Entwurf zur Abstimmung**. Dieses Dokument enthält keinen Spielcode und ändert nichts am Spiel. Die Codeausschnitte sind Vorschläge für Schnittstellen.

Grundlage sind `HANDOFF.md`, `docs/ARCHITEKTUR.md`, `docs/KARTENFORMAT.md` sowie der noch nicht gemergte Zweig `gameplay/trupps-verstaerkung` (Trupptypen, `ReinforcementManager`, drei Flaggen) und die Panzermodelle aus `PANZER_MODELLE.md`.

Hinweis zur Geschichte: Daten, Orte und Ausrüstung sind nach bestem Wissen zusammengestellt, aber in diesem Arbeitsschritt **nicht gegen Quellen geprüft**. Vor der Umsetzung gehört zu jeder Kampagne eine `QUELLEN.md` (Vorschläge in Abschnitt 12).

## Inhalt

1. Kurzfassung
2. Ziel und Abgrenzung
3. Spielablauf im Überblick
4. Die Strategieebene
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

- Das Spiel bekommt zwei Ebenen. Auf einer **2D-Strategiekarte** zieht man rundenweise Verbände von Sektor zu Sektor. Treffen eigene und feindliche Verbände in einem Sektor aufeinander, entsteht ein **3D-Gefecht** auf der Karte dieses Sektors, mit dem bekannten Spielgefühl (Trupps, Deckung, Flaggen, Verstärkung).
- **Eine Kampagne ist ein Ordner mit Daten**, kein Code. Stalingrad ist die erste, Kursk und der Pazifik (Japan gegen USA) sind weitere Ordner. Der Code kennt nur Sektoren, Verbindungen, Verbände, Nachschubrouten und Zeitabschnitte.
- **Ausrüstung hängt am Datum.** Jede Fraktion hat Listen von Waffen, Fahrzeugen und Truppausstattungen mit Gültigkeitszeitraum. Die Kampagne legt den Zeitraum fest, daraus ergibt sich, was verfügbar ist. Befund dazu: Einige heutige Trupps passen nicht in den Herbst 1942 (Panzerfaust, FG 42, MG 42 als Standard, PPS-43). Im freien Gefecht bleiben sie, in der Kampagne Stalingrad sperrt sie der Zeitraum.
- **Verluste sind dauerhaft.** Jeder Trupp eines Verbands hat eine Ist-Stärke, die nach dem Gefecht zurückgeschrieben wird. Ersatz kostet Nachschub und kommt nur in versorgten Sektoren an.
- **Nachschub ist eine allgemeine Mechanik mit austauschbaren Routenarten:** Landweg, Flussübergang, Luftbrücke, später Seeweg. In Stalingrad ist das Übersetzen über die Wolga der Flussübergang der sowjetischen Seite, die Luftbrücke nach der Einschließung die Lebensader der deutschen.
- **Das bestehende Verstärkungssystem bleibt** und bekommt in der Kampagne eine andere Quelle: statt eines freien Katalogs die Reserve des eigenen Verbands. Wer Reserven nicht einsetzt, riskiert sie nicht.
- **Die Schnittstelle besteht aus zwei Datenobjekten:** Der *Gefechtsauftrag* (Karte, Bedingungen, Aufstellung, Reserve, Ziele) geht hinein, das *Gefechtsergebnis* (Sieger, Verluste je Trupp, Flaggenstand) kommt heraus. Beide lassen sich als JSON speichern. Dadurch kann man die Strategieebene ohne 3D und das 3D-Gefecht ohne Strategiekarte testen.
- **Reihenfolge:** zuerst die Schnittstelle am 3D-Gefecht (nützt sofort, auch ohne Strategiekarte), dann Datenformat und Regeln ohne Oberfläche, dann die 2D-Karte, dann die Stalingrad-Inhalte. Die neuen Fraktionen für den Pazifik sind der letzte und größte Schritt, weil sie neue Modelle, Stimmen und Waffen brauchen.

---

## 2. Ziel und Abgrenzung

**Ziel:** Ein Rahmen, in dem einzelne Gefechte Bedeutung bekommen. Der Spieler führt über Wochen dieselben Verbände, haushaltet mit Verlusten und Nachschub und entscheidet, wo er angreift und wo er hält.

**Vorbilder (nur als Richtung, keine Kopie):**
- *Total War:* Figuren auf einer Karte ziehen, das Zusammentreffen löst die Schlacht aus, man kann sie selbst schlagen oder berechnen lassen.
- *Chain of Command:* kleine Kampagnen mit einem festen Verband, dessen Verluste von Gefecht zu Gefecht bleiben.
- *Gates of Hell, Men of War:* das 3D-Gefecht selbst. Daran ändert dieses Konzept nichts.

**Nicht Teil des Konzepts:** Spiellogik für Panzer, Häuserkampf in Gebäuden, Mehrspieler, Luftwaffe und Artillerie als eigene Einheiten auf der Strategiekarte. Wo das Konzept davon abhängt, steht es unter „Risiken“.

**Vorgaben, die gelten (aus `HANDOFF.md`):** Godot 4.8, GDScript mit Typangaben, streng objektorientiert mit GoF-Entwurfsmustern, Doc-Kommentare an allem, lose Kopplung über Signale, feste Zuständigkeiten der Agenten, Karten nur über den Kartengenerator, keine Kosten, „historisch plausibel“ statt jedes Detail zu erzwingen.

---

## 3. Spielablauf im Überblick

```mermaid
flowchart TD
    A["Kampagne wählen"] --> B["Strategiekarte: Rundenbeginn<br/>Datum, Ereignisse, Wetter"]
    B --> C["Nachschub fließt über Routen<br/>Ersatz und neue Verbände treffen ein"]
    C --> D["Befehle: Verbände ziehen,<br/>angreifen, eingraben, ruhen"]
    D --> E{"Feindliche Verbände<br/>im selben Sektor?"}
    E -- nein --> G
    E -- ja --> F{"Selbst spielen?"}
    F -- ja --> F1["3D-Gefecht auf der Sektorkarte"]
    F -- nein --> F2["Gefecht wird berechnet"]
    F1 --> G["Auswertung: Besitz, Rückzug,<br/>dauerhafte Verluste, Erschöpfung"]
    F2 --> G
    G --> H{"Kampagnenziel erreicht<br/>oder Zeit abgelaufen?"}
    H -- nein --> B
    H -- ja --> I["Kampagnenende mit Wertung"]
```

---

## 4. Die Strategieebene

### 4.1 Begriffe

| Begriff | Bedeutung |
|---|---|
| **Kampagne** | Ein Schauplatz mit eigener Strategiekarte, Zeitraum, zwei Seiten, Verbänden und Sonderregeln. Liegt vollständig in Daten. |
| **Sektor** | Ein Gebiet der Strategiekarte (zum Beispiel „Mamajew-Hügel“). Hat Besitzer, Befestigung, Zerstörungsgrad, Fassungsvermögen, Siegpunkte, Merkmale und eine 3D-Karte. |
| **Verbindung** | Weg zwischen zwei Sektoren. Hat eine Art (Land, Fluss, Luft, See), bei Nachschubrouten Kapazität und Risiko. |
| **Verband** | Die Spielfigur auf der Strategiekarte, etwa eine Kampfgruppe oder Sturmgruppe in Kompaniestärke. Besteht aus Trupps und später Fahrzeugen. |
| **Trupp** | Wie im 3D-Gefecht (`SquadType`), dazu Ist-Stärke, Erfahrung und eine kampagnenweit eindeutige Kennung. |
| **Runde** | Ein Zeitschritt der Kampagne, zum Beispiel drei Tage. |
| **Zeitabschnitt** | Datumsbereich, in dem eine Ausrüstungsliste gilt. |
| **Szenario** | Gefechtsvorlage: welche 3D-Karte, welche Ziele, wer wo beginnt. |
| **Seite** | Eine der beiden Parteien einer Kampagne. Eine Seite hat eine Fraktion (später möglich: mehrere, etwa Rumänen neben der Wehrmacht). |

### 4.2 Maßstab

- Ein Verband hat 6 bis 12 Trupps. Das passt zum heutigen Gefecht mit höchstens 6 Trupps je Seite gleichzeitig (`ReinforcementManager.max_squads`): Ein Teil beginnt auf der Karte, der Rest ist Reserve.
- Je Sektor höchstens zwei Verbände je Seite (Fassungsvermögen, je Sektor einstellbar). Der erste führt das Gefecht, der zweite stellt zusätzliche Reserve.
- Je Seite 8 bis 12 Verbände in einer großen Kampagne. Das hält die Karte übersichtlich und die Zahl der Gefechte je Runde klein.

### 4.3 Rundenablauf

Empfehlung für den Anfang: abwechselnde Züge (erst der Spieler, dann die KI). Gleichzeitige Züge sind später als weitere Ablaufvariante möglich.

1. **Ereignisse:** Das Datum rückt vor. Ereignisse der Kampagne treten ein (Wetter, Operationen, neue Ausrüstungsabschnitte).
2. **Nachschub:** Quellen erzeugen Nachschubpunkte, Routen bringen sie in die Sektoren. Jede Route kann Kapazität und Verlustrisiko haben. Sektoren ohne Verbindung zu einer Quelle sind abgeschnitten.
3. **Auffrischung:** Mit Nachschubpunkten füllt man Trupps auf oder stellt neue auf, nur in versorgten Sektoren und nur für Verbände, die in dieser Runde nicht kämpfen. Planmäßige neue Verbände treffen an ihrem Einstiegssektor ein.
4. **Befehle des Spielers:** Jeder Verband bekommt einen Befehl: *ziehen* (in einen eigenen Nachbarsektor), *angreifen* (in einen feindlichen oder umkämpften Nachbarsektor), *eingraben* (Befestigung des Sektors steigt), *ruhen* (Erschöpfung sinkt), *aufklären* (zeigt Stärke im Nachbarsektor).
5. **Befehle der KI.**
6. **Gefechte:** Für jeden Sektor, in dem nun beide Seiten stehen, entsteht ein Gefechtsauftrag. Der Spieler spielt ihn in 3D oder lässt ihn berechnen.
7. **Auswertung:** Besitzwechsel, Rückzüge, dauerhafte Verluste, Erschöpfung, Zerstörungsgrad.
8. **Siegprüfung und Speichern.**

### 4.4 Vom Gefecht zurück auf die Karte

| Ausgang im Gefecht | Folge auf der Strategiekarte |
|---|---|
| Angreifer hält am Ende alle Flaggen oder gewinnt nach Punkten | Sektor wechselt den Besitzer. Der Verteidiger zieht sich in einen eigenen Nachbarsektor zurück. Gibt es keinen, ist der Verband aufgerieben. |
| Verteidiger gewinnt | Sektor bleibt. Der Angreifer geht in seinen Ausgangssektor zurück. |
| Unentschieden, Zeit abgelaufen, oder beide halten Flaggen | Sektor ist **umkämpft**. Beide Verbände bleiben. Der Flaggenstand wird am Sektor gespeichert, das nächste Gefecht dort beginnt mit dieser Frontlinie. |
| Rückzug (neuer Befehl im Gefecht) | Wie eine Niederlage, aber die Überlebenden bleiben erhalten. |

Der gespeicherte Flaggenstand ist die einfachste Art, den Stellungskampf abzubilden: Ein Sektor wie der Mamajew-Hügel kann über viele Runden umkämpft sein, ohne dass man jedes Mal von vorn beginnt.

### 4.5 Dauerhafte Verluste, Erfahrung, Erschöpfung

- **Gefallene** fehlen dem Trupp dauerhaft. Die Ist-Stärke wird nach jedem Gefecht zurückgeschrieben.
- **Verwundete** (im Gefecht der Zustand nach dem ersten Treffer) fallen für einige Runden aus und kehren dann zurück. Vorschlag: zwei Runden, in abgeschnittenen Sektoren kehren sie nicht zurück.
- **Ersatz** kostet Nachschub. Richtwert: Truppkosten geteilt durch Sollstärke je Soldat, beim Schützentrupp also 10 Punkte. Die Währung ist dieselbe wie im Gefecht (Nachschubpunkte), damit es nur ein Preissystem gibt.
- **Aufgeriebene Trupps** (unter einem Drittel der Sollstärke) werden zusammengelegt oder aufgelöst.
- **Erfahrung:** Trupps, die Gefechte überleben, steigen in bis zu drei Stufen auf. Die Stufen wirken über Faktoren, die es schon gibt (`accuracy`, `suppression` in `SquadType`). Ersatz verwässert die Erfahrung.
- **Erschöpfung:** steigt mit jedem Gefecht und ohne Nachschub, sinkt durch Ruhen. Sie mindert im Gefecht den Start-Nachschub und in der Berechnung die Kampfkraft.

### 4.6 Sektormerkmale

Merkmale sind Schlagworte am Sektor, deren Wirkung im Code einmal festgelegt wird. Kampagnen kombinieren sie nur.

| Merkmal | Wirkung |
|---|---|
| `fabrik` | Hohe Grundbefestigung, Fahrzeuge nur eingeschränkt, Zerstörung senkt die Deckung kaum |
| `hoehe`, `beobachtung` | Besitzer sieht die Stärke in Nachbarsektoren und erhöht das Risiko beobachteter Nachschubrouten |
| `anlegestelle` | Endpunkt einer Flussroute |
| `flugplatz` | Endpunkt einer Luftroute |
| `schlucht` | Keine Fahrzeuge, Angreifer beginnt näher am Ziel |
| `stuetzpunkt` | Kleine Karte, wenige Verteidiger halten lange |
| `hauptquartier` | Verlust kostet zusätzliche Siegpunkte oder beendet die Kampagne |
| `basis` | Nachschubquelle, nicht angreifbar |

### 4.7 Strategische KI

Die KI erteilt dieselben Befehle wie der Spieler (wie im Gefecht, wo sie dieselben `UnitCommand`-Objekte nutzt). Für den Anfang genügt eine Bewertung je möglichem Befehl: Wert des Ziels (Siegpunkte, Merkmale) mal geschätztes Kräfteverhältnis, abzüglich Risiko für die eigene Versorgung. Ein geskripteter Rahmen je Kampagnenphase („greife im Oktober die Fabriken an“) sorgt für historisch plausibles Verhalten.

---

## 5. Kampagnen als Daten

### 5.1 Grundsatz

- Was sich von Schauplatz zu Schauplatz unterscheidet, steht in Dateien. Was das Spiel damit tut, steht im Code. Eine neue Kampagne mit vorhandenen Fraktionen braucht keine Zeile Code.
- **Empfohlenes Format: JSON mit `//`-Kommentaren und deutschen Schlüsseln**, wie `maps_src/<karte>/karte.json`. Gründe: Beide Rechner und alle Agenten können die Dateien ohne Godot bearbeiten, Unterschiede sind in GitHub lesbar, und ein Prüfwerkzeug kann im Cloud-Container laufen. Die Alternative (Godot-Ressourcen `.tres`) ist im Editor bequemer, aber von Hand und im Vergleich zweier Stände schlechter lesbar.
- Kennungen bleiben wie bisher englisch und stabil (`rifle`, `kar98k`, `mg34`), weil sie Vertrag mit Grafik und Audio sind.
- **Kampfwerte bleiben, wo sie sind** (`Weapons`, `SquadTypes`, `Grenades`). Die Kampagnendaten verweisen nur auf Kennungen und ergänzen Zeitraum und Zusammensetzung. So gibt es für jeden Wert genau eine Stelle.
- Beim Laden werden die Dateien geprüft und in unveränderliche, typisierte Objekte überführt (Fliegengewicht wie `WeaponData`). Der veränderliche Spielstand liegt getrennt davon.

### 5.2 Ordner

```
data/
  catalog/                       gilt für alle Kampagnen
    fraktionen.json              Fraktionen
    ausruestung/
      wehrmacht.json             Waffen, Fahrzeuge, Truppausstattungen je Zeitabschnitt
      rote_armee.json
      us_marines.json            (später)
      japan_heer.json            (später)
  campaigns/
    stalingrad/
      kampagne.json              Grunddaten, Seiten, Zeitraum, Phasen, Ereignisse, Sieg
      strategiekarte.json        Sektoren und Verbindungen
      strategiekarte.png         Kartenbild (aus den Sektordaten erzeugt)
      verbaende.json             Verbände beider Seiten mit Eintreffdatum
      nachschub.json             Quellen und Routenregeln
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
  "untertitel": "Kampf um die Stadt, September 1942 bis Februar 1943",
  "zeitraum": {"von": "1942-09-13", "bis": "1943-02-02", "tage_pro_runde": 3},
  "seiten": [
    {"id": "achse",   "fraktion": "wehrmacht",  "spielbar": true},
    {"id": "sowjets", "fraktion": "rote_armee", "spielbar": true}
  ],
  // Welche Trupptypen es in dieser Kampagne gibt, mit abweichenden Namen
  "trupptypen": {
    "achse":   {"erlaubt": ["rifle", "assault", "mg", "at", "sniper", "pioneer", "recon", "elite"],
                "namen": {"elite": "Sturmpioniertrupp"}},
    "sowjets": {"erlaubt": ["rifle", "assault", "mg", "at", "sniper", "pioneer", "recon", "elite"],
                "namen": {"elite": "Gardesturmtrupp", "assault": "Sturmgruppe"}}
  },
  "phasen": [
    {"id": "sturm",    "name": "Sturm auf die Stadt",       "von": "1942-09-13", "bis": "1942-09-26"},
    {"id": "siedlung", "name": "Kampf um die Arbeitersiedlungen", "von": "1942-09-27", "bis": "1942-10-13"},
    {"id": "fabriken", "name": "Kampf um die Fabriken",     "von": "1942-10-14", "bis": "1942-11-18"},
    {"id": "kessel",   "name": "Einschließung",             "von": "1942-11-19", "bis": "1943-01-09"},
    {"id": "ring",     "name": "Operation Ring",            "von": "1943-01-10", "bis": "1943-02-02"}
  ],
  "ereignisse": [
    {"datum": "1942-11-05", "id": "eisgang", "text": "Treibeis auf der Wolga.",
     "wirkung": [{"art": "routenfaktor", "routenart": "fluss", "kapazitaet": 0.3, "risiko": 1.5}]},
    {"datum": "1942-11-19", "id": "uranus", "text": "Die Gegenoffensive schließt die 6. Armee ein.",
     "wirkung": [{"art": "quelle_aus", "quelle": "landweg_west"}, {"art": "quelle_an", "quelle": "luftbruecke"}]},
    {"datum": "1942-12-17", "id": "eisdecke", "text": "Die Wolga ist zugefroren.",
     "wirkung": [{"art": "routenfaktor", "routenart": "fluss", "kapazitaet": 2.0, "risiko": 0.3}]}
  ],
  "sieg": {
    "art": "siegpunkte",
    "wertung_am": "ende",          // oder "phase" für Kapitel
    "sofort": [{"seite": "achse", "bedingung": "haelt_alle", "sektoren": ["uebergang_62", "zentrale_anlegestelle", "ljudnikow_insel", "rynok_spartanowka"]}]
  }
}
```

Die Arten von `wirkung` sind eine kleine, feste Liste im Code (Quelle an oder aus, Routenfaktor, Verband trifft ein, Sektormerkmal ändern, Wetter). Jede Art ist eine eigene Klasse, neue Arten kommen als neue Klassen hinzu.

### 5.6 Strategiekarte

```jsonc
// data/campaigns/stalingrad/strategiekarte.json (Auszug)
{
  "format": 1,
  "bild": "strategiekarte.png",
  "sektoren": [
    {"id": "mamajew_huegel", "name": "Mamajew-Hügel (Höhe 102,0)", "art": "hoehe",
     "flaeche": [[1010, 640], [1100, 650], [1120, 730], [1020, 740]],   // Vieleck auf dem Kartenbild
     "besitzer": "sowjets", "siegpunkte": 3, "befestigung": 2, "verbaende_max": 2,
     "merkmale": ["hoehe", "beobachtung"],
     "szenario": "hoehe", "karte": "res://scenes/maps/stalingrad_mamajew.tscn"},
    {"id": "krasnaja_sloboda", "name": "Krasnaja Sloboda (Ostufer)", "art": "basis",
     "flaeche": [[1500, 500], [1700, 500], [1700, 900], [1500, 900]],
     "besitzer": "sowjets", "merkmale": ["basis"]}
  ],
  "verbindungen": [
    {"a": "mamajew_huegel", "b": "tennisschlaeger", "art": "land"},
    {"a": "krasnaja_sloboda", "b": "uebergang_62", "art": "fluss",
     "kapazitaet": 6, "risiko": 0.15, "beobachtet_von": ["mamajew_huegel", "roter_oktober"]}
  ]
}
```

### 5.7 Verbände, Nachschub, Szenarien

```jsonc
// verbaende.json (Auszug)
{"verbaende": [
  {"id": "su_13gsd_42", "seite": "sowjets", "name": "Sturmgruppe 42. Garde-Schützenregiment",
   "eintreffen": {"sektor": "krasnaja_sloboda", "datum": "1942-09-14"}, "erfahrung": 1,
   "trupps": [{"typ": "rifle", "anzahl": 4}, {"typ": "assault", "anzahl": 2}, {"typ": "mg", "anzahl": 1}, {"typ": "at", "anzahl": 1}]},
  {"id": "de_71id_194", "seite": "achse", "name": "Kampfgruppe Infanterieregiment 194",
   "eintreffen": {"sektor": "flugplatz_siedlung", "datum": "1942-09-13"}, "erfahrung": 2,
   "trupps": [{"typ": "rifle", "anzahl": 5}, {"typ": "mg", "anzahl": 2}, {"typ": "pioneer", "anzahl": 1}],
   "fahrzeuge": [{"id": "panzer4_g", "anzahl": 2}]}
]}

// nachschub.json (Auszug, Zahlen sind Platzhalter)
{"quellen": [
  {"id": "ostufer",      "seite": "sowjets", "sektor": "krasnaja_sloboda", "punkte_pro_runde": 600},
  {"id": "landweg_west", "seite": "achse",   "sektor": "gumrak",           "punkte_pro_runde": 800},
  {"id": "luftbruecke",  "seite": "achse",   "sektoren": ["pitomnik", "gumrak"], "aktiv": false,
   "art": "luft", "punkte_pro_runde": 120}
]}

// szenarien.json (Auszug)
{"szenarien": [
  {"id": "fabrik", "ziel": "flaggen", "siegpunkte": 500, "zeitlimit_min": 30,
   "trupps_max": 6, "angreifer_start": "rand", "verteidiger_start": "stellung"}
]}
```

### 5.8 Prüfung der Daten

Ein Prüfer (als GDScript-Klasse, die auch die Tests benutzen) meldet beim Laden und im Testlauf unter anderem:

- unbekannte Kennungen (Waffe nicht in `Weapons`, Trupptyp nicht in `SquadTypes`, Fahrzeug ohne Modell, Sektor in einer Verbindung nicht vorhanden)
- doppelte Kennungen und Verbindungen von einem Sektor zu sich selbst
- Sektoren, die von keiner Nachschubquelle aus erreichbar sind
- Zeiträume, in denen ein erlaubter Trupptyp keine gültige Ausstattung hat
- Waffen in einer Ausstattung, die im Zeitraum der Kampagne nicht verfügbar sind
- 3D-Karten, die es nicht gibt, oder denen Marker fehlen, die das Szenario braucht
- Ereignisse und Eintreffdaten außerhalb des Kampagnenzeitraums

---

## 6. Erste Kampagne: Stalingrad

### 6.1 Rahmen

- **Zeitraum:** 13. September 1942 (Beginn des Sturms auf die Stadt) bis 2. Februar 1943 (Kapitulation des Nordkessels). Das sind 143 Tage, bei drei Tagen je Runde 48 Runden.
- **Seiten:** Wehrmacht (6. Armee) gegen Rote Armee (62. Armee, im Süden 64. Armee). Beide Seiten sollten spielbar sein, die jeweils andere führt die KI.
- **Bogen:** Bis Mitte November greift die deutsche Seite an und die sowjetische hält Brückenköpfe am Ufer. Mit der Einschließung am 19. bis 23. November kehrt sich die Lage um: Der deutsche Nachschub bricht ein, ab dem 10. Januar greift die sowjetische Seite an.
- **Kapitel:** Jede der fünf Phasen aus `kampagne.json` ist auch einzeln spielbar (8 bis 12 Runden), mit einer historischen Ausgangslage. Das macht frühe Tests und kürzere Partien möglich.

### 6.2 Zeitleiste (Anker für Ereignisse und Kapitel)

| Datum | Ereignis | Wirkung im Spiel |
|---|---|---|
| 13.9.1942 | Erster Großangriff auf die Innenstadt | Kampagnenbeginn |
| 14./15.9. | 13. Garde-Schützendivision setzt nachts über | Sowjetische Verbände treffen an der Zentralen Anlegestelle ein |
| ca. 17. bis 22.9. | Kampf um das Getreidesilo | Stützpunkt-Szenario im Süden |
| 27.9. | Angriff auf Arbeitersiedlungen und Mamajew-Hügel | Phase 2, deutsche Verstärkung im Norden |
| Ende September | Pawlows Gruppe besetzt das Haus am Platz des 9. Januar | Sektor erhält das Merkmal `stuetzpunkt` |
| 14.10. | Großangriff auf das Traktorenwerk | Phase 3, stärkster deutscher Nachschub der Kampagne |
| ab ca. 23.10. | Kampf im Stahlwerk „Roter Oktober“ | |
| Anfang November | Treibeis auf der Wolga | Flussrouten: Kapazität stark gesenkt |
| 11.11. | Operation „Hubertus“, letzter deutscher Großangriff | Sturmpioniere treffen ein |
| 19. bis 23.11. | Operation „Uranus“, Einschließung | Deutscher Landnachschub endet, Luftbrücke beginnt |
| 12. bis 23.12. | Entsatzversuch „Wintergewitter“ scheitert | Erzählereignis, kein Einfluss auf die Stadtkarte |
| Mitte Dezember | Wolga zugefroren | Flussrouten: hohe Kapazität, geringes Risiko |
| 10.1.1943 | Operation „Ring“ | Phase 5, sowjetische Verbände treffen von Westen ein |
| 16.1. und um den 22.1. | Flugplätze Pitomnik und Gumrak gehen verloren | Luftbrücke endet mit dem Verlust beider Sektoren |
| 26.1. | Sowjetische Armeen vereinigen sich am Mamajew-Hügel | Kessel geteilt |
| 31.1. und 2.2. | Kapitulation im Südkessel (Kaufhaus) und im Nordkessel | Kampagnenende |

Empfehlung: Die großen Ereignisse außerhalb der Stadt (Uranus, Frost) treten fest zum historischen Datum ein. Was in der Stadt geschieht, ist offen. So bleibt der Rahmen historisch und das Spiel trotzdem nicht vorherbestimmt.

### 6.3 Sektoren

30 Sektoren, von Norden nach Süden. „Start“ ist der Besitz am 13.9.1942 (D deutsch, S sowjetisch). Die neun **fett** gesetzten Sektoren (die acht bekannten Schauplätze, das Wolga-Ufer mit zwei Anlegestellen) bilden zusammen mit Krasnaja Sloboda und Gumrak die Karte für den ersten Prototyp. Dort werden sie vereinfacht direkt miteinander verbunden, weil die Zwischensektoren fehlen.

| Nr. | Kennung | Name | Art | Start | Historischer Anker | Besonderheit im Spiel |
|---|---|---|---|---|---|---|
| 1 | `rynok_spartanowka` | Rynok und Spartanowka | Vorort, Ufer | S | Nördlicher Brückenkopf, bis zum Ende gehalten | Kleine eigene Anlegestelle |
| 2 | **`traktorenwerk`** | Traktorenwerk „Dserschinski“ | Fabrik | S | Großangriff 14.10., wenige Tage später gefallen. Letzter deutscher Widerstand am 2.2.1943 | Solange sowjetisch: setzt Panzer instand |
| 3 | `siedlung_traktorenwerk` | Arbeitersiedlung Traktorenwerk | Wohnviertel | S | Anmarschweg des Angriffs vom 14.10. | Holzhäuser, hoher Zerstörungsgrad |
| 4 | `ziegelei` | Ziegelei am Ufer | Ufer | S | Hier erreichte der Angriff Mitte Oktober die Wolga und spaltete die 62. Armee | Besitz trennt Nord und Mitte |
| 5 | **`barrikady`** | Geschützfabrik „Barrikady“ | Fabrik | S | Ab Mitte Oktober umkämpft, Ziel von „Hubertus“ | |
| 6 | `ljudnikow_insel` | „Ljudnikow-Insel“ (Uferstreifen hinter Barrikady) | Ufer | S | 138. Schützendivision ab 11.11. eingeschlossen | Winziger Brückenkopf, Nachschub nur per Boot, Steilufer als Befestigung |
| 7 | `siedlung_barrikady` | Siedlung Barrikady und Skulpturny-Park | Wohnviertel | S | Kämpfe ab 27.9. | |
| 8 | `brotfabrik` | Brotfabrik | Fabrik | S | Zwischen Barrikady und Roter Oktober, Ende Oktober | Kleine Karte |
| 9 | **`roter_oktober`** | Stahlwerk „Roter Oktober“ | Fabrik | S | Ab etwa 23.10., Martinofenhalle nie ganz genommen | |
| 10 | `siedlung_roter_oktober` | Siedlung Roter Oktober | Wohnviertel | S | Angriff vom 27.9. | |
| 11 | **`uebergang_62`** | Übersetzstelle 62 (Wolga-Ufer Nord) | Ufer | S | Hauptübersetzstelle der 62. Armee | `anlegestelle` |
| 12 | **`mamajew_huegel`** | Mamajew-Hügel (Höhe 102,0) | Höhe | S | Ab 13.9. mehrfach den Besitzer gewechselt, 26.1.1943 Vereinigung der sowjetischen Armeen | `beobachtung` über den Fluss |
| 13 | `tennisschlaeger` | Chemiewerk „Lazur“ und Gleisschleife („Tennisschläger“) | Fabrik | S | Lange umkämpft | |
| 14 | `flugplatz_siedlung` | Fliegerschule und Flugplatzsiedlung | Stadtrand | D | Deutscher Anmarsch auf die Innenstadt | Einstieg deutscher Verbände Mitte |
| 15 | `dolgi_krutoi` | Dolgi- und Krutoi-Schlucht | Schlucht | S | Nordflanke der 13. Garde-Schützendivision | `schlucht` |
| 16 | **`platz_9_januar`** | Platz des 9. Januar mit Pawlow-Haus und Mühle | Wohnblock | S | Pawlow-Haus von Ende September rund zwei Monate gehalten | Ab Ende September `stuetzpunkt` |
| 17 | **`hauptbahnhof`** | Hauptbahnhof und Nagelfabrik | Bahnhof | S | Mitte September mehrfach den Besitzer gewechselt | |
| 18 | `roter_platz` | Roter Platz mit Kaufhaus | Zentrum | S | 31.1.1943 Gefangennahme des Armeestabs im Kaufhaus | In Phase 4 und 5 `hauptquartier` der deutschen Seite |
| 19 | **`zentrale_anlegestelle`** | Zentrale Anlegestelle (Wolga-Ufer Mitte) | Ufer | S | Landung der 13. Garde-Schützendivision 14./15.9., ab Ende September unter deutschem Feuer | `anlegestelle` |
| 20 | `zariza` | Zariza-Schlucht | Schlucht | S | Erster Gefechtsstand der 62. Armee, trennt Mitte und Süd | `schlucht` |
| 21 | `suedbahnhof` | Südbahnhof | Bahnhof | S | Mitte September | |
| 22 | **`getreidesilo`** | Getreidesilo | Stützpunkt | S | Etwa 17. bis 22.9., kleine Besatzung hielt gegen große Übermacht | `stuetzpunkt`, kleine Karte |
| 23 | `minina` | Vorstadt Minina und Konservenfabrik | Wohnviertel | S | Kämpfe im September | |
| 24 | `kuporosnoje` | Jelschanka und Kuporosnoje | Vorort, Ufer | D | Hier erreichte der Angriff vor dem 13.9. die Wolga und trennte 62. und 64. Armee | |
| 25 | `beketowka` | Beketowka | Vorort | S | Brückenkopf der 64. Armee, blieb sowjetisch | Eigene sowjetische Nachschubquelle |
| 26 | `krasnaja_sloboda` | Krasnaja Sloboda (Ostufer) | Basis | S | Fähr- und Artilleriebasis | `basis`, Quelle des sowjetischen Nachschubs |
| 27 | `gorodischtsche` | Gorodischtsche | Hinterland | D | Aufmarschraum Nord | Einstieg deutscher Verbände Nord |
| 28 | `gumrak` | Gumrak (Flugplatz, Bahnhof) | Flugplatz | D | Später Armeegefechtsstand, verloren um den 22.1.1943 | Deutsche Nachschubquelle, `flugplatz` |
| 29 | `pitomnik` | Pitomnik (Flugplatz) | Flugplatz | D | Hauptflugplatz der Luftbrücke, verloren 16.1.1943 | `flugplatz` |
| 30 | `woroponowo` | Woroponowo und Pestschanka | Hinterland | D | Aufmarschraum Süd | Einstieg deutscher Verbände Süd |

Vereinfachungen: Der Orlowka-Bogen im Nordwesten, die Wolga-Inseln und die Front außerhalb der Stadt sind weggelassen oder in Nachbarsektoren aufgegangen.

**Verbindungen** (jede gilt in beide Richtungen, `~` ist eine Flussroute):

| Sektor | Nachbarn |
|---|---|
| `rynok_spartanowka` | `traktorenwerk`, `siedlung_traktorenwerk`, `~krasnaja_sloboda` |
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
| `beketowka` | `kuporosnoje` |
| `krasnaja_sloboda` | `~rynok_spartanowka`, `~ljudnikow_insel`, `~uebergang_62`, `~zentrale_anlegestelle` |
| `gorodischtsche` | `siedlung_traktorenwerk`, `siedlung_barrikady`, `gumrak` |
| `gumrak` | `gorodischtsche`, `flugplatz_siedlung`, `pitomnik`, `woroponowo` |
| `pitomnik` | `gumrak`, `woroponowo` |
| `woroponowo` | `gumrak`, `pitomnik`, `zariza`, `suedbahnhof`, `kuporosnoje` |

### 6.4 Nachschub: Übersetzen über die Wolga

Alles, was die sowjetische Seite in der Stadt braucht, kommt vom Ostufer: Ersatz, neue Verbände und Nachschubpunkte. Das macht jede Anlegestelle zu einem Ziel, das man nicht verlieren darf.

- **Routen:** vier Flussrouten von `krasnaja_sloboda` zu den Ufersektoren. Jede hat eine Kapazität je Runde (wie viele Trupps und Nachschubpunkte hinüberkommen) und ein Grundrisiko.
- **Entscheidung des Spielers je Runde:** was übersetzt (Verband, Ersatz, Nachschub, Verwundete zurück), über welche Route, und ob nur nachts (Regelfall) oder auch am Tag (doppelte Kapazität, dreifaches Risiko).
- **Risiko:** Je Ladung wird gewürfelt. Ein Teil geht verloren (Soldaten und Punkte), die Soldaten dauerhaft. Das Risiko steigt, wenn die deutsche Seite einen Sektor hält, der die Route beobachtet (`beobachtet_von`, vor allem der Mamajew-Hügel), wenn ein benachbarter Ufersektor deutsch ist, und in den Phasen mit starker Luftwaffe (September, Oktober).
- **Eis:** Ab Anfang November senkt Treibeis die Kapazität stark. Ab Mitte Dezember trägt das Eis, dann sind Kapazität hoch und Risiko gering.
- **Verlust der Anlegestelle:** Die Route ist geschlossen. Hält die deutsche Seite alle vier Ufersektoren, ist die Kampagne für die sowjetische Seite sofort verloren.
- **Abgeschnittene Brückenköpfe** (zum Beispiel die Ljudnikow-Insel): sehr kleine Kapazität, keine neuen Verbände, nur Nachschub und wenig Ersatz.
- **Später möglich:** das Übersetzen selbst als kurzes 3D-Szenario (Landung unter Beschuss). Die Regel oben reicht aber für die erste Fassung.

Die deutsche Seite spiegelt das ab dem 19. November: Der Landweg (Quelle `landweg_west` in Gumrak) fällt weg, die Luftbrücke liefert nur einen Bruchteil und nur, solange Pitomnik oder Gumrak gehalten werden. Deutsche Trupps lassen sich dann kaum noch auffüllen, die Erschöpfung steigt jede Runde.

Im Code ist „Flussübergang“ keine Sonderregel für Stalingrad, sondern eine von mehreren Routenarten mit denselben Schritten (Kapazität, Risiko, Verluste, Ankunft). Landweg, Luftbrücke und später Seeweg unterscheiden sich nur in einzelnen Schritten.

### 6.5 Verstärkung im Gefecht

Heute (`ReinforcementManager`): Nachschubpunkte fließen laufend (0,5 je Sekunde plus 1,25 je gehaltener Flagge), man fordert beliebige Trupptypen an, sie treffen nach 15 Sekunden am eigenen Kartenrand ein, höchstens 6 Trupps je Seite.

In der Kampagne bleibt der Ablauf gleich, nur die Quelle ändert sich:

| | Freies Gefecht (wie heute) | Kampagne |
|---|---|---|
| Was man anfordern kann | Jeden Trupptyp, beliebig oft | Nur die Trupps der eigenen Reserve, jeden einmal |
| Stärke beim Eintreffen | Sollstärke | Ist-Stärke des Trupps (ein angeschlagener Trupp kommt mit 6 von 10 Mann) |
| Kosten | Kosten des Typs | Kosten des Typs, anteilig zur Ist-Stärke |
| Punkte zu Beginn und Zufluss | Feste Werte | Aus dem Versorgungszustand des Sektors (versorgt, knapp, abgeschnitten) und der Erschöpfung |
| Anzeige | Liste der Typen | Liste der Trupps mit Namen, Stärke, Erfahrung |

Die Punkte bleiben als Bremse erhalten, damit die Reserve nicht auf einmal erscheint. Wer einen Trupp nicht anfordert, setzt ihn keinem Risiko aus. Die Gegner-KI fordert auf dieselbe Weise aus ihrer Reserve an.

### 6.6 Ausrüstung im Zeitraum und Befund zu den heutigen Trupps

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

Folge für das freie Gefecht: keine. Dort bleiben alle Trupps, wie sie sind. Die Kampagne wählt über Datum und `trupptypen` aus.

### 6.7 3D-Karten für die Sektoren

30 handgebaute Karten wären zu viel. Vorschlag in drei Stufen:

1. **Prototyp:** Jeder Sektor verweist auf die vorhandene `test_map`. So läuft die ganze Schleife, bevor es eine einzige Stadtkarte gibt.
2. **Kartentypen:** sechs Karten nach Art des Sektors (Fabrik, Wohnviertel, Höhe, Ufer, Schlucht, Bahnhof). Der Kartengenerator erzeugt daraus über `seed` Varianten je Sektor.
3. **Schauplätze:** eigene Karten für die bekannten Orte (Pawlow-Haus, Getreidesilo, Mamajew-Hügel, Traktorenwerk, Martinofenhalle).

Dafür braucht es neue Bausteine von Graphics-Modelling (mehrstöckige Ruinen, Fabrikhallen, Schutt, Gleise, Steilufer, Wasser) und Erweiterungen im Kartenformat des Terrain-Builders. Das ist der größte Arbeitsblock der Kampagne.

### 6.8 Sieg

- **Siegpunkte** je gehaltenem Sektor und Runde, gewichtet (Fabriken, Mamajew-Hügel und Anlegestellen zählen mehr). Gewertet wird am Ende der Kampagne oder des Kapitels gegen den historischen Verlauf: Wer besser abschneidet als die historische Seite, gewinnt.
- **Sofortsieg deutsch:** alle vier Ufersektoren gehalten.
- **Sofortsieg sowjetisch:** in Phase 4 und 5 das deutsche Hauptquartier und beide Flugplätze genommen.

---

## 7. Prüfsteine für das Format: Kursk und Pazifik

Die beiden Beispiele zeigen, ob das Format trägt, ohne dass der Code Stalingrad kennt.

### 7.1 Kursk (Juli und August 1943)

| Thema | Umsetzung mit demselben Format |
|---|---|
| Karte | Sektoren sind Dörfer, Höhen und Stellungslinien statt Häuserblöcke (zum Beispiel Ponyri, Olchowatka, Prochorowka, Obojan). Größerer Maßstab, gleiche Datenstruktur |
| Zeitraum | 5.7.1943 bis Ende August (Angriff „Zitadelle“, danach die sowjetischen Gegenoffensiven). Kürzere Runden, zum Beispiel ein Tag |
| Seiten | Dieselben Fraktionen wie Stalingrad, also keine neuen Modelle und Stimmen für die Infanterie |
| Ausrüstung | Der Zeitabschnitt schaltet neue Einträge frei: MG 42 als Standard, auf deutscher Seite Tiger, Panther, Ferdinand, auf sowjetischer SU-152, SU-122, SU-76. Neue Fahrzeugmodelle nötig |
| Nachschub | Landwege (Straße, Bahn). Keine neue Routenart |
| Sektormerkmale | Neu: `minenfeld`, `pak_riegel`, `stellungssystem` (tief gestaffelte Verteidigung). Das sind neue Klassen, keine Änderung am Format |
| 3D-Karten | Offenes Gelände mit Gräben, nahe an der heutigen Testkarte. Deutlich weniger Aufwand als die Stadt |

Kursk ist deshalb die sinnvolle zweite Kampagne: wenig neue Technik, aber ein ganz anderes Spielgefühl (Panzer, weite Sicht), das Panzer-Spiellogik voraussetzt.

### 7.2 Pazifik: Japan gegen USA

Vorschlag für den Schauplatz: Guadalcanal (August 1942 bis Februar 1943). Die Insel hat wenige, klare Schlüsselorte (Flugfeld Henderson Field, die Höhenrücken südlich davon, der Fluss Matanikau) und eine Nachschublage, die Stalingrad spiegelt: Beide Seiten hängen am Seeweg, die japanische Seite versorgt sich nachts mit schnellen Schiffen.

| Thema | Was neu gebraucht wird |
|---|---|
| Fraktionen | Zwei neue Einträge in `fraktionen.json` und zwei Ausrüstungsdateien. **Code:** `Faction.Id` und alles, was heute von genau zwei Parteien ausgeht (siehe Abschnitt 9.3) |
| Grafik | Soldatenmodelle, Uniformfarben, Waffenmodelle (zum Beispiel Springfield, Garand, BAR, Arisaka, leichtes MG Typ 96), Flaggenoptik, Trupp-Icons |
| Audio | Stimmen in zwei weiteren Sprachen, Schussklänge |
| Karten | Dschungel, Strand, Flussläufe, Wasser. Neue Bausteine und Bewuchs |
| Nachschub | Neue Routenart `see` (Konvoi mit Risiko durch gegnerische Luft- und Seeherrschaft). Im Format schon vorgesehen |
| Trupptypen | Dieselben acht Kennungen mit anderen Namen und Ausstattungen. Möglich sind zusätzliche Typen je Fraktion (zum Beispiel Granatwerfertrupp), das Format erlaubt beliebige Kennungen |

Der Pazifik ist am Format gemessen einfach und am Aufwand gemessen der größte Schritt, weil fast alle Arbeit bei Grafik, Audio und Karten liegt.

---

## 8. Schnittstelle zwischen Strategieebene und 3D-Gefecht

### 8.1 Grundsatz

Die Strategieebene weiß nichts über Soldaten, Wegfindung oder Flaggenregeln. Das Gefecht weiß nichts über Sektoren, Runden oder Nachschubrouten. Beide kennen nur zwei reine Datenobjekte und eine kleine abstrakte Klasse:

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
| `conditions` | Datum, Tageszeit, Wetter, Zerstörungsgrad (für Licht, Sichtweite, Kartenvariante) |
| `rules` | Siegpunkte zum Sieg, Zeitlimit, Rückzug erlaubt, Höchstzahl gleichzeitiger Trupps |
| `objectives` | Je Flagge: Marker (`Flag1` …), Besitzer zu Beginn, Stand der Kontrolle |
| `sides` | Genau zwei Einträge, siehe unten |

Je Seite (`BattleSide`):

| Feld | Inhalt |
|---|---|
| `faction` | Fraktion (heute `Faction.Id`) |
| `controller` | Spieler oder KI |
| `role` | Angreifer oder Verteidiger |
| `entry` | Wo die Seite beginnt und Verstärkung eintrifft (Markergruppe der Karte, heute `PlayerSquad1`, `PlayerReinforcement1..n` und die Gegenstücke) |
| `start_units` | Trupps, die zu Beginn auf der Karte stehen |
| `reserve_units` | Trupps, die über das Verstärkungssystem angefordert werden können |
| `supply_start`, `supply_factor` | Nachschubpunkte zu Beginn und Faktor auf den Zufluss |

Je Trupp (`BattleUnit`): `unit_id` (kampagnenweit eindeutig), `type_id` (`SquadTypes`), `name`, `soldiers` (Rolle und Waffe je lebendem Soldaten, gleiche Form wie `FactionFactory.loadout_for`), `experience`, `grenades_per_soldier`. Fahrzeuge kommen später als eigene Liste dazu.

Der Auftrag prüft sich selbst (`validate()`): zwei Seiten, eindeutige Kennungen, bekannte Typen und Waffen, mindestens ein Start-Trupp je Seite, Karte vorhanden.

### 8.3 Gefechtsergebnis (`BattleResult`)

| Feld | Inhalt |
|---|---|
| `battle_id` | Wie im Auftrag |
| `winner` | Seite 0 oder 1, −1 bei Unentschieden |
| `reason` | `score`, `elimination`, `draw` (wie heute `GameEvents.match_ended`), neu `time` und `retreat` |
| `duration_s` | Dauer |
| `objectives` | Je Flagge: Besitzer und Kontrolle am Ende |
| `sides[].units` | Je Trupp aus dem Auftrag: `unit_id`, eingesetzt ja oder nein, lebend, gefallen, verwundet |
| `sides[].supply_spent` | Verbrauchte Nachschubpunkte |
| `map_changes` | Später: gefallene Bäume, zerstörte Häuser, neue Krater (für bleibende Zerstörung) |

Zusicherungen, die jeder Test prüfen kann: Jeder Trupp aus dem Auftrag kommt genau einmal vor. Lebend plus gefallen ergibt die Stärke aus dem Auftrag. Nicht eingesetzte Trupps haben keine Verluste. Der Sieger passt zum Flaggenstand und zum Grund.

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
| `AutoResolveGateway` | Berechnet das Ergebnis aus Stärke, Trupptypen, Erfahrung, Befestigung und Versorgung. Für Gefechte, die der Spieler nicht selbst spielen will, und für die Tests |
| `ScriptedBattleGateway` | Liefert ein vorgegebenes Ergebnis. Nur für Tests |

### 8.5 Einbindung in den bestehenden Code

Ziel ist, dass das freie Gefecht (F5 auf der Testkarte) und die vorhandenen Tests unverändert laufen.

| Stelle heute | Vorschlag |
|---|---|
| `GameSetup` legt fest, was gebaut wird (Starttrupps, Flaggen, Regeln), mit festen Werten und Exporten | `GameSetup` baut aus einem `BattleRequest`. Liegt keiner vor, erzeugt es aus seinen Exporten den heutigen Standardauftrag. Verhalten ohne Kampagne bleibt gleich |
| Keine Übergabe zwischen Szenen | Autoload `BattleSession`: hält den offenen Auftrag über den Szenenwechsel und nimmt das Ergebnis entgegen |
| `ReinforcementManager.request(faction, type_id)` kauft aus dem Katalog | Neue austauschbare Quelle: `CatalogSource` (heute) und `RosterSource` (Reserve aus dem Auftrag, Anforderung über `unit_id`). Signale und Lieferung bleiben, der Vertrag mit Audio (`reinforcement_requested`, `_arrived`, `_denied`) ändert sich nicht |
| `SquadBuilder` baut einen Trupp nach Typ in Sollstärke | Zusätzlicher Weg: Trupp aus einer vorgegebenen Soldatenliste bauen (für angeschlagene Trupps) |
| `ConquestRules` und `CapturePoint` beginnen neutral | Startbesitz und Kontrolle je Flagge aus dem Auftrag, Zeitlimit als weitere Endbedingung |
| Niemand zählt Verluste je Trupp über das Gefecht hinweg | Neuer Beobachter `BattleRecorder`: hört auf `ReinforcementManager.squad_arrived`, `GameEvents.soldier_died`, `soldier_hit` und `match_ended` und baut daraus das `BattleResult`. Soldat und Trupp werden nicht geändert |
| `match_ended(winner, reason)` kennt drei Gründe | Zwei neue Gründe `time` und `retreat`. Audio muss dafür nichts ändern, kann aber eigene Klänge zuordnen |
| Start nur über die Hauptszene | Zusätzlich Start aus einer Auftragsdatei (`-- --battle=res://…json`), um einen Sektor ohne Strategiekarte zu spielen oder zu testen |

### 8.6 Unabhängig testbar

| Was | Wie | Braucht |
|---|---|---|
| Strategieregeln (Bewegung, Nachschub, Rundenablauf, Sieg) | Unit-Tests auf dem reinen Modell mit `ScriptedBattleGateway` | Weder Szene noch 3D |
| Ganze Kampagne im Schnelldurchlauf | KI gegen KI mit `AutoResolveGateway`, fester Startwert, Zusicherungen (kein Verband in zwei Sektoren, Nachschub nie negativ, Kampagne endet) | Kein 3D |
| 3D-Gefecht | Auftragsdateien unter `tests/fixtures/battles/`, Gefecht in der Sandbox oder auf der Testkarte, Prüfung der Zusicherungen aus 8.3 | Keine Strategieebene |
| Vertrag | Auftrag und Ergebnis nach JSON und zurück ohne Verlust, `validate()` erkennt jeden Fehlerfall | Nichts |
| Kampagnendaten | Prüfer aus 5.8 über alle Ordner unter `data/campaigns/` | Nichts |
| Berechnete Gefechte | Gleicher Startwert ergibt gleiches Ergebnis, die stärkere Seite gewinnt häufiger | Nichts |

Alles lässt sich headless im Cloud-Container ausführen, wie die bisherigen Tests. Tests schreibt weiterhin nur Testing-QA auf Anweisung.

---

## 9. Architektur, Entwurfsmuster und Zuständigkeiten

### 9.1 Schichten

```
Oberfläche Strategiekarte     scenes/strategy/, scripts/strategy/ui/
        │  hört auf Signale, erteilt Befehle
Regeln und Ablauf             scripts/strategy/rules/, scripts/strategy/ai/
        │
Spielstand (veränderlich)     scripts/strategy/model/        reine Objekte ohne Knoten
        │  verweist auf
Kampagnendaten (unveränderlich) scripts/strategy/data/  ←  data/catalog/, data/campaigns/
        │
Schnittstelle zum Gefecht     scripts/battle/                BattleRequest, BattleResult, BattleGateway
        │
3D-Gefecht (besteht)          scripts/core/, units/, objectives/, ai/ …
```

Der Spielstand und die Regeln hängen an keinem Szenenknoten. Das macht sie ohne Engine-Fenster testbar und die Oberfläche austauschbar.

### 9.2 Entwurfsmuster

| Muster | Wo | Wozu |
|---|---|---|
| **Fliegengewicht** | `CampaignDefinition`, `SectorDefinition`, `FactionDefinition`, Ausrüstungseinträge. Veränderlicher Zustand getrennt in `SectorState`, `FormationState` | Daten einmal laden und teilen, wie `WeaponData` und `WeaponHandler` |
| **Befehl** | `StrategicCommand` mit `MoveFormationCommand`, `AttackSectorCommand`, `DigInCommand`, `RestCommand`, `ShipAcrossCommand` | Spieler und KI nutzen dieselben Befehle, Rücknahme in der Befehlsphase, Protokoll |
| **Zustand** | `TurnPhase` mit Ereignis-, Nachschub-, Befehls-, Gefechts- und Auswertungsphase, Kontext `TurnSequencer` | Was erlaubt ist, hängt von der Phase ab |
| **Strategie** | `SupplyRoute` (Land, Fluss, Luft, See), `BattleGateway` (3D, berechnet, vorgegeben), `ReinforcementSource` (Katalog, Reserve), `StrategicAI` | Austauschbar, ohne den Aufrufer zu ändern |
| **Schablonenmethode** | `SupplyRoute.deliver()` mit den Schritten Kapazität, Risiko, Verluste, Ankunft | Fester Ablauf, je Routenart andere Einzelschritte |
| **Erbauer** | `BattleRequestBuilder` (Direktor: die Gefechtsphase) | Auftrag Schritt für Schritt aus Sektor, Verbänden, Versorgung und Szenario bauen |
| **Abstrakte Fabrik** | `FactionFactory` bleibt. Neue konkrete Fabrik `CatalogFactionFactory`, die Ausstattungen aus dem Katalog zum Datum liefert | Zeitabhängige Bewaffnung ohne Änderung am `SquadBuilder` |
| **Beobachter** | Signale am Spielstand (`sector_owner_changed`, `formation_moved`, `turn_started`), `BattleRecorder` an `GameEvents` | Oberfläche und Audio hören zu, die Regeln kennen sie nicht |
| **Vermittler** | `StrategyMapController` | Verbindet Kartenansicht, Auswahl, Befehle und Dialoge, wie der `PlayerController` im Gefecht |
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
| Kartenbild der Strategiekarte, Symbole der Verbände, Stadt-Bausteine | Graphics-Modelling |
| Sektorkarten, Erweiterung des Kartenformats | Terrain-Builder |
| Klänge der Strategiekarte, Stimmen neuer Fraktionen | Audio-Design |
| Tests für Datenprüfung, Regeln, Vertrag | Testing-QA, auf Anweisung |

Der Vertrag aus Abschnitt 8 (Felder von `BattleRequest` und `BattleResult`) gehört nach der Abstimmung in `HANDOFF.md` unter „Verträge“.

---

## 10. Empfohlene Umsetzungsreihenfolge

Voraussetzungen außerhalb dieses Konzepts: Der Zweig `gameplay/trupps-verstaerkung` ist gemergt. Spiellogik für Panzer ist für die Meilensteine 1 bis 4 nicht nötig.

| Nr. | Meilenstein | Inhalt | Ergebnis, das der Nutzer prüfen kann |
|---|---|---|---|
| 1 | **Gefechts-Schnittstelle** | `BattleRequest`, `BattleResult`, `BattleSession`, `GameSetup` baut aus dem Auftrag, `BattleRecorder`, `RosterSource`, Start aus Auftragsdatei | Ein Gefecht mit vorgegebenen, angeschlagenen Trupps und begrenzter Reserve auf der Testkarte. Am Ende eine Verlustliste je Trupp |
| 2 | **Datenformat und Katalog** | Laden und Prüfen, Fraktionen, Ausrüstung je Zeitabschnitt für beide Fraktionen 1942 und 1943, `CatalogFactionFactory`, `docs/KAMPAGNENFORMAT.md` | Dasselbe Gefecht mit Datum: im September 1942 kein MG 42 und keine Panzerfaust |
| 3 | **Strategieregeln ohne Oberfläche** | Spielstand, Rundenablauf, Bewegung, Nachschub mit Land- und Flussroute, berechnete Gefechte, Speichern. Mini-Kampagne mit den 9 Kernsektoren | Protokoll einer ganzen Mini-Kampagne KI gegen KI im Testlauf |
| 4 | **Strategiekarte spielbar** | 2D-Karte, Auswahl, Befehle, Rundenende, Gefechtsdialog, Wechsel in die 3D-Karte und zurück. Jeder Sektor nutzt vorerst die Testkarte | Erste durchgehend spielbare Schleife: ziehen, kämpfen, Verluste bleiben |
| 5 | **Stalingrad-Inhalte** | Alle 30 Sektoren, Verbände, Ereignisse, Luftbrücke, strategische KI mit Phasenrahmen, Kapitel, Quellenliste | Kampagne von September bis Februar auf Platzhalterkarten |
| 6 | **Stadtkarten** | Stadt-Bausteine, sechs Kartentypen, danach die bekannten Schauplätze | Gefechte sehen nach Stalingrad aus |
| 7 | **Ausbau** | Erfahrung, Verwundete, bleibende Zerstörung, Rückzugsbefehl, Kampagnenauswahl, Übersetzen als 3D-Szenario | |
| 8 | **Kursk** | Neuer Kampagnenordner, neue Fahrzeuge, neue Sektormerkmale. Setzt Panzer-Spiellogik voraus | Beweis, dass eine zweite Kampagne ohne Umbau geht |
| 9 | **Pazifik** | Mehr als zwei Fraktionen (9.3), neue Modelle, Stimmen, Karten, Seeroute | |

Warum diese Reihenfolge: Meilenstein 1 nützt sofort, auch wenn die Strategiekarte nie käme (frei einstellbare Gefechte, Verlustbilanz). Die Meilensteine 3 und 4 trennen Regeln und Oberfläche, damit Fehler in den Regeln ohne Klicken gefunden werden. Die teuren Inhalte (Karten, Modelle) kommen erst, wenn die Schleife nachweislich Spaß macht.

---

## 11. Offene Fragen an den Nutzer

**Vor Meilenstein 1 bis 3 zu klären:**

1. **Rundenmodell:** Abwechselnde Züge (Empfehlung), gleichzeitige Züge oder Echtzeit mit Pause auf der Strategiekarte?
2. **Maßstab:** Passt ein Verband mit 6 bis 12 Trupps und 8 bis 12 Verbände je Seite? Oder sollen es wenige, sehr persönliche Verbände sein (ein Zug, dessen Soldaten Namen haben)?
3. **Datenformat:** JSON mit deutschen Schlüsseln wie bei `karte.json` (Empfehlung) oder Godot-Ressourcen, die man im Editor bearbeitet?
4. **Anachronismen:** Einverstanden, dass die Kampagne Stalingrad Panzerfaust, FG 42, MG 42 und PPS-43 sperrt und dafür neue Waffen braucht (Panzerbüchse 39, Sprengladung, Flammenwerfer), während das freie Gefecht alles behält?
5. **Zuständigkeit:** Ein neuer Agent für Strategieebene und Kampagnendaten (Empfehlung), oder übernimmt das Gameplay-Logic?
6. **Berechnete Gefechte:** Darf der Spieler jedes Gefecht berechnen lassen, oder nur kleine?

**Vor Meilenstein 5 zu klären:**

7. **Spielbare Seite:** Beide Seiten spielbar (Empfehlung, mit der sowjetischen Seite zuerst, weil dort die Wolga-Mechanik liegt), oder zunächst nur eine?
8. **Länge:** Drei Tage je Runde und 48 Runden für die ganze Kampagne, dazu einzeln spielbare Kapitel? Oder lieber kürzer?
9. **Historischer Rahmen:** Treten Uranus und der Frost immer zum historischen Datum ein (Empfehlung), oder soll der Verlauf ganz offen sein?
10. **Verwundete:** Kehren sie nach zwei Runden zurück, oder zählt nur lebend und gefallen?
11. **Speichern:** Freies Speichern oder ein Modus ohne Zurückladen nach verlorenen Gefechten?
12. **Kartenbild:** Gezeichnete Lagekarte im Stil der Zeit, erzeugt aus den Sektordaten (Empfehlung, keine fremden Karten wegen der Rechte)?

**Später:**

13. **Häuserkampf:** Sollen Soldaten Gebäude und Stockwerke betreten können? Für Stalingrad wäre das prägend, es betrifft aber Wegfindung, Deckung, Sicht, Kamera und alle Gebäudemodelle.
14. **Pazifik:** Guadalcanal als Schauplatz, oder ein anderer (Iwo Jima, Peleliu, Okinawa)? Vor oder nach Kursk?
15. **Weitere Fraktionen auf einer Seite:** zum Beispiel rumänische Verbände bei Stalingrad. Das Format lässt es zu, es kostet aber Modelle und Stimmen.

---

## 12. Risiken und Quellen

### 12.1 Risiken

| Risiko | Einschätzung | Gegenmaßnahme |
|---|---|---|
| Umfang der Stadtkarten und Bausteine | Hoch, größter Block | Drei Stufen aus 6.7, Schleife zuerst auf der Testkarte |
| Häuserkampf fehlt | Stalingrad ohne Kampf in Gebäuden wirkt wie Kampf zwischen Ruinen | Früh entscheiden (Frage 13). Bis dahin Ruinen als offene Deckung mit Fensterplätzen |
| Panzer haben noch keine Spiellogik | Für Stalingrad verkraftbar, für Kursk Voraussetzung | Fahrzeuge im Format vorsehen, im Auftrag erst später füllen |
| Zu viele Gefechte je Runde | Ermüdet | Fassungsvermögen, berechnete Gefechte, wenige Verbände |
| Strategische KI | Eine schwache KI entwertet die Kampagne | Phasenrahmen je Kampagne, Schnelldurchläufe KI gegen KI als Test |
| Balance einer gemeinsamen Währung | Preise im Gefecht und in der Kampagne beeinflussen sich | Faktoren je Kampagne in den Daten, nicht im Code |
| Zwei Parteien fest im Code | Betrifft erst den Pazifik | Abschnitt 9.3, rechtzeitig als Vertragsänderung abstimmen |
| Historische Fehler | Dieses Dokument ist nicht gegen Quellen geprüft | `QUELLEN.md` je Kampagne, bevor Daten angelegt werden |
| Darstellung | Öffentliches Repository, Thema Zweiter Weltkrieg | Wie bisher Balkenkreuz und roter Stern, keine NS-Symbole |

### 12.2 Vorschläge für die Quellenliste

- Stalingrad: David M. Glantz und Jonathan M. House, Stalingrad-Trilogie. Wassili Tschuikow, Erinnerungen an die Schlacht. Antony Beevor, „Stalingrad“. Jochen Hellbeck, „Die Stalingrad-Protokolle“. Jason D. Mark, „Island of Fire“ (Barrikady).
- Kursk: David M. Glantz und Jonathan M. House, „The Battle of Kursk“. Roman Töppel, „Kursk 1943“. Niklas Zetterling und Anders Frankson, „Kursk 1943: A Statistical Analysis“.
- Guadalcanal: Richard B. Frank, „Guadalcanal“.
