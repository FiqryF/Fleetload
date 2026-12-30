import 'allocation_models.dart';

const String kViewerContractVersion = '1.0.0';
const String kUnitCargoBoxModelPath = 'assets/models/cargo/cargo_box_unit.glb';

/// Verified GLB metadata mirrored from `design/asset-specs/vehicle_manifest.json`.
class VehicleModelManifestEntry {
  const VehicleModelManifestEntry({
    required this.vehicleType,
    required this.displayName,
    required this.modelPath,
    required this.rootNode,
    required this.cargoCompartmentGroupNode,
    required this.cargoFloorNode,
    required this.cargoOriginNode,
    required this.cargoMaxNode,
    required this.cargoCenterNode,
    required this.cargoEntryNode,
    required this.hideableWallNodes,
    required this.roofNode,
    required this.rearDoorNodes,
    required this.rearDoorPivotNodes,
    required this.cargoBoundsMinM,
    required this.cargoBoundsMaxM,
  });

  final String vehicleType;
  final String displayName;
  final String modelPath;
  final String rootNode;
  final String cargoCompartmentGroupNode;
  final String cargoFloorNode;
  final String cargoOriginNode;
  final String cargoMaxNode;
  final String cargoCenterNode;
  final String cargoEntryNode;
  final List<String> hideableWallNodes;
  final String? roofNode;
  final List<String> rearDoorNodes;
  final List<String> rearDoorPivotNodes;
  final ({double x, double y, double z}) cargoBoundsMinM;
  final ({double x, double y, double z}) cargoBoundsMaxM;

  Map<String, Object?> toJson() => {
    'vehicle_type': vehicleType,
    'display_name': displayName,
    'model_path': modelPath,
    'root_node': rootNode,
    'cargo_compartment_group_node': cargoCompartmentGroupNode,
    'cargo_floor_node': cargoFloorNode,
    'cargo_origin_node': cargoOriginNode,
    'cargo_max_node': cargoMaxNode,
    'cargo_center_node': cargoCenterNode,
    'cargo_entry_node': cargoEntryNode,
    'hideable_wall_nodes': hideableWallNodes,
    'roof_node': roofNode,
    'rear_door_nodes': rearDoorNodes,
    'rear_door_pivot_nodes': rearDoorPivotNodes,
    'nominal_cargo_bounds_min_m': {
      'x': cargoBoundsMinM.x,
      'y': cargoBoundsMinM.y,
      'z': cargoBoundsMinM.z,
    },
    'nominal_cargo_bounds_max_m': {
      'x': cargoBoundsMaxM.x,
      'y': cargoBoundsMaxM.y,
      'z': cargoBoundsMaxM.z,
    },
  };
}

