import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';
import { Box3, Matrix4, MeshStandardMaterial, Raycaster, Vector3 } from 'three';
const result = await build({
  stdin: {
    contents: `export { furnish } from './src/scene-assets.ts';
      export { hasOriginalLivingRack, livingAssetDimensions, livingAssetKey, livingFixedKeys } from './src/living-assets.ts';
      export { createHouseLot, lotBounds } from './src/lot.ts';`,
    resolveDir: fileURLToPath(new URL('..', import.meta.url)),
  },
  bundle: true,
  write: false,
  format: 'esm',
  platform: 'node',
});
const bundleDir = await mkdtemp(join(tmpdir(),'hsh-lot-test-'));
const entry = join(bundleDir,'test.mjs');
await writeFile(entry,result.outputFiles[0].text);
const { furnish, hasOriginalLivingRack, livingAssetDimensions, livingAssetKey, livingFixedKeys, createHouseLot, lotBounds } =
  await import(pathToFileURL(entry).href);
await rm(bundleDir,{recursive:true,force:true});

test('the Blender collection keeps stable furniture ids and preserves custom editing', async () => {
  const objects = furnish([]);
  const sofa = objects.find(item => item.id === 'living-sofa');
  const chair = objects.find(item => item.id === 'living-chair');
  assert.equal(livingAssetKey({ ...sofa, x: 8.4, rotation: 45 }), 'sofa');
  assert.equal(livingAssetKey({ ...sofa, sx: sofa.sx + .2 }), undefined);
  assert.equal(livingAssetKey({ ...chair, material: 'linen' }), undefined);
  assert.equal(objects.filter(item => livingAssetKey(item) === 'dining-chair').length, 6);
  const house = JSON.parse(await readFile(new URL('../public/casa-modelo.json', import.meta.url)));
  assert.ok(hasOriginalLivingRack(house.objects));
  const rack = house.objects.find(item => item.name === 'Rack suspenso - módulo fechado');
  assert.equal(hasOriginalLivingRack(house.objects.map(item => item === rack ? { ...item, y: item.y + .2 } : item)), false);

  const bytes = await readFile(new URL('../public/living/furniture.glb', import.meta.url));
  const gltf = JSON.parse(bytes.subarray(20, 20 + bytes.readUInt32LE(12)));
  assert.deepEqual(gltf.scenes[0].nodes.map(index => gltf.nodes[index].extras.assetKey).sort(),
    [...Object.keys(livingAssetDimensions()), ...livingFixedKeys].sort());
  for (const name of [
    'Estofados · linho cru de trama irregular',
    'Poltronas · couro conhaque',
    'Carvalho oleado · fibras no sentido do tampo',
    'Tapete • lã bouclé mesclada em areia',
  ]) {
    const material = gltf.materials.find(material => material.name === name);
    assert.ok(material?.pbrMetallicRoughness.baseColorTexture);
    assert.ok(material?.normalTexture);
  }
  const linen = gltf.materials.find(material => material.name === 'Estofados · linho cru de trama irregular');
  assert.equal(linen.extras.physicalSurface, 'fabric');
  assert.ok(gltf.extensionsUsed.includes('KHR_materials_sheen'));
  assert.ok(gltf.extensionsUsed.includes('KHR_materials_clearcoat'));
  assert.ok(gltf.extensionsUsed.includes('EXT_meshopt_compression'));
  assert.ok(gltf.images.every(image => image.bufferView !== undefined));
});

test('the finite lot has a pool void and a full sidewalk along the front', () => {
  const land = createHouseLot({ paver: new MeshStandardMaterial(), grass: new MeshStandardMaterial() });
  land.updateMatrixWorld(true);
  const base = land.getObjectByName('Finite terrain base with pool cutout');
  const ray = new Raycaster(new Vector3(1.8, 1, 5.3), new Vector3(0, -1, 0));
  assert.equal(ray.intersectObject(base).length, 0);
  ray.ray.origin.set(-1, 1, 11);
  assert.ok(ray.intersectObject(base).length > 0);
  const sidewalk = land.getObjectsByProperty('name', 'Sidewalk concrete panel');
  const bounds = new Box3();
  for (const panel of sidewalk) bounds.expandByObject(panel);
  assert.ok(bounds.min.x < lotBounds.min.x + .03 && bounds.max.x > lotBounds.max.x - .03);
  assert.ok(bounds.min.z >= 25.49);
  assert.ok(land.getObjectByName('Instanced fence pickets and posts').count > 150);
  const lawn = land.getObjectByName('Bent turf blades with mixed species and wear');
  const leaves = land.getObjectByName('Individually folded canopy leaves');
  assert.ok(lawn.count > 10000 && leaves.count > 8000);
  assert.ok(lawn.geometry.index.count*lawn.count/3 < 60000);
  const transform = new Matrix4();
  for (let index=0; index<lawn.count; index++) {
    lawn.getMatrixAt(index, transform);
    const x=transform.elements[12], z=transform.elements[14];
    assert.ok(z<24.5 || x<.13 || x>6.47 || (x>4.39 && x<4.60));
  }
});
