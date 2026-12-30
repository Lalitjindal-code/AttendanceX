# Attendify — Privacy Policy (Publication-Ready Draft)

> **Effective Date:** `[INSERT EFFECTIVE DATE]`
> **Last Updated:** 2026-12-30
> **Legal Entity / Publisher:** `[INSERT LEGAL ENTITY OR DEVELOPER NAME]`
> **Contact Email:** `[INSERT CONTACT EMAIL]`
> **Website:** `[INSERT WEBSITE URL]`

*This draft reflects the actual SDKs, permissions, and data flows verified in the Attendify repository (`pubspec.yaml`, `AndroidManifest.xml`, `firestore.rules`, and `lib/services/`). Replace all bracketed placeholders before publishing.*

---

## 1. Overview

Attendify ("the App") is an offline-first attendance tracker, timetable manager, and academic planner for college students. Your academic records are stored locally on your device first and synced to your private cloud account only when you sign in.

---

## 2. Information We Collect & Process

| Category | Data | Purpose | Where Stored |
|---|---|---|---|
| **Account Information** | Email address, display name, profile photo URL, Firebase UID | Authentication, account isolation, profile display, password reset | Firebase Authentication & Cloud Firestore (`users/{uid}`) |
| **Academic & Attendance Data** | Profile name/branch/semester, subjects, faculty names/notes, weekly timetable, attendance records/history, planner tasks, settings | Core app functionality, analytics, safe-bunk calculations, cloud sync & restore | Local Isar database (per-account isolated) & Cloud Firestore (`users/{uid}/backups/latest`) |
| **Push Notification Token** | Firebase Cloud Messaging (FCM) device registration token | Delivering admin announcements/reminders | Cloud Firestore (`fcm_devices/{device}`) |
| **Support & Feedback Submissions** | Name, email, message, branch/semester (for timetable requests), optional attached screenshots/timetable images | Responding to support chats, feedback, and timetable upload requests | Cloud Firestore (`feedbacks`, `schedule_requests`) & Cloudinary (image hosting) |
| **Diagnostics & Crash Data** | Crash stack traces, device/OS metadata | Detecting and fixing app crashes | Firebase Crashlytics |
| **Advertising Identifiers & Signals** | Device ad ID, approximate IP/region, ad interaction events (for non-admin, non-ad-free users) | Serving banner, interstitial, rewarded, and native ads; consent management (UMP) | Google Mobile Ads (AdMob) & Unity Ads |
| **On-Device OCR Images** | Selected timetable photo | Parsing class schedules locally | Processed **on-device** by Google ML Kit Text Recognition; not uploaded to our servers unless you submit a timetable request |

---

## 3. Permissions Used

- **`CAMERA`**: Used solely when scanning timetable photos (OCR) or QR codes.
- **`POST_NOTIFICATIONS` / `SCHEDULE_EXACT_ALARM` / `RECEIVE_BOOT_COMPLETED` / `VIBRATE`**: Used for class reminders, daily missed-attendance checks, task deadline alerts, and home screen widget schedule updates.
- **`USE_BIOMETRIC` / `USE_FINGERPRINT`**: Used for optional local app lock.
- **`INTERNET` / `ACCESS_NETWORK_STATE`**: Used for Firebase Auth, Firestore sync, remote config updates, ads, and support submissions.
- **`REQUEST_INSTALL_PACKAGES`**: Used only when you choose to install an in-app APK update from outside an app store.
- **No Broad Gallery Access:** Attendify does **not** request `READ_MEDIA_IMAGES` or `READ_EXTERNAL_STORAGE`. Gallery selection uses the Android System Photo Picker, granting access only to the single image you select.

---

## 4. Third-Party Service Providers

- **Google Firebase** (Authentication, Cloud Firestore, Cloud Messaging, Remote Config, Crashlytics, Analytics SDK if bundled)
- **Google Sign-In**
- **Google Mobile Ads (AdMob) & UMP Consent SDK**
- **Unity Ads**
- **Google ML Kit Text Recognition** (on-device OCR)
- **Cloudinary** (stores optional feedback screenshots and timetable request images uploaded by users; capped at 5 MB)
- **Vercel** (hosts the admin backend API and landing page)

---

## 5. Data Retention & Backup Policy

- **Local data** remains on your device until you clear app storage, uninstall Attendify, or delete records inside the app.
- **Local auto-backups** retain only the **latest 3** `.atfy` files per account database.
- **Cloud backups** store the active revision and up to one previous generation (`<= 64` chunks × 512 KiB max).
- **Support tickets & feedback** are retained in Firestore until resolved/deleted by an administrator.

---

## 6. Account Deletion & User Rights

You may:
- Export a readable copy of your data anytime via **Storage & Backup → Export JSON** or **Create backup (.atfy)**.
- Sign out anytime (which unlinks your FCM token, clears local notifications, and resets the home widget).
- Request deletion of your account and associated cloud data by contacting **`[INSERT CONTACT EMAIL]`**. *(Note: an in-app self-service account deletion flow is recommended before Google Play submission.)*

---

## 7. Security Practices

- Per-account isolated local Isar databases (`account_<sha256(uid)>`).
- Role-based Firestore security rules enforcing owner-only access, field validation, and backup chunk quotas.
- SHA-256 checksum verification for both local and cloud backups.
- TLS/HTTPS for all network requests.

---

## 8. Google Play Data Safety Checklist

Before submitting to Google Play, verify and declare the following accurately in Play Console:

- [ ] **Personal info:** Name, Email address, User IDs (collected for app functionality, account management; encrypted in transit)
- [ ] **Photos and videos:** Optional user-submitted screenshots/timetable images (collected only if user submits feedback or timetable request via Cloudinary)
- [ ] **App info and performance:** Crash logs & diagnostics (Firebase Crashlytics)
- [ ] **Device or other IDs:** Advertising ID & FCM token (for advertising & notifications)
- [ ] **Data deletion mechanism:** Publish an external account-deletion request URL **and** confirm in-app deletion path per Google Play policy
- [ ] **Privacy Policy URL:** Replace the external `freeprivacypolicy.com` URL in `settings_screen.dart` with your hosted version of this policy once placeholders are filled
- [ ] **Ads declaration:** Mark app as **Contains ads** (AdMob + Unity Ads)
- [ ] **Verify `firebase_analytics`:** Confirm whether to keep or remove `firebase_analytics` from `pubspec.yaml` before finalizing Data Safety answers
