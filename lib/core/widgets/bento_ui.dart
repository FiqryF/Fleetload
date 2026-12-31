import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import 'asset_catalog.dart';

/// Elevated borderless Bento container using a soft warm-tinted shadow.
class FleetBentoTile extends StatelessWidget {
  const FleetBentoTile({
    super.key,
    required this.child,
    this.color = FleetColors.surface,
    this.padding = const EdgeInsets.all(FleetSpace.lg),
    this.borderRadius = FleetRadius.panel,
    this.elevated = true,
    this.onTap,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final bool elevated;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius,
        boxShadow: elevated ? FleetShadows.bento : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                borderRadius: borderRadius,
                child: content,
              ),
      ),
    );
  }
}

/// Editorial photographic hero tile with guaranteed WCAG AA dark scrim.
class FleetPhotoHero extends StatelessWidget {
  const FleetPhotoHero({
    super.key,
    required this.photoKey,
    required this.title,
    this.label,
    this.subtitle,
    this.actions,
    this.minHeight = 200,
    this.alignment = Alignment.center,
    this.trailing,
  });

  final String photoKey;
  final String title;
  final String? label;
  final String? subtitle;
  final List<Widget>? actions;
  final double minHeight;
  final Alignment alignment;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: FleetRadius.hero,
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        decoration: const BoxDecoration(
          color: FleetColors.ink,
          boxShadow: FleetShadows.bento,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                editorialPhotoAsset(photoKey),
                fit: BoxFit.cover,
                alignment: alignment,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => Image.asset(
                  editorialFallbackAsset(photoKey),
                  fit: BoxFit.cover,
                  alignment: alignment,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: FleetColors.ink),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xEB1C1C1C),
                      Color(0xBD1C1C1C),
                      Color(0x471C1C1C),
                    ],
                    stops: [0.0, 0.56, 1.0],
                  ),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Color(0x881C1C1C),
                      Color(0x001C1C1C),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(FleetSpace.xl),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (label != null) ...[
                          Text(
                            label!,
                            style: typography.labelMedium?.copyWith(
                              color: FleetColors.warm,
                            ),
                          ),
                          const SizedBox(height: FleetSpace.xs),
                        ],
                        Text(
                          title,
                          style: typography.headlineMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: FleetSpace.xs),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Text(
                              subtitle!,
                              style: typography.bodyMedium?.copyWith(
                                color: const Color(0xFFEAE7E1),
                              ),
                            ),
                          ),
                        ],
                        if (actions != null && actions!.isNotEmpty) ...[
                          const SizedBox(height: FleetSpace.lg),
                          Wrap(
                            spacing: FleetSpace.sm,
                            runSpacing: FleetSpace.sm,
                            children: actions!,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: FleetSpace.lg),
                    trailing!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom pill segmented control without Material 3 checkmark clutter.
class FleetSegmentedControl<T> extends StatelessWidget {
  const FleetSegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.dark = false,
    this.expand = false,
  });

  final List<({T value, String label, IconData? icon})> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool dark;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final trackColor = dark
        ? Colors.white.withValues(alpha: 0.12)
        : FleetColors.alternate;
    final activeBg = dark ? FleetColors.red : FleetColors.ink;
    final activeFg = Colors.white;
    final inactiveFg = dark ? const Color(0xFFD5D2CC) : FleetColors.muted;
    final reduce = MediaQuery.disableAnimationsOf(context);

    Widget buildItem(({T value, String label, IconData? icon}) opt) {
      final isSelected = opt.value == selected;
      final item = Semantics(
        button: true,
        selected: isSelected,
        child: Material(
          color: Colors.transparent,
          borderRadius: FleetRadius.pill,
          child: InkWell(
            onTap: () => onChanged(opt.value),
            borderRadius: FleetRadius.pill,
            child: AnimatedContainer(
              duration: reduce ? Duration.zero : FleetMotion.standard,
              curve: FleetMotion.curve,
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(
                horizontal: FleetSpace.md,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: isSelected ? activeBg : Colors.transparent,
                borderRadius: FleetRadius.pill,
              ),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (opt.icon != null) ...[
                    Icon(
                      opt.icon,
                      size: 16,
                      color: isSelected ? activeFg : inactiveFg,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      opt.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: isSelected ? activeFg : inactiveFg,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      return expand ? Expanded(child: item) : item;
    }

    final inner = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [for (final opt in options) buildItem(opt)],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: FleetRadius.pill,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: expand
            ? inner
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: inner,
              ),
      ),
    );
  }
}

/// Tactile filter/action pill without M3 checkmarks.
class FleetFilterPill extends StatelessWidget {
  const FleetFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.dark = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? (dark ? FleetColors.red : FleetColors.ink)
        : (dark ? Colors.white.withValues(alpha: 0.12) : FleetColors.surface);
    final fg = selected
        ? Colors.white
        : (dark ? const Color(0xFFE5E2DC) : FleetColors.ink);
    final borderColor = selected
        ? Colors.transparent
        : (dark ? Colors.white24 : const Color(0xFFDAD6CE));

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: FleetRadius.pill,
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: fg,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Unified Bento slab displaying metrics divided by clean hairlines.
class FleetMetricSlab extends StatelessWidget {
  const FleetMetricSlab({
    super.key,
    required this.metrics,
    this.dark = false,
  });

  final List<(String label, String value)> metrics;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final bg = dark ? FleetColors.ink : FleetColors.surface;
    final valueColor = dark ? Colors.white : FleetColors.ink;
    final labelColor = dark ? FleetColors.warm : FleetColors.muted;
    final dividerColor = dark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFFEBE8E3);

    return FleetBentoTile(
      color: bg,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final columns = bounds.maxWidth >= 680
              ? (metrics.length <= 4 ? metrics.length : 4)
              : 2;
          final rows = (metrics.length / columns).ceil();
          return Column(
            children: [
              for (var r = 0; r < rows; r++) ...[
                if (r > 0) Divider(height: 1, color: dividerColor),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) VerticalDivider(width: 1, color: dividerColor),
                        Expanded(
                          child: (r * columns + c) < metrics.length
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: FleetSpace.lg,
                                    vertical: 14,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        metrics[r * columns + c].$2,
                                        style: text.headlineSmall?.copyWith(
                                          color: valueColor,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        metrics[r * columns + c].$1,
                                        style: text.bodySmall?.copyWith(
                                          color: labelColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Clean rounded horizontal progress bar with tabular readout.
class FleetProgressTrack extends StatelessWidget {
  const FleetProgressTrack({
    super.key,
    required this.value,
    this.label,
    this.valueText,
    this.color = FleetColors.red,
    this.dark = false,
    this.height = 8,
  });

  final double value;
  final String? label;
  final String? valueText;
  final Color color;
  final bool dark;
  final double height;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final clamped = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final trackColor = dark
        ? Colors.white.withValues(alpha: 0.16)
        : FleetColors.alternate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null || valueText != null) ...[
          Row(
            children: [
              if (label != null)
                Expanded(
                  child: Text(
                    label!,
                    style: text.bodySmall?.copyWith(
                      color: dark ? const Color(0xFFE5E2DC) : FleetColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (valueText != null)
                Text(
                  valueText!,
                  style: text.bodySmall?.copyWith(
                    color: dark ? FleetColors.warm : FleetColors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        ClipRRect(
          borderRadius: FleetRadius.pill,
          child: SizedBox(
            height: height,
            child: ColoredBox(
              color: trackColor,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: clamped,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: FleetRadius.pill,
                    ),
                    child: SizedBox(height: height, width: double.infinity),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Crisp CustomPainter utilization gauge for actual volume/weight metrics.
class FleetRingGauge extends StatelessWidget {
  const FleetRingGauge({
    super.key,
    required this.percent,
    required this.label,
    this.size = 76,
    this.strokeWidth = 7,
    this.color = FleetColors.red,
    this.trackColor,
    this.dark = false,
  });

  final double percent;
  final String label;
  final double size;
  final double strokeWidth;
  final Color color;
  final Color? trackColor;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final safe = percent.isFinite ? percent.clamp(0.0, 100.0) : 0.0;
    final resolvedTrack =
        trackColor ??
        (dark ? Colors.white.withValues(alpha: 0.16) : FleetColors.warm);
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _RingGaugePainter(
              fraction: safe / 100,
              color: color,
              trackColor: resolvedTrack,
              strokeWidth: strokeWidth,
            ),
            child: Center(
              child: Text(
                '${safe.round()}%',
                style: text.titleSmall?.copyWith(
                  color: dark ? Colors.white : FleetColors.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          textAlign: TextAlign.center,
          style: text.labelMedium?.copyWith(
            color: dark ? FleetColors.warm : FleetColors.ink,
          ),
        ),
      ],
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  const _RingGaugePainter({
    required this.fraction,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double fraction;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (fraction > 0) {
      final arcPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = strokeWidth;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingGaugePainter old) =>
      old.fraction != fraction ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}

/// Consistent section header used across Bento stacks.
class FleetSectionHeader extends StatelessWidget {
  const FleetSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.step,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? step;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (step != null) ...[
          DecoratedBox(
            decoration: const BoxDecoration(
              color: FleetColors.redWash,
              borderRadius: FleetRadius.control,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(
                step!,
                style: text.labelLarge?.copyWith(
                  color: FleetColors.redDark,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: FleetSpace.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: text.bodySmall?.copyWith(color: FleetColors.muted),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
