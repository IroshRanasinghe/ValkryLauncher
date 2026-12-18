// Who may read and write what. Needs the emulators, which `npm test` starts.
import test from 'node:test';
import assert from 'node:assert/strict';

const db = 'http://127.0.0.1:9000', ns = 'ns=demo-valkry-default-rtdb';

/** The answer's status. [as]: a sign-in token, 'owner' to skip the rules, or nobody. */
async function call(method, path, body, as) {
  const url = `${db}/${path}.json?${ns}${as && as !== 'owner' ? `&auth=${as}` : ''}`;
  const r = await fetch(url, {
    method, body: body === undefined ? undefined : JSON.stringify(body),
    headers: as === 'owner' ? { Authorization: 'Bearer owner' } : {},
  });
  await r.text();
  return r.status;
}

async function account() {
  const r = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `${crypto.randomUUID()}@example.com`, password: 'secret123', returnSecureToken: true }),
  });
  const { idToken, localId } = await r.json();
  return { token: idToken, uid: localId };
}

const code = '7KQ2M9XT', other = '7KQ2M9X0';
const setting = { v: 'neon', lock: false, at: 1 };
const status = { version: '1.0.6', layout: 'neon', revAll: 1, revMine: 0, seen: { '.sv': 'timestamp' } };

test('rules', async t => {
  await call('PUT', '', null, 'owner');
  const admin = await account(), stranger = await account();
  await call('PUT', `admins/${admin.uid}`, true, 'owner');
  const ok = async (...a) => assert.equal(await call(...a), 200, a.join(' '));
  const no = async (...a) => assert.equal(await call(...a), 401, a.join(' '));

  await t.test('an administrator can change settings and cars', async () => {
    await ok('PATCH', 'config/global', { rev: 1, 'settings/layout': setting }, admin.token);
    await ok('PATCH', 'config/global', { rev: 2, 'settings/offeredLayouts': { v: ['neon', 'halo'], lock: true, at: 1 } }, admin.token);
    await ok('PATCH', `units/${code}`, { name: 'Van 1', addedAt: 1 }, admin.token);
    await ok('PATCH', `units/${code}`, { name: 'Van 2' }, admin.token);
    await ok('PATCH', `config/units/${code}`, { rev: 1, 'settings/miles': { v: true, lock: true, at: 1 } }, admin.token);
    for (const p of ['units', 'status', 'config/units']) await ok('GET', p, undefined, admin.token);
  });
  await t.test('nobody else can', async () => {
    for (const who of [undefined, stranger.token]) {
      await no('PATCH', 'config/global', { rev: 3 }, who);
      await no('PATCH', `config/units/${code}`, { rev: 3 }, who);
      await no('PUT', `units/${other}`, { name: 'x', addedAt: 1 }, who);
      for (const p of ['', 'units', 'status', 'config/units', 'admins']) await no('GET', p, undefined, who);
    }
    await no('PUT', `admins/${stranger.uid}`, true, stranger.token);
    await no('PUT', `admins/${stranger.uid}`, true, admin.token);
  });
  await t.test('a car reads its settings and reports only if it was added', async () => {
    await ok('GET', 'config/global');
    await ok('GET', `config/units/${code}`);
    await ok('PUT', `status/${code}`, status);
    await no('PUT', `status/${other}`, status);
    await no('PUT', `status/${code}`, { ...status, junk: 'x' });
    await no('PUT', `status/${code}`, { ...status, version: 'x'.repeat(50) });
    await no('PUT', `status/${code}`, null);
    await no('GET', `status/${code}`);
  });
  await t.test('damaged settings are refused', async () => {
    await no('PATCH', 'config/global', { 'settings/layout': { v: 'neon' } }, admin.token);
    await no('PATCH', 'config/global', { 'settings/layout': { ...setting, v: 'x'.repeat(99) } }, admin.token);
    await no('PUT', 'units/abc', { name: 'x', addedAt: 1 }, admin.token);
  });
  await t.test('removing a car', async () => {
    await ok('PATCH', '', { [`units/${code}`]: null, [`config/units/${code}`]: null, [`status/${code}`]: null }, admin.token);
  });
});
