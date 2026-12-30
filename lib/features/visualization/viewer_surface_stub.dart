import 'package:material_ui/material_ui.dart';

import 'viewer_bridge.dart';

class ViewerSurface extends StatelessWidget {
  const ViewerSurface({
    super.key,
    required this.bus,
    this.onEvent,
  });

  final ViewerCommandBus bus;
  final ValueChanged<Map<String, Object?>>? onEvent;

  @override
  Widget build(BuildContext context) =>
      const Center(child: Text('Penampil tersedia di Web dan Android.'));
}
