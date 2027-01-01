"""Original soundpad music, written for this project.

Plucked strings, drums and the bamboo flute are synthesised here; the rest is
played from the MuseScore General soundfont, with humanised timing.

Every stem of a state has the same length and is exactly periodic: synth voices
are mixed into a circular buffer, soundfont tails are folded onto the start and
filters/reverb are circular.

Needs: fluidsynth, MuseScore_General_Full.sf3 (Debian/Ubuntu
       `musescore-general-soundfont`, MIT), pip install mido numpy scipy soundfile
Usage: python compose_music.py <soundpad_dir>
"""
import subprocess
import sys
import tempfile
from pathlib import Path

import mido
import numpy as np
from scipy.signal import butter, sosfilt, lfilter, fftconvolve

from common import SR, load, save, fold_tail, wrap_add

SOUNDFONT = '/usr/share/sounds/sf3/MuseScore_General_Full.sf3'
TPB = 480
NAMES = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}


def n(x):
    if not isinstance(x, str):
        return x
    return 12 * (int(x[-1]) + 1) + NAMES[x[0]] + x.count('#') - x[1:].count('b')


def hz(x):
    return 440 * 2 ** ((n(x) - 69) / 12)


def parse(start, text, vel=90):
    """'D4:1 F4:.5 -:.5' -> [(beat, length, note, vel)]"""
    t, out = start, []
    for tok in text.split():
        name, dur = tok.split(':')
        if name != '-':
            out.append((t, float(dur), name, vel))
        t += float(dur)
    return out


def flt(x, kind, freq, order=2):
    return sosfilt(butter(order, freq, kind, fs=SR, output='sos'), x, axis=0)


def circ(x, kind, freq, order=2):
    """Filter a loop without a seam."""
    return flt(np.concatenate([x, x]), kind, freq, order)[len(x):]


def env(length, attack, release):
    e = np.ones(length)
    a, r = max(1, int(attack * SR)), max(1, int(release * SR))
    e[:a] = np.linspace(0, 1, min(a, length))[:length]
    e[-r:] *= np.linspace(1, 0, min(r, length))[-length:] ** 2
    return e


# ── synth voices (mono) ──────────────────────────────────────────────────
def pluck(f, dur, vel, rng, bright=6000, decay=2.5, pos=0.18, body=(220, 900), soft=0.12):
    """Karplus-Strong string with pick position and a little body resonance."""
    period = SR / f
    N = int(period - 1)
    frac = period - 1 - N
    h = np.convolve([1 - frac, frac], [soft, 1 - 2 * soft, soft])
    g = 10 ** (-3 / (decay * f))  # -60 dB after `decay` seconds
    a = np.zeros(N + len(h))
    a[0] = 1
    a[N:] = -g * h
    length = int((dur + 0.25) * SR)
    exc = np.zeros(length)
    burst = flt(rng.uniform(-1, 1, N + 1), 'lowpass', min(bright * (0.5 + vel / 200), 15000), 1)
    k = max(1, int(pos * N))
    burst[k:] -= burst[:-k].copy()
    exc[:N + 1] = burst - burst.mean()
    y = lfilter([1], a, exc)
    y += 0.5 * flt(y, 'bandpass', body)
    y *= env(length, 0.001, 0.25)
    return y / max(np.abs(y).max(), 1e-9) * (vel / 127) ** 1.5


def drum(f, decay, vel, rng, noise=0.5, noise_hz=1800, drop=0.35, length=None):
    """Membrane: a few inharmonic modes whose pitch falls, plus the stick."""
    length = int((length or decay * 1.4) * SR)
    t = np.arange(length) / SR
    sweep = 1 + drop * np.exp(-t * 28)
    phase = 2 * np.pi * np.cumsum(f * sweep) / SR
    y = np.zeros(length)
    for ratio, amp, d in ((1, 1, 1), (1.59, .45, .55), (2.14, .25, .4), (2.65, .12, .3)):
        y += amp * np.sin(phase * ratio + rng.uniform(0, 6)) * np.exp(-6.9 * t / (decay * d))
    stick = flt(rng.standard_normal(length), 'lowpass', noise_hz * (0.6 + vel / 250)) * np.exp(-t * 90)
    y += noise * 2 * stick
    y = np.tanh(1.4 * y) * env(length, 0.0005, 0.03)
    return y * (vel / 127) ** 1.7


