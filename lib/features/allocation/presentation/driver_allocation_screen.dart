import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/role_routes.dart';
import '../../../app/theme/fleet_theme.dart';
import '../../../core/widgets/asset_catalog.dart';
import '../../../core/widgets/bento_ui.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/domain/profile.dart';
import '../../inventory/inventory_data.dart';
import '../../visualization/allocation_viewer_panel.dart';
import '../data/allocation_repository.dart';
import '../domain/allocation_models.dart';

/// Read-only view of confirmed allocations assigned to the signed-in driver.
class DriverAllocationScreen extends ConsumerWidget {
  const DriverAllocationScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(driverAllocationsProvider(accountId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: FleetSpace.xxl),
            child: Center(child: BusyIndicator()),
          ),
          error: (error, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InlineNotice(allocationError(error)),
              const SizedBox(height: FleetSpace.md),
              OutlinedButton.icon(
                onPressed: () =>
                    ref.invalidate(driverAllocationsProvider(accountId)),
                icon: const Icon(Icons.refresh),
                label: const Text('Muat ulang'),
              ),
            ],
          ),
          data: (allocations) {
            if (allocations.isEmpty) {
              return const EmptyPanel(
                icon: Icons.inventory_2_outlined,
                title: 'Belum ada muatan yang ditugaskan',
                description:
                    'Alokasi terkonfirmasi untuk kendaraan Anda akan tampil di sini beserta urutan muat.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final alloc in allocations) ...[
                  _DriverAllocationCard(
                    accountId: accountId,
                    allocation: alloc,
                  ),
                  const SizedBox(height: FleetSpace.lg),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: FleetSpace.md),
        Wrap(
          spacing: FleetSpace.sm,
          runSpacing: FleetSpace.sm,
          children: [
            OutlinedButton.icon(
              onPressed: () =>
                  context.push(rolePath(UserRole.driver, 'unloading')),
              icon: const Icon(Icons.qr_code_scanner_outlined),
              label: const Text('Lihat progres muatan'),
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  context.push(rolePath(UserRole.driver, 'visualisasi')),
              icon: const Icon(Icons.view_in_ar_outlined),
              label: const Text('Buka pratinjau 3D'),
            ),
          ],
        ),
      ],
    );
  }
}

class _DriverAllocationCard extends StatefulWidget {
  const _DriverAllocationCard({
    required this.accountId,
    required this.allocation,
  });

  final String accountId;
  final LoadAllocationResult allocation;

  @override
  State<_DriverAllocationCard> createState() => _DriverAllocationCardState();
}

class _DriverAllocationCardState extends State<_DriverAllocationCard> {
  String? _selectedPlacementId;
  bool _showAllPlacements = false;

