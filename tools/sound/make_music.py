#!/usr/bin/env python3
"""Writes and plays BSX Ltd's music: composed here as notes, performed by instruments built from
synth.py, mixed in a made hall. No samples, no loops from anywhere else: it is the project's own.

    python3 tools/sound/make_music.py            # every piece
    python3 tools/sound/make_music.py menu       # one

One tune runs through all of it (THEME): bare on the main menu, in pieces under a shift in the
yard, picked out on a piano in the design room, and whole, with everything playing, when a ship
is launched. A yard piece has two stems of the same length, "base" (always there) and "drive"
(pulse and metal, which the game brings up while there is work going on). Loops go round with
their reverb tails wrapped over the join.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from synth import *  # noqa: E402,F403
from make_sounds import encode  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "modules/ui/assets/music"
NAMES = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def hz(note, shift=0):
    return 440.0 * 2 ** ((NAMES[note[:-1]] + 12 * (int(note[-1]) + 1) + shift - 69) / 12.0)


# --- Instruments ----------------------------------------------------------------------------

def st(x, pan=0.5):
    return np.stack([x * np.cos(pan * np.pi / 2), x * np.sin(pan * np.pi / 2)], 1) * 1.2


def piano(r, f, length, vel):
    """A felt piano: stretched partials, two strings a hair apart, a soft hammer."""
    n = secs(length + 1.6)
    t = t_of(n)
    x = np.zeros(n)
    b = 0.0004 * (f / 220) ** 1.2
    for h in range(1, 13):
        g = f * h * np.sqrt(1 + b * h * h)
        if g > 9000:
            break
        a = vel ** (0.4 + 0.12 * h) / h ** 1.35
        d = 5.2 / (1 + 0.42 * h) * (220 / f) ** 0.35
        e = 0.7 * np.exp(-6.91 * t / (d * 0.55)) + 0.3 * np.exp(-6.91 * t / (d * 1.8))
        x += a * e * (np.sin(TAU * g * t + h) + 0.6 * np.sin(TAU * g * 1.0007 * t))
    x *= np.minimum(1, t / 0.004) * np.where(t < length, 1, np.exp(-(t - length) * 5))
    x += lowpass(noise(r, n), 900) * np.exp(-t * 60) * 0.25 * vel
    return st(x * 0.42, 0.5 + 0.22 * np.clip(np.log2(f / 330) / 2, -1, 1))


def ensemble(f, length, attack, release, voices=6, spread=0.008, vib=0.0):
    n = secs(length + release)
    t = t_of(n)
    out = np.zeros((n, 2))
    r = np.random.default_rng(int(f * 10))
    for i in range(voices):
        d = 1 + spread * (2 * i / (voices - 1) - 1)
        g = f * d * (1 + vib * np.sin(TAU * r.uniform(4.6, 5.6) * t + r.uniform(0, 6)))
        s = saw(np.cumsum(g) / RATE + r.random(), g / RATE)
        p = (i + 0.5) / voices
        out[:, 0] += s * (1 - p)
        out[:, 1] += s * p
    e = np.minimum(1, t / attack) ** 1.5 * np.where(t < length, 1, np.clip(1 - (t - length) / release, 0, 1) ** 2)
    return out * e[:, None] / voices


def pad(f, length, bright=900):
    return lowpass(ensemble(f, length, min(1.4, length * 0.4), 2.2), bright) * 0.75


def strings(f, length, bright=2600):
    return highpass(lowpass(ensemble(f, length, min(0.5, length * 0.35), 1.2, 6, 0.007, 0.0035), bright), 120) * 0.62


def choir(f, length):
    x = ensemble(f, length, min(1.8, length * 0.4), 2.4, 6, 0.01, 0.004)
    return (bandpass(x, 380, 820) * 1.5 + bandpass(x, 950, 1300) * 0.7 + bandpass(x, 2500, 3100) * 0.25)


def bass(f, length):
    n = secs(length + 0.35)
    t = t_of(n)
    e = np.minimum(1, t / 0.03) * np.where(t < length, 0.72 + 0.28 * np.exp(-t * 3), np.exp(-(t - length) * 14))
    x = np.sin(TAU * f * t) + 0.35 * np.sin(TAU * 2 * f * t) * np.exp(-t * 1.2) + 0.12 * np.sin(TAU * 3 * f * t) * np.exp(-t * 2.5)
    return st(np.tanh(x * 1.1) * e * 0.4)


def pluck(f, vel, pan, decay=0.9):
    n = secs(decay * 1.4)
    t = t_of(n)
    x = np.zeros(n)
    for h in range(1, 15):
        if f * h > 8000:
            break
        x += np.sin(TAU * f * h * t) / h * np.exp(-6.91 * t / decay * (0.6 + 0.4 * h / vel)) * vel
    return st(x * np.minimum(1, t / 0.003) * 0.3, pan)


def marimba(r, f, vel, pan):
    n = secs(1.0)
    x = modes(n, [f, f * 3.93, f * 9.2], [0.7, 0.16, 0.05], [1, 0.28 * vel, 0.12 * vel]) * np.minimum(1, t_of(n) * 700)
    return st((x + thump(n, 260, 140, 0.01, 0.03, 0.12)) * vel * 0.42, pan)


def bell(f, vel, pan):
    n = secs(4.5)
    x = modes(n, [f, f * 2.0, f * 2.76, f * 4.07, f * 5.4], [4.0, 2.8, 1.9, 1.1, 0.6], [1, .45, .3, .16, .08]) * np.minimum(1, t_of(n) * 500)
    return st(x * vel * 0.3, pan)


def kick(vel=1.0):
    n = secs(0.5)
    return st(thump(n, 112, 43, 0.03, 0.36, vel) * 0.85)


def tom(r, f, vel, pan=0.5):
    n = secs(1.5)
    x = thump(n, f * 1.7, f, 0.05, 1.1, vel) + band(r, n, 90, 900) * ad(n, 0.002, 0.12) * vel * 0.7
    return st(x * 0.8, pan)


def shaker(r, vel, pan):
    n = secs(0.11)
    return st(band(r, n, 4500, 12000) * ad(n, 0.018, 0.07) * vel * 0.5, pan)


def anvil(r, f, vel, pan):
    """The yard's own percussion: a hammer on a beam, in tune."""
    n = secs(1.6)
    x = modes(n, [f, f * 2.76, f * 5.4, f * 8.93], [1.3, .7, .35, .16], [1, .7, .45, .25]) + click(r, n, 0.0006, 9000) * 0.7
    return st(x * vel * 0.17, pan)


