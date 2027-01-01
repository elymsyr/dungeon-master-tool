---
type: file-note
domain: deployment
path: .github/workflows/build.yml
layer: backend
language: yaml
status: stable
updated: 2026-12-30
tags: [file]
---

# `ci-build.yml`

> [!abstract] Primary Purpose
> "Flutter Build and Release" workflow — builds release artifacts for all five platforms (Android APK, Windows, Linux, iOS, macOS) and, on a published GitHub Release, attaches them to that release. On manual dispatch it instead uploads each as a CI artifact. Every build injects backend config via `--dart-define` from repo secrets.

## Inputs / Outputs
**Inputs**
- Triggers: `release` (`types: [published]`) and `workflow_dispatch`.
- `permissions: contents: write` (needed to attach assets to the release).
- Env: `FLUTTER_VERSION: "3.47.6"`, `WORKING_DIR: flutter_app`.
- Secrets consumed: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `DMT_WORKER_URL` (all passed as `--dart-define`); Android signing — `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`; `GITHUB_TOKEN` for release upload.

**Outputs**
- Release assets (on `release`): `BehindGoblin-Android.apk`, `-Windows.zip`, `-Linux.zip`, `-iOS.ipa`, `-MacOS.zip`.
- CI artifacts (on `workflow_dispatch`): same names as upload-artifact bundles.

## Dependencies & Links
- Depends on: [[pubspec]], [[dart-define-reference]]
- Used by:
- Domain map: [[Deployment-and-Ops]]
- System flow:
- Spec / reference: [[Platform-Targets]]

## Key Logic / Variables
- **Bütün action'lar commit SHA'sına sabit** (2026-12-03, RAPOR-4 küçük bulgu: GitHub'ın kendi action'ları da — `checkout` `# v4.4.0`, `setup-java` `# v4.9.1`, `upload-artifact` `# v4.6.2`; SHA'lar o gün `@v4`'ün gösterdiği commit, davranış aynı). Checkout `persist-credentials: false`: build adımları üçüncü parti kod koşturuyor (pub builder'ları, Gradle, iOS/macOS bağımlılıkları) ve `contents: write` token'ı `.git/config`'te durmasın. Yayın token'ı `softprops/action-gh-release`'e `env: GITHUB_TOKEN` ile gidiyor, git kimliği gerekmiyor. Güncellerken yeni SHA'yı `git ls-remote --tags` ile al.
- Five parallel jobs, each with the same prelude: checkout → `subosito/flutter-action` (commit SHA'sına sabit, `# v2.23.0`; 3.47.6, stable, cached) → `flutter pub get` → `dart run build_runner build --delete-conflicting-outputs`.
- All `flutter build` invocations append the three `--dart-define` flags (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `DMT_WORKER_URL`) — these compile-time consts are how the app gets its backend config (see [[dart-define-reference]]).
- Per-platform specifics:
  - **build-android** (`ubuntu-22.04`): `setup-java` zulu 17; restores keystore by base64-decoding `ANDROID_KEYSTORE_BASE64` into `android/upload.jks` and writing `android/key.properties`. HARD-FAILS (`exit 1`) if `ANDROID_KEYSTORE_BASE64` is empty, to prevent shipping a debug-signed release. Builds both `flutter build apk` and `appbundle --release` with `--build-number=${{ github.run_number }}` (Play rejects a reused versionCode; pubspec carries no `+N`). The AAB (`BehindGoblin-Android.aab`) is always uploaded as the CI artifact `BehindGoblin-Android-AAB` for the Play Console, never attached to the release.
  - **build-windows** (`windows-2022`): `flutter build windows --release`; `Compress-Archive` the `Release/` runner dir.
  - **build-linux** (`ubuntu-22.04`): apt installs `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev libasound2-dev libsecret-1-dev` (`libasound2` for `flutter_soloud` audio, `libsecret` for `flutter_secure_storage`). `flutter build linux --release`; zips the `bundle` dir.
  - **build-ios** (`macos-14`): `flutter build ios --release --no-codesign`; manually packages `Runner.app` into a `Payload/` and zips to a `.ipa` (unsigned).
  - **build-macos** (`macos-14`): `flutter build macos --release`; zips `Dungeon Master Tool.app`.
- Upload split: `if: github.event_name == 'release'` → `softprops/action-gh-release` (commit SHA'sına sabit, `# v2.6.2` — bu job'lar imza anahtarını taşıyor, taşınabilir bir etikete bağlı kalmasın); `if: github.event_name == 'workflow_dispatch'` → `actions/upload-artifact`.

## Notes
- The Open5e ~32MB packs are NOT bundled in these release builds (see [[pubspec]] — the `assets/open5e_packs/` line is commented out). Official package banners also are not bundled; they download from R2.
