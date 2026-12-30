import 'dart:math' as math;

import 'allocation_models.dart';
import 'loading_sequence.dart';
import 'packing_validator.dart';

class _Point3i {
  const _Point3i(this.x, this.y, this.z);
  final int x;
  final int y;
  final int z;

  @override
  bool operator ==(Object other) =>
      other is _Point3i && other.x == x && other.y == y && other.z == z;

  @override
  int get hashCode => Object.hash(x, y, z);
}

enum _SortStrategy {
  footprintThenWeight,
  volumeThenHeight,
  weightThenFootprint,
  maxDimThenVolume,
}

class _StrategyRun {
  const _StrategyRun({
    required this.placed,
    required this.unallocated,
    required this.totalVolumeCm3,
    required this.totalWeightCg,
    required this.maxZUsed,
  });

  final List<PlacedCargoUnit> placed;
  final List<UnallocatedCargoUnit> unallocated;
  final int totalVolumeCm3;
  final int totalWeightCg;
  final int maxZUsed;
}

class _CandidatePlacement {
  const _CandidatePlacement({
    required this.point,
    required this.option,
    required this.score,
  });

  final _Point3i point;
  final OrientationOption option;
  final int score;
}

/// Deterministic Extreme Point 3D Bin Packing heuristic (approximate, NOT
/// mathematically optimal).
class ExtremePointPacker {
  const ExtremePointPacker({this.maxUnits = kMaxAllocationUnits});

  final int maxUnits;

  LoadAllocationResult pack({
    required AllocationVehicle vehicle,
    required List<CargoCandidate> cargos,
    DateTime? timestamp,
  }) => _packInternal(
    vehicle: vehicle,
    cargos: cargos,
    timestamp: timestamp,
  );

  /// Cooperative async variant used on Web to yield between sorting strategies.
  Future<LoadAllocationResult> packAsync({
    required AllocationVehicle vehicle,
    required List<CargoCandidate> cargos,
    DateTime? timestamp,
  }) async {
    final prep = _prepare(vehicle, cargos);
    _StrategyRun? best;
    for (final strategy in _SortStrategy.values) {
      final run = _runStrategy(
        compartment: vehicle.compartment,
        maxPayloadCg: vehicle.maxPayloadCg,
        validUnits: prep.validUnits,
        baseUnallocated: prep.invalidUnallocated,
        strategy: strategy,
      );
      if (best == null || _isBetter(run, best)) {
        best = run;
      }
      await Future<void>.delayed(Duration.zero);
    }
    return _finalize(vehicle, cargos, prep, best!, timestamp);
  }

  LoadAllocationResult _packInternal({
    required AllocationVehicle vehicle,
    required List<CargoCandidate> cargos,
    DateTime? timestamp,
  }) {
    final prep = _prepare(vehicle, cargos);
    _StrategyRun? best;
    for (final strategy in _SortStrategy.values) {
      final run = _runStrategy(
        compartment: vehicle.compartment,
        maxPayloadCg: vehicle.maxPayloadCg,
        validUnits: prep.validUnits,
        baseUnallocated: prep.invalidUnallocated,
        strategy: strategy,
      );
      if (best == null || _isBetter(run, best)) {
        best = run;
      }
    }
    return _finalize(vehicle, cargos, prep, best!, timestamp);
  }