/// Exact verified entries copied from `design/asset-specs/vehicle_manifest.json`
/// (manifest_version 1.0.0, Phase 2.3.1 Checkpoint D).
const Map<String, VehicleModelManifestEntry> kVehicleModelManifest = {
  'pickup': VehicleModelManifestEntry(
    vehicleType: 'pickup',
    displayName: 'Pickup',
    modelPath: 'assets/models/trucks/pickup.glb',
    rootNode: 'Truck_Root',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    cargoOriginNode: 'Cargo_Origin',
    cargoMaxNode: 'Cargo_Max',
    cargoCenterNode: 'Cargo_Center',
    cargoEntryNode: 'Cargo_Entry',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: null,
    rearDoorNodes: ['Door_Rear_Tailgate'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Bottom'],
    cargoBoundsMinM: (x: -0.8, y: 0.72, z: -2.1),
    cargoBoundsMaxM: (x: 0.8, y: 1.82, z: 0.3),
  ),
  'box_truck': VehicleModelManifestEntry(
    vehicleType: 'box_truck',
    displayName: 'Box Truck',
    modelPath: 'assets/models/trucks/box_truck.glb',
    rootNode: 'Truck_Root',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    cargoOriginNode: 'Cargo_Origin',
    cargoMaxNode: 'Cargo_Max',
    cargoCenterNode: 'Cargo_Center',
    cargoEntryNode: 'Cargo_Entry',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    cargoBoundsMinM: (x: -0.95, y: 0.92, z: -3.06),
    cargoBoundsMaxM: (x: 0.95, y: 2.87, z: 1.24),
  ),
  'light_duty': VehicleModelManifestEntry(
    vehicleType: 'light_duty',
    displayName: 'Light Duty Truck',
    modelPath: 'assets/models/trucks/light_duty_truck.glb',
    rootNode: 'Truck_Root',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    cargoOriginNode: 'Cargo_Origin',
    cargoMaxNode: 'Cargo_Max',
    cargoCenterNode: 'Cargo_Center',
    cargoEntryNode: 'Cargo_Entry',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    cargoBoundsMinM: (x: -1.05, y: 0.98, z: -3.45),
    cargoBoundsMaxM: (x: 1.05, y: 3.18, z: 1.45),
  ),
  'medium_duty': VehicleModelManifestEntry(
    vehicleType: 'medium_duty',
    displayName: 'Medium Duty Truck',
    modelPath: 'assets/models/trucks/medium_duty_truck.glb',
    rootNode: 'Truck_Root',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    cargoOriginNode: 'Cargo_Origin',
    cargoMaxNode: 'Cargo_Max',
    cargoCenterNode: 'Cargo_Center',
    cargoEntryNode: 'Cargo_Entry',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    cargoBoundsMinM: (x: -1.15, y: 1.1, z: -4.35),
    cargoBoundsMaxM: (x: 1.15, y: 3.55, z: 2.05),
  ),
  'heavy_duty': VehicleModelManifestEntry(
    vehicleType: 'heavy_duty',
    displayName: 'Heavy Duty Truck',
    modelPath: 'assets/models/trucks/heavy_duty_truck.glb',
    rootNode: 'Truck_Root',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    cargoOriginNode: 'Cargo_Origin',
    cargoMaxNode: 'Cargo_Max',
    cargoCenterNode: 'Cargo_Center',
    cargoEntryNode: 'Cargo_Entry',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    cargoBoundsMinM: (x: -1.2, y: 1.18, z: -5.15),
    cargoBoundsMaxM: (x: 1.2, y: 3.68, z: 2.45),
  ),
  'container': VehicleModelManifestEntry(
    vehicleType: 'container',
    displayName: 'Container Truck',
    modelPath: 'assets/models/trucks/container_truck.glb',
    rootNode: 'Truck_Root',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    cargoOriginNode: 'Cargo_Origin',
    cargoMaxNode: 'Cargo_Max',
    cargoCenterNode: 'Cargo_Center',
    cargoEntryNode: 'Cargo_Entry',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    cargoBoundsMinM: (x: -1.175, y: 1.26, z: -7.55),
    cargoBoundsMaxM: (x: 1.175, y: 3.95, z: 4.45),
  ),
};

/// Transforms a logical integer-cm minimum-corner placement into a GLB local
/// meter center position suitable for scaling/positioning the centered 1×1×1 m
/// `cargo_box_unit.glb` asset inside `Truck_Root`.
///
/// Mapping:
/// - `glb_size_m   = [w_cm / 100, h_cm / 100, l_cm / 100]`
/// - `glb_center_x = Cargo_Origin.x + (x_cm + w_cm / 2) / 100`
/// - `glb_center_y = Cargo_Origin.y + (y_cm + h_cm / 2) / 100`
/// - `glb_center_z = Cargo_Max.z - (z_cm + l_cm / 2) / 100`
///   (because logical `z_cm = 0` is at the front bulkhead `+Z_max`, while
///   `z_cm = L` faces the rear loading opening `Cargo_Entry` at `-Z_min`).
({double x, double y, double z}) packingMinCornerToGlbCenter({
  required PlacedCargoUnit unit,
  required VehicleModelManifestEntry manifest,
}) => (
  x: _round4(
    manifest.cargoBoundsMinM.x +
        (unit.positionXCm + unit.placedWidthCm / 2.0) / 100.0,
  ),
  y: _round4(
    manifest.cargoBoundsMinM.y +
        (unit.positionYCm + unit.placedHeightCm / 2.0) / 100.0,
  ),
  z: _round4(
    manifest.cargoBoundsMaxM.z -
        (unit.positionZCm + unit.placedLengthCm / 2.0) / 100.0,
  ),
);

/// Builds the versioned Phase 2.3.3 JSON payload consumed by the Three.js viewer.
Map<String, Object?> buildAllocationViewerContract({
  required LoadAllocationResult result,
  String? vehicleTypeOverride,
}) {
  final vehicleType =
      vehicleTypeOverride ??
      (result.fleetSnapshot['vehicle_type'] as String? ?? 'box_truck');
  final manifest =
      kVehicleModelManifest[vehicleType] ?? kVehicleModelManifest['box_truck']!;
  final comp = result.compartmentDimensionsCm;

  return {
    'contract_version': kViewerContractVersion,
    'allocation_id': result.allocationId,
    'allocation_code': result.allocationCode,
    'status': result.status.value,
    'algorithm_version': result.algorithmVersion,
    'fleet': {
      'fleet_id': result.fleetId,
      'fleet_code': result.fleetSnapshot['fleet_code'],
      'vehicle_name': result.fleetSnapshot['vehicle_name'],
      'license_plate': result.fleetSnapshot['license_plate'],
      'vehicle_type': vehicleType,
      'max_payload_kg': result.maxPayloadKg,
    },
    'vehicle_model': manifest.toJson(),
    'cargo_unit_model_path': kUnitCargoBoxModelPath,
    'coordinate_transform': {
      'logical_space': 'integer_cm_min_corner_z0_front_bulkhead',
      'glb_space': 'gltf_yup_meters_centered_unit_box',
      'unit_conversion': 'meters = centimeters / 100',
      'formula': {
        'glb_size_m': ['w_cm / 100', 'h_cm / 100', 'l_cm / 100'],
        'glb_center_x': 'Cargo_Origin.x + (x_cm + w_cm / 2) / 100',
        'glb_center_y': 'Cargo_Origin.y + (y_cm + h_cm / 2) / 100',
        'glb_center_z': 'Cargo_Max.z - (z_cm + l_cm / 2) / 100',
      },
      'note':
          'If Supabase compartment dimensions differ from the nominal GLB dimensions, '
          'resize Cargo_Compartment_Group per vehicle_manifest.json before placing boxes.',
    },
    'compartment_dimensions_cm': comp.toJson(),
    'compartment_dimensions_m': {
      'width': _round4(comp.widthCm / 100.0),
      'height': _round4(comp.heightCm / 100.0),
      'length': _round4(comp.lengthCm / 100.0),
    },
    'utilization': {
      'total_selected_quantity': result.totalSelectedQuantity,
      'total_allocated_quantity': result.totalAllocatedQuantity,
      'total_unallocated_quantity': result.totalUnallocatedQuantity,
      'total_allocated_weight_kg': result.totalAllocatedWeightKg,
      'total_allocated_volume_m3': result.totalAllocatedVolumeM3,
      'volume_utilization_percent': result.volumeUtilizationPercent,
      'weight_utilization_percent': result.weightUtilizationPercent,
    },
    'placements': [
      for (final unit in result.allocatedUnits)
        () {
          final center = packingMinCornerToGlbCenter(
            unit: unit,
            manifest: manifest,
          );
          return {
            'placement_id': unit.placementId,
            'cargo_id': unit.cargoId,
            'cargo_code': unit.cargoCode,
            'cargo_name': unit.cargoName,
            'cargo_unit_index': unit.cargoUnitIndex,
            'category': unit.category,
            'loading_order': unit.loadingOrder,
            'orientation': unit.orientation.code,
            'weight_kg': unit.weightKg,
            if (unit.loadingStatus != null) 'loading_status': unit.loadingStatus,
            'is_fragile': unit.isFragile,
            'is_stackable': unit.isStackable,
            'position_cm': {
              'x': unit.positionXCm,
              'y': unit.positionYCm,
              'z': unit.positionZCm,
            },
            'dimensions_cm': {
              'width': unit.placedWidthCm,
              'height': unit.placedHeightCm,
              'length': unit.placedLengthCm,
            },
            'glb_center_m': {
              'x': center.x,
              'y': center.y,
              'z': center.z,
            },
            'glb_size_m': {
              'x': _round4(unit.placedWidthCm / 100.0),
              'y': _round4(unit.placedHeightCm / 100.0),
              'z': _round4(unit.placedLengthCm / 100.0),
            },
          };
        }(),
    ],
  };
}

double _round4(double value) => (value * 10000).roundToDouble() / 10000;
