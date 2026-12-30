import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import {
  UNIT_CARGO_MODEL_PATH,
  VEHICLE_MANIFEST,
  computeGlbPlacement,
  nominalBoundsFor,
} from '../src/manifest.ts';

test('manifest entries match vehicle_manifest.json and all GLB assets exist', () => {
  const raw = JSON.parse(
    readFileSync(resolve('../design/asset-specs/vehicle_manifest.json'), 'utf8'),
  );
  assert.equal(raw.vehicles.length, 6);
  for (const v of raw.vehicles) {
    const entry = VEHICLE_MANIFEST[v.vehicle_type];
    assert.ok(entry, `Missing VEHICLE_MANIFEST entry for ${v.vehicle_type}`);
    assert.equal(entry.modelPath, v.model_path);
    assert.equal(entry.rootNode, v.root_node);
    assert.equal(entry.cargoCompartmentGroupNode, v.cargo_compartment_group_node);
    assert.equal(entry.cargoFloorNode, v.cargo_floor_node);
    assert.equal(entry.roofNode, v.roof_node);
    assert.deepEqual([...entry.rearDoorNodes], v.rear_door_nodes);
    assert.deepEqual([...entry.rearDoorPivotNodes], v.rear_door_pivot_nodes);
    assert.deepEqual(entry.cargoBoundsMinM, v.cargo_bounds_min);
    assert.deepEqual(entry.cargoBoundsMaxM, v.cargo_bounds_max);
    assert.ok(existsSync(resolve('..', entry.modelPath)), `Missing GLB ${entry.modelPath}`);
  }
  assert.ok(existsSync(resolve('..', UNIT_CARGO_MODEL_PATH)), 'Missing cargo_box_unit.glb');
});

test('coordinate transform maps min-corner integer cm to GLB meter center accurately', () => {
  const box = VEHICLE_MANIFEST.box_truck;
  const bounds = nominalBoundsFor(box);
  // Box truck Cargo_Origin = (-0.95, 0.92, -3.06), Cargo_Max.z = 1.24.
  const tf = computeGlbPlacement(
    {
      position_cm: { x: 0, y: 0, z: 0 },
      dimensions_cm: { width: 50, height: 40, length: 100 },
    },
    bounds,
  );
  assert.deepEqual(tf.size, { x: 0.5, y: 0.4, z: 1.0 });
  assert.deepEqual(tf.center, { x: -0.7, y: 1.12, z: 0.74 });

  // Non-default compartment bounds (520x210x220 cm anchored at frontZ=1.24, floorY=0.92)
  const customBounds = {
    min: { x: -1.05, y: 0.92, z: -3.96 },
    max: { x: 1.05, y: 3.12, z: 1.24 },
    entry: { x: 0, y: 0.92, z: -3.96 },
    widthM: 2.1,
    heightM: 2.2,
    lengthM: 5.2,
  };
  const customTf = computeGlbPlacement(
    {
      position_cm: { x: 110, y: 120, z: 420 },
      dimensions_cm: { width: 100, height: 100, length: 100 },
    },
    customBounds,
  );
  assert.deepEqual(customTf.center, { x: 0.55, y: 2.62, z: -3.46 });
});
