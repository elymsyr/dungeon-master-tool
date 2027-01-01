# Soundpad audio tools

Sources and licences of every shipped file: [`assets/soundpad/LICENSES.md`](../../../assets/soundpad/LICENSES.md).

Run from the repository root (`pip install numpy scipy soundfile mido`; the
music also needs `fluidsynth` and `musescore-general-soundfont`):

```bash
python flutter_app/tool/soundpad/compose_music.py assets/soundpad
python flutter_app/tool/soundpad/build_sfx.py <sources> assets/soundpad   # see the file header
python flutter_app/tool/soundpad/check_loops.py assets/soundpad           # loop seams, stem lengths
```

After changing files, update `sizeBytes` in `soundpacks/manifest.json`. Keep file
names and paths: installed apps download packs from `main` by those names.

Licence rule for new audio: commercial use **and** redistribution of the raw file
must both be allowed, because packs are plain files in a public repository.
