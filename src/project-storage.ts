import { furnish, migrateFurniture, type SceneObject } from './scene-assets';

const storageKey = 'casa-estudio-v2';

export type ProjectModel = {
  snapshotVersion?: 1;
  modelVersion?: number;
  designVersion?: number;
  units: string;
  dimensions: { width: number; depth: number };
  objects: SceneObject[];
};

type ProjectBridge = {
  postMessage(message: { action: 'load' }): Promise<string | null>;
  postMessage(message: { action: 'save' | 'export'; json: string }): Promise<null>;
  postMessage(message: { action: 'confirmReplace' }): Promise<boolean>;
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isFiniteNumber(value: unknown): value is number {
  return typeof value === 'number' && Number.isFinite(value);
}

function isVersion(value: unknown) {
  return value === undefined || (isFiniteNumber(value) && Number.isSafeInteger(value) && value >= 0);
}

function isSceneObject(value: unknown): value is SceneObject {
  if (!isRecord(value)) return false;
  const { name, material, group, x, y, z, sx, sy, sz, id, furniture, rotation, keepFullHeight } = value;
  return typeof name === 'string' && typeof material === 'string' && typeof group === 'string'
    && !Object.hasOwn(Object.prototype, material)
    && [x, y, z].every(isFiniteNumber)
    && [sx, sy, sz].every(size => isFiniteNumber(size) && size >= 0)
    && (id === undefined || (typeof id === 'string' && id.length > 0))
    && (furniture === undefined || typeof furniture === 'boolean')
    && (rotation === undefined || isFiniteNumber(rotation))
    && (keepFullHeight === undefined || typeof keepFullHeight === 'boolean');
}

export function parseProject(json: string): ProjectModel {
  const value: unknown = JSON.parse(json);
  if (!isRecord(value) || value.units !== 'm' || !isRecord(value.dimensions)
      || (value.snapshotVersion !== undefined && value.snapshotVersion !== 1)
      || !isVersion(value.modelVersion) || !isVersion(value.designVersion)) {
    throw new Error('Invalid Home Sweet Home project.');
  }
  const { width, depth } = value.dimensions;
  if (!isFiniteNumber(width) || width <= 0 || !isFiniteNumber(depth) || depth <= 0
      || !Array.isArray(value.objects) || !value.objects.every(isSceneObject)) {
    throw new Error('Invalid Home Sweet Home project dimensions or objects.');
  }
  const furnitureIDs = new Set<string>();
  for (const { id, furniture } of value.objects) {
    if (!furniture || id === undefined) continue;
    if (furnitureIDs.has(id)) throw new Error('Duplicate furniture identifier.');
    furnitureIDs.add(id);
  }
  return value as ProjectModel;
}

export function restoreProject(base: ProjectModel, saved: ProjectModel | null): ProjectModel {
  // Older saves included furniture from previous layouts. Full snapshots and
  // saves made against the current layout must keep edits and removals verbatim.
  const currentLayout = saved?.modelVersion !== undefined && saved.designVersion !== undefined
    && saved.modelVersion >= (base.modelVersion ?? 0) && saved.designVersion >= (base.designVersion ?? 0);
  if (saved && (saved.snapshotVersion === 1 || currentLayout)) return saved;

  const furniture = migrateFurniture(saved?.objects.filter(object => object.furniture) ?? [], saved?.modelVersion ?? 0);
  return { ...base, objects: furnish([...base.objects, ...furniture], saved?.designVersion ?? 0) };
}

export function serializeProject(project: ProjectModel, indent?: number) {
  return JSON.stringify({ ...project, snapshotVersion: 1 }, null, indent);
}

function macBridge() {
  return (window as Window & { webkit?: { messageHandlers?: { project?: ProjectBridge } } })
    .webkit?.messageHandlers?.project;
}

export function confirmNativeProjectReplacement() {
  return macBridge()?.postMessage({ action: 'confirmReplace' });
}

export async function allowProjectReplacement(choice: string, save: () => Promise<boolean>) {
  if (choice === 'save') return save();
  return choice === 'discard';
}

export async function readProject() {
  const bridge = macBridge();
  const json = bridge ? await bridge.postMessage({ action: 'load' }) : localStorage.getItem(storageKey);
  return json === null ? null : parseProject(json);
}

export async function saveProject(project: ProjectModel) {
  const bridge = macBridge();
  const json = serializeProject(project);
  if (bridge) {
    await bridge.postMessage({ action: 'save', json });
  } else {
    localStorage.setItem(storageKey, json);
  }
}

export async function exportProject(project: ProjectModel) {
  const bridge = macBridge();
  const json = serializeProject(project, 2);
  if (bridge) {
    await bridge.postMessage({ action: 'export', json });
    return;
  }
  const link = document.createElement('a');
  const url = URL.createObjectURL(new Blob([json], { type: 'application/json' }));
  link.href = url;
  link.download = 'home-studio.json';
  link.click();
  URL.revokeObjectURL(url);
}
