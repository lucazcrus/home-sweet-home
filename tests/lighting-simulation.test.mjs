import test from 'node:test';
import assert from 'node:assert/strict';
import { DINING_PENDANT, initialLighting, lightingForRoom, updateLighting } from '../src/lighting-simulation.ts';

test('Dinner applies only inside the living room and preserves the prior global mode', () => {
  const day = updateLighting(initialLighting, { type: 'apply-preset', preset: 'dinner' });
  assert.deepEqual(lightingForRoom(day, true), { dinner: true, night: true, level: 82 });
  assert.deepEqual(lightingForRoom(day, false), { dinner: false, night: false, level: 0 });
  const night = updateLighting(initialLighting, { type: 'apply-preset', preset: 'night' });
  const dinner = updateLighting(night, { type: 'apply-preset', preset: 'dinner' });
  assert.deepEqual(lightingForRoom(dinner, false), { dinner: false, night: true, level: 100 });
  assert.equal(updateLighting(dinner, { type: 'apply-preset', preset: 'dinner' }), dinner);
});

test('the pendant accepts a serializable level override and presets restore defaults', () => {
  const command = level => ({ type: 'set-light-level', id: DINING_PENDANT, level });
  const dinner = updateLighting(initialLighting, { type: 'apply-preset', preset: 'dinner' });
  const off = updateLighting(dinner, command(-10));
  assert.equal(lightingForRoom(off, true).level, 0);
  assert.equal(updateLighting(off, command(0)), off);
  assert.equal(updateLighting(off, command(Infinity)), off);
  assert.equal(updateLighting(off, { ...command(20), id: 'unknown' }), off);
  assert.equal(updateLighting(off, command(110)).pendantLevel, 100);
  assert.equal(updateLighting(off, command(35.5)).pendantLevel, 36);
  assert.deepEqual(updateLighting(off, { type: 'apply-preset', preset: 'dinner' }), dinner);
});
