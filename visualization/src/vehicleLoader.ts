import { Group, Object3D, Vector3, type BufferGeometry, type Material, type Mesh } from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { gsap } from 'gsap';
import {
  VEHICLE_MANIFEST,
  UNIT_CARGO_MODEL_PATH,
  nominalBoundsFor,
  type ActiveBounds,
  type VehicleManifestEntry,
  type VehicleType,
} from './manifest.ts';
import type { CameraPreset, VisibilityMode } from './protocol.ts';

interface SavedTransform {
  pos: Vector3;
  scale: Vector3;
  rotX: number;
  rotY: number;
  rotZ: number;
}

export interface DoorHinge {
  door: Object3D;
  pivotGroup: Group;
  openAngleRad: number;
  axis: 'X' | 'Y';
  basePos: Vector3;
  baseScale: Vector3;
  basePivotPos: Vector3;
}

export interface LoadedVehicle {
  vehicleType: VehicleType;
  entry: VehicleManifestEntry;
  root: Group;
  compartmentGroup: Object3D | null;
  floor: Object3D | null;
  wallLeft: Object3D | null;
  wallRight: Object3D | null;
  wallFront: Object3D | null;
  roof: Object3D | null;
  doorHinges: DoorHinge[];
  cargoOrigin: Object3D | null;
  cargoMax: Object3D | null;
  cargoCenter: Object3D | null;
  cargoEntry: Object3D | null;
  missingNodes: string[];
  saved: Map<Object3D, SavedTransform>;
  activeBounds: ActiveBounds;
  doorsOpen: boolean;
}

export interface CompartmentWarning {
  code: string;
  message: string;
}

export class VehicleLoader {
  private readonly gltfLoader = new GLTFLoader();
  private readonly cache = new Map<VehicleType, LoadedVehicle>();
  private readonly bufferCache = new Map<string, ArrayBuffer>();
  private cachedUnitBoxGeo: BufferGeometry | null = null;
  private doorTweens: gsap.core.Tween[] = [];

  hasBufferedModel(modelKey: string): boolean {
    return this.bufferCache.has(modelKey);
  }

  storeBuffer(modelKey: string, buffer: ArrayBuffer): void {
    this.bufferCache.set(modelKey, buffer);
  }

  async parseUnitCargoIfBuffered(): Promise<BufferGeometry | null> {
    if (this.cachedUnitBoxGeo) return this.cachedUnitBoxGeo;
    const buf = this.bufferCache.get(UNIT_CARGO_MODEL_PATH);
    if (!buf) return null;
    try {
      const gltf = await this.gltfLoader.parseAsync(buf.slice(0), '');
      let found: BufferGeometry | null = null;
      gltf.scene.traverse((obj) => {
        if (!found && (obj as Mesh).isMesh && (obj as Mesh).geometry) {
          found = (obj as Mesh).geometry.clone();
          found.computeBoundingBox();
          const box = found.boundingBox;
          if (box) {
            const size = new Vector3();
            const center = new Vector3();
            box.getSize(size);
            box.getCenter(center);
            if (size.x > 0 && size.y > 0 && size.z > 0) {
              found.translate(-center.x, -center.y, -center.z);
              found.scale(1 / size.x, 1 / size.y, 1 / size.z);
            }
          }
        }
      });
      this.cachedUnitBoxGeo = found;
      return found;
    } catch {
      return null;
    }
  }

  async loadVehicle(
    vehicleType: VehicleType,
    allowUrlFetch: boolean,
    urlBase = '',
  ): Promise<LoadedVehicle> {
    const cached = this.cache.get(vehicleType);
    if (cached) return cached;

    const entry = VEHICLE_MANIFEST[vehicleType];
    let sceneRoot: Group;
    const buffered = this.bufferCache.get(entry.modelPath);
    if (buffered) {
      const gltf = await this.gltfLoader.parseAsync(buffered.slice(0), '');
      sceneRoot = gltf.scene;
    } else if (allowUrlFetch) {
      const url = urlBase ? `${urlBase.replace(/\/$/, '')}/${entry.modelPath}` : entry.modelPath;
      const gltf = await this.gltfLoader.loadAsync(url);
      sceneRoot = gltf.scene;
    } else {
      throw new Error(`Model binary for ${entry.modelPath} has not been provided.`);
    }

    const vehicle = this.prepareVehicle(vehicleType, entry, sceneRoot);
    this.cache.set(vehicleType, vehicle);
    return vehicle;
  }

