"""Erzeugt nahtlose Platzhalter-Schleifen fuer Panzermotoren und Ketten (21.12.2026).

Ergaenzung zu ``make_placeholders.py`` (Agent "Audio-Design"). Aufruf aus dem
Projektordner:

    python3 tools/audio_gen/make_engine_placeholders.py

Schreibt nach ``assets/audio/vehicles/``:

- ``engine/maybach/idle|drive/ph_*.wav``: Maybach HL 120 (V12-Ottomotor von
  Panzer III und IV), Leerlauf bei 800/min und Fahrt bei 2200/min.
- ``engine/v2/idle|drive/ph_*.wav``: V-2 (V12-Diesel des T-34), Leerlauf bei
  600/min und Fahrt bei 1500/min; tiefer, mit dem harten Nageln des Diesels.
- ``tracks/ph_tracks_01.wav``: Kettenrasseln bei etwa 4 m/s (Kettenglieder
  schlagen auf Turas und Laufrollen, Quietschen, Bodengrollen).

Jede Datei ist eine Schleife von genau ``LOOP_SECONDS`` Sekunden, deren Ende
nahtlos in den Anfang uebergeht: Alle Ereignisse (Zuendungen, Kettenschlaege)
werden ringfoermig eingefuegt, Filter laufen eingeschwungen ueber zwei
Durchgaenge, und Dauertoene haben eine ganze Zahl von Schwingungen pro
Schleife. Die Schleifenmarke setzt die zugehoerige ``.wav.import``-Datei
(``edit/loop_mode=2``); das Spiel aendert Tonhoehe und Lautstaerke je nach
Tempo (``TankEngineMonitor``).

Echte Aufnahmen ersetzen die Dateien spaeter. Mono, 16 Bit, 44,1 kHz.
"""

import hashlib
import math
import os
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from make_placeholders import RATE, ROOT, bp, hp, lp, soft_clip  # noqa: E402

## Laenge jeder Schleife in Sekunden.
LOOP_SECONDS = 4.0
## Abtastwerte je Schleife.
N = int(LOOP_SECONDS * RATE)

# Motor -> Kennwerte. rpm: Drehzahl der Aufnahme (Leerlauf, Fahrt) je Minute.
# exhaust: Grundton des Auspuffstosses Hz; body: Resonanz von Motorraum und Wanne Hz;
# knock: Anteil des Diesel-Nagelns; whine: Pfeifen von Luefter und Getriebe;
# rough: Unruhe zwischen den Zuendungen; bright: Tiefpass bei Volllast Hz.
ENGINES = {
    "maybach": dict(rpm=(800.0, 2200.0), exhaust=105.0, body=380.0, knock=0.05,
                    whine=(900.0, 0.035), rough=0.10, bright=3200.0),
    "v2": dict(rpm=(600.0, 1500.0), exhaust=72.0, body=290.0, knock=0.30,
               whine=(620.0, 0.02), rough=0.16, bright=2600.0),
}
## Gipfelpegel je Schleife (linear): Fahrt lauter als Leerlauf.
PEAKS = {"idle": 0.55, "drive": 0.65, "tracks": 0.6}
## Bezugstempo der Kettenschleife in m/s und Teilung eines Kettenglieds in m.
TRACK_SPEED = 4.0
TRACK_PITCH = 0.16


# --------------------------------------------------------------------------
# Bausteine fuer nahtlose Schleifen
# --------------------------------------------------------------------------

def t_loop():
    """Zeitachse einer Schleife in Sekunden."""
    return np.arange(N) / RATE


def periodic(fn, x):
    """Wendet das Filter ``fn`` eingeschwungen an: zwei Durchgaenge, der zweite zaehlt.

    So endet die Schleife genau so, wie sie beginnt (kein Einschwingen am Anfang).
    """
    return fn(np.tile(x, 2))[len(x):]


def ring_add(dst, event, at):
    """Addiert ``event`` ab Abtastwert ``at`` in ``dst`` und laeuft am Ende in den Anfang ueber."""
    idx = (np.arange(len(event)) + int(at)) % len(dst)
    np.add.at(dst, idx, event)


def loop_tone(freq):
    """Rundet ``freq`` auf eine ganze Zahl von Schwingungen je Schleife."""
    return max(1, round(freq * LOOP_SECONDS)) / LOOP_SECONDS


def band_noise(rng, lo, hi):
    """Periodisches Rauschen zwischen ``lo`` und ``hi`` Hz (Formung im Spektrum)."""
    spectrum = np.fft.rfft(rng.standard_normal(N))
    f = np.fft.rfftfreq(N, 1.0 / RATE)
    mask = 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1e-3)) ** 4) / np.sqrt(1.0 + (f / hi) ** 4)
    y = np.fft.irfft(spectrum * mask, N)
    return y / (np.max(np.abs(y)) or 1.0)


