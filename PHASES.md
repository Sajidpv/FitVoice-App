# Delivery phases (each ships compiling code + its tests)

1. ✅ Foundation + timer core: engine, script compiler, TimerBloc, DI,
   app shell, Quick Timer screen. Tests: engine/compiler/bloc.
2. Data layer: drift schema (TDD §3, UUIDs + tombstones + updated_at),
   DAOs, migrations, seed catalog from assets, repositories + watch()
   streams. Tests: in-memory drift integration + migration tests.
3. Sync: sync_queue, SyncEngine (queue drain, LWW merge, immutable-
   session rule), connectivity service, anonymous Firebase auth + link.
   Tests: table-driven conflict tests.
4. Active workout vertical: ActiveWorkoutBloc, set logging, TTS/STT/
   audio-session/wakelock services, voice command grammar + half-duplex
   mute, pre-flight sheet, summary. Tests: bloc tests with scripted STT
   phrases incl. misheard variants; goldens for screen states.
5. Monetization + content: EntitlementService (RevenueCat, 7-day grace),
   paywall, plan builder, video cache via Dio/CDN lane. Tests: entitlement
   gating in repositories, paywall cubit.
6. History/progress/settings/notifications + E2E integration_test:
   onboard → plan → 2-exercise workout (simulated ticks) → summary →
   history.
