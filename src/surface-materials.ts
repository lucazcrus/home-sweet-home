import * as THREE from 'three';

type SurfaceKind='wood'|'planks'|'plaster'|'stone'|'paving'|'tile'|'marble'|'fabric'|'rug'|'cane'|'grass'|'mosaic';
type Surface={kind:SurfaceKind;size:number;meters:number;roughness:number;bump:number};
const surfaces:Record<SurfaceKind,Surface>={
  wood:{kind:'wood',size:1024,meters:1.4,roughness:.54,bump:.0018},
  planks:{kind:'planks',size:1024,meters:1.4,roughness:.6,bump:.0018},
  plaster:{kind:'plaster',size:512,meters:.65,roughness:.9,bump:.0009},
  stone:{kind:'stone',size:1024,meters:1.2,roughness:.82,bump:.003},
  paving:{kind:'paving',size:512,meters:1,roughness:.86,bump:.002},
  tile:{kind:'tile',size:1024,meters:.9,roughness:.49,bump:.0012},
  marble:{kind:'marble',size:1024,meters:1.8,roughness:.31,bump:.00035},
  fabric:{kind:'fabric',size:1024,meters:.24,roughness:.94,bump:.0012},
  rug:{kind:'rug',size:512,meters:.32,roughness:.98,bump:.002},
  cane:{kind:'cane',size:512,meters:.14,roughness:.78,bump:.002},
  grass:{kind:'grass',size:512,meters:1.1,roughness:.98,bump:.005},
  mosaic:{kind:'mosaic',size:512,meters:.4,roughness:.36,bump:.0015}
};
const family:Record<string,SurfaceKind>={
  oak:'wood',wood:'wood',woodFloor:'planks',cabinet:'wood',deckWood:'wood',
  ceilingPlaster:'plaster',white:'plaster',warmWhite:'plaster',roof:'plaster',sage:'plaster',cabinetLight:'plaster',
  stone:'stone',facadeStone:'stone',concrete:'paving',paver:'paving',
  floor:'tile',tile:'tile',bath:'tile',counter:'marble',
  upholstery:'fabric',fabric:'fabric',linen:'fabric',terracotta:'fabric',lampshade:'fabric',roundRug:'rug',cane:'cane',grass:'grass',poolTile:'mosaic'
};
const tau=Math.PI*2;
const fract=(n:number)=>n-Math.floor(n);
const hash=(x:number,y:number)=>fract(Math.sin(x*127.1+y*311.7+74.7)*43758.5453);
/** Periodic noise keeps both color and relief seamless at texture boundaries. */
function periodicNoise(cells:number){
  const stride=cells+1,grid=new Float64Array(stride*stride);
  // The repeated row and column also cover samples on either texture edge.
  for(let y=0;y<stride;y++)for(let x=0;x<stride;x++)grid[y*stride+x]=hash(x%cells,y%cells);
  return (u:number,v:number)=>{
    const x=u*cells,y=v*cells,ix=Math.floor(x),iy=Math.floor(y),fx=x-ix,fy=y-iy;
    const sx=fx*fx*(3-2*fx),sy=fy*fy*(3-2*fy),i=iy*stride+ix;
    const top=THREE.MathUtils.lerp(grid[i],grid[i+1],sx);
    const bottom=THREE.MathUtils.lerp(grid[i+stride],grid[i+stride+1],sx);
    return THREE.MathUtils.lerp(top,bottom,sy);
  };
}
const baseNoise=periodicNoise(8),cloudNoise=periodicNoise(4),slubNoise=periodicNoise(32);
const turfNoise=periodicNoise(24),patchNoise=periodicNoise(6);

