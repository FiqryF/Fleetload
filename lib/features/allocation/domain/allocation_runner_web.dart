import 'allocation_models.dart';
import 'extreme_point_packer.dart';

Future<LoadAllocationResult> executePacking({
  required AllocationVehicle vehicle,
  required List<CargoCandidate> cargos,
}) => const ExtremePointPacker().packAsync(vehicle: vehicle, cargos: cargos);
