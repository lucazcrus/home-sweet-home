import { furnish, type SceneObject } from './scene-assets.ts';

export const guestBedroomReviewKeys = ['guest-bed', 'guest-night'] as const;
const originals = new Map(furnish([])
  .filter(item => guestBedroomReviewKeys.some(key => key === item.id))
  .map(item => [item.id!, item]));

export function guestBedroomFurnitureKey(item: SceneObject) {
  const original = item.id ? originals.get(item.id) : undefined;
  if (original && item.name === original.name && item.material === original.material &&
    item.sx === original.sx && item.sy === original.sy && item.sz === original.sz) return original.id;
}
