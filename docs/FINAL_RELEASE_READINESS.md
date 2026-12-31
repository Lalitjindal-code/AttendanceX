# Attendify — Final Release Readiness Audit

> **Historical snapshot — superseded.** Kept for audit history only; do not treat findings below as current. The living release checklist is `DEPLOYMENT.md` at the repository root.

- **Audit Date:** 2026-12-30
- **Audited Commit (`origin/main`):** `481dc5d` (`docs: finalize publisher details in PRIVACY_POLICY.md`)
- **Repository:** `https://github.com/Lalitjindal-code/AttendanceX.git`
- **Target Package ID:** `com.lalitjindal.attendify`
- **Target Version:** `1.2.0+6`
- **Firebase Project ID:** `attendify-lalitjindal-a6e9e`

## Final Decision

> **`NOT READY FOR PRODUCTION`**

Although the core app tests, backend tests, and Firestore emulator security checks passed in previous runs, this strict audit uncovered **four production blockers** that must be resolved before shipping `1.2.0+6`:

1. **GitHub Actions CI is failing on `main` (`481dc5d`)** — `tool/isar_codegen/pubspec.yaml` is missing from Git, blocking all lint, test, APK/AAB, and iOS CI jobs.
2. **Privacy Policy links are broken / unreachable** — the in-app `freeprivacypolicy.com` URL redirects to `403 Forbidden`, and `attendify-official.vercel.app/privacy.html` returns `404 Not Found`.
3. **Fresh signed `1.2.0+6` Android release APK/AAB is NOT verified** — `flutter build apk --release --no-pub` failed with a stale `GeneratedPluginRegistrant.java` error referencing dev-only `integration_test`. Existing artifacts in `build/` are stale (built before `1.2.0+6`).
4. **Hardened Firestore security rules are NOT deployed to production** — `firestore.rules` is verified on the local emulator only, and `.firebaserc` is missing.

---

## Executive Summary Table

| # | Audit Area | Status | Highest Severity | Summary |
|---|---|---|---|---|
| 1 | Production Firestore Security Rules | NOT DEPLOYED | **BLOCKER** | Emulator checks passed (19/19), but rules are not deployed to `attendify-lalitjindal-a6e9e` and `.firebaserc` is missing. Minor client/rule edge cases found. |
| 2 | Firebase Config & Compatibility | VERIFIED (with notes) | LOW | All 5 Android Firebase fields match between `google-services.json` and `lib/firebase_options.dart`. Legacy `com.lalitjindal.attendancex` client also exists in project. |
| 3 | GitHub Actions CI Status | FAILED | **BLOCKER** | All 5 latest runs on `main` (including `481dc5d`) failed at `Check generated database schemas`. Missing emulator rules & version checks in CI. |
| 4 | Android Release Build (`1.2.0+6`) | FAILED | **BLOCKER** | `assembleRelease` failed on stale `GeneratedPluginRegistrant.java` (`integration_test` not found). Existing APK/AAB files are stale. |
| 5 | Version `1.2.0+6` & Package ID | PARTIAL MISMATCH | MEDIUM | `pubspec.yaml` is `1.2.0+6` and Gradle uses `flutter.versionName`/`versionCode` + `com.lalitjindal.attendify`, but `AppConfig` still says `1.1.2` / `5`. |
| 6 | Critical User Journeys | UNIT/WIDGET ONLY | MEDIUM | 231 Flutter tests, 7 backend tests, and 19 emulator checks passed previously; clean release-APK device E2E tests are not yet executed. |
| 7 | Privacy Policy & In-App Linking | BROKEN | **BLOCKER** | In-app URL returns `301 -> 403 Forbidden`; Vercel `/privacy.html` returns `308 -> 404 Not Found`; untracked local `landing/privacy.html` is stale and contradictory. |
| 8 | Working-Tree / Repo Hygiene | DIRTY DRIFT | HIGH | Many uncommitted edits/untracked files exist locally (`tool/isar_codegen/`, `lib/firebase_options.dart`, `AndroidManifest.xml`, `proguard-rules.pro`, `landing/privacy.html`, etc.). |

---

## Detailed Findings

### 1. Production Firestore Security Rules & Deployment Readiness

- **[BLOCKER] Hardened rules not deployed to production**
  - **Evidence:** Previous deploy attempt `firebase deploy --only firestore:rules` failed with `Error: No currently active project.` `Test-Path ".firebaserc"` returned `False`.
  - **Recommended Action:** Add `.firebaserc` pointing default to `attendify-lalitjindal-a6e9e` (or explicitly deploy with user approval):
    ```powershell
    firebase deploy --only firestore:rules --project attendify-lalitjindal-a6e9e
    ```
