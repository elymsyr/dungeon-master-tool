"""Shared helpers: WAV I/O, seamless looping, levels."""
import numpy as np
import soundfile as sf
from scipy.signal import fftconvolve, resample_poly, butter, sosfilt

SR = 44100


def load(path):
    """Any audio file -> float stereo at 44.1 kHz."""
    x, sr = sf.read(str(path), always_2d=True, dtype='float64')
    if x.shape[1] == 1:
        x = np.repeat(x, 2, axis=1)
    if sr != SR:
        g = np.gcd(sr, SR)
        x = resample_poly(x, SR // g, sr // g, axis=0)
    return x


def save(path, x):
    path.parent.mkdir(parents=True, exist_ok=True)
    sf.write(str(path), np.clip(x, -0.999, 0.999), SR, subtype='PCM_16')


def normalize(x, peak_db=-3.0):
    return x * (10 ** (peak_db / 20) / max(np.abs(x).max(), 1e-9))


def rms_to(x, rms_db, peak_db=-1.0):
    """Set RMS level, soft-limiting peaks above the ceiling."""
    x = x * (10 ** (rms_db / 20) / max(np.sqrt(np.mean(x ** 2)), 1e-9))
    c = 10 ** (peak_db / 20)
    k = 0.7 * c
    over = np.abs(x) > k
    x[over] = np.sign(x[over]) * (k + (c - k) * np.tanh((np.abs(x[over]) - k) / (c - k)))
    return x


def crossfade_loop(x, length, fade):
    """Seamless loop of `length` samples from a longer recording.

    The first `fade` samples blend the material that follows the loop end
    into the loop start, so wrapping from the last sample to the first is
    continuous in the source recording.
    """
    assert len(x) >= length + fade, (len(x), length + fade)
    y = x[:length].copy()
    t = np.linspace(0, np.pi / 2, fade)[:, None]
    y[:fade] = x[:fade] * np.sin(t) + x[length:length + fade] * np.cos(t)
    return y


def loop_all(x, fade_s=1.0):
    """Loop as much of a recording as possible."""
    fade = min(int(fade_s * SR), len(x) // 4)
    return crossfade_loop(x, len(x) - fade, fade)


def wrap_add(buf, clip, start):
    """Mix `clip` into a loop buffer, wrapping around the end."""
    n = len(buf)
    idx = (start + np.arange(len(clip))) % n
    np.add.at(buf, idx, clip)


def fold_tail(x, length):
    """Overlap-add everything after `length` back onto the loop start."""
    y = np.zeros((length, x.shape[1]))
    for i in range(0, len(x), length):
        part = x[i:i + length]
        y[:len(part)] += part
    return y


def circular_reverb(x, seconds=1.8, wet=0.18, seed=7):
    """Reverb by circular convolution: the tail wraps, so the loop stays exact."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = rng.standard_normal((n, 2)) * np.exp(-6.9 * t / seconds)[:, None]
    ir[:int(0.012 * SR)] = 0
    ir = sosfilt(butter(2, [200, 6000], 'bandpass', fs=SR, output='sos'), ir, axis=0)
    ir /= np.sqrt((ir ** 2).sum(axis=0))
    out = x.copy()
    for c in range(2):
        tail = fftconvolve(x[:, c], ir[:, c])
        out[:, c] += wet * fold_tail(tail[:, None], len(x))[:, 0]
    return out
