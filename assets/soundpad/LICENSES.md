# Soundpad audio: sources and licences

Every file in this folder is listed here. Do not add audio without adding its source and a licence that allows commercial use **and** redistribution as a standalone file (packs are downloaded as raw files from this public repository). Sounds from sites such as Pixabay, and ElevenLabs sound effects, do not allow the latter.

## Music (`samurai/`, `meditation/`, `salute/`)

Original compositions written for this project in 2026; no third-party melody or recording. Source: `flutter_app/tool/soundpad/compose_music.py`. Plucked strings, drums and the bamboo flute are synthesised by that script; the other instruments come from the MuseScore General soundfont (MIT licence, parts public domain or CC0; Ubuntu `musescore-general-soundfont` 0.2.1).

| File | Piece |
|---|---|
| `samurai/170_samurai_{0,1}.wav` | Samurai, 170 BPM |
| `meditation/meditation_130_12_{0,1,2}.wav` | Medieval calm, 75 BPM |
| `meditation/140_dark_boss_{0,1,2}.wav` | Dark boss, 140 BPM |
| `salute/120_salute_{0,1,2}.wav` | March, 120 BPM |

(File names are kept from earlier releases so that installed apps can still download them.)

## Ambience and sound effects

Built by `flutter_app/tool/soundpad/build_sfx.py`. The same information ships next to the files as `CREDITS.txt`.

| File | Source | Original | Licence | Changes |
|---|---|---|---|---|
| `ambience/rain/rain-0.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `ambient/weather/rain_11.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | 60 s loop with crossfaded ends, level changed |
| `ambience/rain/rain-1.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `ambient/weather/rain_12.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | 60 s loop with crossfaded ends, level changed |
| `ambience/crowd/crowd-0.wav` | "Alcappuccino", https://freesound.org/people/Alcappuccino/sounds/263528/ (shipped with SuperTuxKart) | `sfx/lenautile_restaurant.ogg` | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | loop with crossfaded ends, level changed |
| `ambience/crowd/crowd-1.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `ambient/building/amb_trade_10..13.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | joined into one loop, level changed |
| `ambience/fireplace/fireplace-0.wav` | Flare: Empyrean Campaign art contributors (https://github.com/flareteam/flare-game) | `environment/open_fire_loop.ogg + open_fire.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | layered at several pitches into a 60 s loop |
| `ambience/dungeon/dungeon-0.wav` | Flare: Empyrean Campaign art contributors (https://github.com/flareteam/flare-game) | `environment/cave_wind_loop.ogg + cave_droplets_loop.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | mixed into a 60 s loop |
| `sfx/sword-slice/sword-slice-393847.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `attack/weapon/sword_attack_01.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | converted, normalised |
| `sfx/sword-slice/sword-slice-2-393845.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `attack/weapon/sword_attack_06.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | converted, normalised |
| `sfx/arrow-swish/arrow-swish-06040.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `attack/weapon/arrowfly_03.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | converted, normalised |
| `sfx/door-creaking/door-creaking.wav` | Vanessa Ezekowitz, Home Decor mod for Minetest | `homedecor_door_open.ogg + homedecor_door_close.ogg` | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) | joined with a pause, normalised |
| `sfx/door-creaking/door-creaking-metal-closing.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `actor/gate/stonegate_close_21.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | converted, normalised |
| `sfx/door-creaking/door-creaking-open-and-close-102380.wav` | 0 A.D. (Wildfire Games, https://www.wildfiregames.com/) | `actor/gate/stonegate_open_21.ogg` | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | converted, normalised |

Files derived from CC BY-SA material stay under the same CC BY-SA licence. The attribution above must travel with them.