- **[MEDIUM] Client backup cleanup & empty-name edge cases**
  - **Evidence:**
    - `lib/features/sync/services/firebase_sync_service.dart:307` only deletes obsolete previous-generation chunks when `obsoleteCount <= 16`, even though `firestore.rules` permits `count <= 64`.
    - `lib/features/sync/services/firebase_sync_service.dart:293` caps atomic backup writes at `8 MiB` client-side (rules allow up to `32 MiB`).
    - `lib/features/sync/services/firebase_sync_service.dart:332` writes `'name': profile['name'] ?? 'Unknown'`. An empty string `""` (non-null) would be rejected by `validString(request.resource.data.name, 1, 120)` in `firestore.rules:74`.
  - **Recommended Action:** Guard empty trimmed names before writing to `users/{uid}` and align cleanup bound (`obsoleteCount <= 64`) or document the intentional 8 MiB/16-chunk atomic limit.
- **[LOW] No tracked `firestore.indexes.json`**
  - **Evidence:** `Test-Path "firestore.indexes.json"` returned `False`.
  - **Recommended Action:** Export and commit Firestore composite indexes (`firebase firestore:indexes`) so CI/new environments stay reproducible.
- **[VERIFIED] Core rule syntax & emulator coverage**
  - **Evidence:** `firestore.rules` (197 lines) enforces auth ownership, field type/length validation, email ownership binding, Cloudinary URL regex, timestamp checks, strict chunk index `0..63`, and `getAfter()` manifest revision/count binding. Compatible with `firebase_sync_service.dart`, `feedback_service.dart`, and `schedule_request_service.dart`. Previously verified on `demo-attendify` emulator: **19/19 checks passed (exit code 0)**.

---

### 2. Firebase Project Configuration & Compatibility

- **[VERIFIED] Android Firebase registration matches `lib/firebase_options.dart`**
  - **Evidence:** PowerShell cross-check comparing `android/app/google-services.json` (client `com.lalitjindal.attendify`) against `lib/firebase_options.dart`:
    - `projectId match: True` (`attendify-lalitjindal-a6e9e`)
    - `appId match: True` (`1:1043894238865:android:9b93fc1dd4ff5567d5c930`)
    - `senderId match: True` (`1043894238865`)
    - `bucket match: True`
    - `apiKey match: True`
  - **Note:** `dart tool/check_firebase.dart` hung inside the sandboxed tool environment and was cancelled; direct comparison confirmed all 5 fields without printing any secrets.
- **[LOW] Legacy Android client remains in `google-services.json`**
  - **Evidence:** `google-services.json` contains two Android clients: `com.lalitjindal.attendancex (oauth_clients=3)` and `com.lalitjindal.attendify (oauth_clients=3)`.
  - **Recommended Action:** Keep `attendancex` only if legacy installs still need Firebase Auth/Google Sign-In; otherwise document it or retire once migration is complete.
- **[VERIFIED] Local release signing configuration exists**
  - **Evidence:** `android/key.properties` exists locally with keys `storePassword, keyPassword, keyAlias, storeFile`, and `storeFile` resolves to an existing file relative to `android/app/`. (No secret values were printed or inspected.)

---

### 3. GitHub Actions CI Status & Missing Workflows

- **[BLOCKER] `main` CI is red on every recent push (including HEAD `481dc5d`)**
  - **Evidence:** `gh run list --limit 5` output:
    - `52752482625` (`481dc5d`) — `failure` (1m9s)
    - `52752369402` (`7e4d101`) — `failure` (1m9s)
    - `52751870291` (`a915b72`) — `failure` (1m14s)
    - `52751195990` (`6398106`) — `failure` (1m10s)
    - `52747487818` (`0f07756`) — `failure` (1m8s)
  - **Root Cause (`gh run view 52752482625 --log-failed`):**
    ```text
    Lint & Test / Check generated database schemas
    PathNotFoundException: Cannot copy file to 'build/isar_codegen_UQYBRK/pubspec.yaml',
    path = 'tool/isar_codegen/pubspec.yaml' (OS Error: No such file or directory, errno = 2)
    ```
    `tool/isar_codegen/` is **untracked** in the local workspace and `tool/generate_isar.dart` has uncommitted edits. Because `Lint & Test` fails, `Build APK & AppBundle` and `Build iOS (No Codesign)` never run.
  - **Recommended Action:** Review and commit `tool/generate_isar.dart` + `tool/isar_codegen/` (including lockfile), then push and confirm all CI jobs turn green.