def tick(vel, rng, lo=1500, hi=5000, decay=0.04):
    length = int(decay * 3 * SR)
    t = np.arange(length) / SR
    return flt(rng.standard_normal(length), 'bandpass', (lo, hi)) * np.exp(-t / decay * 2) * (vel / 127) ** 1.5


def bamboo(f, dur, vel, rng, scoop=0.7):
    """Breathy end-blown flute: pitch scoop, late vibrato, wind noise."""
    length = int((dur + 0.15) * SR)
    t = np.arange(length) / SR
    vib = np.clip((t - 0.35) / 0.6, 0, 1) * 0.28 * np.sin(2 * np.pi * 4.8 * t)
    semis = vib - scoop * np.exp(-t / 0.07)
    phase = 2 * np.pi * np.cumsum(f * 2 ** (semis / 12)) / SR
    y = sum(a * np.sin(k * phase) for k, a in ((1, 1), (2, .28), (3, .16), (4, .05), (5, .03)))
    wind = flt(rng.standard_normal(length), 'bandpass', (f * 0.9, min(f * 3.2, 12000)))
    hiss = flt(rng.standard_normal(length), 'highpass', 2500)
    y = y * (1 + 0.08 * np.sin(2 * np.pi * 4.8 * t)) + wind * (0.35 + 1.2 * np.exp(-t / 0.05)) + 0.05 * hiss
    y *= env(length, 0.07, 0.18) * (0.75 + 0.25 * np.sin(np.pi * np.clip(t / dur, 0, 1)))
    return y * (vel / 127) ** 1.4 * 0.6


# ── parts ────────────────────────────────────────────────────────────────
class Synth:
    """Notes rendered by one of the voices above."""

    def __init__(self, voice, level=1.0, pan=0.0, send=0.2, jitter=0.008):
        self.voice, self.level, self.pan, self.send, self.jitter = voice, level, pan, send, jitter
        self.notes = []

    def add(self, beat, length, note, vel=90):
        self.notes.append((beat, length, note, vel))

    def render(self, bpm, size, rng):
        spb = 60 / bpm
        buf = np.zeros((size, 2))
        a = np.cos((self.pan + 1) * np.pi / 4), np.sin((self.pan + 1) * np.pi / 4)
        for beat, length, note, vel in self.notes:
            v = int(np.clip(vel + rng.integers(-6, 7), 1, 127))
            y = self.voice(note, length * spb, v, rng)
            start = int(round((beat * spb + rng.uniform(-self.jitter, self.jitter)) * SR))
            if beat == 0:  # the downbeat must not straddle the loop point
                start = int(0.006 * SR)
            wrap_add(buf, np.stack([y * a[0], y * a[1]], axis=1), start)
        return buf * self.level


