import '../../allocation/domain/allocation_models.dart';

enum UnitLoadingStatus {
  pending('pending', 'Menunggu muat'),
  loaded('loaded', 'Dimuat'),
  unloaded('unloaded', 'Dibongkar');

  const UnitLoadingStatus(this.value, this.label);
  final String value;
  final String label;

  static UnitLoadingStatus fromValue(String? raw) =>
      UnitLoadingStatus.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => UnitLoadingStatus.pending,
      );
}

enum QrScanType {
  load('load', 'Muat'),
  unload('unload', 'Bongkar');

  const QrScanType(this.value, this.label);
  final String value;
  final String label;

  static QrScanType fromValue(String? raw) =>
      raw == 'unload' ? QrScanType.unload : QrScanType.load;
}

enum QrVerificationMethod {
  qrCamera('qr_camera', 'Kamera QR'),
  manualCode('manual_code', 'Input kode');

  const QrVerificationMethod(this.value, this.label);
  final String value;
  final String label;

  static QrVerificationMethod fromValue(String? raw) => raw == 'manual_code'
      ? QrVerificationMethod.manualCode
      : QrVerificationMethod.qrCamera;
}

class AllocationLoadingItem {
  const AllocationLoadingItem({
    required this.id,
    required this.placement,
    required this.qrCode,
    this.physicalUnitNumber,
    required this.loadingStatus,
    this.loadedAt,
    this.loadedBy,
    this.unloadedAt,
    this.unloadedBy,
  });

  final String id;
  final PlacedCargoUnit placement;
  final String qrCode;
  final int? physicalUnitNumber;
  int get labelUnitNumber => physicalUnitNumber ?? placement.cargoUnitIndex;
  final UnitLoadingStatus loadingStatus;
  final DateTime? loadedAt;
  final String? loadedBy;
  final DateTime? unloadedAt;
  final String? unloadedBy;

  bool get isLoadedOrUnloaded =>
      loadingStatus == UnitLoadingStatus.loaded ||
      loadingStatus == UnitLoadingStatus.unloaded;

  AllocationLoadingItem copyWith({
    UnitLoadingStatus? loadingStatus,
    DateTime? loadedAt,
    String? loadedBy,
    DateTime? unloadedAt,
    String? unloadedBy,
  }) => AllocationLoadingItem(
    id: id,
    placement: placement,
    qrCode: qrCode,
    loadingStatus: loadingStatus ?? this.loadingStatus,
    loadedAt: loadedAt ?? this.loadedAt,
    loadedBy: loadedBy ?? this.loadedBy,
    unloadedAt: unloadedAt ?? this.unloadedAt,
    unloadedBy: unloadedBy ?? this.unloadedBy,
  );
}

class QrScanLogEntry {
  const QrScanLogEntry({
    required this.id,
    required this.allocationId,
    this.allocationCode,
    this.allocationItemId,
    this.cargoId,
    required this.scanType,
    required this.accepted,
    required this.verificationMethod,
    required this.scannedCode,
    this.rejectionReason,
    required this.scannedBy,
    required this.scannedAt,
    this.notes = '',
  });

  final String id;
  final String allocationId;
  final String? allocationCode;
  final String? allocationItemId;
  final String? cargoId;
  final QrScanType scanType;
  final bool accepted;
  final QrVerificationMethod verificationMethod;
  final String scannedCode;
  final String? rejectionReason;
  final String scannedBy;
  final DateTime scannedAt;
  final String notes;

  factory QrScanLogEntry.fromRow(Map<String, dynamic> row) {
    final alloc = row['load_allocations'];
    return QrScanLogEntry(
      id: row['id'] as String,
      allocationId: row['allocation_id'] as String,
      allocationCode: alloc is Map ? alloc['allocation_code'] as String? : null,
      allocationItemId: row['allocation_item_id'] as String?,
      cargoId: row['cargo_id'] as String?,
      scanType: QrScanType.fromValue(row['scan_type'] as String?),
      accepted: row['scan_result'] == 'accepted',
      verificationMethod: QrVerificationMethod.fromValue(
        row['verification_method'] as String?,
      ),
      scannedCode: (row['scanned_code'] ?? '') as String,
      rejectionReason: row['rejection_reason'] as String?,
      scannedBy: (row['scanned_by'] ?? '') as String,
      scannedAt: DateTime.parse(row['scanned_at'] as String),
      notes: (row['notes'] ?? '') as String,
    );
  }
}

