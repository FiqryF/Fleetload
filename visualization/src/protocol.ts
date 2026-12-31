import { isVehicleType, type PlacementInput, type VehicleType } from './manifest.ts';

// Preserved v1 presets for backwards compatibility.
export const cameraPresets = {
  atas: [0, 12, 0.01],
  kanan: [0, 3.6, 12],
  kiri: [0, 3.6, -12],
  belakang: [12, 3.6, 0],
} as const;

export type V1Preset = keyof typeof cameraPresets;
export type CameraPreset = 'perspective' | 'top' | 'left' | 'right' | 'rear' | 'reset';
export type VisibilityMode = 'exterior' | 'cutaway';
export type PlaybackAction =
  | 'playLoading'
  | 'playUnloading'
  | 'pause'
  | 'resume'
  | 'restart'
  | 'prevStep'
  | 'nextStep'
  | 'seekStep'
  | 'setSpeed';
export type PlaybackSpeed = 0.5 | 1 | 2;

export interface AllocationPayload {
  contract_version?: string;
  allocation_id?: string | null;
  allocation_code?: string | null;
  status?: string;
  fleet: {
    fleet_id?: string;
    vehicle_name?: string;
    vehicle_type: VehicleType;
    max_payload_kg?: number;
  };
  compartment_dimensions_cm: {
    width_cm: number;
    height_cm: number;
    length_cm: number;
  };
  placements: PlacementInput[];
}

export type ViewerCommand =
  | { version: 1; type: 'camera'; preset: V1Preset }
  | { version: 1; type: 'animate' }
  | { version: 2; type: 'loadAllocation'; payload: AllocationPayload }
  | {
      version: 2;
      type: 'selectVehicle';
      vehicleType: VehicleType;
      compartmentDimensionsCm?: { width_cm: number; height_cm: number; length_cm: number };
    }
  | { version: 2; type: 'loadModelBinary'; modelKey: string; base64?: string; buffer?: ArrayBuffer }
  | {
      version: 2;
      type: 'loadModelChunk';
      modelKey: string;
      index: number;
      total: number;
      chunk: string;
    }
  | { version: 2; type: 'commitModelChunks'; modelKey: string; total: number }
  | { version: 2; type: 'setCamera'; preset: CameraPreset }
  | { version: 2; type: 'setVisibilityMode'; mode: VisibilityMode }
  | {
      version: 2;
      type: 'playback';
      action: PlaybackAction;
      step?: number;
      speed?: PlaybackSpeed;
    }
  | { version: 2; type: 'selectCargo'; placementId: string | null }
  | { version: 2; type: 'ping' }
  | { version: 2; type: 'dispose' };

const CAMERA_PRESET_SET = new Set<string>(['perspective', 'top', 'left', 'right', 'rear', 'reset']);
const VISIBILITY_SET = new Set<string>(['exterior', 'cutaway']);
const PLAYBACK_ACTION_SET = new Set<string>([
  'playLoading',
  'playUnloading',
  'pause',
  'resume',
  'restart',
  'prevStep',
  'nextStep',
  'seekStep',
  'setSpeed',
]);
const SPEEDS = new Set<number>([0.5, 1, 2]);
const FORBIDDEN_KEYS = new Set<string>(['__proto__', 'constructor', 'prototype']);

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isFinitePositive(value: unknown): value is number {
  return typeof value === 'number' && Number.isFinite(value) && value > 0;
}

function isFiniteNonNegative(value: unknown): value is number {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0;
}

function isValidDims(value: unknown): value is { width_cm: number; height_cm: number; length_cm: number } {
  if (!isRecord(value)) return false;
  return (
    isFinitePositive(value.width_cm) &&
    isFinitePositive(value.height_cm) &&
    isFinitePositive(value.length_cm)
  );
}

function isValidPlacement(value: unknown): value is PlacementInput {
  if (!isRecord(value)) return false;
  const pos = value.position_cm;
  const dims = value.dimensions_cm;
  if (!isRecord(pos) || !isRecord(dims)) return false;
  return (
    typeof value.placement_id === 'string' &&
    value.placement_id.length > 0 &&
    typeof value.cargo_id === 'string' &&
    typeof value.cargo_code === 'string' &&
    typeof value.cargo_name === 'string' &&
    isFinitePositive(value.cargo_unit_index) &&
    typeof value.category === 'string' &&
    isFinitePositive(value.loading_order) &&
    typeof value.orientation === 'string' &&
    isFiniteNonNegative(value.weight_kg) &&
    (value.loading_status === undefined || ['pending','loaded','unloaded'].some(s => s === value.loading_status)) &&
    typeof value.is_fragile === 'boolean' &&
    typeof value.is_stackable === 'boolean' &&
    isFiniteNonNegative(pos.x) &&
    isFiniteNonNegative(pos.y) &&
    isFiniteNonNegative(pos.z) &&
    isFinitePositive(dims.width) &&
    isFinitePositive(dims.height) &&
    isFinitePositive(dims.length)
  );
}

function isValidModelKey(value: unknown): value is string {
  return (
    typeof value === 'string' &&
    value.length > 0 &&
    value.length <= 160 &&
    !FORBIDDEN_KEYS.has(value) &&
    !value.includes('..') &&
    value.startsWith('assets/models/') &&
    value.endsWith('.glb')
  );
}