# --- The page ---------------------------------------------------------------------------------

class Stem:
    """One stem: instruments laid on a page `bars` long (a loop) or `seconds` long (played once)."""

    def __init__(self, bpm, bars=0, seconds=0.0, seed=1):
        self.beat = 60.0 / bpm
        self.loops = bars > 0
        self.n = secs(bars * 4 * self.beat) if bars else secs(seconds)
        self.dry = np.zeros((self.n, 2))
        self.send = np.zeros((self.n, 2))
        self.r = np.random.default_rng(seed)

    def put(self, x, beat, gain=1.0, wet=0.3, human=0.008):
        at = secs(beat * self.beat + (self.r.uniform(0, human) if human else 0))
        if self.loops:
            for c in (0, 1):
                wrap(self.dry[:, c], x[:, c], at, gain)
                wrap(self.send[:, c], x[:, c], at, gain * wet)
        elif at < self.n:
            add(self.dry, x, at, gain)
            add(self.send, x, at, gain * wet)

    def mix(self, hall_seconds=3.4, bright=5200):
        ir = room_ir(np.random.default_rng(7), hall_seconds, bright, 0.025, 8, True, 160)
        if self.loops:
            k = len(ir)
            size = self.n
            h = np.zeros((size, 2))
            h[:k] = ir[:size]
            wet = np.fft.irfft(np.fft.rfft(self.send, axis=0) * np.fft.rfft(h, axis=0), size, axis=0)
        else:
            wet = signal.fftconvolve(self.send, ir, axes=0)[:self.n]
        return self.dry + wet