def decay(seconds, tau, attack=0.0005):
    """Kurze Huellkurve: Anstieg in ``attack`` s, Abfall mit Zeitkonstante ``tau``."""
    t = np.arange(int(seconds * RATE)) / RATE
    return np.clip(t / attack, 0.0, 1.0) * np.exp(-t / tau)


def smooth_envelope(pulses, tau=0.01):
    """Glatte Huellkurve aus einer Impulsfolge (fuer Modulation von Rauschen)."""
    kernel = decay(tau * 6.0, tau, 0.001)
    padded = np.zeros(N)
    padded[: len(kernel)] = kernel
    env = np.fft.irfft(np.fft.rfft(np.abs(pulses)) * np.fft.rfft(padded), N)
    return env / (np.max(env) or 1.0)


def finish_loop(x):
    """Gleichanteil entfernen und nahtlos lassen (keine Blenden wie in ``finish``)."""
    return x - np.mean(x)


# --------------------------------------------------------------------------
# Motor
# --------------------------------------------------------------------------

def engine_loop(name, layer, rng):
    """Motor ``name`` als Schleife; ``layer`` ist ``idle`` oder ``drive``."""
    p = ENGINES[name]
    load = 0.0 if layer == "idle" else 1.0
    rpm = p["rpm"][0 if layer == "idle" else 1]
    cycles = max(1, round(LOOP_SECONDS * rpm / 120.0))  # Arbeitsspiele (720 Grad) je Schleife
    cycle = LOOP_SECONDS / cycles
    firing = cycle / 12.0  # V12, vier Takte: 12 Zuendungen je Arbeitsspiel

    # Jeder Zylinder klingt ein wenig anders und zuendet minimal versetzt:
    # das macht das "Bollern" mit dem Arbeitsspiel als Unterton.
    offsets = rng.normal(0.0, 0.03, 12) * firing
    gains = rng.uniform(0.72, 1.0, 12)
    tones = p["exhaust"] * rng.uniform(0.94, 1.06, 12)
    tau = 0.012 - 0.004 * load

    pops = np.zeros(N)
    knocks = np.zeros(N)
    pulse_len = 0.08
    t = np.arange(int(pulse_len * RATE)) / RATE
    for k in range(cycles):
        for c in range(12):
            at = (k * cycle + c * firing + offsets[c]) * RATE
            jitter = 1.0 + rng.normal(0.0, p["rough"])
            body = np.sin(2 * math.pi * tones[c] * t * (1.0 + 0.25 * np.exp(-t / 0.006)))
            # Der Druckstoss selbst ist kurz und obertonreich: erst er macht den
            # Motor auch auf kleinen Lautsprechern hoerbar, der Grundton allein nicht.
            blast = rng.standard_normal(len(t)) * decay(pulse_len, 0.004, 0.0004) * 0.9
            pop = (body * decay(pulse_len, tau, 0.0012) * 0.5 + blast) * gains[c] * jitter
            ring_add(pops, pop, at)
            if p["knock"] > 0.0:
                tick = rng.standard_normal(int(0.012 * RATE)) * decay(0.012, 0.0018, 0.0002)
                ring_add(knocks, tick * gains[c] * jitter, at + 0.0015 * RATE)

    exhaust = periodic(lambda x: lp(x, 1400.0 + 1400.0 * load), pops)
    resonance = periodic(lambda x: bp(x, p["body"], 2.5), pops) * 1.3
    knock = periodic(lambda x: bp(x, 2600.0, 1.4), knocks) * p["knock"] * (0.7 + 0.3 * load) * 6.0

    envelope = smooth_envelope(pops)
    rumble = band_noise(rng, 40.0, 220.0) * (0.45 + 0.55 * envelope) * (0.2 + 0.1 * load)
    rasp = band_noise(rng, 450.0, 1600.0) * envelope ** 1.5 * (0.3 + 0.25 * load)
    hiss = band_noise(rng, 1500.0, 6000.0) * envelope * (0.03 + 0.05 * load)
    valves = band_noise(rng, 3000.0, 7000.0) * smooth_envelope(knocks + pops * 0.2, 0.004) * 0.04

    whine_hz, whine_gain = p["whine"]
    tt = t_loop()
    whine_f = loop_tone(whine_hz * (0.8 + 0.6 * load))
    wobble = 1.0 + 0.3 * np.sin(2 * math.pi * loop_tone(0.5) * tt)
    whine = np.sin(2 * math.pi * whine_f * tt) * wobble * whine_gain * (0.6 + 0.4 * load)

    dry = exhaust + resonance + rasp + knock + rumble + hiss + valves + whine
    dry = soft_clip(dry / (np.max(np.abs(dry)) or 1.0), 1.4 + 0.8 * load)
    shaped = periodic(lambda x: hp(hp(lp(x, p["bright"] * (0.7 + 0.3 * load)), 45.0), 45.0), dry)
    return finish_loop(shaped)


# --------------------------------------------------------------------------
# Ketten
# --------------------------------------------------------------------------