  private prepareVehicle(
    vehicleType: VehicleType,
    entry: VehicleManifestEntry,
    sceneRoot: Group,
  ): LoadedVehicle {
    const missingNodes: string[] = [];
    const findNode = (name: string | null, required = true): Object3D | null => {
      if (!name) return null;
      const found = sceneRoot.getObjectByName(name) ?? null;
      if (!found && required) missingNodes.push(name);
      return found;
    };

    const rootNode = findNode(entry.rootNode, false);
    const root = (rootNode instanceof Group ? rootNode : sceneRoot) as Group;
    root.name = `Vehicle_${vehicleType}`;

    findNode(entry.cabinGroupNode, false);
    findNode(entry.chassisGroupNode, false);
    findNode(entry.wheelGroupNode, false);
    const compartmentGroup = findNode(entry.cargoCompartmentGroupNode, true);
    const floor = findNode(entry.cargoFloorNode, true);
    const wallLeft = findNode('Cargo_Wall_Left', true);
    const wallRight = findNode('Cargo_Wall_Right', true);
    const wallFront = findNode('Cargo_Wall_Front', true);
    const roof = entry.roofNode ? findNode(entry.roofNode, true) : null;

    const cargoOrigin = findNode('Cargo_Origin', true);
    const cargoMax = findNode('Cargo_Max', true);
    const cargoCenter = findNode('Cargo_Center', false);
    const cargoEntry = findNode('Cargo_Entry', true);

    // Enable subtle shadows across vehicle meshes.
    sceneRoot.traverse((obj) => {
      if ((obj as Mesh).isMesh) {
        const mesh = obj as Mesh;
        mesh.castShadow = true;
        mesh.receiveShadow = true;
      }
    });

    const saved = new Map<Object3D, SavedTransform>();
    const save = (node: Object3D | null) => {
      if (!node) return;
      saved.set(node, {
        pos: node.position.clone(),
        scale: node.scale.clone(),
        rotX: node.rotation.x,
        rotY: node.rotation.y,
        rotZ: node.rotation.z,
      });
    };
    [floor, wallLeft, wallRight, wallFront, roof, cargoOrigin, cargoMax, cargoCenter, cargoEntry].forEach(save);

    // Build exact hinge wrappers using exported Rear_Door_Pivot_* nodes.
    sceneRoot.updateMatrixWorld(true);
    const doorHinges: DoorHinge[] = [];
    for (let i = 0; i < entry.rearDoorNodes.length; i++) {
      const door = findNode(entry.rearDoorNodes[i], true);
      const pivotNode = findNode(entry.rearDoorPivotNodes[i] ?? null, false);
      if (!door) continue;
      save(door);

      const pivotWorld = new Vector3();
      if (pivotNode) {
        pivotNode.getWorldPosition(pivotWorld);
      } else {
        door.getWorldPosition(pivotWorld);
      }

      const parent = door.parent ?? root;
      const pivotLocal = parent.worldToLocal(pivotWorld.clone());
      const pivotGroup = new Group();
      pivotGroup.name = `Hinge_${entry.rearDoorNodes[i]}`;
      pivotGroup.position.copy(pivotLocal);
      parent.add(pivotGroup);
      pivotGroup.updateMatrixWorld(true);
      pivotGroup.attach(door);

      doorHinges.push({
        door,
        pivotGroup,
        openAngleRad: entry.rearDoorOpenAnglesRad[i] ?? 0,
        axis: entry.rearDoorOpenAxis,
        basePos: door.position.clone(),
        baseScale: door.scale.clone(),
        basePivotPos: pivotGroup.position.clone(),
      });
    }

    return {
      vehicleType,
      entry,
      root: sceneRoot,
      compartmentGroup,
      floor,
      wallLeft,
      wallRight,
      wallFront,
      roof,
      doorHinges,
      cargoOrigin,
      cargoMax,
      cargoCenter,
      cargoEntry,
      missingNodes,
      saved,
      activeBounds: nominalBoundsFor(entry),
      doorsOpen: false,
    };
  }

