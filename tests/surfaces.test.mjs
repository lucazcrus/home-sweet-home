import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { createSurfaceLibrary,applySurfaceUVs } from '../src/surface-materials.ts';
import { batchStaticMeshes } from '../src/optimize-scene.ts';

const range=(attribute,channel,indices)=>{
  const values=indices.map(i=>attribute.getComponent(i,channel));return Math.max(...values)-Math.min(...values);
};
test('UVs retain meter scale on every indexed box face and rounded furniture face',()=>{
  for(const geometry of [new THREE.BoxGeometry(2,.8,1),new RoundedBoxGeometry(2,.8,1,2,.04)]){
    const mesh=new THREE.Mesh(geometry,new THREE.MeshStandardMaterial());mesh.material.userData.physicalSurface='stone';
    mesh.scale.set(1.5,1,2);mesh.updateMatrixWorld();
    applySurfaceUVs(mesh);
    const uv=geometry.getAttribute('uv');
    // Each face should cover its actual two dimensions, including object scale.
    for(let face=0;face<6;face++){
      const count=geometry.index?4:uv.count/6,indices=Array.from({length:count},(_,i)=>face*count+i);
      const expected=face<2?[2,.8]:face<4?[3,2]:[3,.8];
      assert.ok(Math.abs(range(uv,0,indices)-expected[0])<.05);
      assert.ok(Math.abs(range(uv,1,indices)-expected[1])<.05);
    }
    geometry.dispose();mesh.material.dispose();
  }
});
test('authored UVs survive and static batching keeps physical-scale texture coordinates',()=>{
  const surface=createSurfaceLibrary(),material=new THREE.MeshStandardMaterial();surface.apply('oak',material);
  const root=new THREE.Group();
  for(let i=0;i<2;i++){
    const object=new THREE.Mesh(new THREE.BoxGeometry(2,.1,1),material);object.position.x=i*3;root.add(object);
  }
  const authored=new THREE.Mesh(new THREE.BoxGeometry(4,.1,2),material);
  authored.geometry.userData.surfaceUVs=true;
  const before=Array.from(authored.geometry.getAttribute('uv').array);applySurfaceUVs(authored);
  assert.deepEqual(Array.from(authored.geometry.getAttribute('uv').array),before);
  assert.equal(batchStaticMeshes(root).after,1);
  const merged=root.children[0],uv=merged.geometry.getAttribute('uv');
  assert.ok(Array.from(uv.array).some(value=>Math.abs(value)>=1));
  assert.equal(merged.material.bumpMap,material.bumpMap);
});
test('surface families share bounded textures and keep color separate from linear relief',()=>{
  const surface=createSurfaceLibrary(),materials=new Map(),textures=new Set();
  for(const key of ['oak','wood','cabinet','deckWood','woodFloor','white','sage','ceilingPlaster','stone','facadeStone','terracotta','concrete','paver','tile','bath','floor','counter','linen','fabric','upholstery','roundRug','cane','grass','poolTile']){
    const material=new THREE.MeshStandardMaterial();surface.apply(key,material);materials.set(key,material);
    assert.equal(material.map.colorSpace,THREE.SRGBColorSpace);
    assert.equal(material.bumpMap.colorSpace,THREE.NoColorSpace);
    assert.equal(material.bumpMap,material.roughnessMap);
    assert.equal(material.map.generateMipmaps,true);
    textures.add(material.map);textures.add(material.bumpMap);
  }
  assert.equal(materials.get('oak').map,materials.get('cabinet').map);
  assert.equal(materials.get('linen').bumpMap,materials.get('upholstery').bumpMap);
  let bytes=0;for(const texture of textures)bytes+=texture.image.data.byteLength*4/3; // include mip chain
  assert.ok(bytes<90*1024*1024,`Surface texture budget exceeded: ${bytes}`);
  assert.equal(textures.size,24);
  for(const texture of textures)texture.dispose();for(const material of materials.values())material.dispose();
});

test('circular caps and cylinder wrapping use meters and remain stable on repeated batching',()=>{
  const surface=createSurfaceLibrary(),material=new THREE.MeshStandardMaterial();surface.apply('roundRug',material);
  const geometry=new THREE.CylinderGeometry(.85,.85,.024,24),mesh=new THREE.Mesh(geometry,material);
  mesh.updateMatrixWorld();applySurfaceUVs(mesh);const uv=geometry.getAttribute('uv'),normal=geometry.getAttribute('normal');
  const cap=[],side=[];for(let i=0;i<uv.count;i++)(Math.abs(normal.getY(i))>.99?cap:side).push(i);
  assert.ok(Math.abs(range(uv,0,cap)-1.7)<1e-5);
  assert.ok(Math.abs(range(uv,1,cap)-1.7)<1e-5);
  assert.ok(Math.abs(range(uv,0,side)-Math.PI*1.7)<1e-5);
  const snapshot=Array.from(uv.array);applySurfaceUVs(mesh);assert.deepEqual(Array.from(uv.array),snapshot);
  geometry.dispose();material.dispose();
});
