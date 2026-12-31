/// Pure Dart models for FleetLoad Smart Load Allocation (Phase 2.3.2).
///
/// Internal coordinate system (integer centimeters):
/// - X: compartment width  [0, compartment.widthCm]
/// - Y: compartment height [0, compartment.heightCm]
/// - Z: compartment length [0, compartment.lengthCm] (0 = front bulkhead, L = rear entry)
///
/// Origin is the minimum corner (0, 0, 0) of the usable cargo compartment.
library;

const String kAllocationAlgorithmVersion = 'ep-3d-v1.0.0';
const int kMaxAllocationUnits = 500;

enum AllocationStatus {
  draft('draft', 'Draft'),
  confirmed('confirmed', 'Terkonfirmasi'),
  fulfilled('fulfilled', 'Terkirim'),
  cancelled('cancelled', 'Dibatalkan');

  const AllocationStatus(this.value, this.label);
  final String value;
  final String label;

  static AllocationStatus fromValue(String raw) => AllocationStatus.values
      .firstWhere((e) => e.value == raw, orElse: () => AllocationStatus.draft);
}

/// Axis-aligned permutation of original `(width, height, length)`.
///
/// The three letters identify which original dimension maps to the placed
/// `(X = width, Y = height, Z = length)` axes respectively.
enum CargoOrientation {
  whl('WHL', 'Normal (L×T×P)'),
  lhw('LHW', 'Putar 90° tegak'),
  hwl('HWL', 'Rebah samping A'),
  hlw('HLW', 'Rebah samping B'),
  wlh('WLH', 'Rebah depan A'),
  lwh('LWH', 'Rebah depan B');

  const CargoOrientation(this.code, this.label);
  final String code;
  final String label;

  static CargoOrientation fromCode(String raw) => CargoOrientation.values
      .firstWhere((e) => e.code == raw, orElse: () => CargoOrientation.whl);

  ({int widthCm, int heightCm, int lengthCm}) apply(
    int widthCm,
    int heightCm,
    int lengthCm,
  ) => switch (this) {
    whl => (widthCm: widthCm, heightCm: heightCm, lengthCm: lengthCm),
    lhw => (widthCm: lengthCm, heightCm: heightCm, lengthCm: widthCm),
    hwl => (widthCm: heightCm, heightCm: widthCm, lengthCm: lengthCm),
    hlw => (widthCm: heightCm, heightCm: lengthCm, lengthCm: widthCm),
    wlh => (widthCm: widthCm, heightCm: lengthCm, lengthCm: heightCm),
    lwh => (widthCm: lengthCm, heightCm: widthCm, lengthCm: heightCm),
  };
}

enum UnallocatedReasonCode {
  invalidDimensions('INVALID_DIMENSIONS', 'Dimensi muatan tidak valid'),
  invalidWeight('INVALID_WEIGHT', 'Berat muatan tidak valid'),
  cargoTooLarge('CARGO_TOO_LARGE', 'Ukuran muatan melebihi ruang angkut'),
  payloadLimit('PAYLOAD_LIMIT', 'Melebihi batas daya angkut kendaraan'),
  insufficientSpace(
    'INSUFFICIENT_SPACE',
    'Sisa volume ruang angkut tidak cukup',
  ),
  noValidOrientation(
    'NO_VALID_ORIENTATION',
    'Tidak ada orientasi yang diizinkan agar muatan muat',
  ),
  stackingRestriction(
    'STACKING_RESTRICTION',
    'Terhalang aturan tumpuk barang pecah belah atau non-tumpuk',
  ),
  supportRestriction(
    'SUPPORT_RESTRICTION',
    'Tidak ada bidang penopang penuh untuk muatan ini',
  ),
  noFeasiblePlacement(
    'NO_FEASIBLE_PLACEMENT',
    'Tidak ditemukan posisi bebas tabrakan yang valid',
  );

  const UnallocatedReasonCode(this.code, this.label);
  final String code;
  final String label;

