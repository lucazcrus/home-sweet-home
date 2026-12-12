import type { SceneObject } from './scene-assets';

export const kitchenDetailMeshName = 'Original kitchen fittings';
export const kitchenOriginalStoolsName = 'Original kitchen stools';
export const kitchenOriginalDiffusersName = 'Original kitchen light diffusers';
export const isKitchenBuiltIn = (object: SceneObject) => object.group === 'Cozinha planejada';

export function kitchenLayoutKey(objects: SceneObject[]) {
  const pieces = objects.filter(isKitchenBuiltIn).map(object => JSON.stringify(
    [object.name, object.x, object.y, object.z, object.sx, object.sy, object.sz,
      object.rotation ?? 0, object.material],
  ));
  return `[${pieces.sort().join(',')}]`;
}
