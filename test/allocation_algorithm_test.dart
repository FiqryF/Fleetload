import 'dart:convert';

import 'package:fleetload/features/allocation/domain/allocation_models.dart';
import 'package:fleetload/features/allocation/domain/allocation_viewer_contract.dart';
import 'package:fleetload/features/allocation/domain/extreme_point_packer.dart';
import 'package:fleetload/features/allocation/domain/loading_sequence.dart';
import 'package:fleetload/features/allocation/domain/packing_validator.dart';
import 'package:flutter_test/flutter_test.dart';

AllocationVehicle makeVehicle({
  double lengthCm = 200,
  double widthCm = 100,
  double heightCm = 100,
  double payloadKg = 500,
  String vehicleType = 'box_truck',
}) => AllocationVehicle(
  fleetId: 'fleet-1',
  fleetCode: 'FLT-01',
  vehicleName: 'Box Truck Uji',
  vehicleType: vehicleType,
  licensePlate: 'D 1234 FL',
  rawLengthCm: lengthCm,
  rawWidthCm: widthCm,
  rawHeightCm: heightCm,
  maxPayloadKg: payloadKg,
);

CargoCandidate makeCargo({
  required String id,
  required double lengthCm,
  required double widthCm,
  required double heightCm,
  required double weightKg,
  int qty = 1,
  bool fragile = false,
  bool stackable = true,
  bool allowRotation = true,
}) => CargoCandidate(
  cargoId: id,
  cargoCode: id.toUpperCase(),
  cargoName: 'Muatan $id',
  category: 'general',
  destination: 'Bandung',
  rawLengthCm: lengthCm,
  rawWidthCm: widthCm,
  rawHeightCm: heightCm,
  weightKg: weightKg,
  selectedQuantity: qty,
  isFragile: fragile,
  isStackable: stackable,
  allowRotation: allowRotation,
);

