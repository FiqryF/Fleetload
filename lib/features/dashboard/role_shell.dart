import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/services/connectivity.dart';
import '../../core/widgets/ui.dart';
import '../auth/domain/profile.dart';

class RoleShell extends ConsumerWidget {
  const RoleShell({super.key, required this.role, required this.shell});

  final UserRole role;
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = roleTabs[role]!;
    final wide = MediaQuery.sizeOf(context).width >= FleetSpace.desktop;
    final offline =
        ref
            .watch(connectivityProvider)
            .asData
            ?.value
            .contains(ConnectivityResult.none) ??
        false;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: FleetSpace.lg),
          child: ContentWidth(
            child: Row(
              children: [
                const Brand(),
                const Spacer(),
                if (offline)
                  const Tooltip(
                    message: 'Tidak ada koneksi jaringan',
                    child: Icon(Icons.wifi_off),
                  ),
                IconButton(
                  tooltip: 'Profil',
                  onPressed: () => context.push('/profil'),
                  icon: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: FleetColors.alternate,
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(FleetSpace.sm),
                      child: Icon(Icons.person_outline, size: 20),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: shell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: wide
              ? const EdgeInsets.fromLTRB(24, 8, 24, 16)
              : EdgeInsets.zero,
          child: ContentWidth(
            maxWidth: wide ? 610 : FleetSpace.maxContent,
            child: Material(
              color: FleetColors.surface,
              shape: wide
                  ? const RoundedRectangleBorder(
                      borderRadius: FleetRadius.panel,
                      side: BorderSide(color: FleetColors.border),
                    )
                  : const Border(top: BorderSide(color: FleetColors.border)),
              clipBehavior: Clip.antiAlias,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < tabs.length; index++)
                      Expanded(
                        child: _DockTab(
                          tab: tabs[index],
                          selected: shell.currentIndex == index,
                          onTap: () => shell.goBranch(
                            index,
                            initialLocation: index == shell.currentIndex,
                          ),
                        ),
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
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final RoleTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? FleetColors.redDark : FleetColors.muted;
    return Semantics(
      selected: selected,
      button: true,
      child: Ink(
        decoration: BoxDecoration(
          color: selected ? FleetColors.redWash : FleetColors.surface,
          border: Border(
            top: BorderSide(
              color: selected ? FleetColors.red : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: FleetSpace.sm,
                horizontal: 2,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(tab.icon, size: 21, color: color),
                  const SizedBox(height: FleetSpace.xs),
                  Text(
                    tab.label,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
