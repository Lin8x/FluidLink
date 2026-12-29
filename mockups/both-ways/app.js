/* FluidLink "both ways" mockup. Plain script, no framework. Everything is simulated and made up.
   S.pc / S.ph: what each device lets the other do (see, control, ask first). Each is changed only on that device.
   S.live: '' | 'pc' (the phone shows the computer) | 'phone' (the computer shows the phone). */
{
const $ = s => document.querySelector(s);
const I = (n, c = '') => `<span class="i ${c}" aria-hidden="true">${n}</span>`;
const btn = (l, a, c = '', ic = '') => `<button class="btn ${c}" data-a="${a}">${ic ? I(ic) : ''}${l}</button>`;
const ib = (ic, l, a) => `<button class="ib" data-a="${a}" title="${l}" aria-label="${l}">${I(ic)}</button>`;
const tog = (ic, t, s, a, on, dis) => `<button class="row" role="switch" aria-checked="${on}" data-a="${a}" ${dis ? 'disabled style="opacity:.45"' : ''}>${I(ic)}<span class="tx"><b>${t}</b><small>${s}</small></span><span class="sw"></span></button>`;
const W = 800, H = 500, narrow = matchMedia('(max-width:900px)');
let S, tab = 'phone', timer;
const start = v => {
  $('#toast').innerHTML = '';
  const known = v === 'always' || v === 'live';
  S = {v, pc: {see: v !== 'off', ctl: true, ask: !known}, ph: {see: true, ctl: true}, granted: known, live: v === 'live' ? 'pc' : '', wait: '', dlg: '',
    page: 'fl', win: v === 'live' ? 'notes' : 'fl', why: '', locked: v === 'locked', x: 400, y: 230, zoom: 1, land: false, keys: false, mon: 1, ctrl: false, shift: false, right: false, pick: '', text: 'Shopping\n- oat milk\n- light bulbs\n'};
  tab = v === 'off' ? 'desk' : 'phone';
};
const toast = t => { $('#toast').innerHTML = `<div class="toast">${t}</div>`; clearTimeout(timer); timer = setTimeout(() => $('#toast').innerHTML = '', 3800); };

/* ---------- FluidLink's Screen page: the same on both devices ---------- */
const mine = (k, other, here) => {
  const p = S[k];
  return `<h3>${here}</h3><div class="card">${tog('visibility', `${other} can see it`, p.see ? 'On' : 'Off. Nothing is shown', k + 'see', p.see)}${tog('touch_app', `${other} can control it`, p.ctl ? (k === 'pc' ? 'Mouse and keyboard' : 'Taps and typing') : 'Look only', k + 'ctl', p.see && p.ctl, !p.see)}${k === 'pc'
    ? tog('front_hand', 'Ask here first', p.ask ? 'Someone at this PC has to allow it' : 'Off. You can connect when nobody is here', 'pcask', p.see && p.ask, !p.see) : ''}</div>${k === 'ph' ? '<p class="mut">Android always asks you before it shows this phone.</p>' : ''}`;
};

/* ---------- computer ---------- */
const deskFl = () => `<div class="body"><div class="col">${S.wait === 'phone' ? `<h2>Tap Share screen on the phone</h2><p class="mut">Android asks this each time.</p>${btn('Cancel', 'cancel')}`
  : `<h2>Maya’s phone</h2>${S.ph.see ? btn('Show the phone here', 'seephone', 'p', 'cast') : `<div class="note">${I('visibility_off')}<div>Maya’s phone doesn’t show its screen. Turn it on in FluidLink there.</div></div>`}`}${mine('pc', 'Maya’s phone', 'This PC’s screen')}</div></div>`;
const wins = {
  fl: ['FluidLink', () => S.live === 'phone' ? `<div class="body" style="display:flex;flex-direction:column;align-items:center;padding:0 12px 10px"><div class="mini">9:41</div><p class="mut" style="font-size:14px">${S.ph.ctl ? 'Click and type to use the phone' : 'Look only. Control is off on the phone'}</p><div>${btn('Stop', 'stop', 's e')}</div></div>` : deskFl()],
  files: ['Files', () => `<div class="files">${['Documents', 'Music', 'Pictures', 'Projects', 'Videos', 'Downloads'].map(f => `<button data-a="pick:${f}" class="${S.pick === f ? 'on' : ''}">${I('folder', 'f')}${f}</button>`).join('')}</div>`],
  notes: ['Notes', () => `<div class="note-t">${S.text}<i></i></div>`],
};
const dlg = {
  ask: () => `<h2>Maya’s phone wants to use this PC</h2><p class="mut">It will see this screen${S.pc.ctl ? ' and can click and type' : ', but not click'}. You can stop it at any time.</p>${btn('Allow this time', 'once', 'p w100')}${btn('Always allow Maya’s phone', 'always', 'w100')}<p class="mut" style="font-size:14px">Always allow lets you connect when nobody is at this PC.</p>${btn('Don’t allow', 'deny', 't')}`,
  portal: () => `<p class="mut" style="font-size:14px">Your desktop asks, not FluidLink</p><h2>Remote control requested</h2><p class="mut">FluidLink wants to share your screens and control your mouse and keyboard.</p><p>${I('check_box', 'f')} Allow restoring on future sessions</p><div class="end">${btn('Cancel', 'deny', 't')}${btn('Share', 'portalok', 'p')}</div>`,
};
const desk = () => {
  if (S.locked) return `<div class="lockv">${I('lock')}<h2>9:41</h2>${btn('Unlock', 'unlock', 's')}</div>`;
  const w = S.mon === 2 ? null : wins[S.win];
  return `${w ? `<div class="w"><div class="wt">${S.win === 'fl' ? '<img src="logo.svg" alt="">' : ''}${w[0]}${ib('close', 'Close', 'close')}</div>${w[1]()}</div>` : ''}
  <div class="task">${S.mon === 2 ? '<span>Screen 2</span>' : `<button data-a="w:fl" class="${S.win === 'fl' ? 'on' : ''}" aria-label="FluidLink"><img src="logo.svg" alt=""></button><button data-a="w:files" class="${S.win === 'files' ? 'on' : ''}" aria-label="Files">${I('folder')}</button><button data-a="w:notes" class="${S.win === 'notes' ? 'on' : ''}" aria-label="Notes">${I('edit_note')}</button>`}<span class="t">9:41</span></div>
  ${S.live === 'pc' ? `<div class="pill">${I(S.pc.ctl ? 'touch_app' : 'visibility', 'f')}<span>Maya’s phone ${S.pc.ctl ? 'is using' : 'sees'} this PC</span>${btn('Stop', 'stop', 'e')}</div><svg class="cur" viewBox="0 0 22 22" aria-hidden="true"><path d="M4 1v16l4.3-3.8 2.8 6.3 2.9-1.3-2.8-6.1H17z" fill="#fff" stroke="#000" stroke-width="1.4"/></svg>` : ''}
  ${S.dlg && dlg[S.dlg] ? `<div class="over"><div class="dlg" role="dialog">${dlg[S.dlg]()}</div></div>` : ''}`;
};

/* ---------- phone ---------- */
const bar = () => `<div class="sb"><span>9:41${S.live === 'phone' ? `<button class="chip" data-a="stop" aria-label="Stop sharing the screen">${I('cast', 'f')}Stop</button>` : ''}</span><span>${I('wifi')} ${I('battery_5_bar')}</span></div>`;
const APPS = [['Photos', 'photo_library', '#a83bd1'], ['Messages', 'chat', '#168a4a'], ['Maps', 'map', '#1f7a68']];
const view = () => `<div class="pcview" id="view"><div class="pc" id="mirror">${desk()}</div></div>`;
const tool = (ic, l, a, on, c = '') => `<button data-a="${a}" class="${c}" aria-label="${l}" title="${l}" ${on === undefined ? '' : `aria-pressed="${!!on}"`}>${I(ic)}${l}</button>`;
const keys = () => `<div class="kb"><div class="x">${['Esc', 'Tab', 'Ctrl', 'Alt', 'Win', '←', '↑', '↓', '→'].map(k => `<button data-a="k:${k}" ${k === 'Ctrl' ? `aria-pressed="${S.ctrl}"` : ''}>${k}</button>`).join('')}</div>${['qwertyuiop', 'asdfghjkl', 'zxcvbnm'].map((r, i) => `<div>${i === 2 ? `<button class="g" data-a="k:Shift" aria-pressed="${S.shift}" aria-label="Shift">${I('shift')}</button>` : ''}${[...r].map(c => `<button data-a="k:${c}">${S.shift ? c.toUpperCase() : c}</button>`).join('')}${i === 2 ? `<button class="g" data-a="k:Back" aria-label="Delete">${I('backspace')}</button>` : ''}</div>`).join('')}<div><button data-a="k:,">,</button><button class="sp" data-a="k:Space">Space</button><button data-a="k:.">.</button><button class="g" data-a="k:Enter" aria-label="Enter">${I('keyboard_return')}</button></div></div>`;
const livePc = () => {
  const c = S.pc.ctl;
  const tools = `<div class="pt">${c && !S.land ? tool('keyboard', 'Keys', 'keys', S.keys) : ''}${tool('zoom_in', 'Zoom', 'zoom', S.zoom > 1)}${tool('monitor', 'Screen ' + S.mon, 'mon')}${tool('screen_rotation', S.land ? 'Upright' : 'Turn', 'turn')}${tool('close', 'Stop', 'stop', undefined, 'e')}</div>`;
  if (S.land) return view() + tools;
  return `${bar()}<div class="top" style="min-height:48px">${ib('arrow_back', 'Back and stop', 'stop')}<b>Studio PC</b></div>${view()}${!c ? `<div class="empty"><div class="col mid">${I('visibility')}<h2>Look only</h2><p class="mut">Control is turned off on Studio PC.</p></div></div>` : S.keys ? keys() : `<div class="tp" id="tp"><p>Slide here to move the pointer, tap to click. Or tap right on the picture.</p></div><div class="lr">${btn('Left', 'click')}${btn('Right', 'rclick')}</div>`}${tools}`;
};
const empty = (ic, h, p, b) => `<div class="mid col" style="padding:18px 0 6px">${I(ic)}<h2>${h}</h2><p class="mut">${p}</p>${b}</div>`;
const flPhone = () => {
  if (S.live === 'pc') return livePc();
  const top = `${bar()}<div class="top">${ib('arrow_back', 'Back', 'home')}<b>Studio PC</b><span class="st">Connected</span></div>`;
  const e = S.wait === 'pc' ? empty('desktop_windows', 'Allow it on Studio PC', S.dlg === 'portal' ? 'The PC’s desktop asks once more. After that it remembers.' : 'A question is showing on its screen.', btn('Cancel', 'cancel'))
    : S.live === 'phone' ? empty('cast', 'Studio PC sees this phone', 'Sharing stops when the phone locks.', btn('Stop sharing', 'stop', 'e'))
    : !S.pc.see ? empty('visibility_off', 'Studio PC doesn’t show its screen', 'It’s turned off there. Turn it on in FluidLink on the PC, under Screen.', '')
    : S.why === 'locked' ? empty('lock', 'Studio PC is locked', 'Unlock it at the PC first, then try again.', btn('Try again', 'seepc', 'p'))
    : empty('desktop_windows', S.why || 'Use Studio PC from here', S.pc.ask ? 'Someone at the PC allows it. Choose “Always allow” there to connect when nobody is around.' : 'It opens right away, also when nobody is at the PC.', btn(S.why ? 'Try again' : 'Show the PC', 'seepc', 'p', 'desktop_windows'));
  return `${top}<div class="body" style="padding-top:0"><div class="col">${e}${mine('ph', 'Studio PC', 'This phone’s screen')}</div></div>`;
};
const phone = () => (S.page === 'home' ? `${bar()}<div class="home"><div class="clock">9:41<small>Tuesday, December 29</small></div><div class="apps">${APPS.map(([n, i, c]) => `<button data-a="none"><span class="ic" style="background:${c}">${I(i, 'f')}</span>${n}</button>`).join('')}<button data-a="flapp"><img src="logo.svg" alt="">FluidLink</button></div></div>` : flPhone())
  + (S.dlg === 'android' ? `<div class="over c"><div class="dlg" role="dialog"><h2>Share your screen with FluidLink?</h2><p class="mut">Studio PC will see everything on this phone, including passwords and messages.</p><div class="end">${btn('Cancel', 'deny', 't')}${btn('Share screen', 'share', 't')}</div></div></div>` : '');

/* ---------- what the buttons do ---------- */
const end = why => Object.assign(S, {live: '', wait: '', dlg: '', why, land: false, keys: false, zoom: 1, mon: 1});
const go = () => { if ($('#way').checked && !S.granted) { S.dlg = 'portal'; return; } Object.assign(S, {live: 'pc', wait: '', dlg: '', why: '', page: 'fl'}); if (S.win === 'fl') S.win = 'notes'; tab = 'phone'; };
const more = () => S.live === 'pc' && (toast('While a phone is connected, you can only take access away'), true);
const A = {
  flapp() { S.page = 'fl'; }, home() { S.page = 'home'; }, none() { toast('Only FluidLink opens in this mockup'); },
  seepc() { if (S.locked) { S.why = 'locked'; return; } if (S.live) end(''); S.why = ''; if (S.pc.ask) { S.wait = 'pc'; S.dlg = 'ask'; S.mon = 1; tab = 'desk'; } else go(); },
  once() { go(); }, always() { S.pc.ask = false; go(); toast('Next time it opens right away'); }, portalok() { S.granted = true; go(); },
  deny() { const pc = S.wait === 'pc'; end(pc ? 'The PC said no' : ''); if (!pc) toast('The screen wasn’t shared'); }, cancel() { end(''); },
  seephone() { if (S.live === 'pc') { toast('Stop the phone’s view of this PC first'); return; } S.wait = 'phone'; S.dlg = 'android'; tab = 'phone'; }, share() { Object.assign(S, {live: 'phone', wait: '', dlg: ''}); S.win = 'fl'; tab = 'desk'; },
  stop() { const pc = S.live === 'pc'; end(pc ? 'Disconnected' : ''); toast(pc ? 'The phone no longer sees the PC' : 'The PC no longer sees the phone'); },
  pcsee() { if (!S.pc.see && more()) return; S.pc.see = !S.pc.see; if (!S.pc.see && (S.live === 'pc' || S.wait === 'pc')) end(''); },
  pcctl() { if (!S.pc.ctl && more()) return; S.pc.ctl = !S.pc.ctl; S.keys = false; }, pcask() { if (S.pc.ask && more()) return; S.pc.ask = !S.pc.ask; },
  phsee() { S.ph.see = !S.ph.see; if (!S.ph.see && (S.live === 'phone' || S.wait === 'phone')) end(''); }, phctl() { S.ph.ctl = !S.ph.ctl; },
  w(v) { S.win = v; }, close() { S.win = ''; }, pick(v) { S.pick = v; }, unlock() { S.locked = false; S.why = ''; },
  keys() { S.keys = !S.keys; if (S.keys) S.win = 'notes'; }, zoom() { S.zoom = S.zoom > 1 ? 1 : 2; }, mon() { S.mon = S.mon === 1 ? 2 : 1; }, turn() { S.land = !S.land; S.keys = false; },
  click() { press(); }, rclick() { toast('Right click at the pointer'); },
  k(v) {
    if (v === 'Ctrl') { S.ctrl = !S.ctrl; return; } if (v === 'Shift') { S.shift = !S.shift; return; }
    if (S.ctrl) { S.ctrl = false; toast(`Ctrl + ${v.toUpperCase()} pressed on the PC`); return; }
    if (v === 'Back') S.text = S.text.slice(0, -1); else if (v === 'Enter') S.text += '\n'; else if (v === 'Space') S.text += ' '; else if (v.length === 1 && !'←↑↓→'.includes(v)) { S.text += S.shift ? v.toUpperCase() : v; S.shift = false; } else toast(`${v} pressed on the PC`);
  },
};
const run = b => { const [a, v] = b.dataset.a.split(':'); A[a]?.(v); draw(); };
/* a click where the pointer is, on the phone's picture of the PC */
const press = () => {
  const r = $('#mirror').getBoundingClientRect(), k = r.width / W;
  const hit = [...$('#mirror').querySelectorAll('[data-a]')].filter(b => { const q = b.getBoundingClientRect(), x = r.left + S.x * k, y = r.top + S.y * k; return !b.disabled && x >= q.left && x <= q.right && y >= q.top && y <= q.bottom; }).pop();
  if (hit) run(hit);
};
document.addEventListener('click', e => {
  const t = e.target.closest('[data-tab]'); if (t) { tab = t.dataset.tab; return draw(); }
  const m = e.target.closest('#mirror');
  if (m) {
    if (!S.pc.ctl) return toast('Look only: control is off on the PC');
    const r = m.getBoundingClientRect(); S.x = (e.clientX - r.left) / r.width * W; S.y = (e.clientY - r.top) / r.height * H; place(); return press();
  }
  const b = e.target.closest('[data-a]'); if (b) run(b);
});
/* the trackpad */
let drag = null;
document.addEventListener('pointerdown', e => { if (e.target.closest('#tp')) drag = {x: e.clientX, y: e.clientY, moved: 0}; });
document.addEventListener('pointermove', e => {
  if (!drag) return;
  const dx = e.clientX - drag.x, dy = e.clientY - drag.y; drag.x = e.clientX; drag.y = e.clientY; drag.moved += Math.abs(dx) + Math.abs(dy);
  S.x = Math.max(0, Math.min(W - 4, S.x + dx * 2.4)); S.y = Math.max(0, Math.min(H - 4, S.y + dy * 2.4)); place();
});
document.addEventListener('pointerup', () => { const d = drag; drag = null; if (d && d.moved < 6) press(); });
document.addEventListener('pointercancel', () => { drag = null; });

$('#try').addEventListener('change', e => { start(e.target.value); draw(); });
$('#way').addEventListener('change', () => { start($('#try').value); draw(); });
/* sizes and the pointer, without drawing again */
function place() {
  document.querySelectorAll('.cur').forEach(c => { c.style.left = S.x + 'px'; c.style.top = S.y + 'px'; });
  const f = $('#pcf'), near = narrow.matches; f.classList.toggle('near', near);
  f.style.height = near ? '600px' : (f.clientWidth * H / W + 20) + 'px';
  $('#desk').style.transform = near ? 'none' : `scale(${f.clientWidth / W})`;
  const v = $('#view'); if (!v) return;
  const box = $('#phone'), side = narrow.matches ? 46 : 62;
  const k0 = S.land ? Math.min((box.clientWidth - side) / W, box.clientHeight / H) : box.clientWidth / W, k = k0 * S.zoom, vw = W * k0, vh = H * k0;
  v.style.width = vw + 'px'; v.style.height = vh + 'px'; if (S.land) v.style.marginLeft = Math.max(0, (box.clientWidth - side - vw) / 2) + 'px';
  const at = (p, full, seen) => Math.min(0, Math.max(seen - full, seen / 2 - p * k));
  $('#mirror').style.transform = `translate(${at(S.x, W * k, vw)}px,${at(S.y, H * k, vh)}px) scale(${k})`;
}
function draw() {
  const y = [...document.querySelectorAll('.body')].map(b => b.scrollTop);
  $('#frame').classList.toggle('land', S.land && S.live === 'pc');
  $('#phone').innerHTML = phone(); $('#desk').innerHTML = desk();
  document.querySelectorAll('.body').forEach((b, i) => b.scrollTop = y[i] || 0);
  $('#tabs').innerHTML = [['desk', 'Studio PC'], ['phone', 'Maya’s phone']].map(([k, n]) => `<button data-tab="${k}" aria-pressed="${tab === k}">${n}</button>`).join('');
  document.querySelectorAll('.dev').forEach(d => d.classList.toggle('on', d.dataset.dev === tab));
  place();
}
addEventListener('resize', place);
start('first'); draw();
}
