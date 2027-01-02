import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../app/router/role_routes.dart';
import '../../../app/theme/fleet_theme.dart';
import '../../../core/services/connectivity.dart';
import '../../../core/widgets/asset_catalog.dart';
import '../../../core/widgets/bento_ui.dart';
import '../../../core/widgets/ui.dart';
import '../../allocation/data/allocation_repository.dart';
import '../../auth/domain/profile.dart';
import '../../inventory/inventory_data.dart';
import '../../shipments/shipment_repository.dart';
import '../../visualization/allocation_viewer_panel.dart';
import '../data/loading_repository.dart';
import '../domain/loading_models.dart';
import 'qr_code_widget.dart';
import 'qr_label_export.dart';
import 'qr_scanner_surface.dart';

class QrLoadingScreen extends ConsumerStatefulWidget {
  const QrLoadingScreen({
    super.key,
    required this.accountId,
    required this.role,
    this.unloadOnly = false,
    this.initialAllocationId,
  });

  final String accountId;
  final UserRole role;
  final bool unloadOnly;
  final String? initialAllocationId;

  @override
  ConsumerState<QrLoadingScreen> createState() => _QrLoadingScreenState();
}

class _QrLoadingScreenState extends ConsumerState<QrLoadingScreen> {
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  String? _selectedAllocationId;
  late QrScanType _mode;
  bool _cameraActive = false;
  bool _show3d = false;
  bool _showAllItems = false;
  bool _submitting = false;
  ({String allocation, QrScanType mode, String code, String key})? _retry;
  bool get _canVerify => widget.role == UserRole.warehouse;
  String? _selectedPlacementId;
  QrScanOutcome? _lastOutcome;
  String? _errorNotice;

  bool get _isDriverMode => widget.unloadOnly || widget.role == UserRole.driver;

  LoadingScope get _scope => (accountId: widget.accountId, role: widget.role);

  @override
  void initState() {
    super.initState();
    _selectedAllocationId = widget.initialAllocationId;
    _mode = _isDriverMode ? QrScanType.unload : QrScanType.load;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Returning to a retained tab must not reopen the camera automatically.
    if (!TickerMode.valuesOf(context).enabled) {
      _cameraActive = false;
    }
  }

  @override
  void didUpdateWidget(QrLoadingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialAllocationId != null &&
        oldWidget.initialAllocationId != widget.initialAllocationId) {
      _selectedAllocationId = widget.initialAllocationId;
      _cameraActive = false;
      _showAllItems = false;
      _lastOutcome = null;
      _errorNotice = null;
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submitScan(String rawCode, QrVerificationMethod method) async {
    final allocId = _selectedAllocationId;
    final code = rawCode.trim();
    if (_submitting || allocId == null || !_canVerify) return;
    if (code.isEmpty) {
      setState(() {
        _errorNotice = 'Masukkan atau pindai kode QR terlebih dahulu.';
        _lastOutcome = null;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorNotice = null;
    });
    try {
      final previous = _retry;
      final key =
          previous != null &&
              previous.allocation == allocId &&
              previous.mode == _mode &&
              previous.code == code
          ? previous.key
          : const Uuid().v4();
      _retry = (allocation: allocId, mode: _mode, code: code, key: key);
      final repo = ref.read(qrLoadingRepositoryProvider);
      final outcome = _mode == QrScanType.load && !_isDriverMode
          ? await repo.verifyLoadingScan(
              allocationId: allocId,
              scannedCode: code,
              method: method,
              notes: _notesController.text,
              idempotencyKey: key,
            )
          : await repo.verifyUnloadingScan(
              allocationId: allocId,
              scannedCode: code,
              method: method,
              notes: _notesController.text,
              idempotencyKey: key,
            );

      if (!mounted) return;
      setState(() {
        _retry = null;
        _lastOutcome = outcome;
        _submitting = false;
        if (outcome.placementId != null) {
          _selectedPlacementId = outcome.placementId;
        }
        if (outcome.ok) {
          _codeController.clear();
          _notesController.clear();
        }
      });

      ref.invalidate(
        loadingSessionProvider((
          accountId: widget.accountId,
          allocationId: allocId,
        )),
      );
      ref.invalidate(qrScanLogsProvider(_scope));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorNotice = loadingError(error);
      });
    }
  }

