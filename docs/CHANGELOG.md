# Changelog

All notable changes to **Attendify** are documented in this file.
Versioning follows [Semantic Versioning](https://semver.org/).

> **Current Version:** `1.2.0+6` (`pubspec.yaml`)

---

## [1.2.0+6] - 2026-12-30

### Security
- Hardened `firestore.rules` with field-level type, string length, email ownership, and timestamp validation across `users`, `feedbacks`, `schedule_requests`, `fcm_devices`, and `backups/latest`.
- Enforced server-side cloud backup chunk quota in `firestore.rules`: chunk index strictly bounded to `0..63` (max 64 chunks × 512 KiB = 32 MiB/revision) and bound to the active manifest revision/count via `getAfter()`. *(Local only — awaiting emulator test & deployment approval.)*
- Extended `backend/rules-check.js` with negative security and backup quota test cases.
- Added `docs/SECURITY.md` and `docs/PRIVACY_POLICY.md` (publication-ready draft with Play Data Safety checklist).

### Fixed
- **Calendar:** Fixed `TableCalendar` `BoxDecoration.lerp` assertion (`A circle cannot have a border radius`) by giving default/weekend/outside/disabled decorations matching rounded shapes; prevented redundant `_onMonthChanged` writes.
- **Android Home Widget:** Replaced forbidden `<View>` tags inside `widget_live_dot.xml` with `@RemoteView`-supported `<ImageView>`; synced widget palette & drawables (`widget_live_core.xml`, `widget_live_pulse.xml`, `widget_preview.xml`) to Ocean Slate / AMOLED tokens; added `updatedAt` stale-weekday reset, larger `Present`/`Absent` tap targets, and `await WidgetService.instance.updateWidget()` in background callback.
- **Backup & Restore:** Restored `isAmoled` and `enabledTaskTypes`, validated `active_profile_id`/`active_semester_id` after restore, refreshed Home Widget after local/cloud restore, and pruned local auto-backups to keep only the latest 3 per account.
- **Cloud Sync:** Added `_ensureUserDirectoryDoc()` so newly registered users appear immediately in the Admin Panel before finishing onboarding; auto-flushed `sync_pending` on network reconnect.
- **Database:** Added atomic cascade delete + widget refresh in `ProfileRepository.deleteProfile()`; added widget refresh in `SemesterRepository.deleteSemester()`.
- **Notifications & FCM:** Added notification tap routing (`Planner` / `Class` / `Attendance`), timezone lookup fallback to UTC, and `FCMService` duplicate listener cancellation guard.
- **Onboarding:** Fixed completed progress bar steps using error-red (`colorScheme.tertiary`) instead of present-green.
- **Native Ad:** Added `mounted` guard before `setState` in `NativeAdWidget.onAdLoaded` and aligned dark template colors.
- **Admin:** Added 20s timeout to broadcast `http.post` in `AdminRemindersScreen`; standardized `FeedbackService` `sendChatMessage`/`closeChatSession` with `Timestamp.now()`, `updatedAt`, and `status: 'resolved'`.
- **Progress Bars:** Removed Material 3 white end-dot/gap seam (`stopIndicatorColor: Colors.transparent`, `trackGap: 0`, solid `HeroHealthCard` arc) and unified progress bar colors to `colorScheme.primary`.

### UI / UX
- Added **Check for updates** button under **Settings → About**.
- Redesigned `UpdateDialog`, `WhatsNewDialog`, `Complete your profile`, `Edit profile`, `Mark exam day`, and unified confirmation dialog headers via shared `appDialogTitle()`.
- Upgraded Splash Screen with editorial tagline (`Track smarter. Stay on target.`), seamless `#0E1116` dark handoff, and adaptive playback speed (`0.3x` first launch, `0.6x` returning launches).
- Polished Dashboard, Subjects, Schedule, Planner, Calendar, More, Analytics, Bunk Simulator, Profile, Settings, Backup, Feedback, College Zone, Support, Auth, and Admin screens.
- Reduced hardcoded `Colors.*` / `fontFamily: 'Inter'` / `ElevatedButton` usages across `lib/` (errata 2026-12-31: not fully removed; token migration continues).

### Dependencies & Docs
- Removed unused `flutter_animate` and `uuid` packages (0 references in `lib/` and `test/`).
- Pinned unconstrained dev dependencies (`riverpod_generator: ^2.3.3`, `custom_lint: ^0.5.11`, `riverpod_lint: ^2.1.1`).
- Organized screenshots under `assets/screenshots/` (kept `landing/screenshot/` intact for website compatibility).
- Added `docs/PRODUCTION_READINESS_AUDIT.md`, `docs/DEPENDENCY_AUDIT.md`, `docs/SECURITY.md`, `docs/PRIVACY_POLICY.md`, and `docs/CHANGELOG.md`.
- Updated `README.md`, `.gitignore`, and added `MIT LICENSE`.

### Breaking Changes
- None. Existing local Isar data, attendance rules (`Medical` = Present, `GT` = Excluded), and Android `applicationId` (`com.lalitjindal.attendify`) remain unchanged.

> Note (2026-12-31): `custom_lint` and `riverpod_lint` were removed in the 2026-12-31 audit round (unused); mentions above are historical.