  static UnallocatedReasonCode fromCode(String raw) =>
      UnallocatedReasonCode.values.firstWhere(
        (e) => e.code == raw,
        orElse: () => UnallocatedReasonCode.noFeasiblePlacement,
      );
}

class CompartmentDimensions {
  const CompartmentDimensions({
    required this.widthCm,
    required this.heightCm,
    required this.lengthCm,
  });

  /// Conservatively floors decimal database dimensions so packing never
  /// exceeds the physical compartment envelope.
  factory CompartmentDimensions.fromRaw({
    required num widthCm,
    required num heightCm,
    required num lengthCm,
  }) => CompartmentDimensions(
    widthCm: widthCm.floor(),
    heightCm: heightCm.floor(),
    lengthCm: lengthCm.floor(),
  );

  final int widthCm;
  final int heightCm;
  final int lengthCm;

  int get volumeCm3 => widthCm * heightCm * lengthCm;
  double get volumeM3 => volumeCm3 / 1000000.0;
  bool get isValid => widthCm > 0 && heightCm > 0 && lengthCm > 0;

  Map<String, Object?> toJson() => {
    'width_cm': widthCm,
    'height_cm': heightCm,
    'length_cm': lengthCm,
  };

  factory CompartmentDimensions.fromJson(Map<String, dynamic> json) =>
      CompartmentDimensions(
        widthCm: (json['width_cm'] as num).floor(),
        heightCm: (json['height_cm'] as num).floor(),
        lengthCm: (json['length_cm'] as num).floor(),
      );
}

class AllocationVehicle {
  AllocationVehicle({
    required this.fleetId,
    required this.fleetCode,
    required this.vehicleName,
    required this.vehicleType,
    required this.licensePlate,
    this.assignedDriverId,
    required this.rawLengthCm,
    required this.rawWidthCm,
    required this.rawHeightCm,
    required this.maxPayloadKg,
    this.status = 'available',
    this.isActive = true,
  }) : compartment = CompartmentDimensions.fromRaw(
         widthCm: rawWidthCm,
         heightCm: rawHeightCm,
         lengthCm: rawLengthCm,
       ),
       maxPayloadCg = (maxPayloadKg * 100).round();

  final String fleetId;
  final String fleetCode;
  final String vehicleName;
  final String vehicleType;
  final String licensePlate;
  final String? assignedDriverId;
  final double rawLengthCm;
  final double rawWidthCm;
  final double rawHeightCm;
  final CompartmentDimensions compartment;
  final double maxPayloadKg;

  /// Payload in integer units of 0.01 kg (10 grams / decagrams) to eliminate floating-point drift.
  final int maxPayloadCg;
  final String status;
  final bool isActive;

  Map<String, Object?> toSnapshotJson() => {
    'fleet_id': fleetId,
    'fleet_code': fleetCode,
    'vehicle_name': vehicleName,
    'vehicle_type': vehicleType,
    'license_plate': licensePlate,
    'assigned_driver_id': assignedDriverId,
    'cargo_length_cm': rawLengthCm,
    'cargo_width_cm': rawWidthCm,
    'cargo_height_cm': rawHeightCm,
    'packed_width_cm': compartment.widthCm,
    'packed_height_cm': compartment.heightCm,
    'packed_length_cm': compartment.lengthCm,
    'max_payload_kg': maxPayloadKg,
  };
}

class CargoCandidate {
  CargoCandidate({
    required this.cargoId,
    required this.cargoCode,
    required this.cargoName,
    required this.category,
    required this.destination,
    required this.rawLengthCm,
    required this.rawWidthCm,
    required this.rawHeightCm,
    required this.weightKg,
    required this.selectedQuantity,
    required this.isFragile,
    required this.isStackable,
    required this.allowRotation,
  }) : widthCm = rawWidthCm.ceil(),
       heightCm = rawHeightCm.ceil(),
       lengthCm = rawLengthCm.ceil(),
       weightCg = (weightKg * 100).round();

