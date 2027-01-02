import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/bento_ui.dart';
import '../auth/domain/profile.dart';
import '../auth/presentation/auth_controller.dart';
import 'operational_dashboard.dart';

String _firstNameGreeting(String? fullName) {
  final trimmed = (fullName ?? '').trim();
  if (trimmed.isEmpty) return 'Halo, Tim FleetLoad';
  final first = trimmed.split(RegExp(r'\s+')).first;
  return 'Halo, $first';
}

class WarehouseHome extends ConsumerWidget {
  const WarehouseHome({
    super.key,
    required this.accountId,
    this.fullBleedTop = false,
  });

  final String? accountId;
  final bool fullBleedTop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final profile = ref.watch(authControllerProvider).profile;

    final hero = FleetReferenceHero(
      photoKey: 'warehouse_dock',
      fullBleedTop: fullBleedTop,
      minHeight: fullBleedTop ? 210 : 204,
      topLeading: Text(
        _firstNameGreeting(profile?.fullName),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.titleMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      topActions: [
        if (fullBleedTop)
          FleetHeroAction(
            icon: Icons.person_outline,
            tooltip: 'Profil',
            onTap: () => context.push('/profil'),
          ),
      ],
      subtitle: 'Petugas Gudang',
      title: 'Persiapan muatan',
      caption:
          'Siapkan inventaris barang, tinjau alokasi 3D, dan verifikasi QR dermaga.',
    );

    final quickAccess = Row(
      children: [
        Expanded(
          child: FleetQuickAccessTile(
            icon: Icons.local_shipping_outlined,
            label: 'Armada',
            subtitle: 'Daftar kendaraan',
            onTap: () => context.push(rolePath(UserRole.warehouse, 'armada')),
          ),
        ),
        const SizedBox(width: FleetSpace.sm),
        Expanded(
          child: FleetQuickAccessTile(
            icon: Icons.route_outlined,
            label: 'Pengiriman',
            subtitle: 'Jadwal & status',
            onTap: () =>
                context.push(rolePath(UserRole.warehouse, 'pengiriman')),
          ),
        ),
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        quickAccess,
        const SizedBox(height: FleetSpace.lg),
        OperationalDashboard(accountId: accountId, role: UserRole.warehouse),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        Padding(
          padding: fullBleedTop
              ? const EdgeInsets.fromLTRB(
                  FleetSpace.lg,
                  FleetSpace.lg,
                  FleetSpace.lg,
                  FleetSpace.xl,
                )
              : const EdgeInsets.only(top: FleetSpace.lg),
          child: body,
        ),
      ],
    );
  }
}

class DriverHome extends ConsumerWidget {
  const DriverHome({
    super.key,
    required this.accountId,
    this.fullBleedTop = false,
  });

  final String? accountId;
  final bool fullBleedTop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final profile = ref.watch(authControllerProvider).profile;

    final hero = FleetReferenceHero(
      photoKey: 'freight_highway',
      fullBleedTop: fullBleedTop,
      minHeight: fullBleedTop ? 210 : 204,
      topLeading: Text(
        _firstNameGreeting(profile?.fullName),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.titleMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      topActions: [
        if (fullBleedTop)
          FleetHeroAction(
            icon: Icons.person_outline,
            tooltip: 'Profil',
            onTap: () => context.push('/profil'),
          ),
      ],
      subtitle: 'Pengemudi',
      title: 'Perjalanan saya',
      caption:
          'Periksa tugas pengiriman aktif, muatan terkonfirmasi, dan rute GPS.',
    );

    final quickAccess = Row(
      children: [
        Expanded(
          child: FleetQuickAccessTile(
            icon: Icons.local_shipping_outlined,
            label: 'Armada saya',
            subtitle: 'Info kendaraan',
            onTap: () => context.push(rolePath(UserRole.driver, 'armada')),
          ),
        ),
        const SizedBox(width: FleetSpace.sm),
        Expanded(
          child: FleetQuickAccessTile(
            icon: Icons.qr_code_2_outlined,
            label: 'Riwayat QR',
            subtitle: 'Log verifikasi',
            onTap: () => context.push(rolePath(UserRole.driver, 'riwayat-qr')),
          ),
        ),
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        quickAccess,
        const SizedBox(height: FleetSpace.lg),
        OperationalDashboard(accountId: accountId, role: UserRole.driver),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        Padding(
          padding: fullBleedTop
              ? const EdgeInsets.fromLTRB(
                  FleetSpace.lg,
                  FleetSpace.lg,
                  FleetSpace.lg,
                  FleetSpace.xl,
                )
              : const EdgeInsets.only(top: FleetSpace.lg),
          child: body,
        ),
      ],
    );
  }
}