def clank(rng, strength):
    """Ein Kettenglied schlaegt auf: kurzer metallischer Klang mit dumpfem Unterton."""
    length = 0.05
    t = np.arange(int(length * RATE)) / RATE
    metal = np.zeros(len(t))
    for base, tau in ((1150.0, 0.010), (2350.0, 0.007), (3800.0, 0.004)):
        metal += np.sin(2 * math.pi * base * rng.uniform(0.9, 1.1) * t + rng.uniform(0, 6.28)) * np.exp(-t / tau)
    tick = rng.standard_normal(len(t)) * np.exp(-t / 0.0012)
    thunk = np.sin(2 * math.pi * rng.uniform(110.0, 150.0) * t) * np.exp(-t / 0.014) * 1.2
    return (metal * 0.5 + tick * 0.4 + thunk) * strength


def tracks_loop(rng):
    """Kettenrasseln bei ``TRACK_SPEED``: zwei Ketten, Laufrollen-Quietschen, Bodengrollen."""
    rate = TRACK_SPEED / TRACK_PITCH  # Glieder je Sekunde und Kette
    hits = np.zeros(N)
    for side, links in enumerate((round(rate * LOOP_SECONDS), round(rate * LOOP_SECONDS) - 3)):
        spacing = N / links
        phase = rng.uniform(0.0, spacing)
        for i in range(links):
            strength = rng.uniform(0.45, 1.0) * (1.4 if i % 7 == side * 3 else 1.0)  # Turas greift
            at = phase + i * spacing + rng.normal(0.0, spacing * 0.08)
            ring_add(hits, clank(rng, strength), at)
    hits = periodic(lambda x: lp(x, 5000.0), hits)

    tt = t_loop()
    lfo = 0.5 + 0.5 * np.sin(2 * math.pi * loop_tone(0.75) * tt) * np.sin(2 * math.pi * loop_tone(0.25) * tt + 1.0)
    squeal = band_noise(rng, 1550.0, 1900.0) * lfo ** 2 * 0.18
    envelope = smooth_envelope(hits, 0.02)
    rattle = band_noise(rng, 500.0, 1600.0) * envelope * 0.25
    ground = band_noise(rng, 40.0, 180.0) * 0.4

    dry = hits / (np.max(np.abs(hits)) or 1.0) + squeal + rattle + ground
    return finish_loop(periodic(lambda x: hp(x, 40.0), soft_clip(dry, 1.2)))


# --------------------------------------------------------------------------
# Schleifenmarken fuer Godot
# --------------------------------------------------------------------------

IMPORT_TEMPLATE = """[remap]

importer="wav"
type="AudioStreamWAV"
uid="{uid}"
path="res://.godot/imported/{name}-{md5}.sample"

[deps]

source_file="{res_path}"
dest_files=["res://.godot/imported/{name}-{md5}.sample"]

[params]

force/8_bit=false
force/mono=false
force/max_rate=false
force/max_rate_hz=44100
edit/trim=false
edit/normalize=false
edit/loop_mode=2
edit/loop_begin=0
edit/loop_end=-1
compress/mode=2
"""

UID_CHARS = "abcdefghijklmnopqrstuvwxy0123456789"


def write_loop_import(rel_dir, name, rng):
    """Legt die ``.import``-Datei mit Schleife (vorwaerts, ganze Datei) an.

    Eine vorhandene Datei behaelt ihre Kennung (uid), damit Verweise gueltig bleiben.
    """
    path = os.path.join(ROOT, rel_dir, name + ".import")
    res_path = "res://" + "/".join(["assets", "audio", rel_dir, name])
    uid = "uid://" + "".join(rng.choice(list(UID_CHARS), 13))
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            for line in f:
                if line.startswith("uid="):
                    uid = line.strip()[5:-1]
    md5 = hashlib.md5(res_path.encode("utf-8")).hexdigest()
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(IMPORT_TEMPLATE.format(uid=uid, name=name, md5=md5, res_path=res_path))


def write_loop(rel_dir, name, x, peak, rng):
    """Schreibt die Schleife ``x`` mit Gipfelpegel ``peak`` und ihre Schleifenmarke."""
    folder = os.path.join(ROOT, rel_dir)
    os.makedirs(folder, exist_ok=True)
    m = np.max(np.abs(x)) or 1.0
    # Nicht ``write`` aus make_placeholders: das blendet Anfang und Ende weich
    # und wuerde an der Naht ein Loch hoerbar machen.
    data = (x / m * peak * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(folder, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    write_loop_import(rel_dir, name, rng)


def main():
    rng = np.random.default_rng(1941)
    count = 0
    for engine in ENGINES:
        for layer in ("idle", "drive"):
            write_loop(f"vehicles/engine/{engine}/{layer}", f"ph_{layer}_01.wav", engine_loop(engine, layer, rng), PEAKS[layer], rng)
            count += 1
    write_loop("vehicles/tracks", "ph_tracks_01.wav", tracks_loop(rng), PEAKS["tracks"], rng)
    print("Motoren und Ketten: %d Schleifen geschrieben" % (count + 1))


if __name__ == "__main__":
    main()
