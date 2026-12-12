import * as THREE from 'three';
import { batchStaticMeshes } from './optimize-scene';

const profiles = {
  perimeter: { root: -.04, height: 2.65, bend: 1, flutter: .16 },
  palms: { root: 0, height: 2.45, bend: 1.10, flutter: .06 },
  garden: { root: .26, height: 1.55, bend: .64, flutter: .13 },
  low: { root: .06, height: 1.05, bend: .46, flutter: .10 },
  hanging: { root: 3.31, height: -.90, bend: .52, flutter: .11 },
} as const;

type Profile = keyof typeof profiles;

const landscapeProfiles = new Map<string, Profile>([
  ['Tronco de palmeira', 'palms'], ['Cicatriz do tronco', 'palms'],
  ['Raque curva da palmeira', 'palms'], ['Folíolos de palmeira', 'palms'],
  ['Tronco ramificado do jardim', 'garden'], ['Galho do jardim', 'garden'],
  ['Copa da árvore do jardim de inverno', 'garden'],
  ['Clorofito / bordadura', 'low'], ['Folhagem tropical da fachada', 'low'],
  ['Folhas de moréia no canteiro', 'low'], ['Folha tropical com nervura', 'low'], ['Caule tropical', 'low'],
  ['Jiboia na marquise', 'hanging'], ['Vegetação pendente da fachada', 'hanging'],
]);

const minWind = .25;
const maxDisplacement = .33;

function vertexBend({ root, height, bend, flutter }: typeof profiles[Profile]) {
  return /* glsl */`
    if (dot(houseWind, houseWind) > 0.0) {
      mat4 plantMatrix = modelMatrix;
      #ifdef USE_INSTANCING
        plantMatrix *= instanceMatrix;
      #endif
      vec3 plantPoint = (plantMatrix * vec4(transformed, 1.0)).xyz;
      float reach = clamp((plantPoint.y - (${root.toFixed(2)})) / (${height.toFixed(2)}), 0.0, 1.1);
      float phase = dot(plantPoint.xz, vec2(.91, -.64));
      float sway = .29 + .57 * sin(houseWindTime * 1.25 + phase) + .17 * sin(houseWindTime * 2.08 - phase * .6);
      float crossSway = .20 * sin(houseWindTime * 1.14 + phase + 1.4);
      sway += houseWindGust * (.45 + .55 * sin(houseWindTime * .66 - phase * .35));
      vec2 bent = (${bend.toFixed(2)} * reach * reach) * (houseWind * sway + vec2(-houseWind.y, houseWind.x) * crossSway);
      vec3 shift = vec3(bent.x, 0.0, bent.y);
      #ifdef USE_INSTANCING
        vec3 leafCenter = plantMatrix[3].xyz;
        float ripple = sin(houseWindTime * 4.2 + dot(leafCenter, vec3(13.0, 18.0, 11.0)));
        shift.y = ${flutter.toFixed(2)} * reach * length(houseWind) * ripple * smoothstep(-.5, .5, position.z);
      #else
        shift.y = -length(bent) * .12 * reach;
      #endif
      transformed += inverse(mat3(plantMatrix)) * shift;
    }
  `;
}

