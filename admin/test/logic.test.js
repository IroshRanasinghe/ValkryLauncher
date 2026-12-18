import test from 'node:test';
import assert from 'node:assert/strict';
import * as l from '../public/logic.js';

test('unit codes', async () => {
  assert.equal(l.cleanCode(' 7kq2-m9xo '), '7KQ2M9X0');
  assert.equal(l.groupCode('7KQ2M9XT'), '7KQ2-M9XT');
  assert.equal(await l.isUnitCode('ABC'), false);
  // Exactly one last letter fits each code.
  const fits = [];
  for (const c of '0123456789ABCDEFGHJKMNPQRSTVWXYZ') if (await l.isUnitCode('7KQ2M9X' + c)) fits.push(c);
  assert.equal(fits.length, 1);
});

test('drafts', () => {
  const saved = { layout: { v: 'neon', lock: false, at: 1 }, miles: { v: true, lock: true, at: 1 } };
  let d = l.change(saved, {}, 'layout', { v: 'halo', lock: false });
  assert.deepEqual(d, { layout: { v: 'halo', lock: false } });
  d = l.change(saved, d, 'miles', null);
  assert.deepEqual(l.withDraft(saved, d), { layout: { v: 'halo', lock: false } });
  assert.deepEqual(l.toUpdate(d, 9), {
    rev: 9, 'settings/layout': { v: 'halo', lock: false, at: 9 }, 'settings/miles': null,
  });
  d = l.change(saved, d, 'layout', { v: 'neon', lock: false });
  assert.deepEqual(d, { miles: null });
  assert.deepEqual(l.change(saved, {}, 'theme', null), {});
});

test('car state', () => {
  const now = 1e9, s = { revAll: 5, revMine: 0, seen: now - 60e3 };
  assert.equal(l.carState(null, 5, undefined, now).kind, 'new');
  assert.equal(l.carState(s, 5, undefined, now).kind, 'ok');
  assert.equal(l.carState(s, 6, undefined, now).kind, 'wait');
  assert.equal(l.carState({ ...s, seen: now - 36e5 }, 6, 0, now).text, 'Updates when it\'s next online');
  assert.equal(l.ago(now - 3 * 60e3, now), '3 min ago');
});
