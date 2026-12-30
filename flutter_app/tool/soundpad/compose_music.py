"""Original soundpad music, written for this project and rendered with FluidR3 GM.

Every state is a set of stems with the same sample count. The engine starts them
together and loops each one, so all stems of a state stay in sync.

Seamless loop: each stem is rendered once (without the synth's own reverb and
chorus), whatever rings past the last bar is folded back onto the first bar,
and the reverb is a circular convolution. The result is exactly periodic.

Needs: fluidsynth, FluidR3_GM.sf2 (Debian/Ubuntu `fluid-soundfont-gm`, MIT),
       pip install mido numpy scipy soundfile
Usage: python compose_music.py <soundpad_dir>
"""
import subprocess
import sys
import tempfile
from pathlib import Path

import mido
import numpy as np

from common import SR, load, save, fold_tail, circular_reverb

SOUNDFONT = '/usr/share/sounds/sf2/FluidR3_GM.sf2'
TPB = 480
DRUMS = 'drums'

NAMES = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}


def n(name):
    """'C#4' -> MIDI number (C4 = 60)."""
    semi = NAMES[name[0]] + name.count('#') - name[1:].count('b')
    return 12 * (int(name[-1]) + 1) + semi


class Part:
    def __init__(self, program, volume=100, pan=64):
        self.program, self.volume, self.pan = program, volume, pan
        self.notes = []  # (beat, length_in_beats, midi, velocity)

    def add(self, beat, length, note, vel=90):
        self.notes.append((beat, length, n(note) if isinstance(note, str) else note, vel))

    def line(self, start, text, vel=90, legato=0.95):
        """'D4:1 F4:.5 -:.5' played one after another from `start`."""
        t = start
        for tok in text.split():
            name, dur = tok.split(':')
            if name != '-':
                self.add(t, float(dur) * legato, name, vel)
            t += float(dur)


def render(parts, bpm, beats, gain):
    mid = mido.MidiFile(ticks_per_beat=TPB)
    tempo = mido.MidiTrack()
    tempo.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(bpm)))
    mid.tracks.append(tempo)
    channels = iter([0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 14, 15])
    for part in parts:
        ch = 9 if part.program == DRUMS else next(channels)
        ev = []
        for i, (beat, length, note, vel) in enumerate(part.notes):
            a = round(beat * TPB)
            ev.append((a, 1, mido.Message('note_on', channel=ch, note=note, velocity=vel)))
            ev.append((a + max(1, round(length * TPB)), 0, mido.Message('note_off', channel=ch, note=note)))
        track = mido.MidiTrack()
        if part.program != DRUMS:
            track.append(mido.Message('program_change', channel=ch, program=part.program))
        for cc, val in ((7, part.volume), (10, part.pan), (91, 0), (93, 0)):
            track.append(mido.Message('control_change', channel=ch, control=cc, value=val))
        last = 0
        for tick, _, msg in sorted(ev, key=lambda e: (e[0], e[1])):
            track.append(msg.copy(time=tick - last))
            last = tick
        mid.tracks.append(track)
    # Keep the synth rendering past the last bar so release tails exist to fold back.
    tempo.append(mido.MetaMessage('end_of_track', time=(beats + 12) * TPB))
    with tempfile.TemporaryDirectory() as tmp:
        midi, wav = Path(tmp, 'a.mid'), Path(tmp, 'a.wav')
        mid.save(midi)
        subprocess.run(['fluidsynth', '-ni', '-r', str(SR), '-g', str(gain), '-R', '0', '-C', '0',
                        '-F', str(wav), SOUNDFONT, str(midi)], check=True, stdout=subprocess.DEVNULL)
        audio = load(wav)
    assert len(audio) > (beats + 8) * 60 / bpm * SR, 'release tails were cut off'
    return fold_tail(audio, round(beats * 60 / bpm * SR))


def state(stems, bpm, beats, reverb, gain=0.6):
    """Render stems and scale them together so all layers at once stay below clipping."""
    out = {name: circular_reverb(render(parts, bpm, beats, gain), *reverb) for name, parts in stems.items()}
    scale = 10 ** (-1.0 / 20) / np.abs(sum(out.values())).max()
    base_rms = np.sqrt(np.mean(out[next(iter(out))] ** 2))
    scale = min(scale, 10 ** (-19 / 20) / base_rms)
    return {name: x * scale for name, x in out.items()}


