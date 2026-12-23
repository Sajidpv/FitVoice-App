import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

/// Last entitlement decision we trust, with when it was confirmed online. The
/// grace window is measured from [confirmedAt].
class CachedEntitlement {
  const CachedEntitlement({required this.entitled, required this.confirmedAt});

  final bool entitled;
  final DateTime confirmedAt;

  Map<String, Object?> toJson() => {
        'entitled': entitled,
        'confirmedAt': confirmedAt.toIso8601String(),
      };

  static CachedEntitlement? fromJson(Map<String, Object?> json) {
    final confirmed = json['confirmedAt'];
    if (confirmed is! String) return null;
    final at = DateTime.tryParse(confirmed);
    if (at == null) return null;
    return CachedEntitlement(entitled: json['entitled'] == true, confirmedAt: at);
  }
}

abstract class EntitlementCache {
  Future<CachedEntitlement?> read();
  Future<void> write(CachedEntitlement value);
  Future<void> clear();
}

@LazySingleton(as: EntitlementCache)
class SecureEntitlementCache implements EntitlementCache {
  SecureEntitlementCache(this._storage);

  final FlutterSecureStorage _storage;
  static const _key = 'entitlement.cache.v1';

  @override
  Future<CachedEntitlement?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return CachedEntitlement.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (_) {
      return null; // corrupt cache — treat as absent
    }
  }

  @override
  Future<void> write(CachedEntitlement value) =>
      _storage.write(key: _key, value: jsonEncode(value.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