class Font:
    """Notes played from the soundfont."""

    def __init__(self, program, level=1.0, pan=0.0, send=0.3, swell=False, drums=False, jitter=0.01):
        self.program, self.level, self.pan, self.send = program, level, pan, send
        self.swell, self.drums, self.jitter = swell, drums, jitter
        self.notes = []

    def add(self, beat, length, note, vel=90):
        self.notes.append((beat, length, n(note), vel))

    def render(self, bpm, size, rng):
        ch = 9 if self.drums else 0
        mid = mido.MidiFile(ticks_per_beat=TPB)
        tempo, track = mido.MidiTrack(), mido.MidiTrack()
        tempo.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(bpm)))
        mid.tracks += [tempo, track]
        if not self.drums:
            track.append(mido.Message('program_change', channel=ch, program=self.program))
        for cc, val in ((7, 100), (10, int(64 + 63 * self.pan)), (91, 0), (93, 0)):
            track.append(mido.Message('control_change', channel=ch, control=cc, value=val))
        ev = []
        per_sec = bpm / 60
        for beat, length, note, vel in self.notes:
            a = round((beat + rng.uniform(0, self.jitter) * per_sec) * TPB)
            b = a + max(1, round(length * TPB))
            v = int(np.clip(vel + rng.integers(-5, 6), 1, 127))
            ev.append((a, 2, mido.Message('note_on', channel=ch, note=note, velocity=v)))
            ev.append((b, 0, mido.Message('note_off', channel=ch, note=note)))
            if self.swell:
                for k in range(9):
                    level = int(76 + 51 * np.sin(np.pi * (0.15 + 0.75 * k / 8)))
                    ev.append((a + (b - a - 1) * k // 8, 1,
                               mido.Message('control_change', channel=ch, control=11, value=level)))
        last = 0
        for tick_, _, msg in sorted(ev, key=lambda e: (e[0], e[1])):
            track.append(msg.copy(time=tick_ - last))
            last = tick_
        beats = round(size / SR * per_sec)
        tempo.append(mido.MetaMessage('end_of_track', time=(beats + 12) * TPB))
        with tempfile.TemporaryDirectory() as tmp:
            midi, wav = Path(tmp, 'a.mid'), Path(tmp, 'a.wav')
            mid.save(midi)
            subprocess.run(['fluidsynth', '-ni', '-r', str(SR), '-g', '0.5', '-R', '0', '-C', '0',
                            '-F', str(wav), SOUNDFONT, str(midi)], check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            audio = load(wav)
        return fold_tail(audio, size) * self.level


# ── mixing ───────────────────────────────────────────────────────────────
def hall(x, seconds, seed=11):
    """Circular convolution with a hall: early taps, then highs die first."""
    rng = np.random.default_rng(seed)
    length = int(seconds * SR)
    t = np.arange(length) / SR
    noise = rng.standard_normal((length, 2))
    ir = (flt(noise, 'lowpass', 1200) * np.exp(-6.9 * t / seconds)[:, None]
          + flt(noise, 'bandpass', (1200, 7000)) * 0.8 * np.exp(-6.9 * t / (seconds * 0.45))[:, None])
    ir *= np.clip((t - 0.018) / 0.03, 0, 1)[:, None]
    for c in range(2):
        for _ in range(9):
            ir[int(rng.uniform(0.007, 0.06) * SR), c] += rng.choice([-1, 1]) * rng.uniform(1.5, 4)
    ir = flt(ir, 'highpass', 180)
    ir /= np.sqrt((ir ** 2).sum(axis=0))
    out = np.zeros_like(x)
    for c in range(2):
        out[:, c] = fold_tail(fftconvolve(x[:, c], ir[:, c])[:, None], len(x))[:, 0]
    return out


def state(stems, bpm, beats, room, target_db=-18.0):
    """stems: {name: [(part, rms_db)]}. Each part is set to its own level."""
    size = round(beats * 60 / bpm * SR)
    rng = np.random.default_rng(5)
    out = {}
    for name, parts in stems.items():
        dry, send = np.zeros((size, 2)), np.zeros((size, 2))
        for part, level_db in parts:
            y = part.render(bpm, size, rng)
            active = np.abs(y).max(axis=1) > np.abs(y).max() * 0.02
            y *= 10 ** (level_db / 20) / max(np.sqrt(np.mean(y[active] ** 2)), 1e-9)
            dry += y
            send += y * part.send
        mix = dry + hall(send, room)
        mix = circ(mix, 'highpass', 32)
        mix += 0.25 * circ(mix, 'highpass', 6000, 1)  # air
        out[name] = mix
    total = sum(out.values())
    gain = 10 ** (target_db / 20) / np.sqrt(np.mean(total ** 2))
    knee, ceil = 0.6, 0.89

    def limit(v):
        over = np.abs(v) > knee
        v = v.copy()
        v[over] = np.sign(v[over]) * (knee + (ceil - knee) * np.tanh((np.abs(v[over]) - knee) / (ceil - knee)))
        return v

    # One gain curve for all layers, so the full mix never clips.
    total *= gain
    g = np.where(np.abs(total) > 1e-9, limit(total) / np.where(np.abs(total) > 1e-9, total, 1), 1.0)
    return {k: v * gain * g for k, v in out.items()}


# ── Samurai: 170 BPM, D "in" scale, 32 bars (A A' B A") ──────────────────
def samurai():
    koto_v = lambda p, d, v, r: pluck(hz(p), max(d, 1.2), v, r, bright=5200, decay=2.4, pos=0.14)
    sham_v = lambda p, d, v, r: pluck(hz(p), d, v, r, bright=11000, decay=0.7, pos=0.07, body=(700, 2600), soft=0.06)
    odaiko = Synth(lambda p, d, v, r: drum(52, 1.5, v, r, noise=0.35, noise_hz=900), send=0.35)
    chudaiko = Synth(lambda p, d, v, r: drum(96, 0.55, v, r, noise=0.6, noise_hz=2200), pan=-0.35, send=0.3)
    chudaiko2 = Synth(lambda p, d, v, r: drum(122, 0.42, v, r, noise=0.6, noise_hz=2600), pan=0.38, send=0.3)
    shime = Synth(lambda p, d, v, r: drum(310, 0.12, v, r, noise=1.0, noise_hz=5000, drop=0.08), pan=0.15, send=0.18)
    rim = Synth(lambda p, d, v, r: tick(v, r, 900, 3200, 0.025), pan=-0.2, send=0.2)
    koto = Synth(koto_v, pan=-0.4, send=0.3)
    shamisen = Synth(sham_v, pan=0.45, send=0.2, jitter=0.005)
    shaku = Synth(lambda p, d, v, r: bamboo(hz(p), d, v, r), pan=0.1, send=0.55, jitter=0.012)
    bass = Font(43, send=0.15)
    low = Font(48, send=0.4, swell=True)
    horns = Font(61, pan=-0.15, send=0.45, swell=True)
    choir = Font(52, pan=0.2, send=0.6, swell=True)

    roots = ['D', 'D', 'Bb', 'A', 'D', 'D', 'Eb', 'D'] * 2 + ['G', 'G', 'Eb', 'Eb', 'Bb', 'Bb', 'A', 'A'] + \
        ['D', 'D', 'Bb', 'A', 'D', 'Eb', 'A', 'D']
    riffs = {
        'D': ['D4', 'A4', 'D5', 'Eb5', 'D5', 'A4', 'Bb4', 'A4'],
        'Bb': ['Bb3', 'D4', 'A4', 'Bb4', 'A4', 'D4', 'Eb4', 'D4'],
        'A': ['A3', 'D4', 'Eb4', 'A4', 'Bb4', 'A4', 'Eb4', 'D4'],
        'Eb': ['Eb4', 'Bb4', 'D5', 'Eb5', 'G5', 'Eb5', 'D5', 'Bb4'],
        'G': ['G3', 'D4', 'G4', 'A4', 'Bb4', 'A4', 'G4', 'D4'],
    }
    fifth = {'D': 'A', 'Bb': 'F', 'A': 'Eb', 'Eb': 'Bb', 'G': 'D'}
    for bar, root in enumerate(roots):
        t, part = bar * 4, bar // 8
        octave = 1 if root in ('Bb', 'A') else 2
        # base layer: drums breathe in two-bar phrases
        odaiko.add(t, 1, 0, 124)
        if bar % 2:
            odaiko.add(t + 2.5, 1, 0, 96)
        pattern = ((1.5, 78), (2, 104), (3, 86), (3.5, 100)) if bar % 2 == 0 else \
            ((.75, 60), (1, 92), (1.5, 70), (2, 100), (3, 104), (3.25, 70), (3.5, 96), (3.75, 112))
        for k, (off, vel) in enumerate(pattern):
            (chudaiko if k % 2 == 0 else chudaiko2).add(t + off, .3, 0, vel)
        if bar % 8 == 7:
            for k in range(8):
                (chudaiko if k % 2 else chudaiko2).add(t + 2 + k * .25, .2, 0, 62 + k * 8)
        for k, vel in ((0, 88), (1.5, 62), (2, 74), (3.5, 58)):
            bass.add(t + k, .45, f'{root}{octave}', vel)
        riff = riffs[root]
        for k, note in enumerate(riff):
            if part == 2 and k % 2:
                continue
            koto.add(t + k * .5, 1.0, note, 100 if k in (0, 3) else 72)
        # second layer
        for k in range(16):
            accent = k in (0, 3, 6, 10, 12)
            shime.add(t + k * .25, .1, 0, 100 if accent else 48)
        rim.add(t + 1, .1, 0, 88)
        rim.add(t + 3, .1, 0, 96)
        if part in (1, 3):
            top = {'D': 'D4', 'Bb': 'Bb3', 'A': 'A3', 'Eb': 'Eb4', 'G': 'G3'}[root]
            for k in (0, .75, 1.5, 2, 2.75, 3.5):
                shamisen.add(t + k, .2, top, 104 if k in (0, 2) else 80)
                if k in (0, 2):
                    shamisen.add(t + k + .25, .2, n(top) + 12, 66)
        low.add(t, 3.9, f'{root}{octave + 1}', 72)
        low.add(t, 3.9, f'{fifth[root]}{octave + 1}', 58)
        if part >= 1 and bar % 2 == 0:
            horns.add(t, 1.4, f'{root}3', 100 if part == 3 else 84)
            horns.add(t, 1.4, f'{fifth[root]}3', 84 if part == 3 else 70)
        if part >= 2:
            choir.add(t, 3.9, f'{root}3', 66 if part == 2 else 82)
            choir.add(t, 3.9, f'{fifth[root]}3', 56 if part == 2 else 72)
    melody_a = 'D5:3 Eb5:.5 D5:.5 A4:4 -:1 Bb4:1 D5:2 Eb5:3 D5:1 A4:4 -:4 D5:1.5 Eb5:.5 G5:2 A5:4 -:0'
    melody_a2 = 'A5:3 Bb5:.5 A5:.5 G5:2 Eb5:2 D5:3 Eb5:1 D5:2 Bb4:2 A4:6 -:2 D4:2 Eb4:1 G4:1 A4:3 -:1'
    melody_b = 'G4:3 A4:1 Bb4:4 Bb4:2 D5:2 Eb5:4 D5:3 Eb5:1 F5:4 Eb5:2 D5:2 A4:4'
    melody_a3 = 'D5:1 Eb5:1 G5:2 A5:4 Bb5:3 A5:1 A5:2 G5:2 Eb5:3 D5:1 Eb5:2 G5:2 Eb5:2 D5:6'
    for start, text, vel in ((0, melody_a, 92), (32, melody_a2, 100), (64, melody_b, 88), (96, melody_a3, 110)):
        for beat, length, note, v in parse(start, text, vel):
            if beat < start + 32:
                shaku.add(beat, min(length, start + 32 - beat), note, v)
    return 170, 128, {
        '0': [(odaiko, -12), (chudaiko, -17), (chudaiko2, -18), (bass, -23), (koto, -21)],
        '1': [(shaku, -16.5), (shamisen, -22), (shime, -27), (rim, -30), (low, -27), (horns, -25), (choir, -28)],
    }, 2.2


# ── Meditation, normal: 75 BPM, D dorian, 16 bars ────────────────────────
def meditation():
    lute_v = lambda p, d, v, r: pluck(hz(p), max(d, 1.6), v, r, bright=2600, decay=3.2, pos=0.22, body=(110, 520), soft=0.16)
    harp_v = lambda p, d, v, r: pluck(hz(p), 2.4, v, r, bright=3400, decay=3.6, pos=0.4, body=(300, 1200), soft=0.2)
    lute = Synth(lute_v, pan=-0.25, send=0.35, jitter=0.012)
    harp = Synth(harp_v, pan=0.4, send=0.55)
    frame = Synth(lambda p, d, v, r: drum(74, 0.7, v, r, noise=0.25, noise_hz=1100, drop=0.15), pan=0.1, send=0.45)
    drone = Font(42, send=0.4, swell=True)
    drone2 = Font(43, send=0.4, swell=True)
    flute = Font(73, pan=0.15, send=0.65, swell=True, jitter=0.02)
    viola = Font(41, pan=-0.35, send=0.6, swell=True)
    choir = Font(52, send=0.75, swell=True)
    strings = Font(49, pan=0.25, send=0.55, swell=True)

    chords = [('D', 'F', 'A'), ('D', 'F', 'A'), ('C', 'E', 'G'), ('D', 'F', 'A'),
              ('F', 'A', 'C'), ('C', 'E', 'G'), ('G', 'B', 'D'), ('D', 'F', 'A'),
              ('A', 'C', 'E'), ('G', 'B', 'D'), ('F', 'A', 'C'), ('C', 'E', 'G'),
              ('D', 'F', 'A'), ('G', 'B', 'D'), ('C', 'E', 'G'), ('D', 'F', 'A')]

    def up(note, octave):
        return f'{note}{octave}'

    for bar, (r, third, fifth) in enumerate(chords):
        t = bar * 4
        if bar % 2 == 0:
            drone.add(t, 7.9, 'D2', 60)
            drone2.add(t, 7.9, 'A2', 46)
        low = n(up(r, 2 if r in 'FGAB' else 3))
        tones = [low]
        for name, above in ((fifth, 0), (r, 0), (third, 0), (fifth, 0)):
            x = n(f'{name}2')
            while x <= tones[-1]:
                x += 12
            tones.append(x)
        order = [0, 1, 2, 3, 4, 3, 2, 1] if bar % 2 == 0 else [0, 2, 1, 3, 2, 4, 3, 2]
        for k, i in enumerate(order):
            lute.add(t + k * .5, 2.0, tones[i], 92 if k == 0 else 64 + (k == 4) * 14)
        for k, note in enumerate([up(r, 4), up(third, 5 if third in 'CDE' else 4), up(fifth, 5 if fifth in 'CDE' else 4)]):
            if bar % 2 == 1:
                harp.add(t + 2 + k * .33, 2, note, 74 - k * 6)
        for name in (r, third, fifth):
            choir.add(t, 3.95, up(name, 4 if name in 'CDEF' else 3), 54)
        strings.add(t, 3.95, up(r, 3), 56)
        strings.add(t, 3.95, up(fifth, 3), 50)
        frame.add(t, .3, 0, 84)
        frame.add(t + 2.5, .3, 0, 52)
        if bar % 4 == 3:
            frame.add(t + 3.5, .3, 0, 44)
    tune = ('A4:3 G4:.5 A4:.5 D5:4 E5:2 C5:1 B4:1 A4:4 '
            'C5:3 D5:.5 E5:.5 G4:2 C5:2 B4:1.5 C5:.5 D5:2 A4:4 '
            'E5:3 D5:1 D5:1.5 C5:.5 B4:2 C5:2 A4:1 C5:1 G4:4 '
            'A4:2 D5:2 B4:1.5 C5:.5 D5:2 E5:2 C5:1 B4:1 D5:4')
    for beat, length, note, v in parse(0, tune, 78):
        flute.add(beat, length * 0.98, note, v)
    answer = '-:16 F4:4 E4:4 D4:4 F4:4 -:0 C4:4 D4:4 C4:4 E4:4 F4:4 G4:4 G4:4 F4:4'
    for beat, length, note, v in parse(0, answer, 62):
        if beat < 64:
            viola.add(beat, length * 0.98, note, v)
    return 75, 64, {
        '0': [(lute, -19), (drone, -27), (drone2, -30)],
        '1': [(flute, -19), (harp, -25)],
        '2': [(choir, -27), (strings, -27), (viola, -26), (frame, -24)],
    }, 3.4


# ── Meditation, combat: 140 BPM, C phrygian/minor, 32 bars ───────────────
def dark_boss():
    taiko = Synth(lambda p, d, v, r: drum(68, 0.8, v, r, noise=0.6, noise_hz=1500), pan=-0.2, send=0.35)
    big = Synth(lambda p, d, v, r: drum(44, 1.8, v, r, noise=0.3, noise_hz=700), send=0.45)
    tom = Synth(lambda p, d, v, r: drum(118, 0.35, v, r, noise=0.8, noise_hz=3000), pan=0.4, send=0.25)
    cellos = Font(48, pan=0.2, send=0.25, jitter=0.006)
    basses = Font(43, send=0.2, jitter=0.006)
    timp = Font(47, send=0.4)
    brass = Font(57, pan=-0.3, send=0.35)
    tuba = Font(58, send=0.3)
    horn = Font(60, pan=0.3, send=0.55, swell=True)
    choir = Font(52, send=0.65, swell=True)
    high = Font(44, pan=-0.35, send=0.4)
    bell = Font(14, pan=0.3, send=0.7)
    cym = Font(0, send=0.5, drums=True)

    roots = ['C', 'C', 'Ab', 'G', 'C', 'C', 'Db', 'G'] * 2 + ['F', 'F', 'Db', 'Db', 'Ab', 'Ab', 'G', 'G'] + \
        ['C', 'C', 'Ab', 'G', 'C', 'Db', 'Ab', 'G']
    fifth = {'C': 'G', 'Ab': 'Eb', 'G': 'D', 'Db': 'Ab', 'F': 'C'}
    third = {'C': 'Eb', 'Ab': 'C', 'G': 'B', 'Db': 'F', 'F': 'Ab'}
    for bar, r in enumerate(roots):
        t, part = bar * 4, bar // 8
        base = n(f'{r}2') if r not in ('Ab', 'G') else n(f'{r}1')
        for k, step in enumerate([0, 0, 12, 0, 1 if r == 'C' else 0, 0, 7, 0]):
            cellos.add(t + k * .5, .26, base + 12 + step, 112 if k in (0, 3, 6) else 76)
            if k in (0, 3, 6):
                basses.add(t + k * .5, .3, base, 104)
        timp.add(t, .5, base if base >= 36 else base + 12, 108)
        big.add(t, 1, 0, 122)
        if bar % 2:
            timp.add(t + 3, .25, base + 12, 70)
            timp.add(t + 3.5, .25, base + 12, 90)
        for off, vel in ((0, 108), (.75, 70), (1.5, 96), (2, 110), (2.75, 74), (3.5, 98)):
            taiko.add(t + off, .3, 0, vel)
        for off, vel in ((1, 92), (3, 100)):
            tom.add(t + off, .2, 0, vel)
        if bar % 8 == 7:
            for k in range(8):
                tom.add(t + 2 + k * .25, .2, 0, 60 + k * 9)
        for off, length in ((0, .45), (1.5, .45), (3, .8)):
            brass.add(t + off, length, n(f'{r}3'), 104)
            brass.add(t + off, length, n(f'{r}3') + 7, 90)
        tuba.add(t, 1.4, base if base >= 31 else base + 12, 96)
        for name in (r, third[r], fifth[r]):
            choir.add(t, 3.9, f'{name}{3 if name in ("G", "Ab", "B") else 4}', 70 + part * 8)
        arp = [n(f'{r}4'), n(f'{third[r]}4'), n(f'{fifth[r]}4')]
        arp = sorted(x if x >= arp[0] else x + 12 for x in arp)
        for k in range(16):
            if part >= 1:
                high.add(t + k * .25, .18, arp[[0, 1, 2, 1][k % 4]] + 12, 92 if k % 4 == 0 else 62)
        if bar % 4 == 0:
            cym.add(t, 2, 49, 92)
            bell.add(t, 4, 'C4' if r != 'F' else 'F4', 96)
    phrases = [
        'C4:3 Eb4:1 G4:4 Ab4:3 G4:1 D4:4 C4:2 Eb4:2 G4:4 Db5:4 B4:4',
        'C5:6 Db5:2 C5:4 B4:4 C5:3 Bb4:1 Ab4:4 Ab4:4 G4:4',
        'F4:8 Ab4:8 C5:8 D5:8',
        'G4:2 C5:4 Eb5:2 C5:4 B4:4 C5:2 Db5:6 C5:4 B4:4',
    ]
    for i, text in enumerate(phrases):
        for beat, length, note, v in parse(i * 32, text, 92 + i * 6):
            horn.add(beat, length * 0.97, note, v)
    return 140, 128, {
        '0': [(cellos, -20), (basses, -22), (timp, -20), (big, -16)],
        '1': [(taiko, -17), (tom, -23), (brass, -22), (tuba, -25), (choir, -23)],
        '2': [(horn, -16), (high, -27), (cym, -29), (bell, -26)],
    }, 2.4


# ── Salute: 120 BPM, Bb major, 24 bars (fanfare, march, trio, fanfare) ───
def salute():
    bass_drum = Synth(lambda p, d, v, r: drum(58, 0.6, v, r, noise=0.25, noise_hz=800, drop=0.15), send=0.35)
    snare = Font(0, send=0.3, drums=True, jitter=0.004)
    cym = Font(0, pan=0.2, send=0.5, drums=True)
    tuba = Font(58, pan=0.15, send=0.3)
    timp = Font(47, send=0.4)
    horns = Font(60, pan=-0.35, send=0.5)
    trumpet = Font(56, pan=0.25, send=0.45, jitter=0.008)
    bones = Font(57, pan=-0.15, send=0.4)
    piccolo = Font(72, pan=0.4, send=0.5)
    glock = Font(9, pan=-0.4, send=0.5)
    strings = Font(48, send=0.5, swell=True)

    chords = [('Bb', 'D', 'F'), ('Eb', 'G', 'Bb'), ('Bb', 'D', 'F'), ('F', 'A', 'C'),
              ('Bb', 'D', 'F'), ('G', 'Bb', 'D'), ('C', 'Eb', 'G'), ('F', 'A', 'C'),
              ('Bb', 'D', 'F'), ('Eb', 'G', 'Bb'), ('Bb', 'D', 'F'), ('F', 'A', 'C'),
              ('Bb', 'D', 'F'), ('Eb', 'G', 'Bb'), ('F', 'A', 'C'), ('Bb', 'D', 'F'),
              ('Eb', 'G', 'Bb'), ('Eb', 'G', 'Bb'), ('C', 'Eb', 'G'), ('G', 'Bb', 'D'),
              ('Eb', 'G', 'Bb'), ('Bb', 'D', 'F'), ('C', 'Eb', 'G'), ('F', 'A', 'C')]

    def at(name, low):
        x = n(f'{name}{low // 12 - 1}')
        return x if x >= low else x + 12

    for bar, (r, third, fifth) in enumerate(chords):
        t, trio = bar * 4, 16 <= bar < 24
        tuba.add(t, .7, at(r, n('F1')), 100)
        tuba.add(t + 2, .7, at(fifth, n('F1')), 90)
        bass_drum.add(t, .2, 0, 112)
        bass_drum.add(t + 2, .2, 0, 94)
        for off, vel in ((0, 100), (.75, 58), (1, 82), (1.5, 64), (2, 96), (3, 86), (3.25, 52), (3.5, 68), (3.75, 60)):
            snare.add(t + off, .1, 38, vel - (26 if trio else 0))
        if bar % 8 == 7:
            for k in range(8):
                snare.add(t + 2 + k * .25, .1, 38, 52 + k * 9)
        for off in (1, 3):
            horns.add(t + off, .5, at(third, n('F3')), 82)
            horns.add(t + off, .5, at(fifth, n('F3')), 74)
        bones.add(t, 1.8, at(r, n('Bb2')), 78)
        bones.add(t + 2, 1.8, at(third, n('Bb2')), 72)
        for name in (r, third, fifth):
            strings.add(t, 3.9, at(name, n('Bb3')), 76 if trio else 60)
        if bar % 8 == 0:
            cym.add(t, 2, 49, 96)
            timp.add(t, 1, at(r, n('F2')), 112)
        if bar % 4 == 3:
            for k in range(4):
                timp.add(t + 3 + k * .25, .25, at('F', n('F2')), 62 + k * 14)
        for k, name in enumerate([r, third, fifth, third]):
            glock.add(t + k, .5, at(name, n('Bb5')), 66)
        if not trio:
            for k, name in enumerate([r, third, fifth, third] * 2):
                piccolo.add(t + k * .5, .3, at(name, n('Bb4')) + 12, 64 if k % 2 else 76)
    fanfare = ('Bb4:1 Bb4:.75 Bb4:.25 D5:1 F5:1 G5:2 Eb5:2 F5:1.5 D5:.5 Bb4:1 D5:1 C5:3 F4:1 '
               'Bb4:1 D5:.75 D5:.25 F5:1 Bb5:1 G5:2 D5:2 Eb5:1.5 G5:.5 Eb5:1 C5:1 F5:3 -:1')
    march = ('D5:1.5 C5:.5 Bb4:1 F4:1 G4:1.5 A4:.5 Bb4:2 D5:1 F5:1 D5:1 Bb4:1 C5:3 -:1 '
             'D5:1.5 Eb5:.5 F5:1 D5:1 G5:1.5 F5:.5 Eb5:2 C5:1 D5:1 Eb5:1 C5:1 Bb4:3 -:1')
    trio = ('G4:3 Bb4:1 Eb5:4 Eb5:2 D5:1 C5:1 D5:4 '
            'G5:3 F5:1 F5:2 D5:2 Eb5:2 G5:2 F5:2 -:.5 F4:.5 F4:.5 F4:.5')
    for start, text, vel in ((0, fanfare, 102), (32, march, 94), (64, trio, 90)):
        for beat, length, note, v in parse(start, text, vel):
            trumpet.add(beat, length * (0.97 if start == 64 else 0.86), note, v)
    return 120, 96, {
        '0': [(tuba, -20), (snare, -23), (bass_drum, -20)],
        '1': [(trumpet, -15.5), (horns, -23), (bones, -24)],
        '2': [(piccolo, -27), (cym, -27), (timp, -23), (strings, -26), (glock, -31)],
    }, 1.9


TRACKS = [
    ('samurai', '170_samurai_{}.wav', samurai),
    ('meditation', 'meditation_130_12_{}.wav', meditation),
    ('meditation', '140_dark_boss_{}.wav', dark_boss),
    ('salute', '120_salute_{}.wav', salute),
]


def main(root):
    for folder, pattern, compose in TRACKS:
        bpm, beats, stems, room = compose()
        for name, audio in state(stems, bpm, beats, room).items():
            path = Path(root, folder, pattern.format(name))
            save(path, audio)
            print(f'{path.name}: {len(audio) / SR:.2f}s {len(audio)} smp peak {np.abs(audio).max():.2f} '
                  f'rms {20 * np.log10(np.sqrt(np.mean(audio ** 2))):.1f} dB')


if __name__ == '__main__':
    main(sys.argv[1])
