import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import * as THREE from 'three';
import { activateMedia, echoDuration, expireEchoes, initialMedia } from '../src/media-simulation.ts';
import { fabricDeflection, textileMaterial, TextilePress } from '../src/soft-textile.ts';

test('TV toggles independently, and each Alexa stops after its own simulated response', () => {
  let state = activateMedia(initialMedia, 'tv', 0);
  state = activateMedia(state, 'office', 20);
  state = activateMedia(state, 'living', 40);
  state = activateMedia(state, 'kitchen', 60);
  state = activateMedia(state, 'office', 80, 2750);
  assert.equal(state.tvSince, 0);
  assert.deepEqual(expireEchoes(state, echoDuration + 60).echoes, { office: { startedAt: 80, duration: 2750 } });
  const off = activateMedia(state, 'tv', 120);
  assert.equal(off.tvSince, null);
  assert.deepEqual(expireEchoes(off, 2750 + 80).echoes, {});
  assert.deepEqual(initialMedia.echoes, {});
});

test('all four bundled audio clips are playable mono PCM with a non-silent signal', async () => {
  for (const device of ['tv', 'living', 'office', 'kitchen']) {
    const file = await readFile(new URL(`../public/media/audio/${device}.wav`, import.meta.url));
    assert.equal(file.toString('ascii', 0, 4), 'RIFF');
    assert.equal(file.toString('ascii', 8, 16), 'WAVEfmt ');
    assert.equal(file.readUInt16LE(20), 1);
    assert.equal(file.readUInt16LE(22), 1);
    assert.equal(file.readUInt32LE(24), 24000);
    assert.equal(file.readUInt16LE(34), 16);
    assert.equal(file.toString('ascii', 36, 40), 'data');
    const length = file.readUInt32LE(40);
    const seconds = length / 48000;
    assert.ok(seconds > (device==='tv'?12:1));
    assert.equal(file.length, 44 + length);
    let peak = 0;
    for (let offset = 44; offset < file.length; offset += 2) peak = Math.max(peak, Math.abs(file.readInt16LE(offset)));
    assert.ok(peak >= 18000 && peak < 32767, `${device} peak ${peak}`);
  }
});

test('fabric depresses locally and returns to the Blender pose after the spring settles', () => {
  const geometry = new THREE.PlaneGeometry(1, 1, 10, 10);
  const mesh = new THREE.Mesh(geometry, new THREE.MeshPhysicalMaterial({ name: 'Flax linen' }));
  assert.equal(textileMaterial(mesh.material), true);
  assert.equal(textileMaterial(new THREE.MeshStandardMaterial({ name: 'Dark graphite frame' })), false);
  const position = geometry.getAttribute('position');
  const original = position.array.slice();
  const press = new TextilePress(mesh, { point: new THREE.Vector3(), face: { normal: new THREE.Vector3(0, 0, 1) } }, 100);
  assert.equal(press.update(170), true);
  assert.ok(position.getZ(60) < -.01);
  assert.equal(position.getZ(0), 0);
  assert.ok(fabricDeflection(.24) < 0);
  assert.equal(press.update(1000), false);
  assert.deepEqual(position.array, original);
});

test('embedded device asset includes all five models, PBR grilles and independent light materials', async () => {
  const bytes = await readFile(new URL('../public/media/devices.glb', import.meta.url));
  const gltf = JSON.parse(bytes.subarray(20, 20 + bytes.readUInt32LE(12)));
  const keys = gltf.scenes[0].nodes.map(index => gltf.nodes[index].extras.assetKey).sort();
  assert.deepEqual(keys, ['echo-dot', 'echo-show', 'rear-speaker', 'soundbar', 'subwoofer']);
  assert.ok(gltf.images.every(image => image.bufferView !== undefined));
  assert.ok(gltf.materials.find(material => material.name === 'Perforated graphite grille').normalTexture);
  assert.ok(gltf.materials.find(material => material.name === 'Graphite speaker knit').normalTexture);
  for (const name of ['Echo Dot light ring', 'Soundbar status indicator', 'Echo Show display']) {
    assert.ok(gltf.materials.find(material => material.name === name).emissiveFactor.some(value => value > 0));
  }
});
