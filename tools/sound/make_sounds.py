#!/usr/bin/env python3
"""Makes every sound effect in BSX Ltd from code and writes them as Ogg files with the list the
game reads (modules/ui/api/sound_list.gd). Nothing here is recorded, sampled or downloaded.

    pip install numpy scipy        (and ffmpeg on the PATH)
    python3 tools/sound/make_sounds.py              # all of them
    python3 tools/sound/make_sounds.py step tool    # only names starting with these

Names are "<family>.<sound>". One-shots come in several takes so nothing repeats exactly; loops
have no seam (see synth.py). One-shots peak at -3 dB, loops sit at -20 dB RMS, so a volume in the
game means the same whichever sound it is on.
"""
import subprocess
import sys
import zlib
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from synth import *  # noqa: E402,F403

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "modules/ui/assets/sounds"
LIST = ROOT / "modules/ui/api/sound_list.gd"
SOUNDS = {}


def shot(name, takes=1, peak_db=-3.0):
    def wrap_(fn):
        SOUNDS[name] = (fn, takes, False, peak_db)
        return fn
    return wrap_


def loop(name, takes=1, rms_db=-20.0):
    def wrap_(fn):
        SOUNDS[name] = (fn, takes, True, rms_db)
        return fn
    return wrap_


SMALL = room_ir(np.random.default_rng(1), 0.35, 6000, 0.0, 10, False)
HALL = room_ir(np.random.default_rng(2), 1.8, 4000, 0.012, 10, False)
GLASS = room_ir(np.random.default_rng(3), 0.9, 9000, 0.004, 6, False, 400)


# --- The interface: soft glass and warm tone, one family ------------------------------------

def blip(n, f, decay, amp=1.0, glass=0.35):
    """A small glassy note: a sine, its octave and a quick inharmonic glint."""
    x = modes(n, [f, f * 2.0, f * 3.93, f * 6.7], [decay, decay * 0.6, decay * 0.3, decay * 0.15],
              [1.0, 0.3 * glass, 0.35 * glass, 0.2 * glass])
    return amp * x * np.minimum(1.0, t_of(n) * 900)


@shot("ui.click", 3)
def _(r, k):
    n = secs(0.12)
    x = thump(n, 420, 190, 0.006, 0.035, 0.9) + click(r, n, 0.0006, 7000) * 0.7
    x += blip(n, 1320 * [1, 1.03, 0.97][k], 0.05, 0.28)
    return reverb(x, SMALL, 0.05)


@shot("ui.hover", 3)
def _(r, k):
    n = secs(0.06)
    return blip(n, 2300 * [1, 1.06, 0.95][k], 0.03, 0.6, 0.6) + click(r, n, 0.0003, 9000) * 0.12


@shot("ui.tick", 4)
def _(r, k):
    n = secs(0.09)
    x = blip(n, 2650 * [1, 1.05, 0.96, 1.02][k], 0.035, 0.6, 0.8) + thump(n, 700, 380, 0.004, 0.02, 0.4)
    return x + click(r, n, 0.0003, 10000) * 0.35


@shot("ui.key", 6)
def _(r, k):
    n = secs(0.07)
    f = r.uniform(0.92, 1.08)
    x = thump(n, 520 * f, 260 * f, 0.004, 0.022, 0.8) + click(r, n, 0.0005, 6500) * 0.8
    add(x, click(r, secs(0.02), 0.0004, 5000), secs(0.028), 0.25)
    return x


@shot("ui.toggle", 2)
def _(r, k):
    n = secs(0.16)
    x = np.zeros(n)
    add(x, thump(secs(0.05), 500, 240, 0.004, 0.03) + click(r, secs(0.05), 0.0005, 7000) * 0.6, 0)
    add(x, blip(secs(0.1), 1760 if k == 0 else 1318, 0.07, 0.4), secs(0.03))
    return x


def chord(r, n, notes, gap, decay, glass=0.4, room=GLASS, wet=0.16):
    x = np.zeros(n)
    for i, f in enumerate(notes):
        add(x, blip(n, f, decay, 0.8 / (1 + 0.12 * i), glass), secs(gap * i))
        add(x, blip(n, f * 1.003, decay * 0.9, 0.4 / (1 + 0.12 * i), glass), secs(gap * i))
    return reverb(x, room, wet)


@shot("ui.holo_open")
def _(r, k):
    n = secs(0.6)
    air = band(r, n, 900, 9000) * env(n, [(0, 0), (0.09, 0.6), (0.3, 0.1), (0.6, 0)])
    rise = sweep(n, 260, 1040, 0.5, (1, 0.35, 0.12)) * env(n, [(0, 0), (0.05, 0.35), (0.22, 0.1), (0.4, 0)])
    x = air * 0.5 + rise
    for i, f in enumerate([587.3, 880.0, 1174.7]):
        add(x, blip(n, f, 0.3, 0.4, 0.6), secs(0.05 + 0.045 * i))
    return reverb(x, GLASS, 0.2)


@shot("ui.holo_close")
def _(r, k):
    n = secs(0.45)
    air = band(r, n, 600, 7000) * env(n, [(0, 0), (0.03, 0.5), (0.2, 0.05), (0.45, 0)])
    fall = sweep(n, 900, 210, 0.7, (1, 0.3, 0.1)) * env(n, [(0, 0), (0.02, 0.4), (0.2, 0.08), (0.35, 0)])
    x = air * 0.45 + fall
    for i, f in enumerate([1174.7, 880.0, 587.3]):
        add(x, blip(n, f, 0.16, 0.3, 0.5), secs(0.035 * i))
    return reverb(x, GLASS, 0.14)


@shot("ui.holo_switch", 3)
def _(r, k):
    n = secs(0.28)
    f = [659.3, 740.0, 587.3][k]
    x = band(r, n, 2000, 9000) * ad(n, 0.01, 0.09) * 0.25
    add(x, blip(n, f * 2, 0.09, 0.45, 0.6), 0)
    add(x, blip(n, f * 3, 0.12, 0.4, 0.6), secs(0.05))
    return reverb(x, GLASS, 0.12)


@shot("ui.chime", 2)
def _(r, k):
    return chord(r, secs(1.6), [587.3, 880.0, 1174.7] if k == 0 else [587.3, 740.0, 1174.7], 0.09, 1.1)


@shot("ui.confirm", 2)
def _(r, k):
    return chord(r, secs(0.8), [880.0, 1318.5] if k == 0 else [784.0, 1174.7], 0.07, 0.45, 0.5)


@shot("ui.notice", 2)
def _(r, k):
    return chord(r, secs(0.9), [1174.7, 987.8] if k == 0 else [987.8, 1174.7], 0.11, 0.5, 0.3)


@shot("ui.error", 2)
def _(r, k):
    n = secs(0.42)
    x = np.zeros(n)
    for i, f in enumerate([233.1, 174.6] if k == 0 else [220.0, 164.8]):
        m = secs(0.24)
        tone = sweep(m, f, f * 0.985, 1, (1, 0.5, 0.33, 0.2, 0.12)) * env(m, [(0, 0), (0.006, 0.6), (0.1, 0.5), (0.24, 0)])
        add(x, tone + thump(m, 180, 90, 0.01, 0.06, 0.4), secs(0.11 * i))
    return reverb(lowpass(x, 2600), SMALL, 0.08)


@shot("ui.stamp", 2)
def _(r, k):
    n = secs(0.5)
    x = thump(n, 160, 62, 0.012, 0.16, 1.0) + band(r, n, 200, 2600) * ad(n, 0.001, 0.05) * 0.8
    add(x, band(r, secs(0.12), 1500, 7000) * ad(secs(0.12), 0.03, 0.08) * 0.12, secs(0.13))
    return reverb(x, SMALL, 0.12)


@shot("ui.scribble", 5)
def _(r, k):
    n = secs(r.uniform(0.09, 0.2))
    x = band(r, n, 1400, 7500) * np.sin(np.pi * np.arange(n) / n) ** 0.7
    return x * (0.6 + 0.4 * np.abs(np.interp(np.arange(n), np.linspace(0, n, 12), r.uniform(-1, 1, 12)))) + lowpass(x, 500) * 0.4


@shot("ui.paper", 3)
def _(r, k):
    n = secs(0.36)
    x = np.zeros(n)
    for _i in range(26):
        g = secs(r.uniform(0.004, 0.02))
        add(x, band(r, g, 900, 8500) * np.hanning(g), int(r.beta(2, 2.4) * (n - g)), r.uniform(0.2, 1.0))
    return x + band(r, n, 500, 5000) * np.sin(np.pi * np.arange(n) / n) * 0.18


@shot("ui.cash", 2)
def _(r, k):
    n = secs(1.2)
    x = chord(r, n, [1174.7, 1480.0, 1760.0, 2349.3], 0.055, 0.6, 0.7)
    for i in range(7):
        add(x, plate(r, secs(0.18), r.uniform(2600, 3900), 0.9, 0.12, 8), secs(0.02 + 0.045 * i + r.uniform(0, 0.02)), 0.14)
    return x


@shot("ui.ping", 2)
def _(r, k):
    return chord(r, secs(1.1), [1567.98, 1567.98] if k == 0 else [1396.9, 1396.9], 0.14, 0.5, 0.25)


