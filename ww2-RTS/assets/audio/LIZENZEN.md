# Lizenzen der Audiodateien

Zuständig: Agent „Audio-Design“. Jede Datei unter `assets/audio/` steht hier mit Quelle und Lizenz. Erlaubt sind nur CC0, gemeinfreie oder lizenzfreie Dateien (z. B. Sonniss #GameAudioGDC) sowie eigene Aufnahmen.

| Ordner / Datei | Quelle | Urheber | Lizenz | Bearbeitung |
|---|---|---|---|---|
| `**/ph_*.wav` | synthetisch erzeugt mit `tools/audio_gen/make_placeholders.py` | Projekt | eigene, frei | Platzhalter, werden durch echte Aufnahmen ersetzt |
| `weapons/f34/**`, `weapons/kwk39/**`, `weapons/kwk40/**` (`ph_*.wav`) | synthetisch erzeugt mit `tools/audio_gen/make_tank_placeholders.py` (21.12.2026) | Projekt | eigene, frei | Platzhalter für die Panzerkanonen, werden durch echte Aufnahmen ersetzt |
| `vehicles/**` (`ph_*.wav`) | synthetisch erzeugt mit `tools/audio_gen/make_engine_placeholders.py` (21.12.2026) | Projekt | eigene, frei | Platzhalter-Schleifen für Panzermotoren (Maybach HL 120, V-2) und Ketten, werden durch echte Aufnahmen ersetzt |
| `voices/de/*/ph_*.wav` (außer hit, death) | Sprachsynthese espeak-ng 1.51 mit MBROLA-Stimme de6, Version 2 vom 19.12.2026 | Projekt | MBROLA-Stimmen: nur nicht-kommerzielle Nutzung. **Vor einer Veröffentlichung zwingend durch eigene Aufnahmen ersetzen.** | Tiefpass 3,8 kHz, Hochpass 180 Hz, Sättigung, leichter Hall |
| `voices/ru/*/ph_*.wav` (außer hit, death) | Sprachsynthese espeak-ng 1.51, Stimme „ru“ | Projekt | espeak-ng-Ausgabe frei nutzbar | wie oben |
