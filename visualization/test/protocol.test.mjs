import assert from 'node:assert/strict';
import { test } from 'node:test';
import { cameraPresets, readCommand } from '../src/protocol.ts';

test('v1 camera presets remain backwards compatible', () => {
  for (const preset of ['atas', 'kanan', 'kiri', 'belakang']) {
    const message = { version: 1, type: 'camera', preset };
    assert.deepEqual(readCommand(message), message);
    assert.equal(cameraPresets[preset].length, 3);
  }
  assert.equal(readCommand({ version: 1, type: 'camera', preset: 'toString' }), null);
  assert.equal(readCommand({ version: 1, type: 'camera', preset: 'depan' }), null);
  assert.deepEqual(readCommand({ version: 1, type: 'animate' }), { version: 1, type: 'animate' });
});

test('v2 commands validate camera, visibility, playback, cargo selection, and chunks', () => {
  assert.deepEqual(
    readCommand({ version: 2, type: 'setCamera', preset: 'perspective' }),
    { version: 2, type: 'setCamera', preset: 'perspective' },
  );
  assert.deepEqual(
    readCommand({ version: 2, type: 'setVisibilityMode', mode: 'cutaway' }),
    { version: 2, type: 'setVisibilityMode', mode: 'cutaway' },
  );
  assert.deepEqual(
    readCommand({ version: 2, type: 'playback', action: 'setSpeed', speed: 2 }),
    { version: 2, type: 'playback', action: 'setSpeed', speed: 2 },
  );
  assert.equal(readCommand({ version: 2, type: 'playback', action: 'setSpeed', speed: 9 }), null);
  assert.deepEqual(
    readCommand({ version: 2, type: 'playback', action: 'seekStep', step: 3 }),
    { version: 2, type: 'playback', action: 'seekStep', step: 3 },
  );
  assert.equal(readCommand({ version: 2, type: 'playback', action: 'seekStep', step: -1 }), null);
  assert.deepEqual(
    readCommand({ version: 2, type: 'selectCargo', placementId: 'c1#1' }),
    { version: 2, type: 'selectCargo', placementId: 'c1#1' },
  );
  assert.deepEqual(
    readCommand({ version: 2, type: 'selectCargo', placementId: null }),
    { version: 2, type: 'selectCargo', placementId: null },
  );
  assert.deepEqual(readCommand({ version: 2, type: 'dispose' }), { version: 2, type: 'dispose' });
});

test('protocol rejects malformed, path-traversal, and unknown commands', () => {
  for (const input of [
    null,
    'animate',
    {},
    { version: 3, type: 'dispose' },
    { version: 2, type: 'token' },
    { version: 2, type: '__proto__' },
    { version: 2, type: 'selectVehicle', vehicleType: 'spaceship' },
    { version: 2, type: 'loadModelBinary', modelKey: '../secret.glb', base64: 'AA==' },
    { version: 2, type: 'loadModelChunk', modelKey: 'assets/models/trucks/box_truck.glb', index: 2, total: 2, chunk: 'AA==' },
    { version: 2, type: 'loadAllocation', payload: { fleet: { vehicle_type: 'box_truck' }, placements: [] } },
  ]) {
    assert.equal(readCommand(input), null);
  }
});