  /**
   * Adapts only Cargo_Compartment_Group sub-nodes to match actual database
   * compartment dimensions (cm) without scaling the cab, chassis front, or wheels.
   */
  adaptCompartment(
    vehicle: LoadedVehicle,
    targetDimsCm: { width_cm: number; height_cm: number; length_cm: number },
  ): { bounds: ActiveBounds; warning: CompartmentWarning | null } {
    const nom = vehicle.entry.nominalCargoDimsM;
    const targetW = Math.floor(targetDimsCm.width_cm) / 100;
    const targetH = Math.floor(targetDimsCm.height_cm) / 100;
    const targetL = Math.floor(targetDimsCm.length_cm) / 100;

    const sx = targetW / nom.width;
    const sy = targetH / nom.height;
    const sz = targetL / nom.length;

    let warning: CompartmentWarning | null = null;
    if (sx < 0.35 || sx > 2.5 || sy < 0.35 || sy > 2.5 || sz < 0.35 || sz > 2.5) {
      warning = {
        code: 'COMPARTMENT_RANGE_WARNING',
        message:
          `Dimensi ruang (${targetDimsCm.length_cm}×${targetDimsCm.width_cm}×${targetDimsCm.height_cm} cm) ` +
          `terlalu jauh dari ukuran nominal model ${vehicle.entry.displayName}.`,
      };
    }

    const frontZ = vehicle.entry.cargoBoundsMaxM.z;
    const floorY = vehicle.entry.cargoBoundsMinM.y;

    const restore = (node: Object3D | null) => {
      if (!node) return null;
      const s = vehicle.saved.get(node);
      if (!s) return null;
      node.position.copy(s.pos);
      node.scale.copy(s.scale);
      return s;
    };

    const isNominal =
      Math.abs(sx - 1) < 0.002 && Math.abs(sy - 1) < 0.002 && Math.abs(sz - 1) < 0.002;

    if (isNominal) {
      restore(vehicle.floor);
      restore(vehicle.wallLeft);
      restore(vehicle.wallRight);
      restore(vehicle.wallFront);
      restore(vehicle.roof);
      for (const h of vehicle.doorHinges) {
        h.pivotGroup.position.copy(h.basePivotPos);
        h.door.position.copy(h.basePos);
        h.door.scale.copy(h.baseScale);
      }
      vehicle.activeBounds = nominalBoundsFor(vehicle.entry);
      this.syncAttachmentNodes(vehicle);
      return { bounds: vehicle.activeBounds, warning };
    }

    // Scale floor in X/Z anchored at (0, floorY, frontZ); keep thickness constant.
    const floorSaved = restore(vehicle.floor);
    if (vehicle.floor && floorSaved) {
      vehicle.floor.scale.set(
        floorSaved.scale.x * sx,
        floorSaved.scale.y,
        floorSaved.scale.z * sz,
      );
      vehicle.floor.position.set(
        floorSaved.pos.x,
        floorSaved.pos.y,
        frontZ * (1 - sz),
      );
    }

    // Scale front bulkhead in X/Y anchored at (0, floorY, frontZ); keep thickness constant.
    const frontSaved = restore(vehicle.wallFront);
    if (vehicle.wallFront && frontSaved) {
      vehicle.wallFront.scale.set(
        frontSaved.scale.x * sx,
        frontSaved.scale.y * sy,
        frontSaved.scale.z,
      );
      vehicle.wallFront.position.set(
        frontSaved.pos.x,
        floorY * (1 - sy),
        frontSaved.pos.z,
      );
    }

    // Scale left/right walls in Z/Y anchored at (floorY, frontZ); translate X outward without stretching thickness.
    const halfDeltaW = (targetW - nom.width) / 2;
    for (const [wall, sign] of [
      [vehicle.wallLeft, 1],
      [vehicle.wallRight, -1],
    ] as const) {
      const ws = restore(wall);
      if (!wall || !ws) continue;
      wall.scale.set(ws.scale.x, ws.scale.y * sy, ws.scale.z * sz);
      wall.position.set(
        sign * halfDeltaW,
        floorY * (1 - sy),
        frontZ * (1 - sz),
      );
    }

    // Scale roof in X/Z anchored at frontZ; translate Y upward without stretching thickness.
    const deltaH = targetH - nom.height;
    const roofSaved = restore(vehicle.roof);
    if (vehicle.roof && roofSaved) {
      vehicle.roof.scale.set(
        roofSaved.scale.x * sx,
        roofSaved.scale.y,
        roofSaved.scale.z * sz,
      );
      vehicle.roof.position.set(
        roofSaved.pos.x,
        deltaH,
        frontZ * (1 - sz),
      );
    }

    // Translate and scale rear door hinges & leaves cleanly.
    const deltaL = targetL - nom.length;
    for (const h of vehicle.doorHinges) {
      const signX = h.axis === 'X' ? 0 : h.basePivotPos.x >= 0 ? 1 : -1;
      h.pivotGroup.position.set(
        h.basePivotPos.x + signX * halfDeltaW,
        h.axis === 'X' ? floorY : h.basePivotPos.y + deltaH / 2,
        h.basePivotPos.z - deltaL,
      );
      if (h.axis === 'X') {
        h.door.scale.set(h.baseScale.x * sx, h.baseScale.y, h.baseScale.z);
        h.door.position.set(h.basePos.x * sx, h.basePos.y, h.basePos.z);
      } else {
        h.door.scale.set(h.baseScale.x * sx, h.baseScale.y * sy, h.baseScale.z);
        h.door.position.set(h.basePos.x * sx, h.basePos.y * sy, h.basePos.z);
      }
    }

    const minX = -targetW / 2;
    const maxX = targetW / 2;
    const minY = floorY;
    const maxY = floorY + targetH;
    const minZ = frontZ - targetL;
    const maxZ = frontZ;

    vehicle.activeBounds = {
      min: { x: round4(minX), y: round4(minY), z: round4(minZ) },
      max: { x: round4(maxX), y: round4(maxY), z: round4(maxZ) },
      entry: { x: 0, y: round4(minY), z: round4(minZ) },
      widthM: targetW,
      heightM: targetH,
      lengthM: targetL,
    };
    this.syncAttachmentNodes(vehicle);
    return { bounds: vehicle.activeBounds, warning };
  }

