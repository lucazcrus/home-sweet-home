import * as THREE from 'three';

type Lawn = readonly [left:number, right:number, back:number, front:number];

function seeded(seed: number) {
  return () => ((seed = Math.imul(seed, 1664525) + 1013904223 | 0) >>> 0) / 4294967296;
}

function geometry(positions: number[], indices: number[], colors?: number[]) {
  const mesh = new THREE.BufferGeometry();
  mesh.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  if (colors) mesh.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
  mesh.setIndex(indices);
  mesh.computeVertexNormals();
  return mesh;
}

export function lawnBlades(plots: readonly Lawn[], elevation: number, density: number, seed: number) {
  const random = seeded(seed);
  const g = geometry([-.005,0,0,.005,0,0,-.004,.029,.005,.004,.03,.006,.006,.055,.019],
    [0,1,2,1,3,2,2,3,4], [.53,.51,.39,.57,.55,.43,.83,.83,.70,.90,.87,.76,1,1,.87]);
  const count = plots.reduce((sum, [a,b,c,d]) => sum + Math.ceil((b-a)*(d-c)*density), 0);
  const grass = new THREE.InstancedMesh(g, new THREE.MeshStandardMaterial({ color: '#fff', side: THREE.DoubleSide,
    vertexColors: true, roughness: .94 }), count);
  const transform = new THREE.Object3D();
  const color = new THREE.Color();
  let index = 0;
  for (const [a,b,c,d] of plots) {
    const samples = Math.ceil((b-a)*(d-c)*density);
    for (let i = 0; i < samples; i++) {
      const x = THREE.MathUtils.lerp(a+.024,b-.024,random());
      const z = THREE.MathUtils.lerp(c+.024,d-.024,random());
      const patch = Math.sin(x*1.9 + Math.cos(z*.66))*Math.cos(z*1.25) * .5 + .5;
      if (random() < .16 * patch) continue;
      transform.position.set(x,elevation,z);
      transform.rotation.y = random()*Math.PI*2;
      transform.scale.set(.48+random()*.68,.40+random()*.62+patch*.26,.5+random()*.76);
      transform.updateMatrix();
      grass.setMatrixAt(index,transform.matrix);
      color.setHSL(.20+patch*.064+random()*.043,.28+random()*.24,.19+random()*.12+patch*.04,THREE.SRGBColorSpace);
      grass.setColorAt(index++,color);
    }
  }
  grass.count = index;
  grass.name = 'Bent turf blades with mixed species and wear';
  grass.receiveShadow = true;
  return grass;
}

