import 'package:injectable/injectable.dart';

import '../../../core/database/app_database.dart';

/// Every logged set as a spreadsheet, so the data is never locked in.
@lazySingleton
class WorkoutExport {
  WorkoutExport(this._db);

  final AppDatabase _db;

  Future<String> toCsv() async {
    final names = {
      for (final e in await _db.exercisesDao.watchAll().first) e.id: e.name,
    };
    final rows = <List<Object?>>[];
    for (final session in await _db.sessionsDao.watchHistory().first) {
      final logs =
          await _db.sessionsDao.watchSetLogsForSession(session.id).first;
      for (final log in logs) {
        rows.add([
          log.completedAt.toIso8601String(),
          session.status.name,
          names[log.exerciseId] ?? log.exerciseId,
          log.setIndex + 1,
          log.reps,
          log.weight,
          log.durationSeconds,
        ]);
      }
    }
    return csvOf([
      ['date', 'workout', 'exercise', 'set', 'reps', 'weight_kg', 'seconds'],
      ...rows,
    ]);
  }
}

String csvOf(List<List<Object?>> rows) => [
      for (final row in rows) row.map(_cell).join(','),
    ].join('\r\n');

String _cell(Object? value) {
  final text = '${value ?? ''}';
  return text.contains(RegExp('[",\r\n]'))
      ? '"${text.replaceAll('"', '""')}"'
      : text;
}