  private syncAttachmentNodes(vehicle: LoadedVehicle): void {
    const b = vehicle.activeBounds;
    if (vehicle.cargoOrigin) vehicle.cargoOrigin.position.set(b.min.x, b.min.y, b.min.z);
    if (vehicle.cargoMax) vehicle.cargoMax.position.set(b.max.x, b.max.y, b.max.z);
    if (vehicle.cargoCenter) {
      vehicle.cargoCenter.position.set(
        (b.min.x + b.max.x) / 2,
        (b.min.y + b.max.y) / 2,
        (b.min.z + b.max.z) / 2,
      );
    }
    if (vehicle.cargoEntry) vehicle.cargoEntry.position.set(b.entry.x, b.entry.y, b.entry.z);
  }

  applyVisibility(
    vehicle: LoadedVehicle,
    mode: VisibilityMode,
    preset: CameraPreset,
    forceDoorsOpen: boolean | null,
    onUpdate: () => void,
    instant = false,
  ): void {
    const showAll = mode === 'exterior';
    const hideLeft = !showAll && (preset === 'left' || preset === 'perspective' || preset === 'reset');
    const hideRight = !showAll && preset === 'right';
    const hideRoof = !showAll && (preset === 'top' || preset === 'left' || preset === 'right' || preset === 'perspective' || preset === 'reset');

    if (vehicle.wallLeft) vehicle.wallLeft.visible = !hideLeft;
    if (vehicle.wallRight) vehicle.wallRight.visible = !hideRight;
    if (vehicle.wallFront) vehicle.wallFront.visible = true;
    if (vehicle.roof) vehicle.roof.visible = !hideRoof;

    const shouldOpenDoors =
      forceDoorsOpen !== null
        ? forceDoorsOpen
        : !showAll && (preset === 'rear' || preset === 'perspective' || preset === 'reset');
    this.setDoorsOpen(vehicle, shouldOpenDoors, onUpdate, instant);
  }

  setDoorsOpen(
    vehicle: LoadedVehicle,
    open: boolean,
    onUpdate: () => void,
    instant = false,
  ): void {
    for (const tw of this.doorTweens) tw.kill();
    this.doorTweens = [];
    vehicle.doorsOpen = open;
    const duration = instant || matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : 0.42;

    for (const hinge of vehicle.doorHinges) {
      const targetAngle = open ? hinge.openAngleRad : 0;
      const prop = hinge.axis === 'X' ? 'x' : 'y';
      if (duration === 0) {
        hinge.pivotGroup.rotation[prop] = targetAngle;
      } else {
        const tween = gsap.to(hinge.pivotGroup.rotation, {
          [prop]: targetAngle,
          duration,
          ease: 'power2.out',
          onUpdate,
          onComplete: onUpdate,
        });
        this.doorTweens.push(tween);
      }
    }
    onUpdate();
  }

  dispose(): void {
    for (const tw of this.doorTweens) tw.kill();
    this.doorTweens = [];
    for (const vehicle of this.cache.values()) {
      vehicle.root.traverse((obj) => {
        const mesh = obj as Mesh;
        if (mesh.isMesh) {
          mesh.geometry?.dispose();
          const mat = mesh.material as Material | Material[] | undefined;
          if (Array.isArray(mat)) mat.forEach((m) => m.dispose());
          else mat?.dispose();
        }
      });
    }
    this.cache.clear();
    this.bufferCache.clear();
    this.cachedUnitBoxGeo?.dispose();
    this.cachedUnitBoxGeo = null;
  }
}

function round4(value: number): number {
  return Math.round(value * 10000) / 10000;
}