export function createTreeWind(root: THREE.Object3D) {
  const uniforms = {
    houseWind: { value: new THREE.Vector2() },
    houseWindTime: { value: 0 },
    houseWindGust: { value: 0 },
  };
  const installed = new WeakMap<THREE.Material, THREE.Material['onBeforeCompile']>();
  const prepared = new WeakSet<THREE.Group>();
  const margined = new WeakSet<THREE.Sphere>();
  const target = new THREE.Vector2();
  const worldBounds = new THREE.Sphere();
  let lastTime: number | undefined;
  let plants: THREE.Mesh[] = [];
  const shadowMaterials = new Map<Profile, { depth: THREE.MeshDepthMaterial; distance: THREE.MeshDistanceMaterial }>();

  function patch(material: THREE.Material, profile: Profile) {
    const previous = material.onBeforeCompile;
    if (installed.get(material) === previous) return;
    const programKey = material.customProgramCacheKey();
    const bend = vertexBend(profiles[profile]);
    const compile: THREE.Material['onBeforeCompile'] = (shader, renderer) => {
      previous.call(material, shader, renderer);
      Object.assign(shader.uniforms, uniforms);
      shader.vertexShader = `uniform vec2 houseWind; uniform float houseWindTime, houseWindGust;\n${shader.vertexShader}`;
      shader.vertexShader = shader.vertexShader.replace('#include <project_vertex>', `${bend}\n#include <project_vertex>`);
    };
    material.onBeforeCompile = compile;
    material.customProgramCacheKey = () => `${programKey}|house-tree-wind-${profile}`;
    material.needsUpdate = true;
    installed.set(material, compile);
  }

  function getShadows(profile: Profile) {
    const existing = shadowMaterials.get(profile);
    if (existing) return existing;
    const depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
    const distance = new THREE.MeshDistanceMaterial();
    patch(depth, profile);
    patch(distance, profile);
    const shadows = { depth, distance };
    shadowMaterials.set(profile, shadows);
    return shadows;
  }

  function prepare() {
    const groups = new Set<THREE.Group>();
    const byParent = new Map<THREE.Object3D, Map<Profile, THREE.Group>>();
    const movable: { mesh: THREE.Mesh; profile: Profile; parent: THREE.Object3D }[] = [];
    const materialUse = new Map<THREE.Material, number>();
    root.traverse(object => {
      if (object instanceof THREE.Group && object.userData.windProfile) groups.add(object);
      if (!(object instanceof THREE.Mesh)) return;
      for (const material of Array.isArray(object.material) ? object.material : [object.material]) {
        materialUse.set(material, (materialUse.get(material) ?? 0) + 1);
      }
      const profile = landscapeProfiles.get(object.name);
      if (profile && object.parent && !object.parent.userData.windProfile && !Array.isArray(object.material)) {
        movable.push({ mesh: object, profile, parent: object.parent });
      }
    });

    // Wind plants keep their own batches and their existing visibility parents.
    for (const { mesh, profile, parent } of movable) {
      let siblings = byParent.get(parent);
      if (!siblings) byParent.set(parent, siblings = new Map());
      let group = siblings.get(profile);
      if (!group) {
        group = new THREE.Group();
        group.name = `Vegetação animada · ${profile}`;
        group.userData.windProfile = profile;
        group.userData.batchBoundary = true;
        siblings.set(profile, group);
        groups.add(group);
        parent.add(group);
      }
      group.add(mesh);
    }

    for (const group of groups) {
      if (prepared.has(group)) continue;
      prepared.add(group);
      const sources = new Map<THREE.Material, number>();
      for (const mesh of group.children) {
        if (mesh instanceof THREE.Mesh && !Array.isArray(mesh.material)) {
          sources.set(mesh.material, (sources.get(mesh.material) ?? 0) + 1);
        }
      }
      batchStaticMeshes(group);
      const retained = new Set<THREE.Material>();
      const isolated = new Map<THREE.Material, THREE.Material>();
      for (const mesh of group.children) {
        if (!(mesh instanceof THREE.Mesh) || Array.isArray(mesh.material)) continue;
        const material = mesh.material;
        if ((materialUse.get(material) ?? 0) > (sources.get(material) ?? 0)) {
          if (!isolated.has(material)) isolated.set(material, material.clone());
          mesh.material = isolated.get(material)!;
        }
        retained.add(mesh.material);
      }
      for (const [material, count] of sources) {
        if (!retained.has(material) && materialUse.get(material) === count) material.dispose();
      }
    }
  }

  function install() {
    plants = [];
    root.traverse(object => {
      if (!(object instanceof THREE.Mesh) || Array.isArray(object.material)) return;
      const profile: Profile | undefined = object.parent?.userData.windProfile;
      if (!profile) return;
      patch(object.material, profile);
      const shadows = getShadows(profile);
      object.customDepthMaterial = shadows.depth;
      object.customDistanceMaterial = shadows.distance;
      const bounds = object instanceof THREE.InstancedMesh ? object : object.geometry;
      if (!bounds.boundingSphere) bounds.computeBoundingSphere();
      const sphere = bounds.boundingSphere!;
      if (!margined.has(sphere)) {
        sphere.radius += maxDisplacement;
        margined.add(sphere);
      }
      plants.push(object);
    });
  }

  function isVisible(frustum: THREE.Frustum) {
    return plants.some(plant => {
      for (let ancestor: THREE.Object3D | null = plant; ancestor; ancestor = ancestor.parent) {
        if (!ancestor.visible) return false;
      }
      const bounds = plant instanceof THREE.InstancedMesh ? plant.boundingSphere : plant.geometry.boundingSphere;
      worldBounds.copy(bounds!).applyMatrix4(plant.matrixWorld);
      if (!frustum.intersectsSphere(worldBounds)) return false;
      const material = plant.material as THREE.Material;
      const planes = material.clippingPlanes;
      if (!planes?.length) return true;
      const outside = (plane: THREE.Plane) => plane.distanceToPoint(worldBounds.center) < -worldBounds.radius;
      return !(material.clipIntersection ? planes.every(outside) : planes.some(outside));
    });
  }

  function reset() {
    const changed = uniforms.houseWind.value.lengthSq() > 0;
    uniforms.houseWind.value.set(0, 0);
    uniforms.houseWindGust.value = 0;
    lastTime = undefined;
    return changed;
  }

  function update(timeSeconds: number, speedKmh: number, directionDegrees: number, gustKmh = speedKmh) {
    const dt = lastTime === undefined ? 1 / 30 : Math.max(0, timeSeconds - lastTime);
    lastTime = timeSeconds;
    const eased = 1 - Math.exp(-1.65 * dt);
    const speed = Math.max(0, speedKmh);
    const gust = Math.max(0, gustKmh - speed);
    const effectiveSpeed = speed + gust * .22;
    const amplitude = effectiveSpeed > minWind ? Math.min(.175, effectiveSpeed * .0042) : 0;
    const direction = THREE.MathUtils.degToRad(directionDegrees);
    // Weather reports where the wind comes from. North is -Z, east is +X.
    target.set(-Math.sin(direction) * amplitude, Math.cos(direction) * amplitude);
    const wind = uniforms.houseWind.value;
    const wasMoving = wind.lengthSq() > 0;
    wind.lerp(target, eased);
    if (!amplitude && wind.lengthSq() < 1e-6) wind.set(0, 0);
    uniforms.houseWindGust.value = THREE.MathUtils.lerp(uniforms.houseWindGust.value, Math.min(.24, gust / 75), eased);
    uniforms.houseWindTime.value = timeSeconds;
    return wasMoving || amplitude > 0;
  }

  return {
    prepare, install, isVisible, reset, update,
    dispose() {
      for (const { depth, distance } of shadowMaterials.values()) {
        depth.dispose();
        distance.dispose();
      }
      shadowMaterials.clear();
      plants = [];
    },
  };
}