def level(stems, rms_db=-20.0, ceiling=0.89):
    """Sets the stems' loudness together (their sum to `rms_db`), and rounds off the peaks."""
    total = sum(stems)
    g = db(rms_db) / np.sqrt(np.mean(total * total))
    top = np.max(np.abs(total)) * g
    out = [s * g for s in stems]
    if top > ceiling:
        out = [np.tanh(s / ceiling) * ceiling if np.max(np.abs(s)) > ceiling * 0.6 else s for s in out]
    return out


CHORDS = {
    "D": ["D3", "A3", "D4", "F#4"], "Bm": ["B2", "F#3", "B3", "D4"], "G": ["G2", "D3", "B3", "F#4"],
    "Em": ["E3", "B3", "D4", "G4"], "A": ["A2", "E3", "A3", "C#4"], "Asus": ["A2", "E3", "A3", "D4"],
    "D/F#": ["F#2", "D3", "A3", "D4"], "F#m": ["F#2", "C#3", "A3", "E4"], "Gm7": ["G2", "D3", "A#3", "F4"],
    "Em9": ["E3", "G3", "D4", "F#4"], "C": ["C3", "G3", "E4", "B4"], "Am": ["A2", "E3", "G3", "C4"],
    "Bm7": ["B2", "F#3", "A3", "D4"], "E": ["E2", "B2", "G#3", "B3"], "DM9": ["D3", "A3", "C#4", "E4"],
    "GM7": ["G2", "D3", "F#3", "B3"], "AM7": ["A2", "E3", "G#3", "C#4"], "C#m": ["C#3", "G#3", "B3", "E4"],
}
ROOT = {"D/F#": "F#", "DM9": "D", "GM7": "G", "AM7": "A", "Asus": "A", "Em9": "E", "Bm7": "B", "Gm7": "G", "Bm": "B", "Em": "E", "F#m": "F#", "Am": "A", "C#m": "C#"}

## The tune, eight bars: (beat, length in beats, note), over THEME_CHORDS.
THEME = [(0, 2, "D4"), (2, 2, "A4"), (4, 1.5, "B4"), (5.5, .5, "A4"), (6, 2, "F#4"), (8, 2, "G4"), (10, 1, "F#4"), (11, 1, "E4"),
         (12, 4, "E4"), (16, 2, "D4"), (18, 2, "A4"), (20, 1.5, "D5"), (21.5, .5, "C#5"), (22, 2, "A4"), (24, 2, "B4"), (26, 1, "A4"),
         (27, 1, "F#4"), (28, 4, "A4")]
THEME_END = THEME[:-4] + [(24, 2, "B4"), (26, 1, "A4"), (27, 1, "C#5"), (28, 4, "D5")]
THEME_CHORDS = ["Bm", "G", "Em9", "A", "Bm7", "D/F#", "G", "Asus"]


def root_hz(chord, octave):
    return hz(ROOT.get(chord, chord) + str(octave))


def low_root(chord):
    """The chord's root in the bass's good octave (41 to 78 Hz)."""
    f = root_hz(chord, 1)
    return f if f >= 41 else f * 2


def pads(s, chords, start, gain, bright=900, bar=4, voice=pad, wet=0.5):
    for i, c in enumerate(chords):
        for note in CHORDS[c]:
            s.put(voice(hz(note), bar * s.beat, bright) if voice is not choir else choir(hz(note), bar * s.beat), start + i * bar, gain * 0.72, wet, 0)


# --- The pieces -----------------------------------------------------------------------------------

