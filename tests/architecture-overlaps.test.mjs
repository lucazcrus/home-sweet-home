import assert from 'node:assert/strict';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import * as THREE from 'three';
import house from '../casa-modelo.json' with { type: 'json' };
import runtimeHouse from '../public/casa-modelo.json' with { type: 'json' };
import { removeOriginalArchitectureOverlaps } from '../src/architecture-overlaps.ts';

const covers = (object, [x, y, z]) => Math.abs(x - object.x) < object.sx / 2 &&
  Math.abs(y - object.y) < object.sy / 2 && Math.abs(z - object.z) < object.sz / 2;
const count = (objects, point) => objects.filter(object => covers(object, point)).length;
const corridor = Object.freeze({ name: 'Piso da circulação', group: 'Pisos', material: 'woodFloor',
  x: 6.25, y: 6.41, z: .015, sx: 1.10, sy: 5.72, sz: .08 });
const guestFloor = Object.freeze({ name: 'Piso dos quartos laterais', group: 'Pisos', material: 'woodFloor',
  x: 8.25, y: 9.315, z: .015, sx: 3.20, sy: 3.07, sz: .08 });

test('a base e a cópia pública conservam os vãos sem superfícies sobrepostas nas junções reparadas', () => {
  assert.deepEqual(runtimeHouse, house);
  assert.equal(removeOriginalArchitectureOverlaps(house.objects), house.objects);
  const timber = house.objects.filter(object => object.group === 'Pisos' && object.material === 'woodFloor');
  const tile = house.objects.filter(object => object.group === 'Pisos' && object.material === 'tile');
  const roof = house.objects.filter(object => object.group === 'Cobertura');
  const gypsum = house.objects.filter(object => object.group === 'Forros internos');
  for (const partition of [{ objects: timber, z: .04 }, { objects: roof, z: 3.0 }, { objects: gypsum, z: 2.83 }]) {
    for (const y of [4.08, 8.25, 9.87]) assert.equal(count(partition.objects, [6.72, y, partition.z]), 1);
    assert.equal(count(partition.objects, [7.10, 6.20, partition.z]), 0, 'jardim permanece a céu aberto');
  }
  assert.equal(count(tile, [6.52, 14, .04]), 1, 'encontro entre cozinha e sala');
  assert.equal(count(tile, [6.60, 18, .04]), 1, 'borda da sala após o fim da cozinha');

  const kitchenWalls = house.objects.filter(object => object.name.startsWith('Pátio cozinha - '));
  for (const x of [.24, 1.17, 5.50]) {
    assert.equal(count(kitchenWalls, [x, 9.27, 1.35]), 1, 'montante');
    assert.equal(count(kitchenWalls, [x, 9.27, 2.60]), 1, 'verga sobre o montante');
  }
  for (const x of [.67, 3.32]) {
    assert.equal(count(kitchenWalls, [x, 9.27, 1.35]), 0, 'passagem ou vão de vidro');
    assert.equal(count(kitchenWalls, [x, 9.27, 2.60]), 1, 'verga sobre o vão');
  }
});

test('um projeto antigo é reparado apenas ao montar sua geometria e mantém sua área original', () => {
  const legacy = Object.freeze([corridor, guestFloor]);
  const corrected = removeOriginalArchitectureOverlaps(legacy);
  assert.equal(count(legacy, [6.72, 8.45, .04]), 2);
  assert.equal(count(corrected, [6.72, 8.45, .04]), 1);
  for (const x of [5.68, 5.81, 6.68, 6.75, 6.89, 9.81, 9.89]) {
    for (const y of [3.51, 3.58, 6.1, 7.76, 7.80, 9.24, 9.31, 10.82, 10.91]) {
      const point = [x, y, .04];
      assert.equal(count(corrected, point), Math.min(1, count(legacy, point)), `${x}, ${y}`);
    }
  }
  assert.equal(removeOriginalArchitectureOverlaps(corrected), corrected);
});

