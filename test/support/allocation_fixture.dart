import 'package:fleetload/features/allocation/data/allocation_repository.dart';
import 'package:fleetload/features/allocation/domain/allocation_models.dart';
import 'package:fleetload/features/allocation/domain/packing_validator.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/inventory/inventory_data.dart';

class AllocationFixture implements AllocationRepository {
  AllocationFixture(this.role, {this.inventory});

  final UserRole role;
  final InventoryRepository? inventory;
  final Map<String, LoadAllocationResult> _store = {};
  final Map<String, Map<String, int>> _reservationsByAlloc = {};
  int _seq = 0;

  @override
  Future<Map<String, int>> activeReservations() async {
    final totals = <String, int>{};
    for (final alloc in _store.values) {
      if (alloc.status != AllocationStatus.confirmed) continue;
      final resv = _reservationsByAlloc[alloc.allocationId] ?? const {};
      for (final entry in resv.entries) {
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
      }
    }
    return totals;
  }

  @override
  Future<List<AllocationSummary>> listHistory() async {
    if (role == UserRole.driver) return const [];
    final rows = _store.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return [
      for (final r in rows)
        AllocationSummary(
          id: r.allocationId!,
          allocationCode: r.allocationCode!,
          fleetId: r.fleetId,
          vehicleName: (r.fleetSnapshot['vehicle_name'] ?? 'Armada') as String,
          licensePlate: (r.fleetSnapshot['license_plate'] ?? '-') as String,
          vehicleType: (r.fleetSnapshot['vehicle_type'] ?? 'box_truck') as String,
          status: r.status,
          allocatedQuantity: r.totalAllocatedQuantity,
          unallocatedQuantity: r.totalUnallocatedQuantity,
          volumeUtilizationPercent: r.volumeUtilizationPercent,
          weightUtilizationPercent: r.weightUtilizationPercent,
          allocatedWeightKg: r.totalAllocatedWeightKg,
          createdAt: r.createdAt,
          confirmedAt: r.confirmedAt,
        ),
    ];
  }

  @override
  Future<LoadAllocationResult> getDetail(String allocationId) async =>
      _store[allocationId]!;

  @override
  Future<List<LoadAllocationResult>> listDriverConfirmedAllocations() async => [
    for (final r in _store.values)
      if (r.status == AllocationStatus.confirmed &&
          r.fleetSnapshot['assigned_driver_id'] == 'driver-test')
        r,
  ];

  @override
  Future<String> saveDraft(LoadAllocationResult result) async {
    if (role == UserRole.driver) {
      throw const AllocationConflict('Pengemudi tidak memiliki izin.');
    }
    final id = result.allocationId ?? 'alloc-${++_seq}';
    final code = result.allocationCode ?? 'AL-${_seq.toString().padLeft(5, '0')}';
    _store[id] = result.copyWith(
      allocationId: id,
      allocationCode: code,
      status: AllocationStatus.draft,
    );
    return id;
  }

  @override
  Future<String> confirmAllocation(LoadAllocationResult result) async {
    if (role == UserRole.driver) {
      throw const AllocationConflict('Pengemudi tidak memiliki izin.');
    }
    if (_store.values.any(
      (a) => a.status == AllocationStatus.confirmed && a.fleetId == result.fleetId,
    )) {
      throw const AllocationConflict(
        'Armada ini sudah memiliki alokasi aktif terkonfirmasi.',
      );
    }
    final validation = validateAllocation(
      compartment: result.compartmentDimensionsCm,
      maxPayloadCg: (result.maxPayloadKg * 100).round(),
      placed: result.allocatedUnits,
      unallocated: result.unallocatedUnits,
      cargoLookup: const {},
      totalSelectedQuantity: result.totalSelectedQuantity,
    );
    if (!validation.isValid) {
      throw AllocationConflict(validation.issues.first.message);
    }
    if (inventory != null) {
      final cargos = await inventory!.list(InventoryKind.cargo);
      final currentResv = await activeReservations();
      for (final entry in result.allocatedCountsByCargo.entries) {
        final rec = cargos.where((c) => c.id == entry.key).firstOrNull;
        if (rec != null) {
          final avail =
              rec.number('quantity').toInt() - (currentResv[entry.key] ?? 0);
          if (entry.value > avail) {
            throw const AllocationConflict(
              'Jumlah muatan tersedia tidak mencukupi karena sebagian sudah direservasi.',
            );
          }
        }
      }
    }

    final id = result.allocationId ?? 'alloc-${++_seq}';
    final code = result.allocationCode ?? 'AL-${_seq.toString().padLeft(5, '0')}';
    final confirmed = result.copyWith(
      allocationId: id,
      allocationCode: code,
      status: AllocationStatus.confirmed,
      confirmedAt: DateTime.now().toUtc(),
    );
    _store[id] = confirmed;
    _reservationsByAlloc[id] = confirmed.allocatedCountsByCargo;
    return id;
  }

  @override
  Future<void> cancelAllocation(String allocationId) async {
    if (role == UserRole.driver) {
      throw const AllocationConflict('Pengemudi tidak memiliki izin.');
    }
    final existing = _store[allocationId]!;
    _store[allocationId] = existing.copyWith(status: AllocationStatus.cancelled);
    _reservationsByAlloc.remove(allocationId);
  }
}
