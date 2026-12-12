import * as THREE from 'three';
import architecture from './architecture.json';
import { lawnBlades, perimeterPlants } from './landscape';

export const lotBounds = new THREE.Box3(
  new THREE.Vector3(-2.36, -.55, -2.35),
  new THREE.Vector3(12.36, 2.9, 27.15),
);

type Materials = Record<string, THREE.MeshStandardMaterial>;

export function createHouseLot(materials: Materials) {
  const lot = new THREE.Group();
  lot.name = 'Terrain, sidewalk and perimeter fence';
  const x0 = lotBounds.min.x, x1 = lotBounds.max.x, z0 = lotBounds.min.z, z1 = lotBounds.max.z;
  const finish = (color: string, roughness = .86, metalness = 0) =>
    new THREE.MeshStandardMaterial({ color, roughness, metalness });
  const edge = finish('#5c5d52'), soil = finish('#645743'), rail = finish('#36433d', .58, .28);
  const concrete = materials.paver.clone();
  concrete.color.set('#d6d3c4');
  const turf = materials.grass.clone();
  turf.color.set('#687e4e');
  const box = (name: string, x: number, y: number, z: number, w: number, h: number, d: number, material: THREE.Material) => {
    const geometry = new THREE.BoxGeometry(w, h, d);
    const vertices = geometry.attributes.position, normal = geometry.attributes.normal, uv = geometry.attributes.uv;
    for (let i = 0; i < uv.count; i++) {
      const u = Math.abs(normal.getX(i)) > .5 ? vertices.getZ(i) + z : vertices.getX(i) + x;
      const v = Math.abs(normal.getY(i)) > .5 ? vertices.getZ(i) + z : vertices.getY(i) + y;
      uv.setXY(i, u, v);
    }
    geometry.userData.surfaceUVs = true;
    const mesh = new THREE.Mesh(geometry, material);
    mesh.name = name;
    mesh.position.set(x, y, z);
    mesh.receiveShadow = true;
    lot.add(mesh);
    return mesh;
  };
  const slab = new THREE.Shape().moveTo(x0,-z0).lineTo(x1,-z0).lineTo(x1,-z1).lineTo(x0,-z1).closePath();
  const p = architecture.pool;
  slab.holes.push(new THREE.Path().moveTo(p.x1,-p.z1).lineTo(p.x2,-p.z1)
    .lineTo(p.x2,-p.z2).lineTo(p.x1,-p.z2).closePath());
  const plinth = new THREE.Mesh(new THREE.ExtrudeGeometry(slab, { depth:.27, bevelEnabled:false }), edge);
  plinth.name = 'Finite terrain base with pool cutout';
  plinth.rotation.x = -Math.PI / 2;
  plinth.position.y = -.55;
  plinth.castShadow = plinth.receiveShadow = true;
  const ground = new THREE.Shape().moveTo(-46,-60).lineTo(56,-60).lineTo(56,36).lineTo(-46,36).closePath();
  ground.holes.push(slab.holes[0]);
  const shadow = new THREE.Mesh(new THREE.ShapeGeometry(ground),new THREE.ShadowMaterial({opacity:.22,depthWrite:false}));
  shadow.name = 'Soft presentation shadow under the terrain';
  shadow.rotation.x = -Math.PI/2;
  shadow.position.y = -.558;
  shadow.receiveShadow = true;
  lot.add(plinth,shadow);

  const lawn = [
    [x0,0,z0,24.5], [10,x1,z0,24.5], [0,10,z0,0], [x0,x1,24.5,25.48],
  ] as const;
  for (const [a,b,c,d] of lawn) box('Lawn around the existing property', (a+b)/2, -.157, (c+d)/2, b-a, .246, d-c, turf);

  // A continuous sidewalk crosses the front, with separate driveway and pedestrian aprons.
  box('Sidewalk bedding', 5, -.152, 26.28, x1-x0, .25, 1.68, soil);
  const curb = box('Street-side curb', 5, -.096, 27.085, x1-x0, .16, .13, concrete);
  curb.castShadow = true;
  for (const [a,b] of [[x0,.13],[.13,4.39],[4.39,4.60],[4.60,6.47],[6.47,x1]]) {
    const count = Math.ceil((b-a)/.86), tile = (b-a)/count;
    for (let i = 0; i < count; i++) {
      box('Sidewalk concrete panel', a+tile*(i+.5), -.026, 26.24, tile-.014, .048, 1.48, concrete);
    }
  }
  for (const [a,b] of [[.13,4.39],[4.60,6.47]]) {
    box('Entrance crossing to sidewalk', (a+b)/2,-.017,24.99,b-a,.058,.98,concrete);
  }

  const fenceX0 = x0+.18, fenceX1 = x1-.18, fenceBack = z0+.17, fenceFront = 24.98;
  const fenceSegments = [
    [fenceX0,fenceBack,fenceX1,fenceBack],
    [fenceX0,fenceBack,fenceX0,fenceFront],
    [fenceX1,fenceBack,fenceX1,fenceFront],
    [fenceX0,fenceFront,.13,fenceFront],
    [4.39,fenceFront,4.60,fenceFront],
    [6.47,fenceFront,fenceX1,fenceFront],
    // Open leaves sit beside the real paths, leaving both entries visible from the street.
    [.13,fenceFront,.13,22.85],
    [4.39,fenceFront,4.39,22.85],
    [6.47,fenceFront,6.47,23.11],
  ];
  const bars: { x:number; z:number; post:boolean }[] = [];
  for (const [ax,az,bx,bz] of fenceSegments) {
    const length = Math.hypot(bx-ax,bz-az);
    for (const y of [.21,.76]) {
      const beam = box('Fence horizontal rail',(ax+bx)/2,y,(az+bz)/2,length,.032,.037,rail);
      beam.rotation.y = -Math.atan2(bz-az,bx-ax);
      beam.castShadow = true;
    }
    const count = Math.max(1,Math.ceil(length/.155));
    for (let i = 0; i <= count; i++) {
      const x = THREE.MathUtils.lerp(ax,bx,i/count), z = THREE.MathUtils.lerp(az,bz,i/count);
      bars.push({ x,z,post:i===0||i===count||i%10===0 });
    }
  }
  const uprights = new THREE.InstancedMesh(new THREE.BoxGeometry(1,1,1), rail, bars.length);
  const dummy = new THREE.Object3D();
  bars.forEach(({x,z,post},i) => {
    dummy.position.set(x,post?.41:.44,z);
    dummy.scale.set(post?.064:.021,post?.95:.72,post?.064:.021);
    dummy.updateMatrix();
    uprights.setMatrixAt(i,dummy.matrix);
  });
  uprights.name = 'Instanced fence pickets and posts';
  uprights.castShadow = uprights.receiveShadow = true;
  lot.add(uprights);

  lot.add(lawnBlades([
    ...lawn.slice(0,3), [x0,.13,24.5,25.48], [4.39,4.60,24.5,25.48], [6.47,x1,24.5,25.48],
  ], -.034, 100, 13461), perimeterPlants());
  return lot;
}
