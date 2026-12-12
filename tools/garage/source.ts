import { writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { Group, Mesh } from 'three';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import { CAR_DIMENSIONS, createCar } from '../../src/cars';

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

const out = process.argv[2];
await writeFile(join(out, 'dimensions.json'), JSON.stringify(CAR_DIMENSIONS));
for (const kind of ['tiggo', 'volvo'] as const) {
  const guide = new Group();
  guide.name = `${kind} original · guide`;
  const car = createCar(kind, process.argv.includes('--complete'));
  car.traverse(object => {
    if (object instanceof Mesh && [
      'Para-choque dianteiro esculpido', 'Capô e ombros moldados', 'Para-brisa curvo',
      'Carroceria com recortes dos paralamas', 'Cabine afilada e teto', 'Painel frontal fechado EX30',
      'Emblema Chery', 'Iron mark Volvo', 'Placa neutra dianteira',
    ].includes(object.name)) guide.add(object.clone());
  });
  if (process.argv.includes('--complete')) {
    const retained = new Group();
    retained.name = `${kind} cabin and front equipment`;
    const keep = /^(Cabine afilada|Colunas (com|·)|Coluna (dianteira|traseira)|Vidro lateral|Guarnição|Pilar B|Para-brisa|Vigia traseiro|Teto panorâmico|Limpador de para-brisa|Base do retrovisor|Capa do retrovisor|Espelho do retrovisor|Pisca do retrovisor|Banco e encosto|Almofada do assento|Aba lateral|Haste do apoio|Apoio de cabeça|Console central|Grelha de ventilação|Lâmina do difusor|Painel e console|Volante|Centro do volante|Tela central|Óptica trapezoidal|LED inferior|Projetor do farol|Lente interna|Entrada lateral do para|DRL horizontal|Friso cromado do DRL|Protetor inferior|Relevo do protetor|Emblema Chery|Símbolo Chery|Painel frontal fechado|Iron mark|Faixa diagonal Volvo|Seta do emblema Volvo|Centro do emblema Volvo|Porta-placa dianteiro|Placa neutra dianteira)/;
    const names = new Map();
    car.traverse(object => {
      if (!(object instanceof Mesh) || !keep.test(object.name) || Array.isArray(object.material)) return;
      const copy = object.clone();
      const material = object.material;
      if (!names.has(material)) {
        const named = material.clone();
        const paint = 'isMeshPhysicalMaterial' in material && material.color.getHexString() === (kind === 'volvo' ? '5898bf' : '090e13');
        named.name = paint ? 'Body paint reference' : material.transparent ? 'Glazing' : 'Cabin and trim';
        names.set(material, named);
      }
      copy.material = names.get(material);
      retained.add(copy);
    });
    const glb = await new GLTFExporter().parseAsync(retained, { binary: true });
    await writeFile(join(out, `${kind}-retained.glb`), new Uint8Array(glb as ArrayBuffer));
    continue;
  }
  const glb = await new GLTFExporter().parseAsync(guide, { binary: true });
  await writeFile(join(out, `${kind}-guide.glb`), new Uint8Array(glb as ArrayBuffer));
}
