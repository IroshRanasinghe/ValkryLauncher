import * as db from './db.js';
import { ago, carState, change, cleanCode, groupCode, isUnitCode, toUpdate, withDraft } from './logic.js';

const $ = id => document.getElementById(id);
const catalog = await (await fetch('catalog.json')).json();
const pictures = { sideDock: 'img/sideDock.jpg', skyline: 'img/skyline.jpg' };
const picture = l => pictures[l] ?? `img/${l}.webp`;
const OFFERED = 'offeredLayouts';

/** An element. Text is always set as text, never as HTML. */
function h(tag, props = {}, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (k in e && !k.startsWith('aria')) e[k] = v;
    else e.setAttribute(k, v);
  }
  e.append(...kids.flat().filter(k => k != null && k !== false));
  return e;
}

const icons = {
  fleet: '<path d="M12 3v3m0 12v3M3 12h3m12 0h3"/><circle cx="12" cy="12" r="6"/><circle cx="12" cy="12" r="1.5"/>',
  car: '<path d="M4 16v-4l2-5h12l2 5v4zM4 12h16M6 16v2m12-2v2"/>',
  out: '<path d="M14 4h5v16h-5M4 12h11m-4-4 4 4-4 4"/>',
  lock: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  open: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 7.500-2"/>',
  go: '<path d="m9 5 7 7-7 7"/>',
};
/** The drawings above are fixed text, so this is the one place HTML is set. */
function icon(name) {
  const e = h('span', { className: 'icon', 'aria-hidden': 'true' });
  e.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">${icons[name]}</svg>`;
  return e;
}

/** The page is lit by the accent sent to the cars, or by the layout's own colour. */
const layoutLight = { neon: '#b76bff', skyline: '#ff8f45', sideDock: '#ff8f45' };
const light = (layout, accent) => document.documentElement.style.setProperty('--glow', catalog.accents[accent] ?? layoutLight[layout] ?? '#3fb6ff');

let toastTimer;
function toast(text) {
  $('toast').textContent = text;
  $('toast').classList.add('on');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $('toast').classList.remove('on'), 4000);
}

/** Runs something that writes, and says so when it fails. */
async function attempt(f) {
  try { await f(); return true; } catch (e) {
    console.error(e);
    toast(/permission/i.test(e.code + e.message) ? 'You don\'t have permission to do that' : 'That didn\'t work. Check your internet and try again.');
    return false;
  }
}

const logo = () => h('div', { className: 'logo' }, h('img', { src: 'img/icon.svg', alt: '' }), h('span', {}, 'Valkry ', h('b', {}, 'Control')));

/** The head unit standing on a lit floor. */
const headUnit = layout => h('div', { className: 'scene' }, h('div', { className: 'floor' }),
  h('div', { className: 'unit', id: 'unit' },
    h('img', { id: 'screen', src: picture(layout), alt: `${catalog.layouts[layout]} layout` }),
    h('img', { className: 'mirror', id: 'mirror', src: picture(layout), alt: '' })));

// ---- Signing in ----

function loginPage() {
  const error = h('p', { className: 'bad', role: 'alert' });
  const email = h('input', { id: 'email', type: 'email', autocomplete: 'username', required: true });
  const password = h('input', { id: 'password', type: 'password', autocomplete: 'current-password', required: true });
  const button = h('button', { className: 'btn go' }, 'Sign in');
  $('app').replaceChildren(h('div', { className: 'gate' }, headUnit('neon'), h('div', { className: 'login panel' }, logo(), h('h1', {}, 'Sign in'),
    h('form', {
      onsubmit: async e => {
        e.preventDefault();
        button.disabled = true;
        error.textContent = '';
        try { await db.signIn(email.value.trim(), password.value); } catch (x) {
          error.textContent = x.code === 'auth/network-request-failed' ? 'No internet connection.'
            : x.code === 'auth/too-many-requests' ? 'Too many tries. Wait a few minutes.'
            : 'That email and password don\'t match.';
          button.disabled = false;
        }
      },
    },
    h('label', {}, 'Email', email), h('label', {}, 'Password', password), error, button,
    h('button', {
      type: 'button', className: 'btn',
      onclick: async () => {
        if (!email.reportValidity()) return;
        await db.resetPassword(email.value.trim()).catch(() => {});
        toast('If that account exists, a reset link is on its way');
      },
    }, 'Forgot password')))));
  light('neon');
}