  _PreparedInput _prepare(
    AllocationVehicle vehicle,
    List<CargoCandidate> cargos,
  ) {
    final stopwatch = Stopwatch()..start();
    if (!vehicle.compartment.isValid) {
      throw ArgumentError('Dimensi ruang angkut kendaraan tidak valid.');
    }
    if (vehicle.maxPayloadCg <= 0) {
      throw ArgumentError('Daya angkut kendaraan tidak valid.');
    }

    final validUnits = <ExpandedCargoUnit>[];
    final invalidUnallocated = <UnallocatedCargoUnit>[];
    final cargoLookup = <String, CargoCandidate>{};
    var totalSelected = 0;

    for (final cargo in cargos) {
      if (cargo.selectedQuantity <= 0) continue;
      cargoLookup[cargo.cargoId] = cargo;
      totalSelected += cargo.selectedQuantity;
      if (totalSelected > maxUnits) {
        throw ArgumentError(
          'Jumlah unit ($totalSelected) melebihi batas maksimum $maxUnits unit per alokasi.',
        );
      }
      for (var i = 1; i <= cargo.selectedQuantity; i++) {
        if (!cargo.hasValidDimensions) {
          invalidUnallocated.add(
            UnallocatedCargoUnit(
              cargoId: cargo.cargoId,
              cargoCode: cargo.cargoCode,
              cargoName: cargo.cargoName,
              cargoUnitIndex: i,
              reasonCode: UnallocatedReasonCode.invalidDimensions,
              reasonMessage:
                  'Dimensi (${cargo.rawWidthCm}×${cargo.rawHeightCm}×${cargo.rawLengthCm} cm) harus > 0.',
            ),
          );
          continue;
        }
        if (!cargo.hasValidWeight) {
          invalidUnallocated.add(
            UnallocatedCargoUnit(
              cargoId: cargo.cargoId,
              cargoCode: cargo.cargoCode,
              cargoName: cargo.cargoName,
              cargoUnitIndex: i,
              reasonCode: UnallocatedReasonCode.invalidWeight,
              reasonMessage: 'Berat (${cargo.weightKg} kg) harus > 0.',
            ),
          );
          continue;
        }
        validUnits.add(ExpandedCargoUnit(cargo: cargo, unitIndex: i));
      }
    }

    return _PreparedInput(
      stopwatch: stopwatch,
      validUnits: validUnits,
      invalidUnallocated: invalidUnallocated,
      cargoLookup: cargoLookup,
      totalSelected: totalSelected,
    );
  }

  LoadAllocationResult _finalize(
    AllocationVehicle vehicle,
    List<CargoCandidate> cargos,
    _PreparedInput prep,
    _StrategyRun best,
    DateTime? timestamp,
  ) {
    final ordered = assignLoadingSequence(best.placed);
    final sortedUnallocated = [...best.unallocated]
      ..sort((a, b) {
        final byCode = a.cargoCode.compareTo(b.cargoCode);
        if (byCode != 0) return byCode;
        final byId = a.cargoId.compareTo(b.cargoId);
        if (byId != 0) return byId;
        return a.cargoUnitIndex.compareTo(b.cargoUnitIndex);
      });

    final validation = validateAllocation(
      compartment: vehicle.compartment,
      maxPayloadCg: vehicle.maxPayloadCg,
      placed: ordered,
      unallocated: sortedUnallocated,
      cargoLookup: prep.cargoLookup,
      totalSelectedQuantity: prep.totalSelected,
    );

    final compartmentVolume = vehicle.compartment.volumeCm3;
    final allocatedVolumeM3 = best.totalVolumeCm3 / 1000000.0;
    final allocatedWeightKg = best.totalWeightCg / 100.0;
    final volumeUtil = compartmentVolume == 0
        ? 0.0
        : (best.totalVolumeCm3 / compartmentVolume) * 100.0;
    final weightUtil = vehicle.maxPayloadCg == 0
        ? 0.0
        : (best.totalWeightCg / vehicle.maxPayloadCg) * 100.0;

    prep.stopwatch.stop();
    final selectedCargoIds = [
      for (final cargo in cargos)
        if (cargo.selectedQuantity > 0) cargo.cargoId,
    ]..sort();

    return LoadAllocationResult(
      fleetId: vehicle.fleetId,
      fleetSnapshot: vehicle.toSnapshotJson(),
      algorithmVersion: kAllocationAlgorithmVersion,
      selectedCargoIds: selectedCargoIds,
      compartmentDimensionsCm: vehicle.compartment,
      maxPayloadKg: vehicle.maxPayloadKg,
      allocatedUnits: ordered,
      unallocatedUnits: sortedUnallocated,
      totalSelectedQuantity: prep.totalSelected,
      totalAllocatedQuantity: ordered.length,
      totalUnallocatedQuantity: sortedUnallocated.length,
      totalAllocatedWeightKg: _round2(allocatedWeightKg),
      totalAllocatedVolumeM3: _round4(allocatedVolumeM3),
      volumeUtilizationPercent: _round2(volumeUtil),
      weightUtilizationPercent: _round2(weightUtil),
      executionTimeMs: prep.stopwatch.elapsedMilliseconds,
      validationResult: validation,
      createdAt: timestamp ?? DateTime.now().toUtc(),
    );
  }

