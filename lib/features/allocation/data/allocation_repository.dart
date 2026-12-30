import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/domain/profile.dart';
import '../domain/allocation_models.dart';
import '../domain/allocation_runner.dart';

class AllocationSummary {
  const AllocationSummary({
    required this.id,
    required this.allocationCode,
    required this.fleetId,
    required this.vehicleName,
    required this.licensePlate,
    required this.vehicleType,
    required this.status,
    required this.allocatedQuantity,
    required this.unallocatedQuantity,
    required this.volumeUtilizationPercent,
    required this.weightUtilizationPercent,
    required this.allocatedWeightKg,
    required this.createdAt,
    this.confirmedAt,
  });

  final String id;
  final String allocationCode;
  final String fleetId;
  final String vehicleName;
  final String licensePlate;
  final String vehicleType;
  final AllocationStatus status;
  final int allocatedQuantity;
  final int unallocatedQuantity;
  final double volumeUtilizationPercent;
  final double weightUtilizationPercent;
  final double allocatedWeightKg;
  final DateTime createdAt;
  final DateTime? confirmedAt;

  factory AllocationSummary.fromRow(Map<String, dynamic> row) {
    final snapshot = row['fleet_dimension_snapshot'] is Map
        ? Map<String, dynamic>.from(row['fleet_dimension_snapshot'] as Map)
        : const <String, dynamic>{};
    return AllocationSummary(
      id: row['id'] as String,
      allocationCode: row['allocation_code'] as String,
      fleetId: row['fleet_id'] as String,
      vehicleName: (snapshot['vehicle_name'] ?? 'Armada') as String,
      licensePlate: (snapshot['license_plate'] ?? '-') as String,
      vehicleType: (snapshot['vehicle_type'] ?? 'box_truck') as String,
      status: AllocationStatus.fromValue(row['status'] as String),
      allocatedQuantity: (row['allocated_quantity'] as num).toInt(),
      unallocatedQuantity: (row['unallocated_quantity'] as num).toInt(),
      volumeUtilizationPercent:
          (row['volume_utilization_percent'] as num).toDouble(),
      weightUtilizationPercent:
          (row['weight_utilization_percent'] as num).toDouble(),
      allocatedWeightKg: (row['allocated_weight_kg'] as num).toDouble(),
      createdAt: DateTime.parse(row['created_at'] as String),
      confirmedAt: row['confirmed_at'] == null
          ? null
          : DateTime.parse(row['confirmed_at'] as String),
    );
  }
}

