import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import '../auth/domain/profile.dart';
import '../inventory/inventory_data.dart';

class InventoryOverview extends ConsumerWidget {
  const InventoryOverview({
    super.key,
    required this.accountId,
    required this.role,
    this.dark = false,
  });
  final String? accountId;
  final UserRole role;
  final bool dark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = accountId;
    if (id == null) return const SizedBox.shrink();
    final fleetScope = (accountId: id, role: role, kind: InventoryKind.fleet);
    final fleet = ref.watch(catalogProvider(fleetScope));
    final cargoScope = (accountId: id, role: role, kind: InventoryKind.cargo);
    final cargo = role == UserRole.driver
        ? null
        : ref.watch(catalogProvider(cargoScope));

    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: dark ? FleetColors.warm : FleetColors.redDark);
    if (fleet.hasError || cargo?.hasError == true) {
      return TextButton.icon(
        onPressed: () {
          ref.invalidate(catalogProvider(fleetScope));
          if (cargo != null) ref.invalidate(catalogProvider(cargoScope));
        },
        style: TextButton.styleFrom(
          foregroundColor: dark ? FleetColors.warm : FleetColors.redDark,
        ),
        icon: const Icon(Icons.refresh, size: 18),
        label: const Text('Muat ulang ringkasan'),
      );
    }
    if (!fleet.hasValue || (cargo != null && !cargo.hasValue)) {
      return Text('Memuat ringkasan…', style: style);
    }
    final fleets = fleet.requireValue;
    if (role == UserRole.driver) {
      if (fleets.isEmpty) {
        return Text('Belum ada kendaraan yang ditugaskan.', style: style);
      }
      final vehicle = fleets.first;
      return Text(
        '${vehicle.name} · ${quantityText(vehicle.number('max_payload_kg'))} kg${fleets.length > 1 ? ' · +${fleets.length - 1} kendaraan' : ''}',
        style: style,
      );
    }
    final available = fleets
        .where((row) => row.active && row.status == 'available')
        .length;
    final pending = cargo!.requireValue
        .where((row) => row.status == 'pending')
        .length;
    final metrics = <(int, String)>[
      if (role == UserRole.admin) (fleets.length, 'Total armada'),
      (available, 'Kendaraan tersedia'),
      (pending, 'Muatan menunggu'),
    ];
    return Wrap(
      spacing: FleetSpace.lg,
      runSpacing: FleetSpace.md,
      children: [
        for (final (count, label) in metrics)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count.toString(),
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(color: dark ? Colors.white : FleetColors.ink),
              ),
              Text(label, style: style),
            ],
          ),
      ],
    );
  }
}