test('partes editadas, próprias e identificadas não são recortadas', () => {
  const edits = [
    [corridor, { ...guestFloor, sx: 3.12 }],
    [{ ...corridor, y: 6.3 }, guestFloor],
    [corridor, { ...guestFloor, id: 'piso-personalizado' }],
    [corridor, { ...guestFloor, material: 'tile' }],
  ];
  for (const objects of edits) assert.equal(removeOriginalArchitectureOverlaps(objects), objects);
});

test('fachada mantém o envelope das coberturas, das testeiras e do pórtico sem ocupação duplicada', () => {
  const parts = [
    { name: 'Garagem - cobertura principal', group: 'Cobertura', material: 'white',
      x: 4.02, y: 17.57, z: 3.02, sx: 5.30, sy: 5.10, sz: .18 },
    { name: 'Garagem - testeira contínua', group: 'Cobertura', material: 'white',
      x: 3.33, y: 20.07, z: 3.05, sx: 6.72, sy: .20, sz: .46 },
    { name: 'Garagem - testeira lateral', group: 'Cobertura', material: 'white',
      x: 6.58, y: 17.57, z: 3.05, sx: .18, sy: 5.10, sz: .46 },
    { name: 'Garagem - viga junto ao muro', group: 'Cobertura', material: 'white',
      x: .17, y: 17.57, z: 3.05, sx: .18, sy: 5.10, sz: .46 },
    { name: 'Cobertura da sala alta', group: 'Cobertura', material: 'roof',
      x: 8.02, y: 16.32, z: 4.72, sx: 3.64, sy: 7.08, sz: .18 },
    { name: 'Platibanda lateral alta', group: 'Cobertura', material: 'white',
      x: 9.76, y: 16.30, z: 4.90, sx: .16, sy: 7.24, sz: .40 },
    { name: 'Platibanda posterior alta', group: 'Cobertura', material: 'white',
      x: 8.02, y: 12.75, z: 4.90, sx: 3.64, sy: .16, sz: .40 },
    { name: 'Pórtico alto - viga branca', group: 'Fachada', material: 'white',
      x: 8.02, y: 19.87, z: 4.80, sx: 3.90, sy: .92, sz: .62 },
    { name: 'Pórtico alto - retorno esquerdo', group: 'Fachada', material: 'white',
      x: 6.18, y: 19.73, z: 3.90, sx: .22, sy: .85, sz: 1.60 },
  ];
  const corrected = removeOriginalArchitectureOverlaps(parts);
  const copied = house.objects.filter(object => parts.some(part => object.name === part.name ||
    object.name.startsWith(`${part.name} · junção `)));
  const byName = (a, b) => a.name.localeCompare(b.name);
  assert.deepEqual([...corrected].sort(byName), copied.sort(byName));
  for (const point of [[6.62,17,3.04], [6.62,20.02,3.04], [.17,20.02,3.04],
    [9.82,17,4.75], [9.82,12.81,4.75], [6.09,19.74,4.58]]) {
    assert.ok(count(parts, point) > 1, `caso original ${point.join(', ')}`);
    assert.equal(count(corrected, point), 1, `junção sem sobreposição ${point.join(', ')}`);
  }
  for (const group of ['Cobertura', 'Fachada']) {
    const old = parts.filter(part => part.group === group);
    const current = corrected.filter(part => part.group === group);
    for (const x of [0, .17, 4.21, 6.09, 6.55, 6.73, 8.7, 9.79, 10.01]) {
      for (const y of [12.674, 12.81, 13.34, 17.3, 19.36, 19.58, 20.01, 20.22]) {
        for (const z of [2.825, 3.06, 3.25, 4.47, 4.66, 4.74, 4.97, 5.13]) {
          const point = [x, y, z];
          assert.equal(count(current, point), Math.min(1, count(old, point)), `${group} ${point.join(', ')}`);
        }
      }
    }
  }
  const ownGarage = [{ ...parts[0], x: 4.05 }, parts[1], parts[2]];
  assert.equal(removeOriginalArchitectureOverlaps(ownGarage)[0], ownGarage[0]);

  const stone = house.objects.filter(object => object.material === 'facadeStone' && object.group === 'Fachada');
  for (const x of [6.82, 7.60, 9.41]) assert.equal(count(stone, [x, 19.91, 4.04]), 1);
  assert.equal(count(stone, [8.13, 19.91, 2.2]), 0, 'a aplicação da pedra não obstrui o vidro');
});

