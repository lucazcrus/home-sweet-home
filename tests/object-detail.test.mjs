import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
import { createCushionGeometry,createDrapedTextile,createWovenPanel } from '../src/object-geometry.ts';
import { addDetailedWheels } from '../src/car-wheels.ts';
import { batchStaticMeshes } from '../src/optimize-scene.ts';

test('woven panels have actual openings and fabric drapes below its support',()=>{
  const woven=createWovenPanel(.40,.30),mat=new THREE.MeshBasicMaterial({side:THREE.DoubleSide}),mesh=new THREE.Mesh(woven,mat);
  mesh.updateMatrixWorld();
  const hole=new THREE.Raycaster(new THREE.Vector3(-.20+.006,-.15+.006,.1),new THREE.Vector3(0,0,-1));
  assert.equal(hole.intersectObject(mesh).length,0,'an opening must remain open through the weave');
  const ribbon=new THREE.Raycaster(new THREE.Vector3(-.20,-.15+.006,.1),new THREE.Vector3(0,0,-1));
  assert.ok(ribbon.intersectObject(mesh).length>0);
  const cloth=createDrapedTextile(.43,.72,.25);cloth.computeBoundingBox();
  assert.ok(cloth.boundingBox.min.y<-.24);assert.ok(cloth.boundingBox.max.y<.02);
  woven.dispose();cloth.dispose();mat.dispose();
});
test('curved cushions preserve the support plane and produce finite smooth normals',()=>{
  const cushion=createCushionGeometry(.72,.22,.82,.07),p=cushion.attributes.position,n=cushion.attributes.normal;
  cushion.computeBoundingBox();assert.ok(Math.abs(cushion.boundingBox.min.y+.11)<1e-5);
  assert.ok(cushion.boundingBox.max.y>.11);
  for(let i=0;i<p.count;i++){
    assert.ok(Number.isFinite(p.getX(i))&&Number.isFinite(p.getY(i))&&Number.isFinite(p.getZ(i)));
    assert.ok(Math.abs(Math.hypot(n.getX(i),n.getY(i),n.getZ(i))-1)<1e-5);
  }
  cushion.dispose();
});
test('drilled brakes remain open and tire treads share a single instanced mesh',()=>{
  const root=new THREE.Group();addDetailedWheels(root,true,[-1.325,1.325]);
  const disc=root.getObjectByName('Disco de freio perfurado'),mesh=new THREE.Mesh(disc.geometry,new THREE.MeshBasicMaterial({side:THREE.DoubleSide}));mesh.updateMatrixWorld();
  const hole=new THREE.Vector3(Math.cos(.08)*.125,Math.sin(.08)*.125,.1);
  assert.equal(new THREE.Raycaster(hole,new THREE.Vector3(0,0,-1)).intersectObject(mesh).length,0);
  assert.ok(new THREE.Raycaster(new THREE.Vector3(.10,0,.1),new THREE.Vector3(0,0,-1)).intersectObject(mesh).length>0);
  const tread=root.getObjectByName('Blocos tridimensionais da banda de rodagem');assert.ok(tread instanceof THREE.InstancedMesh);assert.equal(tread.count,1440);
  root.updateMatrixWorld();const before=new THREE.Box3().setFromObject(root);batchStaticMeshes(root);
  assert.equal(root.getObjectByName(tread.name),tread);const after=new THREE.Box3().setFromObject(root);assert.ok(before.min.distanceTo(after.min)<1e-5&&before.max.distanceTo(after.max)<1e-5);
});
test('batching retains independent paint clearcoat and fabric sheen settings',()=>{
  const root=new THREE.Group();
  for(const props of [{clearcoat:1,clearcoatRoughness:.2},{clearcoat:.2,clearcoatRoughness:.4},{sheen:.3,sheenColor:'#f0e0d0'}]){
    for(let i=0;i<2;i++)root.add(new THREE.Mesh(new THREE.BoxGeometry(.2,.2,.2),new THREE.MeshPhysicalMaterial(props)));
  }
  assert.equal(batchStaticMeshes(root).after,3);
  assert.ok(root.children.some(o=>o.material.sheen===.3));
  assert.ok(root.children.some(o=>o.material.clearcoat===1));
});
