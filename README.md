<div align="center">

# Attendify

**Offline-first attendance tracker, timetable manager, and academic planner for college students.**

[![Flutter CI](https://github.com/Lalitjindal-code/Attendify/actions/workflows/ci.yml/badge.svg)](https://github.com/Lalitjindal-code/Attendify/actions/workflows/ci.yml)
[![Flutter](https://img.shields.io/badge/Flutter-3.38.4+-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)
[![Dart](https://img.shields.io/badge/Dart-3.10.3+-0175C2?logo=dart&logoColor=white)](https://dart.dev/)
[![Version](https://img.shields.io/badge/Version-1.2.0%2B7-0F6E7A)](docs/CHANGELOG.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-0F6E7A.svg)](LICENSE)

[Live Landing Page](https://attendify-official.vercel.app) · [Releases](https://github.com/Lalitjindal-code/Attendify/releases) · [Privacy Policy](https://attendify-official.vercel.app/privacy) · [Report a Bug](https://github.com/Lalitjindal-code/Attendify/issues)

</div>

---

<table align="center">
  <tr>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/dashboard-v2.jpg" width="100%" alt="Attendify Dashboard" />
      <br /><sub><b>Dashboard</b></sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/analytics-v2.jpg" width="100%" alt="Attendify Analytics" />
      <br /><sub><b>Analytics</b></sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/calendar-v2.jpg" width="100%" alt="Attendify Calendar" />
      <br /><sub><b>Calendar</b></sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/bunk-simulator-v2.jpg" width="100%" alt="Attendify Bunk Simulator" />
      <br /><sub><b>Bunk Simulator</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/subjects-v2.jpg" width="100%" alt="Attendify Subjects" />
      <br /><sub><b>Subjects</b></sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/schedule-v2.jpg" width="100%" alt="Attendify Schedule" />
      <br /><sub><b>Schedule</b></sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/planner-v2.jpg" width="100%" alt="Attendify Planner" />
      <br /><sub><b>Planner</b></sub>
    </td>
    <td align="center" valign="top" width="25%">
      <img src="assets/screenshots/settings-v2.jpg" width="100%" alt="Attendify Settings" />
      <br /><sub><b>Settings</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="25%" colspan="2">
      <img src="assets/screenshots/college-zone.jpg" width="49%" alt="Attendify College Zone" />
      <br /><sub><b>College Zone</b></sub>
    </td>
    <td align="center" valign="top" width="25%" colspan="2">
      <img src="assets/screenshots/photo-import.jpg" width="49%" alt="Attendify Photo Import" />
      <br /><sub><b>Photo Import</b></sub>
    </td>
  </tr>
</table>

<p align="center"><sub>Current UI (v1.2.0)</sub></p>

---

## Overview

Attendify helps college students stay on top of attendance goals without spreadsheets or guesswork. Built with **Flutter**, **Riverpod**, **Isar Community NoSQL**, and **Firebase**, it combines fast local-first persistence with per-account cloud sync, an Android Jetpack Glance home screen widget, OCR/QR timetable imports, and detailed analytics.

> **Platform support:** Attendify is currently an **Android** app only. The `ios/` folder is the default Flutter scaffold and iOS is **not supported or shippable** yet (no push entitlement, Google Sign-In URL scheme, or App Tracking Transparency setup). **Web** and **Windows** are also **not supported** and are not maintained.

---

## Product & Platform Decisions

Recorded 2026-12-31 so these are deliberate choices, not oversights:

- **Android-only:** iOS is not shipped or supported; the `ios/` folder is the untouched Flutter scaffold. Web/Windows are likewise unsupported.
- **Phone-only:** layouts target phones; tablet/large-screen layouts are not a supported form factor.
- **No `FLAG_SECURE`:** screenshots and screen recording are allowed (students share attendance screenshots); the optional biometric/PIN app lock is the privacy control.
- **No local database encryption:** the Isar database and local exports are not separately encrypted; they rely on Android app sandboxing, device encryption, and the optional app lock. Cloud data is protected by Firebase Auth + Firestore rules in transit/at rest on Google infrastructure.
- **Force-update only for security fixes:** the Remote Config mandatory-update flag (`is_update_mandatory`) is reserved for releases fixing security issues, never for feature releases.

---

## What's New in v1.2.0

- **Hardened Cloud Security & Quotas**: Field-level validation, email ownership binding, and server-enforced backup chunk quotas (`0..63` chunks × `512 KiB`) defined in `firestore.rules`; the expanded rules checks must be re-run against the Firestore Emulator after the latest rules changes, and production deployment is tracked in DEPLOYMENT.md.
- **Jetpack Glance Home Widget Fixes**: `@RemoteView`-safe layouts, Ocean Slate Teal theme sync (Light/Dark/AMOLED), larger `Present`/`Absent` touch targets, and automatic same-day rollover reset.
- **Ocean Slate Teal UI Polish**: Consistent progress bars across Dashboard/Subjects/Calendar/Planner, unified modal dialog headers, adaptive animated splash screen (`0.3×` first launch, `0.6×` returning), and a new **Check for updates** button in Settings.
- **Calendar & Sync Reliability**: Fixed `TableCalendar` date-tap assertion bug, auto-flushing offline `sync_pending` on reconnect, immediate Admin Panel user registration, and auto-pruning of old local `.atfy` backups (keeps latest 3).
- **Clean, Ad-Free Website & Legal Pages**: Official landing page synced to Ocean Slate Teal with live [Privacy Policy](https://attendify-official.vercel.app/privacy), [Terms](https://attendify-official.vercel.app/terms), [Account Deletion](https://attendify-official.vercel.app/delete-account), `app-ads.txt`, and `llms.txt` (`AEO`).
- **Automated Signed Android CI**: GitHub Actions pipeline verifies Isar schemas, formatting, analysis, unit/widget/backend tests, and builds signed, 16 KB-aligned APK & AAB artifacts.

---

## Key Features

- **Smart Dashboard**: Real-time breakdown of today's classes, swipe-to-mark attendance with undo, overall attendance ring, live/upcoming class focus, and period stats (`Today`, `This week`, `This month`).
- **Attendance Engine & Bunk Simulator**:
  - Scaled integer math for exact goal boundaries (`75%`, `80%`, `100%`, etc.).
  - Safe bunks available or consecutive classes needed to recover.
  - Supports **Medical** (counts as Present), **GT / Duty Leave**, **Holiday**, and **Exam** day tracking.
  - Interactive **Classes** and **Leave Dates** simulator previews projected attendance before taking leave.
- **Subjects & Timetable**:
  - Subject cards with per-subject attendance goals, credits, exclusion toggles, and full attendance history.
  - Weekly schedule with conflict validation, **OCR photo import** (scan a timetable photo and review detected classes before saving), and **QR code share/scan** to share a timetable with classmates.
  - **College Zone**: browse ready-made semester → branch timetables and import one in a tap, or request your branch timetable if it is not available yet.
- **Calendar & Academic Planner**:
  - Month/week/2-week calendar with attendance markers, manual attendance, and bulk **Mark Day** controls.
  - Task & deadline planner with filters, priority badges, and reminders.
- **Analytics & PDF Export**:
  - Trend overview, activity heatmap, subject comparisons, and brief or detailed **PDF attendance reports**.
- **Android Home Screen Widget (Jetpack Glance)**:
  - Live/upcoming class preview, overall attendance pill, and quick **Present / Absent** marking directly from the home screen.
  - Synced to Light, Dark, and AMOLED themes with automatic same-day rollover reset.
- **Cloud Sync, Backup & Security**:
  - Per-account isolated Isar databases (`account_<sha256>`) with Firebase Auth (Email/Password & Google Sign-In).
  - Chunked SHA-256 verified Firestore cloud sync with conflict detection, reconnect auto-flush, and server-enforced backup quotas (`0..63` chunks × `512 KiB`).
  - Local `.atfy` (GZIP + SHA-256 checksum) and readable `.json` export/import with transactional rollback and automatic pruning (retains the latest 3 auto-backups per account).
  - Optional app lock via device biometrics/PIN.
- **Your Attendance, Your Rules**:
  - **Overall % inclusion** settings decide whether **Medical** and **GT / Duty Leave** count toward your overall percentage (Medical counts as attended by default, GT is excluded by default) — every change saves immediately and persists after restart.
  - Clean **English-only UI** with Light, Dark, and AMOLED themes, plus a guided **Feature Tour** on first launch (replayable anytime from Settings) that highlights each feature in place.
- **Notifications & Admin Tools**:
  - Local class, missed-attendance, and deadline reminders with deep-link tap routing.
  - Rate-limited FCM broadcast backend (`backend/api/remind.js`) and paginated user directory (`backend/api/users.js`), enforced by hardened Firestore security rules.

---

## Tech Stack

| Layer | Technology |
|---|---|
| **App Framework** | Flutter `>= 3.38.4` (CI pinned `3.50.4`), Material 3, Dart `>= 3.10.3` |
| **State & Routing** | Riverpod (`flutter_riverpod`, `riverpod_annotation`), GoRouter |
| **Local Database** | Isar (`isar_community` `3.3.2`) — 7 collections, offline-first |
| **Cloud & Auth** | Firebase Auth, Cloud Firestore, Firebase Messaging, Remote Config, Crashlytics |
| **Monetization** | Google Mobile Ads (AdMob), Unity Ads (optional rewarded ad-free window) |
| **Android Widget** | Kotlin, Jetpack Glance, WorkManager, AlarmManager |
| **Backend API** | Node.js serverless functions (`backend/api/`) on Vercel |
| **CI/CD** | GitHub Actions (`generate_isar --check`, `dart format`, `dart analyze`, tests, release APK/AAB) |

---

## Project Structure

```text
Attendify/
├── android/app/src/main/kotlin/.../widget/   # Jetpack Glance home widget & scheduler
├── assets/screenshots/                       # README preview screenshots
├── backend/api/                              # Serverless endpoints (remind, users, account)
├── docs/                                     # Security, privacy, audit, changelog & release docs
├── landing/                                  # Marketing landing page & hosted privacy/terms
├── lib/
│   ├── core/                                 # Theme, tokens, shared widgets, ads, icons
│   ├── database/                             # Isar service, collections & repositories
│   ├── engines/                              # Pure business logic (attendance, planner, schedule)
│   ├── features/                             # Feature modules (dashboard, subjects, calendar,
│   │                                         #   schedule, planner, analytics, simulator,
│   │                                         #   backup, sync, auth, onboarding, settings,
│   │                                         #   profile, notifications, support, admin)
│   ├── navigation/                           # GoRouter routes, guards & shell scaffold
│   └── services/                             # Widget, notification, FCM, update & prefs
├── test/                                     # Unit, widget, and golden tests
├── tool/                                     # Isolated Isar codegen, Firebase & release checks
└── firestore.rules                           # Role-based Firestore rules & backup quota checks
```

---

## Getting Started

### Prerequisites

- [Flutter SDK](https://flutter.dev/docs/get-started/install) `>= 3.38.4` (CI uses `3.50.4`)
- Dart SDK `>= 3.10.3`
- Android Studio / VS Code with Android SDK (compileSdk `36`, Java `17`)
- Node.js `>= 22` (only for `backend/` tests and Firestore rules checks)
- Firebase configuration files (**not committed**): `android/app/google-services.json` and `android/key.properties` (for signed release builds)

### Setup

```bash
# 1. Clone the repository
git clone https://github.com/Lalitjindal-code/Attendify.git
cd Attendify

# 2. Install Flutter dependencies
flutter pub get --enforce-lockfile

# 3. Place Firebase config (from your Firebase project)
#    android/app/google-services.json

# 4. Generate code (Riverpod & isolated Isar schemas)
dart run build_runner build --delete-conflicting-outputs
dart tool/generate_isar.dart

# 5. Run on a connected device
flutter run
```

### Backend Tests (Optional)

```bash
cd backend
npm ci --ignore-scripts
npm test
```

---

## Testing & Quality

```bash
# Schema sync check
dart tool/generate_isar.dart --check

# Format check
dart format --output=none --set-exit-if-changed lib test

# Static analysis
dart analyze lib test tool/generate_isar.dart tool/check_firebase.dart

# Unit & widget tests
flutter test

# Firestore security rules & backup quota checks (requires Firebase CLI + Java)
firebase emulators:exec --only firestore --project demo-attendify "node backend/rules-check.js"
```

Test suites (run them for current counts; exact numbers go stale quickly):
- **Flutter Tests:** unit + widget + golden (`flutter test --concurrency=1`; note `EXPORT_*` flags enable optional preview/asset export branches, and golden comparisons run on Linux CI)
- **Backend Tests (`backend/`):** `npm test`
- **Firestore Emulator Rules (`backend/rules-check.js`):** runs in CI via the `Firestore Rules Check` job (`firebase emulators:exec --only firestore --project demo-attendify "node backend/rules-check.js"`)
- **Static Analysis:** 0 errors / 0 warnings (info-level lints may remain)

---

## Documentation

- [Live Privacy Policy](https://attendify-official.vercel.app/privacy) · [Account Deletion](https://attendify-official.vercel.app/delete-account) · [Privacy Policy & Play Data Safety Checklist](docs/PRIVACY_POLICY.md)
- [Security & Backup Quota Policy](docs/SECURITY.md)
- [Production Readiness Audit](docs/PRODUCTION_READINESS_AUDIT.md)
- [Final Release Readiness Audit](docs/FINAL_RELEASE_READINESS.md)
- [Dependency Audit](docs/DEPENDENCY_AUDIT.md)
- [Changelog](docs/CHANGELOG.md)
- [Design System](DESIGN_SYSTEM.md)
- [Android Release Checklist](docs/android-release.md)

---

## Permissions & Privacy

| Permission / Service | Why It Is Used |
|---|---|
| `CAMERA` | Scanning timetable photos (OCR) and QR codes |
| System Photo Picker | Single-image selection only — **no** `READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE` requested |
| `POST_NOTIFICATIONS` & `SCHEDULE_EXACT_ALARM` | Class, attendance, and task reminders |
| `USE_BIOMETRIC` | Optional app lock |
| `INTERNET` & `ACCESS_NETWORK_STATE` | Cloud sync, Firebase Auth/FCM/Crashlytics, updates, and ads |
| `REQUEST_INSTALL_PACKAGES` | Optional in-app APK updates (sideload distribution) |
| **Advertising & Diagnostics** | Google Mobile Ads (AdMob), Unity Ads, and Firebase Crashlytics |

All attendance data is stored locally on-device first and syncs only to the signed-in user's private Firestore path.

---

## Contributing

1. Fork the repository and create a feature branch.
2. Keep changes focused and preserve existing attendance calculation rules and backward data compatibility.
3. Run `dart tool/generate_isar.dart --check`, `dart format --output=none --set-exit-if-changed lib test`, `dart analyze lib test tool/generate_isar.dart tool/check_firebase.dart`, and `flutter test` before opening a pull request.

---

## License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.

---

<div align="center">
  Built by <a href="https://github.com/Lalitjindal-code">Lalit Jindal</a>
</div>
