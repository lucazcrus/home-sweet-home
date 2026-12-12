import { writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { Group, MeshStandardMaterial, Scene } from 'three';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import { addReferenceScenes } from '../../src/reference-scenes';
import { createOfficeDoor } from '../../src/office-door';
import { officeFurnitureDimensions } from '../../src/office-assets';
import { colors } from '../../src/scene-assets';

Object.defineProperty(globalThis, 'FileReader', {
  value: class {
    result: ArrayBuffer | null = null;
    onloadend?: () => void;
    async readAsArrayBuffer(blob: Blob) {
      this.result = await blob.arrayBuffer();
      this.onloadend?.();
    }
  },
});
// The generator also constructs artworks in other rooms; those meshes are not exported.
Object.defineProperty(globalThis, 'document', {
  value: { createElement: () => ({
    getContext: () => ({ beginPath(){}, ellipse(){}, arc(){}, fillRect(){}, fill(){} }),
  }) },
});
const materials = Object.fromEntries(Object.entries(colors).map(([name,color]) =>
  [name,new MeshStandardMaterial({ color,name,roughness:.6 })]));
const { sageFittings, oakFittings } = addReferenceScenes(new Scene(),materials).officeFittings;
const { frame, leaf } = createOfficeDoor(materials,false);
const source = new Group();
source.name = 'Office reference parts';
for (const [key,group] of [
  ['office-sage',sageFittings],['office-shelves',oakFittings],
  ['office-door-frame',frame],['office-door-leaf',leaf],
] as const) {
  const part = group.clone(true);
  part.name = key;
  source.add(part);
}
const out = process.argv[2];
const glb = await new GLTFExporter().parseAsync(source,{binary:true});
await writeFile(join(out,'joinery.glb'),new Uint8Array(glb as ArrayBuffer));
await writeFile(join(out,'dimensions.json'),JSON.stringify(officeFurnitureDimensions()));
