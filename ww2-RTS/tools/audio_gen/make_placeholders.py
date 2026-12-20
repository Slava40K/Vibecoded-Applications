"""Erzeugt Platzhalter-Sounds fuer das Audio-System (Version 2, 19.12.2026).

Zustaendig: Agent "Audio-Design". Aufruf aus dem Projektordner:

    python3 tools/audio_gen/make_placeholders.py

Version 2 nach Rueckmeldung des Nutzers ("unangenehm, tut in den Ohren weh"):
- Jede Klangart hat einen eigenen, deutlich niedrigeren Zielpegel statt alles
  auf -1 dBFS zu normalisieren (siehe ``PEAK``).
- Weiche Saettigung (tanh) statt harter Spitzen, sanfter Tiefpass gegen
  schrille Hoehen, Hochpass gegen Rumpeln.
- Schuesse mit Koerper, Raumhall und Echo statt reinem Rauschknall.
- Stimmen sprechen echte Woerter (espeak-ng, deutsch mit MBROLA-Stimme de6,
  russisch mit der eingebauten Stimme). Fehlt espeak-ng, bleiben die
  vorhandenen Stimmdateien unveraendert.

Alle Dateien heissen ``ph_*.wav``; echte Aufnahmen ersetzen sie spaeter, ohne
dass Code geaendert werden muss. Mono, 16 Bit, 44,1 kHz.
"""

import math
import os
import shutil
import subprocess
import tempfile
import wave

import numpy as np

RATE = 44100
ROOT = os.path.join("assets", "audio")

# Zielspitze je Klangart (linear, 1.0 = 0 dBFS). Laute Waffen bleiben unter
# -3 dBFS, alles andere deutlich darunter, damit die Mischung angenehm bleibt.
PEAK = {
    "near": 0.70,     # -3 dBFS
    "far": 0.45,      # -7 dBFS
    "impact": 0.30,   # -10 dBFS
    "flyby": 0.25,    # -12 dBFS
    "voice": 0.45,    # -7 dBFS
    "grunt": 0.30,    # -10 dBFS
    "step": 0.16,     # -16 dBFS
    "world": 0.45,    # -7 dBFS
    "ui": 0.18,       # -15 dBFS
    "explosion": 0.79,  # -2 dBFS, lautester Klang im Spiel
    "explosion_far": 0.5,  # -6 dBFS
    "signal": 0.25,   # -12 dBFS, Hinweistoene der Flagge
    "stinger": 0.4,   # -8 dBFS, Sieg/Niederlage
    "radio": 0.3,     # -10 dBFS, Funk ist stark verdichtet und wirkt sonst zu laut
}


# --------------------------------------------------------------------------
# Grundbausteine
# --------------------------------------------------------------------------

def t_axis(seconds):
    """Zeitachse in Sekunden."""
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds, rng):
    """Weisses Rauschen."""
    return rng.uniform(-1.0, 1.0, int(seconds * RATE))


def biquad(x, kind, freq, q=0.707):
    """RBJ-Biquad-Filter: kind = 'lp', 'hp' oder 'bp' (Bandpass, konstante Spitze)."""
    w0 = 2 * math.pi * freq / RATE
    alpha = math.sin(w0) / (2 * q)
    cw = math.cos(w0)
    if kind == "lp":
        b = [(1 - cw) / 2, 1 - cw, (1 - cw) / 2]
    elif kind == "hp":
        b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
    else:
        b = [alpha, 0.0, -alpha]
    a = [1 + alpha, -2 * cw, 1 - alpha]
    b0, b1, b2 = (v / a[0] for v in b)
    a1, a2 = a[1] / a[0], a[2] / a[0]
    y = np.empty_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        out = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, out
        y[i] = out
    return y


def lp(x, f, q=0.707):
    """Tiefpass."""
    return biquad(x, "lp", f, q)


def hp(x, f, q=0.707):
    """Hochpass."""
    return biquad(x, "hp", f, q)


def bp(x, f, q=1.0):
    """Bandpass."""
    return biquad(x, "bp", f, q)


def env(seconds, decay, attack=0.001):
    """Huellkurve: linearer Anstieg in ``attack`` s, exponentieller Abfall mit Zeitkonstante ``decay``."""
    t = t_axis(seconds)
    return np.clip(t / max(attack, 1e-6), 0.0, 1.0) * np.exp(-t / decay)


