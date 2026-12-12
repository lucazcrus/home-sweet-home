import { furnish, type SceneObject } from './scene-assets';

const assetIds = new Map([
  ['living-sofa', 'sofa'],
  ['living-chair', 'armchair'],
  ['living-chair-b', 'armchair'],
  ['living-coffee', 'coffee-table'],
  ['living-side-table', 'side-table'],
  ['living-rug', 'rug'],
  ['living-lamp', 'lamp'],
  ['dining-table', 'dining-table'],
]);

const originals = new Map(furnish([]).map(item => [item.id, item]));

export const livingFixedKeys = ['tv-rack', 'dining-buffet', 'dining-pendant'] as const;

const rackParts = [
  ['Rack suspenso - módulo fechado', 6.75, 17, .34, .48, 1.65, .42, 0, 'cabinetLight'],
  ['Nicho do rack - fundo', 6.535, 18.235, .34, .035, .78, .42, 0, 'wood'],
  ['Nicho do rack - prateleira', 6.75, 18.235, .15, .48, .78, .04, 0, 'wood'],
  ['Nicho do rack - prateleira', 6.75, 18.235, .53, .48, .78, .04, 0, 'wood'],
  ['Nicho do rack - lateral', 6.75, 17.865, .34, .48, .04, .34, 0, 'wood'],
  ['Nicho do rack - lateral', 6.75, 18.605, .34, .48, .04, .34, 0, 'wood'],
];
const rackNames = new Set(rackParts.map(part => part[0]));
const originalRack = rackParts.map(part => JSON.stringify(part)).sort().join('\n');

export function isLivingRackPart(item: SceneObject) {
  return item.group === 'Marcenaria fixa' && rackNames.has(item.name);
}

export function hasOriginalLivingRack(objects: SceneObject[]) {
  return objects.filter(isLivingRackPart).map(item => JSON.stringify(
    [item.name, item.x, item.y, item.z, item.sx, item.sy, item.sz, item.rotation ?? 0, item.material],
  )).sort().join('\n') === originalRack;
}

export function livingAssetKey(item: SceneObject) {
  const id = item.id ?? '';
  const asset = assetIds.get(id) ?? (/^chair-[ab]-/.test(id) ? 'dining-chair' : undefined);
  const original = originals.get(item.id);
  if (!asset || !original) return;
  if (item.name !== original.name || item.material !== original.material ||
      item.sx !== original.sx || item.sy !== original.sy || item.sz !== original.sz) return;
  return asset;
}

export function livingAssetDimensions() {
  const dimensions: Record<string, [number, number, number]> = {};
  for (const item of originals.values()) {
    const asset = livingAssetKey(item);
    if (asset) dimensions[asset] = [item.sx, item.sy, item.sz];
  }
  return dimensions;
}