# ── Samurai: 170 BPM, D "in" scale (D Eb G A Bb), 16 bars ────────────────
def samurai():
    drums, bass, koto = Part(116, 120), Part(43, 100), Part(107, 95, 44)
    shaku, shamisen, low_brass, strings, kit = Part(77, 110, 76), Part(106, 90, 88), Part(61, 90), Part(48, 85), Part(DRUMS, 110)
    roots = ['D', 'D', 'Bb', 'A', 'D', 'D', 'Eb', 'D'] * 2
    for bar, root in enumerate(roots):
        t = bar * 4
        for off, vel in ((0, 120), (1.5, 90), (2, 112), (3, 95), (3.5, 105)):
            drums.add(t + off, .4, 'D2', vel)
        if bar % 4 == 3:
            for k in range(4):
                drums.add(t + 3 + k * .25, .2, 'A2', 70 + k * 15)
        for k in range(8):
            bass.add(t + k * .5, .35, f'{root}2', 100 if k % 2 == 0 else 72)
        riff = ['D4', 'A4', 'D5', 'A4', 'Eb5', 'D5', 'A4', 'G4']
        for k, note in enumerate(riff):
            koto.add(t + k * .5, .45, note, 92 if k in (0, 4) else 70)
    phrase = ('D5:3 Eb5:1 G5:2 Eb5:1 D5:1 Bb4:3 A4:1 A4:4 '
              'D5:2 G5:2 A5:3 Bb5:1 A5:2 G5:1 Eb5:1 D5:4')
    shaku.line(0, phrase, 100, 1.0)
    shaku.line(32, phrase, 108, 1.0)
    for bar, root in enumerate(roots):
        t = bar * 4
        for k in range(16):
            shamisen.add(t + k * .25, .2, ['D5', 'A4', 'G4', 'A4'][k % 4] if root == 'D' else f'{root}4',
                         88 if k % 4 == 0 else 56)
        low_brass.add(t, .9, f'{root}3', 105)
        low_brass.add(t + 2.5, .4, f'{root}3', 90)
        strings.add(t, 4, f'{root}4', 70)
        strings.add(t, 4, 'A4' if root != 'Eb' else 'Bb4', 62)
        for k in range(8):
            kit.add(t + k * .5, .1, 42, 60 + 25 * (k % 2 == 0))
        kit.add(t + 1, .2, 38, 100)
        kit.add(t + 3, .2, 38, 105)
        if bar % 8 == 0:
            kit.add(t, 1, 49, 105)
    return 170, 64, {'0': [drums, bass, koto], '1': [shaku, shamisen, low_brass, strings, kit]}


# ── Meditation, normal: 75 BPM, D dorian, 8 bars ─────────────────────────
def meditation():
    drone, lute, recorder, harp, choir, strings, frame = (
        Part(42, 70), Part(24, 100, 46), Part(74, 92, 80), Part(46, 85, 70), Part(52, 55), Part(48, 70), Part(DRUMS, 75))
    chords = [('D', 'F', 'A'), ('C', 'E', 'G'), ('D', 'F', 'A'), ('G', 'B', 'D'),
              ('F', 'A', 'C'), ('C', 'E', 'G'), ('G', 'B', 'D'), ('D', 'F', 'A')]
    for bar, (r, third, fifth) in enumerate(chords):
        t = bar * 4
        drone.add(t, 4, f'{r}2', 62)
        drone.add(t, 4, 'D3', 50)
        for k, note in enumerate([f'{r}3', f'{fifth}3', f'{r}4', f'{third}4', f'{fifth}4', f'{third}4', f'{r}4', f'{fifth}3']):
            lute.add(t + k * .5, .9, note, 76 if k == 0 else 60)
        for note in (f'{r}3', f'{fifth}3', f'{third}4'):
            strings.add(t, 4, note, 52)
        choir.add(t, 4, f'{r}4', 46)
        choir.add(t, 4, f'{fifth}4', 40)
        for k, note in enumerate([f'{r}5', f'{third}5', f'{fifth}5']):
            harp.add(t + 2 + k * .25, 1.5, note, 58)
        frame.add(t, .3, 41, 62)
        frame.add(t + 2.5, .3, 41, 45)
    recorder.line(0, 'A4:2 D5:1 E5:1 E5:3 C5:1 D5:1.5 E5:.5 F5:2 D5:4 '
                     'C5:2 A4:2 G4:2 C5:2 B4:1.5 C5:.5 D5:2 D5:4', 80, 1.0)
    return 75, 32, {'0': [drone, lute], '1': [recorder, harp], '2': [strings, choir, frame]}