def pad(x, seconds):
    """Kuerzt oder verlaengert ``x`` auf ``seconds`` Sekunden."""
    n = int(seconds * RATE)
    return x[:n] if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])


def mix(*parts):
    """Addiert Signale unterschiedlicher Laenge."""
    out = np.zeros(max(len(p) for p in parts))
    for p in parts:
        out[: len(p)] += p
    return out


def delayed(x, seconds, gain=1.0):
    """Verzoegerte Kopie."""
    return np.concatenate([np.zeros(int(seconds * RATE)), x * gain])


def soft_clip(x, drive=1.5):
    """Weiche Saettigung: rundet Spitzen ab, statt sie hart zu kappen."""
    return np.tanh(x * drive) / math.tanh(drive)


def reverb(x, seconds, room=0.6, damp_hz=3000.0):
    """Einfacher Schroeder-Hall (4 Kammfilter, 2 Allpaesse), nur Hallanteil.

    ``room`` 0..1 bestimmt die Nachhallzeit, ``damp_hz`` daempft die Hoehen im Hall.
    """
    n = len(x) + int(seconds * RATE)
    src = lp(np.concatenate([x, np.zeros(n - len(x))]), damp_hz)
    out = np.zeros(n)
    fb = 0.70 + 0.25 * room
    for ms in (29.7, 37.1, 41.1, 43.7):
        d = int(ms * (1.0 + room) * RATE / 1000)
        y = src.copy()
        for i in range(d, n):
            y[i] += fb * y[i - d]
        out += y
    for ms, g in ((5.0, 0.7), (1.7, 0.7)):
        d = int(ms * RATE / 1000)
        y = np.zeros(n)
        for i in range(n):
            xd = out[i - d] if i >= d else 0.0
            yd = y[i - d] if i >= d else 0.0
            y[i] = -g * out[i] + xd + g * yd
        out = y
    return out / 4.0


