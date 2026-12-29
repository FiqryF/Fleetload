import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/widgets/ui.dart';
import '../features/auth/presentation/auth_controller.dart';
import 'router/router.dart';
import 'theme/fleet_theme.dart';

class FleetLoadApp extends ConsumerStatefulWidget {
  const FleetLoadApp({super.key});

  @override
  ConsumerState<FleetLoadApp> createState() => _FleetLoadAppState();
}

class _FleetLoadAppState extends ConsumerState<FleetLoadApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(authControllerProvider).revalidate();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'FleetLoad',
    debugShowCheckedModeBanner: false,
    theme: fleetTheme(),
    locale: const Locale('id'),
    supportedLocales: const [Locale('id')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    routerConfig: ref.watch(routerProvider),
  );
}

class StartupError extends StatelessWidget {
  const StartupError({super.key, required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FleetLoad',
    debugShowCheckedModeBanner: false,
    theme: fleetTheme(),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ContentWidth(
              maxWidth: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Brand(),
                  const SizedBox(height: 28),
                  Text(
                    'FleetLoad belum siap',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  InlineNotice(reason),
                  const SizedBox(height: 12),
                  const Text(
                    'Periksa langkah konfigurasi di README, lalu jalankan ulang aplikasi.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