@shot("ui.joined")
def _(r, k):
    return chord(r, secs(1.4), [440.0, 587.3, 880.0], 0.1, 0.8, 0.3)


@shot("ui.left")
def _(r, k):
    return chord(r, secs(1.3), [880.0, 587.3, 440.0], 0.1, 0.7, 0.2)


@shot("ui.level_up")
def _(r, k):
    return chord(r, secs(2.4), [440.0, 587.3, 740.0, 880.0, 1174.7], 0.085, 1.5, 0.5)


# --- Walking: a heavy exo boot, its rubber and the deck answering ----------------------------

def boot(r, n, weight):
    x = thump(n, 130 * r.uniform(0.92, 1.08), 58, 0.012, 0.09, weight)
    x += band(r, n, 150, 900) * ad(n, 0.002, 0.045) * 0.7           # the sole
    toe = secs(r.uniform(0.055, 0.085))                                # heel, then toe
    add(x, thump(secs(0.08), 150, 80, 0.008, 0.05, 0.4) + band(r, secs(0.08), 250, 1800) * ad(secs(0.08), 0.002, 0.03) * 0.4, toe)
    return x


def servo(r, n, f0, f1, amp):
    x = sweep(n, f0, f1, 1.0, (1, 0.5, 0.3, 0.12)) * np.sin(np.pi * np.arange(n) / n) ** 0.8
    return lowpass(x, 2600) * amp


@shot("step.metal", 8)
def _(r, k):
    n = secs(0.42)
    x = boot(r, n, 0.9)
    x += plate(r, n, r.uniform(150, 215), 0.8, 0.3) * 0.34 + click(r, n, 0.0012, 4200) * 0.35
    add(x, plate(r, secs(0.2), r.uniform(320, 460), 0.75, 0.12, 14), secs(r.uniform(0.05, 0.08)), 0.12)
    add(x, servo(r, secs(0.16), r.uniform(380, 460), r.uniform(520, 640), 0.035), secs(0.09))
    return reverb(x, SMALL, 0.12)


@shot("step.grating", 6)
def _(r, k):
    n = secs(0.5)
    x = boot(r, n, 0.6)
    for _i in range(3):
        add(x, plate(r, secs(0.35), r.uniform(420, 900), 0.95, 0.28, 18), secs(r.uniform(0, 0.03)), 0.2)
    for _i in range(4):                                                 # the bars rattling in their frame
        add(x, plate(r, secs(0.08), r.uniform(1200, 2200), 0.9, 0.06, 8), secs(r.uniform(0.03, 0.16)), r.uniform(0.04, 0.12))
    return reverb(x, SMALL, 0.12)


@shot("step.concrete", 6)
def _(r, k):
    n = secs(0.28)
    x = boot(r, n, 1.0) + band(r, n, 500, 4200) * ad(n, 0.002, 0.03) * 0.3
    for _i in range(6):
        add(x, click(r, secs(0.02), 0.0005, 7000), secs(r.uniform(0.01, 0.12)), r.uniform(0.02, 0.09))
    return reverb(x, SMALL, 0.08)


@shot("step.land", 4)
def _(r, k):
    n = secs(0.9)
    x = thump(n, 120, 38, 0.03, 0.34, 1.0) + band(r, n, 100, 1400) * ad(n, 0.001, 0.09) * 0.8
    x += plate(r, n, r.uniform(85, 125), 0.8, 0.7) * 0.4
    add(x, servo(r, secs(0.32), 620, 300, 0.09), secs(0.07))             # the knees taking it
    return reverb(drive(x, 1.3), SMALL, 0.16)


# --- Things knocking together ------------------------------------------------------------------

def knock(r, seconds, base, ring, weight, bright, room, wet, contact=0.0015):
    n = secs(seconds)
    x = plate(r, n, base, bright, ring) * 0.7 + click(r, n, contact, 6000) * 0.5
    x += thump(n, base * 1.4, base * 0.55, 0.015, 0.14 + weight * 0.25, weight)
    x += band(r, n, 200, 3000) * ad(n, 0.0008, 0.03) * 0.5
    return reverb(drive(x, 1.4), room, wet)


@shot("hit.light", 5)
def _(r, k):
    return knock(r, 0.6, r.uniform(520, 820), 0.42, 0.15, 0.95, SMALL, 0.1, 0.0007)


@shot("hit.medium", 5)
def _(r, k):
    return knock(r, 1.2, r.uniform(190, 290), 0.95, 0.5, 0.9, SMALL, 0.16)


@shot("hit.heavy", 5)
def _(r, k):
    n = secs(2.4)
    x = np.zeros(n)
    add(x, knock(r, 2.0, r.uniform(62, 88), 1.9, 1.0, 0.9, HALL, 0.16, 0.003), 0)
    add(x, knock(r, 1.0, r.uniform(130, 190), 0.8, 0.4, 0.85, SMALL, 0.1), secs(r.uniform(0.07, 0.13)), 0.35)
    return x


@shot("sfx.clunk", 4)
def _(r, k):
    return knock(r, 0.9, r.uniform(140, 200), 0.6, 0.7, 0.85, SMALL, 0.18, 0.002)


@shot("sfx.thud", 3)
def _(r, k):
    n = secs(0.7)
    x = thump(n, 100, 40, 0.02, 0.3, 1.0) + band(r, n, 60, 700) * ad(n, 0.002, 0.12) * 0.9
    return reverb(drive(x, 1.5), SMALL, 0.12)


@shot("sfx.ratchet", 3)
def _(r, k):
    n = secs(0.62)
    x = np.zeros(n)
    f = r.uniform(1500, 1900)
    at = 0.0
    for i in range(10):
        g = secs(0.05)
        add(x, plate(r, g, f, 0.9, 0.035, 10) * 0.6 + click(r, g, 0.0005, 8000), secs(at), r.uniform(0.7, 1.0))
        at += 0.046 + r.uniform(-0.003, 0.003)
    add(x, knock(r, 0.12, 420, 0.1, 0.4, 0.8, SMALL, 0.05), secs(at), 0.6)
    return x


@shot("sfx.rivet", 4)
def _(r, k):
    return knock(r, 0.8, r.uniform(380, 480), 0.5, 0.8, 0.95, SMALL, 0.14, 0.0009)


@shot("sfx.spark", 4)
def _(r, k):
    n = secs(0.6)
    x = np.zeros(n)
    for _i in range(40):
        g = secs(r.uniform(0.002, 0.014))
        add(x, highpass(noise(r, g), 1800) * np.exp(-np.arange(g) / (g * 0.3)), int(r.beta(1.2, 2.2) * (n - g)), r.uniform(0.2, 1.4))
    return reverb(x, SMALL, 0.08)


@shot("sfx.whoosh", 3)
def _(r, k):
    n = secs(0.95)
    x = band(r, n, 120, 700) * 0.8 + band(r, n, 700, 3600) * env(n, [(0, 0), (0.4, 0.8), (0.95, 0)])
    return x * np.sin(np.pi * np.arange(n) / n) ** 1.6


@loop("sfx.beam")
def _(r, k):
    n = secs(6)
    x = sum(loop_tone(n, f, a, r.uniform(0, 6), 0.6, 0.33) for f, a in [(55, .5), (110, .6), (110.6, .5), (165, .22), (220.7, .25), (331, .1), (440, .05)])
    air = loop_noise(r, n, [(300, -40), (900, -8), (2400, 0), (6000, -18), (12000, -50)])
    return x * loop_lfo(r, n, 3.0, 0.12) + air * 0.07 * loop_lfo(r, n, 1.0, 0.5)


@loop("sfx.servo")
def _(r, k):
    n = secs(4)
    x = sum(loop_tone(n, 92 * h, 0.6 / h ** 0.9, r.uniform(0, 6), 0.4, 1.0) for h in range(1, 14))
    gear = loop_tone(n, 780, 0.2, 0, 1.2, 4.0) + loop_tone(n, 1185, 0.1, 0, 1.0, 4.0)
    grit = loop_noise(r, n, [(200, -20), (900, 0), (3000, -10), (9000, -45)])
    return circular(lambda v: lowpass(v, 3200), x + gear + grit * 0.12 * loop_lfo(r, n, 12, 0.6))


@loop("sfx.hover_drive")
def _(r, k):
    n = secs(6)
    x = sum(loop_tone(n, f, a, r.uniform(0, 6), 0.8, 0.5) for f, a in [(62, .7), (63.2, .5), (124, .35), (248, .16), (373, .1)])
    air = loop_noise(r, n, [(60, -14), (250, 0), (900, -8), (3000, -20), (9000, -45)])
    return x * loop_lfo(r, n, 5, 0.12) + air * 0.45 * loop_lfo(r, n, 0.8, 0.25)


# --- The station -------------------------------------------------------------------------------

def bed(r, seconds, air, hum, sway=0.22):
    """A room's stereo air: two unlike noise fields sharing their middle, with machine hum under."""
    n = secs(seconds)
    mid = loop_noise(r, n, air)
    out = np.stack([mid * 0.6 + loop_noise(r, n, air) * 0.7 * loop_lfo(r, n, 0.12, sway) for _ in range(2)], 1)
    for f, a in hum:
        p = r.uniform(0, 6)
        tone = loop_tone(n, f, a, p) * loop_lfo(r, n, 0.2, 0.25)
        out[:, 0] += tone
        out[:, 1] += loop_tone(n, f * 1.002, a, p + 0.7) * loop_lfo(r, n, 0.2, 0.25)
    return out