function createSurface(surface:Surface){
  const {kind,size,meters,roughness}=surface;
  const usesCloud=kind==='plaster'||kind==='stone'||kind==='paving'||kind==='tile'||kind==='marble'||kind==='grass';
  const color=new Uint8Array(size*size*4),detail=new Uint8Array(size*size*4);
  for(let y=0;y<size;y++)for(let x=0;x<size;x++){
    const u=x/size,v=y/size,n=usesCloud?baseNoise(u,v):0,fine=kind==='cane'?0:hash(x,y);
    const cloud=usesCloud?cloudNoise(u,v)*.65+n*.35:0;
    let shade=.98,height=.5+(fine-.5)*.08,rough=roughness+(n-.5)*.08;
    if(kind==='wood'||kind==='planks'){
      const warp=Math.sin(v*tau)*.9+Math.sin(v*tau*2)*.23;
      const grain=Math.sin(tau*(u*26)+warp*2+Math.sin(u*tau*3+v*tau)*.8);
      const growth=Math.sin(u*tau*6+Math.sin(v*tau)*1.5);
      const pores=Math.pow(Math.max(0,Math.sin(u*tau*192+warp*3)),14);
      shade=.92+growth*.035+grain*.024+(fine-.5)*.025-pores*.035;
      height=.5+grain*.10-pores*.15;rough=.52+growth*.04+pores*.08;
      if(kind==='planks'){
        const board=Math.floor(u*6),across=fract(u*6),length=fract(v+(board%2)*.5);
        const edge=Math.min(across,1-across,length,1-length);
        const joint=1-THREE.MathUtils.smoothstep(edge,0,.009);
        shade+=((hash(board,0)-.5)*.06)-joint*.18;height-=joint*.25;
      }
    }else if(kind==='fabric'||kind==='rug'){
      const threads=kind==='rug'?48:128;
      const a=u*threads,b=v*threads,slub=slubNoise(u,v);
      const over=(Math.floor(a)+Math.floor(b))%2===0;
      const warp=Math.sin(Math.PI*fract(a)),weft=Math.sin(Math.PI*fract(b));
      const weave=Math.max(warp*(over?1:.63),weft*(over?.63:1));
      shade=.86+weave*.12+(slub-.5)*.12+(fine-.5)*.027;
      height=.31+weave*.42+(slub-.5)*.13;rough=roughness-(weave-.5)*.075;
    }else if(kind==='cane'){
      const a=Math.abs(Math.sin((u+v)*tau*6)),b=Math.abs(Math.sin((u-v)*tau*6));
      const thread=Math.max(a,b),hole=a<.45&&b<.45;
      shade=hole?.43:.91+thread*.07;height=hole?.15:.5+thread*.23;rough=.8;
    }else if(kind==='marble'){
      const flow=u*3+Math.sin(v*tau)*.22+Math.sin(v*tau*2+u*tau)*.08;
      const vein=Math.pow(1-Math.abs(Math.sin(flow*tau)),20);
      shade=.98-vein*.17+(cloud-.5)*.035;height=.5+(fine-.5)*.025;rough=.30+vein*.075;
    }else if(kind==='tile'||kind==='mosaic'){
      const cells=kind==='mosaic'?5:1,tx=fract(u*cells),ty=fract(v*cells);
      const edge=Math.min(tx,ty,1-tx,1-ty),joint=kind==='mosaic'?.022:.0018;
      const grout=1-THREE.MathUtils.smoothstep(edge,joint,joint*2.5);
      const variation=kind==='mosaic'?hash(Math.floor(u*cells),Math.floor(v*cells))-.5:cloud-.5;
      shade=.98+variation*.09-grout*.16+(fine-.5)*.012;
      height=.6-grout*.32+(fine-.5)*.025;rough=roughness+grout*.36+variation*.04;
    }else if(kind==='grass'){
      const turfWarp=turfNoise(u,v),dampPatch=patchNoise(u,v);
      const flatBlade=Math.sin(tau*(u*103+v*19+turfWarp));
      const crossBlade=Math.sin(tau*(u*21-v*87+turfWarp));
      const blades=Math.pow(Math.max(0,flatBlade),5)*.66+Math.pow(Math.max(0,crossBlade),6)*.34;
      shade=.82+(cloud-.5)*.20+(dampPatch-.5)*.24+blades*.10+(fine-.5)*.065;
      height=.40+blades*.20+(turfWarp-.5)*.15;rough=.91+(1-blades)*.07;
    }else{
      const porous=kind==='stone'||kind==='paving',pore=porous&&fine>.975?.12:0;
      shade=.98+(cloud-.5)*(porous?.12:.025)+(fine-.5)*(porous?.045:.018)-pore;
      height=.5+(n-.5)*(porous?.25:.08)+(fine-.5)*.13-pore;
    }
    const i=(y*size+x)*4,albedo=Math.round(THREE.MathUtils.clamp(shade,0,1)*255);
    color[i]=color[i+1]=color[i+2]=albedo;color[i+3]=255;
    // StandardMaterial reads bump in R and roughness in G: one shared linear map.
    detail[i]=Math.round(THREE.MathUtils.clamp(height,0,1)*255);
    detail[i+1]=Math.round(THREE.MathUtils.clamp(rough,0,1)*255);detail[i+2]=0;detail[i+3]=255;
  }
  const texture=(data:Uint8Array<ArrayBuffer>,srgb=false)=>{
    const result=new THREE.DataTexture(data,size,size,THREE.RGBAFormat);
    result.colorSpace=srgb?THREE.SRGBColorSpace:THREE.NoColorSpace;
    result.wrapS=result.wrapT=THREE.RepeatWrapping;result.repeat.setScalar(1/meters);
    result.magFilter=THREE.LinearFilter;result.minFilter=THREE.LinearMipmapLinearFilter;result.generateMipmaps=true;result.anisotropy=8;result.needsUpdate=true;
    result.name=`${kind} · ${srgb?'color':'height + roughness'}`;return result;
  };
  return {map:texture(color,true),detail:texture(detail)};
}