  Future<void> _transition(String allocationId, String action) async {
    if (_submitting || !_canVerify) return;
    setState(() {
      _submitting = true;
      _cameraActive = false;
      _errorNotice = null;
      _lastOutcome = null;
    });
    try {
      await ref
          .read(qrLoadingRepositoryProvider)
          .transition(allocationId, action);
      if (!mounted) return;
      if (action == 'begin_unloading') _mode = QrScanType.unload;
      if (action == 'begin_loading') _mode = QrScanType.load;
      ref.invalidate(
        loadingSessionProvider((
          accountId: widget.accountId,
          allocationId: allocationId,
        )),
      );
    } catch (error) {
      if (mounted) setState(() => _errorNotice = loadingError(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _printBatch(List<AllocationLoadingItem> items) async {
    try {
      await printQrLabels([
        for (final item in items)
          (
            title: item.placement.cargoName,
            subtitle:
                '${item.placement.cargoCode} / Unit ${item.labelUnitNumber}',
            code: item.qrCode,
            handling: [
              if (item.placement.isFragile) 'Pecah belah',
              if (!item.placement.isStackable) 'Jangan ditumpuk',
            ].join(' / '),
          ),
      ]);
    } catch (_) {
      if (mounted) {
        setState(() => _errorNotice = 'Label belum bisa dicetak. Coba lagi.');
      }
    }
  }

  void _openUnitQrDialog(AllocationLoadingItem item) {
    final unit = item.placement;
    showDialog<void>(
      context: context,
      builder: (_) => QrLabelDialog(
        title: unit.cargoName,
        subtitle: '${unit.cargoCode} · Unit #${item.labelUnitNumber}',
        qrData: item.qrCode,
        loadingOrder: unit.loadingOrder,
        status: item.loadingStatus,
        isFragile: unit.isFragile,
        isStackable: unit.isStackable,
        dimensionsLabel:
            '${unit.placedWidthCm}×${unit.placedHeightCm}×${unit.placedLengthCm} cm · ${quantityText(unit.weightKg)} kg',
        positionLabel:
            '(${unit.positionXCm}, ${unit.positionYCm}, ${unit.positionZCm}) cm',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final connectivity = ref.watch(connectivityProvider).value;
    final offline =
        connectivity != null &&
        connectivity.isNotEmpty &&
        connectivity.every((r) => r == ConnectivityResult.none);

    final allocationsAsync = ref.watch(
      confirmedAllocationsForLoadingProvider(_scope),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offline) ...[
          const InlineNotice(
            'Koneksi sedang offline. Verifikasi QR memerlukan koneksi ke server agar status dan log audit tetap konsisten.',
          ),
          const SizedBox(height: FleetSpace.md),
        ],
        allocationsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: FleetSpace.xxl),
            child: Center(child: BusyIndicator()),
          ),
          error: (error, _) => _SchemaOrErrorPanel(
            message: loadingError(error),
            onRetry: () =>
                ref.invalidate(confirmedAllocationsForLoadingProvider(_scope)),
          ),
          data: (allocations) {
            if (allocations.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EmptyPanel(
                    icon: Icons.qr_code_scanner_outlined,
                    title: 'Belum ada alokasi terkonfirmasi',
                    description: _isDriverMode
                        ? 'Alokasi terkonfirmasi pada armada Anda akan tampil di sini untuk proses bongkar muatan.'
                        : 'Konfirmasi hasil Smart Load Allocation terlebih dahulu sebelum memverifikasi loading dengan QR.',
                  ),
                  if (!_isDriverMode) ...[
                    const SizedBox(height: FleetSpace.md),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        onPressed: () =>
                            context.go(rolePath(widget.role, 'alokasi')),
                        icon: const Icon(Icons.view_in_ar_outlined, size: 18),
                        label: const Text('Buka Alokasi 3D'),
                      ),
                    ),
                  ],
                ],
              );
            }

            final activeId =
                allocations.any((a) => a.id == _selectedAllocationId)
                ? _selectedAllocationId!
                : allocations.first.id;
            if (_selectedAllocationId != activeId) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() {
                    _selectedAllocationId = activeId;
                    _lastOutcome = null;
                    _errorNotice = null;
                  });
                }
              });
            }

            final selectedSummary = allocations.firstWhere(
              (a) => a.id == activeId,
            );
            final sessionProvider = loadingSessionProvider((
              accountId: widget.accountId,
              allocationId: activeId,
            ));
            final shipmentProvider = activeAllocationShipmentProvider((
              accountId: widget.accountId,
              allocationId: activeId,
            ));
            final linked = _canVerify
                ? ref.watch(shipmentProvider).asData?.value
                : null;
            if (_canVerify &&
                TickerMode.valuesOf(context).enabled &&
                ModalRoute.isCurrentOf(context) != false) {
              ref.listen(shipmentChangesProvider(widget.accountId), (_, next) {
                final event = next.asData?.value.kind;
                if (event != null && event != ShipmentChange.location) {
                  ref.invalidate(sessionProvider);
                  ref.invalidate(shipmentProvider);
                }
              });
            }
            final sessionAsync = ref.watch(sessionProvider);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AllocationSelectorStrip(
                  allocations: allocations,
                  selectedId: activeId,
                  onSelected: (id) => setState(() {
                    if (_submitting) return;
                    _cameraActive = false;
                    _selectedAllocationId = id;
                    _selectedPlacementId = null;
                    _lastOutcome = null;
                    _errorNotice = null;
                  }),
                ),
                const SizedBox(height: FleetSpace.lg),
                sessionAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: FleetSpace.xl),
                    child: Center(child: BusyIndicator()),
                  ),
                  error: (error, _) => _SchemaOrErrorPanel(
                    message: loadingError(error),
                    onRetry: () => ref.invalidate(
                      loadingSessionProvider((
                        accountId: widget.accountId,
                        allocationId: activeId,
                      )),
                    ),
                  ),
                  data: (session) => _buildSessionBody(
                    context,
                    selectedSummary,
                    session,
                    offline: offline,
                    shipmentLinked: linked != null,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildSessionBody(
    BuildContext context,
    AllocationSummary summary,
    LoadingSessionData session, {
    required bool offline,
    required bool shipmentLinked,
  }) {
    final text = Theme.of(context).textTheme;
    final (statusLabel, action, actionLabel) = switch (session.physicalStatus) {
      'waiting_loading' => ('Menunggu muat', 'begin_loading', 'Mulai muat'),
      'loading_in_progress' => (
        'Sedang muat',
        session.pendingCount == 0 ? 'complete_loading' : null,
        'Selesaikan muat',
      ),
      'loading_completed' when shipmentLinked => (
        'Muat selesai · menunggu pengemudi tiba',
        null,
        '',
      ),
      'loading_completed' => (
        'Muat selesai',
        'authorize_unloading',
        'Izinkan bongkar (demo)',
      ),
      'ready_for_unloading' => (
        'Siap bongkar',
        'begin_unloading',
        'Mulai bongkar',
      ),
      'unloading_in_progress' => (
        'Sedang bongkar',
        session.unloadedCount == session.totalCount
            ? 'complete_unloading'
            : null,
        'Selesaikan bongkar',
      ),
      _ => ('Bongkar selesai', null, ''),
    };
    final scanOpen =
        _canVerify &&
        !offline &&
        ((_mode == QrScanType.load &&
                session.physicalStatus == 'loading_in_progress') ||
            (_mode == QrScanType.unload &&
                session.physicalStatus == 'unloading_in_progress'));
    final progress = _mode == QrScanType.load
        ? session.loadingProgress
        : session.unloadingProgress;
    final sortedItems = List<AllocationLoadingItem>.from(session.items)
      ..sort(
        (a, b) => _mode == QrScanType.load
            ? a.placement.loadingOrder.compareTo(b.placement.loadingOrder)
            : b.placement.loadingOrder.compareTo(a.placement.loadingOrder),
      );

    final next = sortedItems
        .where(
          (item) =>
              item.loadingStatus ==
              (_mode == QrScanType.load
                  ? UnitLoadingStatus.pending
                  : UnitLoadingStatus.loaded),
        )
        .firstOrNull;

    final hero = ClipRRect(
      borderRadius: FleetRadius.hero,
      child: Container(
        decoration: const BoxDecoration(
          color: FleetColors.ink,
          boxShadow: FleetShadows.bento,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                editorialPhotoAsset('qr_warehouse_scan'),
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xF51C1C1C),
                      Color(0xE01C1C1C),
                      Color(0x881C1C1C),
                    ],
                    stops: [0.0, 0.62, 1.0],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(FleetSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: FleetSpace.sm,
                    runSpacing: FleetSpace.sm,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${summary.allocationCode} · ${summary.vehicleName}',
                        style: text.titleLarge?.copyWith(color: Colors.white),
                      ),
                      FleetStatus(
                        statusLabel,
                        tone: _mode == QrScanType.load
                            ? StatusTone.warning
                            : StatusTone.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: FleetSpace.xs),
                  Text(
                    '${summary.licensePlate} · ${summary.allocatedQuantity} unit teralokasi',
                    style: text.bodyMedium?.copyWith(color: FleetColors.warm),
                  ),
                  const SizedBox(height: FleetSpace.lg),
                  if (!_isDriverMode) ...[
                    FleetSegmentedControl<QrScanType>(
                      dark: true,
                      selected: _mode,
                      onChanged: (nextMode) => setState(() {
                        if (_submitting) return;
                        _cameraActive = false;
                        _mode = nextMode;
                        _showAllItems = false;
                        _lastOutcome = null;
                      }),
                      options: const [
                        (
                          value: QrScanType.load,
                          label: 'Verifikasi Muat',
                          icon: Icons.upload_outlined,
                        ),
                        (
                          value: QrScanType.unload,
                          label: 'Verifikasi Bongkar',
                          icon: Icons.download_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: FleetSpace.lg),
                  ],
                  Wrap(
                    spacing: FleetSpace.xl,
                    runSpacing: FleetSpace.md,
                    children: [
                      _HeroMetric(
                        value: '${session.loadedCount} / ${session.totalCount}',
                        label: 'Unit dimuat',
                      ),
                      _HeroMetric(
                        value:
                            '${session.unloadedCount} / ${session.totalCount}',
                        label: 'Unit dibongkar',
                      ),
                      _HeroMetric(
                        value: '${(progress * 100).round()}%',
                        label: _mode == QrScanType.load
                            ? 'Progres muat'
                            : 'Progres bongkar',
                      ),
                    ],
                  ),
                  const SizedBox(height: FleetSpace.md),
                  FleetProgressTrack(
                    value: progress,
                    dark: true,
                    color: _mode == QrScanType.load
                        ? FleetColors.red
                        : FleetColors.green,
                    height: 8,
                  ),
                  const SizedBox(height: FleetSpace.md),
                  if (_canVerify && action != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _submitting || offline
                            ? null
                            : () => _transition(summary.id, action),
                        child: Text(actionLabel),
                      ),
                    ),
                    const SizedBox(height: FleetSpace.sm),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _show3d = !_show3d;
                            _cameraActive = false;
                          }),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.12,
                            ),
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white30),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                          ),
                          icon: Icon(
                            _show3d
                                ? Icons.visibility_off_outlined
                                : Icons.view_in_ar_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _show3d ? 'Sembunyikan 3D' : 'Lihat posisi 3D',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (widget.role != UserRole.driver &&
                          session.items.isNotEmpty) ...[
                        const SizedBox(width: FleetSpace.sm),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _printBatch(session.items),
                            icon: const Icon(Icons.print_outlined, size: 18),
                            label: const Text(
                              'Cetak semua label',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.12,
                              ),
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white30),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final scannerPanel = FleetPanel(
      padding: const EdgeInsets.all(FleetSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.qr_code_scanner_outlined,
                color: FleetColors.red,
                size: 20,
              ),
              const SizedBox(width: FleetSpace.sm),
              Expanded(
                child: Text(
                  _mode == QrScanType.load
                      ? 'Pindai QR muat barang'
                      : 'Pindai QR bongkar barang',
                  style: text.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  _cameraActive = !_cameraActive;
                  _show3d = false;
                }),
                icon: Icon(
                  _cameraActive
                      ? Icons.videocam_off_outlined
                      : Icons.videocam_outlined,
                  size: 18,
                ),
                label: Text(_cameraActive ? 'Tutup kamera' : 'Kamera'),
              ),
            ],
          ),
          const SizedBox(height: FleetSpace.xs),
          Text(
            _mode == QrScanType.load
                ? 'Ikuti urutan dari #1 (dinding depan) ke pintu belakang. Sistem menolak unit atas bila penopangnya belum dimuat.'
                : 'Bongkar dari urutan teratas / LIFO. Sistem menolak pembongkaran unit dasar bila masih ada muatan di atasnya.',
            style: text.bodySmall?.copyWith(color: FleetColors.muted),
          ),
          if (_cameraActive) ...[
            const SizedBox(height: FleetSpace.md),
            QrScannerSurface(
              active: _cameraActive && TickerMode.valuesOf(context).enabled,
              onDetected: (code) {
                _codeController.text = code;
                _submitScan(code, QrVerificationMethod.qrCamera);
              },
            ),
          ],
          const SizedBox(height: FleetSpace.md),
          TextField(
            controller: _codeController,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Masukkan atau pindai kode QR',
              hintText: 'FLEETLOAD:v1:…',
              prefixIcon: Icon(Icons.qr_code_2_outlined),
            ),
            onSubmitted: (val) =>
                _submitScan(val, QrVerificationMethod.manualCode),
          ),
          const SizedBox(height: FleetSpace.sm),
          TextField(
            controller: _notesController,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Catatan verifikasi (opsional)',
              hintText: 'Mis. kondisi segel baik',
              counterText: '',
            ),
          ),
          const SizedBox(height: FleetSpace.md),
          FilledButton.icon(
            onPressed: _submitting
                ? null
                : () => _submitScan(
                    _codeController.text,
                    QrVerificationMethod.manualCode,
                  ),
            icon: _submitting
                ? const BusyIndicator(color: Colors.white)
                : const Icon(Icons.verified_outlined, size: 18),
            label: Text(
              _mode == QrScanType.load
                  ? 'Verifikasi muat'
                  : 'Verifikasi bongkar',
            ),
          ),
          if (_errorNotice != null) ...[
            const SizedBox(height: FleetSpace.md),
            InlineNotice(_errorNotice!, isError: true),
          ],
          if (_lastOutcome != null) ...[
            const SizedBox(height: FleetSpace.md),
            _OutcomeBanner(outcome: _lastOutcome!),
          ],
        ],
      ),
    );

    final checklistPanel = FleetPanel(
      padding: const EdgeInsets.all(FleetSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _mode == QrScanType.load
                ? 'Urutan muat & label QR (${sortedItems.length} unit)'
                : 'Urutan bongkar LIFO & label QR (${sortedItems.length} unit)',
            style: text.titleMedium,
          ),
          const SizedBox(height: FleetSpace.xs),
          Text(
            scanOpen
                ? 'Ketuk QR untuk melihat label, atau pilih Isi kode untuk verifikasi manual.'
                : 'Ketuk QR untuk melihat label unit.',
            style: text.bodySmall?.copyWith(color: FleetColors.muted),
          ),
          const SizedBox(height: FleetSpace.md),
          if (scanOpen && next != null) ...[
            FleetBentoTile(
              color: FleetColors.redWash,
              elevated: false,
              padding: const EdgeInsets.all(FleetSpace.md),
              child: Row(
                children: [
                  const Icon(Icons.flag_outlined, color: FleetColors.redDark),
                  const SizedBox(width: FleetSpace.sm),
                  Expanded(
                    child: Text(
                      'Rekomendasi berikutnya · #${next.placement.loadingOrder} ${next.placement.cargoName}',
                      style: text.labelLarge?.copyWith(
                        color: FleetColors.redDark,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _codeController.text = next.qrCode;
                      _selectedPlacementId = next.placement.placementId;
                    }),
                    child: const Text('Isi'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: FleetSpace.md),
          ],
          for (final item in (_showAllItems
              ? sortedItems
              : sortedItems.take(10).toList(growable: false))) ...[
            _LoadingItemRow(
              item: item,
              selected: _selectedPlacementId == item.placement.placementId,
              onSelect: () => setState(
                () => _selectedPlacementId = item.placement.placementId,
              ),
              onShowQr: () => _openUnitQrDialog(item),
              onFillCode: scanOpen
                  ? () => setState(() {
                      _codeController.text = item.qrCode;
                      _selectedPlacementId = item.placement.placementId;
                    })
                  : null,
            ),
            const Divider(height: FleetSpace.md),
          ],
          if (sortedItems.length > 10) ...[
            const SizedBox(height: FleetSpace.xs),
            OutlinedButton.icon(
              onPressed: () => setState(() => _showAllItems = !_showAllItems),
              icon: Icon(
                _showAllItems
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 18,
              ),
              label: Text(
                _showAllItems
                    ? 'Ringkas (10 teratas)'
                    : 'Tampilkan semua (${sortedItems.length} unit)',
              ),
            ),
          ],
        ],
      ),
    );

    final recentLogs = FleetPanel(
      padding: const EdgeInsets.all(FleetSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Riwayat scan alokasi ini', style: text.titleMedium),
          const SizedBox(height: FleetSpace.sm),
          if (session.logs.isEmpty)
            Text(
              'Belum ada aktivitas pemindaian untuk alokasi ini.',
              style: text.bodySmall?.copyWith(color: FleetColors.muted),
            )
          else
            for (final log in session.logs.take(10)) ...[
              _AuditLogRow(log: log),
              const Divider(height: FleetSpace.md),
            ],
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        if (!scanOpen && _errorNotice != null) InlineNotice(_errorNotice!),
        if (_show3d) ...[
          const SizedBox(height: FleetSpace.md),
          AllocationViewerPanel(
            accountId: widget.accountId,
            allocation: session.allocation,
            selectedPlacementId: _selectedPlacementId,
            onPlacementSelected: (id) =>
                setState(() => _selectedPlacementId = id),
            readOnly: true,
          ),
        ],
        const SizedBox(height: FleetSpace.lg),
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (scanOpen) Expanded(flex: 5, child: scannerPanel),
                  if (scanOpen) const SizedBox(width: FleetSpace.lg),
                  Expanded(flex: 6, child: checklistPanel),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (scanOpen) scannerPanel,
                const SizedBox(height: FleetSpace.lg),
                checklistPanel,
              ],
            );
          },
        ),
        const SizedBox(height: FleetSpace.lg),
        recentLogs,
      ],
    );
  }
}