def events_in(r, out, count, make, gain, lo=0.0):
    n = len(out)
    for i in range(count):
        s = make(r)
        pan = r.uniform(0.15, 0.85)
        at = int((i + r.uniform(0.1, 0.9)) / count * n)
        wrap(out[:, 0], s, at, gain * np.sqrt(1 - pan))
        wrap(out[:, 1], s, at + secs(0.0005), gain * np.sqrt(pan))


@loop("room.station", 1, -20)
def _(r, k):
    return bed(r, 20, [(30, -10), (90, 0), (300, -6), (1200, -20), (5000, -38), (12000, -60)], [(50, .5), (100, .3), (150, .08), (200, .05)])


@loop("room.design", 1, -20)
def _(r, k):
    out = bed(r, 24, [(40, -12), (120, 0), (500, -9), (2000, -22), (7000, -40), (14000, -60)], [(60, .35), (120, .22), (440, .012), (660, .01), (880, .007)])
    # The holotable and the wall screens thinking to themselves.
    def think(q):
        n = secs(0.5)
        x = np.zeros(n)
        for _i in range(int(q.integers(3, 8))):
            add(x, blip(secs(0.05), q.choice([1760, 2093, 2349, 2637, 3136]), 0.03, 0.5), secs(q.uniform(0, 0.4)))
        return lowpass(x, 3000)
    events_in(r, out, 7, think, 0.05)
    return out


@loop("room.corridor", 1, -20)
def _(r, k):
    out = bed(r, 20, [(40, -4), (110, 0), (400, -4), (1500, -16), (5000, -32), (12000, -60)], [(58, .5), (116, .3), (174, .12), (233, .06)], 0.35)
    events_in(r, out, 6, lambda q: reverb(plate(q, secs(0.5), q.uniform(180, 420), 0.7, 0.4), HALL, 0.8), 0.16)
    return out


@loop("room.crew", 1, -20)
def _(r, k):
    out = bed(r, 24, [(40, -10), (120, 0), (450, -7), (1800, -20), (6000, -36), (12000, -60)], [(50, .3), (100, .35), (200, .1), (300, .05)])
    n = len(out)
    fridge = loop_noise(r, n, [(80, -6), (140, 0), (420, -14), (2000, -40)]) * loop_lfo(r, n, 0.08, 0.7)
    out += np.stack([fridge * 0.5, fridge * 0.25], 1)

    def drip(q):                                                        # the coffee machine
        m = secs(0.09)
        f = q.uniform(900, 1500)
        return sweep(m, f, f * 1.6, 1) * ad(m, 0.004, 0.06)
    events_in(r, out, 26, drip, 0.05)
    return out


@loop("room.quarters", 1, -20)
def _(r, k):
    return bed(r, 24, [(30, -6), (80, 0), (250, -8), (900, -24), (4000, -46), (12000, -70)], [(43, .3), (86, .15)], 0.45)


@loop("room.stores", 1, -20)
def _(r, k):
    out = bed(r, 28, [(25, -4), (70, 0), (260, -5), (1000, -16), (4000, -32), (12000, -58)], [(48, .4), (96, .24), (144, .1)], 0.4)
    events_in(r, out, 8, lambda q: lowpass(reverb(knock(q, 0.8, q.uniform(90, 260), 0.6, 0.6, 0.8, SMALL, 0.1), HALL, 0.9), 1900), 0.3)

    def far_drive(q):
        m = secs(2.6)
        return lowpass(sweep(m, q.uniform(150, 210), q.uniform(210, 290), 1, (1, .6, .4, .3)) * np.sin(np.pi * np.arange(m) / m) ** 2, 900)
    events_in(r, out, 4, far_drive, 0.16)
    return out


@loop("room.refurb", 1, -20)
def _(r, k):
    out = bed(r, 20, [(30, -5), (90, 0), (420, -4), (1600, -13), (5000, -28), (12000, -55)], [(50, .4), (100, .35), (150, .16), (250, .08)], 0.3)
    events_in(r, out, 7, lambda q: lowpass(knock(q, 0.8, q.uniform(200, 500), 0.5, 0.4, 0.85, HALL, 0.4), 2600), 0.2)
    return out


@loop("room.dock", 1, -20)
def _(r, k):
    """The dock through your suit: no air to carry sound, only the frame's rumble in your boots
    and your own machinery."""
    out = bed(r, 28, [(18, -6), (40, 0), (90, -5), (200, -22), (600, -46), (3000, -70)], [(31, .7), (46.5, .35), (62, .2)], 0.55)
    n = len(out)
    pack = loop_noise(r, n, [(200, -30), (700, -6), (1300, 0), (2600, -12), (7000, -50)]) * 0.055
    whine = loop_tone(n, 415, 0.025, 0, 0.5, 0.2) + loop_tone(n, 831, 0.01, 0, 0.5, 0.2)
    out += np.stack([pack + whine, pack * 0.9 + whine], 1)
    return out


@loop("suit.breath", 1, -20)
def _(r, k):
    """Slow breaths inside the helmet: each its own length, in through the nose, out softer."""
    n = secs(30)
    out = np.zeros(n)
    at = 0.4
    while at < 26.5:
        a, b = r.uniform(1.25, 1.6), r.uniform(1.5, 2.0)
        m = secs(a)
        inn = band(r, m, 700, 3400) * np.sin(np.pi * (np.arange(m) / m) ** 0.8) ** 1.4
        inn = peak(peak(inn, 1500, 7, 2.5), 2700, 4, 3)
        wrap(out, inn, secs(at), 0.55)
        m2 = secs(b)
        ex = band(r, m2, 280, 1700) * np.sin(np.pi * (np.arange(m2) / m2) ** 0.55) ** 1.3
        ex = peak(peak(ex, 620, 7, 2), 1150, 4, 2.5)
        wrap(out, ex, secs(at + a + 0.18), 1.0)
        at += a + b + r.uniform(0.7, 1.4)
    return circular(lambda v: lowpass(v, 3600), out)


@loop("yard.jet", 1)
def _(r, k):
    n = secs(5)
    hiss = loop_noise(r, n, [(120, -26), (400, -12), (1200, -2), (2600, 0), (6000, -10), (14000, -34)])
    roar = loop_noise(r, n, [(30, -12), (90, 0), (260, -6), (700, -22)])
    return hiss * 0.75 * loop_lfo(r, n, 17, 0.1) + roar * 0.8 * loop_lfo(r, n, 9, 0.22)


@shot("yard.jet_puff", 5)
def _(r, k):
    n = secs(0.3)
    x = band(r, n, 500, 6500) * ad(n, 0.004, 0.2) + band(r, n, 70, 320) * ad(n, 0.003, 0.12) * 1.2
    return x + click(r, n, 0.001, 3500) * 0.3


@loop("yard.bot_hover", 1)
def _(r, k):
    return hover(r, 118, 0.3)


def hover(r, hz, whine):
    """Ducted fans: two that never quite agree, blade tone over the wash of air."""
    n = secs(6)
    x = np.zeros(n)
    for d in (1.0, 1.013):
        for h, a in [(1, .5), (2, .42), (3, .2), (4, .14), (6, .07), (9, .035)]:
            x += loop_tone(n, hz * d * h, a, r.uniform(0, 6), 0.35 * h ** 0.5, 0.33)
    wash = loop_noise(r, n, [(80, -18), (300, -4), (900, 0), (2600, -8), (7000, -26), (14000, -50)])
    high = loop_tone(n, hz * 17, whine * 0.12, 0, 2.5, 0.5) + loop_tone(n, hz * 17.2, whine * 0.1, 1, 2.5, 0.33)
    return x * loop_lfo(r, n, 6, 0.14) + wash * 0.5 * loop_lfo(r, n, 7, 0.16) + high


@loop("yard.worker_jets", 1)
def _(r, k):
    n = secs(6)
    x = loop_noise(r, n, [(60, -16), (200, -2), (700, 0), (2000, -5), (5000, -16), (12000, -44)]) * loop_lfo(r, n, 11, 0.2)
    low = loop_noise(r, n, [(25, -10), (60, 0), (140, -8), (400, -30)])
    return x * 0.8 + low * 0.7 + loop_tone(n, 86, 0.3, 0, 0.8, 0.5) + loop_tone(n, 173, 0.13, 1, 0.8, 0.5)


@loop("yard.ship_engine", 1)
def _(r, k):
    n = secs(10)
    deep = loop_noise(r, n, [(16, -12), (36, 0), (80, -3), (200, -12), (700, -28), (3000, -50)]) * loop_lfo(r, n, 2.3, 0.22)
    roar = loop_noise(r, n, [(150, -14), (420, 0), (1200, -8), (3500, -24), (9000, -50)]) * loop_lfo(r, n, 6, 0.3)
    tones = sum(loop_tone(n, f, a, r.uniform(0, 6), 1.0, 0.2) for f, a in [(41, .4), (41.7, .35), (82, .2), (123, .1), (164, .06)])
    return np.tanh((deep + roar * 0.32 + tones) * 0.8)


