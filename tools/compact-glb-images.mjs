import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';

const JSON_CHUNK = 0x4e4f534a;
const BIN_CHUNK = 0x004e4942;

function readGlb(file) {
  const bytes = readFileSync(file);
  assert.equal(bytes.toString('ascii', 0, 4), 'glTF');
  assert.equal(bytes.readUInt32LE(4), 2);
  assert.equal(bytes.readUInt32LE(8), bytes.length);
  assert.equal(bytes.readUInt32LE(16), JSON_CHUNK);
  const binaryHeader = 20 + bytes.readUInt32LE(12);
  assert.equal(bytes.readUInt32LE(binaryHeader + 4), BIN_CHUNK);
  assert.equal(binaryHeader + 8 + bytes.readUInt32LE(binaryHeader), bytes.length);
  const model = JSON.parse(bytes.toString('utf8', 20, binaryHeader));
  assert.ok(model.buffers?.[0] && !model.buffers[0].uri, 'Expected an embedded GLB payload');
  return { bytes, model, data: bytes.subarray(binaryHeader + 8) };
}

function compactImages({ bytes, model, data }) {
  const imageKeys = new Map();
  for (const image of model.images ?? []) {
    const view = model.bufferViews[image.bufferView];
    if (view?.buffer !== 0) continue;
    const begin = view.byteOffset ?? 0;
    const digest = createHash('sha256').update(data.subarray(begin, begin + view.byteLength)).digest('hex');
    imageKeys.set(view, `${image.mimeType}:${digest}`);
  }
  if (imageKeys.size === new Set(imageKeys.values()).size) return bytes;

  const offsets = new Map();
  const chunks = [];
  let byteLength = 0;
  function place(range, imageKey) {
    if (range.buffer !== 0) return;
    const begin = range.byteOffset ?? 0;
    const end = begin + range.byteLength;
    assert.ok(begin >= 0 && end <= data.length, 'Buffer view exceeds embedded data');
    const key = imageKey ?? `${begin}:${end}`;
    if (!offsets.has(key)) {
      offsets.set(key, byteLength);
      const padding = (4 - range.byteLength % 4) % 4;
      chunks.push(data.subarray(begin, end), Buffer.alloc(padding));
      byteLength += range.byteLength + padding;
    }
    range.byteOffset = offsets.get(key);
  }

  for (const view of model.bufferViews) {
    place(view, imageKeys.get(view));
    const compressed = view.extensions?.EXT_meshopt_compression;
    if (compressed) place(compressed);
  }
  model.buffers[0].byteLength = byteLength;

  const json = Buffer.from(JSON.stringify(model));
  const padding = Buffer.alloc((4 - json.length % 4) % 4, 0x20);
  const header = Buffer.alloc(20);
  header.write('glTF');
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(header.length + json.length + padding.length + 8 + byteLength, 8);
  header.writeUInt32LE(json.length + padding.length, 12);
  header.writeUInt32LE(JSON_CHUNK, 16);
  const binaryHeader = Buffer.alloc(8);
  binaryHeader.writeUInt32LE(byteLength, 0);
  binaryHeader.writeUInt32LE(BIN_CHUNK, 4);
  return Buffer.concat([header, json, padding, binaryHeader, ...chunks]);
}

const [source, destination] = process.argv.slice(2);
assert.ok(source && destination && process.argv.length === 4, 'Uso: node tools/compact-glb-images.mjs origem.glb destino.glb');
const input = readGlb(source);
const packed = compactImages(input);
writeFileSync(destination, packed);
console.log(`GLB: ${input.bytes.length.toLocaleString('pt-BR')} → ${packed.length.toLocaleString('pt-BR')} bytes.`);
