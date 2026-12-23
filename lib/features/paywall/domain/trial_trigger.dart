import 'package:injectable/injectable.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/services/entitlement_service.dart';

/// Decides when to surface the free-trial paywall after a workout (PDD §5: the
/// 7-day trial is offered once the user finishes their first workout). The
/// actual trial is the store's introductory offer, activated by subscribing on
/// the paywall — this just decides when to *prompt*.
@lazySingleton
class TrialTrigger {
  TrialTrigger(this._db, this._entitlement);

  final AppDatabase _db;
  final EntitlementService _entitlement;

  static const _promptedKey = 'trial.prompted';

  Future<bool> shouldPromptAfterWorkout() async {
    if (await _entitlement.isPremium) return false;
    if ((await _db.settingsDao.getValue(_promptedKey)) == 'true') return false;
    final history = await _db.sessionsDao.watchHistory().first;
    final completed =
        history.where((s) => s.status == SessionStatus.completed).length;
    return completed >= 1;
  }

  Future<void> markPrompted() =>
      _db.settingsDao.setValue(_promptedKey, 'true');
}
