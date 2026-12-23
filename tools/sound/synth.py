"""Building blocks for BSX's made sounds: everything is synthesised with numpy, nothing is
recorded or sampled, so every sound is the project's own.

Signals are float arrays at RATE: mono (n,) or stereo (n, 2). Loops are made circular from the
start (noise built from a periodic spectrum, tones on whole cycles, hits wrapped round the end),
so they repeat with no seam to hide.
"""
import numpy as np
from scipy import signal

RATE = 44100
TAU = 2.0 * np.pi


def secs(s):
    return int(round(s * RATE))


def t_of(n):
    return np.arange(n) / RATE


def db(x):
    return 10.0 ** (x / 20.0)


# --- Noise ------------------------------------------------------------------------------

def noise(rng, n):
    return rng.standard_normal(n) * 0.33


def band(rng, n, low, high, order=2):
    """A burst of noise between `low` and `high` Hz (not a loop)."""
    pad = secs(0.05)
    x = noise(rng, n + pad)
    high = min(high, RATE * 0.48)
    if low <= 0:
        sos = signal.butter(order, high, "low", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, [low, high], "band", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)[pad:]


def loop_noise(rng, n, points):
    """Periodic noise whose spectrum follows `points`: [(Hz, dB), ...], straight lines between
    them on a log frequency scale. RMS 1."""
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    lf = np.log2(np.maximum(f, 1.0))
    px = np.log2([max(p[0], 1.0) for p in points])
    gain = db(np.interp(lf, px, [p[1] for p in points]))
    gain[0] = 0.0
    spec = gain * np.exp(1j * rng.uniform(0, TAU, len(f)))
    x = np.fft.irfft(spec, n)
    return x / np.sqrt(np.mean(x * x))


