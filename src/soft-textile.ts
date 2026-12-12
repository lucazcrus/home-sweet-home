import * as THREE from 'three';

const finishNames = /linen|boucl[eé]|fabric|loop-pile|woven throw/i;
const radius = .22;
const settleTime = .88;

export function textileMaterial(material: THREE.Material) {
  return ['fabric', 'rug'].includes(material.userData.physicalSurface) || finishNames.test(material.name);
}

export function fabricDeflection(seconds: number) {
  if (seconds <= 0 || seconds >= settleTime) return 0;
  return .032 * Math.exp(-6.6 * seconds) * Math.sin(16 * seconds);
}

/** A local press on the sewn mesh. The spring settles back to the authored geometry. */
export class TextilePress {
  readonly mesh: THREE.Mesh;
  private readonly started: number;
  private readonly vertices: Array<{ index: number; rest: THREE.Vector3; normal: THREE.Vector3;
    weight: number; slope: THREE.Vector3 }> = [];
  private readonly positions: THREE.BufferAttribute;
  private readonly normals: THREE.BufferAttribute;
  private readonly direction: THREE.Vector3;
  private readonly adjusted = new THREE.Vector3();

  constructor(mesh: THREE.Mesh, intersection: THREE.Intersection, started: number) {
    this.mesh = mesh;
    this.started = started;
    this.positions = mesh.geometry.getAttribute('position') as THREE.BufferAttribute;
    this.normals = mesh.geometry.getAttribute('normal') as THREE.BufferAttribute;
    this.direction = intersection.face!.normal.clone();
    const contact = mesh.worldToLocal(intersection.point.clone());
    const delta = new THREE.Vector3();
    for (let i = 0; i < this.positions.count; i++) {
      delta.fromBufferAttribute(this.positions, i).sub(contact);
      const depth = delta.dot(this.direction);
      if (Math.abs(depth) > .095 || delta.lengthSq() >= radius ** 2) continue;
      const normal = new THREE.Vector3().fromBufferAttribute(this.normals, i);
      const alignment = normal.dot(this.direction);
      if (alignment < .18) continue;
      const edge = 1 - delta.lengthSq() / radius ** 2;
      const falloff = Math.min(1, alignment * 1.3);
      const slope = delta.clone().addScaledVector(this.direction, -depth)
        .multiplyScalar(-4 * edge * falloff / radius ** 2);
      this.vertices.push({ index: i, rest: new THREE.Vector3().fromBufferAttribute(this.positions, i),
        normal, weight: edge * edge * falloff, slope });
    }
  }

  private deform(distance: number) {
    for (const { index, rest, normal, weight, slope } of this.vertices) {
      const point = this.adjusted.copy(rest).addScaledVector(this.direction, -distance * weight);
      this.positions.setXYZ(index, point.x, point.y, point.z);
      const bent = this.adjusted.copy(normal).addScaledVector(slope, distance).normalize();
      this.normals.setXYZ(index, bent.x, bent.y, bent.z);
    }
    this.positions.needsUpdate = this.normals.needsUpdate = true;
  }

  update(now: number) {
    const elapsed = (now - this.started) / 1000;
    this.deform(fabricDeflection(elapsed));
    return elapsed < settleTime;
  }

  reset() { this.deform(0); }
}