def finish(x, peak):
    """Gleichanteil entfernen, auf ``peak`` bringen, Anfang und Ende weich blenden."""
    x = x - np.mean(x)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    fade_in = min(len(x) // 8, int(0.001 * RATE))
    fade_out = min(len(x) // 4, int(0.02 * RATE))
    if fade_in:
        x[:fade_in] *= np.linspace(0.0, 1.0, fade_in)
    if fade_out:
        x[-fade_out:] *= np.linspace(1.0, 0.0, fade_out)
    return x


def write(rel_dir, name, x, peak):
    """Schreibt ``x`` als 16-Bit-Mono-WAV nach ``assets/audio/<rel_dir>/<name>``."""
    folder = os.path.join(ROOT, rel_dir)
    os.makedirs(folder, exist_ok=True)
    data = (finish(x, peak) * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(folder, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)


# --------------------------------------------------------------------------
# Waffen
# --------------------------------------------------------------------------

# Klasse -> (Koerper-Abfall s, Druckwelle Hz, Koerper-Tiefpass Hz, Hall-Raum, Laenge s)
WEAPON_CLASS = {
    "rifle": (0.060, 65.0, 2000.0, 0.75, 1.6),
    "smg": (0.030, 95.0, 2600.0, 0.55, 0.9),
    "mg": (0.045, 75.0, 2300.0, 0.65, 1.2),
    "assault": (0.040, 85.0, 2400.0, 0.60, 1.1),   # StG 44, FG 42
    "mg_fast": (0.035, 80.0, 2600.0, 0.60, 1.0),   # MG 42: kurz und trocken, sehr hohe Kadenz
    "atr": (0.090, 50.0, 1600.0, 0.90, 2.2),       # PTRD-41: schwerer Panzerbuechsen-Knall
}
WEAPONS = {
    "kar98k": "rifle", "mosin": "rifle",
    "mp40": "smg", "ppsh41": "smg",
    "mg34": "mg", "dp28": "mg",
    # Neue Trupps (20.12.2026)
    "stg44": "assault", "fg42": "assault", "g43": "rifle", "mg42": "mg_fast",
    "kar98k_scope": "rifle", "pps43": "smg", "mosin_scope": "rifle", "ptrd41": "atr",
}


def gunshot_near(kind, rng):
    """Naher Schuss: kurzer Knall, kraeftiger Koerper, Druckwelle, Hall und Echo."""
    decay, thump_hz, body_hz, room, length = WEAPON_CLASS[kind]
    decay *= rng.uniform(0.85, 1.15)
    transient = lp(noise(0.01, rng), 5000) * env(0.01, 0.002, 0.0002)
    body = lp(noise(0.4, rng), body_hz * rng.uniform(0.9, 1.1)) * env(0.4, decay, 0.0005) * 2.2
    t = t_axis(0.3)
    sweep = thump_hz * (1.0 + 1.5 * np.exp(-t / 0.01))  # Tonhoehe faellt schnell ab
    thump = np.sin(2 * math.pi * np.cumsum(sweep) / RATE) * env(0.3, 0.05, 0.001) * 0.9
    crack = bp(noise(0.05, rng), 1800, 1.0) * env(0.05, 0.008, 0.0003) * 0.6
    dry = soft_clip(mix(transient, body, thump, crack), 1.8)
    wet = reverb(dry, length, room, 2500.0)
    echo = lp(delayed(dry, rng.uniform(0.14, 0.22), 0.18), 1500)
    out = mix(dry, wet * 0.35, echo)
    return pad(hp(lp(out, 7000), 40), length)


def gunshot_far(kind, rng):
    """Ferner Schuss: dumpfer Schlag, der ueber das Gelaende rollt."""
    decay, thump_hz, _, room, length = WEAPON_CLASS[kind]
    boom = lp(noise(0.6, rng), 700) * env(0.6, decay * 2.5, 0.008) * 2.0
    t = t_axis(0.6)
    low = np.sin(2 * math.pi * thump_hz * 0.8 * t) * env(0.6, 0.12, 0.01) * 0.7
    core = soft_clip(mix(boom, low), 1.2)
    rolls = mix(core, delayed(core, rng.uniform(0.3, 0.45), 0.35), delayed(core, rng.uniform(0.7, 1.0), 0.2))
    wet = reverb(core, length + 0.6, min(room + 0.2, 1.0), 900.0)
    return pad(hp(lp(mix(rolls, wet * 0.5), 2000), 35), length + 0.6)


def launcher_near(rng):
    """Panzerfaust-Abschuss: dumpfer Ausstoss und abziehendes Fauchen der Treibladung."""
    length = 1.6
    t = t_axis(0.25)
    thump = np.sin(2 * math.pi * 60.0 * (1 + np.exp(-t / 0.02)) * t) * env(0.25, 0.06, 0.002)
    pop = lp(noise(0.25, rng), 1200) * env(0.25, 0.04, 0.001) * 1.8
    hiss_len = 1.0
    hiss = bp(noise(hiss_len, rng), 1200, 0.7) * np.clip(t_axis(hiss_len) / 0.03, 0, 1) * np.exp(-t_axis(hiss_len) / 0.3) * 0.6
    dry = soft_clip(mix(thump, pop, delayed(hiss, 0.02)), 1.5)
    return pad(hp(lp(mix(dry, reverb(dry, 1.0, 0.6, 2000.0) * 0.3), 6000), 40), length)


def launcher_far(rng):
    """Panzerfaust fern: gedaempfter Schlag."""
    boom = lp(noise(0.5, rng), 500) * env(0.5, 0.12, 0.008) * 2.0
    return pad(hp(lp(mix(boom, reverb(boom, 1.5, 0.9, 800.0) * 0.5), 1500), 35), 2.0)


# --------------------------------------------------------------------------
# Granaten
# --------------------------------------------------------------------------

def explosion_near(rng):
    """Handgranate nah: kurzer Knall, tiefer Druckstoss, Splitter, herabregnende Erde, Hall."""
    length = 3.0
    t = t_axis(0.8)
    sweep = 70.0 * (1.0 + 2.0 * np.exp(-t / 0.02))
    blast = np.sin(2 * math.pi * np.cumsum(sweep) / RATE) * env(0.8, 0.12, 0.002) * 1.2
    body = lp(noise(0.8, rng), 1200) * env(0.8, 0.09, 0.001) * 2.5
    snap = lp(noise(0.015, rng), 5000) * env(0.015, 0.003, 0.0002)
    frags = np.zeros(int(0.6 * RATE))
    for _ in range(25):  # Splitter schwirren
        s0 = int(rng.uniform(0.01, 0.35) * RATE)
        f = bp(noise(0.06, rng), rng.uniform(1200, 2500), 3.0) * env(0.06, 0.012, 0.002) * rng.uniform(0.05, 0.2)
        frags[s0:s0 + len(f)] += f[: len(frags) - s0]
    dry = soft_clip(mix(snap, blast, body, frags), 2.0)
    dirt = delayed(debris(2.2, rng, 260, 2200) * 0.5, 0.25)
    wet = reverb(dry, length, 0.85, 1800.0)
    return pad(hp(lp(mix(dry, wet * 0.45, dirt), 6500), 30), length)


def explosion_far(rng):
    """Handgranate fern: dumpfer Schlag mit langem Nachrollen."""
    length = 3.5
    t = t_axis(1.0)
    low = np.sin(2 * math.pi * 55.0 * t) * env(1.0, 0.2, 0.01)
    boom = lp(noise(1.0, rng), 500) * env(1.0, 0.25, 0.01) * 2.0
    core = soft_clip(mix(low, boom), 1.3)
    rolls = mix(core, delayed(core, rng.uniform(0.4, 0.6), 0.4), delayed(core, rng.uniform(1.0, 1.4), 0.25))
    wet = reverb(core, length, 1.0, 700.0)
    return pad(hp(lp(mix(rolls, wet * 0.6), 1500), 30), length)


def grenade_land(rng):
    """Granate schlaegt auf: dumpfes Klonk auf Erde, kurzes Kullern."""
    clonk = bp(noise(0.15, rng), rng.uniform(500, 700), 5.0) * env(0.15, 0.02, 0.0005) * 3.0
    thud = lp(noise(0.1, rng), 400) * env(0.1, 0.015, 0.001) * 1.5
    roll = np.zeros(int(0.5 * RATE))
    for k in range(5):
        s0 = int((0.12 + k * 0.07 + rng.uniform(-0.01, 0.01)) * RATE)
        c = bp(noise(0.05, rng), rng.uniform(450, 650), 5.0) * env(0.05, 0.01) * (0.5 * 0.7 ** k)
        roll[s0:s0 + len(c)] += c[: len(roll) - s0]
    return pad(hp(mix(clonk, thud, roll, debris(0.2, rng, 10, 2000) * 0.4), 80), 0.6)


# --------------------------------------------------------------------------
# Einschlaege, Vorbeiflug
# --------------------------------------------------------------------------

def debris(seconds, rng, density=40, tone=3000.0):
    """Herabrieselnde Erdkruemel: viele kleine, gedaempfte Koernchen."""
    out = np.zeros(int(seconds * RATE))
    grain = lp(noise(0.006, rng), tone) * env(0.006, 0.0015)
    for _ in range(density):
        start = int(rng.beta(1.2, 3.0) * (len(out) - len(grain)))
        out[start:start + len(grain)] += grain * rng.uniform(0.1, 0.5)
    return out


def impact(surface, rng):
    """Einschlag einer Kugel je nach Oberflaeche, ohne schrilles Klingeln."""
    t = t_axis(0.5)
    if surface in ("ground", "earth"):
        thud = lp(noise(0.2, rng), 450) * env(0.2, 0.03, 0.001) * 2.0
        x = mix(thud, delayed(debris(0.35, rng), 0.01))
    elif surface == "wood":
        f = rng.uniform(220, 380)
        knock = bp(noise(0.25, rng), f, 4.0) * env(0.25, 0.04, 0.0005) * 3.0
        x = mix(knock, lp(noise(0.02, rng), 4000) * env(0.02, 0.003) * 0.5, delayed(debris(0.2, rng, 12, 2500), 0.01, 0.5))
    elif surface == "stone":
        chip = lp(noise(0.05, rng), 4500) * env(0.05, 0.006, 0.0003)
        x = mix(chip, delayed(debris(0.3, rng, 25, 4000), 0.005), lp(noise(0.15, rng), 800) * env(0.15, 0.025) * 0.5)
    elif surface == "metal":
        f = rng.uniform(1100, 1500)
        tink = (np.sin(2 * math.pi * f * t) + 0.3 * np.sin(2 * math.pi * f * 2.41 * t)) * env(0.5, 0.05, 0.0005)
        x = mix(lp(tink, 3500) * 0.6, lp(noise(0.02, rng), 3500) * env(0.02, 0.003) * 0.6)
    elif surface == "water":
        f = 600.0 * np.exp(-t / 0.03) + 180.0
        plop = np.sin(2 * math.pi * np.cumsum(f) / RATE) * env(0.5, 0.04, 0.002)
        x = mix(plop * 0.7, lp(hp(noise(0.3, rng), 400), 2500) * env(0.3, 0.07, 0.005) * 0.6)
    else:  # flesh
        x = lp(noise(0.15, rng), 300) * env(0.15, 0.02, 0.001) * 2.0
    return pad(hp(x, 60), 0.5)


def flyby(rng):
    """Vorbeiflug: kurzes, an- und abschwellendes Zischen mit leisem Schnalzen."""
    length = 0.22
    hiss = bp(noise(length, rng), rng.uniform(1500, 2200), 0.9)
    shape = np.exp(-((t_axis(length) - 0.08) / 0.035) ** 2)
    snap = lp(noise(0.01, rng), 4000) * env(0.01, 0.0015, 0.0002) * 0.6
    return pad(mix(hiss * shape, delayed(snap, 0.075)), 0.3)


# --------------------------------------------------------------------------
# Schritte, Welt, Oberflaeche
# --------------------------------------------------------------------------

def footstep(rng):
    """Schritt auf Erde: Ferse und Ballen, leises Knirschen."""
    heel = lp(noise(0.08, rng), 700) * env(0.08, 0.015, 0.002) * 1.5
    toe = lp(noise(0.08, rng), 1200) * env(0.08, 0.012, 0.002) * 0.6
    crunch = debris(0.12, rng, 15, 2500) * 0.6
    return pad(hp(mix(heel, delayed(toe, rng.uniform(0.04, 0.07)), crunch), 80), 0.2)


def crawl(rng):
    """Kriechen: Stoff- und Grasrascheln."""
    x = lp(hp(noise(0.45, rng), 300), 2500)
    swell = np.sin(np.linspace(0, math.pi, len(x))) ** 1.5
    return mix(x * swell * 0.5, debris(0.45, rng, 20, 2000))


def wood_crack(rng):
    """Einzelner Holzknacks (fuer Baum und Zaun)."""
    f = rng.uniform(180, 420)
    return mix(bp(noise(0.2, rng), f, 3.0) * env(0.2, 0.03, 0.0005) * 2.5,
               lp(noise(0.03, rng), 3500) * env(0.03, 0.004) * 0.6)


def tree_fall(rng):
    """Baum faellt: Knarren, Brechen der Aeste, dumpfer Aufprall mit Hall."""
    creak_len = 0.9
    t = t_axis(creak_len)
    pulses = (np.sin(2 * math.pi * (35 + 15 * t) * t) > 0.95).astype(float)
    creak = bp(pulses + noise(creak_len, rng) * 0.05, 420, 3.0) * np.linspace(0.3, 1.0, len(t)) * 1.5
    breaks = np.zeros(int(0.8 * RATE))
    for _ in range(10):
        s = int(rng.uniform(0.0, 0.6) * RATE)
        c = wood_crack(rng) * rng.uniform(0.2, 0.7)
        breaks[s:s + len(c)] += c[: len(breaks) - s]
    thud = lp(noise(0.8, rng), 250) * env(0.8, 0.15, 0.01) * 2.0
    crash = mix(breaks, thud, delayed(debris(0.8, rng, 80, 2500), 0.05))
    out = np.concatenate([creak, crash])
    return mix(out, reverb(out, 0.8, 0.5, 2000.0) * 0.3)


def fence_break(rng):
    """Zaun bricht: mehrere Holzknackse und Klappern."""
    out = np.zeros(int(0.8 * RATE))
    for _ in range(6):
        s = int(rng.uniform(0.0, 0.45) * RATE)
        c = wood_crack(rng) * rng.uniform(0.4, 1.0)
        out[s:s + len(c)] += c[: len(out) - s]
    return mix(out, reverb(out, 0.4, 0.3, 2500.0) * 0.25)


def ui_click(rng):
    """Weicher, kurzer Klick fuer die Oberflaeche."""
    t = t_axis(0.04)
    return lp(np.sin(2 * math.pi * rng.uniform(850, 1000) * t) * env(0.04, 0.006, 0.0005), 3000)


# --------------------------------------------------------------------------
# Flagge und Rundenende (weiche Blechblaeser-Toene, keine schrillen Hoehen)
# --------------------------------------------------------------------------

def horn(freq, seconds, rng):
    """Weicher Horn-Ton: bandbegrenzte Saegezahnwelle, Tiefpass, Vibrato, langsamer Einsatz."""
    t = t_axis(seconds)
    vib = 1.0 + 0.004 * np.sin(2 * math.pi * 5.0 * t)
    phase = np.cumsum(freq * vib) / RATE
    wave_ = sum(np.sin(2 * math.pi * k * phase) / k for k in range(1, 7))
    shape = np.clip(t / 0.06, 0, 1) * np.clip((seconds - t) / 0.15, 0, 1)
    return lp(wave_ * shape, 1400)


def melody(notes, rng, room=0.6):
    """Folge von (Frequenzen, Dauer)-Akkorden mit Hall."""
    parts = []
    for freqs, dur in notes:
        parts.append(mix(*[horn(f, dur, rng) for f in freqs]))
    x = np.concatenate(parts)
    return mix(x, reverb(x, 1.2, room, 2000.0) * 0.35)


def drum(rng, hits=2):
    """Gedaempfte Trommelschlaege (Flagge umkaempft)."""
    out = np.zeros(int(0.6 * RATE))
    for k in range(hits):
        t = t_axis(0.3)
        tone = np.sin(2 * math.pi * 110 * (1 + 0.5 * np.exp(-t / 0.02)) * t) * env(0.3, 0.08, 0.002)
        hit = mix(tone, lp(noise(0.3, rng), 900) * env(0.3, 0.03) * 0.6)
        s0 = int(k * 0.18 * RATE)
        out[s0:s0 + len(hit)] += hit[: len(out) - s0]
    return out


C3, D3, Eb3, E3, F3, G3, Ab3, A3, Bb3 = 130.8, 146.8, 155.6, 164.8, 174.6, 196.0, 207.7, 220.0, 233.1
C4 = 261.6


# --------------------------------------------------------------------------
# Stimmen
# --------------------------------------------------------------------------

PHRASES = {
    "de": {
        "move": ["Jawohl!", "Los, vorwärts!"],
        "stance": ["Runter!", "In Deckung!"],
        "attack": ["Angriff!", "Feuer!"],
        "retreat": ["Rückzug!", "Zurück!"],
        "hold_fire": ["Feuer einstellen!", "Nicht schießen!"],
        "fire_at_will": ["Feuer frei!", "Freies Feuer!"],
        "suppressed": ["Kopf runter!", "Deckung!"],
        "grenade_throw": ["Handgranate!", "Granate raus!"],
        "grenade_warning": ["Granate!", "Achtung, Granate!"],
        "run": ["Lauf!", "Schnell, Marsch!"],
        "stop": ["Halt!", "Stehen bleiben!"],
        "rejoin": ["Sammeln!", "Zu mir!"],
    },
    "ru": {
        "move": ["Есть!", "Вперёд!"],
        "stance": ["Ложись!", "В укрытие!"],
        "attack": ["В атаку!", "Огонь!"],
        "retreat": ["Отходим!", "Назад!"],
        "hold_fire": ["Не стрелять!", "Прекратить огонь!"],
        "fire_at_will": ["Огонь по готовности!", "Стреляй!"],
        "suppressed": ["Ложись!", "Голову ниже!"],
        "grenade_throw": ["Граната пошла!", "Бросаю!"],
        "grenade_warning": ["Граната!", "Ложись, граната!"],
        "run": ["Бегом!", "Быстрее!"],
        "stop": ["Стой!", "Стоять!"],
        "rejoin": ["Ко мне!", "Собраться!"],
    },
}
ESPEAK_VOICE = {"de": "mb-de6", "ru": "ru"}

# Funksprueche (ohne Position, ueber den Bus Stimmen) und Rufe beim Eintreffen.
RADIO = {
    "de": {"request": ["Verstärkung angefordert!", "Verstärkung ist unterwegs!"]},
    "ru": {"request": ["Подкрепление запрошено!", "Подкрепление в пути!"]},
}
ARRIVAL = {
    "de": ["Zur Stelle!", "Trupp meldet sich zur Stelle!"],
    "ru": ["Прибыли!", "Отделение на месте!"],
}


def speak(lang, text, rng):
    """Spricht ``text`` mit espeak-ng und bearbeitet es wie einen Ruf im Feld.

    Liefert ``None``, wenn espeak-ng fehlt.
    """
    exe = shutil.which("espeak-ng")
    if exe is None:
        return None
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "v.wav")
        pitch = str(int(rng.uniform(28, 42)))
        speed = str(int(rng.uniform(150, 175)))
        subprocess.run([exe, "-v", ESPEAK_VOICE[lang], "-p", pitch, "-s", speed, "-a", "150", "-w", path, text],
                       check=True, capture_output=True)
        with wave.open(path, "rb") as w:
            sr = w.getframerate()
            raw = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768.0
    src_t = np.arange(len(raw)) / sr
    x = np.interp(np.arange(int(len(raw) * RATE / sr)) / RATE, src_t, raw)
    x = soft_clip(hp(lp(x, 3800), 180) * 2.0, 1.4)  # etwas angestrengt, keine Zischlaute
    return mix(x, reverb(x, 0.4, 0.2, 2000.0) * 0.15)


def squelch(rng):
    """Kurzes Funkrauschen beim Ein- und Ausschalten."""
    return bp(noise(0.08, rng), 1800, 0.8) * env(0.08, 0.03, 0.002) * 0.5


def radio(lang, text, rng):
    """Funkspruch: Stimme durch ein schmales Band (Feldfunk), Rauschen am Anfang und Ende."""
    x = speak(lang, text, rng)
    if x is None:
        return None
    voice = soft_clip(bp(x, 1200, 0.6) * 2.5, 2.0)
    hiss = lp(hp(noise(len(voice) / RATE, rng), 1500), 4000) * 0.02
    return np.concatenate([squelch(rng), mix(voice, hiss), squelch(rng)])


def denied_tone(rng):
    """Dezenter Hinweiston: zwei weiche, fallende Toene (nicht genug Punkte)."""
    return np.concatenate([horn(G3, 0.15, rng), horn(Eb3, 0.3, rng)])


def grunt(kind, rng):
    """Schmerzenslaut ohne Worte: Stimmpulse durch Vokal-Formanten, gedaempft."""
    length = 0.35 if kind == "hit" else 0.8
    t = t_axis(length)
    f0 = rng.uniform(110, 150) * (1.0 - (0.35 if kind == "death" else 0.15) * t / length)
    phase = np.cumsum(f0) / RATE
    pulses = lp(np.maximum(0.0, np.sin(2 * math.pi * phase)) ** 3, 2000)
    source = pulses + lp(noise(length, rng), 2000) * 0.08  # Hauch
    vowel = mix(bp(source, 650, 5.0), bp(source, 1100, 6.0) * 0.6, bp(source, 2500, 8.0) * 0.15)
    shape = np.clip(t / 0.03, 0, 1) * np.exp(-t / (length * 0.45))
    return lp(vowel * shape, 3000)


# --------------------------------------------------------------------------
# Ausgabe
# --------------------------------------------------------------------------

def main():
    rng = np.random.default_rng(1944)
    for i in range(3):
        write("weapons/panzerfaust/near", f"ph_near_{i + 1:02d}.wav", launcher_near(rng), PEAK["near"])
    for i in range(2):
        write("weapons/panzerfaust/far", f"ph_far_{i + 1:02d}.wav", launcher_far(rng), PEAK["far"])
    for wid, kind in WEAPONS.items():
        for i in range(4):
            write(f"weapons/{wid}/near", f"ph_near_{i + 1:02d}.wav", gunshot_near(kind, rng), PEAK["near"])
        for i in range(2):
            write(f"weapons/{wid}/far", f"ph_far_{i + 1:02d}.wav", gunshot_far(kind, rng), PEAK["far"])
    for surface in ("ground", "earth", "wood", "stone", "metal", "water", "flesh"):
        for i in range(3):
            write(f"impacts/{surface}", f"ph_impact_{i + 1:02d}.wav", impact(surface, rng), PEAK["impact"])
    for i in range(3):
        write("explosions/grenade/near", f"ph_near_{i + 1:02d}.wav", explosion_near(rng), PEAK["explosion"])
    for i in range(2):
        write("explosions/grenade/far", f"ph_far_{i + 1:02d}.wav", explosion_far(rng), PEAK["explosion_far"])
    for i in range(3):
        write("world/grenade_land", f"ph_land_{i + 1:02d}.wav", grenade_land(rng), PEAK["impact"])
    write("ui/flag_gained", "ph_gained_01.wav", melody([([G3], 0.25), ([C4, G3, E3], 0.7)], rng), PEAK["signal"])
    write("ui/flag_lost", "ph_lost_01.wav", melody([([G3], 0.25), ([Eb3, C3], 0.7)], rng), PEAK["signal"])
    write("ui/flag_neutral", "ph_neutral_01.wav", melody([([D3, A3], 0.6)], rng), PEAK["signal"])
    write("ui/flag_contested", "ph_contested_01.wav", drum(rng), PEAK["signal"])
    write("music/victory", "ph_victory_01.wav",
          melody([([C3, G3], 0.4), ([F3, A3], 0.4), ([G3, D3], 0.4), ([C3, E3, G3, C4], 1.6)], rng, 0.8), PEAK["stinger"])
    write("music/defeat", "ph_defeat_01.wav",
          melody([([C3, G3], 0.6), ([Ab3, Eb3], 0.6), ([G3, D3], 0.6), ([C3, Eb3, G3], 1.8)], rng, 0.8), PEAK["stinger"])
    for i in range(4):
        write("flyby", f"ph_flyby_{i + 1:02d}.wav", flyby(rng), PEAK["flyby"])
    for i in range(4):
        write("foley/footstep", f"ph_step_{i + 1:02d}.wav", footstep(rng), PEAK["step"])
    for i in range(2):
        write("foley/crawl", f"ph_crawl_{i + 1:02d}.wav", crawl(rng), PEAK["step"])
        write("world/tree_fall", f"ph_tree_{i + 1:02d}.wav", tree_fall(rng), PEAK["world"])
        write("world/fence_break", f"ph_fence_{i + 1:02d}.wav", fence_break(rng), PEAK["world"])
    write("ui/click", "ph_click_01.wav", ui_click(rng), PEAK["ui"])
    write("ui/denied", "ph_denied_01.wav", denied_tone(rng), PEAK["signal"])
    for lang in ("de", "ru"):
        for i, text in enumerate(RADIO[lang]["request"]):
            x = radio(lang, text, rng)
            if x is not None:
                write(f"radio/{lang}/request", f"ph_request_{i + 1:02d}.wav", x, PEAK["radio"])
        for i, text in enumerate(ARRIVAL[lang]):
            x = speak(lang, text, rng)
            if x is not None:
                write(f"voices/{lang}/reinforce_arrived", f"ph_arrived_{i + 1:02d}.wav", x, PEAK["voice"])
    for lang, kinds in PHRASES.items():
        for kind, texts in kinds.items():
            for i, text in enumerate(texts):
                x = speak(lang, text, rng)
                if x is None:
                    print("espeak-ng fehlt: Stimmdateien bleiben unveraendert")
                    break
                write(f"voices/{lang}/{kind}", f"ph_{kind}_{i + 1:02d}.wav", x, PEAK["voice"])
        for kind in ("hit", "death"):
            for i in range(2):
                write(f"voices/{lang}/{kind}", f"ph_{kind}_{i + 1:02d}.wav", grunt(kind, rng), PEAK["grunt"])
    # Wind am 19.12.2026 auf Wunsch des Nutzers entfernt.
    print("Platzhalter erzeugt in", ROOT)


if __name__ == "__main__":
    main()
