import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import 'voice_profile.dart';

/// Keeps the taught voice in the app's private folder, or on the web, which
/// has no files, in the browser's own database. Never synced.
@lazySingleton
class VoiceProfileStore {
  VoiceProfileStore(this._preferences, this._db);

  final WorkoutPreferencesStore _preferences;
  final AppDatabase _db;
  static const _key = 'voice.profile';

  @visibleForTesting
  Directory? folder;

  Future<File> _file() async {
    final directory = folder ?? await getApplicationSupportDirectory();
    return File('${directory.path}/voice_profile.bin');
  }

  Future<VoiceProfile?> load() async {
    if (!(await _preferences.load()).voiceTaught) return null;
    try {
      final bytes = kIsWeb
          ? base64Decode((await _db.settingsDao.getValue(_key))!)
          : await (await _file()).readAsBytes();
      final profile = VoiceProfile.decode(bytes);
      if (profile != null) return profile;
    } catch (_) {
      // Handled below.
    }
    // Missing, damaged or from an older list of phrases: ask for it again.
    await _preferences.update(
      (p) => p.copyWith(voiceTaught: false, onlyMyVoice: false),
    );
    return null;
  }

  /// Whether to ignore everybody else. Means nothing without a taught voice.
  Future<bool> onlyOwner() async {
    final p = await _preferences.load();
    return p.voiceTaught && p.onlyMyVoice;
  }

  Future<void> save(VoiceProfile profile) async {
    if (kIsWeb) {
      await _db.settingsDao.setValue(_key, base64Encode(profile.encode()));
    } else {
      await (await _file()).writeAsBytes(profile.encode(), flush: true);
    }
    await _preferences.update(
      // The web cannot tell voices apart.
      (p) => p.copyWith(voiceTaught: true, onlyMyVoice: !kIsWeb),
    );
  }
}