function notAdminPage(user) {
  $('app').replaceChildren(h('div', { className: 'login panel' }, logo(), h('h1', {}, 'Not an administrator yet'),
    h('p', { className: 'soft', style: 'margin-top:12px' }, 'You\'re signed in, but this account can\'t change anything. Ask an administrator to add this ID under “admins” in the database:'),
    h('code', {}, user.uid),
    h('div', { className: 'row' },
      h('button', { className: 'btn go', onclick: () => location.reload() }, 'Try again'),
      h('button', { className: 'btn', onclick: db.signOut }, 'Sign out'))));
}

// ---- State ----

let stops = [];
let all = null, mine = {}, units = {}, statuses = {};
let draft = {}, draftFor = '';

/** '' = all cars, a code = that car, 'cars' = the list. */
const place = () => {
  const p = location.hash.slice(1);
  return p === 'cars' ? 'cars' : p.startsWith('car/') ? p.slice(4) : '';
};
const saved = code => (code ? mine[code] : all)?.settings ?? {};

function startAdmin() {
  let loaded = 0;
  const on = (path, set) => {
    let first = true;
    stops.push(db.watch(path, v => {
      set(v);
      if (first) { first = false; loaded++; }
      if (loaded < 4) return;
      if (!$('main')) { frame(); render(); return; }
      // Cars check in all the time: leave an open settings page alone.
      path === 'status' && place() !== 'cars' ? showStatus() : render();
    }, e => { console.error(e); toast('Lost access to the database. Reload the page.'); }));
  };
  on('config/global', v => all = v);
  on('config/units', v => mine = v ?? {});
  on('units', v => units = v ?? {});
  on('status', v => statuses = v ?? {});
  const clock = setInterval(() => { if ($('main')) place() === 'cars' ? render() : showStatus(); }, 60e3);
  stops.push(() => clearInterval(clock));
}

// ---- Page ----

function frame() {
  const link = (href, name, text) => h('a', { href }, icon(name), text);
  $('app').replaceChildren(
    h('header', {}, logo(),
      h('nav', { id: 'nav', 'aria-label': 'Main' }, link('#', 'fleet', 'All cars'), link('#cars', 'car', 'Single cars')),
      h('button', { className: 'round', title: 'Sign out', 'aria-label': 'Sign out', onclick: () => leave() && db.signOut() }, icon('out'))),
    h('main', { id: 'main' }),
    h('div', { id: 'send', className: 'send', hidden: true }));
}

function render() {
  if (!$('main')) return;
  const at = place();
  if (at !== draftFor) { draft = {}; draftFor = at; $('main').replaceChildren(); }
  const [first, second] = $('nav').children;
  first.toggleAttribute('aria-current', at === '');
  second.toggleAttribute('aria-current', at !== '');
  // Drawing again must not lose the keyboard's place.
  const focused = document.activeElement?.id;
  const strips = ['tiles', 'tabs'].map(id => [id, $(id)?.scrollLeft ?? 0]);
  if (at === 'cars') carsPage();
  else if (at && !units[at]) $('main').replaceChildren(h('p', { className: 'center' }, 'This car isn\'t in the list.'));
  else settingsPage(at);
  for (const [id, x] of strips) if ($(id)) $(id).scrollLeft = x;
  if (focused && document.activeElement?.id !== focused) $(focused)?.focus({ preventScroll: true });
  sendBar(at);
}

const leave = () => !Object.keys(draft).length || confirm('Leave without sending your changes?');

let hash = location.hash;
addEventListener('hashchange', () => {
  if (location.hash === hash) return;
  if (!leave()) { history.replaceState(null, '', hash || '#'); return; }
  hash = location.hash;
  render();
  scrollTo(0, 0);
});
addEventListener('beforeunload', e => { if (Object.keys(draft).length) e.preventDefault(); });

// ---- Settings, for all cars or one ----

let tab = 0, lastLayout = '';

