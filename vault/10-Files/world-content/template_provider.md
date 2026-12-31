---
type: file-note
domain: world-content
path: flutter_app/lib/application/providers/template_provider.dart
layer: application
language: dart
status: active
updated: 2026-12-31
tags: [file]
---

# `template_provider.dart`

> [!abstract] Primary Purpose
> Which templates exist. `allTemplatesProvider` is what the **built-in** flows may offer (only the built-in D&D 5e schema); `userTemplatesProvider` is the user's free templates. They are kept apart on purpose so no built-in flow can pick up a free template by accident.

## Inputs / Outputs
**Inputs**
- `appDatabaseProvider` (watched — switching accounts reloads the list).
- [[user_templates_dao]], [[free_template]].

**Outputs**
- `allTemplatesProvider` (`FutureProvider<List<WorldSchema>>`) — `[generateBuiltinDnd5eV2Schema().schema]`. Consumers: character wizard, character editor, world creation, package creation, global tags. `customTemplatesProvider` is an alias.
- `userTemplatesProvider` (`AsyncNotifierProvider<UserTemplatesNotifier, List<WorldSchema>>`) — `copy(source, name)`, `createEmpty(name, playerCardName:)`, `add(build)` (a ready-made starter, today `worldBuildingTemplate` in `presentation/screens/hub/world_building_template.dart`), `saveInfo(id, name:, description:, tags:, coverImagePath:)` (settings dialog; tags and cover in `metadata` like worlds/packages), `save(template)` (the editor's autosave; stamps `updatedAt`), `delete(id)`. Consumers: the hub Templates tab, [[free_template_editor]].

## Dependencies & Links
- Depends on: [[user_templates_dao]], [[free_template]], [[builtin_schema]]
- Used by: `templates_tab.dart`, [[free_template_editor]], `template_editor.dart` (inspector), wizard / world / package dialogs (built-in list only)
- Domain map: [[World-and-Content]]
- Spec / reference: `docs/free-template/ROADMAP.md` B3, Faz 1, Faz 2

## Key Logic / Variables
- Free templates reach a built-in flow only when that flow opts into `userTemplatesProvider` in its own phase (worlds Faz 3, packages Faz 5, characters Faz 6). Test: `user_templates_provider_test.dart` "built-in flows never see free templates".
- `userTemplatesProvider` lists [[free_template]]'s `srdFreeTemplate` first (not in the DB); `save` / `saveInfo` / `delete` ignore it, so the Templates tab, world / package creation and the update check see it like any free template. The editor opens it with `TemplateEditController(readOnly: true)`: every edit funnels through `_edit`, which returns early.
- An unreadable row is skipped with a `debugPrint`, never deleted.
- Notifier methods update `state` in place after the DAO write (no full reload).

## Notes
- New ids are uuid v4; timestamps UTC ISO-8601 (same format as the built-in generator).