def menu():
    """Orbital Yard: the station turning in the sun, before a day's work."""
    s = Stem(72, 32, seed=2)
    r = s.r
    prog = THEME_CHORDS
    for block in range(4):
        b0 = block * 32
        pads(s, prog, b0, [0.42, 0.42, 0.5, 0.42][block], [700, 850, 1300, 800][block])
        for i, c in enumerate(prog):
            s.put(bass(low_root(c), 3.7 * s.beat), b0 + i * 4, 0.5 if block else 0.34, 0.1, 0)
    for i in range(8):                                                   # bells, far off
        c = CHORDS[prog[i]]
        s.put(bell(hz(c[2 + i % 2]) * 2, 0.5, r.uniform(.2, .8)), i * 4 + 1.5, 0.55, 0.9)
        s.put(bell(hz(c[1]) * 4, 0.35, r.uniform(.2, .8)), 96 + i * 4 + 2.5, 0.5, 0.9)
    for at, length, note in THEME:
        s.put(piano(r, hz(note), length * s.beat, 0.55), 32 + at, 0.85, 0.45)
        s.put(piano(r, hz(note), length * s.beat, 0.7), 64 + at, 0.62, 0.45)
        s.put(strings(hz(note), length * s.beat), 64 + at, 0.5, 0.5, 0)
        s.put(strings(hz(note, 12), length * s.beat, 3400), 64 + at, 0.17, 0.6, 0)
    for i in range(8):
        c = CHORDS[prog[i]]
        for k, idx in enumerate([0, 2, 1, 3, 2, 3, 1, 2]):
            s.put(piano(r, hz(c[idx]), 0.5 * s.beat, 0.32), 32 + i * 4 + k * 0.5, 0.36, 0.4)
            s.put(pluck(hz(c[idx], 12), 0.6, [.25, .75][k % 2]), 64 + i * 4 + k * 0.5, 0.3, 0.5)
        s.put(tom(r, 62, 1.0), 64 + i * 4, 0.55, 0.4)
        s.put(tom(r, 82, 0.6, 0.6), 64 + i * 4 + 2.5, 0.4, 0.4)
        s.put(anvil(r, hz(c[2], 12), 0.8, 0.35), 64 + i * 4 + 2, 0.7, 0.7)
    for at, length, note in THEME[:4]:
        s.put(piano(r, hz(note), length * s.beat, 0.4), 112 + at, 0.7, 0.6)
    return {"": s.mix()}, -20


def yard_shift():
    """First Shift: steady hands. The tune comes in pieces between the arpeggios."""
    bars = 40
    a, d = Stem(84, bars, seed=3), Stem(84, bars, seed=4)
    prog = ["Bm7", "GM7", "DM9", "Asus"] * 5 + ["Em9", "GM7", "Bm7", "Asus"] * 3 + ["Bm7", "GM7", "DM9", "Asus"] * 2
    pads(a, prog, 0, 0.42, 800)
    for i, c in enumerate(prog):
        a.put(bass(low_root(c), 3.6 * a.beat), i * 4, 0.42, 0.08, 0)
        notes = CHORDS[c]
        if i % 8 >= 4 or 20 <= i < 32:
            for k in range(8):
                if a.r.random() < 0.86:
                    a.put(pluck(hz(notes[[0, 1, 2, 3, 2, 1, 3, 2][k]], 12), a.r.uniform(.45, .75), [.3, .7][k % 2]), i * 4 + k * 0.5, 0.36, 0.5)
        # The drive: a soft four, a shaker, the anvil answering, a walking bass.
        for b in range(4):
            d.put(kick(0.9 if b % 2 == 0 else 0.7), i * 4 + b, 0.55, 0.06, 0)
            d.put(shaker(d.r, 0.5, .62), i * 4 + b + 0.5, 0.32, 0.12)
            d.put(shaker(d.r, 0.25, .4), i * 4 + b + 0.75, 0.3, 0.12)
        for k in range(8):
            d.put(bass(low_root(c) * (2 if k in (3, 6) else 1), 0.36 * d.beat), i * 4 + k * 0.5, 0.36, 0.05, 0)
        if i % 2:
            d.put(anvil(d.r, hz(notes[2], 12), 0.9, .3), i * 4 + 1, 0.8, 0.6)
            d.put(anvil(d.r, hz(notes[3], 12), 0.6, .7), i * 4 + 3.5, 0.8, 0.6)
    for start, part in [(16, THEME[:5]), (48, THEME[:9]), (96, THEME[10:15]), (144, THEME[:4])]:
        first = part[0][0]
        for at, length, note in part:
            a.put(piano(a.r, hz(note), length * a.beat, 0.5), start + at - first, 0.78, 0.55)
    return {"base": a.mix(), "drive": d.mix(2.0)}, -21