function settingsPage(code) {
  const now = withDraft(saved(code), draft);
  const base = code ? withDraft(saved(''), {}) : {};
  const set = (key, next) => { draft = change(saved(code), draft, key, next); render(); };
  const ctx = { now, base, set, code };
  const layout = now.layout?.v ?? base.layout?.v ?? 'classic';
  light(layout, now.accent?.v ?? base.accent?.v);

  const groups = catalog.groups.map(g => ({ ...g, settings: g.settings.filter(s => s.key !== 'layout') }));
  const own = g => g.settings.filter(s => now[s.key]).length;
  const tabButton = (g, i) => h('button', {
    id: `tab-${i}`, role: 'tab', 'aria-selected': String(i === tab), 'aria-controls': 'deck',
    className: g.settings.some(s => s.key in draft) ? 'unsent' : '',
    onclick: () => { tab = i; render(); },
  }, g.title, own(g) > 0 && h('b', { title: `${own(g)} set by you` }, own(g)));

  const scene = headUnit(layout);
  if (lastLayout && lastLayout !== layout) scene.classList.add('swap');
  lastLayout = layout;

  $('main').replaceChildren(
    h('section', { className: 'hero' },
      scene,
      h('div', { className: 'brief' },
        h('h1', {}, code ? units[code].name : 'All cars'),
        h('p', { className: 'soft', id: 'status' }),
        h('div', { id: 'gauge', className: 'gauge' }),
        layoutState(ctx),
        code && h('div', { className: 'row' },
          h('button', { className: 'btn', onclick: () => rename(code) }, 'Rename'),
          h('button', { className: 'btn danger', onclick: () => removeCar(code) }, 'Remove car')))),
    layoutStrip(ctx),
    h('section', { className: 'console panel' },
      h('div', { className: 'tabs', id: 'tabs', role: 'tablist', 'aria-label': 'Settings' }, groups.map(tabButton)),
      h('div', { className: 'deck', id: 'deck', role: 'tabpanel', 'aria-labelledby': `tab-${tab}` },
        groups[tab].settings.map(s => control(s, ctx)))));
  showStatus();
}

function lockButton(key, { now, set }) {
  const on = now[key].lock;
  return h('button', {
    id: `lock-${key}`, className: 'lock', 'aria-pressed': String(on),
    onclick: () => set(key, { ...now[key], lock: !on }),
  }, icon(on ? 'lock' : 'open'), on ? 'Locked' : 'Driver can change it');
}

function control(s, ctx) {
  const { now, base, set, code } = ctx;
  const mine = now[s.key];
  const general = code && base[s.key];
  const generalName = general && s.options.find(o => o[0] === general.v)?.[1];
  const untouched = general ? `All cars: ${generalName}` : 'Driver decides';
  const pick = i => set(s.key, i === '' ? null : { v: s.options[i][0], lock: mine?.lock ?? false });
  const id = `set-${s.key}`;

  let input;
  if (s.key === 'accent') {
    input = h('div', { className: 'swatches', role: 'group', 'aria-labelledby': `${id}-name` },
      h('button', { id, className: 'chip', 'aria-pressed': String(!mine), onclick: () => pick('') }, untouched),
      s.options.map(([v, name], i) => h('button', {
        id: `${id}-${i}`, className: `swatch${catalog.accents[v] ? '' : ' rainbow'}`, title: name, 'aria-label': name,
        'aria-pressed': String(mine?.v === v), style: `--c:${catalog.accents[v] ?? '#fff'}`, onclick: () => pick(i),
      })));
  } else if (s.options.length <= 4) {
    input = h('div', { className: 'seg', role: 'group', 'aria-labelledby': `${id}-name` },
      h('button', { id, 'aria-pressed': String(!mine), onclick: () => pick('') }, untouched),
      s.options.map(([v, name], i) => h('button', { id: `${id}-${i}`, 'aria-pressed': String(mine?.v === v), onclick: () => pick(i) }, name)));
  } else {
    input = h('select', { id, 'aria-labelledby': `${id}-name`, className: mine ? 'on' : '', onchange: e => pick(e.target.value) },
      h('option', { value: '' }, untouched),
      s.options.map(([v, name], i) => h('option', { value: i, selected: mine?.v === v }, name)));
  }
  return h('div', { className: `set${mine ? ' on' : ''}${s.key === 'accent' ? ' wide' : ''}` },
    h('div', { className: 'top' },
      h('h3', { id: `${id}-name` }, s.label),
      s.key in draft && h('span', { className: 'flag' }, 'Not sent')),
    s.help && h('p', { className: 'small soft' }, s.help),
    input,
    mine && lockButton(s.key, ctx));
}

/** Which layout cars get, and whether drivers can leave it. */
function layoutState(ctx) {
  const { now, base, set, code } = ctx;
  const chosen = now.layout?.v, general = base.layout?.v;
  const text = chosen ? `${catalog.layouts[chosen]} layout`
    : general ? `${catalog.layouts[general]} layout, as for all cars` : 'Drivers pick their own layout';
  return h('div', { className: 'layoutstate' },
    h('p', {}, text, 'layout' in draft && h('span', { className: 'flag' }, 'Not sent')),
    chosen && h('div', { className: 'row' }, lockButton('layout', ctx),
      h('button', { id: 'clearlayout', className: 'btn', onclick: () => set('layout', null) },
        code && general ? `Use ${catalog.layouts[general]}, as for all cars` : 'Let drivers decide')));
}

