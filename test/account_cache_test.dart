import 'dart:io';

import 'package:fleetload/core/storage/account_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

void main() {
  test(
    'account cache and pending operations persist across a Hive reopen',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'fleetload_cache_test_',
      );
      try {
        Hive.init(temp.path);
        final cache = AccountCache(
          await Hive.openBox<dynamic>('fleetload_accounts'),
        );
        await cache.write('driver-id', 'view', 'atas');
        await cache.enqueue('warehouse-id', 'draft-1', {'attempts': 0});
        await Hive.close();

        Hive.init(temp.path);
        final reopened = AccountCache(
          await Hive.openBox<dynamic>('fleetload_accounts'),
        );
        expect(reopened.read('driver-id', 'view'), 'atas');
        expect(reopened.read('warehouse-id', 'view'), isNull);
        expect(reopened.pending('driver-id'), isEmpty);
        expect(reopened.pending('warehouse-id')['draft-1'], {'attempts': 0});
      } finally {
        await Hive.close();
        await temp.delete(recursive: true);
      }
    },
  );
}
