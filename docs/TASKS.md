# TASKS — what to build next

Work top-down. **Definition of done (every task):** `build_runner` + `flutter analyze`
clean (paste output), unit tests for any pure logic, no `// TODO: implement` left behind,
and uncompilable features stubbed out of `router.dart` with a note. See `GAP_REPORT.md`
for the full state map.

---

## 0. Make it build & run  ← do this first
- Run CI (or the steps in `CLAUDE.md`) and fix errors in order: create, pub get, codegen,
  analyze, test, APK.
- **Done when:** the debug APK opens to onboarding and a workout can be finished.

## 1. Done, not yet compiled
Plans list, resume offer, plan and plan-item sync, supersets, multi-day rotation.

## 2. Notifications (verifiable core)
- Workout-day reminders, streak-save, trial-ending; **quiet hours**.
- Put the scheduling/quiet-hours decision logic in a **pure class** (unit-test it);
  isolate `flutter_local_notifications` + `timezone` behind a gateway (like
  `purchases_gateway.dart`). Packages are already in pubspec; no code exists yet.

## 3. Analytics + Crashlytics (small, privacy-relevant)
- A thin wrapper over `firebase_analytics` / `firebase_crashlytics`.
- **Hard rule, testable:** no health/workout values (weights, reps, durations) in event
  params — only screen names, counts, feature flags. Write the param-sanitisation as a
  pure function and test it. Store doc already promises this (`store/store_metadata.md`).

## 4. Settings
- Units (kg/lb), voice prefs (coach pack), downloads management, account, **CSV export**,
  **delete account**. CSV (hand-rolled, no `csv` package) + unit conversion are pure →
  test them. **`delete account` is destructive** (auth + Firestore + drift wipe) — design
  carefully, confirm-gate it, do not rush.

## 5. Progress analytics (reuses tested code)
- `fl_chart` (in pubspec) volume trends, PR list, **muscle balance**, body_metrics CRUD.
- Reuse `WorkoutStatsRepository.summarize/personalRecords` and `BodyMetricsDao`. The
  trend + muscle-balance aggregation is pure → test it. fl_chart is the only uncompiled bit.

## 6. Video download manager
- `flutter_cache_manager` queue, size cap, **LRU eviction**, per-exercise download state.
- LRU + size-cap + queue policy is pure → test it; the cache I/O is not.

## 7. Health sync (platform-gated, do last)
- `health` pkg, opt-in, workouts out / weight in. Almost nothing is verifiable off-device
  (HealthKit / Health Connect permissions). Isolate behind a gateway.

## 10. Integration test (capstone)
- `integration_test`: onboard → plan → simulated 2-exercise workout → summary → history.
- Now writable (flow is wired; timed sets log via `TimedSetTracker`). Needs a
  device/emulator + a **seeded catalog** in drift. Drive the timer with the injected
  clock/ticker; expect real set_logs to assert against.

---

### Backlog hygiene
- Plan builder is single-day (`dayIndex` fixed 0); multi-day tabs are a later UI add.
- Supersets are a per-item group number, not drag-to-group.
- Golden baselines for `active_workout_screen_golden_test.dart` are not committed
  (`flutter test --update-goldens`).