/** Shared texture families: no network assets, per-object textures or displacement. */
export function createSurfaceLibrary(){
  const cache=new Map<SurfaceKind,ReturnType<typeof createSurface>>();
  return {apply(key:string,material:THREE.MeshStandardMaterial){
    const kind=family[key];if(!kind)return;
    const definition=surfaces[kind];let maps=cache.get(kind);if(!maps){maps=createSurface(definition);cache.set(kind,maps);}
    material.map=maps.map;material.bumpMap=maps.detail;material.roughnessMap=maps.detail;
    material.bumpScale=definition.bump;material.roughness=1;
    material.userData.physicalSurface=kind;
    if(kind==='fabric'||kind==='rug'){
      // Keep fibers matte while retaining the existing batching/light-volume path.
      material.envMapIntensity=.35;
    }
  }};
}

const scaleOf=(mesh:THREE.Mesh)=>new THREE.Vector3().setFromMatrixScale(mesh.matrixWorld);

/** Map surfaces in meters before batching; furniture no longer stretches one tile per face. */
export function applySurfaceUVs(mesh:THREE.Mesh){
  if(Array.isArray(mesh.material)||!mesh.material.userData.physicalSurface||mesh.geometry.userData.surfaceUVs)return;
  const geometry=mesh.geometry,position=geometry.getAttribute('position'),normal=geometry.getAttribute('normal'),uv=geometry.getAttribute('uv');
  if(!position||!normal||!uv)return;
  const box=geometry.type==='BoxGeometry'||geometry.type==='RoundedBoxGeometry';
  if(!box){
    if(!['CylinderGeometry','CircleGeometry','SphereGeometry','LatheGeometry'].includes(geometry.type))return;
    geometry.computeBoundingBox();const scale=scaleOf(mesh),size=geometry.boundingBox!.getSize(new THREE.Vector3()).multiply(scale);
    for(let i=0;i<position.count;i++){
      const cap=geometry.type==='CircleGeometry'||geometry.type==='CylinderGeometry'&&Math.abs(normal.getY(i))>.99;
      if(cap){
        uv.setXY(i,position.getX(i)*scale.x,geometry.type==='CircleGeometry'?position.getY(i)*scale.y:position.getZ(i)*scale.z);
      }else{
        // Preserve cylindrical/lathed wrapping, expressed as circumference and height.
        uv.setXY(i,uv.getX(i)*Math.PI*(size.x+size.z)/2,uv.getY(i)*size.y);
      }
    }
    uv.needsUpdate=true;geometry.userData.surfaceUVs=true;return;
  }
  const scale=scaleOf(mesh);
  geometry.computeBoundingBox();const size=geometry.boundingBox!.getSize(new THREE.Vector3()).multiply(scale);
  const timberAlongX=mesh.material.userData.physicalSurface==='wood'&&size.x>size.z;
  // RoundedBoxGeometry uses the BoxGeometry type. Its six faces retain contiguous vertices.
  const faces=geometry.index?[]:geometry.groups;
  const dominant=new THREE.Vector3();
  for(let i=0;i<position.count;i++){
    const face=faces.find(group=>i>=group.start&&i<group.start+group.count);
    const axis=face?Math.floor((face.materialIndex??0)/2):-1;
    dominant.set(Math.abs(normal.getX(i)),Math.abs(normal.getY(i)),Math.abs(normal.getZ(i)));
    const x=position.getX(i)*scale.x,y=position.getY(i)*scale.y,z=position.getZ(i)*scale.z;
    if(axis===1||(axis<0&&dominant.y>=dominant.x&&dominant.y>=dominant.z))uv.setXY(i,timberAlongX?z:x,timberAlongX?x:z);
    else if(axis===0||(axis<0&&dominant.x>=dominant.z))uv.setXY(i,z,y);
    else uv.setXY(i,x,y);
  }
  uv.needsUpdate=true;geometry.userData.surfaceUVs=true;
}
