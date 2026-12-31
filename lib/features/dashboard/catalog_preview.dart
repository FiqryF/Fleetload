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
    return ClipRRect(
      borderRadius: FleetRadius.hero,
      child: Container(
        constraints: const BoxConstraints(minHeight: 136),
        decoration: BoxDecoration(
          color: dark ? FleetColors.ink : FleetColors.redDark,
          boxShadow: FleetShadows.bento,
        ),
        child: Stack(
          children: [
            Positioned.fill(child: artwork),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: dark
                        ? const [
                            Color(0xEB1C1C1C),
                            Color(0xBA1C1C1C),
                            Color(0x3D1C1C1C),
                          ]
                        : const [
                            Color(0xEB76241F),
                            Color(0xB876241F),
                            Color(0x331C1C1C),
                          ],
                    stops: const [0.0, 0.56, 1.0],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(FleetSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: text.headlineSmall?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: FleetSpace.xs),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Text(
                      detail,
                      style: text.bodyMedium?.copyWith(
                        color: const Color(0xFFF3ECE8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