void main() {
  const packer = ExtremePointPacker();

  test('empty selection returns zero allocated and valid invariants', () {
    final res = packer.pack(vehicle: makeVehicle(), cargos: const []);
    expect(res.totalSelectedQuantity, 0);
    expect(res.totalAllocatedQuantity, 0);
    expect(res.totalUnallocatedQuantity, 0);
    expect(res.volumeUtilizationPercent, 0);
    expect(res.weightUtilizationPercent, 0);
    expect(res.validationResult.isValid, isTrue);
  });

  test('single exact-fit cargo yields 100% volume utilization', () {
    final res = packer.pack(
      vehicle: makeVehicle(lengthCm: 200, widthCm: 100, heightCm: 100, payloadKg: 250),
      cargos: [makeCargo(id: 'c1', lengthCm: 200, widthCm: 100, heightCm: 100, weightKg: 125)],
    );
    expect(res.totalAllocatedQuantity, 1);
    expect(res.volumeUtilizationPercent, 100.0);
    expect(res.weightUtilizationPercent, 50.0);
    expect(res.allocatedUnits.first.loadingOrder, 1);
    expect(res.validationResult.isValid, isTrue);
  });

  test('multiple cargos pack tightly with valid face-to-face contact', () {
    final res = packer.pack(
      vehicle: makeVehicle(lengthCm: 200, widthCm: 100, heightCm: 100, payloadKg: 500),
      cargos: [
        makeCargo(id: 'c1', lengthCm: 50, widthCm: 50, heightCm: 50, weightKg: 10, qty: 16),
      ],
    );
    expect(res.totalAllocatedQuantity, 16);
    expect(res.volumeUtilizationPercent, 100.0);
    expect(res.totalAllocatedWeightKg, 160.0);
    expect(res.weightUtilizationPercent, 32.0);
    expect(res.validationResult.isValid, isTrue);
  });

  test('oversized cargo is rejected with CARGO_TOO_LARGE', () {
    final res = packer.pack(
      vehicle: makeVehicle(lengthCm: 200, widthCm: 100, heightCm: 100),
      cargos: [makeCargo(id: 'big', lengthCm: 250, widthCm: 120, heightCm: 120, weightKg: 10)],
    );
    expect(res.totalAllocatedQuantity, 0);
    expect(res.unallocatedUnits.single.reasonCode, UnallocatedReasonCode.cargoTooLarge);
    expect(res.validationResult.isValid, isTrue);
  });

  test('rotation required vs prohibited and duplicate orientation dedup', () {
    final cube = makeCargo(id: 'cube', lengthCm: 40, widthCm: 40, heightCm: 40, weightKg: 5);
    expect(allowedOrientations(cube).length, 1);

    final fragile = makeCargo(
      id: 'frag',
      lengthCm: 60,
      widthCm: 40,
      heightCm: 50,
      weightKg: 5,
      fragile: true,
      allowRotation: true,
    );
    expect(
      allowedOrientations(fragile).map((e) => e.orientation).toList(),
      [CargoOrientation.whl, CargoOrientation.lhw],
    );

    final vehicle = makeVehicle(lengthCm: 80, widthCm: 120, heightCm: 100);
    final rotOff = packer.pack(
      vehicle: vehicle,
      cargos: [
        makeCargo(id: 'long', lengthCm: 110, widthCm: 60, heightCm: 50, weightKg: 10, allowRotation: false),
      ],
    );
    expect(rotOff.totalAllocatedQuantity, 0);
    expect(rotOff.unallocatedUnits.single.reasonCode, UnallocatedReasonCode.noValidOrientation);

    final rotOn = packer.pack(
      vehicle: vehicle,
      cargos: [
        makeCargo(id: 'long', lengthCm: 110, widthCm: 60, heightCm: 50, weightKg: 10, allowRotation: true),
      ],
    );
    expect(rotOn.totalAllocatedQuantity, 1);
    expect(rotOn.allocatedUnits.single.orientation, isNot(CargoOrientation.whl));
    expect(rotOn.validationResult.isValid, isTrue);
  });

  test('payload limit produces partial allocation with PAYLOAD_LIMIT reasons', () {
    final res = packer.pack(
      vehicle: makeVehicle(lengthCm: 200, widthCm: 100, heightCm: 100, payloadKg: 35),
      cargos: [makeCargo(id: 'heavy', lengthCm: 40, widthCm: 40, heightCm: 40, weightKg: 10, qty: 5)],
    );
    expect(res.totalAllocatedQuantity, 3);
    expect(res.totalUnallocatedQuantity, 2);
    expect(res.totalAllocatedWeightKg, 30);
    expect(
      res.unallocatedUnits.every((u) => u.reasonCode == UnallocatedReasonCode.payloadLimit),
      isTrue,
    );
    expect(res.validationResult.isValid, isTrue);
  });

  test('fragile and non-stackable cargo cannot support stacked boxes', () {
    // 100 x 50 x 100 fits at most 2 boxes on the floor (y=0).
    // Because all 3 units are non-stackable / fragile, the 3rd cannot stack on top.
    final res = packer.pack(
      vehicle: makeVehicle(lengthCm: 100, widthCm: 50, heightCm: 100),
      cargos: [
        makeCargo(id: 'frag', lengthCm: 50, widthCm: 50, heightCm: 50, weightKg: 5, fragile: true, stackable: false, qty: 2),
        makeCargo(id: 'top', lengthCm: 50, widthCm: 50, heightCm: 50, weightKg: 5, stackable: false, qty: 1),
      ],
    );
    expect(res.totalAllocatedQuantity, 2);
    expect(res.totalUnallocatedQuantity, 1);
    expect(res.unallocatedUnits.single.reasonCode, UnallocatedReasonCode.stackingRestriction);
    expect(res.validationResult.isValid, isTrue);

    // When a stackable box IS present, the packer places it below fragile units validly.
    final mixed = packer.pack(
      vehicle: makeVehicle(lengthCm: 100, widthCm: 50, heightCm: 100),
      cargos: [
        makeCargo(id: 'frag', lengthCm: 50, widthCm: 50, heightCm: 50, weightKg: 5, fragile: true, stackable: false, qty: 2),
        makeCargo(id: 'base', lengthCm: 50, widthCm: 50, heightCm: 50, weightKg: 5, stackable: true, qty: 1),
      ],
    );
    expect(mixed.totalAllocatedQuantity, 3);
    expect(mixed.validationResult.isValid, isTrue);
  });

  test('multi-surface full-footprint support is accepted by validator', () {
    final a = PlacedCargoUnit(
      placementId: 'a#1',
      cargoId: 'a',
      cargoCode: 'A',
      cargoUnitIndex: 1,
      cargoName: 'A',
      category: 'general',
      positionXCm: 0,
      positionYCm: 0,
      positionZCm: 0,
      placedWidthCm: 50,
      placedHeightCm: 50,
      placedLengthCm: 50,
      orientation: CargoOrientation.whl,
      weightKg: 10,
      weightCg: 1000,
      isFragile: false,
      isStackable: true,
      loadingOrder: 1,
    );
    final b = PlacedCargoUnit(
      placementId: 'b#1',
      cargoId: 'b',
      cargoCode: 'B',
      cargoUnitIndex: 1,
      cargoName: 'B',
      category: 'general',
      positionXCm: 50,
      positionYCm: 0,
      positionZCm: 0,
      placedWidthCm: 50,
      placedHeightCm: 50,
      placedLengthCm: 50,
      orientation: CargoOrientation.whl,
      weightKg: 10,
      weightCg: 1000,
      isFragile: false,
      isStackable: true,
      loadingOrder: 2,
    );
    final bridge = PlacedCargoUnit(
      placementId: 'c#1',
      cargoId: 'c',
      cargoCode: 'C',
      cargoUnitIndex: 1,
      cargoName: 'Bridge',
      category: 'general',
      positionXCm: 0,
      positionYCm: 50,
      positionZCm: 0,
      placedWidthCm: 100,
      placedHeightCm: 50,
      placedLengthCm: 50,
      orientation: CargoOrientation.whl,
      weightKg: 12,
      weightCg: 1200,
      isFragile: false,
      isStackable: true,
      loadingOrder: 3,
    );
    final ordered = assignLoadingSequence([bridge, b, a]);
    expect(ordered.last.placementId, 'c#1');
    expect(ordered.last.loadingOrder, 3);
    final validation = validateAllocation(
      compartment: const CompartmentDimensions(widthCm: 100, heightCm: 100, lengthCm: 100),
      maxPayloadCg: 10000,
      placed: ordered,
      unallocated: const [],
      cargoLookup: const {},
      totalSelectedQuantity: 3,
    );
    expect(validation.isValid, isTrue);
  });

  test('independent validator catches collision, out-of-bounds, and overhang', () {
    const comp = CompartmentDimensions(widthCm: 100, heightCm: 100, lengthCm: 100);
    const badCollision = [
      PlacedCargoUnit(
        placementId: 'p1', cargoId: 'c', cargoCode: 'C', cargoUnitIndex: 1, cargoName: 'C', category: 'general',
        positionXCm: 0, positionYCm: 0, positionZCm: 0, placedWidthCm: 60, placedHeightCm: 50, placedLengthCm: 50,
        orientation: CargoOrientation.whl, weightKg: 10, weightCg: 1000, isFragile: false, isStackable: true, loadingOrder: 1,
      ),
      PlacedCargoUnit(
        placementId: 'p2', cargoId: 'c', cargoCode: 'C', cargoUnitIndex: 2, cargoName: 'C', category: 'general',
        positionXCm: 50, positionYCm: 0, positionZCm: 0, placedWidthCm: 60, placedHeightCm: 50, placedLengthCm: 50,
        orientation: CargoOrientation.whl, weightKg: 10, weightCg: 1000, isFragile: false, isStackable: true, loadingOrder: 2,
      ),
    ];
    final vCol = validateAllocation(
      compartment: comp, maxPayloadCg: 10000, placed: badCollision, unallocated: const [],
      cargoLookup: const {}, totalSelectedQuantity: 2,
    );
    expect(vCol.issues.map((e) => e.code), containsAll(['COLLISION', 'OUT_OF_BOUNDS']));

    const floating = [
      PlacedCargoUnit(
        placementId: 'p1', cargoId: 'c', cargoCode: 'C', cargoUnitIndex: 1, cargoName: 'C', category: 'general',
        positionXCm: 0, positionYCm: 50, positionZCm: 0, placedWidthCm: 50, placedHeightCm: 50, placedLengthCm: 50,
        orientation: CargoOrientation.whl, weightKg: 10, weightCg: 1000, isFragile: false, isStackable: true, loadingOrder: 1,
      ),
    ];
    final vFloat = validateAllocation(
      compartment: comp, maxPayloadCg: 10000, placed: floating, unallocated: const [],
      cargoLookup: const {}, totalSelectedQuantity: 1,
    );
    expect(vFloat.issues.map((e) => e.code), contains('UNSUPPORTED_CARGO'));
  });

  test('invalid dimensions and weight are reported without crashing', () {
    final res = packer.pack(
      vehicle: makeVehicle(),
      cargos: [
        makeCargo(id: 'd0', lengthCm: 0, widthCm: 20, heightCm: 20, weightKg: 5),
        makeCargo(id: 'w0', lengthCm: 20, widthCm: 20, heightCm: 20, weightKg: 0),
      ],
    );
    expect(res.totalAllocatedQuantity, 0);
    expect(
      res.unallocatedUnits.map((u) => u.reasonCode).toSet(),
      {UnallocatedReasonCode.invalidDimensions, UnallocatedReasonCode.invalidWeight},
    );
    expect(res.validationResult.isValid, isTrue);
  });

  test('deterministic repeated runs produce identical serialized placements', () {
    final vehicle = makeVehicle(lengthCm: 430, widthCm: 190, heightCm: 195, payloadKg: 2500);
    final cargos = [
      makeCargo(id: 'a', lengthCm: 80, widthCm: 60, heightCm: 50, weightKg: 25, qty: 8),
      makeCargo(id: 'b', lengthCm: 50, widthCm: 40, heightCm: 40, weightKg: 12, qty: 10, fragile: true, stackable: false),
      makeCargo(id: 'c', lengthCm: 100, widthCm: 60, heightCm: 55, weightKg: 40, qty: 5, allowRotation: false),
    ];
    final fixed = DateTime.utc(2026, 12, 30, 12, 0);
    final run1 = packer.pack(vehicle: vehicle, cargos: cargos, timestamp: fixed);
    final run2 = packer.pack(vehicle: vehicle, cargos: cargos, timestamp: fixed);
    final j1 = jsonEncode({...run1.toJson(), 'execution_time_ms': 0});
    final j2 = jsonEncode({...run2.toJson(), 'execution_time_ms': 0});
    expect(j1, j2);
    expect(run1.validationResult.isValid, isTrue);
  });

  test('Phase 2.3.3 viewer contract maps min-corner cm to GLB center meters accurately', () {
    final vehicle = makeVehicle(lengthCm: 430, widthCm: 190, heightCm: 195, vehicleType: 'box_truck');
    final res = packer.pack(
      vehicle: vehicle,
      cargos: [
        makeCargo(id: 'b1', lengthCm: 100, widthCm: 50, heightCm: 40, weightKg: 20, allowRotation: false),
      ],
    );
    final contract = buildAllocationViewerContract(result: res);
    expect(contract['contract_version'], '1.0.0');
    final model = contract['vehicle_model'] as Map<String, Object?>;
    expect(model['model_path'], 'assets/models/trucks/box_truck.glb');
    expect(model['cargo_origin_node'], 'Cargo_Origin');
    final placements = contract['placements'] as List<Object?>;
    final first = placements.first as Map<String, Object?>;
    final center = first['glb_center_m'] as Map<String, Object?>;
    // Box truck Cargo_Origin = (-0.95, 0.92, -3.06), Cargo_Max.z = 1.24.
    // Unit placed at (0, 0, 0) with placed dims (50, 40, 100) cm:
    // center.x = -0.95 + 0.25 = -0.70, center.y = 0.92 + 0.20 = 1.12, center.z = 1.24 - 0.50 = 0.74
    expect(center['x'], -0.7);
    expect(center['y'], 1.12);
    expect(center['z'], 0.74);
  });
}
