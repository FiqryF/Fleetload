import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../allocation/data/allocation_repository.dart';
import '../../allocation/domain/allocation_models.dart';
import '../../auth/domain/profile.dart';
import '../domain/loading_models.dart';

class LoadingSchemaUnavailable implements Exception {
  const LoadingSchemaUnavailable([
    this.message = 'Migrasi QR Loading & Unloading belum diterapkan pada server Supabase ini.',
  ]);
  final String message;

  @override
  String toString() => message;
}

class LoadingAccessDenied implements Exception {
  const LoadingAccessDenied(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class QrLoadingRepository {
  Future<List<AllocationSummary>> listConfirmedAllocations();
  Future<LoadingSessionData> getLoadingSession(String allocationId);
  Future<void> transition(String allocationId, String action);
  Future<List<QrScanLogEntry>> listScanLogs({
    String? allocationId,
    int limit = 100,
  });
  Future<QrScanOutcome> verifyLoadingScan({
    required String allocationId,
    required String scannedCode,
    required QrVerificationMethod method,
    String notes = '',
    String? idempotencyKey,
  });
  Future<QrScanOutcome> verifyUnloadingScan({
    required String allocationId,
    required String scannedCode,
    required QrVerificationMethod method,
    String notes = '',
    String? idempotencyKey,
  });
}

bool _isMissingSchemaError(Object error) {
  if (error is PostgrestException) {
    return error.code == 'PGRST202' ||
        error.code == 'PGRST205' ||
        error.code == '42883' ||
        error.code == '42P01' ||
        error.code == '42703';
  }
  return false;
}

class SupabaseQrLoadingRepository implements QrLoadingRepository {
  SupabaseQrLoadingRepository(this.client);
  final SupabaseClient client;

  @override
  Future<void> transition(String allocationId, String action) async {
    try {
      await client.rpc<String>(
        'transition_physical_operation',
        params: {'p_allocation_id': allocationId, 'p_action': action},
      );
    } catch (error) {
      if (_isMissingSchemaError(error)) throw const LoadingSchemaUnavailable();
      rethrow;
    }
  }

  @override
  Future<List<AllocationSummary>> listConfirmedAllocations() async {
    try {
      final rows = await client
          .from('load_allocations')
          .select()
          .eq('status', 'confirmed')
          .order('confirmed_at', ascending: false)
          .limit(50);
      return [for (final row in rows) AllocationSummary.fromRow(row)];
    } catch (error) {
      if (_isMissingSchemaError(error)) {
        throw const LoadingSchemaUnavailable();
      }
      rethrow;
    }
  }

  @override
  Future<LoadingSessionData> getLoadingSession(String allocationId) async {
    try {
      final header = await client
          .from('load_allocations')
          .select()
          .eq('id', allocationId)
          .single();
      final itemRows = await client
          .from('load_allocation_items')
          .select()
          .eq('allocation_id', allocationId)
          .order('loading_order', ascending: true);
      final logs = await listScanLogs(allocationId: allocationId, limit: 50);

      final snapshot = header['fleet_dimension_snapshot'] is Map
          ? Map<String, dynamic>.from(header['fleet_dimension_snapshot'] as Map)
          : <String, dynamic>{};
      final comp = CompartmentDimensions.fromRaw(
        widthCm:
            (snapshot['packed_width_cm'] ?? snapshot['cargo_width_cm'] ?? 0)
                as num,
        heightCm:
            (snapshot['packed_height_cm'] ?? snapshot['cargo_height_cm'] ?? 0)
                as num,
        lengthCm:
            (snapshot['packed_length_cm'] ?? snapshot['cargo_length_cm'] ?? 0)
                as num,
      );
      final allocCode = header['allocation_code'] as String;
      final placed = <PlacedCargoUnit>[];
      final items = <AllocationLoadingItem>[];

      for (final raw in itemRows) {
        final row = Map<String, dynamic>.from(raw);
        final physicalNumber = row['physical_unit_number'];
        final qr = row['unit_qr_code'] as String?;
        if (physicalNumber is! int || qr == null) {
          throw const LoadingSchemaUnavailable();
        }
        final unit = PlacedCargoUnit.fromJson(row);
        placed.add(unit);
        items.add(
          AllocationLoadingItem(
            id: row['id'] as String,
            placement: unit,
            qrCode: qr,
            physicalUnitNumber: physicalNumber,
            loadingStatus: UnitLoadingStatus.fromValue(
              row['loading_status'] as String?,
            ),
            loadedAt: row['loaded_at'] == null
                ? null
                : DateTime.parse(row['loaded_at'] as String),
            loadedBy: row['loaded_by'] as String?,
            unloadedAt: row['unloaded_at'] == null
                ? null
                : DateTime.parse(row['unloaded_at'] as String),
            unloadedBy: row['unloaded_by'] as String?,
          ),
        );
      }

      final allocation = LoadAllocationResult(
        allocationId: header['id'] as String,
        allocationCode: allocCode,
        fleetId: header['fleet_id'] as String,
        fleetSnapshot: snapshot.cast<String, Object?>(),
        algorithmVersion: header['algorithm_version'] as String,
        selectedCargoIds: {for (final p in placed) p.cargoId}.toList()..sort(),
        compartmentDimensionsCm: comp,
        maxPayloadKg: (header['max_payload_snapshot_kg'] as num).toDouble(),
        allocatedUnits: placed,
        unallocatedUnits: const [],
        totalSelectedQuantity: (header['selected_quantity'] as num).toInt(),
        totalAllocatedQuantity: (header['allocated_quantity'] as num).toInt(),
        totalUnallocatedQuantity: (header['unallocated_quantity'] as num)
            .toInt(),
        totalAllocatedWeightKg: (header['allocated_weight_kg'] as num)
            .toDouble(),
        totalAllocatedVolumeM3: (header['allocated_volume_m3'] as num)
            .toDouble(),
        volumeUtilizationPercent: (header['volume_utilization_percent'] as num)
            .toDouble(),
        weightUtilizationPercent: (header['weight_utilization_percent'] as num)
            .toDouble(),
        executionTimeMs: (header['execution_time_ms'] as num).toInt(),
        validationResult: const AllocationValidationResult(issues: []),
        status: AllocationStatus.fromValue(header['status'] as String),
        createdAt: DateTime.parse(header['created_at'] as String),
        confirmedAt: header['confirmed_at'] == null
            ? null
            : DateTime.parse(header['confirmed_at'] as String),
      );

      return LoadingSessionData(
        allocation: allocation,
        items: items,
        logs: logs,
        physicalStatus:
            header['physical_status'] as String? ?? 'waiting_loading',
      );
    } catch (error) {
      if (_isMissingSchemaError(error)) {
        throw const LoadingSchemaUnavailable();
      }
      rethrow;
    }
  }

  @override
  Future<List<QrScanLogEntry>> listScanLogs({
    String? allocationId,
    int limit = 100,
  }) async {
    try {
      final base = client
          .from('qr_scan_logs')
          .select('*, load_allocations(allocation_code)');
      final filtered = allocationId == null
          ? base
          : base.eq('allocation_id', allocationId);
      final rows = await filtered
          .order('scanned_at', ascending: false)
          .limit(limit);
      return [
        for (final row in rows)
          QrScanLogEntry.fromRow(Map<String, dynamic>.from(row)),
      ];
    } catch (error) {
      if (_isMissingSchemaError(error)) {
        throw const LoadingSchemaUnavailable();
      }
      rethrow;
    }
  }

  @override
  Future<QrScanOutcome> verifyLoadingScan({
    required String allocationId,
    required String scannedCode,
    required QrVerificationMethod method,
    String notes = '',
    String? idempotencyKey,
  }) async {
    try {
      final raw = await client.rpc<Map<String, dynamic>>(
        'verify_qr_loading_scan',
        params: {
          'p_allocation_id': allocationId,
          'p_scanned_code': scannedCode.trim(),
          'p_verification_method': method.value,
          'p_notes': notes.trim(),
          'p_idempotency_key': idempotencyKey,
        },
      );
      return QrScanOutcome.fromJson(Map<String, dynamic>.from(raw));
    } catch (error) {
      if (_isMissingSchemaError(error)) {
        throw const LoadingSchemaUnavailable();
      }
      rethrow;
    }
  }

  @override
  Future<QrScanOutcome> verifyUnloadingScan({
    required String allocationId,
    required String scannedCode,
    required QrVerificationMethod method,
    String notes = '',
    String? idempotencyKey,
  }) async {
    try {
      final raw = await client.rpc<Map<String, dynamic>>(
        'verify_qr_unloading_scan',
        params: {
          'p_allocation_id': allocationId,
          'p_scanned_code': scannedCode.trim(),
          'p_verification_method': method.value,
          'p_notes': notes.trim(),
          'p_idempotency_key': idempotencyKey,
        },
      );
      return QrScanOutcome.fromJson(Map<String, dynamic>.from(raw));
    } catch (error) {
      if (_isMissingSchemaError(error)) {
        throw const LoadingSchemaUnavailable();
      }
      rethrow;
    }
  }
}

typedef LoadingScope = ({String accountId, UserRole role});

final qrLoadingRepositoryProvider = Provider<QrLoadingRepository>(
  (_) => SupabaseQrLoadingRepository(Supabase.instance.client),
);

Duration? _noRetryForSchemaOrAuth(int retryCount, Object error) {
  if (error is LoadingSchemaUnavailable || error is LoadingAccessDenied) {
    return null;
  }
  return retryCount >= 1 ? null : const Duration(milliseconds: 500);
}

final confirmedAllocationsForLoadingProvider = FutureProvider.autoDispose
    .family<List<AllocationSummary>, LoadingScope>(
      (ref, _) =>
          ref.watch(qrLoadingRepositoryProvider).listConfirmedAllocations(),
      retry: _noRetryForSchemaOrAuth,
    );

final loadingSessionProvider = FutureProvider.autoDispose
    .family<LoadingSessionData, ({String accountId, String allocationId})>(
      (ref, key) => ref
          .watch(qrLoadingRepositoryProvider)
          .getLoadingSession(key.allocationId),
      retry: _noRetryForSchemaOrAuth,
    );

final qrScanLogsProvider = FutureProvider.autoDispose
    .family<List<QrScanLogEntry>, LoadingScope>(
      (ref, _) => ref.watch(qrLoadingRepositoryProvider).listScanLogs(),
      retry: _noRetryForSchemaOrAuth,
    );

String loadingError(Object error) {
  if (error is LoadingSchemaUnavailable) return error.message;
  if (error is LoadingAccessDenied) return error.message;
  if (error is PostgrestException) {
    final msg = error.message;
    if (msg.contains('only unload allocations assigned')) {
      return 'Pengemudi hanya dapat membongkar alokasi pada armada yang ditugaskan.';
    }
    if (msg.contains('Only active admin or warehouse staff')) {
      return 'Hanya Admin atau Petugas Gudang yang dapat memverifikasi proses muat.';
    }
    return switch (error.code) {
      '42501' =>
        'Akun ini tidak memiliki izin untuk aksi verifikasi QR tersebut.',
      '22023' => 'Format kode QR atau metode verifikasi tidak valid.',
      '23514' =>
        'Alokasi tidak berada dalam status terkonfirmasi untuk verifikasi QR.',
      _ => 'Verifikasi QR belum dapat diproses. Coba lagi.',
    };
  }
  return 'Gagal menghubungi server. Periksa koneksi dan coba lagi.';
}
