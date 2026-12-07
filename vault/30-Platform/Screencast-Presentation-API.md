---
type: platform
domain: projection
updated: 2026-12-05
tags: [platform]
---

# Screencast / Presentation API

> [!summary] What this is
> Second-screen via the OS Presentation API (Miracast / AirPlay / external display). Renders the player view onto a cast target without a separate Flutter window. The OS-display "hardware integration" path.

## Participants
- [[projection_output_screencast]] — Presentation-API-backed transport.
- [[screencast_main]] — screencast render entrypoint.

## Notes
- One of the [[projection_output]] implementations; same filtered snapshot input as the others ([[Fog-of-War-and-Visibility]]).
- Platform availability varies — see [[Platform-Targets]].
- **Hidden on iOS** (RAPOR-3 #11, 2026-12-05): `availableProjectionOutputsProvider` does not offer screencast there. `ios/Runner/ScreencastPlugin.swift` opens the external window without a scene (`UIWindow(frame:)` + the deprecated `window.screen = …`), and since the app became scene-based (2026-04-11, `UIApplicationSceneManifest` + `SceneDelegate`) such a window is never shown — `startPresentation` still returned true, so the DM saw "casting" with nothing on the TV. Re-enable after opening the window from the external display's `UIWindowScene` (`UIWindow(windowScene:)`, role `.windowExternalDisplayNonInteractive`) and trying it on an iPad.

## Related
- MoCs: [[Projection-Second-Screen]] · [[Multi-Window-IPC]] · [[Platform-Targets]]
