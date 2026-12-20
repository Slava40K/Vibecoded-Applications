"""Kartengenerator: baut aus ``maps_src/<karte>/karte.json`` die Godot-Karte (Terrain-Builder).

Aufruf (im Projektordner)::

    python3 tools/map_builder/build_map.py maps_src/test_map              # Szene + Gelände + vorschau.png
    python3 tools/map_builder/build_map.py maps_src/test_map --vorschau   # nur vorschau.png
    python3 tools/map_builder/build_map.py maps_src/test_map --relief-speichern
        # schreibt das Relief als relief.png (16 Bit) und nennt min_m/max_m für karte.json

Achtung: Der volle Lauf überschreibt die Szene (``szene`` in karte.json) und
``assets/terrain/<gelaende_datei>*.tres``. Knoten anderer Agenten (Licht,
Farbkorrektur, HUD, Spiellogik, NavigationMesh) werden aus der Vorlage
übernommen. Format: ``docs/KARTENFORMAT.md``.
"""
from __future__ import annotations

import argparse
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from director import MapDirector            # noqa: E402
from exporters import GodotSceneExporter     # noqa: E402
from geometry import SpecError               # noqa: E402
from preview import PreviewExporter          # noqa: E402
from relief import save_height_image         # noqa: E402
from spec import MapSpec                     # noqa: E402


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Baut eine Karte aus karte.json (Terrain-Builder).")
    ap.add_argument("karte", help="Ordner mit karte.json, z. B. maps_src/test_map")
    ap.add_argument("--projekt", default=None, help="Godot-Projektordner (Standard: zwei Ebenen über diesem Skript)")
    ap.add_argument("--vorschau", action="store_true", help="nur vorschau.png schreiben, Szene nicht anfassen")
    ap.add_argument("--relief-speichern", action="store_true", help="Relief als relief.png speichern")
    args = ap.parse_args(argv)
    root = args.projekt or os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    t0 = time.time()
    try:
        spec = MapSpec.load(args.karte)
        model = MapDirector(spec).build()
        written = PreviewExporter(os.path.join(args.karte, "vorschau.png")).export(spec, model)
        if args.relief_speichern:
            lo, hi = save_height_image(os.path.join(args.karte, "relief.png"), model.relief_raw)
            print('Relief gespeichert: relief.png  ->  "relief": {"bild": "relief.png", "min_m": %s, "max_m": %s, ...}' % (lo, hi))
        if not args.vorschau:
            written += GodotSceneExporter(root).export(spec, model)
    except SpecError as e:
        print("FEHLER in der Kartenbeschreibung: %s" % e, file=sys.stderr)
        return 2
    for line in model.log:
        print(line)
    for name, spots in model.covers.items():
        print("Deckungspunkte %s: %d" % (name, len(spots)))
    print("Geschrieben: %s" % ", ".join(written))
    print("Fertig in %.1f s" % (time.time() - t0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
