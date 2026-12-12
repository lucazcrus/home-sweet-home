import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { Box3, MeshStandardMaterial, Raycaster, Vector3 } from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/examples/jsm/libs/meshopt_decoder.module.js';
import { createOfficeDoor } from '../src/office-door.ts';

const up = new Vector3(0, 1, 0);
const down = new Vector3(0, -1, 0);
const forward = new Vector3(0, 0, 1);
const towardLavabo = new Vector3(0, 0, -1);

const meshes = root => root.getObjectsByProperty('isMesh', true);
const boundsOf = root => new Box3().setFromObject(root, true);
const hits = (targets, x, y, z, direction, far) =>
  new Raycaster(new Vector3(x, y, z), direction, 0, far).intersectObjects(targets, false);

function closeTo(actual, expected, description, tolerance = .005) {
  assert.ok(Math.abs(actual - expected) < tolerance, `${description}: expected ${expected}, got ${actual}`);
}

function checkChair(chair, seatMaterial) {
  const bounds = boundsOf(chair);
  const size = bounds.getSize(new Vector3());
  assert.ok(size.x < .552 && size.z < .58, `${chair.name} fits its existing floor space`);
  closeTo(bounds.min.y, 0, 'chair floor contact', .003);

  const chairMeshes = meshes(chair);
  const seat = chairMeshes.find(mesh => mesh.material.name === seatMaterial);
  assert.equal(seat?.material.userData.physicalSurface, 'fabric');
  assert.ok(boundsOf(seat).getSize(new Vector3()).y > .10, 'upholstered seat has a curved, padded profile');

  const threads = chairMeshes.filter(mesh => /^(Monofilamento técnico|Fio transversal) ·/.test(mesh.material.name));
  assert.ok(hits(threads, .04, .7415, -.30, forward, .7).length, 'vertical filaments');
  assert.ok(hits(threads, .0425, .744, -.30, forward, .7).length, 'horizontal filaments');
  assert.equal(hits(chairMeshes, .0425, .7415, -.30, forward, .7).length, 0, 'open aperture between filaments');

  const rubber = chairMeshes.filter(mesh => mesh.material.name === 'Borracha dos rodízios e bases');
  for (let spoke = 0; spoke < 5; spoke++) {
    const angle = spoke * 2 * Math.PI / 5;
    for (const side of [-1, 1]) {
      const x = .212 * Math.cos(angle) - side * .0124 * Math.sin(angle);
      const z = .212 * Math.sin(angle) + side * .0124 * Math.cos(angle);
      assert.ok(hits(rubber, x, .075, z, down, .07).length, `twin caster on spoke ${spoke + 1}, side ${side}`);
    }
  }
}