# ── Meditation, combat: 140 BPM, C minor, 16 bars ────────────────────────
def dark_boss():
    cello, timp, taiko, brass, horn, choir, high, kit, bell = (
        Part(42, 105), Part(47, 110), Part(116, 100), Part(61, 95, 54), Part(60, 95, 74), Part(52, 90),
        Part(48, 85, 40), Part(DRUMS, 105), Part(14, 80, 80))
    roots = ['C', 'C', 'Ab', 'G', 'C', 'C', 'Db', 'G'] * 2
    fifth = {'C': 'G', 'Ab': 'Eb', 'G': 'D', 'Db': 'Ab'}
    third = {'C': 'Eb', 'Ab': 'C', 'G': 'B', 'Db': 'F'}
    for bar, r in enumerate(roots):
        t = bar * 4
        for k, note in enumerate([r, r, fifth[r], r, third[r], r, fifth[r], r]):
            cello.add(t + k * .5, .3, f'{note}2' if note in ('C', 'Db', 'Eb', 'D') else f'{note}1' if note in ('Ab', 'B') else f'{note}2',
                      105 if k % 2 == 0 else 80)
        timp.add(t, .5, f'{r}2', 115)
        timp.add(t + 2.5, .4, f'{r}2', 82)
        for off, note in ((0, f'{r}3'), (1.5, f'{r}3'), (3, f'{fifth[r]}3')):
            brass.add(t + off, .8, note, 100)
        for note in (f'{r}4', f'{third[r]}4', f'{fifth[r]}4'):
            choir.add(t, 4, note, 78)
        for off, vel in ((0, 112), (.75, 75), (1.5, 100), (2, 108), (2.75, 80), (3.5, 100)):
            taiko.add(t + off, .3, 'C2', vel)
        for k in range(16):
            high.add(t + k * .25, .2, [f'{r}5', f'{fifth[r]}5', f'{third[r]}5', f'{fifth[r]}5'][k % 4], 66 if k % 4 else 82)
        kit.add(t, .2, 36, 110)
        kit.add(t + 1, .2, 38, 92)
        kit.add(t + 2, .2, 36, 100)
        kit.add(t + 3, .2, 38, 100)
        if bar % 4 == 0:
            kit.add(t, 1, 49, 95)
            bell.add(t, 4, 'C4', 90)
    phrase = 'C4:3 Eb4:1 G4:4 Ab4:3 G4:1 D4:4 C4:2 Eb4:2 G4:2 C5:2 Db5:4 B4:2 G4:2'
    horn.line(0, phrase, 96, 1.0)
    horn.line(32, phrase, 108, 1.0)
    return 140, 64, {'0': [cello, timp], '1': [brass, choir, taiko], '2': [horn, high, kit, bell]}


# ── Salute: 120 BPM, Bb major march, 8 bars ──────────────────────────────
def salute():
    tuba, snare, horns, trumpet, bones, piccolo, cym, strings = (
        Part(58, 105), Part(DRUMS, 105), Part(60, 90, 50), Part(56, 100, 74), Part(57, 88, 40),
        Part(72, 72, 86), Part(47, 100), Part(48, 70))
    chords = [('Bb', 'D', 'F'), ('Eb', 'G', 'Bb'), ('Bb', 'D', 'F'), ('F', 'A', 'C'),
              ('Bb', 'D', 'F'), ('G', 'Bb', 'D'), ('C', 'Eb', 'G'), ('F', 'A', 'C')]
    for bar, (r, third, fifth) in enumerate(chords):
        t = bar * 4
        tuba.add(t, .8, f'{r}2', 100)
        tuba.add(t + 2, .8, f'{fifth}2' if fifth in ('C', 'D', 'Eb') else f'{fifth}1', 92)
        for off, vel in ((0, 105), (.75, 70), (1, 90), (1.5, 72), (2, 100), (3, 92), (3.25, 60), (3.5, 74), (3.75, 66)):
            snare.add(t + off, .1, 38, vel)
        snare.add(t, .2, 36, 100)
        snare.add(t + 2, .2, 36, 90)
        for off in (1, 3):
            horns.add(t + off, .6, f'{third}3', 80)
            horns.add(t + off, .6, f'{fifth}3', 74)
        bones.add(t, 1.9, f'{r}3', 76)
        bones.add(t + 2, 1.9, f'{third}3', 72)
        for note in (f'{third}4', f'{fifth}4'):
            strings.add(t, 4, note, 66)
        cym.add(t, 1, f'{r}2', 100)
        if bar % 4 == 0:
            snare.add(t, 1, 49, 100)
    fanfare = ('Bb4:1 Bb4:.75 Bb4:.25 D5:1 F5:1 G5:2 Eb5:2 F5:1.5 D5:.5 Bb4:1 D5:1 C5:3 F4:1 '
               'Bb4:1 D5:.75 D5:.25 F5:1 Bb5:1 G5:2 D5:2 Eb5:1.5 G5:.5 Eb5:1 C5:1 F5:3 -:1')
    trumpet.line(0, fanfare, 102, .9)
    for bar, (r, third, fifth) in enumerate(chords):
        for k, note in enumerate([r, third, fifth, third] * 2):
            piccolo.add(bar * 4 + k * .5, .3, f'{note}6' if note in ('C', 'D', 'Eb') else f'{note}5', 62)
    return 120, 32, {'0': [tuba, snare], '1': [horns, trumpet, bones], '2': [piccolo, cym, strings]}


# (theme folder, stem file pattern, composition, reverb seconds, wet)
TRACKS = [
    ('samurai', '170_samurai_{}.wav', samurai, (1.6, 0.16)),
    ('meditation', 'meditation_130_12_{}.wav', meditation, (2.8, 0.30)),
    ('meditation', '140_dark_boss_{}.wav', dark_boss, (2.2, 0.22)),
    ('salute', '120_salute_{}.wav', salute, (1.8, 0.20)),
]


def main(root):
    for folder, pattern, compose, reverb in TRACKS:
        bpm, beats, stems = compose()
        for name, audio in state(stems, bpm, beats, reverb).items():
            path = Path(root, folder, pattern.format(name))
            save(path, audio)
            print(f'{path}: {len(audio) / SR:.3f}s peak {np.abs(audio).max():.2f} '
                  f'rms {20 * np.log10(np.sqrt(np.mean(audio ** 2))):.1f} dB')


if __name__ == '__main__':
    main(sys.argv[1])
