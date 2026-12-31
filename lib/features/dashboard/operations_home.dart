import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/asset_catalog.dart';
import '../../core/widgets/dispatch_art.dart';
import '../../core/widgets/ui.dart';
import '../auth/domain/profile.dart';
import 'inventory_overview.dart';

class WarehouseHome extends StatelessWidget {
  const WarehouseHome({super.key, required this.accountId});
  final String? accountId;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final overview = ClipRRect(
      borderRadius: FleetRadius.hero,
      child: ColoredBox(
        color: FleetColors.redWash,
        child: LayoutBuilder(
          builder: (context, box) {
            final copy = Padding(
              padding: const EdgeInsets.all(FleetSpace.xl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Kesiapan gudang', style: text.headlineSmall),
                  const SizedBox(height: FleetSpace.sm),
                  InventoryOverview(
                    accountId: accountId,
                    role: UserRole.warehouse,
                  ),
                  const SizedBox(height: FleetSpace.md),
                  OutlinedButton.icon(
                    onPressed: () =>
                        context.push(rolePath(UserRole.warehouse, 'armada')),
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: const Text('Lihat armada'),
                  ),
                ],
              ),
            );
            final art = Image.asset(
              environmentAsset('warehouse'),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  const LogisticsArtwork(alignment: Alignment(-.6, .42)),
            );
            if (box.maxWidth >= 650) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 4, child: copy),
                    Expanded(flex: 5, child: SizedBox(height: 218, child: art)),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 118, child: art),
                copy,
              ],
            );
          },
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        overview,
        const SizedBox(height: FleetSpace.xl),
        Text('Urutan kerja gudang', style: text.titleLarge),
        const SizedBox(height: FleetSpace.md),
        const _WorkflowStep(
          number: 1,
          label: 'Siapkan muatan',
          detail: 'Inventaris barang',
          segment: 'muatan',
        ),
        const SizedBox(height: FleetSpace.sm),
        const _WorkflowStep(
          number: 2,
          label: 'Tinjau alokasi 3D',
          detail: 'Pratinjau susunan kotak',
          segment: 'alokasi',
          featured: true,
        ),
        const SizedBox(height: FleetSpace.sm),
        const _WorkflowStep(
          number: 3,
          label: 'Verifikasi loading',
          detail: 'Pemeriksaan QR',
          segment: 'loading',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                context.push(rolePath(UserRole.warehouse, 'pengiriman')),
            icon: const Icon(Icons.route_outlined),
            label: const Text('Lihat pengiriman'),
          ),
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
    this.featured = false,
  });

  final int number;
  final String label;
  final String detail;
  final String segment;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final foreground = featured ? Colors.white : FleetColors.ink;
    final text = Theme.of(context).textTheme;
    return Material(
      color: featured ? FleetColors.redDark : FleetColors.surface,
      borderRadius: FleetRadius.panel,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: FleetSpace.lg,
          vertical: FleetSpace.xs,
        ),
        textColor: foreground,
        iconColor: foreground,
        onTap: () => context.go(rolePath(UserRole.warehouse, segment)),
        leading: ExcludeSemantics(
          child: SizedBox(
            width: 26,
            child: Text(
              '$number',
              style: text.titleLarge?.copyWith(
                color: featured ? FleetColors.warm : FleetColors.redDark,
              ),
            ),
          ),
        ),
        title: Text(
          label,
          style: text.titleMedium?.copyWith(color: foreground),
        ),
        subtitle: Text(
          detail,
          style: text.bodySmall?.copyWith(
            color: featured ? FleetColors.redWash : FleetColors.muted,
          ),
        ),
        trailing: const Icon(Icons.arrow_outward, size: 18),
      ),
    );
  }
}

class DriverHome extends StatelessWidget {
  const DriverHome({super.key, required this.accountId});
  final String? accountId;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: FleetRadius.hero,
          child: ColoredBox(
            color: FleetColors.ink,
            child: LayoutBuilder(
              builder: (context, box) {
                final details = Padding(
                  padding: const EdgeInsets.all(FleetSpace.xl),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tugas pengiriman',
                        style: text.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: FleetSpace.sm),
                      InventoryOverview(
                        accountId: accountId,
                        role: UserRole.driver,
                        dark: true,
                      ),
                      const SizedBox(height: FleetSpace.lg),
                      FilledButton.icon(
                        onPressed: () =>
                            context.push(rolePath(UserRole.driver, 'armada')),
                        style: FilledButton.styleFrom(
                          backgroundColor: FleetColors.redWash,
                          foregroundColor: FleetColors.redDark,
                        ),
                        icon: const Icon(
                          Icons.local_shipping_outlined,
                          size: 18,
                        ),
                        label: const Text('Lihat armada saya'),
                      ),
                    ],
                  ),
                );
                const art = DispatchArt(alignment: Alignment(.6, .4));
                if (box.maxWidth >= 650) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Expanded(
                          flex: 6,
                          child: SizedBox(height: 240, child: art),
                        ),
                        Expanded(flex: 4, child: details),
                      ],
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AspectRatio(aspectRatio: 2.25, child: art),
                    details,
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: FleetSpace.xl),
        const _JourneyLink(
          segment: 'muatan',
          title: 'Muatan saya',
          detail: 'Periksa muatan yang ditugaskan',
          icon: Icons.view_in_ar_outlined,
        ),
        const Divider(height: 1),
        const _JourneyLink(
          segment: 'peta',
          title: 'Peta pengiriman',
          detail: 'Akses modul rute perjalanan',
          icon: Icons.map_outlined,
        ),
        const Divider(height: 1),
      ],
    );
  }
}

class _JourneyLink extends StatelessWidget {
  const _JourneyLink({
    required this.segment,
    required this.title,
    required this.detail,
    required this.icon,
  });
  final String segment;
  final String title;
  final String detail;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: FleetColors.red),
    trailing: const Icon(Icons.arrow_forward, size: 18),
    title: Text(title, style: Theme.of(context).textTheme.titleMedium),
    subtitle: Text(detail, style: const TextStyle(color: FleetColors.muted)),
    onTap: () => context.go(rolePath(UserRole.driver, segment)),
  );
}