test('approved office keeps its layout, detailed finishes and usable hidden door', async t => {
  const bytes = await readFile(new URL('../public/office/office.glb', import.meta.url));
  const json = JSON.parse(bytes.subarray(20, 20 + bytes.readUInt32LE(12)));
  assert.deepEqual(json.scenes[0].nodes.map(i => json.nodes[i].extras.assetKey).sort(), [
    'office-chair', 'office-chair-b', 'office-desk', 'office-door-frame',
    'office-door-leaf', 'office-rug', 'office-sage', 'office-shelves',
  ]);
  assert.ok(json.extensionsUsed.includes('EXT_meshopt_compression'));
  assert.ok(json.images.every(image => Number.isInteger(image.bufferView)), 'finish textures travel with the GLB');
  assert.equal(json.cameras, undefined);
  assert.equal(json.extensions?.KHR_lights_punctual, undefined);
  assert.ok(json.nodes.every(node => !/echo|alexa|contrapiso|jardim de inverno|forro do escritório/i.test(node.name ?? '')));
  for (const name of [
    'Natural oak veneer', 'Warm gray technical fabric', 'Graphite technical fabric',
    'Carvalho natural · veio longitudinal', 'Laca sálvia acetinada · microtextura', 'Tapete redondo · trama de lã',
  ]) {
    const material = json.materials.find(entry => entry.name === name);
    assert.ok(material?.pbrMetallicRoughness?.baseColorTexture && material.normalTexture, `${name} has PBR maps`);
  }

  const oldSelf = globalThis.self;
  const oldBitmap = globalThis.createImageBitmap;
  t.after(() => { globalThis.self = oldSelf; globalThis.createImageBitmap = oldBitmap; });
  globalThis.self = globalThis;
  globalThis.createImageBitmap = async () => ({ width:256,height:256,close(){} });
  const loader = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder);
  const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
  const { scene } = await loader.parseAsync(buffer, '');
  scene.updateMatrixWorld(true);
  for (const root of scene.children) {
    assert.deepEqual(root.position.toArray(), [0, 0, 0], root.name);
    assert.deepEqual(root.quaternion.toArray(), [0, 0, 0, 1], root.name);
    assert.deepEqual(root.scale.toArray(), [1, 1, 1], root.name);
  }
  const asset = key => scene.children.find(root => root.userData.assetKey === key);

  const desk = asset('office-desk');
  const deskSize = boundsOf(desk).getSize(new Vector3());
  closeTo(deskSize.x, 1.575, 'desk width');
  closeTo(deskSize.z, 2.15, 'desk depth');
  const deskMeshes = meshes(desk);
  const desktopHits = (x, z) => hits(deskMeshes, x, .82, z, down, .15);
  for (const [x, z] of [[-.30, -.82], [.47, .57]]) {
    const [surface] = desktopHits(x, z);
    assert.equal(surface?.object.material.name, 'Natural oak veneer');
    closeTo(surface.point.y, .76, 'desktop height');
  }
  assert.equal(desktopHits(-.30, .57).length, 0, 'L-shaped desk leaves the chair approach open');

  checkChair(asset('office-chair'), 'Warm gray technical fabric');
  checkChair(asset('office-chair-b'), 'Graphite technical fabric');

  const rug = asset('office-rug');
  const rugBounds = boundsOf(rug);
  const rugSize = rugBounds.getSize(new Vector3());
  closeTo(rugSize.x, 1.70, 'rug width');
  closeTo(rugSize.z, 1.70, 'rug depth');
  closeTo(rugBounds.min.y + .085, .055, 'rug rests at the office floor elevation', .002);
  assert.ok(meshes(rug).some(mesh => mesh.material.userData.physicalSurface === 'rug'));

  const isDiffuser = mesh => mesh.material.userData.officeLight === true;
  const shelfLights = meshes(asset('office-shelves')).filter(isDiffuser);
  assert.deepEqual(meshes(scene).filter(isDiffuser), shelfLights, 'LED profiles belong to the oak shelves');
  const litHeights = hits(shelfLights, 8.55, .10, 1.982, up, 2.8).map(hit => hit.point.y);
  for (const height of [1.122, 1.592, 2.062, 2.532]) {
    assert.ok(litHeights.some(y => Math.abs(y - height) < .004), `LED under shelf at ${height} m`);
  }

  const material = new MeshStandardMaterial();
  const door = createOfficeDoor({ sage: material, black: material, counter: material });
  door.root.updateMatrixWorld(true);
  const oldLeaf = boundsOf(door.leaf);
  const hingePosition = door.hinge.position.clone();
  door.leaf.clear();
  door.leaf.add(asset('office-door-leaf'));
  door.frame.clear();
  door.frame.add(asset('office-door-frame'));
  door.root.updateMatrixWorld(true);
  const closed = boundsOf(door.leaf);
  for (const axis of ['x', 'y']) {
    closeTo(closed.min[axis], oldLeaf.min[axis], `closed leaf minimum ${axis}`);
    closeTo(closed.max[axis], oldLeaf.max[axis], `closed leaf maximum ${axis}`);
  }
  const doorwayHits = () => hits(meshes(door.root), 7.37, 1.25, 2.18, towardLavabo, 1);
  assert.ok(doorwayHits().length, 'closed leaf blocks the passage');
  door.setOpen(true);
  const open = boundsOf(door.leaf);
  assert.deepEqual(door.hinge.position, hingePosition);
  assert.ok(open.getSize(new Vector3()).x < .16);
  assert.ok(open.getSize(new Vector3()).z > .72);
  closeTo(open.min.z, 1.24, 'leaf swings into the lavabo');
  assert.equal(doorwayHits().length, 0, 'opened leaf and fixed frame leave the passage clear');
});