function layoutStrip({ now, base, set, code }) {
  const names = Object.keys(catalog.layouts);
  const chosen = now.layout?.v, shown = chosen ?? base.layout?.v;
  const offered = now[OFFERED]?.v ?? base[OFFERED]?.v ?? names;
  const choose = l => {
    if (l === chosen) return;
    set('layout', { v: l, lock: now.layout?.lock ?? false });
    // Drivers must be able to have the layout you send.
    if (!offered.includes(l)) offer(l, true);
  };
  const offer = (l, yes) => {
    const next = names.filter(n => n === l ? yes : offered.includes(n));
    if (!next.length) { toast('Drivers need at least one layout'); render(); return; }
    set(OFFERED, next.length === names.length && !(code && base[OFFERED]) ? null : { v: next, lock: true });
  };
  return h('section', { className: 'layouts' },
    h('div', { className: 'top' }, h('h2', {}, 'Home layouts'), OFFERED in draft && h('span', { className: 'flag' }, 'Not sent'),
      h('p', { className: 'small soft' }, 'Tap one to choose it. Switch one off to hide it from drivers.')),
    h('div', { className: 'tiles', id: 'tiles' }, names.map(l => {
      const on = offered.includes(l);
      return h('div', { className: `tile${on ? '' : ' no'}` },
        h('button', { id: `layout-${l}`, 'aria-pressed': String(l === shown), onclick: () => choose(l) },
          h('img', { src: picture(l), alt: '' }), h('span', {}, catalog.layouts[l])),
        h('label', { className: 'switch small' },
          h('input', { id: `offer-${l}`, type: 'checkbox', checked: on, disabled: on && l === shown, onchange: e => offer(l, e.target.checked) }),
          on ? 'Drivers can pick it' : 'Hidden'));
    })));
}

/** The line under the title: kept apart so cars checking in don't redraw the page. */
function showStatus() {
  const el = $('status'), code = place();
  if (!el) return;
  const now = Date.now();
  const ring = (part, big, small, kind) => $('gauge').replaceChildren(
    h('i', { className: kind, style: `--p:${part * 100}%` }, h('b', {}, big)), h('span', {}, small));
  if (code) {
    const s = statuses[code], c = carState(s, all?.rev, mine[code]?.rev, now);
    el.textContent = `Unit ${groupCode(code)}. These settings win over the ones for all cars.`;
    ring(c.kind === 'new' ? 0 : c.text === 'Up to date' ? 1 : .5, c.text === 'Up to date' ? '✓' : '…',
      s ? `${c.text}. Seen ${ago(s.seen, now)} on ${catalog.layouts[s.layout] ?? s.layout}.` : c.text, c.kind);
    return;
  }
  const codes = Object.keys(units);
  const done = codes.filter(c => statuses[c]?.revAll === (all?.rev ?? 0)).length;
  el.textContent = 'What you send here goes to every car with the launcher.';
  $('gauge').hidden = !codes.length;
  if (codes.length) ring(done / codes.length, `${done}/${codes.length}`, 'listed cars are up to date', done === codes.length ? 'ok' : 'wait');
}

function sendBar(code) {
  const n = Object.keys(draft).length, bar = $('send');
  bar.hidden = !n || code === 'cars';
  if (bar.hidden) return;
  const go = h('button', {
    id: 'sendbutton', className: 'btn go',
    onclick: async () => {
      go.disabled = true;
      const sending = draft;
      const ok = await attempt(() => db.update(code ? `config/units/${code}` : 'config/global', toUpdate(sending, Date.now())));
      // Something changed meanwhile stays in the bar.
      if (ok) {
        for (const k of Object.keys(sending)) if (draft[k] === sending[k]) delete draft[k];
        toast(code ? `Sent to ${units[code]?.name ?? 'the car'}` : 'Sent to all cars');
      }
      render();
    },
  }, code ? 'Send to car' : 'Send to all cars');
  bar.replaceChildren(h('div', {}, h('p', {}, n === 1 ? '1 change' : `${n} changes`),
    h('button', { className: 'btn', onclick: () => { draft = {}; render(); } }, 'Discard'), go));
}

