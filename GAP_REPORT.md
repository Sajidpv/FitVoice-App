# FitVoice status, 2026-12-22

Built with Flutter 3.50.4: no analyzer errors, all tests pass, including full workouts through
the real screens. **Not yet built as an Android or iOS app, and never run on a phone.** Speech,
microphone, sync and payments need a real device to confirm.

Payments: RevenueCat is kept but inactive. Without `REVENUECAT_API_KEY` nothing is locked, so a
paid release must be built with the key.

## Written
Onboarding, plans list, plan builder, workout (voice, timer, reps logging, supersets, resume),
summary, history, paywall, two-way sync, security rules, bundled catalog (4 plans, 10 exercises).

Also: timed quick workouts, workout preview, equipment and hidden exercises, coach and rest
settings, voice logging, CSV export, subscription link, four-tab navigation.

## Not written
Notifications, analytics and crash reporting, pounds, account deletion, user-made exercises,
progress charts and body metrics, video downloads, Health sync, sign-up screen for linking an
account, onboarding-to-history integration test. The store text in `store/` already advertises
some of these; do not submit it until they exist.

## Only the owner can provide
Firebase project (`flutterfire configure`), RevenueCat keys and products, exercise videos,
app icon and splash art, signing keys, store accounts.

## Update 2026-12-23
Built: profile and personal plan, health/women/men plans (57 exercises, 19 plans), reminders, app icon, continuous on-phone voice commands, optional owner-voice check, starting workouts by voice.
Still open: push needs a Firebase project; no exercise videos; voice engine measured on synthetic voices only, never on a phone; plan content not reviewed by a clinician.

Also built 2026-12-23: all-day step counting (Android), tracked walks and runs, weekly summary and insights, weight log, to-do list. Not built: iOS step counting, GPS routes, heart rate, sleep, calories.

Also built 2026-12-23: taught voice, food and water diary, day view, two Android home screen widgets, double back to close. Not built: GPS routes, camera heart rate, sleep, rep counting, iOS widgets.

Also built 2026-12-23 (0.4.0): exercise animations, GPS routes, sleep estimate, camera heart rate, pocket rep counting, voice practice. None of the sensors has been checked on a phone.

Also built 2026-12-23 (0.4.1): website, street map with saved tiles, three offset voice listeners. The website was tested in Chromium on Apache only, not Safari, Firefox or LiteSpeed; map tiles were tested with stand-ins.

Also built 2026-12-23 (0.4.2): timer sounds, realistic animations, pelvic floor, postnatal and other plans with details for everything, several goals, several workout times with their own reminder sound, longer progress view, rank and muscle map. Not tested on a phone: reminders and their sound, timer sounds over music, speed of the realistic figures. Health texts have not been reviewed by a clinician. There is no pregnancy plan. The points, ranks and muscle levels are the app's own thresholds.
