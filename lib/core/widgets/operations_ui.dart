import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import 'ui.dart';

class FleetSearchField extends StatelessWidget {
  const FleetSearchField({
    super.key,
    required this.label,
    required this.onChanged,
  });

  final String label;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.search),
    ),
  );
}

class FleetVehicleCard extends StatelessWidget {
  const FleetVehicleCard({
    super.key,
    required this.title,
    required this.detail,
    this.status,
    this.onTap,
  });

  final String title;
  final String detail;
  final FleetStatus? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _RecordCard(
    icon: Icons.local_shipping_outlined,
    title: title,
    detail: detail,
    status: status,
    onTap: onTap,
  );
}

class FleetCargoCard extends StatelessWidget {
  const FleetCargoCard({
    super.key,
    required this.title,
    required this.detail,
    this.status,
    this.onTap,
  });

  final String title;
  final String detail;
  final FleetStatus? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _RecordCard(
    icon: Icons.inventory_2_outlined,
    title: title,
    detail: detail,
    status: status,
    onTap: onTap,
  );
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.icon,
    required this.title,
    required this.detail,
    this.status,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final FleetStatus? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: FleetColors.surface,
      borderRadius: FleetRadius.panel,
      boxShadow: FleetShadows.bento,
    ),
    child: Material(
      color: Colors.transparent,
      borderRadius: FleetRadius.panel,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(FleetSpace.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: FleetColors.redWash,
                  borderRadius: FleetRadius.control,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(icon, color: FleetColors.red, size: 20),
                ),
              ),
              const SizedBox(width: FleetSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: FleetSpace.xs),
                    Text(
                      detail,
                      style: const TextStyle(color: FleetColors.muted),
                    ),
                    if (status case final state?) ...[
                      const SizedBox(height: FleetSpace.sm),
                      state,
                    ],
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: FleetColors.muted,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class FleetMetricCard extends StatelessWidget {
  const FleetMetricCard({
    super.key,
    required this.label,
    required this.value,
    this.detail,
  });

  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) => FleetPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: FleetColors.muted,
          ),
        ),
        const SizedBox(height: FleetSpace.sm),
        Text(
          value,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (detail case final description?)
          Text(description, style: const TextStyle(color: FleetColors.muted)),
      ],
    ),
  );
}
