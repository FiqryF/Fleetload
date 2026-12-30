import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/dispatch_art.dart';
import '../auth/domain/profile.dart';
import 'inventory_overview.dart';

class AdminHome extends StatelessWidget {
  const AdminHome({super.key, required this.accountId});
  final String? accountId;

  static const _links = [
    ('armada', 'Armada', Icons.local_shipping_outlined),
    ('muatan', 'Muatan', Icons.inventory_2_outlined),
    ('loading', 'QR Loading & Unloading', Icons.qr_code_scanner_outlined),
    ('distribusi', 'Distribusi', Icons.route_outlined),
    ('laporan', 'Laporan', Icons.assessment_outlined),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _OperationsHero(accountId: accountId),
      const SizedBox(height: FleetSpace.xxl),
      LayoutBuilder(
        builder: (context, constraints) {
          final allocation = _AllocationShortcut(
            onTap: () => context.go(rolePath(UserRole.admin, 'alokasi')),
          );
          final modules = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kelola operasi',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: FleetSpace.sm),
              for (final (segment, label, icon) in _links) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(icon, color: FleetColors.red),
                  title: Text(label),
                  trailing: const Icon(Icons.arrow_forward, size: 18),
                  onTap: () => segment == 'muatan' || segment == 'loading'
                      ? context.push(rolePath(UserRole.admin, segment))
                      : context.go(rolePath(UserRole.admin, segment)),
                ),
              ],
              const Divider(height: 1),
            ],
          );
          if (constraints.maxWidth < 650) {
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
              const SizedBox(width: FleetSpace.xxl),
              Expanded(flex: 6, child: modules),
            ],
          );
        },
      ),
    ],
  );
}

class _OperationsHero extends StatelessWidget {
  const _OperationsHero({required this.accountId});
  final String? accountId;

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    final text = Padding(
      padding: const EdgeInsets.all(FleetSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Admin Logistik',
            style: typography.labelMedium?.copyWith(color: FleetColors.warm),
          ),
          const SizedBox(height: FleetSpace.sm),
          Text(
            'Ringkasan operasi',
            style: typography.headlineLarge?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: FleetSpace.lg),
          InventoryOverview(
            accountId: accountId,
            role: UserRole.admin,
            dark: true,
          ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: FleetRadius.hero,
      child: ColoredBox(
        color: FleetColors.ink,
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 650) {
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  const Positioned.fill(
                    child: DispatchArt(alignment: Alignment(0, .45)),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            FleetColors.ink,
                            Color(0xE51C1C1C),
                            Color(0x001C1C1C),
                          ],
                          stops: [0, .32, .65],
                        ),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: 290,
                      maxWidth: box.maxWidth * .46,
                    ),
                    child: Align(alignment: Alignment.centerLeft, child: text),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                const AspectRatio(
                  aspectRatio: 2.05,
                  child: DispatchArt(alignment: Alignment(.48, .4)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AllocationShortcut extends StatelessWidget {
  const _AllocationShortcut({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    return Material(
      color: FleetColors.redDark,
      borderRadius: FleetRadius.hero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        focusColor: Colors.white24,
        child: Padding(
          padding: const EdgeInsets.all(FleetSpace.xl),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.view_in_ar_outlined,
                      color: Colors.white,
                      size: 25,
                    ),
                    const SizedBox(height: FleetSpace.md),
                    Text(
                      'Pratinjau alokasi 3D',
                      style: typography.titleLarge?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: FleetSpace.xs),
                    Text(
                      'Lihat penataan muatan di dalam truk.',
                      style: typography.bodyMedium?.copyWith(
                        color: FleetColors.redWash,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: FleetSpace.md),
              const Icon(Icons.arrow_outward, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}