// ---- Cars ----

function carsPage() {
  if (!$('cars')) {
    const error = h('p', { className: 'bad small', role: 'alert', hidden: true });
    const name = h('input', { id: 'newname', maxLength: 60, required: true, placeholder: 'Nimal\'s Aqua' });
    const code = h('input', { id: 'newcode', required: true, autocomplete: 'off', autocapitalize: 'characters', placeholder: 'ABCD-1234' });
    const fail = text => { error.textContent = text; error.hidden = !text; };
    $('main').replaceChildren(
      h('div', { className: 'head' }, h('div', {}, h('h1', {}, 'Single cars'),
        h('p', { className: 'soft' }, 'Add a car to give it its own settings and see whether it\'s up to date. Cars you don\'t add still get the settings for all cars.'))),
      h('form', {
        className: 'add panel',
        onsubmit: async e => {
          e.preventDefault();
          const c = cleanCode(code.value), n = name.value.trim();
          if (!n) return fail('Give the car a name.');
          if (!await isUnitCode(c)) return fail('That isn\'t a unit code. Check it against the one on the head unit.');
          if (units[c]) return fail(`That car is already here as ${units[c].name}.`);
          fail('');
          if (await attempt(() => db.update(`units/${c}`, { name: n, addedAt: Date.now() }))) {
            e.target.reset();
            toast(`${n} added`);
          }
        },
      },
      h('label', {}, 'Name', name), h('label', {}, 'Unit code', code), h('button', { className: 'btn go' }, 'Add car'), error,
      h('p', { className: 'soft small' }, 'The unit code is on the head unit under Settings, App, Online settings.')),
      h('div', { id: 'cars', className: 'cars' }));
  }
  light();
  const now = Date.now();
  const list = Object.entries(units).sort((a, b) => a[1].name.localeCompare(b[1].name));
  $('cars').replaceChildren(...list.length ? list.map(([code, u]) => {
    const s = statuses[code], c = carState(s, all?.rev, mine[code]?.rev, now);
    const own = Object.keys(saved(code)).length;
    return h('a', { id: `car-${code}`, className: `car ${c.kind}`, href: `#car/${code}` }, h('i'),
      h('span', {}, h('b', {}, u.name), h('span', { className: 'small soft' }, groupCode(code))),
      h('span', {}, c.text, s && h('span', { className: 'small soft', style: 'display:block' }, `Seen ${ago(s.seen, now)}`)),
      h('span', { className: 'small soft' }, [s && (catalog.layouts[s.layout] ?? s.layout), s?.version && `version ${s.version}`].filter(Boolean).join(', ')),
      h('span', { className: 'small' }, own ? `${own} own setting${own === 1 ? '' : 's'}` : 'Same as all cars'),
      icon('go'));
  }) : [h('p', { className: 'empty soft' }, 'No cars added yet.')]);
}

async function rename(code) {
  const name = prompt('Name of this car', units[code].name)?.trim().slice(0, 60);
  if (name) await attempt(() => db.update(`units/${code}`, { name }));
}

async function removeCar(code) {
  if (!confirm(`Remove ${units[code].name}? Its own settings are deleted, and it goes back to the settings for all cars.`)) return;
  draft = {};
  if (await attempt(() => db.update('', { [`units/${code}`]: null, [`config/units/${code}`]: null, [`status/${code}`]: null }))) {
    toast('Car removed');
    location.hash = '#cars';
  }
}

db.onUser(async user => {
  stops.forEach(f => f());
  stops = [];
  draft = {};
  all = null; mine = {}; units = {}; statuses = {};
  if (!user) return loginPage();
  $('app').replaceChildren(h('p', { className: 'center soft' }, 'Loading…'));
  let admin;
  try { admin = await db.read(`admins/${user.uid}`) === true; } catch (e) {
    console.error(e);
    $('app').replaceChildren(h('p', { className: 'center' }, 'Can\'t reach the database. Check your internet and reload.'));
    return;
  }
  admin ? startAdmin() : notAdminPage(user);
});

// The head unit leans a little towards the pointer.
if (matchMedia('(hover: hover) and (prefers-reduced-motion: no-preference)').matches) {
  addEventListener('pointermove', e => {
    const u = $('unit');
    if (!u) return;
    u.style.setProperty('--ry', `${(e.clientX / innerWidth - .5) * 9}deg`);
    u.style.setProperty('--rx', `${(.5 - e.clientY / innerHeight) * 5}deg`);
  }, { passive: true });
}
