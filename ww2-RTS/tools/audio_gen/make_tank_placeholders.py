"""Erzeugt Platzhalter-Sounds fuer die Panzerkanonen (21.12.2026).

Ergaenzung zu ``make_placeholders.py`` (Agent "Audio-Design"), dessen
Bausteine hier wiederverwendet werden. Aufruf aus dem Projektordner:

    python3 tools/audio_gen/make_tank_placeholders.py

Schreibt je Kanone drei nahe und zwei ferne Abschuesse nach
``assets/audio/weapons/<kanone>/near|far/ph_*.wav``. Die Ordner heissen wie
die Kennungen in ``TankGuns`` (f34, kwk39, kwk40); der Klang-Zuordner spielt
sie beim Ereignis ``shot_fired`` ohne weitere Aenderung am Code.

Echte Aufnahmen ersetzen die Dateien spaeter. Mono, 16 Bit, 44,1 kHz.
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from make_placeholders import (  # noqa: E402
    PEAK, RATE, bp, delayed, env, hp, lp, mix, noise, pad, reverb, soft_clip, t_axis, write,
)

# Kanone -> (Druckwelle Hz, Abfall des Koerpers s, Tiefpass des Koerpers Hz, Laenge s)
CANNONS = {
    "f34": (46.0, 0.11, 1500.0, 2.8),    # 76,2 mm, T-34
    "kwk39": (60.0, 0.08, 1900.0, 2.4),  # 5 cm lang, Panzer III
    "kwk40": (48.0, 0.11, 1600.0, 2.8),  # 7,5 cm lang, Panzer IV
}


def cannon_near(gun, rng):
    """Naher Abschuss: harter Knall, tiefer Druckstoss, metallisches Nachklingen, Hall."""
    thump_hz, decay, body_hz, length = CANNONS[gun]
    decay *= rng.uniform(0.9, 1.1)
    snap = lp(noise(0.012, rng), 4500) * env(0.012, 0.003, 0.0002)
    body = lp(noise(0.7, rng), body_hz * rng.uniform(0.92, 1.08)) * env(0.7, decay, 0.0006) * 2.4
    t = t_axis(0.7)
    sweep = thump_hz * (1.0 + 2.2 * np.exp(-t / 0.018))  # Tonhoehe faellt schnell ab
    blast = np.sin(2 * math.pi * np.cumsum(sweep) / RATE) * env(0.7, 0.13, 0.002) * 1.3
    ring = bp(noise(0.5, rng), rng.uniform(520, 640), 6.0) * env(0.5, 0.09, 0.004) * 0.35  # Rohr und Turm
    dry = soft_clip(mix(snap, body, blast, ring), 2.0)
    wet = reverb(dry, length, 0.85, 1900.0)
    echo = lp(delayed(dry, rng.uniform(0.22, 0.32), 0.2), 1100)
    return pad(hp(lp(mix(dry, wet * 0.4, echo), 6000), 30), length)


def cannon_far(gun, rng):
    """Ferner Abschuss: dumpfer Schlag, der lange ueber das Gelaende rollt."""
    thump_hz, decay, _, length = CANNONS[gun]
    t = t_axis(1.0)
    low = np.sin(2 * math.pi * thump_hz * 0.9 * t) * env(1.0, 0.2, 0.01)
    boom = lp(noise(1.0, rng), 520) * env(1.0, decay * 2.4, 0.01) * 2.0
    core = soft_clip(mix(low, boom), 1.3)
    rolls = mix(core, delayed(core, rng.uniform(0.4, 0.6), 0.4), delayed(core, rng.uniform(1.0, 1.3), 0.22))
    wet = reverb(core, length + 0.8, 1.0, 750.0)
    return pad(hp(lp(mix(rolls, wet * 0.55), 1500), 30), length + 0.8)


def main():
    rng = np.random.default_rng(1943)
    for gun in CANNONS:
        for i in range(3):
            write(f"weapons/{gun}/near", f"ph_near_{i + 1:02d}.wav", cannon_near(gun, rng), PEAK["explosion"])
        for i in range(2):
            write(f"weapons/{gun}/far", f"ph_far_{i + 1:02d}.wav", cannon_far(gun, rng), PEAK["explosion_far"])
    print("Panzerkanonen: %d Dateien geschrieben" % (len(CANNONS) * 5))


if __name__ == "__main__":
    main()