  @override
  Widget build(BuildContext context) {
    final allocation = widget.allocation;
    final text = Theme.of(context).textTheme;
    final snap = allocation.fleetSnapshot;
    final vehicleName = (snap['vehicle_name'] ?? 'Armada') as String;
    final plate = (snap['license_plate'] ?? '-') as String;
    final comp = allocation.compartmentDimensionsCm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            color: FleetColors.ink,
            borderRadius: FleetRadius.hero,
            boxShadow: FleetShadows.bento,
          ),
          child: Padding(
            padding: const EdgeInsets.all(FleetSpace.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CatalogThumbnail(
                      assetPath: vehicleCatalogAsset(
                        (snap['vehicle_type'] as String?) ?? 'box_truck',
                      ),
                      fallbackIcon: Icons.local_shipping_outlined,
                      width: 68,
                      height: 48,
                    ),
                    const SizedBox(width: FleetSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            allocation.allocationCode ?? 'ALOKASI AKTIF',
                            style: text.labelMedium?.copyWith(
                              color: FleetColors.warm,
                            ),
                          ),
                          Text(
                            vehicleName,
                            style: text.headlineSmall?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const FleetStatus(
                      'Terkonfirmasi',
                      tone: StatusTone.success,
                    ),
                  ],
                ),
                const SizedBox(height: FleetSpace.sm),
                Text(
                  '$plate · ${comp.lengthCm}×${comp.widthCm}×${comp.heightCm} cm · maks ${quantityText(allocation.maxPayloadKg)} kg',
                  style: text.bodyMedium?.copyWith(color: FleetColors.warm),
                ),
                const SizedBox(height: FleetSpace.lg),
                Wrap(
                  spacing: FleetSpace.xl,
                  runSpacing: FleetSpace.md,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FleetRingGauge(
                      percent: allocation.volumeUtilizationPercent.toDouble(),
                      label: 'Volume',
                      color: FleetColors.red,
                      dark: true,
                    ),
                    FleetRingGauge(
                      percent: allocation.weightUtilizationPercent.toDouble(),
                      label: 'Berat',
                      color: FleetColors.green,
                      dark: true,
                    ),
                    _HeroStat(
                      value: '${allocation.totalAllocatedQuantity} unit',
                      label: 'Total muatan',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: FleetSpace.md),
        AllocationViewerPanel(
          accountId: widget.accountId,
          allocation: allocation,
          selectedPlacementId: _selectedPlacementId,
          onPlacementSelected: (id) =>
              setState(() => _selectedPlacementId = id),
          readOnly: true,
        ),
        const SizedBox(height: FleetSpace.md),
        FleetPanel(
          padding: const EdgeInsets.all(FleetSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Urutan muat (hanya baca)', style: text.titleMedium),
              const SizedBox(height: FleetSpace.xs),
              Text(
                'Muat dari angka terkecil (dinding depan) menuju pintu belakang. Ketuk baris untuk menyorot di 3D.',
                style: text.bodySmall?.copyWith(color: FleetColors.muted),
              ),
              const SizedBox(height: FleetSpace.md),
              for (final unit in (_showAllPlacements
                  ? allocation.allocatedUnits
                  : allocation.allocatedUnits.take(10).toList(growable: false))) ...[
                InkWell(
                  borderRadius: FleetRadius.control,
                  onTap: () => setState(
                    () => _selectedPlacementId =
                        _selectedPlacementId == unit.placementId
                        ? null
                        : unit.placementId,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _selectedPlacementId == unit.placementId
                          ? FleetColors.redWash
                          : null,
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(FleetSpace.xs),
                      child: _PlacementRow(unit: unit),
                    ),
                  ),
                ),
                const Divider(height: FleetSpace.lg),
              ],
              if (allocation.allocatedUnits.length > 10)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(
                      () => _showAllPlacements = !_showAllPlacements,
                    ),
                    icon: Icon(
                      _showAllPlacements
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _showAllPlacements
                          ? 'Ringkas (10 teratas)'
                          : 'Tampilkan semua (${allocation.allocatedUnits.length} unit)',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: text.titleLarge?.copyWith(
            color: Colors.white,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: text.bodySmall?.copyWith(color: FleetColors.warm)),
      ],
    );
  }
}

class _PlacementRow extends StatelessWidget {
  const _PlacementRow({required this.unit});
  final PlacedCargoUnit unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            color: FleetColors.redWash,
            borderRadius: FleetRadius.control,
          ),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: Text(
                '#${unit.loadingOrder}',
                style: text.labelMedium?.copyWith(color: FleetColors.redDark),
              ),
            ),
          ),
        ),
        const SizedBox(width: FleetSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${unit.cargoName} (${unit.cargoCode} · unit ${unit.cargoUnitIndex})',
                style: text.titleMedium,
              ),
              const SizedBox(height: FleetSpace.xs),
              Text(
                'Posisi (${unit.positionXCm}, ${unit.positionYCm}, ${unit.positionZCm}) cm · '
                'Ukuran ${unit.placedWidthCm}×${unit.placedHeightCm}×${unit.placedLengthCm} cm · '
                '${quantityText(unit.weightKg)} kg',
                style: text.bodySmall?.copyWith(color: FleetColors.muted),
              ),
              if (unit.isFragile ||
                  !unit.isStackable ||
                  unit.loadingStatus != null) ...[
                const SizedBox(height: FleetSpace.xs),
                Wrap(
                  spacing: FleetSpace.xs,
                  runSpacing: FleetSpace.xs,
                  children: [
                    if (unit.loadingStatus == 'loaded')
                      const FleetStatus('Dimuat', tone: StatusTone.warning),
                    if (unit.loadingStatus == 'unloaded')
                      const FleetStatus('Dibongkar', tone: StatusTone.success),
                    if (unit.loadingStatus == 'pending')
                      const FleetStatus(
                        'Menunggu muat',
                        tone: StatusTone.neutral,
                      ),
                    if (unit.isFragile)
                      const FleetStatus('Pecah belah', tone: StatusTone.warning),
                    if (!unit.isStackable)
                      const FleetStatus(
                        'Jangan ditumpuk',
                        tone: StatusTone.neutral,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
