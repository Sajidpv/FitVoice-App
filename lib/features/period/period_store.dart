import 'package:injectable/injectable.dart';

import '../../core/database/app_database.dart';
import 'period_calendar.dart';

/// On this phone only: never synced, never logged.
@lazySingleton
class PeriodStore {
  PeriodStore(this._db);

  static const _key = 'user.period';
  final AppDatabase _db;

  Stream<PeriodCalendar> watch() =>
      _db.settingsDao.watchValue(_key).map(PeriodCalendar.decode);

  Future<void> add(PeriodCalendar more) => _db.transaction(() async {
        final now = PeriodCalendar.decode(await _db.settingsDao.getValue(_key));
        await _db.settingsDao.setValue(_key, now.merge(more).encode());
      });

  Future<void> forget() =>
      _db.settingsDao.setValue(_key, PeriodCalendar().encode());
}
