# Attendify Android release checks

Run from the repository root with the Flutter version pinned in .github/workflows/ci.yml. Keep the production keystore, key.properties and google-services.json out of Git. Local verification never needs store credentials.

## Build and verify on Windows

```powershell
flutter pub get --enforce-lockfile
dart tool/generate_isar.dart --check
dart tool/check_firebase.dart
dart format --output=none --set-exit-if-changed lib test tool/generate_isar.dart
dart analyze lib test tool/generate_isar.dart
flutter test --no-pub
Push-Location backend
npm ci --ignore-scripts
npm test
Pop-Location
$env:ORG_GRADLE_PROJECT_attendifyLocalVerification = 'true'
flutter build appbundle --release
flutter build apk --release
./tool/verify_release.ps1
```

Stop on a failed command. Run Flutter tests and release builds sequentially so Android plugin registration stays in sync with the build mode. The local Gradle flag skips Crashlytics upload tasks for verification. CI uses its protected release environment. Never distribute a stale artifact left over from a failed build. The verification script checks the installed SDK build tools, APK identity and version, APK and bundle signatures, matching signers, APK ZIP alignment and 64-bit ELF load segments. Keep checksums and the matching R8 mapping.txt with each candidate.

## Database changes

The app and schema generator pin the same Isar Community release. The schema tool copies models and enums into a temporary Dart package because the Flutter project's Riverpod generator uses a different source_gen major. Run dart tool/generate_isar.dart after changing a collection, review the generated files and run the check again. Run the Isar generator after the root build_runner command. Keep both lockfiles under version control.

## Before rollout

- Confirm the package, signing certificate and next version code against the intended store track. A local signature match alone cannot establish update continuity with a published app.
- Use a test account to upgrade a previously installed build with existing subjects, attendance, history, tasks and reminders. Check record counts, dates, absences, goals, account switching, backup export and restore. Never test downgrade on the only copy of a database.
- Cold-start offline and online. Test the recovery button after an initialization failure. Verify app lock before showing private data.
- Test on a 16 KB Android device or emulator and a 4 KB device. Verify the page size with adb shell getconf PAGE_SIZE. Check home widget taps, app restart, camera denial, photo import, QR sharing and notification scheduling after a reboot.
- Check the distribution channel's update flow, including a cancelled installer, disabled permissions, bad URL and backup failure. Review the channel's update policy before enabling an APK link in Remote Config.
- Profile splash, dashboard, swipes and card motion in Flutter profile mode on a physical device. Check large text, reduced motion and dark mode. Confirm crash reporting with an internal test build.
- Keep rollout paused on data loss, login loops or startup crashes. Retain the previous source and prepare a forward fix with a higher build number if needed.

