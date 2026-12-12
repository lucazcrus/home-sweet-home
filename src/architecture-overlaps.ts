import type { SceneObject } from './scene-assets.ts';

type Bounds = readonly [left: number, right: number, back: number, front: number, bottom: number, top: number];
type OriginalBox = { name: string; group: string; material: string; bounds: Bounds };

const floors = 'Pisos';
const roof = 'Cobertura';
const ceilings = 'Forros internos';
const patioWalls = 'Paredes do pátio';
const facade = 'Fachada';
const tolerance = 1e-6;

// The preexisting boxes are explicit so independently authored or edited parts keep their geometry.
const joints: { material: string; group: string; retained: [string, Bounds]; trimmed: [string, Bounds][] }[] = [
  { material: 'woodFloor', group: floors, retained: ['Piso da circulação', [5.70, 6.80, 3.55, 9.27, -.025, .055]], trimmed: [
    ['Piso da ala íntima junto ao fundo', [6.65, 9.85, 3.55, 4.55, -.025, .055]],
    ['Piso dos quartos laterais', [6.65, 9.85, 7.78, 10.85, -.025, .055]],
  ] },
  { material: 'tile', group: floors, retained: ['Piso da cozinha', [.15, 6.65, 9.27, 15.20, -.025, .055]], trimmed: [
    ['Sala frontal 3,40 x 7,15 m', [6.35, 9.75, 12.85, 20, -.025, .055]],
  ] },
  { material: 'roof', group: roof, retained: ['Cobertura da circulação', [5.70, 6.80, 3.55, 9.27, 2.90, 3.08]], trimmed: [
    ['Cobertura ala leste - fundos', [6.65, 9.85, 3.55, 4.55, 2.90, 3.08]],
    ['Cobertura ala leste - quartos', [6.65, 9.85, 7.78, 12.85, 2.90, 3.08]],
  ] },
  { material: 'white', group: ceilings, retained: ['Forro de gesso - Cobertura da circulação', [5.72, 6.78, 3.57, 9.25, 2.80, 2.86]], trimmed: [
    ['Forro de gesso - Cobertura ala leste - fundos', [6.67, 9.83, 3.57, 4.53, 2.80, 2.86]],
    ['Forro de gesso - Cobertura ala leste - quartos', [6.67, 9.83, 7.80, 12.83, 2.80, 2.86]],
  ] },
];

const lintel: OriginalBox = {
  name: 'Pátio cozinha - verga contínua', group: patioWalls, material: 'warmWhite',
  bounds: [.15, 5.63, 9.19, 9.35, 2.35, 2.85],
};
const jambs: [string, number, number][] = [
  ['Pátio cozinha - montante oeste', .15, .32],
  ['Pátio cozinha - entre porta e vidro', 1.03, 1.30],
  ['Pátio cozinha - montante leste', 5.35, 5.63],
];

const garageFrontFascia: OriginalBox = { name: 'Garagem - testeira contínua', group: roof,
  material: 'white', bounds: [-.03, 6.69, 19.97, 20.17, 2.82, 3.28] };
const garageSideFascia: OriginalBox = { name: 'Garagem - testeira lateral', group: roof,
  material: 'white', bounds: [6.49, 6.67, 15.02, 20.12, 2.82, 3.28] };
const tallSideParapet: OriginalBox = { name: 'Platibanda lateral alta', group: roof,
  material: 'white', bounds: [9.68, 9.84, 12.68, 19.92, 4.70, 5.10] };
const tallRearParapet: OriginalBox = { name: 'Platibanda posterior alta', group: roof,
  material: 'white', bounds: [6.20, 9.84, 12.67, 12.83, 4.70, 5.10] };
const tallWestWall: OriginalBox = { name: 'Sala alta - fechamento lateral sobre a garagem', group: facade,
  material: 'white', bounds: [6.22, 6.38, 12.95, 19.75, 2.86, 4.66] };
const tallCeiling: OriginalBox = { name: 'Forro de gesso - Cobertura da sala alta', group: ceilings,
  material: 'white', bounds: [6.22, 9.82, 12.80, 19.84, 4.53, 4.59] };

// Each joint stays inside a single visibility group, including when the roof is hidden.
const exteriorJoints: [trimmed: OriginalBox, ...retained: OriginalBox[]][] = [
  [{ name: 'Garagem - cobertura principal', group: roof, material: 'white',
    bounds: [1.37, 6.67, 15.02, 20.12, 2.93, 3.11] }, garageSideFascia, garageFrontFascia],
  [garageSideFascia, garageFrontFascia],
  [{ name: 'Garagem - viga junto ao muro', group: roof, material: 'white',
    bounds: [.08, .26, 15.02, 20.12, 2.82, 3.28] }, garageFrontFascia],
  [{ name: 'Cobertura da sala alta', group: roof, material: 'roof',
    bounds: [6.20, 9.84, 12.78, 19.86, 4.63, 4.81] }, tallSideParapet, tallRearParapet],
  [tallRearParapet, tallSideParapet],
  [{ name: 'Pórtico alto - retorno esquerdo', group: facade, material: 'white',
    bounds: [6.07, 6.29, 19.305, 20.155, 3.10, 4.70] },
   { name: 'Pórtico alto - viga branca', group: facade, material: 'white',
     bounds: [6.07, 9.97, 19.41, 20.33, 4.49, 5.11] }],
  [{ name: 'Pedra natural - cabeçalho', group: facade, material: 'facadeStone',
    bounds: [6.76, 9.52, 19.83, 19.99, 3.90, 4.18] },
   { name: 'Pedra natural - lateral esquerda', group: facade, material: 'facadeStone',
     bounds: [6.745, 6.995, 19.83, 19.99, .28, 4.18] },
   { name: 'Pedra natural - lateral direita', group: facade, material: 'facadeStone',
     bounds: [9.33, 9.53, 19.83, 19.99, .28, 4.18] }],
];

