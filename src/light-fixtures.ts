import * as THREE from 'three';

export function fixtureLight<T extends THREE.Light>(light: T, id: string): T {
  light.userData.fixtureId = id;
  return light;
}

export function fixtureSurface<T extends THREE.Mesh>(mesh: T, id: string): T {
  mesh.userData.fixtureId = id;
  // Interactive parts must survive static geometry batching as separate meshes.
  mesh.userData.dynamic = true;
  const materials = Array.isArray(mesh.material) ? mesh.material : [mesh.material];
  const assigned = materials.map(material => {
    if (!(material instanceof THREE.MeshStandardMaterial) ||
        (!material.userData.dayNightEmission && !material.emissive.getHex() && !material.emissiveMap)) return material;
    const diffuser = material.clone();
    diffuser.userData.fixtureId = id;
    diffuser.userData.dayNightEmission = true;
    return diffuser;
  });
  mesh.material = Array.isArray(mesh.material) ? assigned : assigned[0];
  return mesh;
}

/** Restore individual lenses when an approved GLB batches them by material. */
export function splitFixtureDiffusers(mesh: THREE.Mesh, idAt: (point: THREE.Vector3) => string) {
  const material = mesh.material;
  if (!(material instanceof THREE.MeshStandardMaterial)) return [];
  const geometry = mesh.geometry;
  const position = geometry.getAttribute('position');
  const index = geometry.index;
  const byFixture = new Map<string, number[]>();
  const center = new THREE.Vector3();
  mesh.updateWorldMatrix(true, false);
  for (let offset = 0; offset < (index?.count ?? position.count); offset += 3) {
    const a = index?.getX(offset) ?? offset;
    const b = index?.getX(offset + 1) ?? offset + 1;
    const c = index?.getX(offset + 2) ?? offset + 2;
    center.set((position.getX(a) + position.getX(b) + position.getX(c)) / 3,
      (position.getY(a) + position.getY(b) + position.getY(c)) / 3,
      (position.getZ(a) + position.getZ(b) + position.getZ(c)) / 3).applyMatrix4(mesh.matrixWorld);
    const id = idAt(center);
    const indices = byFixture.get(id) ?? [];
    indices.push(a, b, c);
    byFixture.set(id, indices);
  }
  if (byFixture.size === 1) {
    material.userData.dayNightEmission = true;
    fixtureSurface(mesh, byFixture.keys().next().value!);
    return [mesh.material as THREE.MeshStandardMaterial];
  }
  const materials: THREE.MeshStandardMaterial[] = [];
  const triangles: number[] = [];
  geometry.clearGroups();
  for (const [id, indices] of byFixture) {
    const lens = material.clone();
    lens.userData.fixtureId = id;
    lens.userData.dayNightEmission = true;
    geometry.addGroup(triangles.length, indices.length, materials.length);
    for (const index of indices) triangles.push(index);
    materials.push(lens);
  }
  geometry.setIndex(triangles);
  mesh.material = materials;
  return materials;
}

export function fixtureIntensity(cycle: {day: number; night: number}, amount: number, state?: boolean) {
  return state === undefined ? THREE.MathUtils.lerp(cycle.day, cycle.night, amount)
    : state ? Math.max(cycle.night, cycle.day) : 0;
}

export function fixtureAt(hits: readonly THREE.Intersection[], canPick: (hit: THREE.Intersection) => boolean) {
  for (const hit of hits) {
    if (!canPick(hit) || !(hit.object instanceof THREE.Mesh)) continue;
    const {material} = hit.object;
    const faceMaterial = Array.isArray(material) ? material[hit.face?.materialIndex ?? 0] : material;
    if (!faceMaterial?.visible || faceMaterial instanceof THREE.ShaderMaterial) continue;
    const id = faceMaterial.userData.fixtureId ?? hit.object.userData.fixtureId;
    if (typeof id === 'string') return id;
    if (!faceMaterial.transparent || faceMaterial.opacity > .3) return;
  }
}
