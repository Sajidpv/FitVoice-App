# Deploying with GitHub Actions

`.github/workflows/deploy.yaml`: Actions > Deploy to Firebase > Run workflow. Pushing a tag that matches the
version in `pubspec.yaml` (`git tag v0.4.5 && git push origin v0.4.5`) sends Android to the `testers` group too;
a tag that doesn't match stops the run. Every run tests first; if a test fails, nothing is sent. The run's
artifacts also hold the Play Store AAB and the R8 `mapping.txt`.

| Choice | Goes to |
|---|---|
| android | App Distribution, arm64. The 32-bit APK is under the run's artifacts. |
| web | Firebase Hosting. The Apache version, with `.htaccess`, is under the run's artifacts. |
| ios | App Distribution. Never run yet: see below. |

## Once, in the Firebase console

1. Create a project, or use one you have.
2. Add an Android app with the package name `com.sajid.fitvoice`. Copy its App ID.
3. App Distribution: press Get started, then make tester groups with the aliases `testers` and `release`.
4. Hosting: press Get started (for the website).
5. Google Cloud console > IAM > Service accounts: create one with the roles Firebase App Distribution Admin and
   Firebase Hosting Admin. Under Keys, add a JSON key and download it.

## Once, on your computer

    gh auth login
    bash scripts/setup_deploy.sh ~/Downloads/service-account.json 1:123:android:abc

First make the release key and `android/key.properties` (see `docs/release.md`). The script reads them, checks
the password opens the key, and sets these secrets. It never makes a key itself. They can also be added by hand
under Settings > Secrets and variables > Actions.

| Secret | What it is |
|---|---|
| `FIREBASE_SERVICE_ACCOUNT` | The whole JSON file, as it is |
| `FIREBASE_ANDROID_APP_ID` | `1:...:android:...` |
| `ANDROID_KEYSTORE_BASE64` | The keystore, in base64 |
| `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS` | Its passwords and alias |

Keep the keystore. Test APKs before this were signed with another key, so uninstall those once; that deletes the
history on that phone.

## Optional: cloud backup

`ANDROID_GOOGLE_SERVICES_JSON_BASE64` (google-services.json in base64) changes what the app does: it signs in
anonymously and backs up plans, workouts and sets to Firestore. Health answers, weight, walks, food and the voice
stay on the phone. Before setting it, turn on Anonymous sign-in, create the Firestore database, and give the
service account the Firebase Admin role: the run puts `firestore.rules` live before it builds. Say so in the
privacy policy too.

## iOS

Needs a paid Apple developer account and an ad hoc profile for `com.sajid.fitvoice`; a profile for another app
is refused. Secrets: `IOS_DIST_CERT_BASE64`, `IOS_DIST_CERT_PASSWORD`, `IOS_PROVISION_PROFILE_BASE64`,
`FIREBASE_IOS_APP_ID`. The iOS app has never been built, so expect the first run to need fixes.

## Hosting

`firebase.json` does there what `web/.htaccess` does on Apache; `test/web_routes_test.dart` checks both. A browser
keeps workouts per address, so choose one address and stay with it.
