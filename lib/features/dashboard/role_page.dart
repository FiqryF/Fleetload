import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/ui.dart';
import '../allocation/presentation/allocation_screen.dart';
import '../allocation/presentation/driver_allocation_screen.dart';
import '../auth/domain/profile.dart';
import '../auth/presentation/auth_controller.dart';
import '../inventory/inventory_data.dart';
import '../inventory/inventory_screen.dart';
import '../loading/presentation/qr_loading_screen.dart';
import '../loading/presentation/qr_scan_history_screen.dart';
import '../reporting/report_workspace.dart';
import '../shipments/shipment_workspace.dart';
import '../visualization/viewer_screen.dart';
import 'admin_home.dart';
import 'operations_home.dart';

class RolePage extends ConsumerWidget {
  const RolePage({
    super.key,
    required this.role,
    required this.tab,
    this.allocationId,
  });

  final UserRole role;
  final RoleTab tab;
  final String? allocationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountId = ref.watch(authControllerProvider).profile?.id;
    final wide = MediaQuery.sizeOf(context).width >= FleetSpace.desktop;
    final isHome = tab.segment == 'beranda';
    final isFullBleedMap =
        !wide &&
        accountId != null &&
        ((role == UserRole.driver &&
                (tab.segment == 'peta' || tab.segment == 'tugas')));

    if (isFullBleedMap) {
      return ShipmentWorkspace(
        key: ValueKey((accountId, role, tab.segment, 'bleed')),
        accountId: accountId,
        role: role,
        mode: tab.segment == 'peta'
            ? ShipmentWorkspaceMode.map
            : ShipmentWorkspaceMode.tasks,
        fullBleed: true,
      );
    }

    final heading = Theme.of(context).textTheme;
    final title = switch ((role, tab.segment)) {
      (UserRole.warehouse, 'beranda') => 'Persiapan muatan',
      (UserRole.driver, 'beranda') => 'Perjalanan saya',
      _ => tab.label,
    };

    return SingleChildScrollView(
      key: PageStorageKey((role, tab.segment)),
      padding: EdgeInsets.fromLTRB(
        wide ? FleetSpace.xxl : FleetSpace.lg,
        wide ? FleetSpace.lg : FleetSpace.sm,
        wide ? FleetSpace.xxl : FleetSpace.lg,
        wide ? FleetSpace.xxl : FleetSpace.xl,
      ),
      child: ContentWidth(
        child: isHome
            ? switch (role) {
                UserRole.admin => AdminHome(accountId: accountId),
                UserRole.warehouse => WarehouseHome(accountId: accountId),
                UserRole.driver => DriverHome(accountId: accountId),
              }
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: wide
                              ? heading.headlineLarge
                              : heading.headlineMedium,
                        ),
                      ),
                      Text(
                        role.label,
                        style: heading.labelMedium?.copyWith(
                          color: FleetColors.redDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: FleetSpace.lg),
                  _buildContent(accountId),
                ],
              ),
      ),
    );
  }

  Widget _buildContent(String? accountId) => switch ((role, tab.segment)) {
    (UserRole.admin, 'laporan') when accountId != null => ReportWorkspace(
      accountId: accountId,
    ),
    (UserRole.warehouse, 'beranda') => WarehouseHome(accountId: accountId),
    (UserRole.driver, 'beranda') => DriverHome(accountId: accountId),
    (UserRole.driver, 'muatan') when accountId != null =>
      DriverAllocationScreen(accountId: accountId),
    (UserRole.admin, 'alokasi') ||
    (UserRole.warehouse, 'alokasi') when accountId != null => AllocationScreen(
      key: ValueKey((accountId, role, 'alokasi')),
      accountId: accountId,
      role: role,
    ),
    (UserRole.admin, 'loading') ||
    (UserRole.warehouse, 'loading') when accountId != null => QrLoadingScreen(
      key: ValueKey((accountId, role, 'loading')),
      accountId: accountId,
      role: role,
      initialAllocationId: allocationId,
    ),
    (UserRole.driver, 'unloading') when accountId != null => QrLoadingScreen(
      key: ValueKey((accountId, role, 'unloading')),
      accountId: accountId,
      role: UserRole.driver,
      unloadOnly: true,
    ),
    (UserRole.warehouse, 'riwayat-qr') || (UserRole.driver, 'riwayat-qr')
        when accountId != null =>
      QrScanHistoryScreen(
        key: ValueKey((accountId, role, 'riwayat')),
        accountId: accountId,
        role: role,
      ),
    (UserRole.admin, 'distribusi') ||
    (UserRole.warehouse, 'pengiriman') ||
    (UserRole.warehouse, 'riwayat') ||
    (UserRole.driver, 'tugas') ||
    (UserRole.driver, 'peta') ||
    (UserRole.driver, 'riwayat') when accountId != null => ShipmentWorkspace(
      key: ValueKey((accountId, role, tab.segment)),
      accountId: accountId,
      role: role,
      mode: switch (tab.segment) {
        'peta' => ShipmentWorkspaceMode.map,
        'riwayat' => ShipmentWorkspaceMode.history,
        'tugas' => ShipmentWorkspaceMode.tasks,
        _ => ShipmentWorkspaceMode.overview,
      },
    ),
    (_, 'armada') || (_, 'muatan') when accountId != null => InventoryScreen(
      key: ValueKey((accountId, role, tab.segment)),
      scope: (
        accountId: accountId,
        role: role,
        kind: tab.segment == 'armada'
            ? InventoryKind.fleet
            : InventoryKind.cargo,
      ),
    ),
    _ when isViewerTab(role, tab.segment) && accountId != null => LayoutBuilder(
      builder: (context, box) {
        final viewer = ViewerScreen(
          key: ValueKey(accountId),
          accountId: accountId,
        );
        return role == UserRole.driver
            ? FleetPanel(
                padding: EdgeInsets.all(
                  box.maxWidth < 420 ? FleetSpace.md : FleetSpace.xl,
                ),
                child: viewer,
              )
            : viewer;
      },
    ),
    _ => EmptyPanel(
      icon: tab.icon,
      title: 'Modul dalam pengembangan',
      description:
          'Belum ada akses operasional untuk ${tab.label.toLowerCase()}.',
    ),
  };
}