@loop("yard.airlock_pump", 1)
def _(r, k):
    n = secs(5)
    air = loop_noise(r, n, [(200, -24), (900, -4), (2500, 0), (6000, -8), (13000, -30)])
    x = air * 0.35
    beat = snap(5.0, n)
    for i in range(int(round(beat * n / RATE))):
        m = secs(0.16)
        s = thump(m, 95, 48, 0.02, 0.13, 1.3) + band(r, m, 180, 1100) * ad(m, 0.006, 0.08) * 0.6
        wrap(x, s, int(i / beat * RATE), r.uniform(0.85, 1.0))
    return x + loop_tone(n, 60, 0.25) + loop_tone(n, 120, 0.12)


def arc(r, seconds, rate, buzz):
    """An electric arc: a 100 Hz mains buzz torn up by hundreds of tiny spatters."""
    n = secs(seconds)
    x = loop_noise(r, n, [(300, -26), (1500, -8), (4200, 0), (9000, -5), (16000, -24)]) * 0.18 * loop_lfo(r, n, 30, 0.5)
    ph = snap(100, n) * t_of(n)
    x += circular(lambda v: bandpass(v, 180, 3800), saw(ph, snap(100, n) / RATE)) * buzz * loop_lfo(r, n, 5, 0.35)
    for _i in range(int(seconds * rate)):
        g = secs(r.uniform(0.001, 0.009))
        s = highpass(noise(r, g), r.uniform(600, 3500)) * np.exp(-np.arange(g) / (g * 0.35))
        wrap(x, s, int(r.integers(0, n)), min(4.0, r.pareto(2.6) * 0.8 + 0.2))
    return np.tanh(x * 0.9)


@loop("yard.weld_arc", 1)
def _(r, k):
    return arc(r, 6, 95, 0.32)


@shot("yard.door_motor", 2)
def _(r, k):
    """A heavy door: the bolts let go, the motor takes the load and runs, the door seats."""
    n = secs(1.7)
    x = np.zeros(n)
    add(x, knock(r, 0.4, 260, 0.2, 0.5, 0.8, SMALL, 0.1), 0, 0.55)
    m = secs(0.95)
    u = np.arange(m) / m
    f = 74 * (0.6 + 0.4 * np.minimum(1, u * 6)) * (1 - 0.25 * np.maximum(0, u - 0.85) / 0.15)
    ph = np.cumsum(f) / RATE
    motor = lowpass(saw(ph, f / RATE) + 0.6 * saw(ph * 3.02, f * 3.02 / RATE) + 0.3 * np.sin(TAU * ph * 11), 1500)
    motor += band(r, m, 200, 2600) * 0.5 * (0.7 + 0.3 * np.sin(TAU * ph * 1.0))
    add(x, motor * env(m, [(0, 0), (0.06, 0.5), (0.8, 0.42), (0.95, 0)]), secs(0.06))
    add(x, knock(r, 0.7, 72, 0.5, 1.0, 0.8, SMALL, 0.2, 0.003), secs(0.95), 1.0)
    return x


@shot("yard.door_seal", 2)
def _(r, k):
    n = secs(1.0)
    x = np.zeros(n)
    add(x, knock(r, 0.6, 66, 0.4, 1.0, 0.75, SMALL, 0.16, 0.003), 0)
    m = secs(0.7)
    add(x, band(r, m, 1300, 8000) * env(m, [(0, 0), (0.02, 0.5), (0.2, 0.25), (0.7, 0)]), secs(0.05))
    add(x, plate(r, secs(0.2), 900, 0.8, 0.09, 8), secs(0.34), 0.18)
    return x


@shot("yard.lock_beep")
def _(r, k):
    x = np.zeros(secs(0.7))
    for i, f in enumerate([880.0, 659.3]):
        m = secs(0.13)
        add(x, sweep(m, f, f, 1, (1, 0.15, 0.25, 0.05, 0.1)) * env(m, [(0, 0), (0.006, 0.6), (0.11, 0.55), (0.13, 0)]), secs(0.17 * i))
    return reverb(x, SMALL, 0.14)


@shot("yard.creak", 6)
def _(r, k):
    """A big frame easing: stick and slip exciting long steel, far off."""
    n = secs(r.uniform(1.6, 3.0))
    t = t_of(n)
    pulses = np.zeros(n)
    at, gap = 0.05, r.uniform(0.02, 0.05)
    total = n / RATE
    while at < total * 0.75:
        pulses[secs(at)] += r.uniform(0.3, 1.0) * np.sin(np.pi * at / (total * 0.78)) ** 0.7
        gap = float(np.clip(gap * r.uniform(0.86, 1.16), 0.007, 0.07))
        at += gap
    base = r.uniform(75, 150)
    ir = modes(secs(0.7), [base, base * 1.62, base * 2.41, base * 3.83, base * 5.5], [0.5, 0.42, 0.33, 0.2, 0.12], [1, .8, .55, .3, .15], r, 0.03)
    x = signal.fftconvolve(pulses, ir)[:n]
    return reverb(lowpass(x, 1700) * np.minimum(1, (total - t) * 3), HALL, 0.45)


@shot("yard.vent_puff", 4)
def _(r, k):
    n = secs(1.7)
    x = band(r, n, 180, 1800) * env(n, [(0, 0), (0.12, 0.9), (0.6, 0.35), (1.7, 0)]) + band(r, n, 1800, 7000) * env(n, [(0, 0), (0.06, 0.4), (0.4, 0.08), (1.4, 0)])
    add(x, plate(r, secs(0.2), 430, 0.7, 0.1, 8), 0, 0.12)
    return reverb(x, SMALL, 0.2)


@shot("yard.far_work", 6)
def _(r, k):
    """Somewhere down the station, somebody working."""
    kind = k % 3
    n = secs(3.2)
    x = np.zeros(n)
    if kind == 0:
        for i in range(int(r.integers(2, 5))):
            add(x, knock(r, 0.9, r.uniform(150, 330), 0.7, 0.5, 0.85, SMALL, 0.1), secs(0.45 * i + r.uniform(0, 0.12)), r.uniform(0.6, 1))
    elif kind == 1:
        m = secs(1.4)
        f = env(m, [(0, 60), (0.25, 190), (1.1, 190), (1.4, 80)])
        add(x, lowpass(saw(np.cumsum(f) / RATE, f / RATE), 1300) * env(m, [(0, 0), (0.1, 0.6), (1.2, 0.5), (1.4, 0)]), secs(0.1))
    else:
        for i in range(14):
            add(x, knock(r, 0.1, 340, 0.07, 0.5, 0.8, SMALL, 0.05), secs(0.1 + 0.052 * i), 0.8)
    return lowpass(reverb(x, HALL, 1.1), 1500)


@shot("yard.lamp", 2)
def _(r, k):
    n = secs(0.16)
    x = click(r, n, 0.0007, 6500) + plate(r, n, 1500, 0.8, 0.05, 8) * 0.35
    add(x, click(r, secs(0.05), 0.0006, 5000) + thump(secs(0.05), 420, 260, 0.004, 0.02, 0.5), secs(0.035), 0.7)
    return x


@shot("yard.tool_draw", 3)
def _(r, k):
    n = secs(0.6)
    x = np.zeros(n)
    add(x, click(r, secs(0.1), 0.0012, 4000) + thump(secs(0.1), 240, 120, 0.01, 0.06, 0.7), 0, 0.6)
    add(x, servo(r, secs(0.24), 300, 720, 0.28), secs(0.03))
    add(x, knock(r, 0.25, r.uniform(560, 700), 0.13, 0.5, 0.85, SMALL, 0.08, 0.0008), secs(0.25), 0.8)
    return x


@shot("yard.tool_holster", 3)
def _(r, k):
    n = secs(0.55)
    x = np.zeros(n)
    add(x, servo(r, secs(0.2), 680, 280, 0.25), 0)
    add(x, knock(r, 0.3, r.uniform(360, 460), 0.12, 0.7, 0.75, SMALL, 0.08, 0.0015), secs(0.18), 0.9)
    return x


@shot("yard.warp_jump")
def _(r, k):
    """A ship spooling up over 1.4 s (the effect's own spool), then gone: the picture's flash
    lands on the crack, and the tail rolls round the dock."""
    s = secs(1.4)
    n = secs(5.2)
    x = np.zeros(n)
    u = np.arange(s) / s
    whine = sweep(s, 95, 1500, 1.7, (1, .5, .3, .18, .1)) * u ** 1.6 * 0.4
    whine += sweep(s, 143, 2260, 1.7, (1, .4, .2)) * u ** 2 * 0.22
    rush = band(r, s, 200, 6000) * u ** 2.6 * 0.9
    sub = sweep(s, 28, 62, 1.0, (1, .4)) * u * 0.5
    x[:s] = (whine + rush + sub) * (1 - 0.2 * np.sin(TAU * np.cumsum(6 + 26 * u) / RATE) * u)
    x[s - secs(0.045):s] *= np.linspace(1, 0, secs(0.045))               # a breath of nothing
    m = n - s
    boom = thump(m, 92, 24, 0.12, 2.6, 1.5) + thump(m, 190, 45, 0.05, 0.6, 0.7) + click(r, m, 0.002, 12000) * 1.2
    boom += band(r, m, 60, 900) * ad(m, 0.002, 1.1) * 1.1 + band(r, m, 900, 9000) * ad(m, 0.001, 0.4) * 0.6
    boom += sweep(m, 1900, 40, 0.35, (1, .4, .2)) * ad(m, 0.003, 1.2) * 0.35
    add(x, drive(boom, 1.6), s)
    return reverb(x, room_ir(np.random.default_rng(9), 3.4, 3500, 0.03, 6, False), 0.3)