def yard_beam():
    """Long Beam: a slow lift, the steel hanging still."""
    bars = 32
    a, d = Stem(70, bars, seed=5), Stem(70, bars, seed=6)
    prog = ["Em9", "C", "G", "D", "Em9", "C", "Am", "Bm7"] * 4
    pads(a, prog, 0, 0.44, 750)
    pads(a, prog[8:24], 32, 0.2, 0, voice=choir, wet=0.7)
    line = [(0, 3, "B4"), (3, 1, "A4"), (4, 4, "G4"), (8, 2, "D5"), (10, 2, "B4"), (12, 4, "A4"), (16, 3, "B4"), (19, 1, "D5"), (20, 4, "E5"),
            (24, 2, "C5"), (26, 2, "B4"), (28, 4, "F#4")]
    for i, c in enumerate(prog):
        a.put(bass(low_root(c), 3.8 * a.beat), i * 4, 0.42, 0.08, 0)
        if i % 2 == 0:
            a.put(bell(hz(CHORDS[c][3], 12), 0.45, a.r.uniform(.2, .8)), i * 4 + 2, 0.5, 0.9)
        notes = CHORDS[c]
        d.put(tom(d.r, 55, 1.0), i * 4, 0.6, 0.4, 0)
        d.put(tom(d.r, 55, 0.55), i * 4 + 1.5, 0.5, 0.4)
        d.put(tom(d.r, 74, 0.6, .65), i * 4 + 2.5, 0.5, 0.4)
        for k in range(16):
            if k % 4 != 0:
                d.put(shaker(d.r, [0, .25, .5, .25][k % 4], .4 + .2 * (k % 2)), i * 4 + k * 0.25, 0.26, 0.15)
        for k in range(8):
            d.put(pluck(hz(notes[0]) * (1 if k % 4 else 2), 0.5, .5, 0.4), i * 4 + k * 0.5, 0.3, 0.15)
        if i % 4 == 3:
            d.put(anvil(d.r, hz(notes[2], 12), 0.9, .3), i * 4 + 2, 0.8, 0.8)
    for start in (32, 96):
        for at, length, note in line:
            a.put(piano(a.r, hz(note), length * a.beat, 0.45), start + at, 0.75, 0.6)
    return {"base": a.mix(4.2), "drive": d.mix(2.4)}, -21


def yard_night():
    """Night Watch: the dock floods, the bots, and nobody else up."""
    bars = 28
    a, d = Stem(62, bars, seed=8), Stem(62, bars, seed=9)
    prog = ["F#m", "DM9", "AM7", "E", "F#m", "DM9", "Bm7"] * 4
    pads(a, prog, 0, 0.4, 650)
    pads(a, prog[7:21], 28, 0.24, 0, voice=choir, wet=0.8)
    for i, c in enumerate(prog):
        notes = CHORDS[c]
        a.put(bass(low_root(c), 3.8 * a.beat), i * 4, 0.42, 0.08, 0)
        for k in range(2):
            a.put(bell(hz(notes[int(a.r.integers(1, 4))], 12), a.r.uniform(.3, .55), a.r.uniform(.15, .85)), i * 4 + [1, 2.5][k], 0.5, 1.0)
        if i % 7 in (2, 3):
            for k, idx in enumerate([3, 2, 1]):
                a.put(piano(a.r, hz(notes[idx], 12), 1.2 * a.beat, 0.35), i * 4 + k * 1.0, 0.62, 0.7)
        for k in range(16):                                              # the drive: a low pulse, breathing
            d.put(bass(low_root(c) * 2, 0.16 * d.beat), i * 4 + k * 0.25, 0.2 + 0.14 * (k % 4 == 0) + 0.05 * np.sin(k / 16 * TAU), 0.1, 0)
        d.put(kick(0.8), i * 4, 0.5, 0.1, 0)
        d.put(kick(0.55), i * 4 + 2.5, 0.5, 0.1, 0)
        for k in range(4):
            d.put(shaker(d.r, 0.35, .6), i * 4 + k + 0.5, 0.26, 0.3)
        if i % 4 == 1:
            d.put(anvil(d.r, hz(notes[3], 12), 0.7, .7), i * 4 + 3, 0.7, 0.9)
    return {"base": a.mix(4.6, 4200), "drive": d.mix(2.4)}, -21


