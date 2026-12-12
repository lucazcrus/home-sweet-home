import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const { outputFiles: [storageModule] } = await build({
  entryPoints: [fileURLToPath(new URL('../src/project-storage.ts', import.meta.url))],
  platform: 'node', format: 'esm', bundle: true, write: false,
});
const { allowProjectReplacement, confirmNativeProjectReplacement, parseProject, readProject, restoreProject, serializeProject } = await import(
  `data:text/javascript;base64,${Buffer.from(storageModule.contents).toString('base64')}`
);

const chair = {
  id: 'custom-chair', name: 'Cadeira', material: 'oak', group: 'Quarto', furniture: true,
  x: 4.2, y: 3.1, z: .43, sx: .45, sy: .48, sz: .86, rotation: -45,
};
const legacy = { units: 'm', dimensions: { width: 10, depth: 20 }, objects: [chair] };
const wall = { name: 'Parede', material: 'white', group: 'Paredes', x: 1, y: 3, z: 1.4, sx: .12, sy: 2, sz: 2.8 };
const base = { ...legacy, modelVersion: 8, designVersion: 3, objects: [wall] };

test('aceita o modelo padrão e preserva projetos antigos com móveis editados', async () => {
  const bundled = await readFile(new URL('../public/casa-modelo.json', import.meta.url), 'utf8');
  assert.deepEqual(parseProject(bundled), JSON.parse(bundled));
  assert.deepEqual(parseProject(JSON.stringify(legacy)), legacy);
});

test('recusa projetos que poderiam interromper o desenho da cena', () => {
  const badProjects = [
    '{invalid',
    JSON.stringify({ ...legacy, dimensions: {} }),
    JSON.stringify({ ...legacy, snapshotVersion: 2 }),
    JSON.stringify({ ...legacy, objects: [null] }),
    JSON.stringify({ ...legacy, objects: [{ ...chair, rotation: '90' }] }),
    JSON.stringify({ ...legacy, objects: [{ ...chair, sy: -.2 }] }),
    JSON.stringify({ ...legacy, objects: [chair, { ...chair, x: .4 }] }),
    JSON.stringify(legacy).replace('4.2', '1e500'),
  ];
  for (const json of badProjects) assert.throws(() => parseProject(json));
});

test('reabre um projeto atual com arquitetura editada e mantém os móveis excluídos', () => {
  const custom = { ...base, dimensions: { width: 11, depth: 22 }, objects: [{ ...wall, y: 2.2 }, chair] };
  const reopened = restoreProject(base, parseProject(JSON.stringify(custom)));
  assert.deepEqual(reopened, custom);
  assert.equal(reopened.objects.some(object => object.id === 'guest-bed'), false);
});

test('salva projetos importados completos mesmo sem as versões históricas do modelo', () => {
  const imported = { ...legacy, objects: [{ ...wall, sz: 2.5 }] };
  const saved = parseProject(serializeProject(imported));
  assert.deepEqual(restoreProject(base, saved), { ...imported, snapshotVersion: 1 });
});

test('migra os móveis de uma versão antiga e monta a casa padrão na primeira abertura', () => {
  const oldBed = { ...chair, id: 'guest-bed', name: 'Cama queen — hóspedes', x: 8.65, y: 6.78, rotation: 90 };
  const oldProject = { ...legacy, modelVersion: 7, designVersion: 2, objects: [chair, oldBed] };
  const restored = restoreProject(base, oldProject);
  assert.deepEqual(restored.objects, [wall, chair, { ...oldBed, x: 8.325, y: 8.99, rotation: 180 }]);
  assert.ok(restoreProject(base, null).objects.some(object => object.id === 'guest-bed'));
});

test('substituição espera o salvamento real e respeita cancelamento ou descarte', async () => {
  const unexpectedSave = () => assert.fail('Esta escolha não pode salvar o projeto.');
  assert.equal(await allowProjectReplacement('cancel', unexpectedSave), false);
  assert.equal(await allowProjectReplacement('discard', unexpectedSave), true);
  assert.equal(await allowProjectReplacement('save', async () => false), false);

  let finishSave;
  const saveResult = new Promise(resolve => { finishSave = resolve; });
  let replacementAllowed = false;
  const confirmation = allowProjectReplacement('save', () => saveResult).then(allowed => { replacementAllowed = allowed; });
  await Promise.resolve();
  assert.equal(replacementAllowed, false);
  finishSave(true);
  await confirmation;
  assert.equal(replacementAllowed, true);
});

test('a leitura no navegador e no Mac valida os dados e preserva o original', async () => {
  const window = Object.getOwnPropertyDescriptor(globalThis, 'window');
  const storage = Object.getOwnPropertyDescriptor(globalThis, 'localStorage');
  let json = JSON.stringify(legacy);
  try {
    Object.defineProperty(globalThis, 'window', { configurable: true, value: {} });
    assert.equal(confirmNativeProjectReplacement(), undefined);
    Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: {
      getItem: key => key === 'casa-estudio-v2' ? json : null,
      setItem: () => assert.fail('A leitura não pode modificar dados locais.'),
    } });
    assert.deepEqual(await readProject(), legacy);
    json = '{invalid';
    await assert.rejects(readProject);
    json = null;
    assert.equal(await readProject(), null);

    Object.defineProperty(globalThis, 'window', { configurable: true, value: {
      webkit: { messageHandlers: { project: {
        postMessage: async message => {
          if (message.action === 'confirmReplace') return false;
          assert.deepEqual(message, { action: 'load' });
          return json;
        },
      } } },
    } });
    assert.equal(await confirmNativeProjectReplacement(), false);
    json = JSON.stringify(legacy);
    assert.deepEqual(await readProject(), legacy);
    json = JSON.stringify({ ...legacy, objects: [null] });
    await assert.rejects(readProject);
  } finally {
    if (window) Object.defineProperty(globalThis, 'window', window);
    else delete globalThis.window;
    if (storage) Object.defineProperty(globalThis, 'localStorage', storage);
    else delete globalThis.localStorage;
  }
});