- **[MEDIUM] Missing CI checks in `.github/workflows/ci.yml`**
  - **Evidence:** `ci.yml` does not run:
    1. Firestore Emulator security rules tests (`backend/rules-check.js`)
    2. `dart tool/check_firebase.dart` inside the `test` job (only runs in `build` on `push`)
    3. Version consistency check (`pubspec.yaml` vs `lib/core/config/app_config.dart`)
    4. Privacy policy URL reachability check
  - **Recommended Action:** Add a `firestore-rules` CI job and include `check_firebase.dart` + version check in `Lint & Test`.

---

### 4. Android Release Build

- **[BLOCKER] `1.2.0+6` release build failed during this audit**
  - **Evidence:** Ran `flutter build apk --release --no-pub --android-project-arg attendifyLocalVerification=true` (`task-1930`, exit code `1`, duration `7m5s`).
  - **Error:**
    ```text
    android\app\src\main\java\io\flutter\plugins\GeneratedPluginRegistrant.java:104:
    error: package dev.flutter.plugins.integration_test does not exist
      flutterEngine.getPlugins().add(new dev.flutter.plugins.integration_test.IntegrationTestPlugin());
    ```
  - **Root Cause:** Running with `--no-pub` preserved a stale `GeneratedPluginRegistrant.java` from a prior test/debug run that included the dev-only `integration_test` plugin.
  - **Artifact Freshness:** Existing files in `build/` are **stale** (built before `7e4d101` bumped version to `1.2.0+6`):
    - `build/app/outputs/flutter-apk/app-release.apk` — `89,635,572` bytes, `30-12-2026 14:57:45`
    - `build/app/outputs/bundle/release/app-release.aab` — `97,516,188` bytes, `23-12-2026 15:37:04`
  - **Recommended Action:** Run a clean release build sequence (as documented in `docs/android-release.md`) after fixing CI/uncommitted drift:
    ```powershell
    flutter pub get --enforce-lockfile
    $env:ORG_GRADLE_PROJECT_attendifyLocalVerification = 'true'
    flutter build appbundle --release
    flutter build apk --release
    ./tool/verify_release.ps1
    ```
    Do **not** distribute the stale artifacts currently in `build/`.

---

### 5. Application Version `1.2.0+6` & Package ID

- **[VERIFIED] `pubspec.yaml` and Android Gradle configuration**
  - **Evidence:**
    - `pubspec.yaml:3` — `version: 1.2.0+6`
    - `android/app/build.gradle.kts:44-50` — `applicationId = "com.lalitjindal.attendify"`, `versionCode = flutter.versionCode`, `versionName = flutter.versionName`
    - `android/app/src/main/AndroidManifest.xml:19` — `android:label="Attendify"`
- **[MEDIUM] Stale version constants in `AppConfig`**
  - **Evidence:** `lib/core/config/app_config.dart:11-12` still defines:
    ```dart
    static const String version = '1.1.2';
    static const int buildNumber = 5;
    ```
    Grep confirmed `AppConfig.version` and `AppConfig.buildNumber` are currently unreferenced in `lib/`, so runtime UI is unaffected, but the constants are misleading.
  - **Recommended Action:** Update to `'1.2.0'` / `6` or remove unused hardcoded version constants in favor of `package_info_plus`.
- **[LOW] `REQUEST_INSTALL_PACKAGES` permission**
  - **Evidence:** `android/app/src/main/AndroidManifest.xml:16` declares `android.permission.REQUEST_INSTALL_PACKAGES` for in-app APK updates.
  - **Recommended Action:** Acceptable for direct APK/sideload distribution; if publishing to Google Play, ensure the Play Store track uses Play In-App Updates or complies with Google Play's `REQUEST_INSTALL_PACKAGES` policy.

---

### 6. Critical User Journeys

- **[VERIFIED — Automated Unit/Widget Only]**
  - **Evidence (from committed state verification prior to this audit):**
    - `flutter test --no-pub --reporter expanded` + targeted re-run: **231 passed, 0 failed, 0 skipped** (covers attendance engine/boundaries, calendar, analytics, leave projection, notifications, planner, OCR, PDF/heatmap, update service, backup engine, onboarding, settings, feedback, account views).
    - `backend/` `npm test`: **7 passed, 0 failed, 0 skipped**.
    - Firestore emulator (`demo-attendify`): **19/19 checks passed**.
    - `dart analyze lib`: **No issues found**.
