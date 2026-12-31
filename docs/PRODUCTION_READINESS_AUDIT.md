# Attendify — Production Readiness Audit (Phase 0)

> **Historical snapshot — superseded.** Kept for audit history only; do not treat findings below as current. The living release checklist is `DEPLOYMENT.md` at the repository root.

> **Audit Date:** 2026-12-30
> **Repository:** `Lalitjindal-code/AttendanceX` (local workspace: `c:\Users\lalit\projects\attendify`)
> **HEAD Commit:** `0f07756` (`main`) — *Note: 4 files are currently staged in the git index (`calendar_widget.dart`, `daily_attendance_card.dart`, `day_detail_panel.dart`, `settings_screen.dart`).*
> **Current App Version:** `1.1.2+5` (`pubspec.yaml`)
> **Android Application ID:** `com.lalitjindal.attendify` (`android/app/build.gradle.kts`) — **DO NOT CHANGE without approved migration.**

---

## Executive Summary

This audit verifies every assumption in the production-readiness brief directly against the repository source files. No application source code was modified during Phase 0.

---

## Findings Table

| # | Area | Finding | File / Location | Severity | Recommended Fix | Potential Breaking Changes | Verification Method |
|---|---|---|---|---|---|---|---|
| 1 | **Firestore Security** | Field-level **type, length, and email ownership** validation is missing on `/users/{uid}`, `/feedbacks/{id}`, `/schedule_requests/{id}`, and `/fcm_devices/{device}` (`updatedAt` type check & min token length). `users/{uid}` only checks `affectedKeys().hasOnly(...)`. | `firestore.rules:30-79` | **Critical** | Add helper validators for strings/lengths/bools/timestamps, bind `users/{uid}.email` and `schedule_requests/{id}.userEmail` to authenticated email where appropriate, and reject unexpected fields. Keep legitimate feedback optional email (`'No Email Provided'` or user-entered contact email) compatible. | Existing clients writing malformed/oversized values or wrong types will be rejected. | Unit/emulator rules tests (`firebase emulators:exec` or `backend/rules-check.js`) + valid/invalid payload matrix. |
| 2 | **Backup Quota Enforcement** | `users/{uid}/backups/latest/chunks/{part}` checks `part.matches('[a-f0-9]{64}-[0-9]+')` and `size <= 524288`, **but never enforces a maximum chunk index, maximum chunk count per user, or total storage quota**. A malicious client can write unlimited chunks directly to Firestore. | `firestore.rules:41-46`, `lib/features/sync/services/firebase_sync_service.dart` | **Critical** | Enforce strict chunk index bound (`0..63`, i.e., `<= 64` chunks × 512 KiB = 32 MiB per revision), validate `latest` metadata types & exact keys, check quota/active revision constraints, and add server-side/transactional quota accounting (or trusted backend endpoint if strict multi-revision total quota is required). Document the policy in `docs/SECURITY.md`. | Clients uploading >64 chunks (already blocked client-side at `count > 64`) or malformed chunk IDs will be rejected. | Firestore rules tests attempting chunk index `>= 64`, >512 KiB payloads, wrong keys, cross-user writes, and concurrent writes. |
| 3 | **README & Screenshots** | `README.md` is **not** a broken symlink anymore (repaired in `fc0c373`), **but**: (a) screenshots still live in `landing/screenshot/` instead of `assets/screenshots/`, (b) README states `228+ tests` instead of exact measured counts, (c) README links to `v1.1.2` release/badge without a fresh CI-verified check of the exact test breakdown. | `README.md`, `landing/screenshot/` | **Medium** | Copy/organize screenshots into `assets/screenshots/` (keeping `landing/screenshot/` intact unless `landing/` HTML/CSS is updated simultaneously so the live website never breaks), update README with exact verified test counts, Firebase setup, env config, build instructions, contributing guide, and verified links only. | Moving (instead of copying) `landing/screenshot/` would break `landing/index.html` and the deployed website unless `landing/` is updated in lockstep. | Verify all markdown image/file links exist locally and render cleanly on GitHub. |
| 4 | **Unused Dependencies** | 3 packages have **0 imports in `lib/`**: `flutter_animate`, `uuid`, `firebase_analytics` (note: `firebase_analytics` still bundles native Android analytics SDKs and impacts Google Play Data Safety declarations). | `pubspec.yaml:44,65,78` | **Medium** | Confirm whether any are used in `test/` or native code; remove genuinely unused packages (`flutter_animate`, `uuid`, and `firebase_analytics` unless analytics tracking is intentionally planned). | Removing `firebase_analytics` changes native SDK bundling (reduces APK size & Data Safety surface); confirm before removal. | `flutter pub get`, `flutter analyze`, `flutter test`. |
| 5 | **Duplicate Networking & Ad SDKs** | Both `http: ^1.6.0` (4 files) and `dio: ^5.7.0` (1 file: `lib/services/update_service.dart`) are maintained. Both `google_mobile_ads` (7 files) and `unity_ads_plugin` (4 files) are maintained intentionally via `AdNetworkController`. | `pubspec.yaml:68,70,72,82`, `lib/services/update_service.dart` | **Low–Medium** | Keep dual ad SDKs if fallback/mediation switching via Remote Config is still desired (confirm with product owner). Optionally migrate `update_service.dart` streaming APK download to `http` (`StreamedResponse`) to eliminate `dio`, OR keep `dio` with documented justification (progress callback + cancel). | Migrating `update_service.dart` must preserve download progress, HTTPS validation, timeout, and error handling. | `test/unit/services/update_service_test.dart`, `flutter analyze`, `flutter test`. |
| 6 | **Unconstrained Dev Dependencies** | `riverpod_generator: any`, `custom_lint: any`, `riverpod_lint: any` use unconstrained `any` version ranges. | `pubspec.yaml:98,101,102` | **Medium** | Pin them to caret ranges matching resolved versions in `pubspec.lock`. | None if pinned to currently locked compatible versions. | `flutter pub get`, `flutter analyze`, `flutter test`. |
| 7 | **Legacy Naming (`AttendanceX`)** | Root contains untracked `attendancex.iml` alongside `attendify.iml`. `.idea/modules.xml` references it. `android/app/google-services.json` (gitignored) retains legacy `com.lalitjindal.attendancex` package entry alongside `com.lalitjindal.attendify`. GitHub repo URL is `Lalitjindal-code/AttendanceX`. | `attendancex.iml`, `.idea/modules.xml`, `android/app/google-services.json` | **Low** | Remove unused `attendancex.iml` (if approved), keep `applicationId = "com.lalitjindal.attendify"` untouched, and keep actual GitHub URL `AttendanceX` accurate until/unless repo itself is renamed. | Never rename `applicationId` (breaks updates, Firebase, Play Store). | Search repo for unintended `AttendanceX` / `AttendifyX` branding strings. |
| 8 | **Root Directory Clutter** | Root contains 19 hidden `*.isar-lck` lock files from local test runs, `prompt` (7.6 KB), and planning docs (`PRD.md`, `TRD.md`, `PHASES.md`, `DEPLOYMENT.md`, `AGENT.md`, `UI_REDESIGN_MASTER_PLAN.md` — 95 KB). | `/` root | **Low** | Clean up stale `*.isar-lck` files (gitignored) and organize historical planning docs under `docs/` (leaving `README.md`, `LICENSE`, `DESIGN_SYSTEM.md`, `CHANGELOG` pointer, and config files clean). Obtain approval before moving/deleting docs. | Moving docs could break relative links if referenced elsewhere; check references first. | `git status` and directory listing. |
| 9 | **CI/CD & Security Rules Testing** | `.github/workflows/ci.yml` runs `dart format`, `dart analyze`, `flutter test`, Linux goldens, `backend` `npm test`, and signed Android/iOS builds. However: (a) `backend/rules-check.js` is **not** executed in CI, (b) signed `build` job requires GitHub `android-release` environment secrets, and (c) `flutter test` coverage is not measured. | `.github/workflows/ci.yml`, `backend/rules-check.js` | **Medium** | Document exact CI status & measured test counts (passed/failed/skipped). Wire rules verification into CI if Firebase Emulator or Node rules-testing deps are available. | None for docs/reporting; emulator step adds CI runtime if enabled. | Inspect `.github/workflows/ci.yml` + run local `flutter test` and `npm test`. |
| 10 | **Privacy Policy & Play Data Safety** | `settings_screen.dart:1393` links to an external `freeprivacypolicy.com` URL. No in-repo `docs/PRIVACY_POLICY.md` exists yet. App uses Firebase Auth, Google Sign-In, Cloud Firestore, FCM, Remote Config, Crashlytics, AdMob, Unity Ads, ML Kit OCR (on-device), Camera, System Photo Picker, Cloudinary image uploads (feedback/timetable requests), and local Isar storage. | `lib/features/settings/screens/settings_screen.dart:1393`, `pubspec.yaml`, `android/app/src/main/AndroidManifest.xml` | **High** | Create comprehensive, verified `docs/PRIVACY_POLICY.md` accurately reflecting every SDK/service and permission, plus a Google Play Data Safety checklist. Use placeholders for legal entity/contact email where not verified in repo. | None (documentation only until linked in app/Play Console). | Cross-check every claim against `pubspec.yaml`, `AndroidManifest.xml`, and service files. |
| 11 | **Design System Decision** | Brief asked about a separate Indigo `AttendifyTheme`. Confirmed **no such separate file exists**; user explicitly approved keeping the existing **Ocean Slate (`AppTheme`)** design system locked in `DESIGN_SYSTEM.md` v2.1.0 (`AppTheme.light`, `AppTheme.dark`, `AppTheme.amoled`). | `DESIGN_SYSTEM.md`, `lib/core/theme/app_theme.dart`, `lib/core/theme/app_color_scheme.dart` | **Closed — Approved** | Keep current `AppTheme` unchanged. | None. | Confirmed by user on 2026-12-30. |
| 12 | **Version & Release Management** | `pubspec.yaml` is `1.1.2+5`. Staged/recent changes (`0f07756`, `362e808`, `fc0c373`, `855b7fd`) justify a documented `docs/CHANGELOG.md` and deciding whether the next version should be `1.1.3+6` (patch) or `1.2.0+6` (minor, given new features/UI/widget/security updates). | `pubspec.yaml:3`, `android/app/build.gradle.kts` | **Low** | Keep Android reading `flutter.versionName` / `flutter.versionCode` from `pubspec.yaml` (already configured). Prepare `docs/CHANGELOG.md`; bump version only when ready to tag/release. | None until release build/tag. | Verify `pubspec.yaml` matches `docs/CHANGELOG.md`. |

