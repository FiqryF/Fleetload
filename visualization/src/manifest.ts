export type VehicleType =
  | 'pickup'
  | 'box_truck'
  | 'light_duty'
  | 'medium_duty'
  | 'heavy_duty'
  | 'container';

export interface Vec3 {
  x: number;
  y: number;
  z: number;
}

export interface ActiveBounds {
  min: Vec3;
  max: Vec3;
  entry: Vec3;
  widthM: number;
  heightM: number;
  lengthM: number;
}

export interface VehicleManifestEntry {
  vehicleType: VehicleType;
  displayName: string;
  modelPath: string;
  rootNode: string;
  cabinGroupNode: string;
  chassisGroupNode: string;
  wheelGroupNode: string;
  cargoCompartmentGroupNode: string;
  cargoFloorNode: string;
  hideableWallNodes: readonly string[];
  roofNode: string | null;
  rearDoorNodes: readonly string[];
  rearDoorPivotNodes: readonly string[];
  nominalCargoDimsM: { length: number; width: number; height: number };
  cargoBoundsMinM: Vec3;
  cargoBoundsMaxM: Vec3;
  rearDoorOpenAxis: 'X' | 'Y';
  rearDoorOpenAnglesRad: readonly number[];
}

export const UNIT_CARGO_MODEL_PATH = 'assets/models/cargo/cargo_box_unit.glb';

