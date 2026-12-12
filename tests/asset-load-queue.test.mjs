import test from 'node:test';
import assert from 'node:assert/strict';
import { AssetLoadQueue } from '../src/asset-load-queue.ts';

const nextTurn = () => new Promise(resolve => setImmediate(resolve));

test('prepara no máximo dois arquivos e prioriza a sala selecionada ao liberar uma vaga', async () => {
  const queue = new AssetLoadQueue();
  let priority = '';
  const order = [], complete = new Map();
  const files = ['living', 'media', 'office', 'guest'].map(room => queue.add(
    () => new Promise(resolve => { order.push(room); complete.set(room, resolve); }),
    () => Number(room === priority),
  ));

  assert.deepEqual(order, []);
  queue.start();
  assert.deepEqual(order, ['living', 'media']);
  priority = 'guest';
  complete.get('living')();
  await nextTurn();
  assert.deepEqual(order, ['living', 'media', 'guest']);
  complete.get('guest')();
  await nextTurn();
  assert.deepEqual(order, ['living', 'media', 'guest', 'office']);
  complete.get('media')();
  complete.get('office')();
  await Promise.all(files);
});

test('um arquivo com falha libera sua vaga e encerrar a fila cancela o que falta', async () => {
  const queue = new AssetLoadQueue();
  let finish, finishNext;
  const broken = queue.add(async () => { throw new Error('Invalid GLB'); }, () => 0);
  const first = queue.add(() => new Promise(resolve => { finish = resolve; }), () => 0);
  const next = queue.add(() => new Promise(resolve => { finishNext = resolve; }), () => 0);
  const later = queue.add(async () => 'should not start', () => 0);
  const cancelled = assert.rejects(later, { name: 'AbortError' });

  queue.start();
  await assert.rejects(broken, /Invalid GLB/);
  await nextTurn();
  assert.equal(typeof finishNext, 'function');
  queue.dispose();
  await cancelled;
  finishNext('fallback available');
  assert.equal(await next, 'fallback available');
  finish();
  await first;
});
