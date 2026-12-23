# CLAUDE.md — features/active_workout

The most moving parts in the app. Responsibilities are split deliberately — keep them split.

## The split (don't merge these)
- **`ActiveWorkoutBloc`** = session brain. `started(planId)` → load plan → `ActiveExercise[]`
  → compile `SessionScript` → open session → persist set logs → `done`. `resumed()` rebuilds
  the *remaining* script. Domain interfaces only (loader/resumer/compiler/repo/clock).
- **`TimerBloc`** = pure clock, driven by the `WorkoutTimerEngine` (uses the injected
  `ClockService`/ticker — never `DateTime.now()` directly). Started with
  `TimerEvent.startRequested(script)`.
- **`VoiceCommandCubit`** = heard `VoiceCommand`s; `enable()/disable()` the mic.
- **`ActiveWorkoutScreen`** = pure **consumer** of the three blocs. It coordinates; it does
  not construct them.
- **`WorkoutSessionScreen`** = launch coordinator: provides the three blocs via `getIt`,
  dispatches `started(planId)`, bridges the compiled script into the timer **once**, and on
  `done` navigates to `/summary` (it captures `sessionId` from `inProgress` because the
  `done` state doesn't carry it).

## Set logging — the partition that prevents double-logging
- **Reps sets are open-ended** (`ScriptSegment.duration == null`). The engine waits; the user
  taps **"Done — log set"** (`_LogSetCta`, shown only `if (segment.isOpenEnded)`) → manual
  `setLogged(reps, weight)` + skip.
- **Timed/AMRAP sets have a finite duration.** The engine auto-advances them, so
  **`_TimedSetLogger`** (driving the pure `TimedSetTracker`) fires `setLogged(durationSeconds)`
  when their work segment completes. The tracker only acts on finite-duration work segments —
  the exact complement of the CTA's gate. **Don't broaden either side** or you'll double-log.
- **Ordering matters:** `_TimedSetLogger` is placed as an **ancestor** of
  `_TimerToActiveBridge` (the finish bridge) so the final set is enqueued *before* the
  `finished` event closes the session. If you re-order these widgets, the last timed set of a
  session can race the close. (`TimedSetTracker` logic is unit-tested; the wiring is not.)

## Invariants
- **Every completed set must produce a `set_log`.** Resume position, per-set history, and
  set-level sync all depend on it. This is why the timed-set trigger exists — don't regress it.
- `total_volume` is a snapshot written at session close; timed sets add 0 to volume (no
  reps×weight) — correct, leave it.
- `resume` is only as correct as the logs: `SessionResumer` finds the first un-logged set by
  `planItemId ?? exerciseId` (disambiguates repeated exercises).

- **All `ActiveWorkoutBloc` events share one sequential queue.** Separate `on<>` handlers run
  concurrently and could close the session while the last set is still saving.
- **`TimerBloc` emits on every segment change**, so timed sets that pass while the app is
  backgrounded are still logged.
- **Resume compiles the full plan minus logged sets** (`compile(done:)`). Never compile a
  shortened exercise list: the indices would point at the wrong exercises.
- Multi-day plans run one day per session, rotating by completed sessions.

## Not built yet
- Plan builder multi-day tabs; supersets are a per-item group number.
- Golden baselines for `active_workout_screen_golden_test.dart` aren't committed.
