# CLAUDE.md — FitVoice

Hands-free workout app (Flutter). Offline-first; voice cues + voice commands during
workouts. This file is your operating manual — read it before touching code.

> Companion docs: `GAP_REPORT.md` (what's done/missing/ungeneratable),
> `docs/ARCHITECTURE.md` (patterns + examples), `docs/TASKS.md` (prioritised backlog),
> and nested `CLAUDE.md` files under `lib/core/sync/` and `lib/features/active_workout/`
> for the two subsystems with the subtlest invariants.

---

## 0. Honesty contract (do not violate)

- **Never** write `// TODO: implement` (or an empty body) and call a task done.
- **Never** claim something compiles/passes without pasting the real command output.
- The code here was largely **hand-written and statically checked, not compiled.**
  Treat the analyzer and `build_runner` as the source of truth, not prose claims.
- If two pieces of code conflict (names, signatures), reconcile them and **say which
  you changed and why** in your summary.

---

## 1. Build & verify (run in this order)

Status 2026-12-22, Flutter 3.50.4: code generation, analysis (no errors) and all tests pass,
including whole workouts driven through the real screens (`test/app/`). The Android debug and
release APKs build (release is shrunk with R8 and signed with the upload key, see `docs/release.md`) but
have not been run on a device. The iOS
build has not been run yet.

```bash
python3 tool/bootstrap_platforms.py    # flutter create + permissions, minSdk, Info.plist
python3 tool/build_icons.py            # app icon, splash, notification icon
python3 tool/build_catalog.py          # exercises, plans and their safety traits
flutter pub get
dart run build_runner build            # MUST run before analyze
flutter analyze
flutter test --exclude-tags golden     # needs libsqlite3-dev on Linux
flutter build apk --debug
```

`.github/workflows/ci.yaml` runs the same steps and uploads the logs and APK.

The app starts without Firebase or RevenueCat: `main.dart` does local work first,
then tries each service and logs the ones that are off. Keep it that way. Run
`flutterfire configure` to switch cloud sync on.

Packages for unbuilt features (charts, notifications, health, analytics, video
cache) were removed from `pubspec.yaml`. Add each back with its feature.

**Codegen-first rule:** 15 files use `part '*.freezed.dart'` and DI needs
`injection.config.dart`. Until `build_runner` generates them, half the tree is red —
that's expected, not a bug. Always regenerate after editing any `@freezed` /
`@injectable` / drift table / DAO.

Pass the RevenueCat key at run time: `--dart-define=REVENUECAT_API_KEY=...`.

---

## 2. Non-negotiable architecture rules

1. **Layering:** `lib/core/**` (shared) + `lib/features/<feature>/{domain,data,presentation}`.
   `domain` is pure Dart (entities, repo *interfaces*, pure services). `data` implements
   repos over drift/Firestore/Dio. `presentation` is BLoC/Cubit + Widgets.
2. **MVVM via BLoC/Cubit** (flutter_bloc). The Cubit/Bloc is the view-model. Views are
   `StatelessWidget` + `BlocBuilder`/`BlocConsumer`. Private `StatefulWidget`s are allowed
   **only** for lifecycle (wakelock, controllers, `GlobalKey`, listeners).
3. **DI = GetIt + injectable.** `@injectable` for blocs/cubits, `@LazySingleton(as: Iface)`
   for services/repos, `@module` (`register_module.dart`) for third-party singletons
   (Connectivity, AppDatabase, Dio, FlutterSecureStorage), `@disposeMethod` for cleanup.
   Resolve with `getIt<T>()`. Never `new` a dependency a screen needs.
4. **drift is the offline source of truth.** All reads the UI shows come from drift
   streams; the network only *feeds* drift. Firestore SDK is for Firebase data only.
   **Dio is for the CDN / non-Firebase HTTP only** (`TDD §7`).
5. **Entitlement is read ONLY via the injected `EntitlementService`.** Never pass
   `isPremium` as a parameter through repos/blocs/widgets.
6. **Synced tables use client-generated UUIDs + soft-delete tombstones** (`deleted`,
   `updatedAt`, `syncStatus`). Never hard-delete a synced row from app code.
7. **freezed 3.0:** sealed/union → `@freezed sealed class X with _$X`; data class →
   `@freezed abstract class X with _$X` + `const X._();`.
8. Every deliverable must compile after codegen. Add tests for any pure logic you write.

---

## 3. Repo map (where things live)

```
lib/core/
  di/            injection.dart (getIt, configureDependencies), register_module.dart (@module)
  error/         failures.dart (sealed Failure), error_mapper.dart
  utils/         result.dart (sealed Result<T> Ok/Err; isOk/fold/...), levenshtein, asset_reader
  services/      clock_service, connectivity_service, ticker_service, entitlement_service
  database/      app_database.dart (@DriftDatabase), tables.dart, daos/*, seed/
  entitlements/  purchases_gateway (RevenueCat boundary), entitlement_cache (secure storage)
  sync/          sync_engine, sync_remote, merge_resolver, sync_outbox, sync_scheduler  [see nested CLAUDE.md]
  auth/          auth_service (anon + credential linking)
  theme/         app_theme
lib/features/
  workout_plans/   catalog + custom plans; plan_repository(_impl); plan builder (presentation/builder)
  active_workout/  timer engine, voice, session logging, screens  [see nested CLAUDE.md]
  history/         history + session detail + heatmap
  paywall/         paywall service/cubit/screen + PremiumGate + premiumRouteRedirect
  onboarding/      quiz + plan_recommender
  home/, voice_timer/
lib/app.dart, lib/router.dart, lib/main.dart
firestore.rules, firebase.json, store/store_metadata.md, assets/seed/catalog_seed.json
```

---

## 4. Conventions that bite if ignored

- **Drift↔domain name collision:** drift generates `Plan`, `PlanItem`, `Exercise`,
  `SchemeType` row classes that clash with domain classes of the same name. In the data
  layer, import the db `as db` (or `as ddb`) and keep domain types unprefixed. The domain
  set-scheme enum is deliberately named **`SetSchemeType`** (drift's is `SchemeType`).
- **Companions / partial merge:** build with
  `d.containsKey(k) ? Value(d[k]) : const Value.absent()` and upsert via
  `into(table).insertOnConflictUpdate(companion)`.
- **Firestore `updatedAt` is an ISO-8601 string** (lexical order == chronological). Keep it
  that way — the sync checkpoints and LWW comparisons rely on it.
- **Result type:** prefer `result.isOk` / `result.failureOrNull` (some call sites use `fold`).
- **Tests:** in-memory drift = `AppDatabase(NativeDatabase.memory())` (needs `libsqlite3-0`
  in CI). Golden tests need `--update-goldens` baselines (none committed).

---

## 5. Known risk / unverified spots (check these first when something breaks)

- **External SDK call shapes were never compiled.** Isolated by design but unverified:
  `purchases_flutter` 8.x in `core/entitlements/purchases_gateway.dart`
  (`purchasePackage` return, error type, `IntroductoryPrice` fields); `share_plus` v11
  `SharePlus.instance.share(ShareParams(...))` in the summary screen.
- **Missing, must be generated by the human:** `firebase_options.dart`,
  `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`,
  `android/`/`ios/` projects, app icons/splash art, real exercise videos, RevenueCat keys,
  signing. See `GAP_REPORT.md §3/§6`.

---

## 5a. Profile, plans and voice (added 2026-12-23)

- `features/profile`: `UserProfile` holds health answers. **Phone only: never sync it, log it, or
  name a condition in the synced personal plan.** `PersonalPlanBuilder` is pure; its test tries
  every combination of conditions. `ExerciseSafety` is the one place that says which exercises a
  person should avoid; quick workouts and plan previews use it too.
- Edit exercises only in `tool/build_catalog.py`, then raise its `VERSION`.
- During a workout, `ContinuousSttService` keeps one mic stream open and `KeywordDetector` finds
  commands on the phone (sherpa_onnx, models in `assets/voice`). Do not go back to
  `speech_to_text` there: its sessions end on silence and the mic blinks.
- "stop" holds, "restart"/"continue" carry on, "from the beginning" starts again, "finish workout"
  ends. The owner asked for "restart" to mean carry on.
- `VoiceProfile` is what the user taught (`/learn-voice`): each phrase three times. It is matched by
  `SpeechShape` (speech features and time warping) beside the general model. Stock recognition of
  Indian speakers measured 51-57%; taught, 97% in quiet. Changing `taughtPhrases` or the features
  invalidates saved voices, so raise `VoiceProfile._version`.
- Short words are weak in noise even when taught ("stop" 79% quiet, 14% noisy), so longer ones are
  taught too and suggested on screen. The word on buttons is "Continue", never "Resume".
- `features/assistant` handles free speech on Today with the phone's own speech service.
- `ReminderService` is local. `PushService` starts only after Firebase is configured.

## 5b. Activity, summaries and to-dos (added 2026-12-23)

- `features/activity`: `domain` is pure (step analysis, tracked walk, weekly summary, to-dos).
  `ActivityService` is the only reader; screens use `ActivityBuilder`.
- Native side: `ActivityTracker.kt`. All-day counting is Google's Recording API (kept by the phone
  for 10 days, works with the app closed). Tracked walks use the step sensor's running total.
  The owner asked for GPS on 2026-12-23: opt-in, only during a tracked walk, with geolocator's
  foreground service. Map pictures: OpenStreetMap (asked for the same day), kept 180 days
  for offline use, never bulk-downloaded: its server forbids that and is for light use only. Before a public
  release pass a map provider with --dart-define=MAP_TILES. The route itself is never sent.
- `activity_days`, `walks`, `todos` and weight are health data: **phone only, never synced.**
- Workout, step and weight to-dos tick themselves from real data; only the user's own can be tapped.
- `features/food`: water, meals and habits in `diary_entries`, phone only. No calorie counts. Someone
  underweight only gets habits that add food; no water goal with a heart condition.
- Home screen widgets are native (`FitVoiceWidgets.kt`); numbers go through `HomeWidgets`.
- History shows workouts ended early too. Tapping a day opens `DayScreen`.
- Sleep (`SleepRecorder.kt`, Google Sleep API), camera pulse (`PulseEstimator`) and pocket rep counting
  (`RepCounter`) are opt-in estimates. `PulseEstimator` returns null rather than guess.
- `features/exercise_motion`: every catalog exercise has an animated figure. Poses are hips, hands and
  feet; joints are solved. After editing, look at a sheet: `MOTION_SHEET=/tmp/m.png flutter test
  test/features/exercise_motion`.
- Schema is version 3. Every bump needs a test in `test/core/database/migrations/`.

## 5c. Added in 0.4.2 (2026-12-23)

- Catalog: 83 exercises, 30 plans, made by `tool/build_catalog.py`; never edit the generated files. Pelvic floor exercises enter a personal plan only through that goal.
- Animations: `FigureLook` decides the style. Chosen in Settings, otherwise realistic for a woman or man in the profile, simple when the profile does not say.
- Rank: `training_rank.dart` is pure. Points come from finished workouts and weeks on plan; muscle levels from strength sets only. It is an account of training, never a claim about the body. `ProfileService.plannedDays` keeps past weeks judged by the number that held then.
- Longer progress view: `progress_stats.dart`, pure.
- Several workout times a day: `WorkoutTime`; one notification channel per reminder sound.
- On the web, sounds go through `rootBundle` because file names carry a hash.
- Tests: do not call `ProfileService.save` inside `tester.runAsync`; it waits for a stream of the fake clock and hangs.

## 5d. Added in 0.4.3 and 0.4.4 (2026-12-23)

- 110 exercises, 40 plans. `EquipmentSwaps` exchanges exercises in ready-made plans for what the user owns: never harder on knees, back or heart, never more of them. Own plans are left alone.
- `EasierDay` and `ProfileService.easierFor`: lighter days, asked for, never forced. Period dates (`features/period`) are optional and phone only; another app hands them over by link, see `docs/PERIOD_LINK.md`.
- Between two exercises there are at least `betweenSeconds` (15). "Take a rest" adds rest.
- One timer sound a second. The coach does not count down when the timer beeps, because speech covers the user's voice.
- Voice: thresholds in `KeywordDetector` were measured on simulated distance, ticks and coach speech, not on a phone. New taught phrases go at the end of `taughtPhrases`, or saved voices break.
- `MuscleGlow` colours the first muscle in the catalog red and the rest orange, so the order in `tool/build_catalog.py` matters.
- `banners/` holds store and social images, drawn from captures of the app; see its README.
- Tablet layout is only the phone layout stretched. Fix that before making tablet screenshots.

## 5e. Pregnancy, a recent birth and heart conditions (0.4.5)

- `HealthCondition.heart`, `.pregnancy` ('Pregnant') and `.postpartum` ('Gave birth recently') have
  `needsDoctor`. An old saved 'pregnancy' stays pregnancy; nothing ever clears it by itself.
- `UserProfile.cleared` holds the doctor's yes, ticked only by the user ("My doctor or midwife said I can
  exercise"; for the heart "My doctor said I can exercise"). `askDoctorFirst` = a condition that needs a
  doctor and is not cleared. Unticking a condition drops its clearance (`copyWith` and `decode` do it).
  Phone only, like the rest of the profile: never sync or log it; the synced plan never names a condition.
- While `askDoctorFirst`: no personal plan, and quick workouts, favourites and spoken requests show
  `DoctorFirst` (`profile/presentation/doctor_widgets.dart`) instead of starting.
- `ExerciseSafety` is still the only place that decides. Pregnancy and postpartum use the allowlists
  `pregnancyMoves` / `postpartumMoves` (traits cannot say whether somebody lies on their back); heart avoids
  impact, intense and hold. Several conditions: every rule applies. `concern(id, traits, ...)` needs the id.
  `EquipmentSwaps.fit` and `EasierDay.soften` take `allowed:` so no stand-in comes from outside the list.
- Once cleared the plan is gentle whatever was chosen: level 1 (`ExerciseSafety.maxLevel`; listed exercises
  may be above), 12 reps, 2 sets, longer rests. Around a birth weight loss becomes general fitness, BMI rules
  and weigh-in to-dos are off. Too few suitable exercises: no plan, and the app says so
  (`ProfileService.tooFewMessage`); never fill up with unsuitable ones.
- Stop signs (`HealthCondition.stopSigns`) show in the confirmation sheet, on the personal plan's preview and
  before the first workout.
- Medical basis: NHS exercise in pregnancy, the ACSM "Exercise is Medicine" pregnancy flyer, the 2025
  Canadian postpartum guideline. **A clinician must review the lists, rules and texts before a public
  release.** Do not add other medical claims.

## 6. Design rules

- Theme and colours live in `lib/core/theme/app_theme.dart`. Colours mean something: yellow is
  work, blue is rest, green is finished, red is only for stopping or deleting.
- `PhaseFlood` is the signature: during a workout the screen is the timer. Keep everything
  else quiet. See `docs/screenshots.png`.
- Numerals use Barlow Condensed with `AppTheme.clock`, so running digits don't shift.
- Settings that affect workouts go through `WorkoutPreferencesStore`. Rest and hidden
  exercises are applied in `WorkoutSessionLoaderImpl`, so preview and workout always agree.
- `docs/USER_RESEARCH.md` records which reviews led to which feature.

## 7. How to proceed

Work the backlog in `docs/TASKS.md` in order; **task 0 is "make it build."** For each
task: keep features isolated, add unit tests for pure logic, run `build_runner` +
`analyze` + `test` and paste output, and if a feature can't compile yet, stub its route
out of `router.dart` and list what you stubbed.

## Web

- Build with `python3 tool/build_web.py`, never plain `flutter build web`: it also compiles the voice worker,
  copies the database engine, versions file names and compresses. Upload all of `build/web`, `.htaccess` included,
  to the root of an https domain or subdomain.
- Chrome runs the WebAssembly build; Safari, iPhones and Firefox run the JavaScript one, where bit shifts give
  unsigned 32-bit results (`-1 << 30` is positive: it left iPhones without a plan). Check both. Pure logic can be
  tested there with `flutter test --platform chrome <file>`, if the test does not use `dart:io`.
- Every page has an address in `lib/router.dart`; a new one also goes in `web/.htaccess`
  (`test/web_routes_test.dart` checks). Unknown addresses are a real 404 from the server.
- The HTML splash in `web/index.html` stays until the first page is drawn (`_keepSplashUntilReady`).
- Voice runs in the browser, in a web worker, with sherpa_onnx's wasm. Its web build has no speaker model, so
  "Only listen to my voice" is phone-only, like steps, sleep, pulse, rep counting and reminders
  (`hasPhoneSensors`).
- Data lives in that browser only. Firebase is off on the web until it has web settings.
- `assets/voice/keywords.txt` must contain every `VoiceCommand.say`. 0.4.0 shipped with an old list.
- Pages are listed twice, for Apache (`web/.htaccess`) and Firebase Hosting (`firebase.json`); the test checks both.
- Deploys run from `.github/workflows/deploy.yaml`; setup is in `docs/DEPLOY.md`. Adding google-services.json turns
  on cloud backup of workouts, so it is a product decision, not a build detail.