export const VEHICLE_MANIFEST: Record<VehicleType, VehicleManifestEntry> = {
  pickup: {
    vehicleType: 'pickup',
    displayName: 'Pickup',
    modelPath: 'assets/models/trucks/pickup.glb',
    rootNode: 'Truck_Root',
    cabinGroupNode: 'Cab_Group',
    chassisGroupNode: 'Chassis_Group',
    wheelGroupNode: 'Wheels_Group',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: null,
    rearDoorNodes: ['Door_Rear_Tailgate'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Bottom'],
    nominalCargoDimsM: { length: 2.4, width: 1.6, height: 1.1 },
    cargoBoundsMinM: { x: -0.8, y: 0.72, z: -2.1 },
    cargoBoundsMaxM: { x: 0.8, y: 1.82, z: 0.3 },
    rearDoorOpenAxis: 'X',
    rearDoorOpenAnglesRad: [-1.6581],
  },
  box_truck: {
    vehicleType: 'box_truck',
    displayName: 'Box Truck',
    modelPath: 'assets/models/trucks/box_truck.glb',
    rootNode: 'Truck_Root',
    cabinGroupNode: 'Cab_Group',
    chassisGroupNode: 'Chassis_Group',
    wheelGroupNode: 'Wheels_Group',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    nominalCargoDimsM: { length: 4.3, width: 1.9, height: 1.95 },
    cargoBoundsMinM: { x: -0.95, y: 0.92, z: -3.06 },
    cargoBoundsMaxM: { x: 0.95, y: 2.87, z: 1.24 },
    rearDoorOpenAxis: 'Y',
    rearDoorOpenAnglesRad: [-2.0595, 2.0595],
  },
  light_duty: {
    vehicleType: 'light_duty',
    displayName: 'Light Duty Truck',
    modelPath: 'assets/models/trucks/light_duty_truck.glb',
    rootNode: 'Truck_Root',
    cabinGroupNode: 'Cab_Group',
    chassisGroupNode: 'Chassis_Group',
    wheelGroupNode: 'Wheels_Group',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    nominalCargoDimsM: { length: 4.9, width: 2.1, height: 2.2 },
    cargoBoundsMinM: { x: -1.05, y: 0.98, z: -3.45 },
    cargoBoundsMaxM: { x: 1.05, y: 3.18, z: 1.45 },
    rearDoorOpenAxis: 'Y',
    rearDoorOpenAnglesRad: [-2.0595, 2.0595],
  },
  medium_duty: {
    vehicleType: 'medium_duty',
    displayName: 'Medium Duty Truck',
    modelPath: 'assets/models/trucks/medium_duty_truck.glb',
    rootNode: 'Truck_Root',
    cabinGroupNode: 'Cab_Group',
    chassisGroupNode: 'Chassis_Group',
    wheelGroupNode: 'Wheels_Group',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    nominalCargoDimsM: { length: 6.4, width: 2.3, height: 2.45 },
    cargoBoundsMinM: { x: -1.15, y: 1.1, z: -4.35 },
    cargoBoundsMaxM: { x: 1.15, y: 3.55, z: 2.05 },
    rearDoorOpenAxis: 'Y',
    rearDoorOpenAnglesRad: [-2.0595, 2.0595],
  },
  heavy_duty: {
    vehicleType: 'heavy_duty',
    displayName: 'Heavy Duty Truck',
    modelPath: 'assets/models/trucks/heavy_duty_truck.glb',
    rootNode: 'Truck_Root',
    cabinGroupNode: 'Cab_Group',
    chassisGroupNode: 'Chassis_Group',
    wheelGroupNode: 'Wheels_Group',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    nominalCargoDimsM: { length: 7.6, width: 2.4, height: 2.5 },
    cargoBoundsMinM: { x: -1.2, y: 1.18, z: -5.15 },
    cargoBoundsMaxM: { x: 1.2, y: 3.68, z: 2.45 },
    rearDoorOpenAxis: 'Y',
    rearDoorOpenAnglesRad: [-2.0595, 2.0595],
  },
  container: {
    vehicleType: 'container',
    displayName: 'Container Truck',
    modelPath: 'assets/models/trucks/container_truck.glb',
    rootNode: 'Truck_Root',
    cabinGroupNode: 'Cab_Group',
    chassisGroupNode: 'Chassis_Group',
    wheelGroupNode: 'Wheels_Group',
    cargoCompartmentGroupNode: 'Cargo_Compartment_Group',
    cargoFloorNode: 'Cargo_Floor',
    hideableWallNodes: ['Cargo_Wall_Left', 'Cargo_Wall_Right', 'Cargo_Wall_Front'],
    roofNode: 'Cargo_Roof',
    rearDoorNodes: ['Door_Rear_Left', 'Door_Rear_Right'],
    rearDoorPivotNodes: ['Rear_Door_Pivot_Left', 'Rear_Door_Pivot_Right'],
    nominalCargoDimsM: { length: 12.0, width: 2.35, height: 2.69 },
    cargoBoundsMinM: { x: -1.175, y: 1.26, z: -7.55 },
    cargoBoundsMaxM: { x: 1.175, y: 3.95, z: 4.45 },
    rearDoorOpenAxis: 'Y',
    rearDoorOpenAnglesRad: [-2.0595, 2.0595],
  },
};

export function isVehicleType(value: unknown): value is VehicleType {
  return typeof value === 'string' && Object.hasOwn(VEHICLE_MANIFEST, value);
}

export interface PlacementInput {
  placement_id: string;
  cargo_id: string;
  cargo_code: string;
  cargo_name: string;
  cargo_unit_index: number;
  category: string;
  loading_order: number;
  orientation: string;
  weight_kg: number;
  loading_status?: 'pending' | 'loaded' | 'unloaded';
  is_fragile: boolean;
  is_stackable: boolean;
  position_cm: { x: number; y: number; z: number };
  dimensions_cm: { width: number; height: number; length: number };
}

export interface ComputedPlacementTransform {
  center: Vec3;
  size: Vec3;
}

/**
 * Converts integer-cm minimum-corner packing coordinates (`Z = 0` front bulkhead,
 * `Z = L` rear entry) into GLB local meter geometric-center coordinates inside
 * `Truck_Root` (`+Z` front, `-Z` rear, `+Y` up).
 *
 * Placed dimensions are already oriented; do NOT apply orientation rotation again.
 */
export function computeGlbPlacement(
  placement: Pick<PlacementInput, 'position_cm' | 'dimensions_cm'>,
  bounds: ActiveBounds,
): ComputedPlacementTransform {
  const { x, y, z } = placement.position_cm;
  const { width, height, length } = placement.dimensions_cm;
  const sizeX = width / 100;
  const sizeY = height / 100;
  const sizeZ = length / 100;
  return {
    size: { x: round4(sizeX), y: round4(sizeY), z: round4(sizeZ) },
    center: {
      x: round4(bounds.min.x + (x + width / 2) / 100),
      y: round4(bounds.min.y + (y + height / 2) / 100),
      z: round4(bounds.max.z - (z + length / 2) / 100),
    },
  };
}

export function nominalBoundsFor(entry: VehicleManifestEntry): ActiveBounds {
  return {
    min: { ...entry.cargoBoundsMinM },
    max: { ...entry.cargoBoundsMaxM },
    entry: { x: 0, y: entry.cargoBoundsMinM.y, z: entry.cargoBoundsMinM.z },
    widthM: entry.nominalCargoDimsM.width,
    heightM: entry.nominalCargoDimsM.height,
    lengthM: entry.nominalCargoDimsM.length,
  };
}

function round4(value: number): number {
  return Math.round(value * 10000) / 10000;
}
