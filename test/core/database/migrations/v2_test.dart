import 'package:drift/native.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('updating from version 2 keeps walks and adds routes and sleep',
      () async {
    final file = sqlite3.openInMemory();
    var db = AppDatabase(
      NativeDatabase.opened(file, closeUnderlyingOnClose: false),
    );
    await db.settingsDao.setValue('a', 'b');
    await db.close();
    // What version 0.3.0 of the app left on phones.
    file
      ..execute('DROP TABLE sleep_nights')
      ..execute('ALTER TABLE walks DROP COLUMN metres')
      ..execute('ALTER TABLE walks DROP COLUMN route')
      ..execute(
        'INSERT INTO walks (id, started_at, ended_at, seconds, steps, is_run, '
        "is_automatic) VALUES ('w', 0, 600, 600, 900, 0, 0)",
      )
      ..execute('PRAGMA user_version = 2');

    db = AppDatabase(NativeDatabase.opened(file));
    final walk = (await db.select(db.walks).get()).single;
    expect((walk.steps, walk.metres, walk.route), (900, null, null));
    expect(await db.activityDao.watchSleepFrom('').first, isEmpty);
    await db.close();
  });

  test('updating from version 1 keeps data and adds the new tables', () async {
    final file = sqlite3.openInMemory();
    var db = AppDatabase(
      NativeDatabase.opened(file, closeUnderlyingOnClose: false),
    );
    await db.settingsDao.setValue('user.profile', 'kept');
    await db.close();
    // What version 0.2.0 of the app left on phones.
    file
      ..execute('DROP TABLE activity_days')
      ..execute('DROP TABLE walks')
      ..execute('DROP TABLE todos')
      ..execute('DROP TABLE diary_entries')
      ..execute('DROP TABLE sleep_nights')
      ..execute('PRAGMA user_version = 1');

    db = AppDatabase(NativeDatabase.opened(file));
    expect(await db.settingsDao.getValue('user.profile'), 'kept');
    await db.activityDao.addTodo(
      TodosCompanion.insert(
        id: 't',
        title: 'Drink water',
        daily: true,
        createdAt: DateTime(2026),
      ),
    );
    expect(await db.activityDao.watchTodos().first, hasLength(1));
    expect(await db.activityDao.watchDaysFrom('').first, isEmpty);
    expect(await db.activityDao.watchWalksFrom(DateTime(2000)).first, isEmpty);
    expect(await db.activityDao.watchDiaryFrom('').first, isEmpty);
    await db.close();
  });
}
