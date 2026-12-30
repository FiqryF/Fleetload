import 'dart:isolate';

import 'allocation_models.dart';
import 'extreme_point_packer.dart';

Future<LoadAllocationResult> executePacking({
  required AllocationVehicle vehicle,
  required List<CargoCandidate> cargos,
}) => Isolate.run(
  () => const ExtremePointPacker().pack(vehicle: vehicle, cargos: cargos),
);
