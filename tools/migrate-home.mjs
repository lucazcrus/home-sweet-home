/**
 * Reproducible, offline bridge from the existing Three.js model to Godot.
 * Run `node tools/migrate-home.mjs` after `npm ci` from the repository root.
 * This exports the existing shapes and baseline PBR palette, not the browser's
 * CanvasTexture maps, local-light shader patches, water reflection or SSAO.
 * No external model, texture service, browser or new runtime dependency is used.
 */
import * as THREE from 'three';
import { GLTFExporter } from 'three/examples/jsm/exporters/GLTFExporter.js';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { build } from 'esbuild';
import { mkdir, readFile, writeFile, mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';

const repository = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const output = join(repository, 'godot/assets/legacy');
await mkdir(output, { recursive: true });
await mkdir(join(repository, 'godot/data'), { recursive: true });

// Geometry constructors draw some optional canvas maps. Their pixels are not
// transferred in this foundation migration; replace them with base PBR colors.
const noop = () => {};
globalThis.document = {
  createElement(type) {
    if (type !== 'canvas') throw new Error(`Unsupported DOM element: ${type}`);
    const context = new Proxy({}, { get(object, key) {
      if (key in object) return object[key];
      if (String(key).startsWith('create')) return () => ({ addColorStop: noop });
      return noop;
    }});
    return { width: 256, height: 256, getContext: () => context };
  }
};
globalThis.FileReader = class {
  readAsArrayBuffer(blob) {
    blob.arrayBuffer().then(value => { this.result = value; this.onload?.(); this.onloadend?.(); });
  }
  readAsDataURL(blob) {
    blob.arrayBuffer().then(value => {
      this.result = `data:${blob.type};base64,${Buffer.from(value).toString('base64')}`;
      this.onload?.(); this.onloadend?.();
    });
  }
};

const temporary = await mkdtemp(join(tmpdir(), 'home-godot-bridge-'));
try {
  const bundled = await build({
    stdin: {
      contents: `export {furnish,createFurniture,colors} from './src/scene-assets.ts';
        export {ROOMS} from './src/rooms.ts';
        export {englishLabel} from './src/labels.ts';
        export {addReferenceScenes} from './src/reference-scenes.ts';
        export {addFacadeDetails} from './src/facade.ts';
        export {addPatioDetails} from './src/patio.ts';`,
      resolveDir: repository
    },
    bundle: true, write: false, platform: 'node', format: 'esm',
    plugins: [{ name: 'shared-three', setup(builder) {
      builder.onResolve({ filter: /^three(?:\/|$)/ }, args => ({
        path: pathToFileURL(join(repository, args.path === 'three' ?
          'node_modules/three/build/three.module.js' : `node_modules/${args.path}`)).href,
        external: true
      }));
    }}]
  });
  const modulePath = join(temporary, 'legacy.mjs');
  await writeFile(modulePath, bundled.outputFiles[0].text);
  const api = await import(pathToFileURL(modulePath).href);
  const model = JSON.parse(await readFile(join(repository, 'casa-modelo.json'), 'utf8'));
  model.objects = api.furnish(model.objects, 0).map(object => ({ ...object, label: api.englishLabel(object.name) }));
  const materials = {};
  for (const [key, color] of Object.entries(api.colors)) {
    materials[key] = new THREE.MeshStandardMaterial({
      name: key, color,
      roughness: ['metal', 'brass'].includes(key) ? .28 : key === 'counter' ? .25 : .78,
      metalness: ['metal', 'brass'].includes(key) ? .75 : 0
    });
    if (key === 'glass') Object.assign(materials[key], { transparent: true, opacity: .18, roughness: .08, depthWrite: false });
    if (['light','candle','lampshade'].includes(key)) {
      materials[key].emissive.set('#ffcd8c');
      materials[key].emissiveIntensity = key === 'light' ? .5 : .12;
    }
  }

  const exporter = new GLTFExporter();
  const records = [];
  async function exportAsset(name, object, animations = []) {
    const scene = new THREE.Scene();
    scene.name = name;
    scene.add(object);
    const binary = await exporter.parseAsync(scene, { binary: true, onlyVisible: false, animations });
    const filename = `${name}.glb`;
    await writeFile(join(output, filename), Buffer.from(binary));
    records.push({ filename, bytes: binary.byteLength });
    return `res://assets/legacy/${filename}`;
  }

  // Flatten static groups in their true world coordinates and batch by PBR
  // properties. Vertex colors retain palette and per-instance leaf variations.
  // This also removes a dependency on EXT_mesh_gpu_instancing import support.
  function flatten(root, inLocalSpace = false) {
    root.updateWorldMatrix(true, true);
    const inverse = inLocalSpace ? root.matrixWorld.clone().invert() : new THREE.Matrix4();
    const buckets = new Map();
    const matrix = new THREE.Matrix4();
    const instanceMatrix = new THREE.Matrix4();
    const instanceColor = new THREE.Color();
    const addMesh = (mesh, transform, tint = new THREE.Color('white')) => {
      if (Array.isArray(mesh.material)) throw new Error('Unexpected material array in legacy geometry');
      const source = mesh.material;
      if (source.isShaderMaterial) return; // Animated water is a Godot-native follow-up.
      // Soft leaves are visual decoration, not rigid collision surfaces. Tag
      // by source identity before batching; a material/color heuristic could
      // accidentally remove a green cupboard or a painted structural panel.
      const visualOnlyFoliage = /^(?:folh|copa\b|vegeta[cç][aã]o\b)/iu.test(mesh.name);
      const material = source.clone();
      for (const key of Object.keys(material)) if (material[key]?.isTexture) material[key] = null;
      material.name = source.name || 'LegacyPBR';
      material.color ??= new THREE.Color('white');
      material.roughness ??= .78;
      material.metalness ??= 0;
      material.emissive ??= new THREE.Color('black');
      const key = [visualOnlyFoliage, inLocalSpace ? material.name : '', material.type, material.roughness, material.metalness, material.transparent,
        material.opacity, material.side, material.emissive.getHex(), material.emissiveIntensity,
        material.depthWrite, material.clearcoat || 0].join('|');
      const geometry = mesh.geometry.clone();
      geometry.applyMatrix4(transform);
      for (const attr of Object.keys(geometry.attributes)) if (!['position','normal','uv','color'].includes(attr)) geometry.deleteAttribute(attr);
      if (!geometry.getAttribute('normal')) geometry.computeVertexNormals();
      const count = geometry.getAttribute('position').count;
      if (!geometry.index) geometry.setIndex(Array.from({ length: count }, (_, index) => index));
      if (!geometry.getAttribute('uv')) geometry.setAttribute('uv', new THREE.Float32BufferAttribute(new Float32Array(count * 2), 2));
      const original = geometry.getAttribute('color');
      const colors = new Float32Array(count * 3);
      // Editable furniture keeps its tint in the material's albedo so a black
      // chair can become a light color. Fixed groups bake color for batching.
      const color = inLocalSpace ? tint : material.color.clone().multiply(tint);
      for (let i = 0; i < count; i++) {
        colors[i*3] = color.r * (original ? original.getX(i) : 1);
        colors[i*3+1] = color.g * (original ? original.getY(i) : 1);
        colors[i*3+2] = color.b * (original ? original.getZ(i) : 1);
      }
      geometry.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
      geometry.clearGroups();
      if (!inLocalSpace) material.color.set('white');
      material.vertexColors = true;
      const bucket = buckets.get(key) || { material, geometries: [], visualOnlyFoliage };
      bucket.geometries.push(geometry); buckets.set(key, bucket);
    };
    root.traverse(mesh => {
      if (!mesh.isMesh) return;
      matrix.multiplyMatrices(inverse, mesh.matrixWorld);
      if (mesh.isInstancedMesh) {
        for (let i = 0; i < mesh.count; i++) {
          mesh.getMatrixAt(i, instanceMatrix);
          instanceColor.set('white');
          if (mesh.instanceColor) mesh.getColorAt(i, instanceColor);
          addMesh(mesh, matrix.clone().multiply(instanceMatrix), instanceColor);
        }
      } else addMesh(mesh, matrix);
    });
    const result = new THREE.Group(); result.name = 'Visual';
    for (const { material, geometries, visualOnlyFoliage } of buckets.values()) {
      const geometry = mergeGeometries(geometries, false);
      if (!geometry) throw new Error(`Failed to batch ${root.name}`);
      geometry.computeBoundingBox(); geometry.computeBoundingSphere();
      const mesh = new THREE.Mesh(geometry, material);
      mesh.name = `${visualOnlyFoliage ? 'VisualOnly_Foliage' : 'Surface'}_${result.children.length}`;
      result.add(mesh);
      geometries.forEach(item => item.dispose());
    }
    return result;
  }

  // Export physical parts before visual batching merges their identities.
  // A whole-object box would fill the air below a table and the L-desk cutout,
  // trapping correctly positioned chairs in the original saved composition.
  function collisionParts(root) {
    root.updateWorldMatrix(true, true);
    const inverse = root.matrixWorld.clone().invert();
    const result = [];
    const matrix = new THREE.Matrix4();
    const instanceMatrix = new THREE.Matrix4();
    const translation = new THREE.Vector3();
    const quaternion = new THREE.Quaternion();
    const scale = new THREE.Vector3();
    const append = (mesh, transform) => {
      if (!mesh.geometry.boundingBox) mesh.geometry.computeBoundingBox();
      const bounds = mesh.geometry.boundingBox;
      if (!bounds || bounds.isEmpty()) return;
      transform.decompose(translation, quaternion, scale);
      const size = bounds.getSize(new THREE.Vector3()).multiply(new THREE.Vector3(Math.abs(scale.x), Math.abs(scale.y), Math.abs(scale.z)));
      if (Math.min(size.x, size.y, size.z) < 0.000001) return;
      result.push({
        center: bounds.getCenter(new THREE.Vector3()).applyMatrix4(transform).toArray(),
        size: size.toArray(),
        rotation: quaternion.normalize().toArray()
      });
    };
    root.traverse(mesh => {
      if (!mesh.isMesh) return;
      matrix.multiplyMatrices(inverse, mesh.matrixWorld);
      if (mesh.isInstancedMesh) {
        for (let index = 0; index < mesh.count; index++) {
          mesh.getMatrixAt(index, instanceMatrix);
          append(mesh, matrix.clone().multiply(instanceMatrix));
        }
      } else append(mesh, matrix);
    });
    return result;
  }

  const furnitureAssets = {};
  for (const object of model.objects.filter(object => object.furniture)) {
    const furniture = api.createFurniture(object, materials);
    furniture.position.set(0,0,0); furniture.rotation.set(0,0,0);
    object.collision_parts = collisionParts(furniture);
    furnitureAssets[object.id] = await exportAsset(`furniture-${object.id}`, flatten(furniture, true));
  }

  const scene = new THREE.Scene();
  const reference = api.addReferenceScenes(scene, materials);
  const facade = api.addFacadeDetails(scene, materials, { evening:false, roof:true, site:true, environment:new THREE.Texture() });
  const patio = api.addPatioDetails(scene, materials, { roof:true, site:true });
  scene.updateMatrixWorld(true);
  const staticAssets = [];
  async function staticAsset(name, node, room, category, collision = false) {
    const visual = flatten(node);
    if (!visual.children.length) return;
    const path = await exportAsset(name, visual);
    staticAssets.push({ path, room, category, collision });
  }
  for (const [id, node] of reference.groups) {
    await staticAsset(`fixed-${id}`, node, id, 'decor', ['living','office','master','kitchen','officeBath','guestBath'].includes(id));
  }
  await staticAsset('fixed-ceilings', reference.ceiling, 'all', 'roof');
  const facadeRoof = facade.getObjectByName('Detalhes dependentes da cobertura');
  const facadeSite = facade.getObjectByName('Jardim frontal detalhado');
  await staticAsset('facade-roof', facadeRoof, 'facade', 'roof');
  await staticAsset('facade-site', facadeSite, 'facade', 'site');
  facadeRoof.removeFromParent(); facadeSite.removeFromParent();
  await staticAsset('facade-details', facade, 'facade', 'decor');
  await staticAsset('patio-roof', patio.roof, 'pool', 'roof');
  await staticAsset('patio-site', patio.site, 'pool', 'site');
  patio.roof.removeFromParent(); patio.site.removeFromParent();
  await staticAsset('patio-details', patio.root, 'pool', 'decor');

  // Preserve the existing hinge and export an actual glTF animation clip.
  const doorRoot = new THREE.Group(); doorRoot.name = 'OfficeDoor';
  doorRoot.add(flatten(reference.officeDoor.frame));
  const hinge = new THREE.Group(); hinge.name = 'OfficeDoorPivot';
  hinge.position.copy(reference.officeDoor.hinge.position);
  const leaf = flatten(reference.officeDoor.leaf, true); hinge.add(leaf); doorRoot.add(hinge);
  const closed = new THREE.Quaternion();
  const opened = new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0,1,0), Math.PI * .47);
  const clip = new THREE.AnimationClip('Open', 1, [new THREE.QuaternionKeyframeTrack(`${hinge.name}.quaternion`, [0,1], [...closed.toArray(),...opened.toArray()])]);
  const doorAsset = await exportAsset('office-door', doorRoot, [clip]);
  const sourceCommit = execFileSync('git', ['log','-1','--format=%H','--','src','casa-modelo.json'], {cwd:repository,encoding:'utf8'}).trim();
  const data = {
    schema_version: 1,
    source_commit: sourceCommit,
    coordinates: { units:'meters', source_axes:'x=width, y=depth, z=height', godot_axes:'x=width, y=height, z=depth', rotation:'Godot yaw in radians = -source.rotation * PI/180' },
    model, rooms:api.ROOMS, colors:api.colors,
    layout:JSON.parse(await readFile(join(repository, 'src/architecture.json'), 'utf8')),
    static_assets:staticAssets, furniture_assets:furnitureAssets, office_door_asset:doorAsset,
    migration_notes: [
      'Existing procedural geometry and base PBR colors are migrated; this is not the visual redesign.',
      'Legacy browser-generated canvas textures, reflection buffers, custom shaders, water caustics and light-volume baking are intentionally not exported.',
      'Furniture origins are local at floor level; placement and negative yaw are applied exactly once by HomeObject.',
      'Furniture collision_parts preserve each original mesh as a local oriented box, leaving the air below tables and inside the L-shaped desk free.',
      'Source foliage is kept in explicit VisualOnly_Foliage mesh groups so soft leaves do not block furniture movement; rigid pots and shelves keep their collisions.',
      'Static GLB vertices retain original world coordinates. Floors, architecture and pool openings are built from the authoritative source JSON.'
    ],
    assets:records
  };
  await writeFile(join(repository, 'godot/data/home_source.json'), JSON.stringify(data,null,2)+'\n');
  console.log(JSON.stringify({architecture:model.objects.filter(o=>!o.furniture).length,furniture:Object.keys(furnitureAssets).length,assets:records.length,total_bytes:records.reduce((n,r)=>n+r.bytes,0)},null,2));
} finally {
  await rm(temporary, {recursive:true,force:true});
}
