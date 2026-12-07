---
type: file-note
domain: projection
path: flutter_app/lib/application/services/projection_output_window.dart
layer: application
language: dart
status: stable
updated: 2026-12-05
tags: [file]
---

# `projection_output_window.dart`

> [!abstract] Primary Purpose
> Desktop second-window `ProjectionOutput` implementation using the `desktop_multi_window` package. Owns the player sub-window's lifecycle (open on a preferred non-primary monitor, cooperative + forced close) and delegates all serialized state transport to [[projection_ipc]].

## Inputs / Outputs
**Inputs**
- Providers watched / constructor deps: none (instantiated by the controller). Listens to global `playerWindowClosedSignal` `ValueNotifier` from `main.dart`.
- Reads: `screenRetriever.getAllDisplays()` / `getPrimaryDisplay()` to choose the target monitor.
- Supabase / CDC subscribed: none.
- Events consumed: `playerWindowClosedSignal` (reverse-IPC bridge — the player's native close button signals here).
- Triggers: 200ms `Timer` after `deactivate` for the forced-close fallback.

**Outputs**
- Public API: implements `ProjectionOutput` (`activate`, `deactivate`, `pushFull`, `pushPatch`, `pushBattleMapPatch`, `onExternalClose`, `dispose`).
- Writes / Supabase: none.
- Events emitted: `onExternalClose` fires via `_markDead()` when the window dies.

## Dependencies & Links
- Depends on: [[projection_output]], [[projection_ipc]], [[projection_state]]
- Used by: `ProjectionController` (`projection_provider.dart`) when `ProjectionOutputMode.secondWindow` is active
- Domain map: [[Projection-Second-Screen]]
- System flow: [[Fog-of-War-and-Visibility]]
- Spec / reference: [[Multi-Window-IPC]]

## Key Logic / Variables
- `_windowId` (`int?`) is the single piece of state; `isActive == _windowId != null`.
- `activate()`: reuses the hidden window in the static `_persistedWindowId` (`show()`) when there is one; otherwise resolves the target frame via `_resolveTargetFrame()`, calls `DesktopMultiWindow.createWindow(jsonEncode({'type':'player_window'}))`, sets frame/title ("Player View — Second Screen")/shows and persists the id. Then stores `_windowId` and registers the `playerWindowClosedSignal` listener.
- `_resolveTargetFrame()`: prefers the first display whose `id != primary.id` (full external monitor); fallback is a centered `Rect.fromLTWH(120, 120, 1280, 720)` on the primary.
- `deactivate()`: clears `_windowId` first, sends `ProjectionIpc.requestClose(id)` (the player clears its surface), then **hides** the native window. It never closes or destroys it: destroying a sub-window goes through `FlutterEngineRemoveView` on the implicit view, which the engine rejects and then segfaults on during GL teardown — hence the hide + reuse.
- `_markDead()`: idempotent — nulls `_windowId`, removes the signal listener, emits `onExternalClose`. Called both when a push fails and when the close-signal fires.
- **Stale persisted id** (RAPOR-3 #3, 2026-12-05): `activate()` first checks `DesktopMultiWindow.getAllSubWindowIds()` and drops `_persistedWindowId` if it is gone. On Windows and macOS the native X destroys the sub-window and removes it from the registry (only Linux hides it), so `show()` on the dead id displayed nothing and the player window never reopened. The reverse close-signal path (`playerWindowClosedSignal`, `setPreventClose`) is left as is — cleanup is an optimisation item.
- Each push delegates to `ProjectionIpc`; a `false` return triggers `_markDead()`.

## Notes
- The reverse close-signal path (`playerWindowClosedSignal`) is what flips the DM cast icon immediately instead of waiting for the next push to fail.
