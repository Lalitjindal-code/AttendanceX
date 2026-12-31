# Attendify — Dependency Audit

> **Audit Date:** 2026-12-30
> **Source:** `pubspec.yaml` & `pubspec.lock` (verified by searching imports in `lib/` and `test/`).

---

## Changes Applied in Phase 2

| Package | Action | Reason |
|---|---|---|
| `flutter_animate` | **Removed** | 0 imports in `lib/` and 0 references in `test/`. App uses native Flutter animation controllers (`AppDurations`, `Curves.easeOutCubic`, `CustomPainter`). |
| `uuid` | **Removed** | 0 imports in `lib/` and 0 references in `test/`. |
| `riverpod_generator` | **Pinned `any` → `^2.3.3`** | Eliminates unconstrained version resolution; matches `pubspec.lock`. |
| `custom_lint` | **Pinned `any` → `^0.5.11`** | Eliminates unconstrained version resolution; matches `pubspec.lock`. |
| `riverpod_lint` | **Pinned `any` → `^2.1.1`** | Eliminates unconstrained version resolution; matches `pubspec.lock`. |

---

## Kept With Justification (Reviewed)

| Package(s) | Decision | Justification |
|---|---|---|
| `firebase_analytics` | **Removed** | 0 Dart imports in `lib/` or `test/`; removing reduces native Android SDK footprint and simplifies Google Play Data Safety declarations. |
| `dio` + `http` | **Both kept for now** | `http` (4 files) handles lightweight REST/multipart requests (`admin_users_screen`, `admin_reminders_screen`, `feedback_service`, `schedule_request_service`). `dio` (1 file: `update_service.dart`) handles streaming APK downloads with progress callbacks and cancellation. Can be consolidated later if desired. |
| `google_mobile_ads` + `unity_ads_plugin` | **Both kept** | Intentionally managed by `AdNetworkController` for Remote Config ad-network switching/fallback. |
| `rxdart`, `collection`, `crypto`, `intl`, `shimmer`, `qr`, `mobile_scanner`, `google_mlkit_text_recognition`, `connectivity_plus`, `local_auth`, `home_widget`, `pdf`, `printing`, `open_filex`, `permission_handler`, `share_plus`, `showcaseview`, `font_awesome_flutter` | **Kept** | All actively imported and used by core features (or `shimmer` skeleton UI). |

---

## Follow-Up Recommendations

1. ~~Decide whether to remove `firebase_analytics`~~ — done: removed (see table above).
2. Decide whether to consolidate `dio` into `http` (`StreamedResponse`) inside `update_service.dart`.
3. Re-run `flutter pub get`, `dart analyze lib test tool/generate_isar.dart tool/check_firebase.dart`, and `flutter test` after every dependency change.

> Note (2026-12-31): `custom_lint` and `riverpod_lint` were removed in the 2026-12-31 audit round (unused); mentions above are historical.
