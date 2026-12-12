import * as THREE from 'three';
import architecture from './architecture.json';
import { lotBounds } from './lot';
import { ROOMS } from './rooms';
import type { SceneObject } from './scene-assets';

export const WEATHER_LAYER = 1;
const rainCeiling = 7.8;
const dropCount = 1380;
const splashCount = 108;
const coverLimit = 16;
const quad = [-1, 0, 1, 0, -1, 1, -1, 1, 1, 0, 1, 1];
const weatherBounds = new THREE.Box3(
  new THREE.Vector3(lotBounds.min.x - 1.75, architecture.pool.water, lotBounds.min.z - 1.75),
  new THREE.Vector3(lotBounds.max.x + 1.75, rainCeiling + .65, lotBounds.max.z + 1.75),
);

function randomSequence() {
  let seed = 20071;
  return () => {
    seed = seed * 16807 % 2147483647;
    return seed / 2147483647;
  };
}

function particles(count: number, sample: () => [x: number, y: number, z: number], bounds: THREE.Box3) {
  const positions: number[] = [], corners: number[] = [], variations: number[] = [];
  const random = randomSequence();
  for (let i = 0; i < count; i++) {
    const center = sample(), variation = [random(), random(), random()];
    for (let corner = 0; corner < quad.length; corner += 2) {
      positions.push(...center);
      corners.push(quad[corner], quad[corner + 1]);
      variations.push(...variation);
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geometry.setAttribute('corner', new THREE.Float32BufferAttribute(corners, 2));
  geometry.setAttribute('variation', new THREE.Float32BufferAttribute(variations, 3));
  geometry.boundingBox = bounds.clone();
  geometry.boundingSphere = bounds.getBoundingSphere(new THREE.Sphere());
  return geometry;
}

function inside(x: number, z: number, area: { x1: number; x2: number; z1: number; z2: number }) {
  return x >= area.x1 && x <= area.x2 && z >= area.z1 && z <= area.z2;
}

/** Two GPU-driven particle batches over the lot, clipped by the house's roofs. */
export function createWeatherEffects(scene: THREE.Scene) {
  const random = randomSequence();
  const { min, max } = lotBounds, { pool, courtyard } = architecture;
  const bounds = weatherBounds.clone();
  const cover = Array.from({ length: coverLimit }, () => new THREE.Vector4());
  const coverOrientation = Array.from({ length: coverLimit }, () => new THREE.Vector3());
  const uniforms = {
    weatherTime: { value: 0 },
    rainStrength: { value: 0 },
    rainWind: { value: new THREE.Vector2() },
    cover: { value: cover },
    coverOrientation: { value: coverOrientation },
    coverCount: { value: 0 },
  };
  const dropGeometry = particles(dropCount, () => {
    const x = THREE.MathUtils.lerp(min.x, max.x, random());
    const z = THREE.MathUtils.lerp(min.z, max.z, random());
    const ground = inside(x, z, pool) ? pool.water : z < 24.5 ? .018 : .028;
    return [x, ground, z];
  }, bounds);
  const dropMaterial = new THREE.ShaderMaterial({
    name: 'Wind-driven rain',
    uniforms,
    transparent: true,
    depthWrite: false,
    side: THREE.DoubleSide,
    vertexShader: `
      attribute vec2 corner;
      attribute vec3 variation;
      uniform float weatherTime;
      uniform float rainStrength;
      uniform vec2 rainWind;
      uniform vec4 cover[${coverLimit}];
      uniform vec3 coverOrientation[${coverLimit}];
      uniform int coverCount;
      varying vec2 vCorner;
      varying float vOpacity;

      float sheltered(vec2 point, float height) {
        float blocked = 0.0;
        for (int i = 0; i < ${coverLimit}; i++) {
          if (i >= coverCount) break;
          vec2 offset = point - cover[i].xy;
          float c = coverOrientation[i].x;
          float s = coverOrientation[i].y;
          vec2 local = vec2(c * offset.x + s * offset.y, -s * offset.x + c * offset.y);
          vec2 edges = cover[i].zw - abs(local);
          if (min(edges.x, edges.y) >= 0.0 && height < coverOrientation[i].z) blocked = 1.0;
        }
        return blocked;
      }

      void main() {
        float speed = mix(.62, 1.18, variation.y);
        float phase = fract(variation.x + weatherTime * speed);
        float travel = (1.0 - phase) * (${rainCeiling} - position.y);
        vec2 sway = rainWind * .15 + vec2(variation.z - .5, variation.y - .8) * .065;
        vec3 head = position + vec3(-sway.x * travel, travel, -sway.y * travel);
        float lengthInMeters = mix(.19, .52, variation.z) * mix(.74, 1.18, rainStrength);
        vec3 tail = head + vec3(-sway.x, 1.0, -sway.y) * lengthInMeters;
        vec3 world = mix(head, tail, corner.y);
        vec3 viewPosition = (modelViewMatrix * vec4(world, 1.0)).xyz;
        vec3 viewDirection = mat3(modelViewMatrix) * (tail - head);
        vec2 across = normalize(vec2(-viewDirection.y, viewDirection.x) + vec2(.00001, 0.0));
        float halfWidth = mix(.012, .021, variation.y) * clamp(-viewPosition.z * .043, .55, 2.2);
        viewPosition.xy += across * (corner.x * halfWidth);
        gl_Position = projectionMatrix * vec4(viewPosition, 1.0);
        vCorner = corner;
        vOpacity = (1.0 - sheltered(world.xz, world.y))
          * smoothstep(0.0, .12, travel) * smoothstep(0.0, .12, phase)
          * smoothstep(.35, 1.4, -viewPosition.z) * (1.0 - smoothstep(34.0, 64.0, -viewPosition.z))
          * mix(.48, .95, variation.y);
      }
    `,
    fragmentShader: `
      uniform float rainStrength;
      varying vec2 vCorner;
      varying float vOpacity;
      void main() {
        float crossSection = 1.0 - smoothstep(.15, 1.0, abs(vCorner.x));
        float lengthFade = smoothstep(0.0, .10, vCorner.y) * (1.0 - smoothstep(.30, 1.0, vCorner.y));
        float alpha = vOpacity * crossSection * lengthFade * mix(.34, .68, rainStrength) * min(1.0, rainStrength * 2.6);
        gl_FragColor = vec4(.49, .65, .77, alpha);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }
    `,
  });
  const drops = new THREE.Mesh(dropGeometry, dropMaterial);
  drops.name = 'Rain over the property';
  drops.layers.set(WEATHER_LAYER);
  drops.renderOrder = 3;

  const splashGeometry = particles(splashCount, () => {
    const location = random();
    if (location < .60) {
      return [THREE.MathUtils.lerp(pool.x1 + .14, pool.x2 - .14, random()), pool.water + .008,
        THREE.MathUtils.lerp(pool.z1 + .14, pool.z2 - .14, random())];
    }
    return location < .84
      ? [THREE.MathUtils.lerp(pool.x2 + .3, courtyard.x2 - .4, random()), .064,
          THREE.MathUtils.lerp(courtyard.z1 + .5, courtyard.z2 - .55, random())]
      : [THREE.MathUtils.lerp(min.x + .14, max.x - .14, random()), .008,
          THREE.MathUtils.lerp(25.57, 26.92, random())];
  }, bounds);
  const splashMaterial = new THREE.ShaderMaterial({
    name: 'Rain impact ripples',
    uniforms,
    transparent: true,
    depthWrite: false,
    side: THREE.DoubleSide,
    vertexShader: `
      attribute vec2 corner;
      attribute vec3 variation;
      uniform float weatherTime;
      varying vec2 vDisc;
      varying float vPhase;
      void main() {
        vDisc = vec2(corner.x, corner.y * 2.0 - 1.0);
        vPhase = fract(variation.x + weatherTime * mix(.82, 1.72, variation.y));
        float radius = mix(.027, .13, vPhase) * mix(.55, 1.25, variation.z);
        vec3 world = position + vec3(vDisc.x * radius, 0.0, vDisc.y * radius);
        gl_Position = projectionMatrix * modelViewMatrix * vec4(world, 1.0);
      }
    `,
    fragmentShader: `
      uniform float rainStrength;
      varying vec2 vDisc;
      varying float vPhase;
      void main() {
        float ring = 1.0 - smoothstep(.055, .22, abs(length(vDisc) - .73));
        float contact = (1.0 - smoothstep(.0, .38, length(vDisc))) * (1.0 - smoothstep(.0, .22, vPhase));
        float alpha = (ring * .42 + contact * .64) * pow(1.0 - vPhase, 1.8) * rainStrength;
        gl_FragColor = vec4(.58, .73, .83, alpha);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }
    `,
  });
  const splashes = new THREE.Mesh(splashGeometry, splashMaterial);
  splashes.name = 'Rain ripples on the pool and pavement';
  splashes.layers.set(WEATHER_LAYER);
  splashes.renderOrder = 2;
  drops.visible = splashes.visible = false;
  scene.add(drops, splashes);

  function setShelters(objects: readonly SceneObject[]) {
    const slabs = objects.filter(object => !object.furniture && object.group.toLowerCase().includes('cobertura')
      && object.sx > .48 && object.sy > .48 && object.z > 1.8);
    const shelters = slabs.length ? slabs : ROOMS.filter(room => room.interior).map(({ bounds, height }) => ({
      x: (bounds.x1 + bounds.x2) / 2, y: (bounds.z1 + bounds.z2) / 2, z: height,
      sx: bounds.x2 - bounds.x1, sy: bounds.z2 - bounds.z1, sz: 0, rotation: 0,
    }));
    const count = Math.min(coverLimit, shelters.length);
    for (let i = 0; i < count; i++) {
      const slab = shelters[i];
      const angle = THREE.MathUtils.degToRad(slab.rotation ?? 0);
      cover[i].set(slab.x, slab.y, slab.sx / 2, slab.sy / 2);
      coverOrientation[i].set(Math.cos(angle), Math.sin(angle), slab.z + slab.sz / 2);
    }
    uniforms.coverCount.value = count;
  }
  setShelters([]);

  return {
    bounds,
    setShelters,
    update(
      timeSeconds: number, deltaSeconds: number, intensity: number,
      windX: number, windZ: number, enabled: boolean, reducedMotion = false,
    ) {
      const oldAmount = uniforms.rainStrength.value;
      const target = enabled ? THREE.MathUtils.clamp(intensity, 0, 1) : 0;
      const damped = enabled ? THREE.MathUtils.damp(oldAmount, target, 4.5, deltaSeconds) : 0;
      const amount = Math.abs(damped - target) < .002 ? target : damped;
      uniforms.rainStrength.value = amount;
      uniforms.weatherTime.value = reducedMotion ? 0 : timeSeconds;
      const wind = uniforms.rainWind.value;
      wind.set(THREE.MathUtils.damp(wind.x, THREE.MathUtils.clamp(windX, -1, 1), 2, deltaSeconds),
        THREE.MathUtils.damp(wind.y, THREE.MathUtils.clamp(windZ, -1, 1), 2, deltaSeconds));
      drops.visible = amount > .003;
      splashes.visible = drops.visible && !reducedMotion;
      const density = Math.sqrt(amount);
      dropGeometry.setDrawRange(0, Math.ceil(dropCount * density) * 6);
      splashGeometry.setDrawRange(0, Math.ceil(splashCount * density) * 6);
      return (drops.visible && !reducedMotion) || oldAmount !== amount;
    },
    dispose() {
      drops.removeFromParent();
      splashes.removeFromParent();
      dropGeometry.dispose();
      splashGeometry.dispose();
      dropMaterial.dispose();
      splashMaterial.dispose();
    },
  };
}
