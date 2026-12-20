"""Ablaufsteuerung des Kartengenerators (Terrain-Builder).

Entwurfsmuster **Builder**: Der :class:`MapDirector` legt die Reihenfolge fest
(alle Schritte ``plan``, dann ``shape``, dann ``place``) und erzeugt daraus
ein :class:`~model.MapModel`. Die Exporter machen aus demselben Modell
verschiedene Darstellungen (Godot-Szene, Vorschaubild).
"""
from __future__ import annotations

from layers import MapLayer, default_layers
from model import MapModel
from spec import MapSpec
from terrain_gen import Terrain


class MapDirector:
    """Baut ein Kartenmodell aus einer Beschreibung."""

    PHASES = ("plan", "shape", "place")

    def __init__(self, spec: MapSpec, layers: list[MapLayer] | None = None):
        self.spec = spec
        self.layers = layers if layers is not None else default_layers(spec)

    def build(self) -> MapModel:
        """Führt alle Schritte in allen Phasen aus und liefert das fertige Modell."""
        model = MapModel(size=self.spec.size, terrain=Terrain(self.spec.size))
        for phase in self.PHASES:
            for layer in self.layers:
                getattr(layer, phase)(model)
        return model
