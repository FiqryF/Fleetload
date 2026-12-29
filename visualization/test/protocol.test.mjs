import assert from 'node:assert/strict';
import { test } from 'node:test';
import { cameraPresets, readCommand } from '../src/protocol.ts';

test('only the four supported camera presets are accepted', () => {
  for (const preset of ['atas', 'kanan', 'kiri', 'belakang']) {
    const message = { version: 1, type: 'camera', preset };
    assert.deepEqual(readCommand(message), message);
    assert.equal(cameraPresets[preset].length, 3);
  }
  assert.equal(readCommand({ version: 1, type: 'camera', preset: 'toString' }), null);
  assert.equal(readCommand({ version: 1, type: 'camera', preset: 'depan' }), null);
});

test('protocol rejects unknown versions and message shapes', () => {
  assert.deepEqual(readCommand({ version: 1, type: 'animate' }), { version: 1, type: 'animate' });
  for (const input of [null, 'animate', {}, { version: 2, type: 'animate' }, { version: 1, type: 'token' }]) {
    assert.equal(readCommand(input), null);
  }
});
