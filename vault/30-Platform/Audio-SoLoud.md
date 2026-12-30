---
type: platform
domain: media
updated: 2026-12-30
tags: [platform]
---

# Audio — SoLoud

> [!summary] What this is
> Sound playback/mixing via `flutter_soloud` (gapless loops) for the DM soundboard. The audio "hardware integration" layer.

## Participants
- [[soundpad_engine]] — playback + mixing.
- [[soundpack_catalog_service]] — installed soundpack listing.
- [[soundpad_loader]] — soundpack asset loading.

## Notes
- Soundpacks bundled in `assets/soundpad/`; user packs in `soundpacks/`.
- Every bundled sound must be listed in `assets/soundpad/LICENSES.md` with a licence that allows commercial use and raw-file redistribution. Music is our own (`tool/soundpad/compose_music.py`); ambience/SFX are built by `tool/soundpad/build_sfx.py`. `tool/soundpad/check_loops.py` checks loop seams and stem lengths.
- Looping is sample-exact, so a loop file's end must join its start, and all stems of a music state must have the same length.
- Initialized in `main.dart` startup alongside multi-window.

## Related
- MoCs: [[Media-and-Assets]] · [[Platform-Targets]]
