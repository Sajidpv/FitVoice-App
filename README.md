# FitVoice

Hands-free workout companion. See `fitvoice_PDD.md` / `fitvoice_TDD.md`.

## Build & test (required before anything else)
```bash
flutter pub get          # if constraints conflict: flutter pub upgrade --major-versions
dart run build_runner build --delete-conflicting-outputs
dart analyze --fatal-infos
flutter test
flutter run              # Home → Quick Timer is live
```
Generated files (`*.freezed.dart`, `injection.config.dart`) are NOT
committed — codegen is part of the build (enforced in CI).

## Website
`python3 tool/build_web.py`, not plain `flutter build web`.

## Deploying
GitHub Actions to Firebase: see `docs/DEPLOY.md`.

## Phase 1 contents
- `WorkoutTimerEngine` — pure Dart, wall-clock based; backgrounding-safe
  catch-up; pause math; open-ended reps segments (TDD §5)
- `SessionScriptCompiler` — prescriptions → segments; quick-timer script
- `TimerBloc` (freezed sealed events/states) + injectable ClockService /
  TickerService seams
- App shell (go_router) + working Quick Timer screen (flows §5)
- 20 tests: engine transitions, pause math, fake-backgrounding resume,
  dynamic durations, compiler rules, bloc behavior

See PHASES.md for the roadmap.
