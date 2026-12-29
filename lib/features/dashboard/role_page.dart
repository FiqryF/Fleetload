import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../core/widgets/ui.dart';
import '../auth/presentation/auth_controller.dart';
import '../auth/domain/profile.dart';
import '../visualization/viewer_screen.dart';

class RolePage extends ConsumerWidget {
  const RolePage({super.key, required this.role, required this.tab});

  final UserRole role;
  final RoleTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountId = ref.watch(authControllerProvider).profile?.id;
    final home = tab.segment == 'beranda';
    return SingleChildScrollView(
      key: PageStorageKey((role, tab.segment)),
      padding: const EdgeInsets.all(20),
      child: ContentWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(role.label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Text(tab.label, style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 24),
            if (isViewerTab(role, tab.segment) && accountId != null)
              ViewerScreen(key: ValueKey(accountId), accountId: accountId)
            else
              EmptyPanel(
                icon: tab.icon,
                title: home
                    ? 'Belum ada data operasional'
                    : 'Modul dalam pengembangan',
                description: home
                    ? 'Data akan muncul di sini setelah modul operasional tersedia.'
                    : '${tab.label} tersedia pada tahap pengembangan berikutnya.',
              ),
          ],
        ),
      ),
    );
  }
}
