# Lizenzen der Audiodateien

Zuständig: Agent „Audio-Design“. Jede Datei unter `assets/audio/` steht hier mit Quelle und Lizenz. Erlaubt sind nur CC0, gemeinfreie oder lizenzfreie Dateien (z. B. Sonniss #GameAudioGDC) sowie eigene Aufnahmen.

| Ordner / Datei | Quelle | Urheber | Lizenz | Bearbeitung |
|---|---|---|---|---|
| `**/ph_*.wav` | synthetisch erzeugt mit `tools/audio_gen/make_placeholders.py` | Projekt | eigene, frei | Platzhalter, werden durch echte Aufnahmen ersetzt |
| `voices/de/*/ph_*.wav` (außer hit, death) | Sprachsynthese espeak-ng 1.51 mit MBROLA-Stimme de6, Version 2 vom 19.12.2026 | Projekt | MBROLA-Stimmen: nur nicht-kommerzielle Nutzung. **Vor einer Veröffentlichung zwingend durch eigene Aufnahmen ersetzen.** | Tiefpass 3,8 kHz, Hochpass 180 Hz, Sättigung, leichter Hall |
| `voices/ru/*/ph_*.wav` (außer hit, death) | Sprachsynthese espeak-ng 1.51, Stimme „ru“ | Projekt | espeak-ng-Ausgabe frei nutzbar | wie oben |

## Nachtrag 19.12.2026 (abends)

Neu: `voices/{de,ru}/{run,stop,rejoin,enemy_spotted}/ph_*.wav` (je 2 Varianten, 16 Dateien). Erzeugt mit `python3 tools/audio_gen/make_placeholders.py --nachtrag` (Sätze in `PHRASES_NACHTRAG`), gleiches Verfahren und gleiche Bearbeitung wie die übrigen Stimmen. Sie fallen unter die beiden Stimmen-Zeilen der Tabelle: Deutsch espeak-ng 1.51 mit MBROLA de6 (nur nicht-kommerziell, vor einer Veröffentlichung ersetzen), Russisch espeak-ng 1.51, Stimme „ru“ (frei nutzbar).