# --- Tools -------------------------------------------------------------------------------------

def grind(r, load):
    """A disc grinder's gearbox and motor; loaded, the disc tears at the steel."""
    n = secs(4)
    f = snap(176 if load else 196, n)
    ph = f * t_of(n) + 0.02 * np.sin(TAU * snap(2.5, n) * t_of(n))
    x = saw(ph, f / RATE) * 0.35 + saw(ph * 2, 2 * f / RATE) * 0.15
    x = circular(lambda v: bandpass(v, 120, 4200), x)
    x += loop_tone(n, f * 13, 0.16, 0, 0.9, 2.5) + loop_tone(n, f * 21, 0.06, 0, 0.9, 2.5)
    x += loop_noise(r, n, [(200, -20), (1200, -6), (4000, 0), (9000, -8), (15000, -26)]) * (0.10 if not load else 0.0)
    if load:
        grit = loop_noise(r, n, [(300, -16), (1400, -4), (3400, 0), (6500, -3), (14000, -20)])
        teeth = 0.6 + 0.4 * np.abs(np.sin(np.pi * ph * 0.5))
        x += grit * 0.55 * teeth * loop_lfo(r, n, 22, 0.35)
        for fr, a in [(1180, .1), (2270, .13), (3410, .08), (4730, .05)]:   # the work singing
            x += loop_noise(r, n, [(fr * 0.94, -40), (fr, 0), (fr * 1.06, -40)]) * a * loop_lfo(r, n, 6, 0.6)
        x += loop_noise(r, n, [(40, -10), (110, 0), (260, -14)]) * 0.25
        x = np.tanh(x * 1.2)
    return x


@loop("tool.grinder_free")
def _(r, k):
    return grind(r, False)


@loop("tool.grinder_bite")
def _(r, k):
    return grind(r, True)


@loop("tool.grinder_skate")
def _(r, k):
    n = secs(4)
    x = loop_noise(r, n, [(800, -26), (2600, -6), (5200, 0), (9000, -6), (15000, -24)]) * 0.35 * loop_lfo(r, n, 14, 0.7)
    for _i in range(90):
        wrap(x, plate(r, secs(0.05), r.uniform(1800, 3400), 0.95, 0.045, 9), int(r.integers(0, n)), r.uniform(0.1, 0.7))
    return x


def flame(r, seconds, body, edge):
    n = secs(seconds)
    x = loop_noise(r, n, [(40, -16), (120, -3), (320, 0), (900, -7), (2600, -14), (8000, -30)]) * body * loop_lfo(r, n, 13, 0.25)
    return x + loop_noise(r, n, [(900, -24), (3000, -4), (6500, 0), (12000, -8)]) * edge * loop_lfo(r, n, 9, 0.12)


@loop("tool.cutter")
def _(r, k):
    n = secs(5)
    x = flame(r, 5, 0.8, 0.45)
    for fr, a in [(740, .06), (1490, .045), (2980, .02)]:                   # the nozzle whistling
        x += loop_noise(r, n, [(fr * 0.97, -36), (fr, 0), (fr * 1.03, -36)]) * a
    return np.tanh(x)


@shot("tool.cutter_light", 3)
def _(r, k):
    n = secs(0.7)
    x = np.zeros(n)
    for i in range(3):
        add(x, click(r, secs(0.03), 0.0004, 9000), secs(0.03 * i), 0.5)
    at = secs(0.1)
    m = n - at
    add(x, thump(m, 150, 52, 0.02, 0.22, 1.2) + band(r, m, 90, 1500) * ad(m, 0.004, 0.3) * 1.2 + band(r, m, 1500, 8000) * ad(m, 0.003, 0.2) * 0.4, at)
    return x


@loop("tool.plasma")
def _(r, k):
    return arc(r, 5, 60, 0.5) + flame(r, 5, 0.1, 0.35)


@shot("tool.plasma_through", 2)
def _(r, k):
    n = secs(0.9)
    return band(r, n, 300, 9000) * ad(n, 0.004, 0.5) + sweep(n, 1300, 150, 0.5, (1, .4)) * ad(n, 0.004, 0.45) * 0.4 + thump(n, 130, 50, 0.02, 0.25, 0.8)


@loop("tool.grabber")
def _(r, k):
    n = secs(6)
    x = np.zeros(n)
    for f, a in [(73.4, .7), (73.9, .5), (146.8, .35), (220.2, .22), (293.7, .12), (440.5, .06)]:
        x += loop_tone(n, f, a, r.uniform(0, 6), 1.2, 0.5)
    shimmer = loop_noise(r, n, [(1200, -34), (2900, -4), (5200, 0), (9000, -20)]) * 0.045 * loop_lfo(r, n, 2, 0.8)
    return x * (1 + 0.16 * loop_tone(n, 11, 1.0)) + shimmer


@shot("tool.grabber_grip", 3)
def _(r, k):
    n = secs(0.75)
    x = knock(r, 0.5, r.uniform(210, 260), 0.25, 0.8, 0.8, SMALL, 0.1)
    out = np.zeros(max(n, len(x)))
    add(out, x, 0, 0.8)
    m = secs(0.5)
    add(out, sweep(m, 90, 360, 0.5, (1, .5, .25)) * env(m, [(0, 0), (0.06, 0.6), (0.5, 0)]), secs(0.02))
    return out


@shot("tool.grabber_drop", 3)
def _(r, k):
    n = secs(0.5)
    return sweep(n, 340, 70, 0.6, (1, .5, .25)) * ad(n, 0.004, 0.35) + knock(r, 0.4, 300, 0.15, 0.4, 0.7, SMALL, 0.0)[:n] * 0.4


@loop("tool.battery")
def _(r, k):
    n = secs(4)
    return loop_tone(n, 640, .4, 0, 2, 1) + loop_tone(n, 1283, .16, 0, 2, 1) + loop_tone(n, 100, .3) + loop_noise(r, n, [(500, -20), (2500, 0), (9000, -20)]) * 0.08


@shot("tool.zap", 4)
def _(r, k):
    n = secs(0.4)
    x = click(r, n, 0.0015, 14000) * 1.2
    for _i in range(16):
        g = secs(r.uniform(0.002, 0.012))
        add(x, highpass(noise(r, g), 900) * 2.2, secs(r.beta(1, 3) * 0.32), r.uniform(0.2, 1))
    return np.tanh(x + bandpass(np.sign(np.sin(TAU * 100 * t_of(n))), 200, 3000) * ad(n, 0.001, 0.2) * 0.4)


@shot("tool.stretch", 2)
def _(r, k):
    return knock(r, 0.4, r.uniform(620, 760), 0.18, 0.4, 0.9, SMALL, 0.08, 0.0007)


@shot("tool.throw", 2)
def _(r, k):
    n = secs(0.6)
    return thump(n, 150, 45, 0.03, 0.3, 1.1) + sweep(n, 480, 60, 0.4, (1, .4)) * ad(n, 0.003, 0.3) * 0.5 + band(r, n, 200, 2400) * ad(n, 0.004, 0.16) * 0.5


@loop("tool.socket_groan")
def _(r, k):
    n = secs(4)
    x = np.zeros(n)
    at = 0.0
    while at < 3.95:
        wrap(x, modes(secs(0.25), [96, 233, 377, 610, 987], [.2, .16, .12, .08, .05], [1, .9, .6, .4, .2], r, 0.04), secs(at), r.uniform(0.4, 1.0))
        at += r.uniform(0.018, 0.05)
    return circular(lambda v: lowpass(v, 2400), x)


@loop("tool.spray")
def _(r, k):
    return loop_noise(r, secs(4), [(500, -30), (2000, -8), (5500, 0), (11000, -4), (17000, -18)])


def air_motor(n, f, r):
    ph = np.cumsum(np.broadcast_to(f, n)) / RATE
    x = saw(ph, np.broadcast_to(f, n) / RATE) * 0.5 + saw(ph * 2.0, 2 * np.broadcast_to(f, n) / RATE) * 0.3
    return x


@loop("tool.socket_run", 3)
def _(r, k):
    n = secs(3)
    f = snap([228, 246, 212][k], n)
    x = circular(lambda v: bandpass(v, 160, 5200), air_motor(n, f, r))
    air = loop_noise(r, n, [(400, -22), (1600, -5), (4500, 0), (10000, -9)])
    return x * loop_lfo(r, n, 18, 0.12) + air * 0.3 + loop_tone(n, f * 7, 0.12, 0, 1.5, 3)


