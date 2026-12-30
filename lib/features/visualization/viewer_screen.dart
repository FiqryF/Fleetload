import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import '../../core/storage/account_cache.dart';
import '../../core/widgets/ui.dart';
import 'viewer_surface.dart';

class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> {
  static const _cacheKey = 'viewer_camera_preset';
  static const _labels = {
    'atas': 'Atas',
    'kanan': 'Kanan',
    'kiri': 'Kiri',
    'belakang': 'Belakang',
  };
  final _commands = ValueNotifier<Map<String, Object?>?>(null);
  String? _selected;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(cacheProvider).read(widget.accountId, _cacheKey);
    if (saved is String && _labels.containsKey(saved)) {
      _selected = saved;
      _send('camera', preset: saved);
    }
  }

  void _send(String type, {String? preset}) {
    _commands.value = {'version': 1, 'type': type, 'preset': ?preset};
  }

  Future<void> _selectCamera(String preset) async {
    setState(() {
      _selected = preset;
      _saveFailed = false;
    });
    _send('camera', preset: preset);
    try {
      await ref.read(cacheProvider).write(widget.accountId, _cacheKey, preset);
    } catch (_) {
      if (mounted && _selected == preset) setState(() => _saveFailed = true);
    }
  }

  @override
  void dispose() {
    _commands.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Pratinjau muatan 3D',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 6),
      const Text(
        'Model dan kotak contoh. Seret untuk memutar, gulir atau cubit untuk memperbesar.',
      ),
      const SizedBox(height: FleetSpace.md),
      DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: FleetColors.border),
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).width >= FleetSpace.desktop
              ? 430
              : 300,
          width: double.infinity,
          child: ViewerSurface(commands: _commands),
        ),
      ),
      const SizedBox(height: FleetSpace.md),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in _labels.entries)
            Semantics(
              selected: _selected == entry.key,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: FleetColors.ink,
                  backgroundColor: _selected == entry.key
                      ? FleetColors.redWash
                      : null,
                ),
                onPressed: () => _selectCamera(entry.key),
                child: Text(entry.value),
              ),
            ),
          FilledButton.tonal(
            onPressed: () => _send('animate'),
            child: const Text('Gerakkan kotak'),
          ),
        ],
      ),
      if (_saveFailed)
        const InlineNotice('Pilihan kamera gagal disimpan di perangkat ini.'),
    ],
  );
}
