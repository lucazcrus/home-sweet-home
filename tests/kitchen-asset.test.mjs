import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { Box3, Raycaster, Vector3 } from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/examples/jsm/libs/meshopt_decoder.module.js';
import { kitchenLayoutKey } from '../src/kitchen-assets.ts';

test('Blender kitchen matches the saved layout and preserves the sink and knee openings', async t => {
  const model = JSON.parse(await readFile(new URL('../public/casa-modelo.json', import.meta.url), 'utf8'));
  const { island } = JSON.parse(await readFile(new URL('../src/architecture.json', import.meta.url), 'utf8'));
  const bytes = await readFile(new URL('../public/kitchen/fittings.glb', import.meta.url));
  const gltf = JSON.parse(bytes.subarray(20, 20 + bytes.readUInt32LE(12)));
  assert.equal(gltf.scenes[0].nodes.length, 1);
  const assembly = gltf.nodes[gltf.scenes[0].nodes[0]];
  assert.equal(assembly.extras.includesStools, true);
  assert.equal(assembly.extras.layoutKey, kitchenLayoutKey(model.objects));
  assert.equal(assembly.extras.layoutKey, kitchenLayoutKey([...model.objects].reverse()));
  const resized = model.objects.map(object => object.name.startsWith('Tampo da ilha')
    ? { ...object, sx: object.sx + .10 } : object);
  assert.notEqual(assembly.extras.layoutKey, kitchenLayoutKey(resized));
  for (const name of [
    'Honed warm quartz',
    'Quarter-sawn kitchen oak',
    'Directional satin stainless steel',
    'Banquetas · linho tramado em oliva suave',
  ]) {
    const id = gltf.materials.findIndex(material => material.name === name);
    const material = gltf.materials[id];
    assert.ok(material?.pbrMetallicRoughness.baseColorTexture);
    assert.ok(material?.normalTexture);
    const primitives = gltf.meshes.flatMap(mesh => mesh.primitives).filter(mesh => mesh.material === id);
    assert.ok(primitives.every(primitive => primitive.attributes.TEXCOORD_0 != null));
  }
  assert.ok(gltf.images.every(image => image.bufferView !== undefined && image.uri === undefined));
  assert.ok(gltf.extensionsUsed.includes('EXT_meshopt_compression'));
  assert.deepEqual(gltf.materials.filter(material => material.extras?.kitchenLight).map(material => material.name).sort(),
    ['Difusor da coifa · opalino', 'Difusor do perfil · acrílico âmbar']);
  assert.ok(gltf.nodes.every(node => !/echo|pátio|árvore|folhagem/i.test(node.name ?? '')));
  assert.equal(gltf.cameras, undefined);
  assert.equal(gltf.extensions?.KHR_lights_punctual, undefined);

  // Node inspects geometry and extents without decoding the embedded PNG pixels.
  const originalSelf = globalThis.self;
  const originalBitmap = globalThis.createImageBitmap;
  t.after(() => { globalThis.self=originalSelf; globalThis.createImageBitmap=originalBitmap; });
  globalThis.self = globalThis;
  globalThis.createImageBitmap = async () => ({ width:256, height:256, close() {} });
  const loader = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder);
  const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
  const { scene } = await loader.parseAsync(buffer,'');
  scene.updateMatrixWorld(true);
  const meshes = scene.getObjectsByProperty('isMesh',true);
  const stoolNodes = scene.children[0].children.filter(node => node.userData.assetKey?.startsWith('kitchen-stool-'));
  assert.equal(stoolNodes.length, 3);
  const stoolMeshes = new Set();
  for (const [index, depth] of island.stools.z.entries()) {
    const stool = stoolNodes.find(node => node.userData.assetKey === `kitchen-stool-${index+1}`);
    assert.ok(stool);
    const expected = new Vector3(island.stools.x,.055,depth);
    assert.ok(stool.getWorldPosition(new Vector3()).distanceTo(expected) < 1e-5);
    assert.ok(new Vector3(0,0,-1).applyQuaternion(stool.quaternion).x < -.99);
    for (const mesh of stool.getObjectsByProperty('isMesh',true)) stoolMeshes.add(mesh);
  }
  const fixtures = meshes.filter(mesh => !stoolMeshes.has(mesh));
  const stone = fixtures.filter(mesh => mesh.material.name === 'Honed warm quartz');
  const down = new Vector3(0,-1,0);
  const sink = new Raycaster(new Vector3(2.25,1.12,12.29),down,0,.31);
  assert.equal(sink.intersectObjects(stone).length,0,'quartz must leave the basin opening free');
  const lip = new Raycaster(new Vector3(2.535,1.12,12.29),down,0,.31);
  assert.ok(lip.intersectObjects(stone).length);
  const underneath = new Raycaster(new Vector3(5.04,.73,11.78),new Vector3(-1,0,0),0,.33);
  assert.equal(underneath.intersectObjects(fixtures).length,0,'legroom behind the stools must remain open');
  const bounds = new Box3().setFromObject(scene,true);
  assert.ok(bounds.min.x > 1.93 && bounds.max.x < 6.20);
  assert.ok(bounds.min.z > 9.82 && bounds.max.z < 14.96, JSON.stringify([bounds.min.toArray(), bounds.max.toArray()]));
});
