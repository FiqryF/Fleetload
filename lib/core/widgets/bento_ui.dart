import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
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

class FleetQuickAccessTile extends StatelessWidget {
  const FleetQuickAccessTile({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.minHeight = 72,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FleetBentoTile(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: FleetRadius.panel,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Color(0x1AA52D26),
                Color(0x08A52D26),
                Colors.transparent,
              ],
              stops: [0.0, 0.42, 0.85],
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: FleetSpace.md,
                vertical: 12,
              ),
              child: Row(
                children: [
                  Icon(icon, color: FleetColors.red, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color: FleetColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: FleetColors.muted,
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

/// Gradient presets aligned with FleetLoad's industrial palette.
abstract final class FleetMetricGradients {
  static const red = <Color>[Color(0xFFC23B32), Color(0xFF76241F)];
  static const green = <Color>[Color(0xFF4B9464), Color(0xFF285C3A)];
  static const charcoal = <Color>[Color(0xFF3E3D3A), Color(0xFF1C1C1C)];
  static const amber = <Color>[Color(0xFFD69428), Color(0xFF965E09)];
}

/// Typed metric entry with optional left gradient icon badge.
class FleetMetricItem {
  const FleetMetricItem({
    required this.label,
    required this.value,
    this.icon,
    this.gradient = FleetMetricGradients.red,
  });

  final String label;
  final String value;
  final IconData? icon;
  final List<Color> gradient;
}

/// Unified Bento slab displaying metrics divided by clean hairlines.
class FleetMetricSlab extends StatelessWidget {
  FleetMetricSlab({
    super.key,
    required List<(String label, String value)> metrics,
    this.dark = false,
  }) : items = [
         for (final (label, value) in metrics)
           FleetMetricItem(label: label, value: value),
       ];

  const FleetMetricSlab.rich({
    super.key,
    required this.items,
    this.dark = false,
  });

  final List<FleetMetricItem> items;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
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
      child: ClipRRect(
        borderRadius: FleetRadius.panel,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final columns = bounds.maxWidth >= 680
                ? (items.length <= 4 ? items.length : 4)
                : 2;
            final rows = (items.length / columns).ceil();
            return Column(
              children: [
                for (var r = 0; r < rows; r++) ...[
                  if (r > 0) Divider(height: 1, color: dividerColor),
                  Builder(
                    builder: (_) {
                      final start = r * columns;
                      final end = math.min(start + columns, items.length);
                      final rowItems = items.sublist(start, end);
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var c = 0; c < rowItems.length; c++) ...[
                              if (c > 0)
                                VerticalDivider(width: 1, color: dividerColor),
                              Expanded(
                                child: _MetricCell(
                                  item: rowItems[c],
                                  valueColor: valueColor,
                                  labelColor: labelColor,
                                  dark: dark,
                                  text: text,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.item,
    required this.valueColor,
    required this.labelColor,
    required this.dark,
    required this.text,
  });

  final FleetMetricItem item;
  final Color valueColor;
  final Color labelColor;
  final bool dark;
  final TextTheme text;

  @override
  Widget build(BuildContext context) {
    final iconColor = dark ? FleetColors.warm : FleetColors.red;
    final gradientColors = dark
        ? const <Color>[Color(0x38A52D26), Color(0x12A52D26), Colors.transparent]
        : const <Color>[Color(0x1AA52D26), Color(0x08A52D26), Colors.transparent];

    final textCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          item.value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.headlineSmall?.copyWith(
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          item.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(color: labelColor),
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: gradientColors,
          stops: const [0.0, 0.42, 0.82],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: FleetSpace.md,
          vertical: 14,
        ),
        child: item.icon == null
            ? textCol
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(item.icon, size: 22, color: iconColor),
                  const SizedBox(width: 10),
                  Expanded(child: textCol),
                ],
              ),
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
    this.centerText,
    this.sublabel,
    this.size = 82,
    this.strokeWidth = 7.5,
    this.color = FleetColors.red,
    this.trackColor,
    this.dark = false,
  });

  final double percent;
  final String label;
  final String? centerText;
  final String? sublabel;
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
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    centerText ?? '${safe.round()}%',
                    style: text.titleSmall?.copyWith(
                      color: dark ? Colors.white : FleetColors.ink,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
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
            fontWeight: FontWeight.w700,
          ),
        ),
        if (sublabel != null)
          Text(
            sublabel!,
            textAlign: TextAlign.center,
            style: text.labelSmall?.copyWith(
              color: dark ? const Color(0xFFD5D2CC) : FleetColors.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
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

/// Circular action descriptor used inside [FleetReferenceHero].
class FleetHeroAction {
  const FleetHeroAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
}

/// Fresh role-aware hero inspired by modern fintech cards:
/// full-bleed rounded-bottom container on mobile, role editorial photo with
/// Charcoal-to-Industrial-Red gradient scrim, top utility circles, and bottom
/// row of circular frosted quick actions + standout cream pill CTA.
class FleetReferenceHero extends StatelessWidget {
  const FleetReferenceHero({
    super.key,
    required this.photoKey,
    required this.topLeading,
    required this.title,
    this.subtitle,
    this.caption,
    this.topActions = const [],
    this.quickActions = const [],
    this.primaryAction,
    this.fullBleedTop = false,
    this.minHeight = 228,
    this.alignment = Alignment.center,
  });

  final String photoKey;
  final Widget topLeading;
  final String title;
  final String? subtitle;
  final String? caption;
  final List<FleetHeroAction> topActions;
  final List<FleetHeroAction> quickActions;
  final ({String label, IconData icon, VoidCallback onTap})? primaryAction;
  final bool fullBleedTop;
  final double minHeight;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    final radius = fullBleedTop
        ? const BorderRadius.vertical(bottom: Radius.circular(34))
        : const BorderRadius.all(Radius.circular(30));

    final card = ClipRRect(
      borderRadius: radius,
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        decoration: BoxDecoration(
          color: FleetColors.redDark,
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x2876241F),
              blurRadius: 28,
              offset: Offset(0, 12),
            ),
            BoxShadow(
              color: Color(0x141C1C1C),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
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
                      const ColoredBox(color: FleetColors.redDark),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xDC1C1C1C),
                      Color(0xBE76241F),
                      Color(0xD4A52D26),
                    ],
                    stops: [0.0, 0.54, 1.0],
                  ),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x451C1C1C),
                      Color(0x001C1C1C),
                      Color(0x521C1C1C),
                    ],
                    stops: [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
            SafeArea(
              top: fullBleedTop,
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  fullBleedTop ? 22 : 30,
                  fullBleedTop ? 16 : 26,
                  fullBleedTop ? 22 : 30,
                  fullBleedTop ? 26 : 30,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: topLeading),
                        for (var i = 0; i < topActions.length; i++) ...[
                          const SizedBox(width: 8),
                          _HeroCircleButton(
                            action: topActions[i],
                            size: 44,
                            outlined: true,
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: fullBleedTop ? 26 : 36),
                    if (subtitle != null) ...[
                      Text(
                        subtitle!,
                        style: typography.labelLarge?.copyWith(
                          color: const Color(0xFFF3DDD6),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      title,
                      style:
                          (fullBleedTop
                                  ? typography.headlineLarge
                                  : typography.displayMedium)
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                height: 1.06,
                                fontSize: fullBleedTop ? 30 : 38,
                              ),
                    ),
                    if (caption != null) ...[
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Text(
                          caption!,
                          style: typography.bodyMedium?.copyWith(
                            color: const Color(0xFFF5E6E1),
                          ),
                        ),
                      ),
                    ],
                    if (quickActions.isNotEmpty || primaryAction != null) ...[
                      SizedBox(height: fullBleedTop ? 20 : 24),
                      Row(
                        children: [
                          for (var i = 0; i < quickActions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            _HeroCircleButton(
                              action: quickActions[i],
                              size: 48,
                              outlined: false,
                            ),
                          ],
                          if (primaryAction case final cta?) ...[
                            if (quickActions.isNotEmpty)
                              const SizedBox(width: 12),
                            Expanded(
                              child: Semantics(
                                button: true,
                                label: cta.label,
                                child: Material(
                                  color: const Color(0xFFFFF8F2),
                                  borderRadius: FleetRadius.pill,
                                  elevation: 0,
                                  child: InkWell(
                                    onTap: cta.onTap,
                                    borderRadius: FleetRadius.pill,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minHeight: 48,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              cta.icon,
                                              size: 18,
                                              color: FleetColors.redDark,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  cta.label,
                                                  maxLines: 1,
                                                  softWrap: false,
                                                  style: typography.labelLarge
                                                      ?.copyWith(
                                                        color:
                                                            FleetColors.redDark,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!fullBleedTop) return card;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: card,
    );
  }
}

class _HeroCircleButton extends StatelessWidget {
  const _HeroCircleButton({
    required this.action,
    required this.size,
    required this.outlined,
  });

  final FleetHeroAction action;
  final double size;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: action.tooltip,
      child: Semantics(
        button: true,
        label: action.tooltip,
        excludeSemantics: true,
        child: Material(
          color: Colors.white.withValues(alpha: outlined ? 0.12 : 0.22),
          shape: CircleBorder(
            side: outlined
                ? BorderSide(color: Colors.white.withValues(alpha: 0.32))
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: action.onTap,
            customBorder: const CircleBorder(),
            splashColor: Colors.white24,
            child: SizedBox.square(
              dimension: size,
              child: Icon(action.icon, size: 20, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated white floating bottom navigation bar with a sliding concave
/// Bézier top notch, floating Industrial Red droplet dot, smooth outlined-to-
/// filled icon morph, and accessible single-line labels.
class FleetNotchedBottomNav extends StatefulWidget {
  const FleetNotchedBottomNav({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
  });

  final List<RoleTab> tabs;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  State<FleetNotchedBottomNav> createState() => _FleetNotchedBottomNavState();
}

class _FleetNotchedBottomNavState extends State<FleetNotchedBottomNav>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;
  double _fromIndex = 0;
  double _toIndex = 0;

  int get _safeIndex => widget.tabs.isEmpty
      ? 0
      : widget.currentIndex.clamp(0, widget.tabs.length - 1);

  double get _visualIndex =>
      _fromIndex + (_toIndex - _fromIndex) * _curved.value;

  @override
  void initState() {
    super.initState();
    _fromIndex = _safeIndex.toDouble();
    _toIndex = _fromIndex;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1,
    );
    _curved = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  }

  @override
  void didUpdateWidget(covariant FleetNotchedBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = _safeIndex.toDouble();
    if ((_toIndex - target).abs() > 0.001) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _fromIndex = target;
        _toIndex = target;
        _controller.value = 1;
      } else {
        // Retarget smoothly from current interpolated position on rapid taps.
        _fromIndex = _visualIndex;
        _toIndex = target;
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final safeIndex = _safeIndex;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final moving = (_toIndex - _fromIndex).abs() > 0.01;
        final travel = moving ? math.sin(math.pi * _controller.value) : 0.0;
        return SizedBox(
          height: 76,
          child: CustomPaint(
            painter: _NotchedNavBarPainter(
              animatedIndex: _visualIndex,
              travelProgress: travel,
              itemCount: widget.tabs.length,
              barColor: FleetColors.surface,
              dotColor: FleetColors.red,
            ),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 15, 0, 5),
        child: Row(
          children: [
            for (var index = 0; index < widget.tabs.length; index++)
              Expanded(
                child: _NotchedNavItem(
                  tab: widget.tabs[index],
                  selected: safeIndex == index,
                  onTap: () => widget.onTap(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotchedNavBarPainter extends CustomPainter {
  const _NotchedNavBarPainter({
    required this.animatedIndex,
    required this.travelProgress,
    required this.itemCount,
    required this.barColor,
    required this.dotColor,
  });

  final double animatedIndex;
  final double travelProgress;
  final int itemCount;
  final Color barColor;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (itemCount <= 0 || size.width <= 0) return;

    const top = 11.0;
    const cornerRadius = 16.0;
    final bottom = size.height;
    final width = size.width;

    final itemWidth = width / itemCount;
    final rawCenterX = (animatedIndex + 0.5) * itemWidth;
    const notchHalf = 17.5;
    final notchDepth = 11.0 - 2.2 * travelProgress;
    final minX = cornerRadius + notchHalf;
    final maxX = width - cornerRadius - notchHalf;
    final cx = minX <= maxX ? rawCenterX.clamp(minX, maxX) : width / 2;

    final path = Path()
      ..moveTo(cornerRadius, top)
      ..lineTo(cx - notchHalf, top)
      ..cubicTo(
        cx - notchHalf * 0.56,
        top,
        cx - notchHalf * 0.30,
        top + notchDepth,
        cx,
        top + notchDepth,
      )
      ..cubicTo(
        cx + notchHalf * 0.30,
        top + notchDepth,
        cx + notchHalf * 0.56,
        top,
        cx + notchHalf,
        top,
      )
      ..lineTo(width - cornerRadius, top)
      ..arcToPoint(
        Offset(width, top + cornerRadius),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(width, bottom - cornerRadius)
      ..arcToPoint(
        Offset(width - cornerRadius, bottom),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(cornerRadius, bottom)
      ..arcToPoint(
        Offset(0, bottom - cornerRadius),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(0, top + cornerRadius)
      ..arcToPoint(
        Offset(cornerRadius, top),
        radius: const Radius.circular(cornerRadius),
      )
      ..close();

    // Two-layer warm ambient shadow under the floating white pill.
    canvas.drawPath(
      path.shift(const Offset(0, 7)),
      Paint()
        ..color = const Color(0x1A1C1C1C)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.drawPath(
      path.shift(const Offset(0, 2)),
      Paint()
        ..color = const Color(0x0E1C1C1C)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    canvas.drawPath(path, Paint()..color = barColor);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFEAE7E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );

    // Floating droplet dot with subtle arc hop and soft glow.
    final dotCenter = Offset(
      rawCenterX.clamp(12.0, width - 12.0),
      7.0 - 3.5 * travelProgress,
    );
    final dotRadius = 4.0 - 0.5 * travelProgress;
    canvas.drawCircle(
      dotCenter.translate(0, 1.5),
      dotRadius + 1.0,
      Paint()
        ..color = dotColor.withValues(alpha: 0.20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(dotCenter, dotRadius, Paint()..color = dotColor);
  }

  @override
  bool shouldRepaint(_NotchedNavBarPainter old) =>
      old.animatedIndex != animatedIndex ||
      old.travelProgress != travelProgress ||
      old.itemCount != itemCount ||
      old.barColor != barColor ||
      old.dotColor != dotColor;
}

class _NotchedNavItem extends StatelessWidget {
  const _NotchedNavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final RoleTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 220);
    final iconColor = selected ? FleetColors.red : const Color(0xFF827D76);
    final textColor = selected ? FleetColors.redDark : const Color(0xFF6B6862);

    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          splashColor: FleetColors.redWash,
          highlightColor: FleetColors.redWash.withValues(alpha: 0.40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedSlide(
                    offset: selected ? const Offset(0, -0.04) : Offset.zero,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: SizedBox(
                      height: 24,
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: duration,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: 0.88,
                                end: 1.0,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Icon(
                            selected ? tab.activeIcon : tab.icon,
                            key: ValueKey(selected),
                            size: selected ? 23 : 21,
                            color: iconColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: textColor,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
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

class FleetQuickAccessTile extends StatelessWidget {
  const FleetQuickAccessTile({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.minHeight = 72,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FleetBentoTile(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: FleetRadius.panel,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Color(0x1AA52D26),
                Color(0x08A52D26),
                Colors.transparent,
              ],
              stops: [0.0, 0.42, 0.85],
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: FleetSpace.md,
                vertical: 12,
              ),
              child: Row(
                children: [
                  Icon(icon, color: FleetColors.red, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color: FleetColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: FleetColors.muted,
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