class AllocationConflict implements Exception {
  const AllocationConflict(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class AllocationRepository {
  Future<Map<String, int>> activeReservations();
  Future<List<AllocationSummary>> listHistory();
  Future<LoadAllocationResult> getDetail(String allocationId);
  Future<List<LoadAllocationResult>> listDriverConfirmedAllocations();
  Future<String> saveDraft(LoadAllocationResult result);
  Future<String> confirmAllocation(LoadAllocationResult result);
  Future<void> cancelAllocation(String allocationId);
}

bool _isMissingSchemaError(Object error) {
  if (error is PostgrestException) {
    return error.code == 'PGRST202' ||
        error.code == 'PGRST205' ||
        error.code == '42883' ||
        error.code == '42P01';
  }
  return false;
}

class SupabaseAllocationRepository implements AllocationRepository {
  SupabaseAllocationRepository(this.client);
  final SupabaseClient client;

  @override
  Future<Map<String, int>> activeReservations() async {
    try {
      final rows = await client.rpc<List<dynamic>>('cargo_active_reservations');
      return {
        for (final row in rows)
          row['cargo_id'] as String: (row['reserved_quantity'] as num).toInt(),
      };
    } catch (error) {
      if (_isMissingSchemaError(error)) return const {};
      rethrow;
    }
  }

  @override
  Future<List<AllocationSummary>> listHistory() async {
    try {
      final rows = await client
          .from('load_allocations')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      return [for (final row in rows) AllocationSummary.fromRow(row)];
    } catch (error) {
      if (_isMissingSchemaError(error)) return const [];
      rethrow;
    }
  }

  @override
  Future<LoadAllocationResult> getDetail(String allocationId) async {
    final header = await client
        .from('load_allocations')
        .select()
        .eq('id', allocationId)
        .single();
    final items = await client
        .from('load_allocation_items')
        .select()
        .eq('allocation_id', allocationId)
        .order('loading_order', ascending: true);
    final unallocated = await client
        .from('load_allocation_unallocated')
        .select()
        .eq('allocation_id', allocationId);
    return _hydrateResult(header, items, unallocated);
  }

  @override
  Future<List<LoadAllocationResult>> listDriverConfirmedAllocations() async {
    try {
      final headers = await client
          .from('load_allocations')
          .select()
          .eq('status', 'confirmed')
          .order('confirmed_at', ascending: false)
          .limit(20);
      final results = <LoadAllocationResult>[];
      for (final header in headers) {
        final id = header['id'] as String;
        final items = await client
            .from('load_allocation_items')
            .select()
            .eq('allocation_id', id)
            .order('loading_order', ascending: true);
        results.add(_hydrateResult(header, items, const []));
      }
      return results;
    } catch (error) {
      if (_isMissingSchemaError(error)) return const [];
      rethrow;
    }
  }

  @override
  Future<String> saveDraft(LoadAllocationResult result) async {
    final id = await client.rpc<String>(
      'save_load_allocation_draft',
      params: {
        'p_allocation_id': result.allocationId,
        'p_fleet_id': result.fleetId,
        'p_algorithm_version': result.algorithmVersion,
        'p_execution_time_ms': result.executionTimeMs,
        'p_items': [for (final u in result.allocatedUnits) u.toJson()],
        'p_unallocated': [for (final u in result.unallocatedUnits) u.toJson()],
      },
    );
    return id;
  }

  @override
  Future<String> confirmAllocation(LoadAllocationResult result) async {
    final id = await client.rpc<String>(
      'confirm_load_allocation',
      params: {
        'p_allocation_id': result.allocationId,
        'p_fleet_id': result.fleetId,
        'p_algorithm_version': result.algorithmVersion,
        'p_execution_time_ms': result.executionTimeMs,
        'p_items': [for (final u in result.allocatedUnits) u.toJson()],
        'p_unallocated': [for (final u in result.unallocatedUnits) u.toJson()],
      },
    );
    return id;
  }

  @override
  Future<void> cancelAllocation(String allocationId) async {
    await client.rpc<String>(
      'cancel_load_allocation',
      params: {'p_allocation_id': allocationId},
    );
  }

  LoadAllocationResult _hydrateResult(
    Map<String, dynamic> header,
    List<dynamic> itemsRaw,
    List<dynamic> unallocRaw,
  ) {
    final snapshot = header['fleet_dimension_snapshot'] is Map
        ? Map<String, dynamic>.from(header['fleet_dimension_snapshot'] as Map)
        : <String, dynamic>{};
    final comp = CompartmentDimensions.fromRaw(
      widthCm: (snapshot['packed_width_cm'] ?? snapshot['cargo_width_cm'] ?? 0) as num,
      heightCm: (snapshot['packed_height_cm'] ?? snapshot['cargo_height_cm'] ?? 0) as num,
      lengthCm: (snapshot['packed_length_cm'] ?? snapshot['cargo_length_cm'] ?? 0) as num,
    );
    final placed = [
      for (final item in itemsRaw)
        PlacedCargoUnit.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    final unallocated = [
      for (final u in unallocRaw)
        UnallocatedCargoUnit.fromJson(Map<String, dynamic>.from(u as Map)),
    ];
    final selectedIds = {
      for (final p in placed) p.cargoId,
      for (final u in unallocated) u.cargoId,
    }.toList()..sort();

    return LoadAllocationResult(
      allocationId: header['id'] as String,
      allocationCode: header['allocation_code'] as String,
      fleetId: header['fleet_id'] as String,
      fleetSnapshot: snapshot.cast<String, Object?>(),
      algorithmVersion: header['algorithm_version'] as String,
      selectedCargoIds: selectedIds,
      compartmentDimensionsCm: comp,
      maxPayloadKg: (header['max_payload_snapshot_kg'] as num).toDouble(),
      allocatedUnits: placed,
      unallocatedUnits: unallocated,
      totalSelectedQuantity: (header['selected_quantity'] as num).toInt(),
      totalAllocatedQuantity: (header['allocated_quantity'] as num).toInt(),
      totalUnallocatedQuantity: (header['unallocated_quantity'] as num).toInt(),
      totalAllocatedWeightKg: (header['allocated_weight_kg'] as num).toDouble(),
      totalAllocatedVolumeM3: (header['allocated_volume_m3'] as num).toDouble(),
      volumeUtilizationPercent:
          (header['volume_utilization_percent'] as num).toDouble(),
      weightUtilizationPercent:
          (header['weight_utilization_percent'] as num).toDouble(),
      executionTimeMs: (header['execution_time_ms'] as num).toInt(),
      validationResult: const AllocationValidationResult(issues: []),
      status: AllocationStatus.fromValue(header['status'] as String),
      createdAt: DateTime.parse(header['created_at'] as String),
      confirmedAt: header['confirmed_at'] == null
          ? null
          : DateTime.parse(header['confirmed_at'] as String),
    );
  }
}

typedef AllocationScope = ({String accountId, UserRole role});
typedef AllocationRunnerFn = Future<LoadAllocationResult> Function({
  required AllocationVehicle vehicle,
  required List<CargoCandidate> cargos,
});

final allocationRunnerProvider = Provider<AllocationRunnerFn>(
  (_) => runAllocationAsync,
);

final allocationRepositoryProvider = Provider<AllocationRepository>(
  (_) => SupabaseAllocationRepository(Supabase.instance.client),
);

final activeReservationsProvider = FutureProvider.autoDispose
    .family<Map<String, int>, AllocationScope>(
      (ref, _) => ref.watch(allocationRepositoryProvider).activeReservations(),
    );

final allocationHistoryProvider = FutureProvider.autoDispose
    .family<List<AllocationSummary>, AllocationScope>(
      (ref, _) => ref.watch(allocationRepositoryProvider).listHistory(),
    );

final driverAllocationsProvider = FutureProvider.autoDispose
    .family<List<LoadAllocationResult>, String>(
      (ref, _) => ref
          .watch(allocationRepositoryProvider)
          .listDriverConfirmedAllocations(),
    );

String allocationError(Object error) {
  if (error is AllocationConflict) return error.message;
  if (error is ArgumentError) return error.message?.toString() ?? 'Input tidak valid.';
  if (error is PostgrestException) {
    final msg = error.message;
    if (msg.contains('already has an active confirmed allocation')) {
      return 'Armada ini sudah memiliki alokasi aktif terkonfirmasi.';
    }
    if (msg.contains('Insufficient available quantity')) {
      return 'Jumlah muatan tersedia tidak mencukupi karena sebagian sudah direservasi.';
    }
    if (msg.contains('not currently available')) {
      return 'Armada sedang tidak tersedia untuk alokasi baru.';
    }
    if (msg.contains('after physical loading has started')) {
      return 'Alokasi tidak dapat dibatalkan karena proses muat fisik sudah dimulai.';
    }
    return switch (error.code) {
      '23505' => 'Konflik alokasi aktif terdeteksi. Muat ulang data.',
      '23514' => 'Validasi server menolak penempatan atau perubahan status.',
      '42501' => 'Akun ini tidak memiliki izin untuk mengelola alokasi.',
      _ => 'Alokasi belum dapat diproses. Coba lagi.',
    };
  }
  return 'Gagal menghubungi server. Periksa koneksi dan coba lagi.';
}
