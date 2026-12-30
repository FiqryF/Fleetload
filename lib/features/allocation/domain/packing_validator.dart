import 'dart:math' as math;

import 'allocation_models.dart';

/// Computes strict positive overlap between two integer intervals `[a0, a1)` and `[b0, b1)`.
///
/// Face-to-face contact (`a1 == b0` or `b1 == a0`) returns `0` and is NOT an overlap.
int intervalOverlap(int a0, int a1, int b0, int b1) {
  final overlap = math.min<int>(a1, b1) - math.max<int>(a0, b0);
  return overlap > 0 ? overlap : 0;
}

/// Returns true when two axis-aligned boxes strictly intersect in 3D space.
bool boxesCollide3D({
  required int ax,
  required int ay,
  required int az,
  required int aw,
  required int ah,
  required int al,
  required int bx,
  required int by,
  required int bz,
  required int bw,
  required int bh,
  required int bl,
}) =>
    intervalOverlap(ax, ax + aw, bx, bx + bw) > 0 &&
    intervalOverlap(ay, ay + ah, by, by + bh) > 0 &&
    intervalOverlap(az, az + al, bz, bz + bl) > 0;

/// Evaluates whether a box placed at `(x, y, z)` with `(w, h, l)` has valid
/// full-footprint support from already-placed units.
///
/// Returns `null` when valid, or the exact [UnallocatedReasonCode] explaining
/// why support failed (`stackingRestriction` or `supportRestriction`).
UnallocatedReasonCode? checkPlacementSupport({
  required int x,
  required int y,
  required int z,
  required int w,
  required int l,
  required List<PlacedCargoUnit> placedUnits,
}) {
  if (y == 0) return null;
  final requiredArea = w * l;
  var supportedArea = 0;
  for (final sup in placedUnits) {
    if (sup.maxYCm != y) continue;
    final ox = intervalOverlap(x, x + w, sup.positionXCm, sup.maxXCm);
    if (ox == 0) continue;
    final oz = intervalOverlap(z, z + l, sup.positionZCm, sup.maxZCm);
    if (oz == 0) continue;
    if (sup.isFragile || !sup.isStackable) {
      return UnallocatedReasonCode.stackingRestriction;
    }
    supportedArea += ox * oz;
  }
  return supportedArea == requiredArea
      ? null
      : UnallocatedReasonCode.supportRestriction;
}

