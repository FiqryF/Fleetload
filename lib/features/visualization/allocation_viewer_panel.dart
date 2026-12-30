import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import '../../core/storage/account_cache.dart';
import '../../core/widgets/ui.dart';
import '../allocation/domain/allocation_models.dart';
import '../allocation/domain/allocation_viewer_contract.dart';
import '../inventory/inventory_data.dart';
import 'viewer_bridge.dart';
import 'viewer_surface.dart';

/// Production interactive 3D viewer powered by Blender GLB models and Three.js.
///
/// - When [allocation] is provided: renders the exact computed allocation
///   coordinates, orientations, and loading sequence (`loading_order`).
/// - When [allocation] is null: showcase mode displaying any of the 6 FleetLoad
///   truck GLB models (explicitly labeled with no fake cargo geometry).
class AllocationViewerPanel extends ConsumerStatefulWidget {
  const AllocationViewerPanel({
    super.key,
    required this.accountId,
    this.allocation,
    this.initialVehicleType = 'box_truck',
    this.selectedPlacementId,
    this.onPlacementSelected,
    this.readOnly = true,
    this.showVehicleSwitcher = true,
    this.busOverride,
  });

  final String accountId;
  final LoadAllocationResult? allocation;
  final String initialVehicleType;
  final String? selectedPlacementId;
  final ValueChanged<String?>? onPlacementSelected;
  final bool readOnly;
  final bool showVehicleSwitcher;

  /// Optional injected command bus used by automated widget tests.
  final ViewerCommandBus? busOverride;

  @override
  ConsumerState<AllocationViewerPanel> createState() =>
      _AllocationViewerPanelState();
}

class _AllocationViewerPanelState extends ConsumerState<AllocationViewerPanel> {
  static const _cacheKey = 'viewer_camera_preset_v2';
  static const _cameraLabels = <(String, String)>[
    ('perspective', 'Perspektif'),
    ('top', 'Atas'),
    ('left', 'Kiri'),
    ('right', 'Kanan'),
    ('rear', 'Belakang'),
  ];
  static const _speeds = <num>[0.5, 1, 2];

  late final ViewerCommandBus _bus;
  late final bool _ownsBus;
  late String _vehicleType;
  String _preset = 'perspective';
  String _mode = 'cutaway';
  String _playbackMode = 'loading';
  String _playbackStatus = 'idle';
  int _currentStep = 0;
  int _totalSteps = 0;
  num _speed = 1;
  String? _selectedId;
  String? _viewerError;
  String? _viewerWarning;
  bool _loadingModel = true;

  @override
  void initState() {
    super.initState();
    _ownsBus = widget.busOverride == null;
    _bus = widget.busOverride ?? ViewerCommandBus();
    _vehicleType =
        (widget.allocation?.fleetSnapshot['vehicle_type'] as String?) ??
        widget.initialVehicleType;
    _selectedId = widget.selectedPlacementId;
    _totalSteps = widget.allocation?.allocatedUnits.length ?? 0;
    _currentStep = _totalSteps;

    try {
      final saved = ref.read(cacheProvider).read(widget.accountId, _cacheKey);
      if (saved is String && _cameraLabels.any((e) => e.$1 == saved)) {
        _preset = saved;
      }
    } catch (_) {
      // Cache may be unavailable in isolated widget tests.
    }

    _pushInitialScene();
  }