export function readCommand(input: unknown): ViewerCommand | null {
  if (!isRecord(input)) return null;
  const { version, type } = input;
  if (typeof type !== 'string' || FORBIDDEN_KEYS.has(type)) return null;

  // Backwards-compatible v1 protocol.
  if (version === 1) {
    if (type === 'animate') return { version: 1, type: 'animate' };
    if (
      type === 'camera' &&
      typeof input.preset === 'string' &&
      Object.hasOwn(cameraPresets, input.preset)
    ) {
      return { version: 1, type: 'camera', preset: input.preset as V1Preset };
    }
    return null;
  }

  if (version !== 2) return null;

  switch (type) {
    case 'ping':
      return { version: 2, type: 'ping' };

    case 'dispose':
      return { version: 2, type: 'dispose' };

    case 'setCamera':
      if (typeof input.preset === 'string' && CAMERA_PRESET_SET.has(input.preset)) {
        return { version: 2, type: 'setCamera', preset: input.preset as CameraPreset };
      }
      return null;

    case 'setVisibilityMode':
      if (typeof input.mode === 'string' && VISIBILITY_SET.has(input.mode)) {
        return { version: 2, type: 'setVisibilityMode', mode: input.mode as VisibilityMode };
      }
      return null;

    case 'selectCargo':
      if (input.placementId === null || typeof input.placementId === 'string') {
        return { version: 2, type: 'selectCargo', placementId: input.placementId };
      }
      return null;

    case 'selectVehicle': {
      if (!isVehicleType(input.vehicleType)) return null;
      const dims = input.compartmentDimensionsCm;
      if (dims !== undefined && !isValidDims(dims)) return null;
      return {
        version: 2,
        type: 'selectVehicle',
        vehicleType: input.vehicleType,
        compartmentDimensionsCm: dims,
      };
    }

    case 'loadModelBinary': {
      if (!isValidModelKey(input.modelKey)) return null;
      const hasBase64 = typeof input.base64 === 'string' && input.base64.length > 0;
      const hasBuffer = input.buffer instanceof ArrayBuffer;
      if (!hasBase64 && !hasBuffer) return null;
      return {
        version: 2,
        type: 'loadModelBinary',
        modelKey: input.modelKey,
        base64: hasBase64 ? (input.base64 as string) : undefined,
        buffer: hasBuffer ? (input.buffer as ArrayBuffer) : undefined,
      };
    }

    case 'loadModelChunk': {
      if (!isValidModelKey(input.modelKey)) return null;
      if (
        typeof input.index !== 'number' ||
        typeof input.total !== 'number' ||
        !Number.isInteger(input.index) ||
        !Number.isInteger(input.total) ||
        input.total <= 0 ||
        input.index < 0 ||
        input.index >= input.total ||
        typeof input.chunk !== 'string'
      ) {
        return null;
      }
      return {
        version: 2,
        type: 'loadModelChunk',
        modelKey: input.modelKey,
        index: input.index,
        total: input.total,
        chunk: input.chunk,
      };
    }

    case 'commitModelChunks': {
      if (
        !isValidModelKey(input.modelKey) ||
        typeof input.total !== 'number' ||
        !Number.isInteger(input.total) ||
        input.total <= 0
      ) {
        return null;
      }
      return {
        version: 2,
        type: 'commitModelChunks',
        modelKey: input.modelKey,
        total: input.total,
      };
    }

    case 'playback': {
      if (typeof input.action !== 'string' || !PLAYBACK_ACTION_SET.has(input.action)) {
        return null;
      }
      const action = input.action as PlaybackAction;
      if (action === 'seekStep') {
        if (typeof input.step !== 'number' || !Number.isInteger(input.step) || input.step < 0) {
          return null;
        }
        return { version: 2, type: 'playback', action, step: input.step };
      }
      if (action === 'setSpeed') {
        if (typeof input.speed !== 'number' || !SPEEDS.has(input.speed)) return null;
        return { version: 2, type: 'playback', action, speed: input.speed as PlaybackSpeed };
      }
      return { version: 2, type: 'playback', action };
    }

    case 'loadAllocation': {
      const payload = input.payload;
      if (!isRecord(payload)) return null;
      if (!isRecord(payload.fleet) || !isVehicleType(payload.fleet.vehicle_type)) return null;
      if (!isValidDims(payload.compartment_dimensions_cm)) return null;
      if (!Array.isArray(payload.placements)) return null;
      if (payload.placements.length > 500) return null;
      for (const p of payload.placements) {
        if (!isValidPlacement(p)) return null;
      }
      return {
        version: 2,
        type: 'loadAllocation',
        payload: payload as unknown as AllocationPayload,
      };
    }

    default:
      return null;
  }
}

export function emitHostEvent(event: Record<string, unknown>): void {
  const envelope = { version: 2, source: 'fleetload-viewer', ...event };
  if (typeof window === 'undefined') return;
  if (window.parent && window.parent !== window) {
    try {
      window.parent.postMessage(JSON.stringify(envelope), window.location.origin);
    } catch {
      // Ignore cross-origin post failures when not embedded.
    }
  }
  const bridge = (window as unknown as { FleetLoadBridge?: { postMessage(msg: string): void } })
    .FleetLoadBridge;
  if (bridge && typeof bridge.postMessage === 'function') {
    try {
      bridge.postMessage(JSON.stringify(envelope));
    } catch {
      // Ignore WebView bridge teardown errors.
    }
  }
  window.dispatchEvent(new CustomEvent('fleetload-event', { detail: envelope }));
}

export function mapV1Preset(preset: V1Preset): CameraPreset {
  switch (preset) {
    case 'atas':
      return 'top';
    case 'kanan':
      return 'right';
    case 'kiri':
      return 'left';
    case 'belakang':
      return 'rear';
  }
}
