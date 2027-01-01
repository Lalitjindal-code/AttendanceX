# Attendify — Security & Backup Quota Policy

> **Last Updated:** 2026-12-31
> **Rules File:** `firestore.rules` (local — **not deployed to production without explicit approval**)

---

## 1. Authentication & Isolation Model

- **Per-Account Local Database:** Each signed-in Firebase `uid` gets its own isolated Isar database (`account_<sha256(uid)>`) and scoped `SharedPreferences` namespace. On sign-out or account switch, local notifications are cancelled and the Android home widget is cleared.
- **Role-Based Admin Access:** Admin access is granted exclusively when the Firebase ID token carries `admin == true` **or** `email_verified == true` with `email == 'lalitjindal519@gmail.com'`. Unverified accounts are always denied. `tool/set_admin_claim.js` is prepared (not yet run) to set the `admin: true` custom claim; the verified-email fallback stays until that claim is set and verified.
- **Route Guards:** `GoRouter` redirects unauthenticated users to `/login` and fails closed to `/dashboard` for `/admin/*` routes when `adminAccessProvider` resolves `false` or errors.

---

## 2. Firestore Security Rules Controls

| Collection | Read Access | Write Access | Key Validations |
|---|---|---|---|
| `users/{uid}` | Owner or Admin | Owner only | Strict allow-list (`name`, `email`, `branch`, `semester`, `updatedAt`, `complete`); `name` 1–120 chars; `email` bound to auth token email when present; `branch`/`semester` ≤ 120 chars; `complete` bool; `updatedAt` timestamp. |
| `users/{uid}/backups/latest` | Owner only | Owner only | Exact key allow-list; `uid == auth.uid`; `schema == 2`; SHA-256 `revision`; `count` integer `1..64`; optional `previousRevision` SHA-256 and `previousCount` `1..64`. |
| `users/{uid}/backups/latest/chunks/{part}` | Owner only | Owner only | Strict chunk index `0..63`; exact key `['data']`; `data` bytes `1..524288` (512 KiB); `getAfter()` enforces that `part`'s revision matches committed `latest.revision` and index `< latest.count`. |
| `fcm_devices/{device}` | Denied | Create/update denied (backend-only via `POST /api/devices`, which enforces the per-UID device cap); owner may delete own device | Rules cannot count existing docs, so registration moved server-side (SEC2-02). Deploy order: backend → app → rules. |
| `feedbacks/{id}` | Admin or Owner | Create: Owner; Update: Admin or append-only owner message; Delete: Admin | Exact keys on create; `status == 'new'`; `name` 1–120, `email` 1–254, `message` 1–5000; `imageUrl` null or pinned to Attendify's own Cloudinary cloud (`https://res.cloudinary.com/ygcexv3a/...`); other clouds/hosts rejected; append-only user messages capped at 4000 chars and blocked when `isChatClosed == true`. |
| `schedule_requests/{id}` | Admin or Owner | Create: Owner; Update: Admin or append-only owner message; Delete: Admin | Exact keys on create; `status == 'pending'`; `adminMessage == ''`; `userEmail` bound to auth token email when present; `branch` 1–120, `semester` 1–40; `imageUrl` null or pinned to `https://res.cloudinary.com/ygcexv3a/...`. |
| `global_schedules/{id}` | Signed-in users | Admin only | Read-only catalog for students. |
| `sent_reminders/{id}` | Admin only | Create: Admin only | Immutable broadcast audit log. |

---

## 2a. Recorded Platform Decisions (2026-12-31)

- **Android-only, phone-only:** iOS is not shipped (scaffold untouched); tablet layouts are not supported.
- **No `FLAG_SECURE`:** screenshots/recording allowed by design; optional biometric/PIN app lock is the privacy control.
- **No local DB encryption:** Isar data and local exports rely on Android sandboxing + device encryption + optional app lock.
- **Force-update only for security fixes:** Remote Config `is_update_mandatory` is reserved for security-fix releases.
- **Cloudinary pin:** Firestore rules, the admin image launcher, and the account-deletion destroy call all accept only the `ygcexv3a` cloud.

---

## 3. Cloud Backup Quota Policy

- **Max chunk size:** `512 KiB` (`524,288` bytes)
- **Max chunks per revision (server-enforced):** `64` chunks (indices `0..63`)
- **Max backup size per revision:** `32 MiB` (rules ceiling); client enforces an **`8 MiB` atomic Firestore transaction limit** (16 chunks) and instructs users to export a local `.atfy` file above 8 MiB.
- **Orphan chunk prevention:** `getAfter()` binds every chunk write directly to the active `backups/latest` manifest revision and count in the same atomic transaction.
- **Local auto-backup retention:** `BackupController.createAutoBackup()` retains only the **latest 3** auto-backup `.atfy` files per account database to prevent unbounded device storage growth.
- **Corruption & zip-bomb protection:** Both local `.atfy` and cloud backups verify SHA-256 checksums; GZIP decompression caps output at `32 MiB`.

---

## 4. Serverless Admin Backend (`backend/api/`)

- Protected by `backend/guard.js` (requires verified Firebase ID token with admin authorization).
- `POST /api/remind`: validates `title` (≤ 100 chars), `message` (≤ 2000 bytes), `target` (`all` | `incomplete`), enforces Firestore transaction rate limiting (60s cooldown, 5m duplicate digest block), records `broadcast_audit`, and prunes invalid FCM tokens.
- `GET /api/users`: cursor-paginated (100/page) with strict cursor validation (≤ 128 chars, rejects `/`), returns safe directory fields only.

---

## 5. Secrets & Privacy Hygiene

- Production keystores (`*.jks`, `*.keystore`), `key.properties`, `google-services.json`, `GoogleService-Info.plist`, `serviceAccountKey.json`, and `.env*` are gitignored.
- Android uses the **System Photo Picker** (`CAMERA` permission only; no broad `READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE`).

---

## 6. Verification

To run Firestore security & quota rules checks locally with the Firebase Emulator:

```bash
firebase emulators:exec --only firestore --project demo-attendify "node backend/rules-check.js"
```

> **Verified locally:** The expanded checks in `backend/rules-check.js` must be re-run against the Firestore Emulator after rules changes; do not treat the 2026-12-30 run as covering later rules. Never deploy `firestore.rules` to production without explicit approval.