  final String cargoId;
  final String cargoCode;
  final String cargoName;
  final String category;
  final String destination;
  final double rawLengthCm;
  final double rawWidthCm;
  final double rawHeightCm;

  /// Conservatively ceiled integer cm dimensions so packed footprint never
  /// underestimates the real cargo size.
  final int widthCm;
  final int heightCm;
  final int lengthCm;
  final double weightKg;

  /// Unit weight in integer units of 0.01 kg (10 grams / decagrams) to prevent float drift.
  final int weightCg;
  final int selectedQuantity;
  final bool isFragile;
  final bool isStackable;
  final bool allowRotation;

  bool get hasValidDimensions =>
      rawLengthCm > 0 &&
      rawWidthCm > 0 &&
      rawHeightCm > 0 &&
      widthCm > 0 &&
      heightCm > 0 &&
      lengthCm > 0;

  bool get hasValidWeight => weightKg > 0 && weightCg > 0;
  int get unitVolumeCm3 => widthCm * heightCm * lengthCm;

  Map<String, Object?> toSnapshotJson() => {
    'cargo_id': cargoId,
    'cargo_code': cargoCode,
    'cargo_name': cargoName,
    'category': category,
    'destination': destination,
    'length_cm': rawLengthCm,
    'width_cm': rawWidthCm,
    'height_cm': rawHeightCm,
    'weight_kg': weightKg,
    'is_fragile': isFragile,
    'is_stackable': isStackable,
    'allow_rotation': allowRotation,
  };
}

class ExpandedCargoUnit {
  const ExpandedCargoUnit({required this.cargo, required this.unitIndex});

  final CargoCandidate cargo;
  final int unitIndex;

  String get placementId => '${cargo.cargoId}#$unitIndex';
}

class OrientationOption {
  const OrientationOption({
    required this.orientation,
    required this.widthCm,
    required this.heightCm,
    required this.lengthCm,
  });

  final CargoOrientation orientation;
  final int widthCm;
  final int heightCm;
  final int lengthCm;
}

/// Returns unique valid axis-aligned orientations for [cargo].
///
/// Policy:
/// - `allowRotation == false`: only original `WHL`.
/// - `allowRotation == true && isFragile == true`: upright yaw-only (`WHL`, `LHW`)
///   so fragile items are never tipped sideways or upside-down.
/// - `allowRotation == true && isFragile == false`: all 6 permutations.
///
/// Duplicate dimension triples (cubes or symmetric sides) are removed.
List<OrientationOption> allowedOrientations(CargoCandidate cargo) {
  final candidates = !cargo.allowRotation
      ? const [CargoOrientation.whl]
      : cargo.isFragile
      ? const [CargoOrientation.whl, CargoOrientation.lhw]
      : CargoOrientation.values;
  return _deduplicateOrientations(
    candidates,
    cargo.widthCm,
    cargo.heightCm,
    cargo.lengthCm,
  );
}

List<OrientationOption> allUniqueOrientations(CargoCandidate cargo) =>
    _deduplicateOrientations(
      CargoOrientation.values,
      cargo.widthCm,
      cargo.heightCm,
      cargo.lengthCm,
    );

List<OrientationOption> _deduplicateOrientations(
  List<CargoOrientation> orientations,
  int widthCm,
  int heightCm,
  int lengthCm,
) {
  final seen = <(int, int, int)>{};
  final result = <OrientationOption>[];
  for (final orientation in orientations) {
    final dims = orientation.apply(widthCm, heightCm, lengthCm);
    if (seen.add((dims.widthCm, dims.heightCm, dims.lengthCm))) {
      result.add(
        OrientationOption(
          orientation: orientation,
          widthCm: dims.widthCm,
          heightCm: dims.heightCm,
          lengthCm: dims.lengthCm,
        ),
      );
    }
  }
  return result;
}

