import * as THREE from 'three';
import type { SceneObject } from './scene-assets';

/** The model uses X/plan-Y/height-Z; the renderer uses X/height-Y/plan-Z. */
export function modelViewBounds(objects:SceneObject[]){
  const bounds=new THREE.Box3();
  for(const o of objects){
    const angle=(o.rotation||0)*Math.PI/180,c=Math.abs(Math.cos(angle)),s=Math.abs(Math.sin(angle));
    const halfX=(o.sx*c+o.sy*s)/2,halfZ=(o.sx*s+o.sy*c)/2;
    bounds.expandByPoint(new THREE.Vector3(o.x-halfX,o.z-o.sz/2,o.y-halfZ));
    bounds.expandByPoint(new THREE.Vector3(o.x+halfX,o.z+o.sz/2,o.y+halfZ));
  }
  if(bounds.isEmpty())bounds.set(new THREE.Vector3(0,0,0),new THREE.Vector3(10,5,25));
  return bounds.expandByVector(new THREE.Vector3(.4,.1,.65));
}

/** Fit all eight corners, including perspective depth and the viewport's aspect ratio. */
export function fitCameraToBounds(camera:THREE.PerspectiveCamera,bounds:THREE.Box3,direction:THREE.Vector3,margin=1.12,centerProjection=false){
  const target=bounds.getCenter(new THREE.Vector3()),back=direction.clone().normalize();
  if(back.lengthSq()===0)back.set(1,1,1).normalize();
  camera.position.copy(target).add(back);camera.lookAt(target);camera.updateMatrixWorld();
  const right=new THREE.Vector3().setFromMatrixColumn(camera.matrixWorld,0),up=new THREE.Vector3().setFromMatrixColumn(camera.matrixWorld,1);
  const tanY=Math.tan(THREE.MathUtils.degToRad(camera.fov/2))/camera.zoom,tanX=tanY*camera.aspect;
  if(centerProjection){
    const viewX=tanX/margin,viewY=tanY/margin;
    let left=-Infinity,rightEdge=Infinity,bottom=-Infinity,top=Infinity,distance=1;
    const relative=new THREE.Vector3();
    for(const x of [bounds.min.x,bounds.max.x])for(const y of [bounds.min.y,bounds.max.y])for(const z of [bounds.min.z,bounds.max.z]){
      relative.set(x,y,z).sub(target);
      const depth=relative.dot(back),screenX=relative.dot(right),screenY=relative.dot(up);
      // Intersect the constraints from opposite edges of the camera frustum.
      left=Math.max(left,screenX+depth*viewX);rightEdge=Math.min(rightEdge,screenX-depth*viewX);
      bottom=Math.max(bottom,screenY+depth*viewY);top=Math.min(top,screenY-depth*viewY);
      distance=Math.max(distance,depth+camera.near+.01);
    }
    distance=Math.max(distance,(left-rightEdge)/(2*viewX),(bottom-top)/(2*viewY));
    target.addScaledVector(right,(left+rightEdge)/2).addScaledVector(up,(bottom+top)/2);
    camera.position.copy(target).addScaledVector(back,distance);camera.lookAt(target);camera.updateMatrixWorld();
    return {target,distance};
  }
  const relative=new THREE.Vector3();let distance=1;
  for(const x of [bounds.min.x,bounds.max.x])for(const y of [bounds.min.y,bounds.max.y])for(const z of [bounds.min.z,bounds.max.z]){
    relative.set(x,y,z).sub(target);const depth=relative.dot(back);
    distance=Math.max(distance,depth+Math.abs(relative.dot(right))/tanX,depth+Math.abs(relative.dot(up))/tanY);
  }
  distance*=margin;camera.position.copy(target).addScaledVector(back,distance);camera.lookAt(target);camera.updateMatrixWorld();
  return {target,distance};
}
