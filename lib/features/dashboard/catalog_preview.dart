import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';

class CatalogHero extends StatelessWidget {
  const CatalogHero({
    super.key,
    required this.title,
    required this.detail,
    required this.artwork,
    this.dark = false,
  });

  final String title;
  final String detail;
  final Widget artwork;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final description = Padding(
      padding: const EdgeInsets.all(FleetSpace.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: text.headlineSmall?.copyWith(
              color: dark ? Colors.white : FleetColors.ink,
            ),
          ),
          const SizedBox(height: FleetSpace.sm),
          Text(
            detail,
            style: text.bodyMedium?.copyWith(
              color: dark ? FleetColors.warm : FleetColors.redDark,
            ),
          ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: FleetRadius.hero,
      child: ColoredBox(
        color: dark ? FleetColors.ink : FleetColors.redWash,
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 650) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 4, child: description),
                    Expanded(
                      flex: 6,
                      child: SizedBox(height: 224, child: artwork),
                    ),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(aspectRatio: 2.35, child: artwork),
                description,
              ],
            );
          },
        ),
      ),
    );
  }
}