class PlacedCargoUnit {
  const PlacedCargoUnit({
    required this.placementId,
    required this.cargoId,
    required this.cargoCode,
    required this.cargoUnitIndex,
    required this.cargoName,
    required this.category,
    required this.positionXCm,
    required this.positionYCm,
    required this.positionZCm,
    required this.placedWidthCm,
    required this.placedHeightCm,
    required this.placedLengthCm,
    required this.orientation,
    required this.weightKg,
    required this.weightCg,
    required this.isFragile,
    required this.isStackable,
    required this.loadingOrder,
    this.qrCode,
    this.loadingStatus,
  });

  final String placementId;
  final String cargoId;
  final String cargoCode;
  final int cargoUnitIndex;
  final String cargoName;
  final String category;
  final int positionXCm;
  final int positionYCm;
  final int positionZCm;
  final int placedWidthCm;
  final int placedHeightCm;
  final int placedLengthCm;
  final CargoOrientation orientation;
  final double weightKg;
  final int weightCg;
  final bool isFragile;
  final bool isStackable;
  final int loadingOrder;
  final String? qrCode;
  final String? loadingStatus;

  int get maxXCm => positionXCm + placedWidthCm;
  int get maxYCm => positionYCm + placedHeightCm;
  int get maxZCm => positionZCm + placedLengthCm;
  int get volumeCm3 => placedWidthCm * placedHeightCm * placedLengthCm;

  PlacedCargoUnit copyWith({
    int? loadingOrder,
    String? qrCode,
    String? loadingStatus,
  }) => PlacedCargoUnit(
    placementId: placementId,
    cargoId: cargoId,
    cargoCode: cargoCode,
    cargoUnitIndex: cargoUnitIndex,
    cargoName: cargoName,
    category: category,
    positionXCm: positionXCm,
    positionYCm: positionYCm,
    positionZCm: positionZCm,
    placedWidthCm: placedWidthCm,
    placedHeightCm: placedHeightCm,
    placedLengthCm: placedLengthCm,
    orientation: orientation,
    weightKg: weightKg,
    weightCg: weightCg,
    isFragile: isFragile,
    isStackable: isStackable,
    loadingOrder: loadingOrder ?? this.loadingOrder,
    qrCode: qrCode ?? this.qrCode,
    loadingStatus: loadingStatus ?? this.loadingStatus,
  );

  Map<String, Object?> toJson() => {
    'placement_id': placementId,
    'cargo_id': cargoId,
    'cargo_code': cargoCode,
    'cargo_unit_index': cargoUnitIndex,
    'cargo_name': cargoName,
    'category': category,
    'position_x_cm': positionXCm,
    'position_y_cm': positionYCm,
    'position_z_cm': positionZCm,
    'placed_width_cm': placedWidthCm,
    'placed_height_cm': placedHeightCm,
    'placed_length_cm': placedLengthCm,
    'orientation': orientation.code,
    'weight_kg': weightKg,
    'is_fragile': isFragile,
    'is_stackable': isStackable,
    'loading_order': loadingOrder,
  };

  factory PlacedCargoUnit.fromJson(Map<String, dynamic> json) {
    final snapshot = json['cargo_snapshot'] is Map
        ? Map<String, dynamic>.from(json['cargo_snapshot'] as Map)
        : const <String, dynamic>{};
    final weight = (json['weight_kg'] as num).toDouble();
    return PlacedCargoUnit(
      placementId: json['placement_id'] as String,
      cargoId: json['cargo_id'] as String,
      cargoCode: (json['cargo_code'] ?? snapshot['cargo_code'] ?? '') as String,
      cargoUnitIndex: (json['cargo_unit_index'] as num).toInt(),
      cargoName: (json['cargo_name'] ?? snapshot['cargo_name'] ?? '') as String,
      category:
          (json['category'] ?? snapshot['category'] ?? 'general') as String,
      positionXCm: (json['position_x_cm'] as num).toInt(),
      positionYCm: (json['position_y_cm'] as num).toInt(),
      positionZCm: (json['position_z_cm'] as num).toInt(),
      placedWidthCm: (json['placed_width_cm'] as num).toInt(),
      placedHeightCm: (json['placed_height_cm'] as num).toInt(),
      placedLengthCm: (json['placed_length_cm'] as num).toInt(),
      orientation: CargoOrientation.fromCode(json['orientation'] as String),
      weightKg: weight,
      weightCg: (weight * 100).round(),
      isFragile: json['is_fragile'] as bool? ?? false,
      isStackable: json['is_stackable'] as bool? ?? true,
      loadingOrder: (json['loading_order'] as num).toInt(),
      qrCode: json['qr_code'] as String?,
      loadingStatus: json['loading_status'] as String?,
    );
  }
}

