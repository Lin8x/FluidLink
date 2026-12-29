/* FluidLink screen sharing mockup. Plain script, no framework. Everything is simulated and made up.
   ph (phone): home | app | ask | control | blocked | access | service | info    dlg: share | full | restricted | lock */
{
const $ = s => document.querySelector(s);
const I = (n, c = '') => `<span class="i ${c}" aria-hidden="true">${n}</span>`;
const btn = (l, a, c = '', ic = '') => `<button class="btn ${c}" data-a="${a}">${ic ? I(ic) : ''}${l}</button>`;
const ib = (ic, l, a) => `<button class="ib" data-a="${a}" title="${l}" aria-label="${l}">${I(ic)}</button>`;
const row = (ic, t, s, a = '', end = '') => `<${a ? 'button' : 'div'} class="row" ${a ? `data-a="${a}"` : ''}>${ic === 'fl' ? '<img src="logo.svg" alt="">' : I(ic)}<span class="tx"><b>${t}</b>${s ? `<small>${s}</small>` : ''}</span>${end}</${a ? 'button' : 'div'}>`;
const sw = on => `<span aria-checked="${!!on}" role="presentation"><span class="sw"></span></span>`;
const APPS = [['Photos', 'photo_library', '#a83bd1'], ['Messages', 'chat', '#168a4a'], ['Music', 'music_note', '#c9314f'], ['Maps', 'map', '#1f7a68'], ['Notes', 'edit_note', '#a86a00'], ['Camera', 'photo_camera', '#4b5263'], ['Calendar', 'calendar_month', '#2562c9']];
let S, tab = 'desk', timer;
const start = v => {
  const on = v !== 'first';
  S = {v, share: v === 'live', wait: false, control: on, allowed: on, ph: 'home', app: '', dlg: '', menu: false, desk: 'main', off: '', setup: false};
};
const toast = t => { $('#toast').innerHTML = `<div class="toast">${t}</div>`; clearTimeout(timer); timer = setTimeout(() => $('#toast').innerHTML = '', 3500); };

/* ---------- phone: also what the computer shows while sharing ---------- */
const bar = () => `<div class="sb"><span>9:41${S.share ? `<button class="chip" data-a="stop" aria-label="Stop sharing the screen">${I('cast', 'f')}Stop</button>` : ''}</span><span>${I('wifi')} ${I('battery_5_bar')}</span></div>`;
const fl = (h, body, foot) => `${bar()}<div class="body"><div class="col">${h}${body}</div></div><div class="foot"><div class="col">${foot}</div></div>`;
const sys = (t, body, extra = '') => `<div class="scr sys" style="flex:1;border-radius:0">${bar()}<div class="top">${ib('arrow_back', 'Back', 'back')}<b></b>${extra}</div><div class="body" style="padding-top:0"><h2>${t}</h2>${body}</div></div>`;
const P = {
  home: () => `${bar()}<div class="home"><div class="clock">9:41<small>Tuesday, December 29</small></div><div class="apps">${APPS.map(([n, i, c]) => `<button data-a="open:${n}"><span class="ic" style="background:${c}">${I(i, 'f')}</span>${n}</button>`).join('')}<button data-a="flapp"><img src="logo.svg" alt="">FluidLink</button></div></div>`,
  app: () => `${bar()}<div class="top">${ib('arrow_back', 'Back', 'home')}<b>${S.app}</b></div><div class="appv"><h2>${S.app}</h2><p class="mut">This app is open on the phone${S.share ? ', and Studio PC sees it too' : ''}.</p></div>`,
  flapp: () => fl('<h2>Studio PC</h2>', `<div class="list">${row('cast', 'Show the screen', S.share ? 'Sharing now' : 'Asks you each time')}${row('touch_app', 'Control the phone', S.control ? 'On. Works while the screen is shared' : 'Off', 'toggle', sw(S.control))}</div>`, S.share ? btn('Stop sharing', 'stop', 'e') : btn('Share my screen with Studio PC', 'ask', 'p', 'cast')),
  control: () => fl('<h2>Let Studio PC click and type too?</h2>', `<p class="mut">You turn on one switch, once. On the next screen, tap <b>FluidLink control</b> and switch it on.</p><div class="pic" aria-label="What to look for">${row('fl', 'FluidLink control', 'Off', '', I('chevron_right'))}${row('toggle_on', 'Use FluidLink control', '', '', sw(1))}</div><p class="mut">Android shows a strong warning, because this switch lets an app tap for you. FluidLink uses it only while you share your screen with a linked computer.</p>`, btn('Open the switch', 'access', 'p') + btn('Just show the screen', 'later', 't')),
  blocked: () => fl('<h2>Android needs one more OK</h2>', `<p class="mut">It does this for apps that weren’t installed from an app store. You do it once.</p><div class="pic">${row('more_vert', '1. Tap the three dots', 'At the top right of the next screen')}${row('lock_open', '2. Tap “Allow restricted settings”', 'Then unlock with your PIN or finger')}</div><p class="mut">Then press Back. FluidLink takes you to the switch again.</p>`, btn('Open FluidLink’s app page', 'info', 'p') + btn('Just show the screen', 'later', 't')),
  access: () => sys('Accessibility', `<small>Downloaded apps</small>${row('fl', 'FluidLink control', S.control ? 'On' : S.v === 'first' && !S.allowed ? 'Controlled by restricted setting' : 'Off', 'service')}<small>Screen reader</small>${row('record_voice_over', 'TalkBack', 'Off')}<small>Display</small>${row('text_fields', 'Display size and text', '')}${row('contrast', 'Color and motion', '')}`),
  service: () => sys('FluidLink control', `${row('toggle_on', 'Use FluidLink control', '', 'switch', sw(S.control))}<p class="mut" style="padding:12px">Lets a linked computer tap, scroll and type on this phone while you share its screen.</p>`),
  info: () => sys('App info', `${row('fl', 'FluidLink', 'Installed')}${row('notifications', 'Notifications', 'On')}${row('key', 'Permissions', 'Photos, nearby devices')}${row('storage', 'Storage and cache', '61 MB')}`, ib('more_vert', 'More options', 'menu')),
};
const D = {
  share: () => `<h2>Share your screen with FluidLink?</h2><p class="mut">FluidLink will see everything on your screen, including passwords, messages and photos.</p><div class="end">${btn('Cancel', 'cancel', 't')}${btn('Share screen', 'share', 't')}</div>`,
  full: () => `<h2>Allow FluidLink control to have full control of your device?</h2><p class="mut">It can see what is on the screen and act for you in other apps.</p><div class="end">${btn('Deny', 'nodlg', 't')}${btn('Allow', 'allow', 't')}</div>`,
  restricted: () => `<h2>Restricted setting</h2><p class="mut">For your security, this setting is currently unavailable.</p><div class="end">${btn('OK', 'wasblocked', 't')}</div>`,
  lock: () => `<h2>Confirm it’s you</h2><p class="mut">Use your PIN or finger to allow restricted settings for FluidLink.</p><div class="end">${btn('Cancel', 'nodlg', 't')}${btn('Unlock', 'unlocked', 't')}</div>`,
};
const phone = () => P[S.ph]()
  + (S.wait && !S.dlg ? `<div class="heads" role="alert"><div class="nh"><img src="logo.svg" alt="">FluidLink · now</div><b>Show your screen on Studio PC?</b><div class="two">${btn('Not now', 'cancel', 's')}${btn('Show', 'ask', 's p')}</div></div>` : '')
  + (S.menu ? `<div class="menu"><button data-a="lock">Allow restricted settings</button><button data-a="nomenu">Uninstall updates</button></div>` : '')
  + (S.dlg ? `<div class="over c"><div class="dlg" role="dialog">${D[S.dlg]()}</div></div>` : '');

/* ---------- computer ---------- */
const desk = () => {
  const top = `<div class="top">${S.desk === 'more' ? ib('arrow_back', 'Back', 'main') : I('smartphone')}<b>${S.desk === 'more' ? 'Apps in their own windows' : 'Maya’s phone'}</b><span class="st">${S.desk === 'more' ? '' : 'Connected'}</span></div>`;
  if (S.desk === 'more') return `${top}<div class="body wide"><div class="col"><h2>Open one phone app in its own window</h2><p class="mut">The phone stays free while the app runs here. Android only allows this through its developer options, so it needs a longer setup. Showing and controlling the phone doesn’t need it.</p><div class="list">${row('open_in_new', 'Set up app windows', 'About 3 minutes, once', 'long', I('chevron_right'))}${row('lock', 'Show the phone while it’s locked', 'Uses the same setup', 'long', I('chevron_right'))}</div></div></div>`;
  if (S.share) return `${top}${S.control ? '' : `<div class="strip">${I('visibility')}<span>You can look, but not click yet.</span>${btn('Turn on control', 'askcontrol', 's')}</div>`}<div class="live"><div class="mir${S.control ? '' : ' look'}"><div class="mirbox"><div data-mirror>${phone()}</div></div></div></div><div class="tb">${S.control ? ib('arrow_back', 'Back', 'mback') + ib('circle', 'Home', 'home') + ib('crop_square', 'Recent apps', 'recent') + ib('keyboard', 'Type on the phone', 'keys') : ''}${ib('fullscreen', 'Full screen', 'fs')}${ib('open_in_new', 'Open in its own window', 'win')}${btn('Stop', 'stop', 's e')}</div>`;
  if (S.wait) return `${top}<div class="empty"><div class="col mid">${I('phonelink_ring')}<h2>Tap Show on the phone</h2><p class="mut">Then tap Share screen. Android asks this each time, so nobody can watch your phone without you.</p>${btn('Cancel', 'cancel')}</div></div>`;
  return `${top}<div class="empty"><div class="col mid">${I('cast')}<h2>${S.off || 'See Maya’s phone here'}</h2><p class="mut">${S.control ? 'Use it with your mouse and keyboard. You only tap Show and Share screen on the phone. Sharing stops when the phone locks.' : 'The phone asks you to allow it. Nothing to install, and no developer options.'}</p>${btn(S.off ? 'Start again' : 'Start', 'request', 'p', 'cast')}${btn('Apps in their own windows', 'more', 't')}</div></div>`;
};

const stop = why => { Object.assign(S, {share: false, wait: false, dlg: '', off: why}); };
const A = {
  request() { S.wait = true; S.ph = 'home'; S.off = ''; tab = 'phone'; },
  ask() { S.wait = false; S.dlg = 'share'; },
  cancel() { const asked = S.wait || S.dlg === 'share'; S.wait = false; S.dlg = ''; if (asked) S.off = 'The screen wasn’t shared'; },
  share() { S.dlg = ''; S.share = true; if (S.control) { S.ph = 'home'; tab = 'desk'; } else S.ph = 'control'; },
  later() { S.ph = 'home'; tab = 'desk'; },
  askcontrol() { S.ph = 'control'; tab = 'phone'; },
  access() { S.ph = 'access'; }, service() { if (!S.allowed && $('#blk').checked && !S.control) S.dlg = 'restricted'; else S.ph = 'service'; },
  wasblocked() { S.dlg = ''; S.ph = 'blocked'; }, info() { S.ph = 'info'; }, menu() { S.menu = true; }, nomenu() { S.menu = false; }, lock() { S.menu = false; S.dlg = 'lock'; },
  unlocked() { S.dlg = ''; S.allowed = true; toast('Allowed. Now press Back.'); },
  switch() { if (S.control) S.control = false; else S.dlg = 'full'; }, nodlg() { S.dlg = ''; },
  allow() { S.dlg = ''; S.control = true; S.ph = 'home'; tab = 'desk'; toast(S.share ? 'Control is on. Click the phone on Studio PC.' : 'Control is on'); },
  toggle() { if (S.control) { S.control = false; toast('Control is off'); } else S.ph = 'control'; },
  back() { S.menu = false; S.ph = S.ph === 'service' ? 'access' : S.ph === 'info' ? (S.allowed ? 'access' : 'blocked') : S.share && !S.control ? 'control' : 'home'; },
  home() { S.ph = 'home'; S.menu = false; }, mback() { S.ph = 'home'; }, flapp() { S.ph = 'flapp'; },
  stop() { stop('Screen sharing stopped'); if (S.ph !== 'flapp') S.ph = 'home'; },
  more() { S.desk = 'more'; }, main() { S.desk = 'main'; },
  long() { toast('Opens today’s setup with developer options'); }, recent() { toast('Recent apps open on the phone'); }, keys() { toast('What you type goes to the phone'); }, fs() { toast('Fills the whole screen. Esc leaves it.'); }, win() { toast('The phone moves to its own window'); },
};
document.addEventListener('click', e => {
  const t = e.target.closest('[data-tab]'); if (t) { tab = t.dataset.tab; return draw(); }
  const b = e.target.closest('[data-a]'), m = e.target.closest('[data-mirror]');
  if (m && !S.control) return toast('Turn on control to click here');
  if (!b) return;
  const [a, v] = b.dataset.a.split(':'), was = tab;
  if (a === 'open') { S.ph = 'app'; S.app = v; } else A[a]?.();
  if (m && S.share) tab = was;
  draw();
});
$('#try').addEventListener('change', e => { start(e.target.value); tab = 'desk'; draw(); });
$('#blk').addEventListener('change', () => { start($('#try').value); draw(); });
function draw() {
  $('#phone').innerHTML = phone(); $('#desk').innerHTML = desk();
  $('#tabs').innerHTML = [['desk', 'Studio PC'], ['phone', 'Maya’s phone']].map(([k, n]) => `<button data-tab="${k}" aria-pressed="${tab === k}">${n}</button>`).join('');
  document.querySelectorAll('.dev').forEach(d => d.classList.toggle('on', d.dataset.dev === tab));
}
start('first'); draw();
}