  bool _isBetter(_StrategyRun candidate, _StrategyRun current) {
    if (candidate.placed.length != current.placed.length) {
      return candidate.placed.length > current.placed.length;
    }
    if (candidate.totalVolumeCm3 != current.totalVolumeCm3) {
      return candidate.totalVolumeCm3 > current.totalVolumeCm3;
    }
    if (candidate.totalWeightCg != current.totalWeightCg) {
      return candidate.totalWeightCg > current.totalWeightCg;
    }
    return candidate.maxZUsed < current.maxZUsed;
  }

  List<ExpandedCargoUnit> _sortUnits(
    List<ExpandedCargoUnit> source,
    _SortStrategy strategy,
  ) {
    final sorted = [...source];
    sorted.sort((a, b) {
      final ca = a.cargo;
      final cb = b.cargo;

      // Always place stackable non-fragile units first so they form solid bases.
      final supportA = (!ca.isFragile && ca.isStackable) ? 0 : 1;
      final supportB = (!cb.isFragile && cb.isStackable) ? 0 : 1;
      if (supportA != supportB) return supportA.compareTo(supportB);

      final areaA = ca.widthCm * ca.lengthCm;
      final areaB = cb.widthCm * cb.lengthCm;
      final volA = ca.unitVolumeCm3;
      final volB = cb.unitVolumeCm3;
      final maxA = math.max(ca.widthCm, math.max(ca.heightCm, ca.lengthCm));
      final maxB = math.max(cb.widthCm, math.max(cb.heightCm, cb.lengthCm));

      int cmp = switch (strategy) {
        _SortStrategy.footprintThenWeight =>
          areaB != areaA
              ? areaB.compareTo(areaA)
              : cb.weightCg.compareTo(ca.weightCg),
        _SortStrategy.volumeThenHeight =>
          volB != volA
              ? volB.compareTo(volA)
              : cb.heightCm.compareTo(ca.heightCm),
        _SortStrategy.weightThenFootprint =>
          cb.weightCg != ca.weightCg
              ? cb.weightCg.compareTo(ca.weightCg)
              : areaB.compareTo(areaA),
        _SortStrategy.maxDimThenVolume =>
          maxB != maxA ? maxB.compareTo(maxA) : volB.compareTo(volA),
      };
      if (cmp != 0) return cmp;
      if (volB != volA) return volB.compareTo(volA);
      final byId = ca.cargoId.compareTo(cb.cargoId);
      if (byId != 0) return byId;
      return a.unitIndex.compareTo(b.unitIndex);
    });
    return sorted;
  }

