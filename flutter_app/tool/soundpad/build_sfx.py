"""Ambience loops and sound effects, built from openly licensed game audio.

Sources and licences: assets/soundpad/LICENSES.md.

<sources> is a folder holding these Ubuntu/Debian packages, each unpacked
with `dpkg-deb -x <deb> <sources>/<package name>` (get them with
`apt-get download <package>`):
    0ad-data  flare-game  supertuxkart-data  minetest-mod-homedecor
0ad's public.zip audio must also be unzipped into <sources>/0ad-audio:
    unzip .../0ad/mods/public/public.zip 'audio/*' -d <sources>/0ad-audio

Usage: python build_sfx.py <sources> <soundpad_dir>
"""
import sys
from pathlib import Path

import numpy as np

from common import SR, load, save, normalize, rms_to, crossfade_loop, loop_all, wrap_add


def bed(src, length, offset=0):
    """Tile a short recording into a longer loop with equal-power crossfades."""
    count = int(np.ceil(length / (len(src) * 0.75)))
    hop = length // count
    fade = min(len(src) - hop, len(src) // 2)
    assert fade > 0
    env = np.ones((hop + fade, 1))
    env[:fade] = np.sin(np.linspace(0, np.pi / 2, fade))[:, None]
    env[-fade:] = np.cos(np.linspace(0, np.pi / 2, fade))[:, None]
    out = np.zeros((length, 2))
    for i in range(count):
        wrap_add(out, src[:hop + fade] * env, offset + i * hop)
    return out


def repitch(x, ratio):
    idx = np.arange(0, len(x) - 1, ratio)
    return np.stack([np.interp(idx, np.arange(len(x)), x[:, c]) for c in range(2)], axis=1)


def concat(parts, fade_s=0.8):
    fade = int(fade_s * SR)
    t = np.linspace(0, np.pi / 2, fade)[:, None]
    out = parts[0].copy()
    for p in parts[1:]:
        out[-fade:] = out[-fade:] * np.cos(t) + p[:fade] * np.sin(t)
        out = np.concatenate([out, p[fade:]])
    return out


def main(src, root):
    src, root = Path(src), Path(root)
    zad = src / '0ad-audio/audio'
    flare = src / 'flare-game/usr/share/games/flare/mods/fantasycore/soundfx/environment'
    stk = src / 'supertuxkart-data/usr/share/games/supertuxkart/data/sfx'
    door = src / ('minetest-mod-homedecor/usr/share/games/minetest/mods/homedecor/'
                  'homedecor_doors_and_gates/sounds')
    out = {}

    # Rain: two different 0 A.D. recordings.
    for name, source in (('rain-0', 'rain_11'), ('rain-1', 'rain_12')):
        x = load(zad / f'ambient/weather/{source}.ogg')
        out[f'ambience/rain/{name}.wav'] = rms_to(crossfade_loop(x, 60 * SR, 3 * SR), -22)

    # Crowd: a restaurant (tavern) and a market.
    out['ambience/crowd/crowd-0.wav'] = rms_to(loop_all(load(stk / 'lenautile_restaurant.ogg'), 2.0), -24)
    market = concat([load(zad / f'ambient/building/amb_trade_{i}.ogg') for i in (10, 11, 12, 13)])
    out['ambience/crowd/crowd-1.wav'] = rms_to(loop_all(market, 2.0), -24)

    # Fireplace: the short Flare fire loop, layered at several pitches so the
    # repeat is not audible, plus its longer "open fire" crackle.
    length = 60 * SR
    base = load(flare / 'open_fire_loop.ogg')
    fire = np.zeros((length, 2))
    for i, (ratio, gain, pan) in enumerate(((1.0, 0.8, 0.35), (0.87, 0.6, 0.7), (1.13, 0.4, 0.5))):
        layer = bed(repitch(base, ratio), length, offset=i * SR * 7 // 10)
        fire += layer * gain * np.array([1 - pan, pan]) * 2
    fire += 0.6 * bed(load(flare / 'open_fire.ogg'), length, offset=SR)
    out['ambience/fireplace/fireplace-0.wav'] = rms_to(fire, -23)

    # Dungeon: cave wind with cave droplets on top.
    wind = bed(load(flare / 'cave_wind_loop.ogg'), length)
    drops = bed(load(flare / 'cave_droplets_loop.ogg'), length, offset=3 * SR)
    out['ambience/dungeon/dungeon-0.wav'] = rms_to(
        rms_to(wind, -27) + rms_to(drops, -29), -24)

    # One-shots.
    weapon = zad / 'attack/weapon'
    out['sfx/sword-slice/sword-slice-393847.wav'] = normalize(load(weapon / 'sword_attack_01.ogg'))
    out['sfx/sword-slice/sword-slice-2-393845.wav'] = normalize(load(weapon / 'sword_attack_06.ogg'))
    out['sfx/arrow-swish/arrow-swish-06040.wav'] = normalize(load(weapon / 'arrowfly_03.ogg'))
    gate = zad / 'actor/gate'
    out['sfx/door-creaking/door-creaking-metal-closing.wav'] = normalize(load(gate / 'stonegate_close_21.ogg'))
    out['sfx/door-creaking/door-creaking-open-and-close-102380.wav'] = normalize(load(gate / 'stonegate_open_21.ogg'))
    out['sfx/door-creaking/door-creaking.wav'] = normalize(np.concatenate([
        load(door / 'homedecor_door_open.ogg'), np.zeros((int(1.2 * SR), 2)),
        load(door / 'homedecor_door_close.ogg')]))

    for rel, x in out.items():
        save(root / rel, x)
        print(f'{rel}: {len(x) / SR:.2f}s rms {20 * np.log10(np.sqrt(np.mean(x ** 2))):.1f} dB')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