def design_board():
    """Drawing Board: the tune thought over on a piano, with a pencil tapping."""
    bars = 40
    s = Stem(88, bars, seed=10)
    r = s.r
    prog = (["DM9", "GM7", "Em9", "Asus"] * 2 + THEME_CHORDS) * 2 + ["DM9", "GM7", "Em9", "Asus"] * 2
    pads(s, prog, 0, 0.3, 750)
    for i, c in enumerate(prog):
        notes = CHORDS[c]
        s.put(bass(low_root(c), 3.4 * s.beat), i * 4, 0.34, 0.08, 0)
        for k, idx in enumerate([0, 1, 2, 3, 2, 1, 2, 3]):
            s.put(piano(r, hz(notes[idx]), 0.5 * s.beat, 0.36 + 0.1 * (k == 0)), i * 4 + k * 0.5, 0.42, 0.35)
        if 8 <= i < 16 or 24 <= i < 32:
            for k in range(4):
                s.put(marimba(r, hz(notes[1 + k % 3], 12), 0.5, .7), i * 4 + [0.75, 1.5, 2.75, 3.25][k], 0.45, 0.35)
        if i >= 16:
            for k in range(4):
                s.put(shaker(r, 0.3, .6), i * 4 + k + 0.5, 0.24, 0.2)
    for at, length, note in THEME:
        s.put(piano(r, hz(note, 12), length * s.beat, 0.5), 32 + at, 0.62, 0.5)
        s.put(piano(r, hz(note), length * s.beat, 0.55), 96 + at, 0.7, 0.5)
        s.put(strings(hz(note), length * s.beat, 1800), 96 + at, 0.2, 0.6, 0)
    return {"": s.mix(2.6)}, -22


def design_blueprint():
    """Blueprints: small patterns fitting together."""
    bars = 32
    s = Stem(78, bars, seed=11)
    r = s.r
    prog = ["AM7", "F#m", "DM9", "E", "AM7", "C#m", "DM9", "Bm7"] * 4
    pads(s, prog, 0, 0.34, 800)
    line = [(0, 1.5, "E5"), (1.5, .5, "C#5"), (2, 2, "B4"), (4, 3, "A4"), (7, 1, "C#5"), (8, 1.5, "E5"), (9.5, .5, "F#5"), (10, 2, "E5"),
            (12, 4, "B4"), (16, 1.5, "E5"), (17.5, .5, "C#5"), (18, 2, "B4"), (20, 3, "G#4"), (23, 1, "B4"), (24, 2, "A4"), (26, 2, "C#5"), (28, 4, "B4")]
    for i, c in enumerate(prog):
        notes = CHORDS[c]
        s.put(bass(low_root(c), 3.5 * s.beat), i * 4, 0.34, 0.08, 0)
        for k in range(12):                                              # threes over fours
            idx = [0, 2, 1, 3][k % 4]
            if i >= 4 and (k % 3 or i % 2):
                s.put(marimba(r, hz(notes[idx], 12), 0.42 + 0.2 * (k % 3 == 0), .3 + .4 * (k % 2)), i * 4 + k / 3.0, 0.4, 0.4)
        if i % 4 == 0:
            s.put(bell(hz(notes[2], 12), 0.5, .5), i * 4, 0.5, 0.9)
    for start in (32, 96):
        for at, length, note in line:
            s.put(piano(r, hz(note), length * s.beat, 0.45), start + at, 0.62, 0.5)
    return {"": s.mix(2.8)}, -22