/// Independent post-allocation validator verifying every mathematical invariant.
AllocationValidationResult validateAllocation({
  required CompartmentDimensions compartment,
  required int maxPayloadCg,
  required List<PlacedCargoUnit> placed,
  required List<UnallocatedCargoUnit> unallocated,
  required Map<String, CargoCandidate> cargoLookup,
  required int totalSelectedQuantity,
}) {
  final issues = <AllocationValidationIssue>[];

  if (!compartment.isValid) {
    issues.add(
      const AllocationValidationIssue(
        code: 'INVALID_COMPARTMENT',
        message: 'Dimensi ruang angkut tidak valid.',
      ),
    );
  }
  if (maxPayloadCg <= 0) {
    issues.add(
      const AllocationValidationIssue(
        code: 'INVALID_PAYLOAD',
        message: 'Batas daya angkut kendaraan tidak valid.',
      ),
    );
  }
  if (placed.length + unallocated.length != totalSelectedQuantity) {
    issues.add(
      AllocationValidationIssue(
        code: 'QUANTITY_MISMATCH',
        message:
            'Jumlah teralokasi (${placed.length}) + tidak teralokasi '
            '(${unallocated.length}) tidak sama dengan jumlah dipilih '
            '($totalSelectedQuantity).',
      ),
    );
  }

  final seenIds = <String>{};
  final seenCargoUnit = <(String, int)>{};
  final seenOrders = <int>{};
  var totalWeightCg = 0;

  for (final unit in placed) {
    if (!seenIds.add(unit.placementId)) {
      issues.add(
        AllocationValidationIssue(
          code: 'DUPLICATE_PLACEMENT_ID',
          message: 'Duplikat placement_id: ${unit.placementId}.',
          placementId: unit.placementId,
        ),
      );
    }
    if (!seenCargoUnit.add((unit.cargoId, unit.cargoUnitIndex))) {
      issues.add(
        AllocationValidationIssue(
          code: 'DUPLICATE_CARGO_UNIT',
          message:
              'Unit muatan duplikat: ${unit.cargoId}#${unit.cargoUnitIndex}.',
          placementId: unit.placementId,
        ),
      );
    }
    if (unit.loadingOrder < 1 ||
        unit.loadingOrder > placed.length ||
        !seenOrders.add(unit.loadingOrder)) {
      issues.add(
        AllocationValidationIssue(
          code: 'INVALID_LOADING_ORDER',
          message: 'Urutan muat tidak valid: ${unit.loadingOrder}.',
          placementId: unit.placementId,
        ),
      );
    }

    if (unit.placedWidthCm <= 0 ||
        unit.placedHeightCm <= 0 ||
        unit.placedLengthCm <= 0) {
      issues.add(
        AllocationValidationIssue(
          code: 'INVALID_PLACED_DIMENSIONS',
          message: 'Dimensi penempatan harus positif.',
          placementId: unit.placementId,
        ),
      );
    }

    if (unit.positionXCm < 0 ||
        unit.positionYCm < 0 ||
        unit.positionZCm < 0 ||
        unit.maxXCm > compartment.widthCm ||
        unit.maxYCm > compartment.heightCm ||
        unit.maxZCm > compartment.lengthCm) {
      issues.add(
        AllocationValidationIssue(
          code: 'OUT_OF_BOUNDS',
          message: 'Muatan berada di luar batas ruang angkut.',
          placementId: unit.placementId,
        ),
      );
    }

    final cargo = cargoLookup[unit.cargoId];
    if (cargo != null) {
      final allowed = allowedOrientations(cargo);
      final matchesOrientation = allowed.any(
        (opt) =>
            opt.orientation == unit.orientation &&
            opt.widthCm == unit.placedWidthCm &&
            opt.heightCm == unit.placedHeightCm &&
            opt.lengthCm == unit.placedLengthCm,
      );
      if (!matchesOrientation) {
        // Also accept equivalent orientation code for symmetric dimensions.
        final expectedDims = unit.orientation.apply(
          cargo.widthCm,
          cargo.heightCm,
          cargo.lengthCm,
        );
        final allowedByRule =
            (cargo.allowRotation ||
                unit.orientation == CargoOrientation.whl) &&
            (!cargo.isFragile ||
                unit.orientation == CargoOrientation.whl ||
                unit.orientation == CargoOrientation.lhw);
        final matchesDims =
            expectedDims.widthCm == unit.placedWidthCm &&
            expectedDims.heightCm == unit.placedHeightCm &&
            expectedDims.lengthCm == unit.placedLengthCm;
        if (!allowedByRule || !matchesDims) {
          issues.add(
            AllocationValidationIssue(
              code: 'INVALID_ORIENTATION',
              message:
                  'Orientasi ${unit.orientation.code} melanggar aturan muatan.',
              placementId: unit.placementId,
            ),
          );
        }
      }
    }

    totalWeightCg += unit.weightCg;
  }

  if (totalWeightCg > maxPayloadCg) {
    issues.add(
      AllocationValidationIssue(
        code: 'PAYLOAD_EXCEEDED',
        message:
            'Total berat ${(totalWeightCg / 100).toStringAsFixed(2)} kg melebihi '
            'kapasitas ${(maxPayloadCg / 100).toStringAsFixed(2)} kg.',
      ),
    );
  }

  // Pairwise collision check.
  for (var i = 0; i < placed.length; i++) {
    final a = placed[i];
    for (var j = i + 1; j < placed.length; j++) {
      final b = placed[j];
      if (boxesCollide3D(
        ax: a.positionXCm,
        ay: a.positionYCm,
        az: a.positionZCm,
        aw: a.placedWidthCm,
        ah: a.placedHeightCm,
        al: a.placedLengthCm,
        bx: b.positionXCm,
        by: b.positionYCm,
        bz: b.positionZCm,
        bw: b.placedWidthCm,
        bh: b.placedHeightCm,
        bl: b.placedLengthCm,
      )) {
        issues.add(
          AllocationValidationIssue(
            code: 'COLLISION',
            message: 'Tabrakan antara ${a.placementId} dan ${b.placementId}.',
            placementId: a.placementId,
          ),
        );
      }
    }
  }

  // Full-footprint support, stacking rules, and loading dependency order.
  for (final unit in placed) {
    if (unit.positionYCm == 0) continue;
    final requiredArea = unit.placedWidthCm * unit.placedLengthCm;
    var supportedArea = 0;
    for (final sup in placed) {
      if (identical(sup, unit) || sup.maxYCm != unit.positionYCm) continue;
      final ox = intervalOverlap(
        unit.positionXCm,
        unit.maxXCm,
        sup.positionXCm,
        sup.maxXCm,
      );
      if (ox == 0) continue;
      final oz = intervalOverlap(
        unit.positionZCm,
        unit.maxZCm,
        sup.positionZCm,
        sup.maxZCm,
      );
      if (oz == 0) continue;
      if (sup.isFragile || !sup.isStackable) {
        issues.add(
          AllocationValidationIssue(
            code: 'INVALID_SUPPORT_SURFACE',
            message:
                '${unit.placementId} bertumpu pada muatan terlarang '
                '${sup.placementId}.',
            placementId: unit.placementId,
          ),
        );
      }
      if (sup.loadingOrder >= unit.loadingOrder) {
        issues.add(
          AllocationValidationIssue(
            code: 'INVALID_SUPPORT_ORDER',
            message:
                'Penopang ${sup.placementId} (urutan ${sup.loadingOrder}) harus '
                'dimuat sebelum ${unit.placementId} (urutan ${unit.loadingOrder}).',
            placementId: unit.placementId,
          ),
        );
      }
      supportedArea += ox * oz;
    }
    if (supportedArea != requiredArea) {
      issues.add(
        AllocationValidationIssue(
          code: 'UNSUPPORTED_CARGO',
          message:
              '${unit.placementId} tidak memiliki penopang penuh '
              '($supportedArea/$requiredArea cm²).',
          placementId: unit.placementId,
        ),
      );
    }
  }

  return AllocationValidationResult(issues: issues);
}
