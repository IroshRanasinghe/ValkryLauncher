// The parts with no page and no database, so `npm test` can check them.

// Must match lib/services/licence_code.dart.
const letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

export const cleanCode = typed => typed.toUpperCase()
  .replace(/[^0-9A-Z]/g, '').replace(/[IL]/g, '1').replace(/O/g, '0');

export const groupCode = code => code.replace(/(.{4})(?=.)/g, '$1-');

/** The last letter of a unit code catches typing mistakes. */
export async function isUnitCode(typed) {
  const c = cleanCode(typed);
  if (c.length !== 8) return false;
  const bytes = new TextEncoder().encode(`valkry-check:${c.slice(0, 7)}`);
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  return letters[hash[0] >> 3] === c[7];
}

export const same = (a, b) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);

/** Saved settings with the unsent changes on top. A change to null takes the setting away. */
export function withDraft(saved, draft) {
  const out = {};
  for (const [k, s] of Object.entries(saved ?? {})) out[k] = { v: s.v, lock: s.lock };
  for (const [k, s] of Object.entries(draft)) s ? out[k] = s : delete out[k];
  return out;
}

/** [draft] with one setting changed; a change back to what is saved is no change. */
export function change(saved, draft, key, next) {
  const was = saved?.[key];
  const out = { ...draft };
  if (same(next, was && { v: was.v, lock: was.lock })) delete out[key];
  else out[key] = next;
  return out;
}

/** What to write under config/…. Only changed settings, so two people don't undo each other. */
export function toUpdate(draft, now) {
  const out = { rev: now };
  for (const [k, s] of Object.entries(draft)) {
    out[`settings/${k}`] = s && { v: s.v, lock: s.lock, at: now };
  }
  return out;
}

/** Whether a car has the latest settings. Cars check in every 5 minutes while connected. */
export function carState(status, revAll, revMine, now) {
  if (!status) return { kind: 'new', text: 'Not connected yet' };
  const current = status.revAll === (revAll ?? 0) && status.revMine === (revMine ?? 0);
  const online = now - status.seen < 11 * 60e3;
  if (current) return { kind: online ? 'ok' : 'off', text: 'Up to date' };
  return online
    ? { kind: 'wait', text: 'Applies once parked' }
    : { kind: 'off', text: 'Updates when it\'s next online' };
}

export function ago(ms, now) {
  const m = Math.max(0, Math.round((now - ms) / 60e3));
  if (m < 2) return 'just now';
  if (m < 60) return `${m} min ago`;
  const h = Math.round(m / 60);
  if (h < 24) return `${h} h ago`;
  const d = Math.round(h / 24);
  return d === 1 ? 'yesterday' : `${d} days ago`;
}