class _SchemaOrErrorPanel extends StatelessWidget {
  const _SchemaOrErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      InlineNotice(message),
      const SizedBox(height: FleetSpace.md),
      OutlinedButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('Muat ulang'),
      ),
    ],
  );
}

class _AllocationSelectorStrip extends StatelessWidget {
  const _AllocationSelectorStrip({
    required this.allocations,
    required this.selectedId,
    required this.onSelected,
  });

  final List<AllocationSummary> allocations;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (allocations.length == 1) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final alloc in allocations) ...[
            FleetFilterPill(
              label: '${alloc.allocationCode} · ${alloc.vehicleName}',
              selected: alloc.id == selectedId,
              onTap: () => onSelected(alloc.id),
            ),
            const SizedBox(width: FleetSpace.sm),
          ],
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: text.titleLarge?.copyWith(
            color: Colors.white,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: text.bodySmall?.copyWith(color: FleetColors.warm)),
      ],
    );
  }
}

class _OutcomeBanner extends StatelessWidget {
  const _OutcomeBanner({required this.outcome});
  final QrScanOutcome outcome;

  @override
  Widget build(BuildContext context) {
    if (outcome.ok && !outcome.outOfSequence) {
      return InlineNotice(outcome.message, isError: false);
    }
    if (outcome.ok && outcome.outOfSequence) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFFAEFD9),
          border: Border(left: BorderSide(color: FleetColors.amber, width: 3)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(FleetSpace.md),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Color(0xFF694508)),
              const SizedBox(width: FleetSpace.md),
              Expanded(child: Text(outcome.message)),
            ],
          ),
        ),
      );
    }
    return InlineNotice(outcome.message, isError: true);
  }
}

