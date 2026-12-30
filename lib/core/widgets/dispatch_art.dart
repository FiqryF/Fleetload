import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';

/// A local still shared by the authentication and administration entry points.
class DispatchArt extends StatelessWidget {
  const DispatchArt({super.key, this.alignment = Alignment.center});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: FleetColors.ink,
    child: Image.asset(
      'assets/images/dispatch-night.jpg',
      alignment: alignment,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.expand(),
    ),
  );
}

class FleetEmblem extends StatelessWidget {
  const FleetEmblem({super.key, this.width = 28});

  final double width;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/fleetload-emblem.png',
    width: width,
    excludeFromSemantics: true,
  );
}
