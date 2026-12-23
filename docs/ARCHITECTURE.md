# Architecture & Patterns

Copyable idioms. When adding code, match these exactly — consistency across the 119
files is the point. See `CLAUDE.md` for the rules; this is the "how".

## Layer contract

```
domain/   pure Dart. Entities (freezed), repository INTERFACES (abstract), pure services.
          No Flutter, no drift, no Firebase imports.
data/     repository IMPLEMENTATIONS over drift / Firestore / Dio. Maps drift rows <-> domain.
          Owns the SyncOutbox enqueue. @LazySingleton(as: <domain interface>).
presentation/  Bloc/Cubit (view-model) + Widgets. Depends on domain interfaces only.
```

Dependencies point inward: `presentation → domain ← data`. Presentation never imports
`data`; it resolves the domain interface from `getIt`.

## freezed 3.0

```dart
// Sealed/union (states, events):
@freezed
sealed class FooState with _$FooState {
  const factory FooState.loading() = FooLoading;
  const factory FooState.loaded({required Bar bar, @Default(false) bool busy}) = FooLoaded;
}

// Data class (entities, single-shape state) — note `abstract` + the private ctor:
@freezed
abstract class FooData with _$FooData {
  const FooData._();
  const factory FooData({required String id, @Default(0) int n}) = _FooData;
  bool get isEmpty => n == 0;   // custom getters need the `const FooData._();`
}
```
Always `part 'foo.freezed.dart';`. Run `build_runner` after any change.

## DI (injectable)

```dart
@injectable                                   // blocs/cubits: new instance each resolve
class FooCubit extends Cubit<FooState> { FooCubit(this._repo) : ...; }

@LazySingleton(as: FooRepository)             // services/repos: one shared instance
class FooRepositoryImpl implements FooRepository { FooRepositoryImpl(this._db, this._clock); }

// third-party singletons live in register_module.dart:
@module
abstract class RegisterModule {
  @lazySingleton FlutterSecureStorage get secureStorage => const FlutterSecureStorage();
}

@disposeMethod                                // cleanup hook for singletons
Future<void> dispose() async { ... }
```
DAOs are NOT registered individually — reach them via `AppDatabase` getters
(`getIt<AppDatabase>().plansDao`).

## Result + failures

```dart
final result = await repo.saveX(x);          // Future<Result<void>>
if (result.isOk) { ... } else { show(result.failureOrNull!.message); }
// in repos:
try { ...; return const Ok(null); } catch (e) { return Err(ErrorMapper.fromObject(e)); }
```
`Failure` is a sealed class with `.message` (`NetworkFailure`, `CacheFailure`, ...).

## drift: mapping + companions + upsert

```dart
import '../../../../core/database/app_database.dart' as db;   // avoid Plan/PlanItem clash
import '../../../../core/database/tables.dart';               // SchemeType, SyncStatus

Domain _toDomain(db.Row r) => Domain(id: r.id, scheme: SetSchemeType.values.byName(r.schemeType.name), ...);

// partial / merge-safe companion:
db.XCompanion _companion(Domain x, DateTime now) => db.XCompanion(
  id: Value(x.id),
  field: x.field == null ? const Value.absent() : Value(x.field),
  updatedAt: Value(now),
  syncStatus: Value(SyncStatus.pending),
  deleted: const Value(false),
);
await _db.into(_db.xs).insertOnConflictUpdate(_companion(x, now));
```

## The write+enqueue transaction (every synced write)

```dart
await _db.transaction(() async {
  await _db.someDao.upsert(...);                                  // 1. write drift
  await _outbox.enqueueUpsert('table', id, _payload(x, now));     // 2. enqueue sync, atomically
  // for removals: _outbox.enqueueDelete('table', id) + soft-delete the rows
});
```
Payload keys are camelCase; dates are `toIso8601String()`. This is how
`SessionRepositoryImpl` and `PlanRepositoryImpl` persist — copy it for new synced repos.

## Bloc/Cubit shape

```dart
@injectable
class FooBloc extends Bloc<FooEvent, FooState> {
  FooBloc(this._repo) : super(const FooState.loading()) {
    on<FooStarted>(_onStarted);
  }
  Future<void> _onStarted(FooStarted e, Emitter<FooState> emit) async { ... }
}
```
Cubits for form-like / imperative flows (paywall, onboarding, plan builder); Blocs for
event-driven domains (active workout, timer).

## Testing

- Pure logic (recommender, editors, trackers, merge resolver): plain `test()` — fast, CI-safe.
- drift-backed repos: `AppDatabase(NativeDatabase.memory())` + fakes for remote/clock/auth;
  satisfy FKs (insert referenced exercises before plan items).
- Name fakes `_FakeX`; keep them in the test file.
