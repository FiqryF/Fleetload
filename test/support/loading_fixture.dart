import 'package:fleetload/features/allocation/data/allocation_repository.dart';
import 'package:fleetload/features/allocation/domain/allocation_models.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/loading/data/loading_repository.dart';
import 'package:fleetload/features/loading/domain/loading_models.dart';

String demoUnitToken(int order) =>
    'FLEETLOAD:v1:f0000000-0000-4000-8000-${order.toString().padLeft(12, '0')}';

class QrLoadingFixture implements QrLoadingRepository {
  QrLoadingFixture({
    required this.role,
    required this.actorId,
    required this.allocation,
  }) {
    for (final unit in allocation.allocatedUnits) {
      _items.add(
        AllocationLoadingItem(
          id: 'item-${unit.loadingOrder}',
          placement: unit,
          qrCode: demoUnitToken(unit.loadingOrder),
          loadingStatus: UnitLoadingStatus.pending,
        ),
      );
    }
  }

  final UserRole role;
  final String actorId;
  final LoadAllocationResult allocation;
  final List<AllocationLoadingItem> _items = [];
  final List<QrScanLogEntry> _logs = [];
  int _logSeq = 0;

  bool get _driverOwnsFleet =>
      role == UserRole.driver &&
      allocation.fleetSnapshot['assigned_driver_id'] == actorId;

  String physicalStatus = 'loading_in_progress';

  @override
  Future<void> transition(String allocationId, String action) async {
    physicalStatus = switch (action) {
      'begin_loading' => 'loading_in_progress',
      'complete_loading' => 'loading_completed',
      'authorize_unloading' => 'ready_for_unloading',
      'begin_unloading' => 'unloading_in_progress',
      'complete_unloading' => 'unloading_completed',
      _ => throw StateError('Invalid operation'),
    };
  }

  @override
  Future<List<AllocationSummary>> listConfirmedAllocations() async {
    if (role == UserRole.driver && !_driverOwnsFleet) return const [];
    return [
      AllocationSummary(
        id: allocation.allocationId ?? 'alloc-1',
        allocationCode: allocation.allocationCode ?? 'AL-00001',
        fleetId: allocation.fleetId,
        vehicleName:
            (allocation.fleetSnapshot['vehicle_name'] ?? 'Box Truck') as String,
        licensePlate:
            (allocation.fleetSnapshot['license_plate'] ?? 'D 1234 FL')
                as String,
        vehicleType:
            (allocation.fleetSnapshot['vehicle_type'] ?? 'box_truck') as String,
        status: AllocationStatus.confirmed,
        allocatedQuantity: _items.length,
        unallocatedQuantity: allocation.totalUnallocatedQuantity,
        volumeUtilizationPercent: allocation.volumeUtilizationPercent,
        weightUtilizationPercent: allocation.weightUtilizationPercent,
        allocatedWeightKg: allocation.totalAllocatedWeightKg,
        createdAt: allocation.createdAt,
        confirmedAt: allocation.confirmedAt ?? allocation.createdAt,
      ),
    ];
  }

  @override
  Future<LoadingSessionData> getLoadingSession(String allocationId) async {
    if (role == UserRole.driver && !_driverOwnsFleet) {
      throw const LoadingAccessDenied('Akses ditolak.');
    }
    return LoadingSessionData(
      allocation: allocation,
      items: List.unmodifiable(_items),
      physicalStatus: physicalStatus,
      logs: List.unmodifiable(_logs),
    );
  }

  @override
  Future<List<QrScanLogEntry>> listScanLogs({
    String? allocationId,
    int limit = 100,
  }) async {
    if (role == UserRole.driver && !_driverOwnsFleet) return const [];
    return _logs.take(limit).toList();
  }

  int get _loadedCount => _items.where((i) => i.isLoadedOrUnloaded).length;
  int get _unloadedCount =>
      _items.where((i) => i.loadingStatus == UnitLoadingStatus.unloaded).length;

  void _recordLog({
    required QrScanType type,
    required bool accepted,
    required QrVerificationMethod method,
    required String code,
    String? itemId,
    String? cargoId,
    String? reason,
    String notes = '',
  }) {
    _logs.insert(
      0,
      QrScanLogEntry(
        id: 'log-${++_logSeq}',
        allocationId: allocation.allocationId ?? 'alloc-1',
        allocationCode: allocation.allocationCode ?? 'AL-00001',
        allocationItemId: itemId,
        cargoId: cargoId,
        scanType: type,
        accepted: accepted,
        verificationMethod: method,
        scannedCode: code,
        rejectionReason: reason,
        scannedBy: actorId,
        scannedAt: DateTime.now(),
        notes: notes,
      ),
    );
  }

