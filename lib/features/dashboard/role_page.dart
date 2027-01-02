import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/bento_ui.dart';
import '../../core/widgets/dispatch_art.dart';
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

    if (isHome && !wide) {
      return SingleChildScrollView(
        key: PageStorageKey((role, tab.segment)),
        padding: EdgeInsets.zero,
        child: switch (role) {
          UserRole.admin => AdminHome(accountId: accountId, fullBleedTop: true),
          UserRole.warehouse => WarehouseHome(
            accountId: accountId,
            fullBleedTop: true,
          ),
          UserRole.driver => DriverHome(
            accountId: accountId,
            fullBleedTop: true,
          ),
        },
      );
    }

    if (isHome) {
      return SingleChildScrollView(
        key: PageStorageKey((role, tab.segment)),
        padding: const EdgeInsets.fromLTRB(
          FleetSpace.xxl,
          FleetSpace.lg,
          FleetSpace.xxl,
          FleetSpace.xxl,
        ),
        child: ContentWidth(
          child: switch (role) {
            UserRole.admin => AdminHome(accountId: accountId),
            UserRole.warehouse => WarehouseHome(accountId: accountId),
            UserRole.driver => DriverHome(accountId: accountId),
          },
        ),
      );
    }

    final (photoKey, title, caption) = _tabHeroMeta(role, tab);
    final hero = FleetReferenceHero(
      photoKey: photoKey,
      fullBleedTop: !wide,
      minHeight: wide ? 176 : 196,
      topLeading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              color: FleetColors.redWash,
              borderRadius: BorderRadius.all(Radius.circular(9)),
            ),
            child: Padding(
              padding: EdgeInsets.all(5),
              child: FleetEmblem(width: 16),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'FleetLoad',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      topActions: [
        if (!wide)
          FleetHeroAction(
            icon: Icons.person_outline,
            tooltip: 'Profil',
            onTap: () => context.push('/profil'),
          ),
      ],
      subtitle: role.label,
      title: title,
      caption: caption,
    );

    final content = _buildContent(accountId);
    if (!wide) {
      return SingleChildScrollView(
        key: PageStorageKey((role, tab.segment)),
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            hero,
            Padding(
              padding: const EdgeInsets.fromLTRB(
                FleetSpace.lg,
                FleetSpace.lg,
                FleetSpace.lg,
                FleetSpace.xl,
              ),
              child: content,
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      key: PageStorageKey((role, tab.segment)),
      padding: const EdgeInsets.fromLTRB(
        FleetSpace.xxl,
        FleetSpace.lg,
        FleetSpace.xxl,
        FleetSpace.xxl,
      ),
      child: ContentWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            hero,
            const SizedBox(height: FleetSpace.lg),
            content,
          ],
        ),
      ),
    );
  }

  (String, String, String) _tabHeroMeta(UserRole role, RoleTab tab) =>
      switch ((role, tab.segment)) {
        (UserRole.driver, 'armada') => (
          'freight_highway',
          'Armada saya',
          'Spesifikasi kendaraan dan kapasitas ruang angkut yang ditugaskan.',
        ),
        (_, 'armada') => (
          'freight_highway',
          'Armada',
          'Kelola katalog kendaraan, dimensi ruang angkut, dan status operasional.',
        ),
        (UserRole.driver, 'muatan') => (
          'warehouse_dock',
          'Muatan saya',
          'Daftar muatan terkonfirmasi beserta urutan muat 3D.',
        ),
        (_, 'muatan') => (
          'warehouse_dock',
          'Muatan',
          'Pantau barang masuk, dimensi unit, dan kesiapan label QR.',
        ),
        (_, 'alokasi') => (
          'dispatch_hub',
          'Alokasi 3D',
          'Susun penempatan muatan ke ruang angkut dan tinjau hasil secara visual.',
        ),
        (_, 'distribusi') || (_, 'pengiriman') => (
          'freight_highway',
          tab.label,
          'Jadwalkan pengiriman dan pantau posisi armada aktif.',
        ),
        (_, 'loading') || (_, 'unloading') => (
          'qr_warehouse_scan',
          tab.label,
          'Verifikasi muat dan bongkar setiap unit secara berurutan dengan QR.',
        ),
        (_, 'riwayat-qr') => (
          'qr_warehouse_scan',
          'Riwayat QR',
          'Log lengkap pemindaian QR yang diterima maupun ditolak.',
        ),
        (_, 'laporan') => (
          'dispatch_hub',
          'Laporan',
          'Ringkasan operasional terfilter dengan dukungan ekspor CSV dan PDF.',
        ),
        (_, 'riwayat') => (
          'dispatch_hub',
          'Riwayat',
          'Catatan pengiriman dan aktivitas operasional sebelumnya.',
        ),
        _ => ('dispatch_hub', tab.label, 'Operasional harian FleetLoad.'),
      };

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
      showHeader: false,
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