- **[MEDIUM] No executed release-build device E2E test suite for `1.2.0+6`**
  - **Evidence:** No physical-device/emulator `integration_test` run was executed against a freshly built `1.2.0+6` release APK during this audit.
  - **Recommended Action:** After building a clean `1.2.0+6` APK, manually verify on a physical device:
    1. Upgrade over previous build (preserving subjects, attendance, history, tasks, reminders).
    2. Google Sign-In / email login + logout + account switch isolation.
    3. Offline attendance marking → reconnect auto-sync (`sync_pending` flush).
    4. Local `.atfy` backup/restore and cloud backup/restore (conflict handling).
    5. Notifications + reboot rescheduling + notification tap routing.
    6. Android home widget taps & same-day status reset (Kotlin/XML fixes require full install).

---

### 7. Privacy Policy Accessibility & In-App Linking

- **[BLOCKER] In-app Privacy Policy link is broken / inaccessible**
  - **Evidence:** `lib/features/settings/screens/settings_screen.dart:1393` launches `https://www.freeprivacypolicy.com/live/f06cdb75-10eb-4043-a6cd-567f13db79c2`.
  - `curl.exe -sI -L` result:
    ```text
    HTTP/1.1 301 Moved Permanently
    location: https://www.freeprivacypolicy.com
    HTTP/1.1 403 Forbidden
    ```
- **[BLOCKER] Website Privacy Policy URL returns 404**
  - **Evidence:** `curl.exe -sI -L "https://attendify-official.vercel.app/privacy.html"` result:
    ```text
    HTTP/1.1 308 Permanent Redirect
    Location: /privacy
    HTTP/1.1 404 Not Found
    ```
- **[HIGH] Untracked `landing/privacy.html` conflicts with `docs/PRIVACY_POLICY.md`**
  - **Evidence:** Local untracked `landing/privacy.html`:
    - Lists contact email `lalitjindal.dev@gmail.com` (vs `lalitjindal519@gmail.com` in `docs/PRIVACY_POLICY.md`).
    - Lists `Last updated: September 3, 2026` (vs `2026-12-30`).
    - Claims **Firebase Analytics** is integrated (even though `firebase_analytics` was removed in `7e4d101`).
    - Links to the broken `freeprivacypolicy.com` URL.
  - **Recommended Action:** Update `landing/privacy.html` to match `docs/PRIVACY_POLICY.md`, commit and deploy it to `https://attendify-official.vercel.app/privacy`, verify HTTP `200 OK`, and update `settings_screen.dart:1393` to link to `https://attendify-official.vercel.app/privacy`.

---

### 8. Remaining Production Blockers & Working-Tree Drift

- **[HIGH] Uncommitted local workspace drift vs `origin/main` (`481dc5d`)**
  - **Evidence:** `git status --short` shows dozens of modified/untracked files including `android/app/proguard-rules.pro`, `android/app/src/main/AndroidManifest.xml`, `lib/firebase_options.dart`, `tool/generate_isar.dart`, `tool/isar_codegen/`, `landing/privacy.html`, `landing/terms.html`, `docs/android-release.md`, and `lib/features/...`.
  - **Recommended Action:** Before tagging `v1.2.0`, review and either commit intended changes in clean PRs or discard/stash unrelated local edits so the built release APK matches the exact Git commit verified by CI.

---

## Release Gate Checklist (Before Re-Audit)

- [ ] Commit `tool/generate_isar.dart` + `tool/isar_codegen/` (and confirm GitHub Actions CI passes end-to-end on `main`).
- [ ] Sync `landing/privacy.html` with `docs/PRIVACY_POLICY.md`, deploy to `https://attendify-official.vercel.app/privacy`, verify HTTP `200`, and update `settings_screen.dart:1393`.
- [ ] Deploy hardened `firestore.rules` to `attendify-lalitjindal-a6e9e` (with approval) and commit `.firebaserc`.
- [ ] Sync/remove stale `AppConfig.version` (`1.1.2`) and `AppConfig.buildNumber` (`5`).
- [ ] Run clean `flutter pub get --enforce-lockfile` → `flutter build appbundle --release` → `flutter build apk --release` → `./tool/verify_release.ps1` for `1.2.0+6`.
- [ ] Run physical-device upgrade + E2E smoke test on the freshly signed `1.2.0+6` release build.
- [ ] Reconcile uncommitted local working-tree changes so release artifacts match a clean tagged commit.