def loop_lfo(rng, n, rate, depth, wander=3):
    """A slow periodic swell round 1.0: a few sines on whole cycles near `rate` Hz."""
    t = np.arange(n) / n
    out = np.zeros(n)
    base = max(1, int(round(rate * n / RATE)))
    for _ in range(wander):
        k = max(1, base + int(rng.integers(-max(1, base // 3), max(1, base // 3) + 1)))
        out += np.sin(TAU * (k * t + rng.random()))
    return 1.0 + depth * out / wander


def snap(f, n):
    """`f` moved to the nearest frequency with whole cycles in `n` samples."""
    return max(1.0, round(f * n / RATE)) * RATE / n


def loop_tone(n, f, amp=1.0, phase=0.0, vib=0.0, vib_hz=0.5):
    f = snap(f, n)
    t = t_of(n)
    v = snap(vib_hz, n)
    return amp * np.sin(TAU * f * t + phase + vib * np.sin(TAU * v * t))


# --- Struck things ------------------------------------------------------------------------

def modes(n, freqs, decays, amps, rng=None, detune=0.0):
    """Ringing partials: `decays` are seconds to fall 60 dB."""
    t = t_of(n)
    out = np.zeros(n)
    for f, d, a in zip(freqs, decays, amps):
        if rng is not None:
            f *= 1.0 + rng.uniform(-detune, detune)
            a *= rng.uniform(0.75, 1.25)
        if f >= RATE * 0.46:
            continue
        ph = rng.uniform(0, TAU) if rng is not None else 0.0
        out += a * np.sin(TAU * f * t + ph) * np.exp(-6.91 * t / d)
    return out


def plate(rng, n, base, bright=1.0, ring=0.5, count=26):
    """A steel plate or beam struck: dense inharmonic partials over `base` Hz, the high ones
    dying first. `ring` is the lowest partial's 60 dB time (s)."""
    freqs, decays, amps = [], [], []
    ratio = rng.uniform(1.25, 1.7)
    grid = sorted((p * p + (q * ratio) ** 2) / (1 + ratio * ratio) for p in range(1, 7) for q in range(1, 7))
    for k in grid[:count]:
        f = base * k
        freqs.append(f)
        decays.append(ring / (1.0 + (f / 1400.0) ** 0.9))
        amps.append(bright ** (k ** 0.5) / (1.0 + 0.25 * k ** 0.7))
    x = modes(n, freqs, decays, amps, rng, 0.02)
    return x / max(1e-9, np.max(np.abs(x)))


def click(rng, n, contact=0.0008, cutoff=9000):
    """The instant of contact: a short burst, softer and duller with a longer `contact` (s)."""
    x = np.zeros(n)
    k = max(4, secs(contact * 6))
    k = min(k, n)
    x[:k] = noise(rng, k) * np.exp(-np.arange(k) / (contact * RATE)) * 3.0
    return lowpass(x, cutoff)


def thump(n, f0, f1, drop, decay, amp=1.0):
    """A body hit: a sine falling from f0 to f1 Hz over `drop` s, dying over `decay` s (60 dB)."""
    t = t_of(n)
    f = f1 + (f0 - f1) * np.exp(-t / drop)
    ph = TAU * np.cumsum(f) / RATE
    return amp * np.sin(ph) * np.exp(-6.91 * t / decay) * np.minimum(1.0, t * 1500)


# --- Shapes -------------------------------------------------------------------------------

def env(n, points):
    """Straight lines between (seconds, level) points."""
    return np.interp(t_of(n), [p[0] for p in points], [p[1] for p in points])


def ad(n, attack, decay):
    t = t_of(n)
    return np.minimum(1.0, t / max(attack, 1e-5)) * np.exp(-6.91 * np.maximum(t - attack, 0) / decay)


def fades(x, a=0.002, b=0.01):
    x = np.array(x, dtype=float)
    na, nb = max(1, secs(a)), max(1, secs(b))
    ra = np.minimum(1.0, np.arange(len(x)) / na)
    rb = np.minimum(1.0, (len(x) - 1 - np.arange(len(x))) / nb)
    e = ra * np.clip(rb, 0, 1)
    return x * (e[:, None] if x.ndim == 2 else e)


def sweep(n, f0, f1, curve=1.0, harmonics=(1.0,)):
    u = (np.arange(n) / n) ** curve
    f = f0 * (f1 / f0) ** u
    ph = TAU * np.cumsum(f) / RATE
    out = np.zeros(n)
    for h, a in enumerate(harmonics):
        out += a * np.sin(ph * (h + 1)) * (f * (h + 1) < RATE * 0.45)
    return out


def saw(phase, dt):
    """Band-limited (polyBLEP) sawtooth from a phase in cycles and its step per sample."""
    p = phase % 1.0
    x = 2.0 * p - 1.0
    dt = np.broadcast_to(np.maximum(dt, 1e-9), p.shape)
    lo = p < dt
    v = p[lo] / dt[lo]
    x[lo] -= v + v - v * v - 1.0
    hi = p > 1.0 - dt
    v = (p[hi] - 1.0) / dt[hi]
    x[hi] -= v * v + v + v + 1.0
    return x


# --- Filters and colour -------------------------------------------------------------------

def _sos(kind, f, order):
    return signal.butter(order, f, kind, fs=RATE, output="sos")


def lowpass(x, f, order=2):
    return signal.sosfilt(_sos("low", min(f, RATE * 0.48), order), x, axis=0)


def highpass(x, f, order=2):
    return signal.sosfilt(_sos("high", f, order), x, axis=0)


def bandpass(x, lo, hi, order=2):
    return signal.sosfilt(_sos("band", [lo, min(hi, RATE * 0.48)], order), x, axis=0)


def circular(fn, x):
    """Runs a filter over a loop three times round and keeps the last, so it stays seamless."""
    n = len(x)
    return fn(np.concatenate([x, x, x]))[2 * n:]


def peak(x, f, gain_db, q=2.0):
    a = db(gain_db / 2.0)
    w = TAU * f / RATE
    al = np.sin(w) / (2 * q)
    b = np.array([1 + al * a, -2 * np.cos(w), 1 - al * a])
    c = np.array([1 + al / a, -2 * np.cos(w), 1 - al / a])
    return signal.lfilter(b / c[0], c / c[0], x, axis=0)


def shelf(x, f, gain_db, high=True):
    """Tilts everything above (or, with high=False, below) `f` Hz by `gain_db`."""
    a = db(gain_db / 2.0)
    w = TAU * f / RATE
    c, q = np.cos(w), np.sin(w) / 2 * np.sqrt(2) * 2 * np.sqrt(a)
    k = 1 if high else -1
    b = np.array([a * ((a + 1) + k * (a - 1) * c + q), -2 * k * a * ((a - 1) + k * (a + 1) * c), a * ((a + 1) + k * (a - 1) * c - q)])
    d = np.array([(a + 1) - k * (a - 1) * c + q, 2 * k * ((a - 1) - k * (a + 1) * c), (a + 1) - k * (a - 1) * c - q])
    return signal.lfilter(b / d[0], d / d[0], x, axis=0)


def drive(x, amount):
    return np.tanh(x * amount) / np.tanh(amount)


def add(into, x, at, gain=1.0):
    """Mixes x into `into` from sample `at`, cutting what runs over the end."""
    k = min(len(x), len(into) - at)
    if k > 0:
        into[at:at + k] += x[:k] * gain


def wrap(into, x, at, gain=1.0):
    """Mixes x into the loop `into`, what runs over the end going round to the start."""
    n = len(into)
    i = 0
    at %= n
    while i < len(x):
        k = min(len(x) - i, n - at)
        into[at:at + k] += x[i:i + k] * gain
        i += k
        at = 0


# --- Space --------------------------------------------------------------------------------

def room_ir(rng, seconds, bright=5000, pre=0.0, early=8, stereo=True, low_cut=120):
    """A made room: a few early echoes, then a dense tail that darkens as it dies."""
    n = secs(seconds + pre)
    chans = []
    for _ in range(2 if stereo else 1):
        t = t_of(n)
        tail = np.zeros(n)
        for lo, hi, share in [(low_cut, 700, 1.0), (700, 2500, 0.75), (2500, bright, 0.45)]:
            if hi <= lo:
                continue
            tail += band(rng, n, lo, hi) * np.exp(-6.91 * t / (seconds * share))
        tail *= np.minimum(1.0, t / 0.02)
        for _e in range(early):
            at = secs(rng.uniform(0.004, 0.06))
            if at < n:
                tail[at] += rng.uniform(0.4, 1.0) * rng.choice([-1, 1]) * np.exp(-at / RATE / 0.05)
        out = np.zeros(n)
        k = secs(pre)
        out[k:] = tail[:n - k]
        chans.append(out / np.sqrt(np.sum(out * out)))
    return np.stack(chans, 1) if stereo else chans[0]


def reverb(x, ir, wet, circular_tail=False):
    """Dry plus `wet` of x through a room. A mono x with a stereo room comes out stereo."""
    n = len(x)
    if ir.ndim == 2 and x.ndim == 1:
        x = np.stack([x, x], 1)
    y = signal.fftconvolve(x, ir, axes=0)
    if circular_tail:
        out = x.copy()
        wrap(out, y, 0, wet)
        return out
    out = np.zeros(y.shape)
    out[:n] = x
    return out + y * wet


# --- Level --------------------------------------------------------------------------------

def to_peak(x, level_db=-3.0):
    return x * db(level_db) / max(1e-9, np.max(np.abs(x)))


def to_rms(x, level_db=-20.0, ceiling_db=-1.5):
    """Sets a loop's loudness; peaks over the ceiling are rounded off, not clipped."""
    x = x * db(level_db) / max(1e-9, np.sqrt(np.mean(x * x)))
    c = db(ceiling_db)
    over = np.abs(x) > c * 0.7
    if np.any(over):
        s = np.sign(x[over])
        a = np.abs(x[over])
        k = c * 0.7
        x[over] = s * (k + (c - k) * np.tanh((a - k) / (c - k)))
    return x


def trim(x, floor_db=-62.0):
    """Cuts the silence off a one-shot's end."""
    m = np.abs(x) if x.ndim == 1 else np.max(np.abs(x), axis=1)
    keep = np.nonzero(m > np.max(m) * db(floor_db))[0]
    return fades(x[:keep[-1] + 1] if len(keep) else x, 0.0005, 0.012)
