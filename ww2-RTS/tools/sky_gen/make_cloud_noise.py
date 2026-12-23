"""Erzeugt die Rauschtextur der Wolken (Graphics-Modelling).

Aufruf im Projektordner:
    python3 tools/sky_gen/make_cloud_noise.py assets/environment/cloud_noise.png

Das Ergebnis ist ein Würfel aus 64 x 64 x 64 Werten, der sich in alle drei
Richtungen nahtlos wiederholt. Er liegt als Bild aus 8 x 8 Scheiben vor
(512 x 512 Pixel). Godot liest das Bild als 3D-Textur ein; die Einstellungen
dafür stehen in ``cloud_noise.png.import`` daneben.

Kanäle:
    Rot    Grundform der Haufenwolken (Perlin-Rauschen, mit Worley-Zellen
           zu runden Quellformen geformt)
    Grün   Zellrauschen für die Ränder (frisst Fransen und Buchten hinein)
    Blau   weiches Perlin-Rauschen für die großräumige Verteilung der
           Wolkenfelder und für die Schleierwolken

Der Himmel-Shader ``assets/shaders/sky.gdshader`` liest alle drei Kanäle.
Das Skript rechnet mit festem Startwert, das Bild ist also bei jedem Lauf
dasselbe. Braucht numpy und Pillow (wie der Kartengenerator).
"""
from __future__ import annotations

import sys

import numpy as np
from PIL import Image

#: Kantenlänge des Würfels in Werten.
SIZE = 64
#: Scheiben je Zeile und Spalte im Bild (TILES * TILES = SIZE).
TILES = 8
#: Startwert des Zufalls.
SEED = 1943


def _grid() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Koordinaten 0..1 der Würfelwerte als drei Felder (z, y, x)."""
    axis = (np.arange(SIZE, dtype=np.float32) + 0.5) / SIZE
    return np.meshgrid(axis, axis, axis, indexing="ij")


def perlin(freq: int, rng: np.random.Generator) -> np.ndarray:
    """Nahtloses Perlin-Rauschen mit ``freq`` Gitterzellen je Kante, etwa -1..1."""
    grads = rng.normal(size=(freq, freq, freq, 3)).astype(np.float32)
    grads /= np.linalg.norm(grads, axis=-1, keepdims=True)
    z, y, x = (c * freq for c in _grid())
    cell = [np.floor(c).astype(np.int32) for c in (z, y, x)]
    frac = [c - np.floor(c) for c in (z, y, x)]
    fade = [f * f * f * (f * (f * 6.0 - 15.0) + 10.0) for f in frac]
    total = np.zeros_like(x)
    for dz in (0, 1):
        for dy in (0, 1):
            for dx in (0, 1):
                g = grads[(cell[0] + dz) % freq, (cell[1] + dy) % freq, (cell[2] + dx) % freq]
                dot = g[..., 0] * (frac[0] - dz) + g[..., 1] * (frac[1] - dy) + g[..., 2] * (frac[2] - dx)
                weight = ((fade[0] if dz else 1.0 - fade[0])
                          * (fade[1] if dy else 1.0 - fade[1])
                          * (fade[2] if dx else 1.0 - fade[2]))
                total += dot * weight
    return total * 1.6


def worley(freq: int, rng: np.random.Generator) -> np.ndarray:
    """Nahtloses, umgekehrtes Zellrauschen: 1 im Zellkern, 0 am Zellrand."""
    points = rng.random(size=(freq, freq, freq, 3)).astype(np.float32)
    z, y, x = (c * freq for c in _grid())
    cell = [np.floor(c).astype(np.int32) for c in (z, y, x)]
    best = np.full(x.shape, 9.0, dtype=np.float32)
    for dz in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                cz, cy, cx = cell[0] + dz, cell[1] + dy, cell[2] + dx
                p = points[cz % freq, cy % freq, cx % freq]
                dist = np.sqrt((cz + p[..., 0] - z) ** 2 + (cy + p[..., 1] - y) ** 2 + (cx + p[..., 2] - x) ** 2)
                best = np.minimum(best, dist)
    return 1.0 - np.clip(best, 0.0, 1.0)


def fbm(layer, freqs: tuple[int, ...], weights: tuple[float, ...], rng: np.random.Generator) -> np.ndarray:
    """Summe mehrerer Rauschgrößen ``freqs`` mit den Gewichten ``weights``."""
    total = np.zeros((SIZE, SIZE, SIZE), dtype=np.float32)
    for freq, weight in zip(freqs, weights):
        total += layer(freq, rng) * weight
    return total / sum(weights)


def remap(value, low, high, new_low, new_high):
    """Bildet ``value`` aus dem Bereich low..high auf new_low..new_high ab."""
    return new_low + (value - low) / (high - low) * (new_high - new_low)


def stretch(values: np.ndarray, low_pct: float = 0.5, high_pct: float = 99.5) -> np.ndarray:
    """Spreizt die Werte auf 0..1, damit der Shader mit festen Schwellen rechnen kann."""
    low, high = np.percentile(values, [low_pct, high_pct])
    return np.clip((values - low) / (high - low), 0.0, 1.0)


def build() -> np.ndarray:
    """Rechnet den Würfel; Ergebnis mit den Achsen (z, y, x, Kanal), Werte 0..255."""
    rng = np.random.default_rng(SEED)
    soft = stretch(fbm(perlin, (3, 6, 12), (1.0, 0.5, 0.25), rng))
    cells_low = fbm(worley, (4, 8, 16), (0.625, 0.25, 0.125), rng)
    # Perlin-Worley: Perlin gibt die großen Formen, die Zellen runden sie ab.
    billowy = remap(soft, 0.0, 1.0, cells_low * 0.75, 1.0)
    shape = stretch(remap(billowy, cells_low - 1.0, 1.0, 0.0, 1.0))
    cells_high = stretch(fbm(worley, (6, 12, 24), (0.625, 0.25, 0.125), rng))
    field = stretch(fbm(perlin, (2, 4, 8), (1.0, 0.5, 0.25), rng))
    cube = np.stack([shape, cells_high, field], axis=-1)
    return np.round(cube * 255.0).astype(np.uint8)


def to_atlas(cube: np.ndarray) -> Image.Image:
    """Legt die Scheiben des Würfels zeilenweise in ein Bild."""
    atlas = np.zeros((TILES * SIZE, TILES * SIZE, 3), dtype=np.uint8)
    for index in range(SIZE):
        row, column = divmod(index, TILES)
        atlas[row * SIZE:(row + 1) * SIZE, column * SIZE:(column + 1) * SIZE] = cube[index]
    return Image.fromarray(atlas, "RGB")


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 1
    to_atlas(build()).save(sys.argv[1])
    print("geschrieben:", sys.argv[1])
    return 0


if __name__ == "__main__":
    sys.exit(main())