  _StrategyRun _runStrategy({
    required CompartmentDimensions compartment,
    required int maxPayloadCg,
    required List<ExpandedCargoUnit> validUnits,
    required List<UnallocatedCargoUnit> baseUnallocated,
    required _SortStrategy strategy,
  }) {
    final orderedUnits = _sortUnits(validUnits, strategy);
    final placed = <PlacedCargoUnit>[];
    final unallocated = <UnallocatedCargoUnit>[...baseUnallocated];
    final extremePoints = <_Point3i>[const _Point3i(0, 0, 0)];

    var remainingPayloadCg = maxPayloadCg;
    var remainingVolumeCm3 = compartment.volumeCm3;
    var totalVolumeCm3 = 0;
    var totalWeightCg = 0;
    var maxZUsed = 0;

    for (final unit in orderedUnits) {
      final cargo = unit.cargo;
      if (cargo.weightCg > remainingPayloadCg) {
        unallocated.add(
          UnallocatedCargoUnit(
            cargoId: cargo.cargoId,
            cargoCode: cargo.cargoCode,
            cargoName: cargo.cargoName,
            cargoUnitIndex: unit.unitIndex,
            reasonCode: UnallocatedReasonCode.payloadLimit,
            reasonMessage:
                'Sisa kapasitas angkut ${(remainingPayloadCg / 100).toStringAsFixed(2)} kg '
                'tidak cukup untuk ${cargo.weightKg.toStringAsFixed(2)} kg.',
          ),
        );
        continue;
      }

      final orientations = allowedOrientations(cargo);
      final fittingAllowed = orientations
          .where(
            (o) =>
                o.widthCm <= compartment.widthCm &&
                o.heightCm <= compartment.heightCm &&
                o.lengthCm <= compartment.lengthCm,
          )
          .toList(growable: false);

      if (fittingAllowed.isEmpty) {
        final anyFits = allUniqueOrientations(cargo).any(
          (o) =>
              o.widthCm <= compartment.widthCm &&
              o.heightCm <= compartment.heightCm &&
              o.lengthCm <= compartment.lengthCm,
        );
        final code = anyFits
            ? UnallocatedReasonCode.noValidOrientation
            : UnallocatedReasonCode.cargoTooLarge;
        final msg = anyFits
            ? 'Muatan dapat masuk jika diputar, tetapi aturan rotasi/pecah belah melarang orientasi tersebut.'
            : 'Dimensi ${cargo.widthCm}×${cargo.heightCm}×${cargo.lengthCm} cm melebihi ruang angkut '
                  '${compartment.widthCm}×${compartment.heightCm}×${compartment.lengthCm} cm.';
        unallocated.add(
          UnallocatedCargoUnit(
            cargoId: cargo.cargoId,
            cargoCode: cargo.cargoCode,
            cargoName: cargo.cargoName,
            cargoUnitIndex: unit.unitIndex,
            reasonCode: code,
            reasonMessage: msg,
          ),
        );
        continue;
      }

      if (cargo.unitVolumeCm3 > remainingVolumeCm3) {
        unallocated.add(
          UnallocatedCargoUnit(
            cargoId: cargo.cargoId,
            cargoCode: cargo.cargoCode,
            cargoName: cargo.cargoName,
            cargoUnitIndex: unit.unitIndex,
            reasonCode: UnallocatedReasonCode.insufficientSpace,
            reasonMessage:
                'Sisa volume ruang angkut (${(remainingVolumeCm3 / 1000000).toStringAsFixed(3)} m³) '
                'tidak cukup untuk unit ini.',
          ),
        );
        continue;
      }

      _CandidatePlacement? bestCandidate;
      var sawStackingViolation = false;
      var sawSupportViolation = false;

      for (final point in extremePoints) {
        for (final option in fittingAllowed) {
          final x = point.x;
          final y = point.y;
          final z = point.z;
          final w = option.widthCm;
          final h = option.heightCm;
          final l = option.lengthCm;

          if (x < 0 ||
              y < 0 ||
              z < 0 ||
              x + w > compartment.widthCm ||
              y + h > compartment.heightCm ||
              z + l > compartment.lengthCm) {
            continue;
          }

          var collides = false;
          for (final existing in placed) {
            if (boxesCollide3D(
              ax: x,
              ay: y,
              az: z,
              aw: w,
              ah: h,
              al: l,
              bx: existing.positionXCm,
              by: existing.positionYCm,
              bz: existing.positionZCm,
              bw: existing.placedWidthCm,
              bh: existing.placedHeightCm,
              bl: existing.placedLengthCm,
            )) {
              collides = true;
              break;
            }
          }
          if (collides) continue;

          final supportFailure = checkPlacementSupport(
            x: x,
            y: y,
            z: z,
            w: w,
            l: l,
            placedUnits: placed,
          );
          if (supportFailure != null) {
            if (supportFailure == UnallocatedReasonCode.stackingRestriction) {
              sawStackingViolation = true;
            } else {
              sawSupportViolation = true;
            }
            continue;
          }

          final score = _scorePlacement(
            compartment: compartment,
            cargo: cargo,
            point: point,
            option: option,
            placed: placed,
          );
          if (bestCandidate == null ||
              score < bestCandidate.score ||
              (score == bestCandidate.score &&
                  _compareTie(point, option, bestCandidate) < 0)) {
            bestCandidate = _CandidatePlacement(
              point: point,
              option: option,
              score: score,
            );
          }
        }
      }

      if (bestCandidate == null) {
        final blockedByNonStackable = !sawStackingViolation &&
            !sawSupportViolation &&
            placed.any(
              (box) =>
                  (box.isFragile || !box.isStackable) &&
                  fittingAllowed.any(
                    (opt) =>
                        box.maxYCm + opt.heightCm <= compartment.heightCm &&
                        box.placedWidthCm >= opt.widthCm &&
                        box.placedLengthCm >= opt.lengthCm,
                  ),
            );
        final (code, message) = (sawStackingViolation || blockedByNonStackable)
            ? (
                UnallocatedReasonCode.stackingRestriction,
                'Ruang tersisa berada di atas barang pecah belah atau non-tumpuk.',
              )
            : sawSupportViolation
            ? (
                UnallocatedReasonCode.supportRestriction,
                'Ruang tersisa tidak memiliki bidang penopang penuh untuk alas muatan.',
              )
            : (
                UnallocatedReasonCode.noFeasiblePlacement,
                'Tidak ditemukan posisi bebas tabrakan yang memenuhi dimensi dan orientasi.',
              );
        unallocated.add(
          UnallocatedCargoUnit(
            cargoId: cargo.cargoId,
            cargoCode: cargo.cargoCode,
            cargoName: cargo.cargoName,
            cargoUnitIndex: unit.unitIndex,
            reasonCode: code,
            reasonMessage: message,
          ),
        );
        continue;
      }

      final p = bestCandidate.point;
      final o = bestCandidate.option;
      final placedUnit = PlacedCargoUnit(
        placementId: unit.placementId,
        cargoId: cargo.cargoId,
        cargoCode: cargo.cargoCode,
        cargoUnitIndex: unit.unitIndex,
        cargoName: cargo.cargoName,
        category: cargo.category,
        positionXCm: p.x,
        positionYCm: p.y,
        positionZCm: p.z,
        placedWidthCm: o.widthCm,
        placedHeightCm: o.heightCm,
        placedLengthCm: o.lengthCm,
        orientation: o.orientation,
        weightKg: cargo.weightKg,
        weightCg: cargo.weightCg,
        isFragile: cargo.isFragile,
        isStackable: cargo.isStackable,
        loadingOrder: placed.length + 1,
      );
      placed.add(placedUnit);
      remainingPayloadCg -= cargo.weightCg;
      remainingVolumeCm3 -= cargo.unitVolumeCm3;
      totalVolumeCm3 += cargo.unitVolumeCm3;
      totalWeightCg += cargo.weightCg;
      if (placedUnit.maxZCm > maxZUsed) maxZUsed = placedUnit.maxZCm;

      _updateExtremePoints(
        extremePoints: extremePoints,
        placedUnit: placedUnit,
        allPlaced: placed,
        compartment: compartment,
      );
    }

    return _StrategyRun(
      placed: placed,
      unallocated: unallocated,
      totalVolumeCm3: totalVolumeCm3,
      totalWeightCg: totalWeightCg,
      maxZUsed: maxZUsed,
    );
  }