function boxBounds(box: SceneObject): Bounds {
  const { x, y, z, sx, sy, sz } = box;
  return [x - sx / 2, x + sx / 2, y - sy / 2, y + sy / 2, z - sz / 2, z + sz / 2];
}

function matchingBox(objects: SceneObject[], original: OriginalBox) {
  const matching = objects.filter(box => !box.furniture && !box.id && !box.rotation && box.name === original.name &&
    box.group === original.group && box.material === original.material &&
    boxBounds(box).every((value, index) => Math.abs(value - original.bounds[index]) < tolerance));
  return matching.length === 1 ? matching[0] : undefined;
}

function withBounds(box: SceneObject, [left, right, back, front, bottom, top]: Bounds, name = box.name): SceneObject {
  return { ...box, name, x: (left + right) / 2, y: (back + front) / 2, z: (bottom + top) / 2,
    sx: right - left, sy: front - back, sz: top - bottom };
}

function volume([left, right, back, front, bottom, top]: Bounds) {
  const width = right - left, depth = front - back, height = top - bottom;
  return Math.min(width, depth, height) > tolerance ? width * depth * height : 0;
}

function subtractBounds([left, right, back, front, bottom, top]: Bounds, kept: Bounds): Bounds[] {
  const [keepLeft, keepRight, keepBack, keepFront, keepBottom, keepTop] = kept;
  const startX = Math.max(left, keepLeft), endX = Math.min(right, keepRight);
  const startY = Math.max(back, keepBack), endY = Math.min(front, keepFront);
  const startZ = Math.max(bottom, keepBottom), endZ = Math.min(top, keepTop);
  if (!volume([startX, endX, startY, endY, startZ, endZ])) return [[left, right, back, front, bottom, top]];
  const pieces: Bounds[] = [
    [left, startX, back, front, bottom, top],
    [endX, right, back, front, bottom, top],
    [startX, endX, back, startY, bottom, top],
    [startX, endX, endY, front, bottom, top],
    [startX, endX, startY, endY, bottom, startZ],
    [startX, endX, startY, endY, endZ, top],
  ];
  return pieces.filter(piece => volume(piece) > 0);
}

function withoutOverlap(box: SceneObject, retained: SceneObject[]) {
  let pieces = [boxBounds(box)];
  for (const keep of retained) {
    const bounds = boxBounds(keep);
    pieces = pieces.flatMap(piece => subtractBounds(piece, bounds));
  }
  return pieces.sort((a, b) => volume(b) - volume(a))
    .map((piece, index) => withBounds(box, piece, index === 0 ? box.name : `${box.name} · junção ${index}`));
}

/** Remove only known duplicate surfaces, preserving the combined envelope and original openings. */
export function removeOriginalArchitectureOverlaps(objects: SceneObject[]) {
  const replacements = new Map<SceneObject, SceneObject[]>();
  for (const { material, group, retained, trimmed } of joints) {
    const [keepName, keepBounds] = retained;
    const keep = matchingBox(objects, { name: keepName, bounds: keepBounds, group, material });
    if (!keep) continue;
    for (const [name, bounds] of trimmed) {
      const box = matchingBox(objects, { name, bounds, group, material });
      if (box) replacements.set(box, withoutOverlap(box, [keep]));
    }
  }

  for (const [trim, ...retain] of exteriorJoints) {
    const box = matchingBox(objects, trim);
    const retained = retain.map(original => matchingBox(objects, original)).filter(keep => keep !== undefined);
    if (box && retained.length) replacements.set(box, withoutOverlap(box, retained));
  }

  const ceiling = matchingBox(objects, tallCeiling);
  if (ceiling && matchingBox(objects, tallWestWall)) {
    const [, right, back, front, bottom, top] = tallCeiling.bounds;
    // Recess the gypsum edge behind the exterior wall while keeping the ceiling and facade independently visible.
    replacements.set(ceiling, [withBounds(ceiling, [6.224, right, back, front, bottom, top])]);
  }

  if (matchingBox(objects, lintel)) {
    for (const [name, left, right] of jambs) {
      const bounds: Bounds = [left, right, 9.19, 9.35, 0, 2.85];
      const box = matchingBox(objects, { name, bounds, group: lintel.group, material: lintel.material });
      if (box) replacements.set(box, [withBounds(box, [left, right, 9.19, 9.35, 0, lintel.bounds[4]])]);
    }
  }
  return replacements.size ? objects.flatMap(box => replacements.get(box) ?? [box]) : objects;
}