class UnallocatedCargoUnit {
  const UnallocatedCargoUnit({
    required this.cargoId,
    required this.cargoCode,
    required this.cargoName,
    required this.cargoUnitIndex,
    required this.reasonCode,
    required this.reasonMessage,
  });

  final String cargoId;
  final String cargoCode;
  final String cargoName;
  final int cargoUnitIndex;
  final UnallocatedReasonCode reasonCode;
  final String reasonMessage;

  Map<String, Object?> toJson() => {
    'cargo_id': cargoId,
    'cargo_code': cargoCode,
    'cargo_name': cargoName,
    'cargo_unit_index': cargoUnitIndex,
    'reason_code': reasonCode.code,
    'reason_message': reasonMessage,
  };

  factory UnallocatedCargoUnit.fromJson(Map<String, dynamic> json) {
    final snapshot = json['cargo_snapshot'] is Map
        ? Map<String, dynamic>.from(json['cargo_snapshot'] as Map)
        : const <String, dynamic>{};
    return UnallocatedCargoUnit(
      cargoId: json['cargo_id'] as String,
      cargoCode: (json['cargo_code'] ?? snapshot['cargo_code'] ?? '') as String,
      cargoName: (json['cargo_name'] ?? snapshot['cargo_name'] ?? '') as String,
      cargoUnitIndex: (json['cargo_unit_index'] as num).toInt(),
      reasonCode: UnallocatedReasonCode.fromCode(json['reason_code'] as String),
      reasonMessage: json['reason_message'] as String,
    );
  }
}

class AllocationValidationIssue {
  const AllocationValidationIssue({
    required this.code,
    required this.message,
    this.placementId,
  });

  final String code;
  final String message;
  final String? placementId;

  Map<String, Object?> toJson() => {
    'code': code,
    'message': message,
    if (placementId != null) 'placement_id': placementId,
  };
}

class AllocationValidationResult {
  const AllocationValidationResult({required this.issues});

  final List<AllocationValidationIssue> issues;
  bool get isValid => issues.isEmpty;

  Map<String, Object?> toJson() => {
    'is_valid': isValid,
    'issues': [for (final issue in issues) issue.toJson()],
  };
}

class LoadAllocationResult {
  const LoadAllocationResult({
    this.allocationId,
    this.allocationCode,
    required this.fleetId,
    required this.fleetSnapshot,
    required this.algorithmVersion,
    required this.selectedCargoIds,
    required this.compartmentDimensionsCm,
    required this.maxPayloadKg,
    required this.allocatedUnits,
    required this.unallocatedUnits,
    required this.totalSelectedQuantity,
    required this.totalAllocatedQuantity,
    required this.totalUnallocatedQuantity,
    required this.totalAllocatedWeightKg,
    required this.totalAllocatedVolumeM3,
    required this.volumeUtilizationPercent,
    required this.weightUtilizationPercent,
    required this.executionTimeMs,
    required this.validationResult,
    this.status = AllocationStatus.draft,
    required this.createdAt,
    this.confirmedAt,
  });

