import 'package:material_ui/material_ui.dart';

class ViewerSurface extends StatelessWidget {
  const ViewerSurface({super.key, required this.commands});

  final ValueNotifier<Map<String, Object?>?> commands;

  @override
  Widget build(BuildContext context) =>
      const Center(child: Text('Penampil tersedia di Web dan Android.'));
}
