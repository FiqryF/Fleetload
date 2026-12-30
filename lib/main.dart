import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/backend_config.dart';
import 'core/storage/account_cache.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/auth_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final BackendConfig config;
  try {
    config = BackendConfig.fromEnvironment();
  } on FormatException catch (error) {
    runApp(StartupError(reason: error.message));
    return;
  }

  try {
    final (supabase, cache) = await (
      Supabase.initialize(url: config.url, publishableKey: config.clientKey),
      AccountCache.initialize(),
    ).wait;
    runApp(
      ProviderScope(
        overrides: [
          cacheProvider.overrideWithValue(cache),
          authRepositoryProvider.overrideWithValue(
            SupabaseAuthRepository(supabase.client),
          ),
        ],
        child: const FleetLoadApp(),
      ),
    );
  } catch (_) {
    runApp(
      const StartupError(
        reason: 'Gagal menyiapkan penyimpanan atau autentikasi. Muat ulang FleetLoad.',
      ),
    );
  }
}
