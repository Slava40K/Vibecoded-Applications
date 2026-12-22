# Leistung messen

`perf_bench.tscn` lädt die echte Karte, stellt eine feste Lage auf und misst über eine feste Spielzeit, wie lange jedes Bild rechnet. Der Lauf gehört nicht zu den automatischen Tests (`run_tests.tscn` sucht nur in `unit/`, `integration/` und `system/`).

## Starten

Ohne Fenster, im Projektordner:
```
godot --headless --fixed-fps 60 --path . res://tests/perf/perf_bench.tscn -- --scenario=battle --seconds=45 --out=ergebnis.json
```
Mit `--fixed-fps 60` rechnet jedes Bild genau einen Physikschritt, ohne Fenster wartet Godot zwischen den Bildern nicht. Die Dauer eines Bilds ist dann die reine Rechenzeit von Skripten, Physik und Wegfindung. Gezeichnet wird nichts, die Grafikkarte spielt keine Rolle.

Mit Fenster (ohne `--headless`) kommen Draw-Calls, Dreiecke und Grafikspeicher dazu. Die Zeiten enthalten dann auch das Zeichnen.

Optionen hinter `--`:

| Option | Bedeutung |
|---|---|
| `--scenario=...` | Lage, siehe unten (Vorgabe `battle`) |
| `--seconds=60` | gemessene Spielzeit |
| `--warmup=5` | Spielzeit vor der Messung |
| `--out=pfad.json` | Ergebnis als JSON (sonst nur in der Ausgabe) |
| `--label=text` | Name des Laufs im Ergebnis |

## Lagen

| Lage | Was passiert | Wofür |
|---|---|---|
| `idle` | Rundenbeginn, 36 Soldaten | Grundlast von Karte und HUD |
| `battle` | je Seite 6 Trupps und 2 Panzer, die KI greift an (104 Soldaten, 4 Panzer) | das Ganze unter Last; schwankt, weil gewürfelt wird |
| `aftermath` | wie `battle`, gemessen nach 120 s Gefecht | viele Gefallene und Einschläge |
| `march` | dieselben Einheiten marschieren ohne KI und ohne Feuer | Bewegung, Wegfindung, Ausweichen, Animation; kaum Streuung |
| `standoff` | dieselben Einheiten stehen ohne KI und ohne Feuer | Grundlast stehender Soldaten; kaum Streuung |
| `felling` | wie `standoff`, alle 1,5 s fällt ein Baum oder Zaun | Ruckler beim Neuberechnen der Wegfindung |

## Ergebnis lesen

- `frame_ms_mean`, `frame_ms_median`: Rechenzeit je Bild. 16,7 ms entsprechen 60 Bildern je Sekunde.
- `frame_ms_p95`, `frame_ms_p99`, `frame_ms_max`, `frames_over_33ms`: Ausreißer. Sie entscheiden, ob das Spiel ruckelt.
- `physics_step_ms_mean`: Anteil des Physikschritts (Soldaten, Sicht, Kollision). `process_step_ms_mean`: der Rest des Bilds (HUD, Nebel, Bodenbewuchs, Kamera).
- `nav_ready_ms`: Zeit vom Laden bis zur fertigen Wegfindung.
- `soldiers_end`, `events`: wie das Gefecht lief. Läufe mit sehr unterschiedlichem Verlauf sind schlecht vergleichbar.

## Vergleichen

Die Würfel des Spiels sind nicht festgelegt, und ein Rechner ist nicht in jeder Minute gleich schnell. Auf dem Cloud-Rechner dieser Messungen schwankten einzelne Läufe um bis zu 40 %. Verlässlich wird ein Vergleich so:

1. Beide Stände mit derselben Fassung von `perf_bench.gd` messen (die Datei in den alten Stand kopieren, am einfachsten in einen zweiten Arbeitsordner mit `git worktree add`).
2. Beide Stände gleichzeitig starten, jeden auf eigenen Prozessorkernen (unter Linux `taskset -c 0,1 godot ...` und `taskset -c 2,3 godot ...`), und beim nächsten Paar die Kerne tauschen. So trifft jede Störung beide Stände gleich.
3. Je Lage mindestens zwei Paare, für `battle` vier. Sonst nichts auf dem Rechner laufen lassen, auch keine Tests.
4. Das Verhältnis je Paar ansehen. Ein Unterschied, der kleiner ist als die Streuung zwischen den Paaren, ist keiner.

Ob eine einzelne Änderung wirkt, zeigt am genauesten die Rechenzeit der betroffenen Funktion (nächster Abschnitt), in `march` oder `standoff`, wo nicht gewürfelt wird.

## Welche Funktion kostet wie viel

Godot bringt einen Skript-Profiler mit:
```
godot --headless -d --profiling --fixed-fps 60 --path . res://tests/perf/perf_bench.tscn -- --scenario=battle
```
Er gibt einmal je Sekunde eine Zeile `FRAME:` mit Gesamtzeit, Eigenzeit und Aufrufzahl jeder Funktion aus. Der Profiler bremst selbst, die Zeiten sind also nur im Verhältnis zueinander zu lesen. Im Editor zeigt der Reiter Debugger, Profiler dasselbe.

## Grafik

Was die Grafikkarte leistet, misst nur ein Lauf mit Fenster auf dem Zielrechner. Im Editor stehen die Zahlen unter Debugger, Monitore (Raster: Draw-Calls, Objekte, Dreiecke je Bild). Auf einem Rechner ohne Grafikkarte lassen sich Draw-Calls und Dreiecke mit einem Software-Treiber zählen (Linux: `mesa-vulkan-drivers`, dann `VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a godot --rendering-driver vulkan ...`). Die Zeiten eines solchen Laufs sagen nichts aus.
