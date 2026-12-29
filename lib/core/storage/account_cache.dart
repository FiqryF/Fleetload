import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

final cacheProvider = Provider<AccountCache>(
  (ref) => throw StateError('Cache belum diinisialisasi.'),
);

class AccountCache {
  AccountCache(this._box);

  final Box<dynamic> _box;

  static Future<AccountCache> initialize() async {
    await Hive.initFlutter();
    return AccountCache(await Hive.openBox<dynamic>('fleetload_accounts'));
  }

  String key(String accountId, String scope, String key) =>
      '$accountId/$scope/$key';

  Object? read(String accountId, String entry) =>
      _box.get(key(accountId, 'cache', entry));

  Future<void> write(String accountId, String entry, Object? value) =>
      _box.put(key(accountId, 'cache', entry), value);

  Future<void> enqueue(
    String accountId,
    String operationId,
    Map<String, Object?> record,
  ) => _box.put(key(accountId, 'pending', operationId), record);

  Map<String, Object?> pending(String accountId) {
    final prefix = key(accountId, 'pending', '');
    return {
      for (final entry in _box.keys.whereType<String>())
        if (entry.startsWith(prefix))
          entry.substring(prefix.length): _box.get(entry),
    };
  }
}