---

## Verified Repository Snapshot

### Existing Test Inventory
- Total `*_test.dart` files discovered under `test/`: **49 files** (unit + widget + backup engine + sliver).
- Recent verified runs on `main`:
  - `test/unit` (`task-1224`): **153 passed, 0 failed**.
  - `test/widget` (`task-1266`): **75 passed, 0 failed** (including golden tests).
  - `backend/` (`npm test`): tests exist at `backend/test/guard.test.js` and `backend/test/remind.test.js` (to be re-run in Phase 3).
- Exact full-suite counts (`passed`, `failed`, `skipped`) will be re-measured after Phase 1–3 changes.

### Security & Secrets Hygiene
- `.gitignore` excludes `*.jks`, `*.keystore`, `key.properties`, `android/key.properties`, `.env`, `.env.*`, `google-services.json`, `GoogleService-Info.plist`, `serviceAccountKey.json`, `.vercel`, `backend/.vercel`, `landing/.vercel`.
- `git ls-files` confirmed `attendancex.iml`, `*.isar-lck`, and `google-services.json` are **not** tracked by Git.
- Local-only `android/app/google-services.json` and `android/app/upload-keystore.jks` exist on disk and remain untracked.

### Pending Git Index State
Four modified files from the prior dialog-header polish task are **staged in Git** and not yet committed:
- `lib/features/calendar/widgets/calendar_widget.dart`
- `lib/features/calendar/widgets/daily_attendance_card.dart`
- `lib/features/calendar/widgets/day_detail_panel.dart`
- `lib/features/settings/screens/settings_screen.dart`

