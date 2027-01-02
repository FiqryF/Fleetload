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

class AdminHome extends ConsumerWidget {
  const AdminHome({
    super.key,
    required this.accountId,
    this.fullBleedTop = false,
  });

  final String? accountId;
  final bool fullBleedTop;

  static const _links = [
    ('armada', 'Armada', 'Katalog & unit aktif', Icons.local_shipping_outlined),
    ('muatan', 'Muatan', 'Inventaris & label QR', Icons.inventory_2_outlined),
    (
      'loading',
      'QR Loading & Unloading',
      'Audit muat & bongkar',
      Icons.qr_code_scanner_outlined,
    ),
    ('distribusi', 'Distribusi', 'Jadwal & peta armada', Icons.route_outlined),
    ('laporan', 'Laporan', 'Ekspor CSV & PDF', Icons.assessment_outlined),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final profile = ref.watch(authControllerProvider).profile;
    final hero = FleetReferenceHero(
      photoKey: 'dispatch_hub',
      fullBleedTop: fullBleedTop,
      minHeight: fullBleedTop ? 214 : 206,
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
      subtitle: 'Admin Logistik',
      title: 'Ringkasan operasi',
      caption:
          'Pantau kesiapan armada, muatan menunggu, dan alokasi aktif dalam satu layar.',
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OperationalDashboard(accountId: accountId, role: UserRole.admin),
        const SizedBox(height: FleetSpace.xl),
        LayoutBuilder(
          builder: (context, constraints) {
            final allocation = _AllocationShowcaseTile(
              onTap: () => context.go(rolePath(UserRole.admin, 'alokasi')),
            );
            final modules = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Kelola operasi', style: text.titleLarge),
                const SizedBox(height: FleetSpace.md),
                Wrap(
                  spacing: FleetSpace.md,
                  runSpacing: FleetSpace.md,
                  children: [
                    for (final (segment, label, sub, icon) in _links)
                      SizedBox(
                        width: constraints.maxWidth >= 650
                            ? ((constraints.maxWidth * (6 / 11)) -
                                      FleetSpace.xl) /
                                  2
                            : constraints.maxWidth,
                        child: _ModuleTile(
                          icon: icon,
                          label: label,
                          subtitle: sub,
                          onTap: () => segment == 'muatan' || segment == 'loading'
                              ? context.push(rolePath(UserRole.admin, segment))
                              : context.go(rolePath(UserRole.admin, segment)),
                        ),
                      ),
                  ],
                ),
              ],
            );
            if (constraints.maxWidth < 760) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  allocation,
                  const SizedBox(height: FleetSpace.xl),
                  modules,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: allocation),
                const SizedBox(width: FleetSpace.lg),
                Expanded(flex: 6, child: modules),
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

class _AllocationShowcaseTile extends StatelessWidget {
  const _AllocationShowcaseTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: FleetRadius.hero,
      child: Container(
        constraints: const BoxConstraints(minHeight: 224),
        decoration: const BoxDecoration(
          color: FleetColors.redDark,
          boxShadow: FleetShadows.bento,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    environmentAsset('truck_and_warehouse'),
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color(0xF276241F),
                          Color(0xD876241F),
                          Color(0x471C1C1C),
                        ],
                        stops: [0.0, 0.56, 1.0],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(FleetSpace.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white12,
                          borderRadius: FleetRadius.control,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(10),
                          child: Icon(
                            Icons.view_in_ar_outlined,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                      const SizedBox(height: FleetSpace.xl),
                      Text(
                        'Pratinjau alokasi 3D',
                        style: text.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: FleetSpace.xs),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: Text(
                          'Susun dan periksa posisi muatan di dalam model truk Blender 3D.',
                          style: text.bodyMedium?.copyWith(
                            color: FleetColors.redWash,
                          ),
                        ),
                      ),
                    ],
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

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FleetBentoTile(
      padding: const EdgeInsets.all(FleetSpace.md),
      onTap: onTap,
      child: Row(
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              color: FleetColors.redWash,
              borderRadius: FleetRadius.control,
            ),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Icon(icon, color: FleetColors.red, size: 20),
            ),
          ),
          const SizedBox(width: FleetSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: FleetColors.muted),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 18, color: FleetColors.muted),
        ],
      ),
    );
  }
}
