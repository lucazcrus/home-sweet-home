import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';

/** Smooth duplicated vertices at UV seams after deforming a rounded object. */
function smoothNormals(geometry:THREE.BufferGeometry){
  geometry.computeVertexNormals();
  const p=geometry.getAttribute('position'),n=geometry.getAttribute('normal'),averages=new Map<string,THREE.Vector3>(),keys:string[]=[];
  for(let i=0;i<p.count;i++){
    const key=`${p.getX(i).toFixed(5)},${p.getY(i).toFixed(5)},${p.getZ(i).toFixed(5)}`;keys.push(key);
    const sum=averages.get(key)||new THREE.Vector3();sum.x+=n.getX(i);sum.y+=n.getY(i);sum.z+=n.getZ(i);averages.set(key,sum);
  }
  for(const sum of averages.values())sum.normalize();
  for(let i=0;i<p.count;i++){const sum=averages.get(keys[i])!;n.setXYZ(i,sum.x,sum.y,sum.z);}
  return geometry;
}

/** Soft upholstery has a domed face and small compression folds, rather than flat box faces. */
export function createCushionGeometry(width:number,height:number,depth:number,radius=.05){
  const geometry=new RoundedBoxGeometry(width,height,depth,5,Math.min(radius,width/3,height/3,depth/3));
  const p=geometry.getAttribute('position');
  for(let i=0;i<p.count;i++){
    const x=p.getX(i),y=p.getY(i),z=p.getZ(i),u=x/(width/2),v=z/(depth/2);
    const face=Math.max(0,y/(height/2)),soft=Math.max(0,1-u*u)*Math.max(0,1-v*v);
    const loft=Math.min(.012,height*.05)*soft*face;
    const folds=Math.sin(u*17+v*5)*Math.exp(-Math.pow((Math.abs(v)-.84)/.15,2))*Math.max(0,1-u*u)*.0018;
    p.setY(i,y+loft+folds*face);
  }
  geometry.userData.upholstery=true;return smoothNormals(geometry);
}

/** Hanging fabric follows the cushion, rolls over the edge and falls under gravity. */
export function createDrapedTextile(width:number,length:number,drop:number){
  const positions:number[]=[],uvs:number[]=[],indices:number[]=[],nx=24,nz=48;
  for(let j=0;j<=nz;j++)for(let i=0;i<=nx;i++){
    const u=i/nx,v=j/nz,x=(u-.5)*width,fall=THREE.MathUtils.smoothstep(v,.64,1);
    const folds=Math.sin(u*Math.PI*12+Math.sin(v*4)*.6)*(.004+fall*.007);
    const y=folds-drop*fall+(1-fall)*.006*Math.sin(v*Math.PI);
    const z=-v*length+fall*length*.16;
    positions.push(x,y,z);uvs.push(x,v*length);
  }
  for(let j=0;j<nz;j++)for(let i=0;i<nx;i++){const a=j*(nx+1)+i;indices.push(a,a+1,a+nx+1,a+1,a+nx+2,a+nx+1);}
  const geometry=new THREE.BufferGeometry();geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));geometry.setAttribute('uv',new THREE.Float32BufferAttribute(uvs,2));geometry.setIndex(indices);geometry.computeVertexNormals();geometry.userData.surfaceUVs=true;
  return geometry;
}

/** Interlaced ribbons leave actual openings and undulate over/under at every crossing. */
export function createWovenPanel(width:number,height:number){
  const positions:number[]=[],uvs:number[]=[],indices:number[]=[],spacing=.012,ribbon=.0035;
  const ribbonStrip=(horizontal:boolean,offset:number,index:number)=>{
    const length=horizontal?width:height,segments=Math.ceil(length/spacing)*4,start=positions.length/3;
    for(let step=0;step<=segments;step++){
      const t=step/segments,along=-length/2+t*length;
      const weave=Math.cos((along+length/2)/spacing*Math.PI+index*Math.PI)*.0011*(horizontal?1:-1);
      for(const side of [-1,1]){
        const x=horizontal?along:offset+side*ribbon/2,y=horizontal?offset+side*ribbon/2:along;
        positions.push(x,y,weave);uvs.push(x,y);
      }
    }
    for(let step=0;step<segments;step++){const a=start+step*2;indices.push(a,a+1,a+2,a+1,a+3,a+2);}
  };
  for(let i=0;i<=Math.floor(height/spacing);i++)ribbonStrip(true,-height/2+i*spacing,i);
  for(let i=0;i<=Math.floor(width/spacing);i++)ribbonStrip(false,-width/2+i*spacing,i);
  const geometry=new THREE.BufferGeometry();geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));geometry.setAttribute('uv',new THREE.Float32BufferAttribute(uvs,2));geometry.setIndex(indices);geometry.computeVertexNormals();geometry.userData.surfaceUVs=true;return geometry;
}
