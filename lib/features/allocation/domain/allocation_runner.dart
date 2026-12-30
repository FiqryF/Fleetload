import 'allocation_models.dart';
import 'allocation_runner_io.dart'
    if (dart.library.js_interop) 'allocation_runner_web.dart';

/// Executes the deterministic 3D packing engine outside the UI-critical frame
/// path where supported (`Isolate.run` on native Android/VM, cooperative async
/// yielding on Web).
Future<LoadAllocationResult> runAllocationAsync({
  required AllocationVehicle vehicle,
  required List<CargoCandidate> cargos,
}) => executePacking(vehicle: vehicle, cargos: cargos);
