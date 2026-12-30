import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import 'allocation_viewer_panel.dart';

class ViewerScreen extends StatelessWidget {
  const ViewerScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Katalog & Pratinjau 3D',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: FleetSpace.xs),
      const Text(
        'Model kendaraan FleetLoad asli (GLB). Seret untuk memutar, gulir atau cubit untuk memperbesar. Tidak ada muatan contoh fiktif yang ditambahkan.',
      ),
      const SizedBox(height: FleetSpace.md),
      AllocationViewerPanel(
        accountId: accountId,
        readOnly: true,
      ),
    ],
  );
}
