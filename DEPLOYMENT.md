# Attendify release checklist

> This is the single living release checklist. Older audit/readiness documents under `docs/` are historical snapshots; where they conflict with this file or the code, this file and the code win.

1. Back up Firestore and compare existing production rules with firestore.rules. Test owner, other user, signed-out and administrator access in a Firebase emulator before publishing rules. No live environment is changed by this patch.
2. Assign the boolean custom claim admin to verified operator UIDs through a trusted Firebase Admin environment. Preserve existing claims. Ask operators to sign in again. Never identify administrators by email alone.
3. Deploy backend as its own Vercel project with the existing FIREBASE_SERVICE_ACCOUNT secret. Do not commit a key. Run npm ci and npm test from backend. Confirm missing identity returns 401 and non-admin returns 403. Verify the app host before rollout.
4. Roll out the updated app before resuming reminders. Only fcm_devices registrations from updated clients are used. Older tokens are excluded deliberately. Review broadcast_audit entries left in started state before retrying a partially completed job. Large campaigns may require a durable background worker.
5. Preserve existing cloud backups during rollout. Check a restore on a separate installation. Version 2 uses hashed chunks with a conservative 8 MiB transaction cap. Schedule maintenance to retire unreferenced chunks after the recovery window. Never remove a current revision. Users switching devices should restore before editing. Signed-out legacy data remains unassigned to avoid handing it to a different login.
6. Restrict Cloudinary upload presets by file type, byte limit, allowed folders and retention. Plan a signed upload proxy and authenticated delivery for private attachments. The client-side limit alone cannot enforce those controls.
7. Configure the protected android-release GitHub environment with base64 values GOOGLE_SERVICES_JSON_BASE64, ANDROID_KEYSTORE_BASE64 and ANDROID_KEY_PROPERTIES_BASE64. In decoded properties use storeFile=release.jks. Keep credentials outside Git. Validate iOS on a macOS runner.
8. Review calendar and settings goldens on Linux. Generate candidate baselines with flutter test --update-goldens test/widget on the pinned SDK and review images before committing. CI renders candidates only if there are no committed baselines. After approval it compares the committed images.
9. Before production approval, test offline sign-out and account change, local and cloud restore, alarm cancellation, multiple phones, legacy migration and FCM refresh on devices. Export a private copy before replacing local data. Local exports and recovery files are not encrypted by the app.

Run owner isolation checks locally from the project root with firebase emulators:exec --only firestore --project demo-attendify "node backend/rules-check.js". The script refuses non-loopback targets.

10. Before any release: confirm GitHub CI is green on the merge commit (including golden compare), deploy Firestore rules and the backend, set Remote Config `latest_apk_sha256` to the release APK SHA-256, complete a phone end-to-end pass (sign-in, marking, backup/restore, notifications, account deletion on a staging account), and only then publish a GitHub Release.