class _LoadingItemRow extends StatelessWidget {
  const _LoadingItemRow({
    required this.item,
    required this.selected,
    required this.onSelect,
    required this.onShowQr,
    required this.onFillCode,
  });

  final AllocationLoadingItem item;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onShowQr;
  final VoidCallback? onFillCode;

  String _shortQr(String token) {
    if (token.length <= 24) return token;
    return '${token.substring(0, 12)}...${token.substring(token.length - 8)}';
  }

  @override
  Widget build(BuildContext context) {
    final unit = item.placement;
    final text = Theme.of(context).textTheme;
    final tone = switch (item.loadingStatus) {
      UnitLoadingStatus.pending => StatusTone.neutral,
      UnitLoadingStatus.loaded => StatusTone.warning,
      UnitLoadingStatus.unloaded => StatusTone.success,
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? FleetColors.redWash : Colors.transparent,
        borderRadius: FleetRadius.control,
      ),
      child: InkWell(
        borderRadius: FleetRadius.control,
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: FleetSpace.sm,
            vertical: FleetSpace.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: selected
                      ? FleetColors.red
                      : item.loadingStatus == UnitLoadingStatus.unloaded
                      ? const Color(0xFFE4F1E7)
                      : item.loadingStatus == UnitLoadingStatus.loaded
                      ? const Color(0xFFFBF0D6)
                      : FleetColors.alternate,
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                ),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Center(
                    child: Text(
                      '#${unit.loadingOrder}',
                      style: text.labelMedium?.copyWith(
                        color: selected ? Colors.white : FleetColors.ink,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: FleetSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                unit.cargoName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${unit.cargoCode} · unit ${item.labelUnitNumber} · ${_shortQr(item.qrCode)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall?.copyWith(
                                  color: FleetColors.muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: FleetSpace.xs),
                        TextButton.icon(
                          onPressed: onShowQr,
                          style: TextButton.styleFrom(
                            backgroundColor: FleetColors.redWash,
                            foregroundColor: FleetColors.redDark,
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const RoundedRectangleBorder(
                              borderRadius: FleetRadius.pill,
                            ),
                          ),
                          icon: const Icon(Icons.qr_code_2_rounded, size: 15),
                          label: const Text('QR'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FleetStatus(item.loadingStatus.label, tone: tone),
                        if (unit.isFragile)
                          const FleetStatus(
                            'Pecah belah',
                            tone: StatusTone.warning,
                          ),
                        if (!unit.isStackable)
                          const FleetStatus(
                            'Jangan ditumpuk',
                            tone: StatusTone.error,
                          ),
                        if (onFillCode != null)
                          TextButton.icon(
                            onPressed: onFillCode,
                            style: TextButton.styleFrom(
                              foregroundColor: FleetColors.inkSoft,
                              minimumSize: const Size(0, 28),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.input_rounded, size: 14),
                            label: const Text('Isi kode'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuditLogRow extends StatelessWidget {
  const _AuditLogRow({required this.log});
  final QrScanLogEntry log;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = log.scannedAt.toLocal();
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    final dd = t.day.toString().padLeft(2, '0');
    final mo = t.month.toString().padLeft(2, '0');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          log.accepted ? Icons.check_circle_outline : Icons.cancel_outlined,
          size: 18,
          color: log.accepted ? FleetColors.green : FleetColors.error,
        ),
        const SizedBox(width: FleetSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${log.scanType.label} · ${log.scannedCode}',
                style: text.labelMedium,
              ),
              Text(
                '$dd/$mo $hh:$mm · ${log.verificationMethod.label}'
                '${log.rejectionReason != null ? ' · ${qrRejectionLabel(log.rejectionReason)}' : ''}',
                style: text.bodySmall?.copyWith(color: FleetColors.muted),
              ),
              if (log.notes.isNotEmpty)
                Text(
                  log.notes,
                  style: text.bodySmall?.copyWith(color: FleetColors.ink),
                ),
            ],
          ),
        ),
        FleetStatus(
          log.accepted ? 'Diterima' : 'Ditolak',
          tone: log.accepted ? StatusTone.success : StatusTone.error,
        ),
      ],
    );
  }
}
