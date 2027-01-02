---
type: file-note
domain: deployment
path: .github/workflows/analyze-test.yml
layer: backend
language: yaml
status: stable
updated: 2027-01-02
tags: [file]
---

# `ci-analyze-test.yml`

> [!abstract] Primary Purpose
> Runs `flutter analyze`, `flutter test` and the Worker typecheck. Triggers: every PR into `main` / `behind-goblin` that touches `flutter_app/`, `cloudflare/` or the workflow; `workflow_call` from [[ci-build]] on a release (a red result builds no package); and a manual run with two toggles. Steps: `docs/RELEASE-CHECKLIST.md`.

## Inputs / Outputs
**Inputs**
- Triggers: `pull_request`, `workflow_call`, `workflow_dispatch`. Manual inputs `run_analyze` (default true), `run_tests` (default true), both `boolean`.
- Env: `FLUTTER_VERSION: "3.47.6"`, `WORKING_DIR: flutter_app`.
- Reads: the `flutter_app` package source and `cloudflare/` (checked out via `actions/checkout`, SHA'ya sabit `# v4.4.0`, `persist-credentials: false`; `upload-artifact` `# v4.6.2` ve `setup-node` `# v4.4.0` da SHA'da — 2026-12-03).

**Outputs**
- Artifact `analyze-log` → `flutter_app/analyze.log` (30-day retention).
- Artifact `test-results` → `flutter_app/test-results/` containing `test.json` (`--file-reporter=json:`) and `test.log` (`--reporter=expanded`), 30-day retention.
- Job status: fails on analyzer errors/warnings, any failing test, or a worker type error.

## Dependencies & Links
- Depends on: [[pubspec]], [[analysis_options]]
- Used by: [[ci-build]]
- Domain map: [[Deployment-and-Ops]]
- System flow:
- Spec / reference: `docs/KNOWN_ISSUES.md`

## Key Logic / Variables
- Three jobs, all on `ubuntu-22.04`. `analyze` and `test` are gated by the manual toggles (ignored for other triggers); `worker` always runs.
- Shared Flutter setup: `subosito/flutter-action` (commit SHA'sına sabit, `# v2.23.0` — etiket taşınabilir, SHA taşınamaz; güncellerken yeni SHA'yı `git ls-remote --tags` ile al) (version `3.47.6`, channel `stable`, `cache: true`) → `flutter pub get` → `dart run build_runner build --delete-conflicting-outputs` (codegen MUST run before analyze/test because freezed/drift/riverpod outputs are gitignored).
- Analyze: `flutter analyze --no-fatal-infos` — errors and warnings fail the job; the ~30 info-level lints do not. `set -o pipefail` keeps `tee` from masking the exit code.
- Test: installs `libsqlite3-dev` first (Drift tests load `libsqlite3.so`, which the runtime-only package lacks), then a single `flutter test --reporter=expanded --file-reporter=json:test-results/test.json | tee test.log`.
- Logs upload with `if: always()`, so a failing run still leaves them for review.
- Worker: `actions/setup-node@v4` (Node 22, npm cache keyed on `cloudflare/package-lock.json`) → `npm ci` → `npm run typecheck` (`tsc --noEmit`).

## Notes
- Gating was added 2026-09-14 after the 12 September audit found 60 failures that had accumulated unnoticed while the steps used `continue-on-error: true` and `|| true`. PR and release triggers were added 2027-01-02 with the upgrade tests (`flutter_app/test/upgrade/`).
