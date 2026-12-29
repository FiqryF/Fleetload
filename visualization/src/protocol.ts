export const cameraPresets = {
  atas: [0, 12, 0.01],
  kanan: [0, 3.6, 12],
  kiri: [0, 3.6, -12],
  belakang: [12, 3.6, 0],
} as const;

type Preset = keyof typeof cameraPresets;
type Command = { version: 1; type: 'camera'; preset: Preset } |
  { version: 1; type: 'animate' };

export function readCommand(input: unknown): Command | null {
  if (typeof input !== 'object' || input === null) return null;
  const { version, type, preset } = input as Record<string, unknown>;
  if (version !== 1) return null;
  if (type === 'animate') return { version, type };
  if (type === 'camera' && typeof preset === 'string' && Object.hasOwn(cameraPresets, preset)) {
    return { version, type, preset: preset as Preset };
  }
  return null;
}