  final String? allocationId;
  final String? allocationCode;
  final String fleetId;
  final Map<String, Object?> fleetSnapshot;
  final String algorithmVersion;
  final List<String> selectedCargoIds;
  final CompartmentDimensions compartmentDimensionsCm;
  final double maxPayloadKg;
  final List<PlacedCargoUnit> allocatedUnits;
  final List<UnallocatedCargoUnit> unallocatedUnits;
  final int totalSelectedQuantity;
  final int totalAllocatedQuantity;
  final int totalUnallocatedQuantity;
  final double totalAllocatedWeightKg;
  final double totalAllocatedVolumeM3;
  final double volumeUtilizationPercent;
  final double weightUtilizationPercent;
  final int executionTimeMs;
  final AllocationValidationResult validationResult;
  final AllocationStatus status;
  final DateTime createdAt;
  final DateTime? confirmedAt;

  /// Returns allocated unit count grouped by `cargoId`.
  Map<String, int> get allocatedCountsByCargo {
    final counts = <String, int>{};
    for (final unit in allocatedUnits) {
      counts[unit.cargoId] = (counts[unit.cargoId] ?? 0) + 1;
    }
    return counts;
  }

  /// Returns unallocated unit count grouped by `cargoId`.
  Map<String, int> get unallocatedCountsByCargo {
    final counts = <String, int>{};
    for (final unit in unallocatedUnits) {
      counts[unit.cargoId] = (counts[unit.cargoId] ?? 0) + 1;
    }
    return counts;
  }

  LoadAllocationResult copyWith({
    String? allocationId,
    String? allocationCode,
    AllocationStatus? status,
    DateTime? confirmedAt,
  }) => LoadAllocationResult(
    allocationId: allocationId ?? this.allocationId,
    allocationCode: allocationCode ?? this.allocationCode,
    fleetId: fleetId,
    fleetSnapshot: fleetSnapshot,
    algorithmVersion: algorithmVersion,
    selectedCargoIds: selectedCargoIds,
    compartmentDimensionsCm: compartmentDimensionsCm,
    maxPayloadKg: maxPayloadKg,
    allocatedUnits: allocatedUnits,
    unallocatedUnits: unallocatedUnits,
    totalSelectedQuantity: totalSelectedQuantity,
    totalAllocatedQuantity: totalAllocatedQuantity,
    totalUnallocatedQuantity: totalUnallocatedQuantity,
    totalAllocatedWeightKg: totalAllocatedWeightKg,
    totalAllocatedVolumeM3: totalAllocatedVolumeM3,
    volumeUtilizationPercent: volumeUtilizationPercent,
    weightUtilizationPercent: weightUtilizationPercent,
    executionTimeMs: executionTimeMs,
    validationResult: validationResult,
    status: status ?? this.status,
    createdAt: createdAt,
    confirmedAt: confirmedAt ?? this.confirmedAt,
  );

  Map<String, Object?> toJson() => {
    'allocation_id': allocationId,
    'allocation_code': allocationCode,
    'fleet_id': fleetId,
    'fleet_snapshot': fleetSnapshot,
    'algorithm_version': algorithmVersion,
    'selected_cargo_ids': selectedCargoIds,
    'compartment_dimensions_cm': compartmentDimensionsCm.toJson(),
    'max_payload_kg': maxPayloadKg,
    'allocated_units': [for (final u in allocatedUnits) u.toJson()],
    'unallocated_units': [for (final u in unallocatedUnits) u.toJson()],
    'total_selected_quantity': totalSelectedQuantity,
    'total_allocated_quantity': totalAllocatedQuantity,
    'total_unallocated_quantity': totalUnallocatedQuantity,
    'total_allocated_weight_kg': totalAllocatedWeightKg,
    'total_allocated_volume_m3': totalAllocatedVolumeM3,
    'volume_utilization_percent': volumeUtilizationPercent,
    'weight_utilization_percent': weightUtilizationPercent,
    'execution_time_ms': executionTimeMs,
    'validation_result': validationResult.toJson(),
    'status': status.value,
    'created_at': createdAt.toUtc().toIso8601String(),
    'confirmed_at': confirmedAt?.toUtc().toIso8601String(),
  };
}
