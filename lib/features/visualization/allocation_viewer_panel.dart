import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import '../../core/storage/account_cache.dart';
import '../../core/widgets/bento_ui.dart';
import '../../core/widgets/ui.dart';
import '../allocation/domain/allocation_models.dart';
import '../allocation/domain/allocation_viewer_contract.dart';
import '../inventory/inventory_data.dart';
import 'viewer_bridge.dart';
import 'viewer_surface.dart';

/// Production interactive 3D viewer powered by Blender GLB models and Three.js.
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
      child: Container(
        height: wide ? 450 : 300,
        width: double.infinity,
        decoration: const BoxDecoration(
          color: FleetColors.ink,
          boxShadow: FleetShadows.bento,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ViewerSurface(bus: _bus, onEvent: _onEvent),
            ),
            Positioned(
              right: 12,
              top: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ViewportIconAction(
                    tooltip: 'Reset kamera',
                    icon: Icons.center_focus_strong_outlined,
                    onPressed: () => _setCamera('reset'),
                  ),
                  const SizedBox(width: 6),
                  _ViewportIconAction(
                    tooltip: 'Layar penuh',
                    icon: Icons.fullscreen,
                    onPressed: _openFullscreen,
                  ),
                ],
              ),
            ),
            if (_loadingModel && _viewerError == null)
              const Positioned(
                left: 12,
                bottom: 12,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xE61C1C1C),
                    borderRadius: FleetRadius.pill,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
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
                    borderRadius: FleetRadius.pill,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      'Kompartemen kosong, belum ada muatan',
                      style: TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: FleetSpace.sm,
          runSpacing: FleetSpace.sm,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FleetSegmentedControl<String>(
              selected: _mode,
              onChanged: _setMode,
              options: const [
                (
                  value: 'cutaway',
                  label: 'Cutaway',
                  icon: Icons.layers_outlined,
                ),
                (
                  value: 'exterior',
                  label: 'Eksterior',
                  icon: Icons.local_shipping_outlined,
                ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (key, label) in _cameraLabels) ...[
                    FleetFilterPill(
                      label: label,
                      selected: _preset == key,
                      onTap: () => _setCamera(key),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
        ),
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
                  FleetFilterPill(
                    label: entry.displayName,
                    selected: _vehicleType == entry.vehicleType,
                    onTap: () => _selectVehicleShowcase(entry.vehicleType),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ],
        if (hasCargo) ...[
          const SizedBox(height: FleetSpace.md),
          FleetBentoTile(
            color: FleetColors.ink,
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
                    FleetSegmentedControl<String>(
                      dark: true,
                      selected: _playbackMode == 'unloading'
                          ? 'unloading'
                          : 'loading',
                      onChanged: (mode) => _playback(
                        mode == 'unloading' ? 'playUnloading' : 'playLoading',
                      ),
                      options: const [
                        (value: 'loading', label: 'Muat', icon: null),
                        (value: 'unloading', label: 'Bongkar', icon: null),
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
                            minimumSize: const Size(44, 44),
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
                    FleetSegmentedControl<num>(
                      dark: true,
                      selected: _speed,
                      onChanged: (s) => _playback('setSpeed', speed: s),
                      options: [
                        for (final s in _speeds)
                          (
                            value: s,
                            label: '${s == 0.5 ? '0.5' : s.toInt()}x',
                            icon: null,
                          ),
                      ],
                    ),
                  ],
                ),
                if (_totalSteps > 0) ...[
                  const SizedBox(height: FleetSpace.sm),
                  FleetProgressTrack(
                    value: (_currentStep / _totalSteps).clamp(0.0, 1.0),
                    dark: true,
                    color: FleetColors.red,
                    height: 6,
                  ),
                ],
              ],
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
                    const SizedBox(height: FleetSpace.md),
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
          const SizedBox(height: FleetSpace.md),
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

class _ViewportIconAction extends StatelessWidget {
  const _ViewportIconAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xCC1C1C1C),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 18, color: Colors.white),
      ),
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
    return FleetBentoTile(
      padding: const EdgeInsets.all(FleetSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(unit.cargoName, style: text.titleMedium),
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
          const SizedBox(height: FleetSpace.sm),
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