  @override
  void didUpdateWidget(covariant AllocationViewerPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allocation != widget.allocation) {
      _vehicleType =
          (widget.allocation?.fleetSnapshot['vehicle_type'] as String?) ??
          widget.initialVehicleType;
      _totalSteps = widget.allocation?.allocatedUnits.length ?? 0;
      _currentStep = _totalSteps;
      _playbackStatus = 'idle';
      _pushInitialScene();
    } else if (widget.allocation == null &&
        oldWidget.initialVehicleType != widget.initialVehicleType) {
      _vehicleType = widget.initialVehicleType;
      _pushInitialScene();
    } else if (oldWidget.selectedPlacementId != widget.selectedPlacementId &&
        widget.selectedPlacementId != _selectedId) {
      _selectedId = widget.selectedPlacementId;
      _bus.send({
        'version': 2,
        'type': 'selectCargo',
        'placementId': _selectedId,
      });
    }
  }

  void _pushInitialScene() {
    _loadingModel = widget.busOverride == null && _bus.isReady;
    _viewerError = null;
    _viewerWarning = null;
    final alloc = widget.allocation;
    if (alloc != null) {
      final contract = buildAllocationViewerContract(
        result: alloc,
        vehicleTypeOverride: _vehicleType,
      );
      _bus.send({
        'version': 2,
        'type': 'loadAllocation',
        'payload': contract,
      });
    } else {
      _bus.send({
        'version': 2,
        'type': 'selectVehicle',
        'vehicleType': _vehicleType,
      });
    }
    _bus.send({'version': 2, 'type': 'setVisibilityMode', 'mode': _mode});
    _bus.send({'version': 2, 'type': 'setCamera', 'preset': _preset});
  }

  void _onEvent(Map<String, Object?> event) {
    if (!mounted) return;
    final type = event['type'];
    setState(() {
      switch (type) {
        case 'modelLoaded':
          _loadingModel = false;
          _viewerError = null;
          _totalSteps =
              (event['cargoCount'] as num?)?.toInt() ??
              widget.allocation?.allocatedUnits.length ??
              0;
        case 'viewerWarning':
          _viewerWarning = event['message'] as String?;
        case 'viewerError':
          _loadingModel = false;
          _viewerError =
              (event['message'] as String?) ??
              'Terjadi kendala saat menampilkan model 3D.';
        case 'playbackState':
          _playbackMode = (event['mode'] as String?) ?? _playbackMode;
          _playbackStatus = (event['status'] as String?) ?? _playbackStatus;
          _currentStep = (event['currentStep'] as num?)?.toInt() ?? _currentStep;
          _totalSteps = (event['totalSteps'] as num?)?.toInt() ?? _totalSteps;
          _speed = (event['speed'] as num?) ?? _speed;
        case 'cargoSelected':
          _selectedId = event['placementId'] as String?;
          widget.onPlacementSelected?.call(_selectedId);
      }
    });
  }

  Future<void> _setCamera(String preset) async {
    setState(() {
      if (preset != 'reset') _preset = preset;
    });
    _bus.send({'version': 2, 'type': 'setCamera', 'preset': preset});
    if (preset != 'reset') {
      try {
        await ref.read(cacheProvider).write(widget.accountId, _cacheKey, preset);
      } catch (_) {
        // Ignore cache failures in non-persistent environments.
      }
    }
  }

  void _setMode(String mode) {
    setState(() => _mode = mode);
    _bus.send({'version': 2, 'type': 'setVisibilityMode', 'mode': mode});
  }

  void _selectVehicleShowcase(String vehicleType) {
    if (widget.allocation != null || vehicleType == _vehicleType) return;
    setState(() {
      _vehicleType = vehicleType;
      _loadingModel = true;
      _viewerError = null;
    });
    _bus.send({
      'version': 2,
      'type': 'selectVehicle',
      'vehicleType': vehicleType,
    });
  }

  void _playback(String action, {num? speed, int? step}) {
    _bus.send({
      'version': 2,
      'type': 'playback',
      'action': action,
      'speed': ?speed,
      'step': ?step,
    });
    if (action == 'playLoading') {
      setState(() {
        _playbackMode = 'loading';
        _playbackStatus = 'playing';
      });
    } else if (action == 'playUnloading') {
      setState(() {
        _playbackMode = 'unloading';
        _playbackStatus = 'playing';
      });
    } else if (action == 'pause') {
      setState(() => _playbackStatus = 'paused');
    } else if (action == 'resume') {
      setState(() => _playbackStatus = 'playing');
    } else if (action == 'setSpeed' && speed != null) {
      setState(() => _speed = speed);
    }
  }

  void _deselectCargo() {
    setState(() => _selectedId = null);
    widget.onPlacementSelected?.call(null);
    _bus.send({'version': 2, 'type': 'selectCargo', 'placementId': null});
  }

  PlacedCargoUnit? get _selectedUnit {
    final id = _selectedId;
    final alloc = widget.allocation;
    if (id == null || alloc == null) return null;
    return alloc.allocatedUnits.where((u) => u.placementId == id).firstOrNull;
  }

  Future<void> _openFullscreen() async {
    await showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: FleetColors.background,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              widget.allocation == null
                  ? 'Pratinjau Model 3D'
                  : 'Visualisasi 3D · ${widget.allocation!.allocationCode ?? 'Alokasi'}',
            ),
            leading: IconButton(
              tooltip: 'Tutup layar penuh',
              onPressed: () => Navigator.of(ctx).pop(),
              icon: const Icon(Icons.close),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(FleetSpace.md),
            child: AllocationViewerPanel(
              accountId: widget.accountId,
              allocation: widget.allocation,
              initialVehicleType: _vehicleType,
              readOnly: widget.readOnly,
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (_ownsBus) _bus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= FleetSpace.desktop;
    final alloc = widget.allocation;
    final hasCargo = alloc != null && alloc.allocatedUnits.isNotEmpty;
    final selectedUnit = _selectedUnit;

    final viewport = ClipRRect(
      borderRadius: FleetRadius.hero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: FleetColors.alternate,
          border: Border.all(color: FleetColors.border),
          borderRadius: FleetRadius.hero,
        ),
        child: SizedBox(
          height: wide ? 440 : 320,
          width: double.infinity,
          child: Stack(
            children: [
              Positioned.fill(
                child: ViewerSurface(bus: _bus, onEvent: _onEvent),
              ),
              if (_loadingModel && _viewerError == null)
                const Positioned(
                  left: 12,
                  bottom: 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: FleetColors.ink,
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: FleetSpace.sm,
                        vertical: FleetSpace.xs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: FleetSpace.sm),
                          Text(
                            'Memuat model GLB…',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (alloc == null && !_loadingModel && _viewerError == null)
                const Positioned(
                  left: 12,
                  top: 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xD81C1C1C),
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: FleetSpace.sm,
                        vertical: FleetSpace.xs,
                      ),
                      child: Text(
                        'Kompartemen kosong — belum ada muatan dialokasikan',
                        style: TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top mode & utility bar
        Wrap(
          spacing: FleetSpace.sm,
          runSpacing: FleetSpace.sm,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: FleetSpace.xs,
              children: [
                ChoiceChip(
                  label: const Text('Cutaway'),
                  selected: _mode == 'cutaway',
                  onSelected: (_) => _setMode('cutaway'),
                ),
                ChoiceChip(
                  label: const Text('Eksterior'),
                  selected: _mode == 'exterior',
                  onSelected: (_) => _setMode('exterior'),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Reset kamera',
                  onPressed: () => _setCamera('reset'),
                  icon: const Icon(Icons.center_focus_strong_outlined),
                ),
                IconButton(
                  tooltip: 'Layar penuh',
                  onPressed: _openFullscreen,
                  icon: const Icon(Icons.fullscreen),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: FleetSpace.sm),
        // Camera presets
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (key, label) in _cameraLabels) ...[
                Semantics(
                  selected: _preset == key,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _preset == key
                          ? FleetColors.redWash
                          : FleetColors.surface,
                      side: BorderSide(
                        color: _preset == key
                            ? FleetColors.red
                            : FleetColors.border,
                      ),
                      foregroundColor: _preset == key
                          ? FleetColors.redDark
                          : FleetColors.ink,
                    ),
                    onPressed: () => _setCamera(key),
                    child: Text(label),
                  ),
                ),
                const SizedBox(width: FleetSpace.xs),
              ],
            ],
          ),
        ),
        // Vehicle switcher ONLY in standalone showcase mode
        if (alloc == null && widget.showVehicleSwitcher) ...[
          const SizedBox(height: FleetSpace.md),
          Text(
            'Katalog model 3D (tanpa alokasi aktif)',
            style: text.labelMedium?.copyWith(color: FleetColors.muted),
          ),
          const SizedBox(height: FleetSpace.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in kVehicleModelManifest.values) ...[
                  ChoiceChip(
                    label: Text(entry.displayName),
                    selected: _vehicleType == entry.vehicleType,
                    onSelected: (_) =>
                        _selectVehicleShowcase(entry.vehicleType),
                  ),
                  const SizedBox(width: FleetSpace.xs),
                ],
              ],
            ),
          ),
        ],
        // Playback controls for actual allocated cargo
        if (hasCargo) ...[
          const SizedBox(height: FleetSpace.md),
          DecoratedBox(
            decoration: BoxDecoration(
              color: FleetColors.ink,
              borderRadius: FleetRadius.panel,
            ),
            child: Padding(
              padding: const EdgeInsets.all(FleetSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: FleetSpace.sm,
                    runSpacing: FleetSpace.sm,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: FleetSpace.xs,
                        children: [
                          ChoiceChip(
                            label: const Text('Muat'),
                            selected: _playbackMode != 'unloading',
                            onSelected: (_) => _playback('playLoading'),
                          ),
                          ChoiceChip(
                            label: const Text('Bongkar'),
                            selected: _playbackMode == 'unloading',
                            onSelected: (_) => _playback('playUnloading'),
                          ),
                        ],
                      ),
                      Text(
                        'Langkah $_currentStep / $_totalSteps',
                        style: text.labelMedium?.copyWith(
                          color: FleetColors.warm,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: FleetSpace.sm),
                  Wrap(
                    spacing: FleetSpace.xs,
                    runSpacing: FleetSpace.xs,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Ulangi animasi',
                            color: Colors.white,
                            onPressed: () => _playback('restart'),
                            icon: const Icon(Icons.replay),
                          ),
                          IconButton(
                            tooltip: 'Langkah sebelumnya',
                            color: Colors.white,
                            onPressed: () => _playback('prevStep'),
                            icon: const Icon(Icons.skip_previous),
                          ),
                          IconButton.filled(
                            tooltip: _playbackStatus == 'playing'
                                ? 'Jeda'
                                : 'Putar',
                            style: IconButton.styleFrom(
                              backgroundColor: FleetColors.red,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () {
                              if (_playbackStatus == 'playing') {
                                _playback('pause');
                              } else if (_playbackStatus == 'paused') {
                                _playback('resume');
                              } else {
                                _playback(
                                  _playbackMode == 'unloading'
                                      ? 'playUnloading'
                                      : 'playLoading',
                                );
                              }
                            },
                            icon: Icon(
                              _playbackStatus == 'playing'
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Langkah berikutnya',
                            color: Colors.white,
                            onPressed: () => _playback('nextStep'),
                            icon: const Icon(Icons.skip_next),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: FleetSpace.xs,
                        children: [
                          for (final s in _speeds)
                            ChoiceChip(
                              label: Text('${s == 0.5 ? '0.5' : s.toInt()}x'),
                              selected: _speed == s,
                              onSelected: (_) =>
                                  _playback('setSpeed', speed: s),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (_totalSteps > 0) ...[
                    const SizedBox(height: FleetSpace.xs),
                    LinearProgressIndicator(
                      value: (_currentStep / _totalSteps).clamp(0.0, 1.0),
                      color: FleetColors.red,
                      backgroundColor: Colors.white24,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );

    final inspector = selectedUnit != null
        ? _CargoInspectorCard(unit: selectedUnit, onClose: _deselectCargo)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_viewerError != null) ...[
          InlineNotice(_viewerError!),
          const SizedBox(height: FleetSpace.sm),
        ],
        if (_viewerWarning != null) ...[
          InlineNotice(_viewerWarning!, isError: false),
          const SizedBox(height: FleetSpace.sm),
        ],
        if (wide && inspector != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    viewport,
                    const SizedBox(height: FleetSpace.sm),
                    controls,
                  ],
                ),
              ),
              const SizedBox(width: FleetSpace.md),
              Expanded(flex: 3, child: inspector),
            ],
          )
        else ...[
          viewport,
          const SizedBox(height: FleetSpace.sm),
          controls,
          if (inspector != null) ...[
            const SizedBox(height: FleetSpace.md),
            inspector,
          ],
        ],
      ],
    );
  }
}

class _CargoInspectorCard extends StatelessWidget {
  const _CargoInspectorCard({required this.unit, required this.onClose});

  final PlacedCargoUnit unit;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FleetPanel(
      padding: const EdgeInsets.all(FleetSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  unit.cargoName,
                  style: text.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Batalkan pilihan muatan',
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          Text(
            '${unit.cargoCode} · Unit ${unit.cargoUnitIndex} · Urutan #${unit.loadingOrder}',
            style: text.labelMedium?.copyWith(color: FleetColors.redDark),
          ),
          const SizedBox(height: FleetSpace.sm),
          Text(
            'Kategori: ${cargoCategories[unit.category] ?? unit.category}',
            style: text.bodySmall,
          ),
          Text(
            'Dimensi terpasang: ${unit.placedWidthCm}×${unit.placedHeightCm}×${unit.placedLengthCm} cm',
            style: text.bodySmall,
          ),
          Text(
            'Posisi: (${unit.positionXCm}, ${unit.positionYCm}, ${unit.positionZCm}) cm',
            style: text.bodySmall,
          ),
          Text(
            'Orientasi: ${unit.orientation.code} · Berat: ${quantityText(unit.weightKg)} kg',
            style: text.bodySmall,
          ),
          const SizedBox(height: FleetSpace.xs),
          Wrap(
            spacing: FleetSpace.xs,
            runSpacing: FleetSpace.xs,
            children: [
              if (unit.isFragile)
                const FleetStatus('Pecah belah', tone: StatusTone.warning),
              if (!unit.isStackable)
                const FleetStatus('Non-tumpuk', tone: StatusTone.neutral),
              if (!unit.isFragile && unit.isStackable)
                const FleetStatus('Dapat ditumpuk', tone: StatusTone.success),
            ],
          ),
        ],
      ),
    );
  }
}
