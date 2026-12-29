/* FluidLink connections mockup. Plain script, no framework. Everything is simulated and made up. */
{
const $ = s => document.querySelector(s);
const esc = s => String(s).replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const I = (n, c = '') => `<span class="i ${c}" aria-hidden="true">${n}</span>`;
const btn = (l, a, c = '', v = '', ic = '') => `<button class="btn ${c}" data-a="${a}" data-v="${esc(v)}">${ic ? I(ic) : ''}${l}</button>`;
const note = (ic, html, c = '') => `<div class="note ${c}" ${c === 'err' ? 'role="alert"' : ''}>${I(ic, 'f')}<div>${html}</div></div>`;
const copy = (l, v) => `<div class="copy"><span class="tx"><small>${l}</small><code>${esc(v)}</code></span>${btn('Copy', 'copy', 's', v, 'content_copy')}</div>`;
const pick = (on, a, v, ic, t, s, tag = '') => `<button class="row pick" role="radio" aria-checked="${!!on}" data-a="${a}" data-v="${v}">${I(ic)}<span class="tx">${tag ? `<span class="tag">${tag}</span>` : ''}<b>${t}</b><small>${s}</small></span>${I(on ? 'radio_button_checked' : 'radio_button_unchecked')}</button>`;
const row = (ic, t, s, a = '', v = '', end = '') => a ? `<button class="row" data-a="${a}" data-v="${v}">${I(ic)}<span class="tx"><b>${t}</b><small>${s}</small></span>${end || I('chevron_right')}</button>` : `<div class="row">${I(ic)}<span class="tx"><b>${t}</b><small>${s}</small></span>${end}</div>`;
const tog = (k, t, s) => `<button class="row" role="switch" aria-checked="${!!S.set[k]}" data-a="tog" data-v="${k}"><span class="tx"><b>${t}</b><small>${s}</small></span><span class="sw"></span></button>`;
/* What was typed lives only here, never in the saved state. */
let V = {tok: '', addr: '', code: ''}, SHOW = false;
const field = (l, k, {secret, hint = ''} = {}) => `<label class="fld"><small>${l}</small><span><input data-f="${k}" type="${secret && !SHOW ? 'password' : 'text'}" placeholder="${hint}" autocomplete="off" autocapitalize="off" spellcheck="false" data-1p-ignore data-lpignore="true">${secret ? `<button class="ib" type="button" data-a="eye" aria-label="${SHOW ? 'Hide' : 'Show'} what you typed" aria-pressed="${SHOW}">${I(SHOW ? 'visibility_off' : 'visibility')}</button>` : ''}${btn('Paste', 'paste', 's', k, 'content_paste')}</span></label>`;
const saveRow = (what, v) => `<div class="two">${btn('Copy', 'copysafe', 's', v, 'content_copy')}${btn('Save picture', 'shot', 's', what, 'image')}${btn('Save file', 'file', 's', what, 'save')}</div>`;
const LINKTEXT = 'fluidlink://pair?h=192.168.1.24&p=47830&c=4821-7730';
const wait = t => `<p class="mut" role="status">${I('progress_activity', 'spin')} ${t}</p>`;

const NAME = {desk: 'Studio PC', phone: 'Maya’s phone', tv: 'Living room TV', lap: 'Work laptop', old: 'Garage laptop'};
const ICON = {desk: 'computer', phone: 'smartphone', tv: 'tv', lap: 'laptop_chromebook', old: 'laptop'};
const DOMAIN = 'marlow.example', HOST = 'fluidlink-api.' + DOMAIN;
const RULE = `http.host eq "${HOST}" and (not cf.tls_client_auth.cert_verified or cf.tls_client_auth.cert_revoked)`;
const WORDS = 'orbit maple candle river pocket velvet lemon anchor tunnel quiet basket ember window saddle ginger planet copper meadow ticket harbor silver pepper lantern willow'.split(' ');

/* One source for every guide: the app, the computer and docs/remote-access.md share it. */
const GUIDES = {
  cf: {n: 'Cloudflare', steps: 4},
  manual: {n: 'Cloudflare, by hand', s: [
    {t: 'Protect your Cloudflare account', x: 'Turn on a passkey or security key. Whoever controls this account controls your connection.', open: ['My Profile › Authentication', 'Add a passkey'], self: 1},
    {t: 'Make a tunnel', x: 'In Cloudflare, open Networks, then Tunnels. Create one with this name.', c: [['Name', 'fluidlink']], open: ['Networks › Tunnels', 'Create a tunnel']},
    {t: 'Connect Studio PC to it', x: 'Copy the long code Cloudflare shows, then type or paste it here.', open: ['Tunnel: fluidlink', 'Copy code'], paste: 'Tunnel code', ok: 'Studio PC is connected to the tunnel', bad: ['That code isn’t complete. Copy it again in Cloudflare.', 'Paste it again']},
    {t: 'Give it an address', x: 'Add a public address to the tunnel with these values.', c: [['Address', HOST], ['Type', 'HTTP'], ['Goes to', 'localhost:47831']], open: ['Tunnel: fluidlink › Addresses', 'Add an address'], ok: 'The address reaches Studio PC', bad: ['The address goes to port 47830. It should be 47831.', 'Copy the right value']},
    {t: 'Ask for a device pass', x: 'Add this address to Client Certificates, so Cloudflare asks each device for its own pass.', c: [['Address', HOST]], open: ['SSL/TLS › Client Certificates', 'Edit hosts'], ok: 'Cloudflare asks for a pass', bad: ['Cloudflare isn’t asking for a pass at this address yet.', 'Open the page again']},
    {t: 'Block everyone else', x: 'Create a rule that blocks strangers before they reach Studio PC.', c: [['Rule', RULE], ['Action', 'Block']], open: ['Security › Rules', 'Create rule'], ok: 'Strangers are blocked', bad: ['A device without a pass still gets through. The rule may be off.', 'Open the rule']},
    {t: 'Turn on two safety settings', x: 'Set the lowest TLS version to 1.3 and turn on HSTS. Both keep the connection modern.', open: ['SSL/TLS › Edge Certificates', 'Save'], ok: 'Both settings are on', bad: ['HSTS is still off.', 'Open the page again']}]},
  vpn: {n: 'Tailscale', s: [
    {t: 'Install Tailscale on Studio PC', x: 'Open it and sign in. FluidLink notices when it’s running.', open: ['tailscale.com/download', 'Download'], ok: 'Tailscale is running on Studio PC', bad: ['Tailscale is installed, but not signed in.', 'Open Tailscale']},
    {t: 'Install Tailscale on Maya’s phone', x: 'Sign in with the same account you used on Studio PC.', open: ['Tailscale in the app store', 'Install'], ok: 'The phone can reach Studio PC', bad: ['The phone is signed in to a different Tailscale account.', 'Open Tailscale on the phone']}], more: 'Already use WireGuard or ZeroTier? You can skip this. FluidLink finds them by itself.'},
  self: {n: 'Your own tunnel server', s: [
    {t: 'Which program runs on your server?', x: 'FluidLink writes the settings for the one you choose.', prog: 1, self: 1},
    {t: 'Add these settings', x: 'They are already filled in for Studio PC.', conf: 1, ok: 'Studio PC is connected to your server', bad: ['Your server didn’t answer on the port in these settings.', 'Check the port']},
    {t: 'Check the address', x: 'This is where your devices will look when you’re out.', c: [['Address', 'https://link.' + DOMAIN]], ok: 'The address reaches Studio PC', bad: ['The address opens a different computer.', 'Change the address']}]},
  other: {n: 'Another tunnel', s: [
    {t: 'Start your tunnel', x: 'Point Tailscale Funnel, ngrok or a similar tunnel at this address on Studio PC.', c: [['Goes to', 'http://localhost:47831']], self: 1},
    {t: 'Enter its web address', x: 'It starts with https:// and your tunnel program shows it.', paste: 'Web address', val: 'https://studio-pc.tunnel.example', ok: 'The address reaches Studio PC', bad: ['That address answers, but it isn’t Studio PC.', 'Paste a different address']}]},
  proxy: {n: 'Your own domain', s: [
    {t: 'This opens your home network', x: 'It needs an open port on your router, and people can see your home’s internet address. Cloudflare avoids both.', warn: 1, self: 1},
    {t: 'Open port 443 on your router', x: 'Send it to the computer that runs your web server.', c: [['Port', '443'], ['Send to', '192.168.1.24']], ok: 'Port 443 is open', bad: ['Port 443 is still closed from outside.', 'Show me how']},
    {t: 'Add this to your web server', x: 'These are ready-made settings for Caddy.', c: [['Caddyfile', `link.${DOMAIN} {\n  reverse_proxy 192.168.1.24:47831\n}`]], ok: 'The address reaches Studio PC', bad: ['The address answers, but with a different website.', 'Check the settings']}]},
};
const CONF = {
  Pangolin: ['Run on Studio PC', 'newt --id 8k2mfluid --secret •••••• --endpoint https://pangolin.' + DOMAIN],
  frp: ['frpc.toml', `serverAddr = "vps.${DOMAIN}"\nserverPort = 7000\n\n[[proxies]]\nname = "fluidlink"\ntype = "tcp"\nlocalIP = "127.0.0.1"\nlocalPort = 47831\nremotePort = 47831`],
  rathole: ['client.toml', `[client]\nremote_addr = "vps.${DOMAIN}:2333"\n\n[client.services.fluidlink]\ntoken = "••••••"\nlocal_addr = "127.0.0.1:47831"`],
};
const TROUBLE = [
  ['It works at home but not away', 'Your devices need a way to meet when you’re out.', 'Open the guide', 'away'],
  ['It keeps asking me to sign in', 'FluidLink locks after 5 minutes. You can make that longer.', 'Change the time', 'security'],
  ['It says “This isn’t your Studio PC”', 'Another computer answered at that address, so FluidLink stopped. Nothing was sent.', 'Test the connection', 'test'],
  ['It’s blocked at the gate', 'This device’s pass for your address is missing or cancelled.', 'Make a new pass', 'pass'],
  ['Sending files stops partway', 'Files continue where they stopped when the connection returns.', 'Test the connection', 'test'],
  ['The shared screen stutters', 'Screen sharing is smoothest on your home network.', 'Test the connection', 'test'],
  ['I lost a device', 'Cut it off now. Your other devices keep working.', 'Choose the lost device', 'devices'],
  ['I lost my recovery words', 'Any linked device can make new ones. The old ones stop working.', 'Make new words', 'words'],
  ['I want to change how I connect', 'Pick a new way. Your devices stay linked.', 'Choose another way', 'method'],
];

let S;
const fresh = () => ({
  loc: 'home', fail: false, cur: 'desk', view: 'desk', linked: [], older: false, share: {}, pair: null, qr: '', tvcode: false, set: {strict: true, nopub: false, lock: '5'},
  pin: {}, words: false, away: {on: false, g: 'cf', i: 0, chk: '', prog: 'Pangolin', made: 0, cf: 'token'}, test: 0, me: null, web: null, toast: null,
  d: {desk: ['home'], phone: ['home'], tv: ['home']}, tmp: {desk: {}, phone: {}, tv: {}},
});
function scenario(k) {
  const loc = k === 'lap' ? 'away' : 'home';
  S = fresh(); S.loc = loc; V = {tok: '', addr: '', code: ''}; SHOW = false;
  if (k !== 'fresh') { S.linked = ['phone', 'desk']; S.pin = {desk: 1, phone: 1}; S.words = true; }
  if (k === 'tv') { S.view = 'tv'; S.cur = 'tv'; }
  if (k === 'remote' || k === 'lap') S.away.on = 'cf';
  if (k === 'lap') { S.cur = 'phone'; S.d.phone.push('link'); }
  if (k === 'old') { S.linked.push('old'); S.older = true; S.d.desk.push('devices'); }
  $('#try').value = k; $('#loc').value = loc; $('#fail').checked = false;
}

/* ---------- helpers ---------- */
const mine = D => S.pair && [S.pair.joiner, S.pair.approver].includes(D) && !S.pair.ack.includes(D) ? S.pair : null;
const top = D => S.d[D][S.d[D].length - 1];
const go = (D, p) => { if (top(D) !== p) S.d[D].push(p); S.tmp[D] = {}; if (p === 'test') runTest(); };
const home = D => { S.d[D] = ['home']; S.tmp[D] = {}; };
const toast = (D, m) => { const t = {D, m}; S.toast = t; setTimeout(() => { if (S.toast === t) { S.toast = null; draw(); } }, 2600); };
const later = (ms, f) => { const s = S; setTimeout(() => { if (S === s) { f(); draw(); } }, ms); };
const others = D => S.linked.filter(x => x !== D);
const remote = () => S.away.on && S.away.on !== 'home' && !(S.set.nopub && S.away.on !== 'vpn');
const online = x => x === 'old' ? false : S.loc === 'home' || remote() || x === 'tv';
const via = () => S.loc === 'home' ? 'Home' : {cf: 'Cloudflare', manual: 'Cloudflare', vpn: 'Tailscale', self: S.away.prog, other: 'your tunnel', proxy: 'your domain'}[S.away.on];
const useFail = () => { const f = S.fail; S.fail = false; $('#fail').checked = false; return f; };
/* The same frame for every step on every device: one instruction, one main button. */
function step({t, x = '', b = '', main = '', alt = '', n = 0, of = 0, bar = '', wide = ''}) {
  return `<div class="top"><button class="ib" data-a="back" aria-label="Back">${I('arrow_back')}</button><b>${bar}</b>${of ? `<span class="st">Step ${n} of ${of}</span>` : ''}</div>${of ? `<div class="prog"><i style="width:${n / of * 100}%"></i></div>` : ''}
  <div class="body ${wide}"><div class="col"><h2 tabindex="-1">${t}</h2>${x ? `<p class="mut">${x}</p>` : ''}${b}</div></div>${main || alt ? `<div class="foot"><div class="col">${main}${alt}</div></div>` : ''}`;
}
const finish = (t, x, main, alt = '', b = '') => `<div class="body" style="padding-top:60px"><div class="col mid"><span class="done">${I('check')}</span><h2 tabindex="-1">${t}</h2><p class="mut">${x}</p>${b}</div></div><div class="foot"><div class="col">${main}${alt}</div></div>`;
function qr() { let s = ''; for (let y = 0; y < 25; y++) for (let x = 0; x < 25; x++) { const cx = x > 17 ? x - 18 : x, cy = y > 17 ? y - 18 : y, f = cx < 7 && cy < 7 && !(x > 17 && y > 17); if (f ? cx % 6 === 0 || cy % 6 === 0 || (cx > 1 && cx < 5 && cy > 1 && cy < 5) : (x * 7 + y * 13 + x * y) % 5 < 2) s += `M${x} ${y}h1v1h-1z`; } return `<svg viewBox="0 0 25 25" role="img" aria-label="QR code"><path d="${s}"/></svg>`; }
const drawing = ([where, hit]) => `<svg class="draw" viewBox="0 0 400 150" role="img" aria-label="Drawing: the ${esc(hit)} button on the page ${esc(where)}"><rect x="14" y="14" width="372" height="122" rx="10" fill="#22242c"/><rect x="14" y="14" width="372" height="24" rx="10" fill="#31343f"/><circle cx="28" cy="26" r="4" fill="#6c7080"/><circle cx="41" cy="26" r="4" fill="#6c7080"/><text x="58" y="30">${esc(where)}</text><rect x="28" y="52" width="62" height="8" rx="4" fill="#454957"/><rect x="28" y="70" width="50" height="8" rx="4" fill="#454957"/><rect x="28" y="88" width="56" height="8" rx="4" fill="#454957"/><rect x="112" y="52" width="150" height="8" rx="4" fill="#454957"/><rect x="112" y="68" width="110" height="8" rx="4" fill="#454957"/><rect x="222" y="92" width="148" height="30" rx="15" fill="#0671e0" stroke="#64d2ff" stroke-width="3"/><text x="296" y="111" text-anchor="middle">${esc(hit)}</text></svg>`;

/* ---------- home ---------- */
function homePage(D) {
  const l = others(D), isIn = S.linked.includes(D), cut = D === 'phone' && S.loc === 'away' && !remote();
  const p = mine(D), ask = p && p.approver === D && p.st === 'code';
  const banner = (D === 'phone' && S.tvcode && !p) ? `<button class="banner" data-a="scanhit" data-v="tv">${I('tv')}<span class="tx" style="flex:1"><b>Living room TV wants to link</b><br><small>Tap to compare codes</small></span>${I('chevron_right')}</button>` : ask ? `<button class="banner" data-a="go" data-v="link">${I(ICON[p.joiner])}<span style="flex:1"><b>${NAME[p.joiner]} wants to link</b><br><small>Tap to compare codes</small></span>${I('chevron_right')}</button>` : '';
  if (!isIn || !l.length) return `<div class="body" style="padding-top:50px"><div class="col mid">${banner}<img src="logo.svg" alt="" width="92" height="92"><h2 tabindex="-1">Use your devices as one</h2><p class="mut">${D === 'phone' ? 'Link this phone to your computer to share photos, files, texts and your clipboard.' : D === 'tv' ? 'Link this TV to show photos, videos and links from your phone or computer.' : 'Link your phone to see its photos, files, texts and apps here.'}</p></div></div><div class="foot"><div class="col">${btn('Link a device', 'go', 'p', 'link')}</div></div>`;
  const nag = !S.pin[D] && D !== 'tv' ? note('lock', `<b>Choose a PIN for this ${D === 'phone' ? 'phone' : 'computer'}</b><small>It keeps your texts and photos private if someone else picks it up.</small>${btn('Choose a PIN', 'go', 's', 'pin')}`, 'warn') : !S.words && D === 'desk' ? note('key', `<b>Save your recovery words</b><small>They’re the only way back if you lose every device.</small>${btn('Save them now', 'go', 's', 'words')}`, 'warn') : '';
  return `<div class="top"><img src="logo.svg" alt="" width="34" height="34" style="margin-left:8px"><b style="font-size:20px" >FluidLink</b><button class="ib" data-a="go" data-v="help" aria-label="Fix a problem">${I('help')}</button></div><div class="body wide"><div class="col"><h2 tabindex="-1" style="font-size:22px">Your devices</h2>${banner}
  ${cut ? note('cloud_off', `<b>You’re away, and FluidLink only works at home</b><small>2 things are waiting: a photo and a copied link. They’ll send when you’re back.</small>${btn('Fix this', 'go', 'p s', 'away')}`, 'err') : ''}
  <div class="list">${l.map(x => row(ICON[x], NAME[x], online(x) ? 'Connected through: ' + (D === 'phone' || x === 'phone' ? via() : 'Home') : x === 'old' ? 'Offline · last seen yesterday' : 'Not connected', 'dev', x, `<span class="dot${online(x) ? '' : ' off'}"></span>`)).join('')}</div>
  ${nag}${!S.away.on && !cut && D !== 'tv' ? `<div class="list">${row('travel_explore', 'Connect away from home', 'Right now FluidLink only works at home', 'go', 'away')}</div>` : ''}
  <div class="list">${row('add', 'Link a device', 'Phone, tablet, computer or TV', 'go', 'link')}${D === 'tv' ? '' : row('devices', 'Linked devices', l.length + 1 + ' devices', 'go', 'devices')}${row('network_check', 'Test connection', 'Check every part', 'go', 'test')}${D === 'tv' ? '' : row('lock', 'Security', 'PIN, recovery words, locking', 'go', 'security')}</div></div></div>`;
}

/* ---------- linking ---------- */
function linkPage(D) {
  const p = mine(D), T = S.tmp[D], bar = 'Link a device';
  if (p) {
    const o = p.joiner === D ? p.approver : p.joiner, ap = p.approver === D;
    if (p.st === 'done') return finish('Connected', `${NAME[D]} and ${NAME[o]} are linked. They connect by themselves from now on.`, !S.pin[D] && D !== 'tv' ? btn('Next: choose a PIN', 'afterlink', 'p') : btn('Done', 'afterlink', 'p'));
    if (p.st === 'code') return step({bar, n: 2, of: 3, t: 'Do both screens show this code?', x: `Look at ${NAME[o]}. The same code means nobody is in between.`, b: `<div class="code">482 913</div>${ap ? p.joiner === 'lap' && S.loc === 'away' ? note('swap_horiz', 'You’re away from home, so this phone passes the request to Studio PC for you.') : '' : wait('Answer on ' + NAME[o])}`, main: ap ? btn('Yes, they match', 'match', 'p') : '', alt: btn(ap ? 'No, stop' : 'Cancel', 'cancelpair', 't')});
    if (!ap) return step({bar, n: 3, of: 3, t: 'Almost there', b: wait(`Finish on ${NAME[o]}`), alt: btn('Cancel', 'cancelpair', 't')});
    const v = p.share, tv = p.joiner === 'tv';
    return step({bar, n: 3, of: 3, t: `What can you share with ${NAME[o]}?`, x: 'You can change this later in Linked devices.', b: `<div role="radiogroup" style="display:grid;gap:10px">${tv ? pick(v === 'show', 'share', 'show', 'tv', 'Only show things', 'Photos, videos and links you send to it', 'Recommended') : pick(v === 'all', 'share', 'all', 'done_all', 'Everything', 'Photos, files, texts, notifications, clipboard and screen', 'Recommended')}${tv ? pick(v === 'all', 'share', 'all', 'done_all', 'Everything', 'Also texts, notifications and files') : pick(v === 'some', 'share', 'some', 'tune', 'Photos and files only', 'No texts, notifications or screen')}</div>`, main: btn('Approve and connect', 'approve', 'p')});
  }
  const left = 'Works once, for the next 10 minutes.';
  if (D === 'tv') return step({bar, n: 1, of: 3, t: 'Scan this with your phone', x: 'On your phone, open FluidLink and tap the message about this TV, or scan the code.', b: S.qr === 'tv' ? `<div class="qr">${qr()}</div><p class="mut mid">${left}</p>` : `<button class="qr off" data-a="showqr">${I('qr_code_2')}Show the code</button>`});
  const m = T.m || (D === 'phone' ? 'scan' : 'show');
  const near = (D === 'desk' ? ['phone'] : S.loc === 'away' ? ['lap'] : S.view === 'tv' ? ['desk', 'tv'] : ['desk']).filter(x => !S.linked.includes(x));
  const nearL = near.length ? `<h3>Or choose one nearby</h3><div class="list">${near.map(x => row(ICON[x], NAME[x], 'FluidLink is open on it', 'scanhit', x)).join('')}</div>` : '';
  const more = `<details><summary>More options</summary><div class="list">${m !== 'scan' && D === 'phone' ? row('qr_code_scanner', 'Scan a code', 'With this phone’s camera', 'lm', 'scan') : ''}${m !== 'show' ? row('qr_code_2', 'Show a code', 'The other device scans it', 'lm', 'show') : ''}${m !== 'type' ? row('keyboard', 'Type an address and code', 'When there’s no camera', 'lm', 'type') : ''}</div></details>`;
  if (m === 'type') return step({bar, n: 1, of: 3, t: 'Type what the other device shows', x: 'On it, choose Link a device, then Show a code.', b: `${field('Address', 'addr', {hint: '192.168.1.24'})}${field('Code', 'code', {hint: '4821-7730'})}${more}`, main: btn('Continue', 'typed', 'p', near[0] || '')});
  if (m === 'scan') {
    const seen = S.qr && S.qr !== D ? S.qr : '';
    if (T.cam) return step({bar, n: 1, of: 3, t: 'Point the camera at the code', b: `<div class="cam">${seen ? `<div class="qr">${qr()}</div>` : `<div><b>No code in view yet</b><br><small>On your computer, choose Link a device, then tap Show the code.</small></div>`}</div>${seen ? wait('Found ' + NAME[seen]) : ''}${nearL}${more}`});
    return step({bar, n: 1, of: 3, t: S.linked.length > 1 ? 'Scan the code on the new device' : 'Scan the code on your computer', x: 'On it, open FluidLink and choose Link a device.', b: `${S.loc === 'away' && S.linked.length ? note('swap_horiz', 'You’re away from home. This phone can still link a new device for you.') : ''}${nearL}${more}`, main: btn('Open the camera', 'cam', 'p', '', 'photo_camera')});
  }
  const shown = S.qr === D;
  return step({bar, n: 1, of: 3, t: 'Scan this with the other device', x: 'On it, open FluidLink and choose Link a device.', b: `${shown ? `<div class="qr">${qr()}</div>${saveRow('code', LINKTEXT)}<p class="mut mid">${left} You still approve the device yourself.</p>` : `<button class="qr off" data-a="showqr">${I('qr_code_2')}Show the code</button><p class="mut mid">It’s hidden so nobody nearby can use it.</p>`}${nearL}<details><summary>More options</summary>${copy('Address', '192.168.1.24')}${copy('Code', shown ? '4821-7730' : '••••-••••')}</details>`});
}
function pinPage(D) {
  const T = S.tmp[D], v = T.pin || '';
  return step({bar: 'Protect FluidLink', n: T.first ? 2 : 1, of: 2, t: T.first ? 'Type the same PIN again' : 'Choose a PIN', x: `<span ${T.first ? 'style="visibility:hidden"' : ''}>You’ll use it with your fingerprint to open FluidLink on this ${D === 'phone' ? 'phone' : 'computer'}. It keeps your texts and photos private.</span>`, b: pad(v, T.bad || (T.first ? 'The same digits as before' : v.length < 4 ? '4 to 12 digits' : `${v.length} of up to 12 digits`), T.bad, T.first?.length), main: `<button class="btn p" data-a="pinok" ${v.length < 4 ? 'disabled' : ''}>Continue</button>`, alt: T.first ? '' : btn('Use a password instead', 'say', 't', 'A password works the same way: 12 characters or more')});
}
const pad = (v, line = 'Type your PIN', bad, n = 4) => `<div class="pins" role="status" aria-label="${v.length} digits typed">${Array.from({length: Math.max(n, v.length)}, (_, i) => `<i class="${i < v.length ? 'on' : ''}"></i>`).join('')}</div><p class="pinline${bad ? ' bad' : ''}" role="status">${line}</p><div class="pad">${[1, 2, 3, 4, 5, 6, 7, 8, 9, '', 0, 'x'].map(k => k === '' ? '<span></span>' : `<button data-a="key" data-v="${k}" ${k === 'x' ? 'aria-label="Delete"' : ''}>${k === 'x' ? I('backspace') : k}</button>`).join('')}</div>`;
function wordsPage(D) {
  const T = S.tmp[D], bar = 'Recovery words';
  if (!T.w) return step({bar, n: 1, of: 3, t: 'Save your recovery words', x: 'You’ll get 24 words to write down, copy or save on this device. If you lose every device, they bring your links back. Lose every device and the words, and nobody can, not even us.', main: btn('Show the words', 'w', 'p', '1'), alt: btn('Later', 'back', 't')});
  if (T.w === '1') return step({bar, n: 2, of: 3, t: 'Save these 24 words in order', x: 'Write them down, copy them, or save them on this device.', b: `<div class="words">${WORDS.map((w, i) => `<span><small>${i + 1}</small>${w}</span>`).join('')}</div>${saveRow('words', WORDS.map((w, i) => `${i + 1}. ${w}`).join('\n'))}<p class="mut">Anyone with these words can add a device to yours. Keep a second copy somewhere else, because one saved here is lost with this device. Pictures may also upload to your photo backup.</p>`, main: btn('I saved them', 'w', 'p', '2')});
  return step({bar, n: 3, of: 3, t: 'Which word is number 7?', x: 'A quick check that your list is right.', b: `${T.bad ? note('error', '<b>That isn’t number 7.</b><small>Look at your list, or see the words again.</small>' + btn('Show the words again', 'w', 's', '1'), 'err') : ''}<div class="chips">${['harbor', 'lemon', 'candle', 'willow'].map(w => `<button data-a="wpick" data-v="${w}">${w}</button>`).join('')}</div>`});
}

/* ---------- connect away from home ---------- */
function awayPage(D) {
  const A = S.away, bar = 'Connect away from home', T = S.tmp[D];
  if (!S.linked.length) return step({bar, t: 'Link a device first', main: btn('Link a device', 'go', 'p', 'link')});
  if (A.stage === 'end') return finish('You can now use FluidLink anywhere', 'Your devices switch by themselves between home and away. Leave Studio PC on when you go out.', btn('Link a device', 'awaylink', 'p'), btn('Done', 'awaydone', 't'), note('info', '<small>Controlling the phone’s screen still needs your home network or a USB cable.</small>'));
  if (!A.stage) return step({bar, t: 'Do you want to use FluidLink away from home?', x: 'Your phone and Studio PC can stay connected when you’re out. It takes about 10 minutes, once.', b: note('lock', 'Everything stays locked between your own devices. Nobody in between can read it.'), main: btn('Yes', 'stage', 'p', 'method'), alt: btn('Not now', 'back', 't')});
  if (D === 'phone' && !T.here && A.stage !== 'method') return step({bar, t: 'Continue on Studio PC', x: 'It’s easier with a bigger screen. Your progress is saved on both.', main: btn('Open it on Studio PC', 'onpc', 'p', '', 'computer'), alt: btn('Continue on this phone', 'here', 't')});
  if (A.stage === 'method') return step({bar, t: 'How should your devices reach each other?', x: 'The recommended way opens nothing on your router and hides your home’s address.', b: `<div role="radiogroup" style="display:grid;gap:10px">${pick(A.g === 'cf', 'g', 'cf', 'cloud', 'Cloudflare', 'Free. You need your own domain name, which has a small yearly fee.', 'Recommended')}
    <details ${A.g !== 'cf' || T.more ? 'open' : ''}><summary>${T.more ? 'Without a domain name' : 'More options'}</summary><div>${pick(A.g === 'vpn', 'g', 'vpn', 'vpn_lock', 'Tailscale or another VPN', 'No domain needed. Installs one more app on each device.')}${pick(A.g === 'self', 'g', 'self', 'dns', 'Your own tunnel server', 'Pangolin, frp or rathole on a server you rent')}${pick(A.g === 'other', 'g', 'other', 'link', 'Another tunnel', 'Paste its web address')}${pick(A.g === 'proxy', 'g', 'proxy', 'router', 'Your own domain and web server', 'Advanced. Opens a port on your router.')}${pick(A.g === 'manual', 'g', 'manual', 'checklist', 'Cloudflare, by hand', 'You change each setting yourself')}${pick(A.g === 'home', 'g', 'home', 'home', 'Only at home', 'FluidLink waits until you’re back')}</div></details></div>`, main: btn('Continue', 'start', 'p'), alt: A.g === 'cf' && !T.more ? btn('I don’t have a domain name', 'nodomain', 't') : ''});
  return A.g === 'cf' ? cfPage() : guidePage();
}
function checkBox(ok, bad) {
  const c = S.away.chk;
  if (c === 'short') return note('error', `<b>${GUIDES[S.away.g].s?.[S.away.i]?.val ? 'A web address starts with https://' : 'That’s too short. Copy the whole thing and try again.'}</b>${btn('Clear and try again', 'replace', 's')}`, 'err');
  return c === 'run' ? wait('Checking…') : c === 'ok' ? note('check_circle', `<b>${ok}</b>`, 'ok') : c === 'bad' ? note('error', `<b>${bad[0]}</b>${btn(bad[1], 'fixchk', 's')}`, 'err') : '';
}
function guidePage() {
  const A = S.away, G = GUIDES[A.g], n = G.s.length + 1, bar = G.n;
  if (A.i >= G.s.length) return testStep(bar, n);
  const s = G.s[A.i], c = A.chk, conf = CONF[A.prog];
  const b = `${s.warn ? note('warning', 'Most people don’t need this. Strangers will be able to knock on your router, although FluidLink won’t answer them.', 'warn') : ''}${s.open ? drawing(s.open) + btn('Open the page', 'web', '', s.open.join('|'), 'open_in_new') : ''}${s.prog ? `<div class="chips">${Object.keys(CONF).map(k => `<button aria-pressed="${A.prog === k}" data-a="prog" data-v="${k}">${k}</button>`).join('')}</div>` : ''}${s.conf ? copy(...conf) : ''}${(s.c || []).map(x => copy(...x)).join('')}${s.paste ? pasteBox(s.paste, s.val) : ''}${s.ok ? checkBox(s.ok, s.bad) : ''}${G.more && !A.i ? `<p class="mut">${G.more}</p>` : ''}`;
  const main = s.self ? btn(s.warn ? 'I understand, continue' : s.prog ? 'Continue' : 'I’ve done this', 'next', 'p') : c === 'ok' ? btn('Continue', 'next', 'p') : `<button class="btn p" data-a="check" ${s.paste ? 'data-need' : ''} ${c === 'run' ? 'disabled data-run' : ''}>Check</button>`;
  return step({bar, n: A.i + 1, of: n, t: s.t, x: s.x, b, main, alt: s.warn ? btn('Use Cloudflare instead', 'usecf', 't') : ''});
}
/* A hidden value shows as dots with an eye button. Once it passes its check, only "Saved · Replace" is left. */
const pasteBox = (l, val) => S.away.chk === 'ok' ? `<div class="copy"><span class="tx"><small>${l}</small><b>${val ? esc(V.tok) : 'Saved'}</b></span>${btn('Replace', 'replace', 's')}</div>` : field(l, 'tok', {secret: !val, hint: val ? 'https://…' : 'Type or paste it here'});
const okTok = () => V.tok.trim().length >= (GUIDES[S.away.g].s?.[S.away.i]?.val ? 1 : 8);
const CHANGES = [['A tunnel named “fluidlink”', 'So Studio PC can be reached without opening your router'], ['The address ' + HOST, 'Where your devices look when you’re out'], ['A pass for each linked device', 'So Cloudflare knows your devices'], ['A rule that blocks everyone else', 'Only for this address'], ['Safety settings for this address', 'Modern encryption, nothing stored, a limit on sign-in tries']];
const NEED = [['Cloudflare Tunnel', 'Edit'], ['DNS', 'Edit'], ['SSL and Certificates', 'Edit'], ['Zone WAF', 'Edit'], ['Zone Settings', 'Edit'], ['Zone', 'Read']];
function cfPage() {
  const A = S.away, bar = 'Cloudflare', of = 4;
  if (A.i === 0) return step({bar, n: 1, of, t: 'Protect your Cloudflare account', x: 'Turn on a passkey or security key there. Whoever controls that account controls your connection.', b: `${drawing(['My Profile › Authentication', 'Add a passkey'])}${btn('Open the page', 'web', '', 'My Profile › Authentication|Add a passkey', 'open_in_new')}<p class="mut">FluidLink can’t see this setting, so it takes your word for it.</p>`, main: btn('I’ve done this', 'next', 'p')});
  if (A.i === 1) return step({bar, n: 2, of, t: 'Create a setup token', x: 'It lets FluidLink set things up for you, and you delete it at the end. The page opens already filled in.', b: `${drawing(['API Tokens › Create', 'Create Token'])}${btn('Open the page', 'web', '', 'API Tokens › Create|Create Token', 'open_in_new')}<details><summary>What it allows</summary><div class="list">${NEED.map(([a, b]) => row('check', a, b)).join('')}</div></details>`, main: `<button class="btn p" data-a="next" ${S.copied ? '' : 'disabled'}>I copied the token</button>`, alt: `<p class="mut mid">${S.copied ? 'Token copied' : 'Open the page to create it first'}</p>`});
  if (A.i === 2) {
    if (A.cf === 'token') return step({bar, n: 3, of, t: 'Enter the setup token', x: 'Type or paste it. It’s kept hidden, and deleted from FluidLink when setup ends.', b: `${pasteBox('Setup token')}${checkBox('The token works', ['The token can’t change DNS. Add “DNS: Edit” to it.', 'Open the token page'])}`, main: A.chk === 'ok' ? btn('Continue', 'cfs', 'p', 'domain') : `<button class="btn p" data-a="check" data-need ${A.chk === 'run' ? 'disabled data-run' : ''}>Check the token</button>`});
    if (A.cf === 'domain') return step({bar, n: 3, of, t: 'Choose your domain name', x: 'FluidLink found these in your account. Your website and email there won’t change.', b: `<div role="radiogroup" style="display:grid;gap:10px">${pick(A.dom !== 2, 'dom', 1, 'language', DOMAIN, 'Devices will use ' + HOST)}${pick(A.dom === 2, 'dom', 2, 'language', 'marlowphotos.example', 'Has a website on it')}</div>`, main: btn('Continue', 'cfs', 'p', 'list')});
    const run = A.cf === 'run', all = A.made >= CHANGES.length;
    const dom = A.dom === 2 ? 'marlowphotos.example' : DOMAIN;
    return step({bar, n: 3, of, t: run ? all ? 'Everything is set up' : 'Setting things up' : 'FluidLink will add these 5 things', x: 'Nothing else in your Cloudflare account is changed or deleted.', b: `<div class="list">${CHANGES.map(([a, b], i) => row(run ? i < A.made ? 'check_circle' : i === A.made ? 'progress_activity' : 'circle' : 'add', a.replace(DOMAIN, dom), run && i < A.made ? 'Done' : b)).join('')}</div>`, main: run ? `<button class="btn p" data-a="next" ${all ? '' : 'disabled'}>Continue</button>` : btn('Add them', 'cfrun', 'p')});
  }
  return testStep(bar, 4);
}
function testStep(bar, n) {
  const A = S.away, ready = S.test > ROWS.length - 1, bad = S.testbad && A.g !== 'vpn';
  if (A.cf === 'del' && A.g === 'cf') return step({bar, n, of: n, t: 'Delete the setup token in Cloudflare', x: 'FluidLink has already forgotten it. Deleting it there means nobody can ever use it.', b: `${drawing(['API Tokens', 'Delete'])}${btn('Open the page', 'web', '', 'API Tokens|Delete', 'open_in_new')}<p class="mut">FluidLink keeps a smaller key that can only add and cancel device passes.</p>`, main: btn('I deleted it', 'awayend', 'p')});
  return step({bar, n, of: n, t: ready ? bad ? 'One thing needs fixing' : 'It all works' : 'Testing the connection', x: 'Your phone is trying it as if you were out.', b: testRows(true), main: ready ? bad ? btn('Fix it', 'fixtest', 'p') : btn('Continue', A.g === 'cf' ? 'cfs' : 'awayend', 'p', 'del') : ''});
}

/* ---------- test connection ---------- */
const ROWS = ['Home network', 'VPN', 'Away-from-home address', 'This is your Studio PC', 'This device is approved', 'Gate', 'Encryption', 'Sync'];
function runTest() { S.test = 0; S.testbad = useFail(); const f = () => { S.test++; if (S.test < ROWS.length) later(280, f); }; later(400, f); }
function testRows(setup) {
  const g = setup ? S.away.g : S.away.on, pub = g && g !== 'vpn' && g !== 'home', away = S.loc === 'away' || setup;
  const cut = !setup && S.loc === 'away' && !remote();
  const v = [S.loc === 'away' ? ['–', 'Not at home right now'] : ['ok', 'Reached in 4 ms'], g === 'vpn' ? ['ok', 'Tailscale, 31 ms'] : ['–', cut ? 'Not set up' : 'Not set up, and not needed'], S.set.nopub && pub ? ['–', 'Turned off in Security'] : pub ? ['ok', 'Reached in 38 ms'] : ['–', g === 'vpn' ? 'Not needed with a VPN' : 'Not set up'], cut ? ['–', 'Couldn’t check yet'] : ['ok', 'Its key matches the one saved when you linked'], cut ? ['–', 'Couldn’t check yet'] : ['ok', 'Yes, full use'], pub ? S.testbad ? ['bad', 'This device’s pass is missing, so the gate blocked it'] : ['ok', g === 'cf' || g === 'manual' ? 'Strangers are blocked before they reach you' : 'None, but FluidLink itself still turns strangers away'] : ['–', 'Not needed'], cut ? ['–', 'Couldn’t check yet'] : ['ok', 'Locked between your two devices'], cut ? ['bad', '2 things are waiting to send'] : S.testbad && pub ? ['–', 'Waits for the gate'] : ['ok', 'Up to date']];
  const method = {cf: 'Cloudflare', manual: 'Cloudflare', vpn: 'Tailscale', self: S.away.prog, other: 'your tunnel', proxy: 'your domain'}[g];
  return `${S.test >= ROWS.length ? cut ? note('cloud_off', `<b>Not connected</b><small>There’s no way to reach home from here yet.</small>${btn('Set one up', 'go', 's p', 'away')}`, 'err') : S.testbad && pub ? note('error', `<b>Not connected yet</b><small>Make a new pass for this device, then test again.</small>${btn('Make a new pass', 'fixtest', 's')}`, 'err') : note('check_circle', `<b>Connected through: ${away ? method || 'Home' : 'Home'}</b>`, 'ok') : ''}<div class="list" role="status">${ROWS.map((r, i) => i < S.test ? row(v[i][0] === 'ok' ? 'check_circle' : v[i][0] === 'bad' ? 'error' : 'remove', r, v[i][1]).replace('class="i ', `class="i ${{ok: 'ok', bad: 'err'}[v[i][0]] || ''} `) : row(i === S.test ? 'progress_activity' : 'circle', r, i === S.test ? 'Checking…' : 'Waiting')).join('')}</div>`;
}

/* ---------- linked devices, security, help ---------- */
const devicesPage = D => step({bar: 'Linked devices', wide: 'wide', t: 'Linked devices', b: `${S.linked.includes('old') && S.older ? note('shield', `<b>Garage laptop uses an older link</b><small>It still works. Upgrading gives it stronger keys.</small>${btn('Upgrade security', 'upgrade', 's p')}`, 'warn') : ''}<div class="list">${S.linked.map(x => row(ICON[x], NAME[x] + (x === D ? ' (this device)' : ''), x === D ? 'Secure chip key' : online(x) ? 'Connected through: ' + (D === 'phone' || x === 'phone' ? via() : 'Home') : 'Offline', 'dev', x)).join('')}</div>`, main: btn('Link a device', 'go', 'p', 'link')});
function devPage(D) {
  const x = S.tmp[D].x || 'phone', me = x === D, T = S.tmp[D], old = x === 'old' && S.older;
  if (T.lost) return step({bar: NAME[x], t: `Did you lose ${NAME[x]}?`, x: 'FluidLink cuts it off right away. This can’t be undone, but you can link it again if you find it.', b: `<div class="list">${row('link_off', 'It loses access now', 'Even if someone has it unlocked')}${S.away.on === 'cf' || S.away.on === 'manual' ? row('block', 'Its Cloudflare pass is cancelled', 'It can’t reach your address') : ''}${row('key', 'Your shared keys are replaced', 'Its old keys open nothing new')}${row('notifications', 'Your other devices are told', 'So a change is never a surprise')}</div>${note('info', '<small>Photos and texts already saved on it stay locked behind its PIN.</small>')}`, main: btn('Cut it off', 'remove', 'e', x), alt: btn('Cancel', 'unlost', 't')});
  const sh = S.share[x] || (x === 'tv' ? 'show' : 'all');
  return step({bar: 'Linked devices', wide: 'wide', t: NAME[x], b: `<div class="list">${row(ICON[x], 'Type', {desk: 'Windows computer', phone: 'Android phone', tv: 'Android TV', lap: 'Linux laptop', old: 'Linux laptop'}[x])}${row('tune', 'What you share', {all: 'Everything', some: 'Photos and files only', show: 'Only show things'}[sh], me ? '' : 'cycle', x)}${row('route', 'Connected through', me ? 'This device' : online(x) ? via() : 'Not connected')}${row('key', 'This device’s key', old ? 'Older key' : x === 'lap' ? 'Software key: this laptop has no secure chip' : 'Kept in its secure chip')}${row('how_to_reg', 'Approved by', x === 'phone' ? NAME.desk : x === 'desk' ? 'First device' : x === 'old' ? NAME.desk : NAME.phone)}${row('schedule', 'Last seen', online(x) ? 'Now' : 'Yesterday, 6:42 PM')}</div>${me ? '' : `<div class="list">${row('edit', 'Rename', 'Change its name', 'say', 'Type a new name here')}${row('network_check', 'Test connection', 'Check every part', 'go', 'test')}${row('gpp_bad', 'Lost device', 'Cut it off now', 'lost', x)}</div>`}`, main: me ? '' : btn(`Unlink ${NAME[x]}`, 'remove', 'e', x)});
}
const securityPage = D => step({bar: 'Security', wide: 'wide', t: 'Security', b: `<div class="list">${row('pin', S.pin[D] ? 'Change your PIN' : 'Choose a PIN', S.pin[D] ? 'Fingerprint and PIN open FluidLink' : 'Not set yet', 'go', 'pin')}<label class="row" for="lock-${D}">${I('timer')}<span class="tx"><b>Lock FluidLink</b><small>After you leave it</small></span><select class="sel" id="lock-${D}" data-s="lock">${[['0', 'Right away'], ['5', 'After 5 minutes'], ['30', 'After 30 minutes']].map(([v, l]) => `<option value="${v}" ${S.set.lock === v ? 'selected' : ''}>${l}</option>`).join('')}</select></label>${tog('strict', 'Hold new texts while locked', 'Texts arrive when you unlock. Everything else keeps flowing.')}</div>
  <div class="list">${tog('nopub', 'Never use a public address', 'Only your home network or a VPN')}${row('travel_explore', 'Connect away from home', S.away.on ? 'On: ' + (S.away.on === 'home' ? 'only at home' : GUIDES[S.away.on].n) : 'Not set up', 'go', 'away')}</div>
  <div class="list">${row('key', 'Recovery words', S.words ? 'Saved' : 'Not saved yet', 'go', 'words')}${S.words ? row('restore', 'Test restore', 'Check that your words work, without changing anything', 'say', 'Your words work. Nothing was changed.') : ''}</div>
  <details><summary>Technical details</summary><small>Devices prove who they are with ML-DSA-87 and Ed25519 keys. Connections use TLS 1.3 with a hybrid post-quantum key exchange, inside whatever carries them. Planned for the real app, and not independently audited.</small></details>`});
const helpPage = () => step({bar: 'Help', wide: 'wide', t: 'What’s going wrong?', b: TROUBLE.map(([q, a, l, v]) => `<details class="trb"><summary>${q}</summary><div><p class="mut">${a}</p>${btn(l, 'trouble', 's p', v)}</div></details>`).join('')});
const testPage = D => step({bar: 'Test connection', wide: 'wide', t: S.test >= ROWS.length ? 'Test finished' : 'Testing the connection', b: testRows(false), main: btn('Test again', 'retest', '')});
const PAGES = {home: homePage, link: linkPage, pin: pinPage, words: wordsPage, away: awayPage, test: testPage, devices: devicesPage, dev: devPage, security: securityPage, help: helpPage};

function overlay(D) {
  if (S.me && S.me.D === D) return `<div class="over"><div class="sheet" role="dialog" aria-modal="true" aria-label="Confirm it’s you"><h2 tabindex="-1">Confirm it’s you</h2><p class="mut">${S.me.why}</p>${S.me.fp ? `<p class="ok mid">${I('check_circle', 'f')} Fingerprint matched. Now your PIN.</p>${pad(S.me.pin)}<button class="btn p" data-a="meok" ${S.me.pin.length < 4 ? 'disabled' : ''}>Confirm</button>` : btn('Touch the fingerprint sensor', 'fp', 'p', '', 'fingerprint')}${btn('Cancel', 'mecancel', 't')}</div></div>`;
  if (S.web && S.web.D === D) return `<div class="over"><div class="page" role="dialog" aria-modal="true" aria-label="Pretend web page"><div class="url">${I('public')} Pretend web page: ${esc(S.web.w)}</div><div><b>${esc(S.web.w)}</b><small>In the real app, your browser opens the actual page here. Press the button to act as if you did it.</small>${btn(esc(S.web.h), 'webok', 'p')}</div></div></div>`;
  return '';
}

/* ---------- drawing ---------- */
let last = {};
const needs = () => document.querySelectorAll('[data-need]').forEach(b => { b.disabled = b.hasAttribute('data-run') || !V.tok.trim(); });
function draw() {
  for (const D of ['phone', 'desk', 'tv']) {
    const el = $('#' + D), html = (D === 'phone' ? `<div class="sb"><span>9:41</span><span>${I(S.loc === 'home' ? 'wifi' : 'signal_cellular_alt')}${I('battery_5_bar')}</span></div>` : '') + PAGES[top(D)](D) + overlay(D) + (S.toast && S.toast.D === D ? `<div class="toast" role="status">${esc(S.toast.m)}</div>` : '');
    if (last[D] === html) continue;
    const ff = document.activeElement?.dataset?.f, inEl = el.contains(document.activeElement), y = el.querySelector('.body')?.scrollTop, h = el.querySelector('h2')?.textContent, f = el.contains(document.activeElement) && document.activeElement, k = f && [f.dataset.a, f.dataset.v], open = [...el.querySelectorAll('details')].map(d => d.open);
    el.innerHTML = html; last[D] = html;
    const same = h === el.querySelector('h2')?.textContent;
    if (same) { const b = el.querySelector('.body'); if (b) b.scrollTop = y; el.querySelectorAll('details').forEach((d, i) => { if (open[i]) d.open = true; }); }
    if (ff && inEl && el.querySelector(`[data-f="${ff}"]`)) { const n = el.querySelector(`[data-f="${ff}"]`); n.value = V[ff]; n.focus({preventScroll: true}); n.setSelectionRange(V[ff].length, V[ff].length); } else if (f) { const o = el.querySelector('.over'); const t = !o && same && [...el.querySelectorAll('[data-a]')].find(e => e.dataset.a === k[0] && e.dataset.v === k[1] && !e.disabled) || o && [...o.querySelectorAll('[data-a]')].find(e => e.dataset.a === k[0] && e.dataset.v === k[1]) || (o || el).querySelector('h2') || el.querySelector('button'); t?.focus({preventScroll: true}); }
  }
  document.querySelectorAll('[data-f]').forEach(e => { if (e.value !== V[e.dataset.f]) e.value = V[e.dataset.f]; });
  needs();
  const vis = S.view === 'tv' ? ['phone', 'tv'] : ['phone', 'desk'];
  if (!vis.includes(S.cur)) S.cur = vis[1];
  document.querySelectorAll('.dev').forEach(e => { e.hidden = !vis.includes(e.dataset.dev); e.classList.toggle('cur', e.dataset.dev === S.cur); });
  const wants = D => S.pair && S.pair.approver === D && S.pair.st !== 'done' || D === 'phone' && S.tvcode && !mine(D);
  $('#tabs').innerHTML = vis.map(D => `<button data-a="cur" data-v="${D}" aria-pressed="${S.cur === D}">${{phone: 'Phone', desk: 'Computer', tv: 'TV'}[D]}${wants(D) && S.cur !== D ? '<span class="dot n" title="Needs you"></span>' : ''}</button>`).join('');
}

/* ---------- actions ---------- */
function confirmMe(D, why, act, v) { if (S.pin[D]) S.me = {D, why, act, v, pin: '', fp: false}; else DO[act](D, v); }
function startPair(joiner, approver) {
  S.pair = {joiner, approver, st: 'code', share: joiner === 'tv' ? 'show' : 'all', ack: []}; S.tvcode = false;
  for (const D of [joiner, approver]) if (S.d[D]) S.d[D] = ['home', 'link'];
}
const resetAway = () => Object.assign(S.away, {i: 0, chk: '', made: 0, cf: 'token'}, V.tok = '', SHOW = false);
const DO = {
  linkdone(D) {
    const p = S.pair; p.st = 'done'; S.qr = '';
    for (const x of [p.approver, p.joiner]) if (!S.linked.includes(x)) S.linked.push(x);
    S.share[p.joiner] = p.share;
  },
  removed(D, x) { S.linked = S.linked.filter(y => y !== x); if (S.linked.length < 2) S.linked = []; S.d[D] = S.linked.length ? ['home', 'devices'] : ['home']; S.tmp[D] = {}; if (S.d[x]) S.d[x] = ['home']; toast(D, NAME[x] + ' is cut off'); },
  upgraded(D) { S.older = false; toast(D, 'Garage laptop upgrades when it’s next online'); },
};
const A = {
  cur(D, v) { S.cur = v; },
  go(D, v) { go(D, v); },
  back(D) {
    const p = top(D), T = S.tmp[D], W = S.away;
    if (p === 'link' && mine(D)) return S.pair.st === 'done' ? A.afterlink(D) : A.cancelpair(D);
    if (p === 'link' && (T.cam || T.m)) { S.tmp[D] = {}; return; }
    if (p === 'pin' && T.first) { S.tmp[D] = {}; return; }
    if (p === 'words' && T.w) { T.w = T.w === '2' ? '1' : ''; T.bad = 0; return; }
    if (p === 'dev' && T.lost) { T.lost = 0; return; }
    if (p === 'away' && W.stage && (D === 'desk' || T.here || W.stage === 'method')) {
      if (W.stage === 'method') { if (!W.on) { W.stage = ''; return; } }
      else if (W.cf === 'del') { W.cf = 'run'; return; }
      else if (W.g === 'cf' && W.i === 2 && W.cf !== 'token' && W.cf !== 'run') { W.cf = W.cf === 'list' ? 'domain' : 'token'; return; }
      else if (W.i > 0) { W.i--; W.chk = ''; V.tok = ''; SHOW = false; return; }
      else { W.stage = 'method'; return; }
    }
    if (p === 'link' && S.qr === D) S.qr = '';
    if (p === 'link' && D === 'tv') S.tvcode = false;
    if (S.d[D].length > 1) S.d[D].pop();
    if (top(D) !== 'dev') S.tmp[D] = {};
  },
  copy(D, v) { navigator.clipboard?.writeText(v).catch(() => {}); toast(D, 'Copied'); },
  copysafe(D, v) { navigator.clipboard?.writeText(v).catch(() => {}); toast(D, 'Copied on this device only. Clears in 1 minute.'); },
  shot(D, v) { toast(D, v === 'words' ? 'Picture of your words saved to Pictures' : 'Picture of the code saved to Pictures'); },
  file(D, v) { toast(D, v === 'words' ? 'Saved to Documents: FluidLink recovery words.txt' : 'Saved to Documents: FluidLink link.txt'); },
  say(D, v) { toast(D, v); },
  lm(D, v) { S.tmp[D] = {m: v}; },
  showqr(D) { S.qr = D; if (D === 'tv') S.tvcode = S.linked.includes('phone'); if (S.tmp.phone.cam) A.cam('phone'); },
  cam(D) { S.tmp[D].cam = 1; if (S.qr && S.qr !== D) { const q = S.qr; later(1500, () => { if (S.tmp[D].cam && !mine(D) && S.qr === q) A.scanhit(D, q); }); } },
  scanhit(D, x) {
    if (!x) return toast(D, 'Open FluidLink on the other device first');
    const pair = [D, x], ap = S.linked.length ? pair.find(y => S.linked.includes(y)) || 'desk' : pair.includes('desk') ? 'desk' : 'phone';
    startPair(pair.find(y => y !== ap), ap);
  },
  match(D) { S.pair.st = 'perm'; },
  share(D, v) { S.pair.share = v; },
  approve(D) { confirmMe(D, `To link ${NAME[S.pair.joiner]}`, 'linkdone'); },
  cancelpair(D) { const p = S.pair; S.pair = null; S.qr = ''; for (const x of [p.joiner, p.approver]) if (S.d[x]) { home(x); toast(x, 'Linking stopped. Nothing was shared.'); } },
  afterlink(D) {
    const p = S.pair;
    if (p) { p.ack.push(D); if ([p.joiner, p.approver].every(x => !S.d[x] || p.ack.includes(x))) S.pair = null; }
    home(D); if (!S.pin[D] && D !== 'tv') go(D, 'pin');
  },
  key(D, k) { const o = S.me && S.me.D === D ? S.me : S.tmp[D]; o.pin = k === 'x' ? (o.pin || '').slice(0, -1) : ((o.pin || '') + k).slice(0, 12); },
  pinok(D) {
    const T = S.tmp[D];
    if (!T.first) { if (/^(\d)\1+$|^1234/.test(T.pin)) S.tmp[D] = {bad: 'That PIN is easy to guess. Try another.'}; else S.tmp[D] = {first: T.pin}; return; }
    if (T.first !== T.pin) { S.tmp[D] = {bad: 'Those two didn’t match. Choose your PIN again.'}; return; }
    S.pin[D] = 1; home(D); toast(D, 'PIN saved'); if (D === 'desk' && !S.words) go(D, 'words');
  },
  w(D, v) { S.tmp[D] = {w: v}; },
  wpick(D, v) { if (v !== 'lemon') { S.tmp[D].bad = 1; return; } S.words = true; home(D); if (!S.away.on) go(D, 'away'); toast(D, 'Recovery words saved'); },
  stage(D, v) { S.away.stage = v; },
  g(D, v) { S.away.g = v; if (v !== 'cf') S.tmp[D].more = S.tmp[D].more || 0; },
  nodomain(D) { S.away.g = 'vpn'; S.tmp[D].more = 1; },
  start(D) { const W = S.away; if (W.g === 'home') { W.on = 'home'; W.stage = 'method'; home(D); toast(D, 'FluidLink will only work at home'); return; } W.stage = 'run'; resetAway(); S.copied = 0; },
  usecf() { S.away.g = 'cf'; resetAway(); },
  onpc(D) { S.d.desk = ['home', 'away']; S.tmp.desk = {}; S.cur = 'desk'; S.view = 'desk'; home(D); toast(D, 'Opened on Studio PC'); },
  here(D) { S.tmp[D].here = 1; },
  prog(D, v) { S.away.prog = v; },
  web(D, v) { const [w, h] = v.split('|'); S.web = {D, w, h}; },
  webok(D) { const h = S.web.h; S.web = null; if (h === 'Create Token') S.copied = 1; toast(D, /Create Token|Copy code/.test(h) ? 'Copied. Back in FluidLink.' : 'Done. Back in FluidLink.'); },
  eye() { SHOW = !SHOW; },
  paste(D, k) { V[k] = {tok: GUIDES[S.away.g].s?.[S.away.i]?.val || 'sample-token-made-up-for-this-mockup', addr: '192.168.1.24', code: '4821-7730'}[k]; if (k === 'tok') S.away.chk = ''; toast(D, 'Pasted a made-up sample'); },
  typed(D, x) { if (!V.addr.trim() || V.code.replace(/\D/g, '').length !== 8) return toast(D, V.addr.trim() ? 'The code has 8 digits' : 'Type the address first'); V.addr = V.code = ''; A.scanhit(D, x); },
  replace() { V.tok = ''; SHOW = false; S.away.chk = ''; },
  check() {
    const g = GUIDES[S.away.g].s?.[S.away.i], typed = S.away.g === 'cf' || g?.paste;
    if (typed && (g?.val ? !/^https:\/\/\S+\.\S+/.test(V.tok.trim()) : !okTok())) { S.away.chk = 'short'; return; }
    SHOW = false; S.away.chk = 'run'; const bad = useFail(); later(1100, () => { S.away.chk = bad ? 'bad' : 'ok'; }); },
  fixchk(D) { A.check(); },
  next(D) { const W = S.away; W.i++; W.chk = ''; V.tok = ''; SHOW = false; const n = W.g === 'cf' ? 3 : GUIDES[W.g].s.length; if (W.g === 'cf' && W.i === 2) { W.cf = 'token'; W.made = 0; } if (W.i === n) { if (W.cf === 'del') W.cf = 'run'; runTest(); } },
  cfs(D, v) { S.away.cf = v; },
  dom(D, v) { S.away.dom = +v; },
  cfrun() { const W = S.away; W.cf = 'run'; W.made = 0; const f = () => { W.made++; if (W.made < CHANGES.length) later(650, f); }; later(650, f); },
  fixtest() { S.testbad = false; runTest(); },
  retest() { runTest(); },
  awayend() { S.away.on = S.away.g; S.away.stage = 'end'; },
  awaydone(D) { S.away.stage = 'method'; home(D); },
  awaylink(D) { S.away.stage = 'method'; home(D); go(D, 'link'); },
  dev(D, x) { if (D === 'tv') return go(D, 'test'); S.d[D].push('dev'); S.tmp[D] = {x}; },
  cycle(D, x) { const o = x === 'tv' ? ['show', 'all'] : ['all', 'some']; const c = S.share[x] || o[0]; S.share[x] = o[(o.indexOf(c) + 1) % 2]; toast(D, 'Changed'); },
  lost(D) { S.tmp[D].lost = 1; },
  unlost(D) { S.tmp[D].lost = 0; },
  remove(D, x) { confirmMe(D, `To cut off ${NAME[x]}`, 'removed', x); },
  upgrade(D) { confirmMe(D, 'To upgrade Garage laptop', 'upgraded'); },
  tog(D, k) { S.set[k] = !S.set[k]; },
  trouble(D, v) { if (v === 'pass') return toast(D, 'New pass made. Try again now.'); if (v === 'method') { S.away.stage = 'method'; return go(D, 'away'); } go(D, v); },
  fp() { S.me.fp = true; },
  mecancel() { S.me = null; },
  meok(D) { const m = S.me; S.me = null; DO[m.act](D, m.v); },
};
document.addEventListener('click', e => {
  const b = e.target.closest('[data-a]'); if (!b || b.disabled) return;
  const D = b.closest('.scr')?.id; A[b.dataset.a](D, b.dataset.v); draw();
});
document.addEventListener('keydown', e => {
  const D = e.target.closest?.('.scr')?.id; if (!D) return;
  if (e.key === 'Enter' && e.target.dataset.f) { e.preventDefault(); e.target.closest('.scr').querySelector('.foot .btn.p:not([disabled])')?.click(); }
  else if (e.key === 'Escape') { if (S.me) S.me = null; else if (S.web) S.web = null; else A.back(D); draw(); }
  else if ((top(D) === 'pin' || S.me?.fp) && /^\d$|^Backspace$/.test(e.key)) { A.key(D, e.key === 'Backspace' ? 'x' : e.key); draw(); }
});
document.addEventListener('input', e => {
  const k = e.target.dataset.f; if (!k) return;
  V[k] = e.target.value;
  if (k === 'tok' && S.away.chk) { S.away.chk = ''; draw(); } else { document.querySelectorAll(`[data-f="${k}"]`).forEach(o => { if (o !== e.target) o.value = V[k]; }); needs(); }
});
document.addEventListener('change', e => {
  const t = e.target;
  if (t.id === 'try') scenario(t.value);
  else if (t.id === 'loc') { S.loc = t.value; for (const D of ['phone', 'desk']) if (top(D) === 'test') runTest(); }
  else if (t.id === 'fail') S.fail = t.checked;
  else if (t.dataset.s) S.set[t.dataset.s] = t.value;
  draw();
});
scenario('fresh'); draw();
}
