import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { createDayNightController, cycleLight } from '../src/day-night.ts';
import { fixtureAt, fixtureLight, fixtureSurface, splitFixtureDiffusers } from '../src/light-fixtures.ts';
import { createLocalLightVolume } from '../src/light-volume.ts';

test('two lenses sharing one imported mesh remain separately clickable', () => {
  const source = new THREE.MeshStandardMaterial({emissive: '#ffd39b'});
  const geometry = mergeGeometries([
    new THREE.BoxGeometry(.1,.1,.1).translate(0,-.20,0),
    new THREE.BoxGeometry(.1,.1,.1).translate(0,.20,0),
  ]);
  const mesh = new THREE.Mesh(geometry,source);
  const lenses = splitFixtureDiffusers(mesh,point=>point.y<0?'lower':'upper');
  assert.equal(lenses.length,2);
  const ray = new THREE.Raycaster();
  const pick = (y,objects) => {
    ray.set(new THREE.Vector3(0,y,2),new THREE.Vector3(0,0,-1));
    return fixtureAt(ray.intersectObjects(objects),()=>true);
  };
  assert.equal(pick(-.20,[mesh]),'lower');
  assert.equal(pick(.20,[mesh]),'upper');

  const blocker = new THREE.Mesh(new THREE.BoxGeometry(.3,.7,.1),new THREE.MeshStandardMaterial());
  blocker.position.z=.5;
  blocker.updateMatrixWorld();
  assert.equal(pick(.20,[mesh,blocker]),undefined);
  blocker.material.transparent=true;
  blocker.material.opacity=.18;
  assert.equal(pick(.20,[mesh,blocker]),'upper');
});

test('manual fixture states keep individual illumination and emission through preset changes', () => {
  const scene = new THREE.Scene();
  const opts = new Map();
  const first = fixtureLight(cycleLight(new THREE.PointLight('#ffd39b',0,1),.04,4),'first');
  const second = fixtureLight(cycleLight(new THREE.PointLight('#ffd39b',0,1),.04,4),'second');
  const source = new THREE.MeshStandardMaterial({emissive:'#ffd39b',emissiveIntensity:1});
  const a = fixtureSurface(new THREE.Mesh(new THREE.BoxGeometry(),source),'first');
  const b = fixtureSurface(new THREE.Mesh(new THREE.BoxGeometry(),source),'second');
  assert.notEqual(a.material,b.material);
  scene.add(first,second,a,b);
  const controller=createDayNightController(scene,{},()=>new THREE.Texture(),false,false,opts);
  opts.set('first',true);
  controller.refreshFixtures();
  assert.equal(first.intensity,4);
  assert.equal(second.intensity,.04);
  assert.equal(a.material.emissiveIntensity,2.1);
  opts.set('first',false);
  controller.refreshFixtures();
  controller.setNight(true);
  controller.update(10);
  assert.equal(first.intensity,0);
  assert.equal(a.material.emissiveIntensity,0);
  assert.ok(second.intensity>3.99);
  assert.ok(b.material.emissiveIntensity>2.09);
  controller.dispose();
});

test('switching a baked lamp removes its own light field and keeps its neighbor', () => {
  const makeLamp = (id,x) => {
    const lamp=fixtureLight(cycleLight(new THREE.PointLight('#ffd39b',0,1),0,4),id);
    lamp.position.set(x,1,15.4);
    return lamp;
  };
  const a=makeLamp('a',7.3),b=makeLamp('b',8.9);
  const volume=createLocalLightVolume([a,b]);
  const channels=volume.uniforms.houseLightPositive.value.image.data;
  const original=channels.slice();
  volume.excludeFixture('a',true);
  assert.notDeepEqual(channels,original);
  assert.ok(channels.some(value=>value>0));
  volume.excludeFixture('b',true);
  assert.ok(channels.every(value=>value===0));
  volume.excludeFixture('a',false);
  volume.excludeFixture('b',false);
  assert.deepEqual(channels,original);
  volume.dispose();
});
