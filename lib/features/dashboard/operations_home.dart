import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/asset_catalog.dart';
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

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OperationalDashboard(accountId: accountId, role: UserRole.warehouse),
        const SizedBox(height: FleetSpace.xl),
        Text('Urutan kerja gudang', style: text.titleLarge),
        const SizedBox(height: FleetSpace.md),
        LayoutBuilder(
          builder: (context, box) {
            final steps = [
              const _WorkflowStep(
                number: '01',
                label: 'Siapkan muatan',
                detail: 'Inventaris barang & kode QR',
                segment: 'muatan',
                icon: Icons.inventory_2_outlined,
              ),
              const _WorkflowStep(
                number: '02',
                label: 'Tinjau alokasi 3D',
                detail: 'Pratinjau susunan kotak',
                segment: 'alokasi',
                icon: Icons.view_in_ar_outlined,
                featured: true,
              ),
              const _WorkflowStep(
                number: '03',
                label: 'Verifikasi loading',
                detail: 'Pemeriksaan QR berurutan',
                segment: 'loading',
                icon: Icons.qr_code_scanner_outlined,
              ),
            ];
            if (box.maxWidth >= 760) {
              return Row(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0) const SizedBox(width: FleetSpace.md),
                    Expanded(child: steps[i]),
                  ],
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0) const SizedBox(height: FleetSpace.sm),
                  steps[i],
                ],
              ],
            );
          },
        ),
        const SizedBox(height: FleetSpace.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                context.push(rolePath(UserRole.warehouse, 'pengiriman')),
            icon: const Icon(Icons.route_outlined, size: 18),
            label: const Text('Lihat pengiriman'),
          ),
        ),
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

class _WorkflowStep extends StatelessWidget {
  const _WorkflowStep({
    required this.number,
    required this.label,
    required this.detail,
    required this.segment,
    required this.icon,
    this.featured = false,
  });

  final String number;
  final String label;
  final String detail;
  final String segment;
  final IconData icon;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final foreground = featured ? Colors.white : FleetColors.ink;
    final subColor = featured ? FleetColors.redWash : FleetColors.muted;
    final text = Theme.of(context).textTheme;
    return FleetBentoTile(
      color: featured ? FleetColors.redDark : FleetColors.surface,
      onTap: () => context.go(rolePath(UserRole.warehouse, segment)),
      padding: const EdgeInsets.all(FleetSpace.lg),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: featured ? Colors.white12 : FleetColors.redWash,
              borderRadius: FleetRadius.control,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                number,
                style: text.labelLarge?.copyWith(
                  color: featured ? Colors.white : FleetColors.redDark,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: FleetSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: text.titleMedium?.copyWith(color: foreground)),
                Text(detail, style: text.bodySmall?.copyWith(color: subColor)),
              ],
            ),
          ),
          Icon(icon, size: 20, color: subColor),
        ],
      ),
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

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OperationalDashboard(accountId: accountId, role: UserRole.driver),
        const SizedBox(height: FleetSpace.lg),
        LayoutBuilder(
          builder: (context, box) {
            final cargoTile = _DriverQuickTile(
              title: 'Muatan saya',
              detail: 'Periksa susunan & urutan muat 3D',
              icon: Icons.view_in_ar_outlined,
              asset: vehicleCatalogAsset('box_truck'),
              onTap: () => context.go(rolePath(UserRole.driver, 'muatan')),
            );
            final mapTile = _DriverQuickTile(
              title: 'Peta pengiriman',
              detail: 'Pantau rute dan posisi GPS',
              icon: Icons.map_outlined,
              asset: environmentAsset('loading_dock'),
              onTap: () => context.go(rolePath(UserRole.driver, 'peta')),
            );
            if (box.maxWidth >= 680) {
              return Row(
                children: [
                  Expanded(child: cargoTile),
                  const SizedBox(width: FleetSpace.md),
                  Expanded(child: mapTile),
                ],
              );
            }
            return Column(
              children: [
                cargoTile,
                const SizedBox(height: FleetSpace.sm),
                mapTile,
              ],
            );
          },
        ),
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

class _DriverQuickTile extends StatelessWidget {
  const _DriverQuickTile({
    required this.title,
    required this.detail,
    required this.icon,
    required this.asset,
    required this.onTap,
  });

  final String title;
  final String detail;
  final IconData icon;
  final String asset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FleetBentoTile(
      onTap: onTap,
      padding: const EdgeInsets.all(FleetSpace.md),
      child: Row(
        children: [
          CatalogThumbnail(
            assetPath: asset,
            fallbackIcon: icon,
            width: 72,
            height: 54,
          ),
          const SizedBox(width: FleetSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                Text(
                  detail,
                  style: text.bodySmall?.copyWith(color: FleetColors.muted),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 20, color: FleetColors.muted),
        ],
      ),
    );
  }
}
