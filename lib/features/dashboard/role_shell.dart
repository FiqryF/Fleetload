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
    final shortcuts = secondaryRoleTabs[role] ?? const <RoleTab>[];
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= FleetSpace.desktop;
    final showShortcuts = width >= 960;
    final offline =
        ref
            .watch(connectivityProvider)
            .asData
            ?.value
            .contains(ConnectivityResult.none) ??
        false;

    return Scaffold(
      backgroundColor: FleetColors.background,
      appBar: AppBar(
        toolbarHeight: 62,
        backgroundColor: FleetColors.background,
        titleSpacing: 0,
        title: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? FleetSpace.xxl : FleetSpace.lg,
          ),
          child: ContentWidth(
            child: Row(
              children: [
                const Brand(height: 24),
                if (showShortcuts && shortcuts.isNotEmpty) ...[
                  const SizedBox(width: FleetSpace.xl),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final tab in shortcuts) ...[
                            _TopShortcut(
                              tab: tab,
                              onTap: () =>
                                  context.push(rolePath(role, tab.segment)),
                            ),
                            const SizedBox(width: FleetSpace.xs),
                          ],
                        ],
                      ),
                    ),
                  ),
                ] else
                  const Spacer(),
                if (offline) ...[
                  const Tooltip(
                    message: 'Tidak ada koneksi jaringan',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: FleetColors.redWash,
                        borderRadius: FleetRadius.pill,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(
                          Icons.wifi_off,
                          size: 18,
                          color: FleetColors.redDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: FleetSpace.xs),
                ],
                IconButton(
                  tooltip: 'Profil',
                  onPressed: () => context.push('/profil'),
                  icon: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: FleetColors.surface,
                      borderRadius: FleetRadius.pill,
                      boxShadow: FleetShadows.bento,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(
                        Icons.person_outline,
                        size: 20,
                        color: FleetColors.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: shell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: wide
              ? const EdgeInsets.fromLTRB(24, 6, 24, 14)
              : const EdgeInsets.fromLTRB(10, 6, 10, 10),
          child: ContentWidth(
            maxWidth: wide ? 560 : FleetSpace.maxContent,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: FleetColors.ink,
                borderRadius: BorderRadius.all(Radius.circular(28)),
                boxShadow: FleetShadows.floatingDock,
              ),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Row(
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

class _TopShortcut extends StatelessWidget {
  const _TopShortcut({required this.tab, required this.onTap});

  final RoleTab tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: FleetRadius.pill,
      child: InkWell(
        onTap: onTap,
        borderRadius: FleetRadius.pill,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(tab.icon, size: 16, color: FleetColors.muted),
              const SizedBox(width: 6),
              Text(
                tab.label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: FleetColors.inkSoft,
                ),
              ),
            ],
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
    final color = selected ? Colors.white : const Color(0xFFC9C5BE);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: const BorderRadius.all(Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.all(Radius.circular(22)),
          splashColor: Colors.white12,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : FleetMotion.standard,
            curve: FleetMotion.curve,
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: selected ? FleetColors.red : Colors.transparent,
              borderRadius: const BorderRadius.all(Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(tab.icon, size: 20, color: color),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tab.label,
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
