import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
import {fitCameraToBounds,modelViewBounds} from '../src/camera-fit.ts';

test('fit keeps the full house on screen for wide, narrow and overhead views',()=>{
  const bounds=new THREE.Box3(new THREE.Vector3(-.5,-1.3,0),new THREE.Vector3(10.5,5.2,25.5));
  for(const aspect of [.5,1,2.1])for(const overhead of [false,true]){
    const camera=new THREE.PerspectiveCamera(42,aspect,.1,150);if(overhead)camera.up.set(0,0,-1);
    const {distance}=fitCameraToBounds(camera,bounds,overhead?new THREE.Vector3(0,1,0):new THREE.Vector3(19,26,22));
    assert.ok(Number.isFinite(distance));
    for(const x of [bounds.min.x,bounds.max.x])for(const y of [bounds.min.y,bounds.max.y])for(const z of [bounds.min.z,bounds.max.z]){
      const point=new THREE.Vector3(x,y,z).project(camera);
      assert.ok(Math.abs(point.x)<1&&Math.abs(point.y)<1&&point.z>-1&&point.z<1);
    }
  }
});
test('fit bounds include rotated furniture and convert plan coordinates to render coordinates',()=>{
  const bounds=modelViewBounds([{x:5,y:12,z:1,sx:4,sy:1,sz:2,rotation:90}]);
  assert.ok(bounds.min.x<4.5&&bounds.max.x>5.5);assert.ok(bounds.min.z<10&&bounds.max.z>14);
  assert.ok(bounds.min.y<0&&bounds.max.y>2);
});

test('the overview fits the site and balances its perspective across the window',()=>{
  const bounds=new THREE.Box3(new THREE.Vector3(-2.36,-1.42,-2.35),new THREE.Vector3(12.36,5.21,27.15));
  const camera=new THREE.PerspectiveCamera(42,1.88,.1,150),direction=new THREE.Vector3(29,23.7,16);
  const conservative=fitCameraToBounds(camera,bounds,direction,1.07);
  const fitted=fitCameraToBounds(camera,bounds,direction,1.07,true);
  const projected=new THREE.Box3();
  for(const x of [bounds.min.x,bounds.max.x])for(const y of [bounds.min.y,bounds.max.y])for(const z of [bounds.min.z,bounds.max.z]){
    projected.expandByPoint(new THREE.Vector3(x,y,z).project(camera));
  }
  assert.ok(fitted.distance<conservative.distance*.85);
  assert.ok(projected.min.x>-1&&projected.max.x<1);
  assert.ok(projected.min.y>-1&&projected.max.y<1);
  assert.ok(Math.abs(projected.min.y+projected.max.y)<.02);
});
