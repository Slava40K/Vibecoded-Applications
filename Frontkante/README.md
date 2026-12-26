# Frontkante (Prototyp)

Low-Poly-Shooter in der Ich-Perspektive mit Bots, gebaut mit Unity 6.7 LTS (C#). Läuft nur lokal. Eigene Karte, eigener Name, alle Modelle und Klänge werden zur Laufzeit erzeugt.

## Starten
1. Im Unity Hub „Add“ → diesen Ordner `Frontkante` wählen und mit Unity 6.7 LTS öffnen.
2. Oben auf **Play** drücken. Eine Szene muss nicht geöffnet werden, das Spiel baut sich selbst auf.
3. Als eigenständige Windows-Datei: Menü **Frontkante → Windows-Version bauen**, danach `Build/Frontkante.exe`.

## Steuerung
WASD laufen, Shift sprinten, Leertaste springen, Strg oder C ducken, linke Maus schießen, rechte Maus zielen, R nachladen, Esc Pause.

## Stand (Schritt 1 von 4)
- Klasse **Sturm** mit Sturmgewehr, 8 gegen 8 (du und 15 Bots), Wiedereinstieg nach 5 s, Sieg bei 75 Abschüssen.
- Testkarte: kleines Gehöft, punktsymmetrisch.

Als Nächstes: (2) vier Klassen mit Gadgets und Fähigkeiten, (3) Flaggen, Tickets, Trupps und große Karte mit 64 Teilnehmern, (4) Fahrzeuge.

## Tests
`dotnet run --project Tests/CoreTests` prüft die Spielregeln in `Assets/Scripts/Core` (ohne Unity).
