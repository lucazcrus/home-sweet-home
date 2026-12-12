import { writeFile } from 'node:fs/promises';
import { MeshStandardMaterial } from 'three';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import { colors, furnish } from '../../src/scene-assets';
import { createReferenceFurniture } from '../../src/reference-furniture';
import { batchStaticMeshes } from '../../src/optimize-scene';

const table = furnish([]).find(object => object.id === 'living-coffee');
if (!table) throw new Error('The living room coffee table is missing from the source model.');
const materials = Object.fromEntries(['oak', 'linen', 'candle'].map(name => {
  const material = new MeshStandardMaterial({ color: colors[name], name, roughness: .7 });
  if (name === 'oak') material.userData.physicalSurface = 'wood';
  if (name === 'candle') {
    material.emissive.set('#ffd090');
    material.emissiveIntensity = .2;
  }
  return [name, material];
}));

const source = createReferenceFurniture(table, materials);
if (!source) throw new Error('Could not build the source coffee table geometry.');
source.name = 'living-coffee';
batchStaticMeshes(source);

// The exporter needs FileReader even for an image-free binary export in Node.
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
const glb = await new GLTFExporter().parseAsync(source, { binary: true });
await writeFile(process.argv[2], new Uint8Array(glb as ArrayBuffer));