class LoadingSessionData {
  const LoadingSessionData({
    required this.allocation,
    required this.items,
    required this.logs,
    this.physicalStatus = 'waiting_loading',
  });

  final LoadAllocationResult allocation;
  final List<AllocationLoadingItem> items;
  final List<QrScanLogEntry> logs;
  final String physicalStatus;

  int get totalCount => items.length;
  int get loadedCount => items.where((i) => i.isLoadedOrUnloaded).length;
  int get unloadedCount =>
      items.where((i) => i.loadingStatus == UnitLoadingStatus.unloaded).length;
  int get pendingCount =>
      items.where((i) => i.loadingStatus == UnitLoadingStatus.pending).length;

  double get loadingProgress => totalCount == 0 ? 0 : loadedCount / totalCount;
  double get unloadingProgress =>
      totalCount == 0 ? 0 : unloadedCount / totalCount;
}

class QrScanOutcome {
  const QrScanOutcome({
    required this.ok,
    required this.code,
    required this.message,
    this.outOfSequence = false,
    this.blockingLoadingOrder,
    this.allocationItemId,
    this.placementId,
    this.qrCode,
    this.cargoCode,
    this.cargoName,
    this.cargoUnitIndex,
    this.loadingOrder,
    this.loadedCount = 0,
    this.unloadedCount = 0,
    this.totalCount = 0,
    this.logId,
  });

  final bool ok;
  final String code;
  final String message;
  final bool outOfSequence;
  final int? blockingLoadingOrder;
  final String? allocationItemId;
  final String? placementId;
  final String? qrCode;
  final String? cargoCode;
  final String? cargoName;
  final int? cargoUnitIndex;
  final int? loadingOrder;
  final int loadedCount;
  final int unloadedCount;
  final int totalCount;
  final String? logId;

  factory QrScanOutcome.fromJson(Map<String, dynamic> json) => QrScanOutcome(
    ok: json['ok'] as bool? ?? false,
    code: (json['code'] ?? 'UNKNOWN') as String,
    message: (json['message'] ?? '') as String,
    outOfSequence: json['out_of_sequence'] as bool? ?? false,
    blockingLoadingOrder: (json['blocking_loading_order'] as num?)?.toInt(),
    allocationItemId: json['allocation_item_id'] as String?,
    placementId: json['placement_id'] as String?,
    qrCode: json['qr_code'] as String?,
    cargoCode: json['cargo_code'] as String?,
    cargoName: json['cargo_name'] as String?,
    cargoUnitIndex: (json['cargo_unit_index'] as num?)?.toInt(),
    loadingOrder: (json['loading_order'] as num?)?.toInt(),
    loadedCount: (json['loaded_count'] as num?)?.toInt() ?? 0,
    unloadedCount: (json['unloaded_count'] as num?)?.toInt() ?? 0,
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    logId: json['log_id'] as String?,
  );
}

String qrRejectionLabel(String? reason) => switch (reason) {
  'CODE_NOT_IN_ALLOCATION' => 'Kode tidak terdaftar pada alokasi',
  'DUPLICATE_LOAD' => 'Duplikat verifikasi muat',
  'DUPLICATE_UNLOAD' => 'Duplikat verifikasi bongkar',
  'ALREADY_UNLOADED' => 'Unit sudah dibongkar',
  'NOT_LOADED_YET' => 'Unit belum dimuat',
  'SUPPORT_NOT_LOADED' => 'Penopang di bawah belum dimuat',
  'UPPER_CARGO_STILL_LOADED' => 'Muatan di atas masih terpasang',
  null || '' => '',
  _ => reason,
};