export function perimeterPlants() {
  const random = seeded(72145), root = new THREE.Group(), transform = new THREE.Object3D(), color = new THREE.Color();
  root.name = 'Branched trees and low shrubs';
  root.userData.windProfile = 'perimeter';
  root.userData.batchBoundary = true;
  const bark = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: .97 });
  const leaf = geometry([0,0,-.52,-.32,.0,-.15,-.27,.01,.22,0,.005,.56,.27,.01,.22,.32,0,-.15,0,.095,0],
    [0,1,6,1,2,6,2,3,6,3,4,6,4,5,6,5,0,6],
    [.75,.79,.62,.79,.84,.70,.91,.92,.76,1,1,.88,.8,.86,.67,.71,.78,.61,.95,.99,.81]);
  const leaves = new THREE.InstancedMesh(leaf, new THREE.MeshPhysicalMaterial({ color: '#fff', vertexColors: true,
    side: THREE.DoubleSide, roughness: .72, clearcoat: .09, clearcoatRoughness: .54 }), 11000);
  leaves.name = 'Individually folded canopy leaves';
  let index = 0;

  function cluster(center: THREE.Vector3, width: number, height: number, count: number, t: number) {
    for (let i = 0; i < count; i++) {
      const bearing = random()*Math.PI*2, rise = random()*2-1, spread = Math.cbrt(random());
      const ring = Math.sqrt(1-rise*rise)*spread;
      transform.position.set(center.x+Math.cos(bearing)*ring*width,center.y+rise*spread*height,center.z+Math.sin(bearing)*ring*width*.79);
      const s = .073+random()*.086;
      transform.scale.set(s*(.72+t*.27),s,s*(.86+random()*.38));
      transform.rotation.set((random()-.5)*1.8,bearing,(random()-.5)*1.5);
      transform.updateMatrix();
      leaves.setMatrixAt(index,transform.matrix);
      color.setHSL(.184+t*.031+random()*.07,.33+random()*.23,.235+random()*.15+rise*.037,THREE.SRGBColorSpace);
      leaves.setColorAt(index++,color);
    }
  }

  function branch(from: THREE.Vector3, to: THREE.Vector3, base: number, tip: number) {
    const direction = to.clone().sub(from);
    const cylinder = new THREE.CylinderGeometry(tip,base,direction.length(),9,3);
    const colors = [];
    const points = cylinder.getAttribute('position');
    for (let i = 0; i < points.count; i++) {
      const angle = Math.atan2(points.getZ(i),points.getX(i));
      const ridge = .94+Math.sin(angle*4)*.086+Math.cos(angle*7)*.037;
      points.setX(i,points.getX(i)*ridge);
      points.setZ(i,points.getZ(i)*ridge);
      color.setHSL(.085+random()*.052,.24+random()*.16,.22+ridge*.062+random()*.11,THREE.SRGBColorSpace);
      colors.push(color.r,color.g,color.b);
    }
    cylinder.setAttribute('color',new THREE.Float32BufferAttribute(colors,3));
    cylinder.computeVertexNormals();
    const mesh = new THREE.Mesh(cylinder,bark);
    mesh.name = 'Tapered bark and branch junction';
    mesh.position.copy(from).add(to).multiplyScalar(.5);
    mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),direction.normalize());
    mesh.castShadow = mesh.receiveShadow = true;
    root.add(mesh);
  }

  for (const [x,z,h] of [[-1.17,-.98,2.65],[11.20,2.08,2.22],[11.15,22.01,2.53]]) {
    const base = new THREE.Vector3(x,-.04,z), elbow = new THREE.Vector3(x-.045,h*.40,z+.07);
    const top = new THREE.Vector3(x+.10,h*.78,z-.07);
    branch(base,elbow,.082,.054);
    branch(elbow,top,.056,.010);
    for (let i = 0; i < 8; i++) {
      const angle = i*2.399+random()*.32, t = i/8;
      const start = elbow.clone().lerp(top,t*.86);
      const reach = h*(.26-t*.132)*(.85+random()*.25);
      const mid = start.clone().add(new THREE.Vector3(Math.cos(angle)*reach*.51,h*.12,Math.sin(angle)*reach*.43));
      const end = new THREE.Vector3(x+Math.cos(angle)*reach,h*(.60+t*.33),z+Math.sin(angle)*reach*.82);
      branch(start,mid,.029-t*.013,.015);
      branch(mid,end,.015,.004);
      for (const side of [-1,1]) {
        const a = angle+side*.92;
        const fork = end.clone().add(new THREE.Vector3(Math.cos(a)*h*.105,h*.045,Math.sin(a)*h*.085));
        branch(mid.clone().lerp(end,.48),fork,.010,.003);
        cluster(fork,h*(.108-t*.025),h*.078,124,t);
      }
    }
    cluster(top.clone().add(new THREE.Vector3(0,h*.12,0)),h*.20,h*.125,340,.86);
  }
  for (const [x,z,s] of [[-1.38,23.25,.40],[-.74,23.85,.48],[11.3,23.10,.56],[11.68,23.61,.38],
    [10.90,18.5,.40],[11.66,15.4,.55],[10.93,14.81,.37],[-1.58,4.02,.50],[-1.13,4.72,.33],
    [-1.50,8.88,.47],[11.06,-1.31,.46],[10.45,-1.44,.34],[1.48,-1.41,.42],[2.26,-1.52,.49]]) {
    for (let i=0;i<4;i++) {
      const angle = i*2.399+random();
      cluster(new THREE.Vector3(x+Math.cos(angle)*s*.34,s*(.52+i*.14)-.045,z+Math.sin(angle)*s*.30),s*.69,s*.38,65,.12);
    }
  }
  leaves.count = index;
  leaves.castShadow = leaves.receiveShadow = true;
  root.add(leaves);
  return root;
}