@loop("tool.socket_rattle", 2)
def _(r, k):
    n = secs(3)
    x = np.zeros(n)
    blows = 60
    for i in range(blows):
        m = secs(0.09)
        s = plate(r, m, 610 + 40 * k, 0.95, 0.07, 14) * 0.6 + click(r, m, 0.0007, 8000) * 0.9 + thump(m, 210, 95, 0.008, 0.04, 0.9)
        wrap(x, s, int(i / blows * n + r.uniform(-20, 20)), r.uniform(0.8, 1.0))
    return np.tanh(x)


@shot("tool.socket_stop", 3)
def _(r, k):
    n = secs(0.62)
    f = env(n, [(0, [228, 246, 212][k]), (0.5, 40), (0.62, 30)])
    x = bandpass(air_motor(n, f, r), 100, 4200) + band(r, n, 900, 7000) * 0.3
    return x * env(n, [(0, 0.8), (0.3, 0.3), (0.62, 0)])


@loop("tool.riveter")
def _(r, k):
    n = secs(3)
    x = loop_noise(r, n, [(800, -20), (4000, 0), (12000, -10)]) * 0.08
    for i in range(42):
        wrap(x, knock(r, 0.16, 400, 0.12, 0.9, 0.9, SMALL, 0.04, 0.0008), int(i / 42 * n), r.uniform(0.85, 1))
    return np.tanh(x)


@loop("tool.riveter_charge")
def _(r, k):
    n = secs(3)
    air = loop_noise(r, n, [(600, -26), (2200, -6), (5000, 0), (9000, -5), (15000, -22)])
    x = air * 0.6 * loop_lfo(r, n, 24, 0.15) + loop_tone(n, 310, .12, 0, 1.5, 2) + loop_tone(n, 622, .09, 0, 1.5, 2) + loop_tone(n, 1246, .03)
    for i in range(27):
        wrap(x, thump(secs(0.05), 130, 70, 0.01, 0.04, 0.6), int(i / 27 * n))
    return x


@shot("tool.riveter_punch", 4)
def _(r, k):
    """One heavy blow: the piston's thump in your arms, steel on steel, the plate ringing away,
    then the spent air."""
    n = secs(1.5)
    x = thump(n, 170, 44, 0.02, 0.36, 1.5) + click(r, n, 0.0012, 12000) * 1.3
    x += plate(r, n, r.uniform(250, 310), 0.95, 0.9) * 0.75 + band(r, n, 150, 2500) * ad(n, 0.0008, 0.05) * 1.0
    m = secs(0.7)
    add(x, band(r, m, 900, 9000) * env(m, [(0, 0), (0.03, 0.6), (0.2, 0.2), (0.7, 0)]), secs(0.05))
    return reverb(drive(x, 1.9), SMALL, 0.16)


@loop("tool.welder")
def _(r, k):
    return arc(r, 6, 130, 0.42)


@shot("tool.weld_done", 2)
def _(r, k):
    """The bead closing: the arc snaps off, the metal ticks as it cools."""
    n = secs(1.5)
    x = band(r, n, 1500, 9000) * ad(n, 0.001, 0.12) * 0.8
    at = 0.1
    while at < 1.4:
        add(x, plate(r, secs(0.05), r.uniform(1900, 3600), 0.9, 0.04, 8), secs(at), 0.35 * (1 - at / 1.5))
        at += r.uniform(0.04, 0.22)
    return x


@shot("tool.joint_break", 5)
def _(r, k):
    """A fastening letting go: a crack, the load jumping, a scrap of it spinning off."""
    n = secs(1.2)
    x = click(r, n, 0.001, 13000) * 1.4 + plate(r, n, r.uniform(330, 520), 0.95, 0.6) * 0.8 + thump(n, 190, 60, 0.012, 0.18, 1.1)
    at = r.uniform(0.09, 0.14)
    for i in range(4):
        add(x, plate(r, secs(0.12), r.uniform(1700, 2900), 0.95, 0.09, 10), secs(at), 0.3 / (1 + i))
        at += r.uniform(0.05, 0.1)
    return reverb(drive(x, 1.5), SMALL, 0.12)


@shot("tool.piece_free", 3)
def _(r, k):
    """A whole piece coming away: long steel groaning, then loose."""
    n = secs(2.2)
    x = np.zeros(n)
    at = 0.0
    while at < 0.5:
        add(x, modes(secs(0.6), [68, 141, 233, 397], [.5, .4, .3, .15], [1, .8, .5, .3], r, 0.05), secs(at), 0.3 + at)
        at += r.uniform(0.02, 0.05)
    add(x, knock(r, 1.6, r.uniform(75, 105), 1.3, 1.0, 0.9, HALL, 0.12, 0.002), secs(0.52), 1.8)
    return x


# --- The bot crew ------------------------------------------------------------------------------

BOT_HZ = {"general": 140, "welder": 165, "riveter": 130, "plater": 105, "wirer": 190, "pipe_fitter": 148,
          "hauler": 85, "inspector": 230, "refurbisher": 136, "frame_tech": 120, "fitout_tech": 125}
for _fam, _hz in BOT_HZ.items():
    SOUNDS["bot.hover_" + _fam] = ((lambda hz: lambda r, k: hover(r, hz, 0.5))(_hz), 1, True, -20.0)


@loop("bot.weld")
def _(r, k):
    return arc(r, 5, 80, 0.35)


@loop("bot.bolt")
def _(r, k):
    n = secs(3)
    f = snap(170, n)
    x = circular(lambda v: bandpass(v, 200, 4200), air_motor(n, f, r)) + loop_tone(n, f * 9, 0.14, 0, 1.2, 3)
    for i in range(48):
        wrap(x, click(r, secs(0.03), 0.0005, 6000), int(i / 48 * n), 0.35)
    return x


@loop("bot.scan")
def _(r, k):
    n = secs(4)
    f = 760 * 2 ** (0.45 * loop_tone(n, 0.75))
    x = np.sin(TAU * np.cumsum(f) / RATE)
    e = int(round(np.cumsum(f)[-1] / RATE))
    f *= e / (np.cumsum(f)[-1] / RATE)                                     # whole cycles round the loop
    ph = TAU * np.cumsum(f) / RATE
    x = np.sin(ph) * 0.5 + np.sin(ph * 2) * 0.12
    return x * loop_lfo(r, n, 8, 0.3) + loop_tone(n, 95, 0.12) + loop_noise(r, n, [(1500, -30), (5000, 0), (9000, -20)]) * 0.05


@shot("bot.rivet", 4)
def _(r, k):
    return knock(r, 0.7, r.uniform(330, 460), 0.4, 0.9, 0.92, SMALL, 0.12, 0.0009)


@shot("bot.bolt_run", 3)
def _(r, k):
    n = secs(1.15)
    x = np.zeros(n)
    m = secs(0.85)
    f = env(m, [(0, 60), (0.12, 230), (0.6, 215), (0.85, 120)]) * r.uniform(0.94, 1.06)
    add(x, bandpass(air_motor(m, f, r), 150, 4500) * env(m, [(0, 0), (0.05, 0.6), (0.8, 0.6), (0.85, 0)]), 0)
    for i in range(5):
        add(x, knock(r, 0.1, 620, 0.06, 0.5, 0.9, SMALL, 0.04, 0.0006), secs(0.7 + 0.055 * i), 0.7)
    add(x, knock(r, 0.2, 380, 0.12, 0.6, 0.8, SMALL, 0.08), secs(0.99), 0.6)
    return x


@shot("bot.charge", 2)
def _(r, k):
    n = secs(1.3)
    x = np.zeros(n)
    add(x, knock(r, 0.4, 240, 0.2, 0.8, 0.8, SMALL, 0.1), 0)
    m = secs(1.0)
    add(x, sweep(m, 160, 660, 0.6, (1, .35, .15)) * env(m, [(0, 0), (0.15, 0.35), (0.7, 0.2), (1.0, 0)]), secs(0.12))
    add(x, blip(secs(0.3), 1318, 0.2, 0.3), secs(0.95))
    return x


def chirp(r, notes, glide):
    """A bot speaking: short whistled syllables, each sliding, a little of its speaker's body."""
    out = np.zeros(secs(0.14 * len(notes) + 0.35))
    at = 0.0
    for f in notes:
        m = secs(r.uniform(0.055, 0.12))
        g = 2 ** (r.uniform(-glide, glide))
        s = sweep(m, f, f * g, 1, (1, .28, .16, .07)) * np.sin(np.pi * np.arange(m) / m) ** 0.6
        s *= 1 + 0.35 * np.sin(TAU * r.uniform(28, 60) * t_of(m))
        add(out, s, secs(at), r.uniform(0.6, 1.0))
        at += m / RATE + r.uniform(0.012, 0.05)
    return reverb(peak(bandpass(out, 320, 5200), 1500, 5, 1.5), SMALL, 0.1)


@shot("bot.chirp", 8)
def _(r, k):
    scale = np.array([392, 440, 494, 587, 659, 784, 880, 988, 1175])
    return chirp(r, r.choice(scale, int(r.integers(2, 6))), 0.45)


@shot("bot.done", 4)
def _(r, k):
    root = [440, 494, 392, 523][k]
    return chirp(r, [root, root * 1.25, root * 1.5, root * 2], 0.12)


# --- The refurb shop ---------------------------------------------------------------------------

