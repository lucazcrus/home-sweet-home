import { writeFile } from 'node:fs/promises';
import { BoxGeometry, Group, Mesh, MeshStandardMaterial } from 'three';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import model from '../../public/casa-modelo.json';
import { addKitchenDetails } from '../../src/kitchen';
import { isKitchenBuiltIn, kitchenDetailMeshName, kitchenLayoutKey } from '../../src/kitchen-assets';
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
const materials = Object.fromEntries(Object.entries(colors).map(([name,color]) =>
  [name,new MeshStandardMaterial({color,name,roughness:.61})]));
const details = addKitchenDetails(new Group(),new Group(),materials).getObjectByName(kitchenDetailMeshName)!;
const source = new Group();
source.name = 'Kitchen fittings';
source.userData.layoutKey = kitchenLayoutKey(model.objects);
for (const object of details.children) source.add(object.clone(true));
for (const o of model.objects.filter(isKitchenBuiltIn)) {
  const part = new Mesh(new BoxGeometry(o.sx,o.sz,o.sy),materials[o.material]);
  part.name = o.name;
  part.position.set(o.x,o.z,o.y);
  source.add(part);
}
const glb = await new GLTFExporter().parseAsync(source,{binary:true});
await writeFile(process.argv[2],new Uint8Array(glb as ArrayBuffer));
