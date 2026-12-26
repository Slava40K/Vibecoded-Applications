# Frontline 64 (Prototyp)

Low-Poly-Shooter in der Ich-Perspektive mit 64 Teilnehmern (du und 63 Bots), gebaut mit Unity 6.7 LTS (C#). Läuft nur lokal. Eigene Karte, eigener Name, alle Modelle und Klänge werden zur Laufzeit erzeugt.

## Starten
1. Im Unity Hub „Add“ → diesen Ordner `Frontline64` wählen und mit Unity 6.7 LTS öffnen.
2. Oben auf **Play** drücken. Eine Szene muss nicht geöffnet werden, das Spiel baut sich selbst auf.
3. Als eigenständige Windows-Datei: Menü **Frontline 64 → Windows-Version bauen**, danach `Build/Frontline64.exe`.

## Spielregeln
Conquest auf der Karte „Grenzland“ mit fünf Flaggen, je 500 Tickets. Jeder Tod kostet ein Ticket, wer weniger Flaggen hält, verliert zusätzlich laufend. Einstieg am Hauptquartier, an eigenen Flaggen, bei Truppmitgliedern oder am Einstiegsfunk.

| Klasse | Waffen | Gadgets | Fähigkeit |
|---|---|---|---|
| Sturm | SG-4 Sturmgewehr, P-9 | Sanitätsbeutel, Defibrillator | erholt sich schneller |
| Pionier | KR-7 Karabiner, MP-2 | Raketenwerfer, Reparaturgerät | weniger Sprengschaden |
| Versorger | LMG-9, R-6 Revolver | Munitionskiste, Sprengladung | zwei Granaten, lädt schneller nach |
| Aufklärer | SR-2 Präzisionsgewehr, K-45 | Einstiegsfunk, Bewegungssensor | Markierungen halten länger |

Fahrzeuge je Seite: ein Kampfpanzer und zwei Geländewagen (ein Sitz, der Fahrer schießt).

## Steuerung
WASD laufen, Shift sprinten, Leertaste springen, Strg oder C ducken, linke Maus schießen, rechte Maus zielen, R nachladen, 1 bis 4 oder Mausrad Waffen und Gadgets, G Granate, Q Gegner markieren, E Fahrzeug, Tab Wertung, Esc Pause.

## Tests
`dotnet run --project Tests/CoreTests` prüft die Spielregeln in `Assets/Scripts/Core` (ohne Unity).