@loop("refurb.scanner")
def _(r, k):
    n = secs(4)
    x = loop_tone(n, 660, .3, 0, 5, 1.5) + loop_tone(n, 990, .12, 1, 7, 1.5) + loop_tone(n, 110, .14)
    return x * loop_lfo(r, n, 4, 0.4) + loop_noise(r, n, [(2000, -20), (6000, 0), (11000, -18)]) * 0.05


@loop("refurb.nut_runner")
def _(r, k):
    n = secs(3)
    f = snap(152, n)
    x = circular(lambda v: bandpass(v, 140, 3800), air_motor(n, f, r))
    for i in range(54):
        wrap(x, click(r, secs(0.04), 0.0006, 7000) + plate(r, secs(0.04), 900, 0.9, 0.03, 8) * 0.4, int(i / 54 * n), 0.45)
    return x


@loop("refurb.blaster")
def _(r, k):
    n = secs(4)
    x = loop_noise(r, n, [(150, -14), (600, -5), (2200, 0), (6000, -2), (13000, -14)]) * loop_lfo(r, n, 26, 0.18)
    for _i in range(160):                                                   # grit on the part
        wrap(x, plate(r, secs(0.03), r.uniform(1800, 4200), 0.9, 0.025, 6), int(r.integers(0, n)), r.uniform(0.1, 0.8))
    return x + loop_tone(n, 58, 0.3) + loop_tone(n, 116, 0.18)


@loop("refurb.welder")
def _(r, k):
    return arc(r, 5, 110, 0.36)


@loop("refurb.probe")
def _(r, k):
    n = secs(4)
    x = loop_tone(n, 60, .4) + loop_tone(n, 120, .25) + loop_tone(n, 180, .1) + loop_tone(n, 420, .1, 0, 1, 3) + loop_tone(n, 1260, .03, 0, 2, 3)
    return x * loop_lfo(r, n, 3, 0.25)


@loop("refurb.cutter")
def _(r, k):
    return np.tanh(arc(r, 5, 70, 0.4) * 0.8 + flame(r, 5, 0.5, 0.4))


@loop("refurb.crane")
def _(r, k):
    n = secs(4)
    f = snap(94, n)
    x = circular(lambda v: bandpass(v, 60, 1900), air_motor(n, f, r)) + loop_tone(n, f * 8, 0.12, 0, 1, 2)
    for i in range(22):                                                     # its wheels over the rail
        wrap(x, thump(secs(0.08), 140, 80, 0.01, 0.05, 0.5) + band(r, secs(0.08), 300, 1500) * ad(secs(0.08), 0.002, 0.04) * 0.4, int(i / 22 * n), r.uniform(0.3, 0.7))
    return x + loop_noise(r, n, [(100, -12), (500, 0), (2500, -14), (8000, -40)]) * 0.14


@loop("refurb.beep", 1, -23)
def _(r, k):
    n = secs(2)
    x = np.zeros(n)
    for i in range(2):
        m = secs(0.42)
        wrap(x, sweep(m, 1020, 1020, 1, (1, .1, .22, .04, .08)) * env(m, [(0, 0), (0.008, .5), (0.4, .5), (0.42, 0)]), secs(i))
    return x


@shot("refurb.thunk", 3)
def _(r, k):
    return knock(r, 0.8, r.uniform(80, 110), 0.5, 1.0, 0.8, SMALL, 0.18, 0.003)


@shot("refurb.chime")
def _(r, k):
    return chord(r, secs(1.8), [659.3, 987.8, 1318.5], 0.11, 1.0, 0.4)


@shot("refurb.buzz")
def _(r, k):
    n = secs(0.6)
    return lowpass(saw(110 * t_of(n), 110 / RATE) + 0.6 * saw(116.5 * t_of(n), 116.5 / RATE), 1500) * env(n, [(0, 0), (0.008, .6), (0.42, .55), (0.6, 0)])


@shot("refurb.clang", 3)
def _(r, k):
    n = secs(2.4)
    x = np.zeros(n)
    at = 0.0
    for i in range(4):
        add(x, knock(r, 1.6, r.uniform(150, 420), 1.2, 0.6, 0.95, HALL, 0.12), secs(at), 1.0 / (1 + 0.6 * i))
        at += r.uniform(0.09, 0.2)
    return x


# --- The design room ----------------------------------------------------------------------------

@loop("design.table")
def _(r, k):
    """The holotable: a glass harmonic held very quietly over its projector's hum."""
    n = secs(12)
    x = np.zeros(n)
    for f, a in [(146.8, .5), (220, .32), (293.7, .22), (440, .12), (587.3, .08), (880.4, .05), (1174.7, .025)]:
        x += loop_tone(n, f, a, r.uniform(0, 6), 0.8, 0.17) * loop_lfo(r, n, 0.25, 0.6)
    return x + loop_noise(r, n, [(800, -30), (3000, -6), (7000, 0), (13000, -20)]) * 0.05 * loop_lfo(r, n, 0.3, 0.6) + loop_tone(n, 73.4, .3)


@shot("design.open")
def _(r, k):
    n = secs(1.4)
    x = sweep(n, 73, 294, 0.5, (1, .4, .2)) * env(n, [(0, 0), (0.15, .35), (0.6, .12), (1.4, 0)])
    x += band(r, n, 1200, 9000) * env(n, [(0, 0), (0.2, .35), (0.7, .06), (1.4, 0)])
    for i, f in enumerate([293.7, 440, 587.3, 880, 1174.7]):
        add(x, blip(secs(1.0), f, 0.7, 0.35, 0.6), secs(0.08 + 0.06 * i))
    return reverb(x, GLASS, 0.3)


@shot("design.close")
def _(r, k):
    n = secs(0.9)
    x = sweep(n, 330, 73, 0.6, (1, .4, .2)) * env(n, [(0, 0), (0.03, .4), (0.4, .1), (0.9, 0)]) + band(r, n, 800, 6000) * env(n, [(0, 0), (0.04, .3), (0.9, 0)])
    for i, f in enumerate([880, 587.3, 440]):
        add(x, blip(secs(0.5), f, 0.3, 0.3, 0.5), secs(0.05 * i))
    return reverb(x, GLASS, 0.22)


@shot("design.walk_in")
def _(r, k):
    n = secs(2.4)
    x = band(r, n, 100, 5000) * env(n, [(0, 0), (0.8, .8), (1.1, .2), (2.4, 0)]) + sweep(n, 55, 220, 0.8, (1, .5, .3)) * env(n, [(0, 0), (0.85, .5), (1.3, .1), (2.4, 0)])
    add(x, chord(r, secs(1.4), [293.7, 440, 587.3, 880], 0.03, 1.0, 0.5), secs(0.8), 0.6)
    return reverb(x, GLASS, 0.25)


@shot("design.walk_out")
def _(r, k):
    n = secs(1.5)
    x = band(r, n, 100, 5000) * env(n, [(0, 0), (0.12, .8), (1.5, 0)]) + sweep(n, 240, 50, 0.6, (1, .5, .3)) * env(n, [(0, 0), (0.08, .5), (1.5, 0)])
    return reverb(x, GLASS, 0.2)


@shot("design.place", 4)
def _(r, k):
    """A part set into the plan: a tiny magnetic latch with a glass edge."""
    n = secs(0.4)
    x = thump(n, 260, 105, 0.01, 0.09, 1.0) + click(r, n, 0.0007, 7000) * 0.5
    add(x, blip(secs(0.3), [880, 987.8, 1174.7, 784][k], 0.2, 0.35, 0.7), secs(0.02))
    return reverb(x, GLASS, 0.1)


@shot("design.remove", 3)
def _(r, k):
    n = secs(0.4)
    x = sweep(n, 720, 170, 0.6, (1, .3)) * ad(n, 0.003, 0.18) * 0.7 + band(r, n, 1500, 9000) * ad(n, 0.01, 0.2) * 0.4
    return reverb(x, GLASS, 0.1)


@shot("design.move", 4)
def _(r, k):
    n = secs(0.2)
    return thump(n, 340, 190, 0.007, 0.05, 0.9) + blip(n, [1320, 1175, 1480, 1245][k], 0.07, 0.25, 0.6) + click(r, n, 0.0005, 6000) * 0.3


@shot("design.draw", 4)
def _(r, k):
    n = secs(0.3)
    x = band(r, n, 1800, 8000) * env(n, [(0, 0), (0.05, .4), (0.16, .1), (0.3, 0)])
    return x + sweep(n, 480, 900 + 60 * k, 0.6, (1, .3)) * env(n, [(0, 0), (0.05, .4), (0.2, .05), (0.3, 0)])


@shot("design.big_change", 2)
def _(r, k):
    n = secs(1.0)
    x = thump(n, 150, 55, 0.03, 0.3, 1.0) + sweep(n, 220, 440, 0.5, (1, .4)) * env(n, [(0, 0), (0.1, .3), (1.0, 0)])
    add(x, chord(r, secs(0.8), [587.3, 880], 0.05, 0.5), secs(0.08), 0.5)
    return x


@loop("design.hydraulics")
def _(r, k):
    n = secs(5)
    f = snap(68, n)
    x = circular(lambda v: bandpass(v, 60, 1300), air_motor(n, f, r)) * 0.8 + loop_tone(n, f * 9, .16, 0, 1.2, 1)
    return x + loop_noise(r, n, [(300, -16), (1400, 0), (4000, -8), (11000, -34)]) * 0.22 * loop_lfo(r, n, 3, 0.3)


