import 'dart:io';

import 'package:fleetload/features/allocation/domain/allocation_models.dart';
import 'package:fleetload/features/allocation/domain/extreme_point_packer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const packer = ExtremePointPacker();
  final vehicle = AllocationVehicle(
    fleetId: 'bench-fleet',
    fleetCode: 'BENCH-01',
    vehicleName: 'Medium Duty Benchmark',
    vehicleType: 'medium_duty',
    licensePlate: 'D 9000 BM',
    rawLengthCm: 640,
    rawWidthCm: 230,
    rawHeightCm: 245,
    maxPayloadKg: 8000,
  );

  List<CargoCandidate> buildFixture(int targetUnits) {
    final cargos = <CargoCandidate>[];
    final specs = [
      (80.0, 60.0, 50.0, 28.0, false, true, true),
      (60.0, 50.0, 40.0, 18.0, false, true, true),
      (100.0, 80.0, 60.0, 45.0, false, true, false),
      (50.0, 40.0, 35.0, 10.0, true, false, true),
      (70.0, 50.0, 45.0, 22.0, false, false, true),
    ];
    var remaining = targetUnits;
    var i = 0;
    while (remaining > 0) {
      final spec = specs[i % specs.length];
      final take = remaining >= 5 ? 5 : remaining;
      cargos.add(
        CargoCandidate(
          cargoId: 'bench-${i + 1}',
          cargoCode: 'BM-${(i + 1).toString().padLeft(2, '0')}',
          cargoName: 'Paket Benchmark ${i + 1}',
          category: 'general',
          destination: 'Bandung',
          rawLengthCm: spec.$1,
          rawWidthCm: spec.$2,
          rawHeightCm: spec.$3,
          weightKg: spec.$4,
          selectedQuantity: take,
          isFragile: spec.$5,
          isStackable: spec.$6,
          allowRotation: spec.$7,
        ),
      );
      remaining -= take;
      i++;
    }
    return cargos;
  }

  for (final count in [10, 50, 100]) {
    test('benchmark $count cargo units', () {
      final fixture = buildFixture(count);
      // Warmup
      packer.pack(vehicle: vehicle, cargos: fixture);

      final timings = <int>[];
      LoadAllocationResult? last;
      for (var i = 0; i < 3; i++) {
        final sw = Stopwatch()..start();
        last = packer.pack(vehicle: vehicle, cargos: fixture);
        sw.stop();
        timings.add(sw.elapsedMilliseconds);
      }
      final avgMs = timings.reduce((a, b) => a + b) / timings.length;
      stdout.writeln(
        'BENCHMARK units=$count runs_ms=$timings avg_ms=${avgMs.toStringAsFixed(1)} '
        'allocated=${last!.totalAllocatedQuantity} unallocated=${last.totalUnallocatedQuantity} '
        'vol_pct=${last.volumeUtilizationPercent}% wt_pct=${last.weightUtilizationPercent}% '
        'valid=${last.validationResult.isValid}',
      );
      expect(last.validationResult.isValid, isTrue);
      expect(last.totalAllocatedQuantity + last.totalUnallocatedQuantity, count);
    });
  }
}
