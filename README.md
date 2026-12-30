<div align="center">

# Attendify

**Offline-first attendance tracker, timetable manager, and academic planner for college students.**

[![Flutter CI](https://github.com/Lalitjindal-code/AttendanceX/actions/workflows/ci.yml/badge.svg)](https://github.com/Lalitjindal-code/AttendanceX/actions/workflows/ci.yml)
[![Flutter](https://img.shields.io/badge/Flutter-3.19+-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)
[![Dart](https://img.shields.io/badge/Dart-3.3+-0175C2?logo=dart&logoColor=white)](https://dart.dev/)
[![Release](https://img.shields.io/badge/Release-v1.1.2-0F6E7A)](https://github.com/Lalitjindal-code/AttendanceX/releases/tag/v1.1.2)
[![License: MIT](https://img.shields.io/badge/License-MIT-0F6E7A.svg)](LICENSE)

[Live Landing Page](https://attendify-official.vercel.app) · [Download Latest APK](https://github.com/Lalitjindal-code/AttendanceX/releases/tag/v1.1.2) · [Report a Bug](https://github.com/Lalitjindal-code/AttendanceX/issues)

</div>

---

<div align="center">
  <img src="assets/screenshots/dashboard.jpg" width="210" alt="Attendify Dashboard" />
  <img src="assets/screenshots/analytics.jpg" width="210" alt="Attendify Analytics" />
  <img src="assets/screenshots/calendar.jpg" width="210" alt="Attendify Calendar" />
  <img src="assets/screenshots/bunk-simulator.jpg" width="210" alt="Attendify Bunk Simulator" />
</div>

---

## Overview

Attendify helps college students stay on top of attendance goals without spreadsheets or guesswork. Built with **Flutter**, **Riverpod**, **Isar NoSQL**, and **Firebase**, it combines fast local-first persistence with per-account cloud sync, an Android home screen widget, OCR/QR timetable imports, and detailed analytics.

---

## Key Features

- **Smart Dashboard**: Real-time breakdown of today's classes, swipe-to-mark attendance with undo, overall attendance ring, live/upcoming class focus, and quick period stats (`Today`, `This week`, `This month`).
- **Attendance Engine & Bunk Simulator**:
  - Uses scaled integer math for exact goal boundaries (`75%`, `80%`, `100%`, etc.).
  - Calculates safe bunks available or consecutive classes needed to recover.
  - Supports **Medical** (counts as Present), **GT / Duty Leave**, **Holiday**, and **Exam** day tracking.
  - Interactive **Classes** and **Leave Dates** simulator previews projected attendance before taking leave.
- **Subjects & Timetable**:
  - Subject cards with per-subject attendance goals, credits, exclusion toggles, and full attendance history.
  - Weekly schedule with conflict validation, **OCR photo import**, **QR code share/scan**, and **College Zone** presets.
- **Calendar & Academic Planner**:
  - Smooth month/week/2-week calendar with attendance markers, manual attendance, and bulk **Mark Day** controls.
  - Task & deadline planner with filters, priority badges, and reminders.
- **Analytics & PDF Export**:
  - Trend overview, activity heatmap, subject comparisons, and brief or detailed **PDF attendance reports**.
- **Android Home Screen Widget (Jetpack Glance)**:
  - Live/upcoming class preview, overall attendance pill, and quick **Present / Absent** marking directly from the home screen.
  - Synced to Light, Dark, and AMOLED themes with automatic stale-day rollover protection.
- **Cloud Sync, Backup & Security**:
  - Per-account isolated Isar databases (`account_<sha256>`) with Firebase Auth (Email/Password & Google Sign-In).
  - Chunked SHA-256 verified Firestore cloud sync with conflict detection and reconnect auto-flush.
  - Local `.atfy` (GZIP + SHA-256 checksum) and readable `.json` export/import with transactional rollback and automatic pruning (keeps the latest 3 auto-backups per account).
  - Optional app lock via device biometrics/PIN.
- **Notifications & Admin Tools**:
  - Local class, missed-attendance, and deadline reminders with deep-link tap routing.
  - Rate-limited FCM broadcast backend (`backend/api/remind.js`) and paginated user directory (`backend/api/users.js`), enforced by Firestore security rules.

---

## Tech Stack

| Layer | Technology |
|---|---|
| **App Framework** | Flutter (Material 3, Dart 3.3+) |
| **State & Routing** | Riverpod (`flutter_riverpod`, `riverpod_annotation`), GoRouter |
| **Local Database** | Isar (`isar_community`) — 7 collections, offline-first |
| **Cloud & Auth** | Firebase Auth, Cloud Firestore, Firebase Messaging, Remote Config |
| **Android Widget** | Kotlin, Jetpack Glance, AlarmManager |
| **Backend API** | Node.js serverless functions (`backend/api/`) on Vercel |
| **CI/CD** | GitHub Actions (`dart format`, `dart analyze`, unit/widget tests, release APK) |

---

## Project Structure

```text
attendify/
├── android/app/src/main/kotlin/.../widget/   # Jetpack Glance home widget & scheduler
├── backend/api/                              # Serverless admin endpoints (remind, users)
├── landing/                                  # Marketing landing page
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
├── test/                                     # 228+ unit, widget, and golden tests
└── firestore.rules                           # Role-based Firestore security rules
```

---

## Getting Started

### Prerequisites

- [Flutter SDK](https://flutter.dev/docs/get-started/install) `>= 3.19`
- Dart SDK `>= 3.3`
- Android Studio / VS Code with Android SDK (for widget & device builds)
- Firebase project configured with `google-services.json` (Android) / `GoogleService-Info.plist` (iOS)

### Setup

```bash
# 1. Clone the repository
git clone https://github.com/Lalitjindal-code/AttendanceX.git
cd AttendanceX

# 2. Install dependencies
flutter pub get

# 3. Generate code (Riverpod & Isar)
dart run build_runner build --delete-conflicting-outputs
dart tool/generate_isar.dart

# 4. Run on a connected device
flutter run
```

---

## Testing & Quality

```bash
# Format check
dart format --output=none --set-exit-if-changed lib test

# Static analysis
dart analyze lib

# Run all unit & widget tests
flutter test
```

Latest verified local test counts:
- **Flutter Tests (`flutter test` — unit, widget & goldens):** 231 passed, 0 failed, 0 skipped (229 passed in full suite run + both failures fixed & re-verified: `notification_provider_test.dart` and `calendar_screen_test.dart`)
- **Backend Tests (`backend/` `npm test`):** 7 passed, 0 failed, 0 skipped
- **Static Analysis (`dart analyze lib`):** 0 issues
- **Firestore Rules Emulator (`backend/rules-check.js`):** Pending local emulator repair (`firebase-tools` global module missing)

---

## Documentation

- [Production Readiness Audit](docs/PRODUCTION_READINESS_AUDIT.md)
- [Security & Backup Quota Policy](docs/SECURITY.md)
- [Privacy Policy (Draft) & Play Data Safety Checklist](docs/PRIVACY_POLICY.md)
- [Dependency Audit](docs/DEPENDENCY_AUDIT.md)
- [Changelog](docs/CHANGELOG.md)
- [Design System](DESIGN_SYSTEM.md)
- [Android Release Checklist](docs/android-release.md)

---

## Contributing

1. Fork the repository and create a feature branch.
2. Keep changes focused and preserve existing attendance calculation rules and backward data compatibility.
3. Run `dart format --output=none --set-exit-if-changed lib test`, `dart analyze lib`, and `flutter test` before opening a pull request.

---

## Privacy & Permissions

- **Camera**: Used only when scanning timetable photos (OCR) or QR codes.
- **Gallery**: Uses the **Android System Photo Picker** — Attendify does **not** request broad gallery permissions (`READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE`) and only accesses the single image the user selects.
- **Data Ownership**: All attendance data lives locally on-device first and syncs only to the signed-in user's private Firestore path.

---

## License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.

---

<div align="center">
  Built with care by <a href="https://github.com/Lalitjindal-code">Lalit Jindal</a>
</div>
