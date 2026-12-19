# Szenen-Generator (Platzhalter)

Python-Skripte, mit denen die ersten Platzhalter-Szenen erzeugt wurden.
ACHTUNG: Neu ausführen überschreibt die .tscn-Dateien, auch Änderungen aus dem Godot-Editor.

    python3 prefabs.py <projekt>/scenes/environment   # house, tree, fence, trench, sandbags
    python3 map.py <projekt>                          # scenes/maps/test_map.tscn, scenes/camera/rts_camera.tscn

`map.py` schreibt auch `assets/terrain/test_map_terrain.tres`. Die Karte enthält Knoten der Spiellogik
(Units, HUD, PlayerController, GameSetup, DebugTools). Deshalb zuerst in einen leeren Ordner erzeugen und vergleichen:

    mkdir -p /tmp/gen/scenes/camera /tmp/gen/scenes/maps /tmp/gen/assets/terrain
    cp <projekt>/scenes/maps/test_map.tscn /tmp/gen/scenes/maps/     # der Hilfetext wird daraus übernommen
    python3 map.py /tmp/gen
    diff /tmp/gen/scenes/maps/test_map.tscn <projekt>/scenes/maps/test_map.tscn

Nur Zeilen von Gelände-Knoten (Navigation/…, Craters, Atmosphere) dürfen abweichen. Dann beide Dateien übernehmen.