  @override
  Future<QrScanOutcome> verifyLoadingScan({
    required String allocationId,
    required String scannedCode,
    required QrVerificationMethod method,
    String notes = '',
    String? idempotencyKey,
  }) async {
    if (role == UserRole.driver) {
      throw const LoadingAccessDenied(
        'Hanya Admin atau Petugas Gudang yang dapat memverifikasi proses muat.',
      );
    }
    final normalized = scannedCode.trim();
    final idx = _items.indexWhere((i) => i.qrCode == normalized);
    if (idx < 0) {
      _recordLog(
        type: QrScanType.load,
        accepted: false,
        method: method,
        code: normalized,
        reason: 'CODE_NOT_IN_ALLOCATION',
        notes: notes,
      );
      return QrScanOutcome(
        ok: false,
        code: 'CODE_NOT_IN_ALLOCATION',
        message: 'Kode QR tidak terdaftar pada alokasi ini.',
        loadedCount: _loadedCount,
        unloadedCount: _unloadedCount,
        totalCount: _items.length,
      );
    }
    final item = _items[idx];
    if (item.loadingStatus == UnitLoadingStatus.loaded) {
      _recordLog(
        type: QrScanType.load,
        accepted: false,
        method: method,
        code: normalized,
        itemId: item.id,
        cargoId: item.placement.cargoId,
        reason: 'DUPLICATE_LOAD',
        notes: notes,
      );
      return QrScanOutcome(
        ok: false,
        code: 'DUPLICATE_LOAD',
        message: 'Unit ini sudah diverifikasi muat sebelumnya.',
        loadedCount: _loadedCount,
        unloadedCount: _unloadedCount,
        totalCount: _items.length,
      );
    }

    // Check 3D support dependency.
    final p = item.placement;
    if (p.positionYCm > 0) {
      final blocking = _items.where((sup) {
        final sp = sup.placement;
        if (sup.id == item.id ||
            sup.loadingStatus != UnitLoadingStatus.pending) {
          return false;
        }
        if (sp.maxYCm != p.positionYCm) return false;
        final ox =
            (p.maxXCm < sp.maxXCm ? p.maxXCm : sp.maxXCm) -
            (p.positionXCm > sp.positionXCm ? p.positionXCm : sp.positionXCm);
        final oz =
            (p.maxZCm < sp.maxZCm ? p.maxZCm : sp.maxZCm) -
            (p.positionZCm > sp.positionZCm ? p.positionZCm : sp.positionZCm);
        return ox > 0 && oz > 0;
      }).firstOrNull;
      if (blocking != null) {
        _recordLog(
          type: QrScanType.load,
          accepted: false,
          method: method,
          code: normalized,
          itemId: item.id,
          cargoId: p.cargoId,
          reason: 'SUPPORT_NOT_LOADED',
          notes: notes,
        );
        return QrScanOutcome(
          ok: false,
          code: 'SUPPORT_NOT_LOADED',
          message:
              'Muat unit penopang #${blocking.placement.loadingOrder} terlebih dahulu sebelum unit ini.',
          blockingLoadingOrder: blocking.placement.loadingOrder,
          loadedCount: _loadedCount,
          unloadedCount: _unloadedCount,
          totalCount: _items.length,
        );
      }
    }

    _items[idx] = item.copyWith(
      loadingStatus: UnitLoadingStatus.loaded,
      loadedAt: DateTime.now(),
      loadedBy: actorId,
    );
    _recordLog(
      type: QrScanType.load,
      accepted: true,
      method: method,
      code: normalized,
      itemId: item.id,
      cargoId: p.cargoId,
      notes: notes,
    );
    return QrScanOutcome(
      ok: true,
      code: 'LOADED',
      message: 'Unit #${p.loadingOrder} berhasil dimuat.',
      allocationItemId: item.id,
      placementId: p.placementId,
      qrCode: item.qrCode,
      loadingOrder: p.loadingOrder,
      loadedCount: _loadedCount,
      unloadedCount: _unloadedCount,
      totalCount: _items.length,
    );
  }

  @override
  Future<QrScanOutcome> verifyUnloadingScan({
    required String allocationId,
    required String scannedCode,
    required QrVerificationMethod method,
    String notes = '',
    String? idempotencyKey,
  }) async {
    if (role == UserRole.driver && !_driverOwnsFleet) {
      throw const LoadingAccessDenied(
        'Pengemudi hanya dapat membongkar alokasi pada armada yang ditugaskan.',
      );
    }
    final normalized = scannedCode.trim();
    final idx = _items.indexWhere((i) => i.qrCode == normalized);
    if (idx < 0) {
      _recordLog(
        type: QrScanType.unload,
        accepted: false,
        method: method,
        code: normalized,
        reason: 'CODE_NOT_IN_ALLOCATION',
        notes: notes,
      );
      return QrScanOutcome(
        ok: false,
        code: 'CODE_NOT_IN_ALLOCATION',
        message: 'Kode QR tidak terdaftar pada alokasi ini.',
        loadedCount: _loadedCount,
        unloadedCount: _unloadedCount,
        totalCount: _items.length,
      );
    }
    final item = _items[idx];
    if (item.loadingStatus == UnitLoadingStatus.pending) {
      _recordLog(
        type: QrScanType.unload,
        accepted: false,
        method: method,
        code: normalized,
        itemId: item.id,
        cargoId: item.placement.cargoId,
        reason: 'NOT_LOADED_YET',
        notes: notes,
      );
      return QrScanOutcome(
        ok: false,
        code: 'NOT_LOADED_YET',
        message:
            'Unit ini belum diverifikasi muat sehingga belum bisa dibongkar.',
        loadedCount: _loadedCount,
        unloadedCount: _unloadedCount,
        totalCount: _items.length,
      );
    }

    _items[idx] = item.copyWith(
      loadingStatus: UnitLoadingStatus.unloaded,
      unloadedAt: DateTime.now(),
      unloadedBy: actorId,
    );
    _recordLog(
      type: QrScanType.unload,
      accepted: true,
      method: method,
      code: normalized,
      itemId: item.id,
      cargoId: item.placement.cargoId,
      notes: notes,
    );
    return QrScanOutcome(
      ok: true,
      code: 'UNLOADED',
      message: 'Unit #${item.placement.loadingOrder} berhasil dibongkar.',
      allocationItemId: item.id,
      placementId: item.placement.placementId,
      qrCode: item.qrCode,
      loadingOrder: item.placement.loadingOrder,
      loadedCount: _loadedCount,
      unloadedCount: _unloadedCount,
      totalCount: _items.length,
    );
  }
}