  /// Lower score is better.
  int _scorePlacement({
    required CompartmentDimensions compartment,
    required CargoCandidate cargo,
    required _Point3i point,
    required OrientationOption option,
    required List<PlacedCargoUnit> placed,
  }) {
    final frontProgress = point.z + option.lengthCm;
    final heavyLiftPenalty = (point.y > 0) ? (cargo.weightCg ~/ 100) * 5 : 0;
    final gapX = compartment.widthCm - (point.x + option.widthCm);
    final gapZ = compartment.lengthCm - frontProgress;
    // Prefer stacking lower, deeper (smaller Z toward front bulkhead), tighter X.
    return (point.y * 10000) +
        (point.z * 250) +
        (frontProgress * 120) +
        (point.x * 15) +
        heavyLiftPenalty +
        (gapX ~/ 5) +
        (gapZ ~/ 20);
  }

  int _compareTie(
    _Point3i point,
    OrientationOption option,
    _CandidatePlacement current,
  ) {
    final byY = point.y.compareTo(current.point.y);
    if (byY != 0) return byY;
    final byZ = point.z.compareTo(current.point.z);
    if (byZ != 0) return byZ;
    final byX = point.x.compareTo(current.point.x);
    if (byX != 0) return byX;
    return option.orientation.index.compareTo(
      current.option.orientation.index,
    );
  }