def launch():
    """She Flies: launch day, cut to the send-off itself. The bottle breaks at 4 s, the engines
    light at 9 s, she moves at 12 s."""
    s = Stem(80, seconds=41.0, seed=12)
    r = s.r
    bt = 1 / s.beat
    s.put(pad(hz("D2"), 11.5, 500), 0, 0.8, 0.5, 0)
    s.put(pad(hz("A2"), 11.5, 600), 0, 0.55, 0.5, 0)
    for at, length, note in [(5, 1.4, "D4"), (6.4, 1.3, "A4"), (7.8, 1.2, "G4"), (9.0, 1.4, "A4"), (10.4, 1.5, "C#5")]:
        s.put(piano(r, hz(note), length, 0.6), at * bt, 0.8, 0.6)
        s.put(choir(hz(note), length), at * bt, 0.35, 0.7, 0)
    u = 9.0                                                                # the drums gather as the engines light
    gap = 0.42
    while u < 11.9:
        s.put(tom(r, 60, 0.35 + 0.6 * (u - 9) / 3, r.uniform(.4, .6)), u * bt, 0.6, 0.35)
        u += gap
        gap = max(0.12, gap * 0.9)
    s.put(strings(hz("A3"), 2.9, 3000), 9 * bt, 0.5, 0.5, 0)
    s.put(strings(hz("C#4"), 1.9, 3400), 10 * bt, 0.5, 0.5, 0)
    prog = ["D", "G", "Em9", "A", "Bm", "D/F#", "G", "A"]
    q = 21.0 / 32                                                          # the tune's beat (s): eight bars in 21 s
    for i, c in enumerate(prog):
        t0 = 12 + i * 4 * q
        for note in CHORDS[c]:
            s.put(strings(hz(note), 4 * q, 2600), t0 * bt, 0.4, 0.5, 0)
            s.put(pad(hz(note), 4 * q, 1300), t0 * bt, 0.4, 0.4, 0)
        s.put(bass(low_root(c), 3.8 * q), t0 * bt, 0.62, 0.1, 0)
        s.put(tom(r, 52, 1.1), t0 * bt, 0.8, 0.4, 0)
        s.put(tom(r, 70, 0.7, .62), (t0 + 1.5 * q) * bt, 0.6, 0.4)
        s.put(tom(r, 60, 0.9, .4), (t0 + 2.5 * q) * bt, 0.6, 0.4)
        s.put(anvil(r, hz(CHORDS[c][2], 12), 1.0, .3), (t0 + 1 * q) * bt, 0.9, 0.6)
        s.put(anvil(r, hz(CHORDS[c][3], 12), 0.8, .7), (t0 + 3 * q) * bt, 0.9, 0.6)
        for k in range(8):
            s.put(pluck(hz(CHORDS[c][[0, 2, 1, 3, 2, 3, 1, 2][k]], 12), 0.8, [.25, .75][k % 2]), (t0 + k * 0.5 * q) * bt, 0.34, 0.4)
    for at, length, note in THEME_END:
        t0 = 12 + at * q
        for shift, g in [(0, .62), (12, .4), (-12, .3)]:
            s.put(strings(hz(note, shift), length * q, 3600), t0 * bt, g, 0.5, 0)
        s.put(choir(hz(note, 0), length * q), t0 * bt, 0.4, 0.7, 0)
        s.put(piano(r, hz(note, 12), length * q, 0.8), t0 * bt, 0.45, 0.5)
    for note in ["D2", "D3", "A3", "D4", "F#4", "A4", "D5"]:               # and home
        s.put(strings(hz(note), 3.2, 3000), 33 * bt, 0.42, 0.7, 0)
        s.put(pad(hz(note), 4.0, 1300), 33 * bt, 0.35, 0.6, 0)
    s.put(tom(r, 50, 1.2), 33 * bt, 0.9, 0.5, 0)
    s.put(anvil(r, hz("D5"), 1.0, .5), 33 * bt, 1.0, 0.8)
    s.put(bell(hz("D6"), 0.7, .5), 33 * bt, 0.6, 1.0)
    return {"": fades(s.mix(3.8), 0.3, 3.0)}, -18


PIECES = {"menu": menu, "yard_shift": yard_shift, "yard_beam": yard_beam, "yard_night": yard_night,
          "design_board": design_board, "design_blueprint": design_blueprint, "launch": launch}


def make(name):
    stems, loud = PIECES[name]()
    keys = list(stems)
    if "drive" in stems:
        stems["drive"] = stems["drive"] * 1.7
    whole = (lambda fn, x: fn(x)) if name == "launch" else circular
    done = level([whole(master, stems[k]) for k in keys], loud)
    for k, x in zip(keys, done):
        encode(OUT / ((name + "_" + k if k else name) + ".ogg"), x, 4)
    print(name, "%.0f s" % (len(done[0]) / RATE), keys)


def master(x):
    """The last touch on every piece: no rumble, a lighter bottom, air on top."""
    return shelf(shelf(shelf(highpass(x, 28), 130, -2.5, False), 1400, 5.5), 5000, 4.0)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for piece in sys.argv[1:] or PIECES:
        make(piece)
