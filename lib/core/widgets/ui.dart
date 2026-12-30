import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';

class Brand extends StatelessWidget {
  const Brand({super.key});

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/fleetload-wordmark.png',
    width: 142,
    height: 27,
    fit: BoxFit.contain,
    alignment: Alignment.centerLeft,
    semanticLabel: 'FleetLoad',
  );
}

class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = FleetSpace.maxContent,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class FleetPanel extends StatelessWidget {
  const FleetPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(FleetSpace.xl),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FleetColors.surface,
      border: Border.all(color: FleetColors.border),
      borderRadius: FleetRadius.panel,
    ),
    child: Padding(padding: padding, child: child),
  );
}

enum StatusTone { neutral, success, warning, error }

class FleetStatus extends StatelessWidget {
  const FleetStatus(this.label, {super.key, this.tone = StatusTone.neutral});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (foreground, background) = switch (tone) {
      StatusTone.neutral => (FleetColors.muted, FleetColors.alternate),
      StatusTone.success => (const Color(0xFF285638), const Color(0xFFE9F2EA)),
      StatusTone.warning => (const Color(0xFF694508), const Color(0xFFFAEFD9)),
      StatusTone.error => (FleetColors.redDark, FleetColors.redWash),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: FleetRadius.control,
        color: background,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: FleetSpace.sm,
          vertical: FleetSpace.xs,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: foreground),
        ),
      ),
    );
  }
}

class InlineNotice extends StatelessWidget {
  const InlineNotice(this.message, {super.key, this.isError = true});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? FleetColors.error : FleetColors.green;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .09),
          border: Border(left: BorderSide(color: accent, width: 3)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(FleetSpace.md),
          child: Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.check_circle_outline,
                size: 20,
                color: accent,
              ),
              const SizedBox(width: FleetSpace.md),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
  }
}

class BusyIndicator extends StatelessWidget {
  const BusyIndicator({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 20,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: color,
      semanticsLabel: 'Memuat',
    ),
  );
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => FleetPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: FleetColors.red, size: 26),
        const SizedBox(height: FleetSpace.lg),
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: FleetSpace.xs),
        Text(description, style: const TextStyle(color: FleetColors.muted)),
      ],
    ),
  );
}

class LogisticsArtwork extends StatelessWidget {
  const LogisticsArtwork({super.key, this.alignment = Alignment.center});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/logistics-yard.jpg',
    alignment: alignment,
    fit: BoxFit.cover,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const ColoredBox(
      color: FleetColors.alternate,
      child: Center(
        child: Icon(
          Icons.local_shipping_outlined,
          size: 64,
          color: FleetColors.red,
        ),
      ),
    ),
  );
}
