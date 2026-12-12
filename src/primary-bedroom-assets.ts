import { furnish, type SceneObject } from './scene-assets.ts';

const movable = ['suite-bed', 'suite-night-a', 'suite-night-b', 'suite-lamp-a', 'suite-lamp-b'];
export const bedroomReviewKeys = [...movable, 'suite-headboard'];
const originals = new Map(furnish([]).filter(item => item.id && movable.includes(item.id)).map(item => [item.id!, item]));

export function bedroomFurnitureKey(item: SceneObject) {
  const original = item.id ? originals.get(item.id) : undefined;
  if (original && item.name === original.name && item.material === original.material &&
    item.sx === original.sx && item.sy === original.sy && item.sz === original.sz) return original.id;
}