@shot("design.hydraulics_stop", 3)
def _(r, k):
    n = secs(1.0)
    x = np.zeros(n)
    add(x, knock(r, 0.7, r.uniform(90, 130), 0.4, 1.0, 0.8, SMALL, 0.15, 0.003), 0)
    add(x, band(r, secs(0.6), 1200, 7500) * env(secs(0.6), [(0, 0), (0.03, .35), (0.6, 0)]), secs(0.06))
    return x


# --- The company's moments -----------------------------------------------------------------------

def brass(r, n, f, bright=1.0):
    """A warm swell of detuned saws, for the little fanfares."""
    t = t_of(n)
    out = np.zeros((n, 2))
    for i, d in enumerate([-0.006, -0.002, 0.003, 0.007]):
        g = f * (1 + d) * (1 + 0.003 * np.sin(TAU * 5.1 * t + i) * np.minimum(1, t * 2))
        s = saw(np.cumsum(g) / RATE, g / RATE)
        out[:, i % 2] += s
        out[:, (i + 1) % 2] += s * 0.5
    dark = lowpass(out, 700)
    open_ = lowpass(out, 2600 * bright)
    e = np.minimum(1, t / 0.12)[:, None]
    return (dark * (1 - 0.6 * e) + open_ * 0.6 * e) * 0.22


def fanfare(r, seconds, chords, hits):
    """chords: [(start, length, [Hz])]; hits: starts of a low drum with an anvil on it."""
    n = secs(seconds)
    x = np.zeros((n, 2))
    for at, length, notes in chords:
        m = secs(length)
        for f in notes:
            add(x, brass(r, m, f) * env(m, [(0, 0), (0.05, 1), (length * 0.6, .8), (length, 0)])[:, None], secs(at), 0.9)
            b = blip(secs(1.4), f * 2, 1.0, 0.10, 0.5)
            add(x, np.stack([b, b], 1), secs(at))
    for at in hits:
        d = thump(secs(1.2), 120, 46, 0.03, 0.8, 0.9) + plate(r, secs(1.2), 420, 0.9, 1.0) * 0.16
        add(x, np.stack([d, d], 1), secs(at))
    return reverb(x, room_ir(np.random.default_rng(5), 2.6, 6000, 0.02, 8), 0.32)


D, E_, FS, G, A, B, CS = 146.83, 164.81, 185.0, 196.0, 220.0, 246.94, 277.18


@shot("moment.job_done", 3)
def _(r, k):
    """A fastening job finished: the last knock and two warm notes."""
    n = secs(1.4)
    x = np.zeros(n)
    add(x, knock(r, 0.9, r.uniform(180, 230), 0.6, 0.6, 0.85, SMALL, 0.12), 0, 0.55)
    add(x, chord(r, secs(1.2), [[587.3, 880], [659.3, 987.8], [587.3, 740]][k], 0.09, 0.7, 0.4), secs(0.06), 0.6)
    return x


@shot("moment.stage_done")
def _(r, k):
    return fanfare(r, 4.0, [(0.0, 0.7, [D, A]), (0.32, 0.7, [G, B]), (0.7, 2.6, [D, A, D * 2, FS * 2])], [0.0, 0.7])


@shot("moment.signed")
def _(r, k):
    return fanfare(r, 3.6, [(0.0, 0.9, [B / 2, FS, B]), (0.45, 2.6, [D, A, D * 2, E_ * 2])], [0.0, 0.45])


@shot("moment.handed_over")
def _(r, k):
    return fanfare(r, 5.4, [(0.0, 0.8, [G, D * 2]), (0.4, 0.8, [A, E_ * 2]), (0.8, 0.9, [B, FS * 2]), (1.3, 3.4, [D / 2, D, A, D * 2, FS * 2, A * 2])], [0.0, 0.4, 0.8, 1.3])


@shot("moment.arrived", 2)
def _(r, k):
    """A delivery in: the yard's two-tone tannoy bell."""
    n = secs(2.2)
    x = np.zeros(n)
    for i, f in enumerate([587.3, 440.0] if k == 0 else [587.3, 493.9]):
        add(x, modes(secs(1.8), [f, f * 2.0, f * 3.01, f * 4.2], [1.6, .9, .5, .3], [1, .35, .18, .08]), secs(0.42 * i), 0.8)
    return reverb(bandpass(x, 260, 4200), HALL, 0.2)


@shot("launch.horn")
def _(r, k):
    """The yard's horn: three great pipes a fifth and an octave apart, rolling round the dock."""
    n = secs(3.4)
    t = t_of(n)
    x = np.zeros(n)
    for f, a in [(73.4, 1.0), (74.0, .8), (110.0, .7), (146.8, .5), (220.4, .25)]:
        bend = f * (1 - 0.05 * np.exp(-t * 7) - 0.04 * np.maximum(0, t - 2.9))
        x += lowpass(saw(np.cumsum(bend) / RATE, bend / RATE), 900 + 5 * f) * a
    x += band(r, n, 90, 1200) * 0.25
    x = drive(x * 0.5, 1.8) * env(n, [(0, 0), (0.16, 1), (2.8, .92), (3.4, 0)])
    return reverb(x, room_ir(np.random.default_rng(12), 4.2, 2600, 0.05, 8), 0.4)


@shot("launch.smash")
def _(r, k):
    n = secs(2.4)
    x = click(r, n, 0.002, 14000) * 1.2 + highpass(noise(r, n), 2200) * ad(n, 0.0008, 0.16) * 1.6 + thump(n, 210, 80, 0.012, 0.12, 0.8)
    for _i in range(70):
        at = r.beta(1.0, 4.5) * 1.7
        f = r.uniform(2400, 9000)
        g = secs(r.uniform(0.05, 0.3))
        add(x, modes(g, [f, f * 1.53, f * 2.2], [g / RATE, g / RATE * .6, g / RATE * .4], [1, .5, .3], r), secs(at), r.uniform(0.04, 0.26))
    x += band(r, n, 2500, 11000) * env(n, [(0, 0), (0.1, .22), (0.8, .08), (2.4, 0)])     # the foam
    return reverb(x, SMALL, 0.12)


@shot("launch.ignite")
def _(r, k):
    n = secs(5.0)
    x = band(r, n, 30, 300) * env(n, [(0, 0), (0.25, .5), (1.2, 1.2), (3, .8), (5, 0)]) + band(r, n, 300, 4500) * env(n, [(0, 0), (0.3, .5), (1.0, .4), (5, 0)])
    x += thump(n, 80, 26, 0.2, 2.4, 1.2) + sweep(n, 60, 190, 0.5, (1, .5, .3, .2)) * env(n, [(0, 0), (1.5, .35), (5, 0)])
    return reverb(drive(x, 1.4), HALL, 0.25)


# --- Writing them out ---------------------------------------------------------------------------

def encode(path, x, quality):
    x = np.asarray(x, dtype=np.float32)
    ch = 1 if x.ndim == 1 else 2
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", str(ch), "-i", "-",
                    "-map_metadata", "-1", "-fflags", "+bitexact", "-flags", "+bitexact", "-serial_offset", "1",
                    "-c:a", "libvorbis", "-q:a", str(quality), str(path)], input=x.tobytes(), check=True)


def render(name):
    fn, takes, is_loop, level = SOUNDS[name]
    out = []
    for k in range(takes):
        r = np.random.default_rng(zlib.crc32(f"{name}/{k}".encode()))
        x = fn(r, k)
        if is_loop:
            x = x - np.mean(x, axis=0)
            x = to_rms(x, level)
        else:
            x = trim(highpass(np.concatenate([x, np.zeros((secs(0.02),) + x.shape[1:])]), 22))
            x = to_peak(x, level)
        out.append(x)
    return out


def write_list():
    lines = ["class_name SoundList", "extends RefCounted",
             "## Every sound effect BSX has: name -> [takes, loops]. Written by tools/sound/make_sounds.py",
             "## with the Ogg files in modules/ui/assets/sounds; edit that, not this. Play them with Sounds.",
             "", "const SOUNDS := {"]
    for name in sorted(SOUNDS):
        _fn, takes, is_loop, _level = SOUNDS[name]
        lines.append('\t"%s": [%d, %s],' % (name, takes, "true" if is_loop else "false"))
    lines.append("}")
    LIST.write_text("\n".join(lines) + "\n", encoding="utf-8")


def file_name(name, k):
    return "%s_%d.ogg" % (name.replace(".", "_"), k + 1)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    want = sys.argv[1:]
    for name in sorted(SOUNDS):
        if want and not any(name.startswith(w) for w in want):
            continue
        for k, x in enumerate(render(name)):
            encode(OUT / file_name(name, k), x, 4 if x.ndim == 1 else 3)
    keep = {file_name(n, k) for n, s in SOUNDS.items() for k in range(s[1])}
    for f in OUT.glob("*.ogg"):
        if f.name not in keep:
            f.unlink()
            Path(str(f) + ".import").unlink(missing_ok=True)
    write_list()
    print("%d sounds, %d files" % (len(SOUNDS), len(keep)))


if __name__ == "__main__":
    main()