test('a borda do forro alto fica atrás da fachada da garagem, sem uma face compartilhada', () => {
  const name = 'Forro de gesso - Cobertura da sala alta';
  const wall = house.objects.find(object => object.name === 'Sala alta - fechamento lateral sobre a garagem');
  const old = { name, group: 'Forros internos', material: 'white',
    x: 8.02, y: 16.32, z: 4.56, sx: 3.6, sy: 7.04, sz: .06 };
  const corrected = removeOriginalArchitectureOverlaps([wall, old])[1];
  const outside = object => object.x - object.sx / 2;
  assert.ok(Math.abs(outside(old) - outside(wall)) < 1e-6);
  assert.ok(Math.abs(outside(corrected) - outside(wall) - .004) < 1e-6);
  assert.equal(corrected.group, old.group);
  assert.deepEqual(house.objects.find(object => object.name === name), corrected);
});

test('o detalhe da fachada mantém vidro único e separa os encontros de rufos e pedras', async () => {
  const threePath = new URL('../node_modules/three/build/three.module.js', import.meta.url).href;
  const { outputFiles } = await build({ entryPoints: [fileURLToPath(new URL('../src/facade.ts', import.meta.url))],
    bundle: true, format: 'esm', platform: 'node', write: false,
    plugins: [{ name: 'shared-three', setup(builder) {
      builder.onResolve({ filter: /^three$/ }, () => ({ path: threePath, external: true }));
    } }],
  });
  const { addFacadeDetails } = await import(`data:text/javascript;base64,${Buffer.from(outputFiles[0].contents).toString('base64')}`);
  const scene = new THREE.Scene();
  const materials = Object.fromEntries(['white', 'black', 'wood', 'facadeStone', 'light']
    .map(name => [name, new THREE.MeshStandardMaterial()]));
  const glass = new THREE.Mesh(new THREE.BoxGeometry(2.3, 3.5, .035), materials.white);
  glass.name = 'Vidro alto frontal';
  scene.add(glass);
  const facade = addFacadeDetails(scene, materials, { roof: true, site: false });
  const transparent = [];
  scene.traverse(part => { if (part instanceof THREE.Mesh && part.material.transparent) transparent.push(part); });
  assert.deepEqual(transparent, [glass]);
  assert.ok(glass.material instanceof THREE.MeshPhysicalMaterial);

  const front = new THREE.Box3().setFromObject(facade.getObjectByName('Rufo da marquise baixa'));
  const side = new THREE.Box3().setFromObject(facade.getObjectByName('Rufo lateral da marquise'));
  assert.ok(Math.abs(side.max.z - front.min.z) < 1e-6);
  assert.ok(Math.abs(side.min.z - 15.02) < 1e-6 && Math.abs(front.max.z - 20.18) < 1e-6);

  const stone = facade.getObjectsByProperty('name', 'Pedra clara irregular');
  const bounds = parts => parts.reduce((combined, part) => combined.expandByObject(part), new THREE.Box3());
  const left = bounds(stone.filter(part => part.position.x === 6.87));
  const right = bounds(stone.filter(part => part.position.x === 9.43));
  const head = bounds(stone.filter(part => part.position.y === 4.04));
  assert.ok(!left.isEmpty() && !right.isEmpty() && !head.isEmpty());
  assert.ok(left.max.x <= head.min.x && head.max.x <= right.min.x);
});