---

## Phase 0 Checkpoints & Open Decisions for Approval

1. **Design System (Task 10):** Keep the locked **Ocean Slate (`AppTheme`)** design system per `DESIGN_SYSTEM.md` v2.1.0, or supply the separate **Indigo (`AttendifyTheme`)** Dart file to integrate?
2. **Screenshots Location (Task 1 / Task 6):** Copy screenshots to `assets/screenshots/` (keeping `landing/screenshot/` intact for Vercel), or move them and update `landing/index.html` + `landing/style.css`?
3. **Unused / Duplicate Dependencies (Task 4):** Approve removing `flutter_animate`, `uuid`, and `firebase_analytics` (0 imports in `lib/`)? Keep both ad SDKs (`google_mobile_ads` + `unity_ads_plugin`) and `dio` (for APK download progress)?
4. **Root Docs Cleanup (Task 6):** Approve moving `PRD.md`, `TRD.md`, `PHASES.md`, `DEPLOYMENT.md`, `AGENT.md`, and `UI_REDESIGN_MASTER_PLAN.md` into `docs/` and deleting local stale `*.isar-lck` files?
5. **Firestore Rules Deployment (Task 2 & 3):** Rules will be strengthened and tested locally first; production deployment requires separate explicit approval.
6. **Version Bump (Task 7):** Recommend `1.2.0+6` (minor) vs `1.1.3+6` (patch) once Phase 1–3 complete.
