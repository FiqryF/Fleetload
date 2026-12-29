import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/services/connectivity.dart';
import '../../core/widgets/ui.dart';
import '../auth/domain/profile.dart';
import '../auth/presentation/auth_controller.dart';

class RoleShell extends ConsumerWidget {
  const RoleShell({
    super.key,
    required this.role,
    required this.shell,
    required this.auth,
  });

  final UserRole role;
  final StatefulNavigationShell shell;
  final AuthController auth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = roleTabs[role]!;
    final wide = MediaQuery.sizeOf(context).width >= 740;
    final offline =
        ref
            .watch(connectivityProvider)
            .asData
            ?.value
            .contains(ConnectivityResult.none) ??
        false;
    return Scaffold(
      appBar: AppBar(
        title: const Brand(),
        actions: [
          if (offline)
            const Tooltip(
              message: 'Tidak ada koneksi jaringan',
              child: Icon(Icons.wifi_off),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10, start: 6),
            child: IconButton(
              tooltip: 'Profil',
              onPressed: () => context.push('/profil'),
              icon: const CircleAvatar(
                backgroundColor: softGray,
                foregroundColor: charcoal,
                child: Icon(Icons.person_outline, size: 22),
              ),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: borderGray),
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(bottom: wide ? 96 : 0, child: shell),
          if (wide)
            Positioned(
              bottom: 16,
              left: 24,
              right: 24,
              child: SafeArea(
                top: false,
                child: Center(
                  child: SizedBox(
                    width: 550,
                    child: _dock(tabs, floating: true),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : SafeArea(top: false, child: _dock(tabs, floating: false)),
    );
  }

  Widget _dock(List<RoleTab> tabs, {required bool floating}) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderGray),
      borderRadius: floating ? BorderRadius.circular(8) : BorderRadius.zero,
    ),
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
  );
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
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? orange.withValues(alpha: .11)
                : Colors.transparent,
            border: Border(
              top: BorderSide(
                color: selected ? orange : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(tab.icon, size: 21, color: charcoal),
              const SizedBox(height: 3),
              Text(
                tab.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: charcoal,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
