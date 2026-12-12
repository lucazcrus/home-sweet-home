import { furnish, type SceneObject } from './scene-assets';

export const officeFixedKeys = ['office-sage', 'office-shelves', 'office-door-frame', 'office-door-leaf'] as const;
const furnitureKeys = ['office-desk', 'office-chair', 'office-chair-b', 'office-rug'];
export const officeReviewKeys = [...officeFixedKeys, ...furnitureKeys];
const originals = new Map(furnish([]).filter(item => item.id && furnitureKeys.includes(item.id)).map(item => [item.id!, item]));

export function officeFurnitureKey(item: SceneObject) {
  const old = item.id ? originals.get(item.id) : undefined;
  if (old && item.name === old.name && item.material === old.material &&
      item.sx === old.sx && item.sy === old.sy && item.sz === old.sz) return old.id;
}

export function officeFurnitureDimensions() {
  return Object.fromEntries([...originals].map(([id,item]) => [id,[item.sx,item.sy,item.sz]]));
}
