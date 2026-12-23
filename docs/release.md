# Releasing FitVoice

App ID on both platforms: `com.sajid.fitvoice`. It cannot change once the app is published.
Builds to testers through GitHub Actions are in `docs/DEPLOY.md`.

## Secret files

None of these is ever committed. Each is ignored by git (check with `git check-ignore <path>`).

| File | What it is | Ignored by |
|---|---|---|
| `android/app/release.keystore` | The upload key, alias `upload` | `**/*.keystore` |
| `android/key.properties` | Its passwords, alias and file name | `key.properties` |
| `android/app/google-services.json` | Firebase settings for Android. Optional: with it, workouts are backed up to Firestore | `google-services.json` |
| `ios/Runner/GoogleService-Info.plist` | Firebase settings for iOS | `GoogleService-Info.plist` |

`android/key.properties`:

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=release.keystore
```

`storeFile` is read relative to `android/app/`. Without this file a release build is signed with the debug key so
that anyone can build it. **Never upload a debug-signed build.** The deploy workflow refuses one.

## BACKUP WARNING

Keep `release.keystore`, both passwords and the alias in a password manager or other encrypted storage, outside
the project. If the upload key is lost, the app cannot be updated: with Play App Signing, only after Google
approves a key reset, which takes days. Without Play App Signing, never. The copy in the GitHub secret
`ANDROID_KEYSTORE_BASE64` is not a backup, because a secret cannot be read back.

Certificate of the current key: `CN=Sajid`, SHA-256
`A7:3C:9E:AB:E6:95:CC:AC:D6:A9:49:A3:F5:BD:56:5A:2E:08:6D:8D:8C:73:93:1E:7A:35:73:98:2E:D6:39:97`.

## Version

`pubspec.yaml` has `version: X.Y.Z+N`. `X.Y.Z` is what people see. `N` is the versionCode, and **it must go up on
every upload**: Play refuses a number it has seen. A phone also refuses to install a lower one over a higher one.
CI sets `N` to the run number. Locally, raise it in `pubspec.yaml` or pass `--build-number`.

## Build and check

```bash
flutter clean
flutter pub get
dart run build_runner build
flutter build appbundle --release
flutter build apk --release
```

| Output | For |
|---|---|
| `build/app/outputs/bundle/release/app-release.aab` | Play Store |
| `build/app/outputs/flutter-apk/app-release.apk` | Installing directly |
| `build/app/outputs/mapping/release/mapping.txt` | Upload with the AAB: it makes release crash reports readable |

Check the signature. It must say `CN=Sajid`, never `CN=Android Debug`:

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
"$ANDROID_HOME"/build-tools/<version>/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

`keytool` shows nothing for the APK: with minSdk 24 it carries only the v2 signature, which only `apksigner` reads.

Don't run another `flutter` command (`test`, `run`, `pub get`) in the same folder while a release build runs.
Those commands rewrite the plugin list with test-only plugins. The build then fails with
`package dev.flutter.plugins.integration_test does not exist`. Build again once the other command has finished.

## Shrinking (R8)

Release builds are shrunk. Keep rules are in `android/app/proguard-rules.pro`. A missing rule shows only when the
app runs. Before uploading a build after adding a plugin or changing those rules, try these on a phone:

- voice commands during a workout
- a purchase screen
- a scheduled reminder after restarting the phone
- a tracked walk
- the home screen widget

If a build fails with `Missing class ...`, copy the lines R8 suggests in
`build/app/outputs/mapping/release/missing_rules.txt` into `proguard-rules.pro`.

## Play Console, first upload

1. Create the app with the package name `com.sajid.fitvoice`.
2. Opt in to Play App Signing. Google keeps the signing key; `release.keystore` becomes the upload key.
3. Upload the AAB and `mapping.txt` to Internal testing.
4. Then create the subscriptions and in-app products. Play allows that only after the first upload. Use the
   same product IDs in RevenueCat.
5. Add the privacy policy URL and fill in the Data safety form. Microphone, location during a tracked walk,
   camera for pulse, and activity are used on the phone. Workouts go to Firestore only if
   `google-services.json` is set.

Sign-in uses Firebase anonymous and email accounts only, with no Google Sign-In, so no SHA fingerprint has to be
registered in Firebase. If Google Sign-In is ever added, register the upload key's SHA-1 and SHA-256, plus the
**App signing key** SHA from Play Console > Setup > App integrity.

## iOS

Signing is set in Xcode, not in this repository:

1. Open `ios/Runner.xcworkspace` in Xcode, select the Runner target, then Signing & Capabilities.
2. Choose your Team, check the Bundle ID is `com.sajid.fitvoice`, and turn on Automatically manage signing.
3. Add the capabilities the app uses: In-App Purchase, and Push Notifications once Firebase messaging is set
   up. `Info.plist` has no background modes yet. Voice cues with the screen locked would need Background
   Modes > Audio, which Apple reviews.
4. Create the app in App Store Connect with the same Bundle ID.
5. Run `flutter build ipa --release`, then upload with Xcode Organizer or Transporter.

The iOS build has never been run, so expect the first one to need fixes.