  void _updateExtremePoints({
    required List<_Point3i> extremePoints,
    required PlacedCargoUnit placedUnit,
    required List<PlacedCargoUnit> allPlaced,
    required CompartmentDimensions compartment,
  }) {
    final raw = <_Point3i>[
      _Point3i(placedUnit.maxXCm, placedUnit.positionYCm, placedUnit.positionZCm),
      _Point3i(placedUnit.positionXCm, placedUnit.positionYCm, placedUnit.maxZCm),
      if (placedUnit.isStackable && !placedUnit.isFragile)
        _Point3i(placedUnit.positionXCm, placedUnit.maxYCm, placedUnit.positionZCm),
    ];

    // Add floor-level drop projections for better side-by-side filling.
    if (placedUnit.positionYCm > 0) {
      raw.add(_Point3i(placedUnit.maxXCm, 0, placedUnit.positionZCm));
      raw.add(_Point3i(placedUnit.positionXCm, 0, placedUnit.maxZCm));
    }

    // Add orthogonal projections onto existing boxes along Z and X axes.
    for (final other in allPlaced) {
      if (identical(other, placedUnit)) continue;
      if (placedUnit.positionYCm >= other.positionYCm &&
          placedUnit.positionYCm < other.maxYCm) {
        if (placedUnit.maxXCm < other.maxXCm &&
            placedUnit.positionZCm >= other.maxZCm) {
          raw.add(_Point3i(placedUnit.maxXCm, placedUnit.positionYCm, other.maxZCm));
        }
        if (placedUnit.maxZCm < other.maxZCm &&
            placedUnit.positionXCm >= other.maxXCm) {
          raw.add(_Point3i(other.maxXCm, placedUnit.positionYCm, placedUnit.maxZCm));
        }
      }
      // Top surface cross-corner points for multi-surface full-footprint support.
      if (other.isStackable &&
          !other.isFragile &&
          other.maxYCm == placedUnit.maxYCm) {
        raw.add(_Point3i(other.positionXCm, placedUnit.maxYCm, placedUnit.positionZCm));
        raw.add(_Point3i(placedUnit.positionXCm, placedUnit.maxYCm, other.positionZCm));
      }
    }

    final seen = <_Point3i>{};
    final filtered = <_Point3i>[];
    for (final pt in [...extremePoints, ...raw]) {
      if (pt.x < 0 ||
          pt.y < 0 ||
          pt.z < 0 ||
          pt.x >= compartment.widthCm ||
          pt.y >= compartment.heightCm ||
          pt.z >= compartment.lengthCm) {
        continue;
      }
      if (!seen.add(pt)) continue;
      var insideExisting = false;
      for (final box in allPlaced) {
        if (pt.x >= box.positionXCm &&
            pt.x < box.maxXCm &&
            pt.y >= box.positionYCm &&
            pt.y < box.maxYCm &&
            pt.z >= box.positionZCm &&
            pt.z < box.maxZCm) {
          insideExisting = true;
          break;
        }
      }
      if (!insideExisting) filtered.add(pt);
    }

    filtered.sort((a, b) {
      final byY = a.y.compareTo(b.y);
      if (byY != 0) return byY;
      final byZ = a.z.compareTo(b.z);
      if (byZ != 0) return byZ;
      return a.x.compareTo(b.x);
    });

    // Keep point set bounded so 100-500 unit workloads remain responsive.
    extremePoints
      ..clear()
      ..addAll(filtered.length > 260 ? filtered.take(260) : filtered);
  }
}

class _PreparedInput {
  const _PreparedInput({
    required this.stopwatch,
    required this.validUnits,
    required this.invalidUnallocated,
    required this.cargoLookup,
    required this.totalSelected,
  });

  final Stopwatch stopwatch;
  final List<ExpandedCargoUnit> validUnits;
  final List<UnallocatedCargoUnit> invalidUnallocated;
  final Map<String, CargoCandidate> cargoLookup;
  final int totalSelected;
}

double _round2(double value) => (value * 100).roundToDouble() / 100;
double _round4(double value) => (value * 10000).roundToDouble() / 10000;
