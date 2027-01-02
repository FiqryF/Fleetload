import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';

class Brand extends StatelessWidget {
  const Brand({super.key, this.height = 26});

  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/fleetload-wordmark.png',
    width: height * (142 / 27),
    height: height,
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
    decoration: const BoxDecoration(
      color: FleetColors.surface,
      borderRadius: FleetRadius.panel,
      boxShadow: FleetShadows.bento,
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
    final text = Theme.of(context).textTheme;
    final (foreground, background) = switch (tone) {
      StatusTone.neutral => (FleetColors.inkSoft, FleetColors.alternate),
      StatusTone.success => (const Color(0xFF1F5132), const Color(0xFFE4F1E7)),
      StatusTone.warning => (const Color(0xFF6B4204), const Color(0xFFFBF0D6)),
      StatusTone.error => (FleetColors.redDark, FleetColors.redWash),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: kIsWeb
            ? const BorderRadius.all(Radius.circular(6))
            : FleetRadius.pill,
        color: background,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          style: (kIsWeb ? text.labelSmall : text.labelMedium)?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w600,
          ),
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
    final accent = isError ? FleetColors.redDark : const Color(0xFF1F5132);
    final bg = isError ? FleetColors.redWash : const Color(0xFFE4F1E7);
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: bg, borderRadius: FleetRadius.control),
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
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(color: accent, fontWeight: FontWeight.w500),
                ),
              ),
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
        DecoratedBox(
          decoration: const BoxDecoration(
            color: FleetColors.redWash,
            borderRadius: FleetRadius.control,
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: FleetColors.red, size: 24),
          ),
        ),
        const SizedBox(height: FleetSpace.md),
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
