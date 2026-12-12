import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { Box3, Mesh } from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { CAR_DIMENSIONS, createCar, originalCarFront } from '../src/cars.ts';

function meshStats(root) {
  let meshes = 0;
  let triangles = 0;
  root.traverse(object => {
    if (!(object instanceof Mesh)) return;
    const position = object.geometry.attributes.position;
    assert.ok(position.array.every(Number.isFinite));
    assert.ok(object.geometry.attributes.normal.array.every(Number.isFinite));
    meshes++;
    triangles += (object.geometry.index?.count ?? position.count) / 3;
  });
  return { meshes, triangles };
}

for (const kind of ['tiggo', 'volvo']) {
  test(`Blender front for ${kind} preserves the car envelope and lowers the triangle count`, async () => {
    const bytes = await readFile(new URL(`../public/garage/${kind}-front.glb`, import.meta.url));
    const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    const { scene: front } = await new GLTFLoader().parseAsync(buffer, '');
    const frontBounds = new Box3().setFromObject(front, true);
    assert.ok(frontBounds.min.z > CAR_DIMENSIONS[kind].length / 2 - .25);

    const car = createCar(kind);
    const original = car.getObjectByName(originalCarFront);
    const envelope = new Box3().setFromObject(car, true);
    assert.ok(meshStats(front).triangles < meshStats(original).triangles);
    assert.ok(meshStats(front).meshes <= 5);

    original.removeFromParent();
    car.add(front);
    const revised = new Box3().setFromObject(car, true);
    assert.ok(revised.min.distanceTo(envelope.min) < .0001);
    assert.ok(revised.max.distanceTo(envelope.max) < .0001);
  });
}

for (const kind of ['tiggo', 'volvo']) {
  test(`complete ${kind} keeps the garage footprint and has wheels, body and layered rear optics`, async () => {
    const { MeshoptDecoder } = await import('three/examples/jsm/libs/meshopt_decoder.module.js');
    const bytes = await readFile(new URL(`../public/garage/${kind}.glb`, import.meta.url));
    const { scene } = await new GLTFLoader().setMeshoptDecoder(MeshoptDecoder)
      .parseAsync(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength), '');
    const original = createCar(kind);
    const bounds = new Box3().setFromObject(scene, true);
    const previous = new Box3().setFromObject(original, true);
    const dimensions = CAR_DIMENSIONS[kind];

    assert.ok(Math.abs(bounds.min.x - previous.min.x) < .012);
    assert.ok(Math.abs(bounds.max.x - previous.max.x) < .012);
    assert.ok(bounds.min.y >= -.008 && bounds.min.y <= .008);
    assert.ok(bounds.max.y > dimensions.height - .09 && bounds.max.y < dimensions.height + .075);
    assert.ok(Math.abs(bounds.min.z - previous.min.z) < .07);
    assert.ok(Math.abs(bounds.max.z - previous.max.z) < .03);
    const parts = meshStats(scene);
    assert.ok(parts.triangles < 205000 && parts.meshes <= 36);

    const byMaterial = (label) => scene.getObjectsByProperty('isMesh', true)
      .filter(object => object.material.name.startsWith(label));
    const wheels = byMaterial('Tyre sidewall');
    assert.equal(wheels.length, 1);
    const treads = wheels[0].geometry.attributes.position;
    const corners = new Set();
    for (let i = 0; i < treads.count; i++) {
      assert.ok(Math.abs(treads.getZ(i)) > dimensions.wheelbase / 2 - .37);
      corners.add(`${Math.sign(treads.getX(i))},${Math.sign(treads.getZ(i))}`);
    }
    assert.equal(corners.size, 4);
    assert.ok(byMaterial('Red light guide').some(object => new Box3().setFromObject(object).max.z < -1.4));
    assert.ok(byMaterial('Glazing').some(object => object.material.transparent));
  });
}
