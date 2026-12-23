/* FluidLink mockup. Plain script, no framework. Everything is simulated and made up. */
{
const $ = s => document.querySelector(s);
const esc = s => String(s).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const I = (n, f) => `<span class="i${f ? ' f' : ''}" aria-hidden="true">${n}</span>`;
const fmt = n => n.toLocaleString('en-US');
const sw = (on, a, d = '') => `<button class="sw${on ? ' on' : ''}" role="switch" aria-checked="${!!on}" data-a="${a}" ${d}></button>`;
const ico = (app, cls = '') => `<span class="ico ${cls}" style="--c:${app.c}">${I(app.i, 1)}</span>`;
const flIco = (cls = '') => `<span class="ico flg ${cls}">${I('devices', 1)}</span>`;

/* ---------------- made-up data ---------------- */
const APPS = [
  ['fmsg','FluidMessages','#2fa84f','chat'], ['fgal','FluidGallery','#ff9f0a','photo_library'],
  ['fcam','FluidCamera','#5e5ce6','photo_camera'], ['fmus','FluidMusic','#ff375f','music_note'],
  ['cal','CalendarLife','#0a84ff','calendar_month'], ['notes','Notes','#d9a600','sticky_note_2'],
  ['maps','Maps','#2f9e64','map'], ['wx','Weather','#3aa0e8','partly_cloudy_day'],
  ['bank','Bank','#1f7a8c','account_balance'], ['fit','Fitness','#ff6b3d','directions_run'],
  ['fbud','FluidBudgeting','#30b0c7','savings'], ['clock','Clock','#636366','schedule'],
  ['shop','Groceries','#34a853','shopping_cart'], ['ftv','FluidTV remote','#7d5cff','settings_remote'],
  ['scan','Scanner','#6e6e78','document_scanner'], ['pod','Podcasts','#bf5af2','podcasts'],
].map(([id, n, c, i]) => ({id, n, c, i}));
const W1 = ['Atlas','Bloom','Cedar','Drift','Ember','Fjord','Grove','Harbor','Iris','Juniper','Kite','Lumen','Meadow','Nova','Orbit','Pebble','Quill','Ridge','Sable','Tide','Umber','Vale','Willow','Yarrow','Zephyr'];
const W2 = [['Notes','edit_note'],['Pay','payments'],['Fit','fitness_center'],['Chat','forum'],['Read','menu_book'],['Draw','draw'],['Plan','event_note'],['Cook','restaurant'],['Radio','radio']];
const MORE_APPS = [];
W1.forEach((a, x) => W2.forEach(([b, i], y) => { if ((x + y) % 2 === 0) MORE_APPS.push({id: `g${x}_${y}`, n: `${a} ${b}`, c: `hsl(${(x * 37 + y * 53) % 360} 55% 45%)`, i}); }));
const PCAPPS = [['term','Terminal','#2b2d36','terminal'],['files','Files','#3d7be0','folder'],['text','Text Editor','#6a5acd','description'],['web','Web browser','#e8632b','public'],['krita','Krita','#3b8bd8','brush'],['sys','System Monitor','#30a46c','monitoring']].map(([id, n, c, i]) => ({id, n, c, i}));
const TVAPPS = [['ftv2','FluidTV Launcher','#7d5cff','live_tv'],['fmus2','FluidMusic','#ff375f','music_note'],['tvset','Settings','#636366','settings']].map(([id, n, c, i]) => ({id, n, c, i}));
const SCREEN_APP = {id:'screen', n:'My phone', c:'linear-gradient(#5ac8fa,#0a5cff)', i:'smartphone'};
const allApps = () => [SCREEN_APP, ...APPS, ...MORE_APPS, ...PCAPPS, ...TVAPPS];
const app = id => allApps().find(a => a.id === id) || APPS[0];

const FIRST = ['Maya','Sam','Jordan','Priya','Leo','Ava','Noah','Zoe','Kai','Mila','Omar','Ines','Theo','Lena','Ravi','Nora'];
const LAST = ['Ortiz','Lee','Park','Shah','Novak','Reyes','Kim','Haddad','Berg','Silva','Moreau','Okafor'];
const hue = s => [...s].reduce((a, c) => a + c.charCodeAt(0) * 7, 0) % 360;

const BASEDEV = [
  {id:'ph', n:'My phone', k:'phone', os:'Android 16', on:1, conn:'Wi-Fi', ms:12, bat:82, ic:'smartphone', free:'214 GB free'},
  {id:'tab', n:'Kitchen tablet', k:'tablet', os:'Android 15', on:1, conn:'USB cable', ms:4, bat:54, chg:1, ic:'tablet_android', free:'41 GB free'},
  {id:'lap', n:'Workshop laptop', k:'pc', os:'Fedora Linux', on:1, conn:'Tailscale', ms:31, bat:71, ic:'laptop', free:'380 GB free'},
  {id:'tv', n:'Living room TV', k:'tv', os:'Android TV', on:0, conn:'Wi-Fi', last:'2 h ago', ic:'tv', free:''},
];
function genDevices() {
  const kinds = [['phone','smartphone','Test phone'],['tablet','tablet_android','Lab tablet'],['pc','computer','Studio PC'],['pc','laptop','Office laptop'],['tv','tv','Kiosk screen']];
  const out = BASEDEV.map(d => ({...d}));
  for (let i = 0; i < 46; i++) {
    const [k, ic, nm] = kinds[i % kinds.length];
    const on = (i * 7) % 10 > 1;
    out.push({id:'g' + i, n:`${nm} ${String(i + 2).padStart(2, '0')}`, k, ic, os: k === 'pc' ? ['Windows 11','macOS 15','Ubuntu 24.04'][i % 3] : k === 'tv' ? 'Android TV' : 'Android ' + (13 + i % 4),
      on, conn: ['Wi-Fi','Tailscale','USB cable','WireGuard'][i % 4], ms: 8 + (i * 13) % 60, bat: k === 'pc' || k === 'tv' ? null : 15 + (i * 17) % 85, last: on ? '' : `${1 + i % 9} d ago`, free:''});
  }
  return out;
}
const CAPS = {phone:['home','screen','apps','photos','files','messages','tools'], tablet:['home','screen','apps','photos','files','tools'], pc:['home','screen','apps','files','tools'], tv:['home','screen','apps','tools']};
const NAV = [['home','Devices','devices'],['screen','Screen','cast'],['apps','Apps','apps'],['photos','Photos','photo_library'],['files','Files','folder'],['messages','Messages','chat'],['tools','Tools','widgets']];
const PCNAME = {win:'Desk PC', mac:'Studio Mac', lin:'Home desktop'};
const FM = {win:'File Explorer', mac:'Finder', lin:'Files'};
const TB = {win:'taskbar', mac:'Dock', lin:'panel'};
const MENU = {win:'Start menu', mac:'Launchpad', lin:'app menu'};
const EDITORS = {
  win:[['Photos','#0a84ff'],['Paint','#e8632b'],['Adobe Photoshop','#31a8ff'],['Affinity Photo','#7e4dd2'],['GIMP','#7a6a53'],['Krita','#3b8bd8'],['Paint.NET','#2f6fd6'],['FluidGallery editor','#ff9f0a']],
  mac:[['Preview','#5ac8fa'],['Photos','#ff9f0a'],['Pixelmator Pro','#ff375f'],['Affinity Photo','#7e4dd2'],['Adobe Photoshop','#31a8ff'],['GIMP','#7a6a53'],['FluidGallery editor','#ff9f0a']],
  lin:[['GIMP','#7a6a53'],['Krita','#3b8bd8'],['darktable','#555'],['RawTherapee','#c0392b'],['Pinta','#2f9e64'],['FluidGallery editor','#ff9f0a']],
};
const SIZES = {phone:[360,760,'full'], fold:[690,840,'full'], tablet:[1100,760,'full'], laptop:[1280,800,'win'], wide:[1680,920,'win'], tv:[1280,720,'tv'], ultra:[2560,1080,'win'], short:[1280,460,'win'], split:[1280,330,'full']};

/* photos: generated on demand so 12,480 costs nothing */
const PCOUNT = {none:0, few:48, lots:12480};
const pdate = i => S.data === 'few' ? [0,0,0,0,0,0,1,1,1,1,1,1,1,1,1,3,3,3,3,3,3,3,3,3,3,3,3,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7][i] ?? 7 : Math.floor(i / 37) + (i >= 37 ? 1 : 0);
const isShot = i => i % 9 === 3, isVid = i => i % 11 === 5, isFav = i => i % 13 === 2;
const pname = i => isShot(i) ? `Screenshot_20261221-${String(940 - i).padStart(4, '0')}.png` : isVid(i) ? `VID_${String(2400 - i).padStart(4, '0')}.mp4` : `IMG_${String(2400 - i).padStart(4, '0')}.jpg`;
function thumb(i) {
  if (isShot(i)) return `linear-gradient(#0a84ff 0 9%,transparent 9%),repeating-linear-gradient(#1d1e24 0 9%,#2a2b33 9% 10%),#111`;
  const h = (i * 47 + 20) % 360, h2 = (h + 40 + (i * 13) % 80) % 360, k = i % 4;
  if (k === 0) return `radial-gradient(circle at 70% 30%,hsl(${h} 90% 85%) 0 10%,transparent 11%),linear-gradient(hsl(${h} 60% 62%) 0 58%,hsl(${h2} 45% 26%) 58%)`;
  if (k === 1) return `radial-gradient(60% 50% at 50% 100%,hsl(${h2} 50% 35%),transparent),linear-gradient(160deg,hsl(${h} 55% 58%),hsl(${h2} 50% 20%))`;
  if (k === 2) return `radial-gradient(circle at 50% 42%,hsl(${h} 40% 82%) 0 18%,hsl(${h} 35% 42%) 19% 27%,transparent 28%),linear-gradient(hsl(${h2} 30% 32%),hsl(${h2} 35% 16%))`;
  return `linear-gradient(transparent 62%,hsl(${h2} 40% 22%) 62% 66%,transparent 66%),linear-gradient(200deg,hsl(${h} 70% 72%),hsl(${(h + 180) % 360} 50% 32%))`;
}
const dayLabel = d => { if (d === 0) return 'Today'; if (d === 1) return 'Yesterday'; const t = new Date(2026, 11, 21 - d); return t.toLocaleDateString('en-US', {weekday:'short', month:'short', day:'numeric'}); };

/* files */
const FS = {
  'Internal storage': [['DCIM','d',2340],['Download','d',38],['Documents','d',6],['Music','d',412],['Pictures','d',214],['Recordings','d',9],['Android','d',0]],
  'Documents': [['Recipes','d',14],['Packing list.txt','txt','2 KB','Today 8:02'],['Lease renewal.pdf','pdf','412 KB','Dec 19'],['Trip budget.ods','sheet','38 KB','Dec 17'],['Resume 2026.odt','doc','64 KB','Dec 2'],['Insurance card.jpg','img','1.1 MB','Nov 28']],
  'Download': [['boarding-pass.pdf','pdf','188 KB','Today 7:40'],['firmware-v2.zip','zip','48 MB','Dec 20'],['concert-tickets.pdf','pdf','302 KB','Dec 18'],['wallpaper.png','img','3.4 MB','Dec 15'],['manual.pdf','pdf','2.2 MB','Dec 9'],['podcast-ep12.mp3','audio','61 MB','Dec 3']],
  'Music': [['Low Tide.flac','audio','28 MB','Dec 11'],['Northern Lines.mp3','audio','8 MB','Dec 10'],['Sunday Static.opus','audio','5 MB','Dec 1']],
  'Recordings': [['Voice note 14.m4a','audio','1.2 MB','Today 9:02'],['Lecture 3.m4a','audio','44 MB','Dec 16']],
};
const FICON = {d:['folder','#ffca28'], txt:['description','#9fb3c8'], pdf:['picture_as_pdf','#ff5a4f'], sheet:['table_chart','#30a46c'], doc:['article','#4f8dff'], img:['image','#ff9f0a'], zip:['folder_zip','#b38b59'], audio:['audio_file','#bf5af2']};
let NOTE = 'Passport\nChargers (phone, laptop)\nRain jacket\nBoarding pass (in Download)\nSnacks for the train';

/* messages */
const CONVS = [
  {n:'Maya Ortiz', m:[['t','Are we still on for 7?','8:12'],['me','Yes! Table for 4 at the corner place','8:14'],['t','Perfect, see you there','8:15']]},
  {n:'Sam Lee', m:[['t','Sent you the photos from Saturday','Yesterday'],['me','They look great, thanks','Yesterday']]},
  {n:'Family', g:1, m:[['t','Mum: Dinner Sunday at 6?','Yesterday'],['t','Leo: I’ll bring dessert','Yesterday']]},
  {n:'Jordan Park', m:[['me','Can you send the lease PDF?','Dec 19'],['t','Done, check your email','Dec 19']]},
  {n:'555-0142', m:[['t','Your verification code is 482913. It expires in 10 minutes.','Dec 18']]},
  {n:'Priya Shah', m:[['t','Happy holidays!','Dec 17']]},
];
const NOTIFS = [
  {a:'fmsg', t:'Maya Ortiz', b:'Perfect, see you there', w:'2 min', reply:1},
  {a:'cal', t:'Dentist', b:'Tomorrow 10:30 · Main St Clinic', w:'20 min'},
  {a:'bank', t:'Card payment', b:'$18.40 at Corner Café', w:'1 h'},
  {a:'fit', t:'Goal reached', b:'10,000 steps. Nice walk!', w:'3 h'},
];

/* ---------------- state ---------------- */
let S;
function fresh() {
  return {view: innerWidth < 1000 ? 'desk' : 'both', os:'win', size:'laptop', orient:'land', data:'few',
    page:'home', dev:'ph', theme:'black', accent:'#0a84ff', density:'Comfortable', text:100,
    phone:{scr:'home', app:null, shade:false, fl:'home'}, mirroring:true, land:false, quality:'Auto', screenOff:false,
    wins:[], focus:'main', main:null, pinned:['screen','fmsg','notes'], minimized:false,
    sel:new Set(), last:null, pfilter:'All', tile:120, shown:120, viewer:null, modal:null,
    editor:'ask', toast:null, notif:false, palette:false, pq:'', pi:0,
    path:['Internal storage'], fsel:null, conv:0, fm:false, fmHide:false, mtab:'Messages', sent:{},
    sq:'', sgroup:'link', set:{fmUse:true, off:false, winApps:true, edits:true, loc:false, heic:true, fmShow:true, combine:true, dnd:true, near:true, usbPref:true, inet:true, lock:false, ntext:true, calls:true, notif:true, clip:true},
    call:null, linked:true, usb:false, webcam:false, desktopFiles:[], newPhoto:0, dq:'', dfilter:'all', devAll:false, aq:'', afilter:'All', recent:['notes','fmus','maps'],
    playing:true, permWait:false, deleted:new Set(), dragOver:false};
}
function setData(d) {
  S.data = d; S.sel.clear(); S.shown = 120; S.viewer = null; S.path = ['Internal storage']; S.deleted = new Set(); S.devAll = false;
  if (d === 'none') { S.devs = []; S.linked = false; S.page = 'home'; S.wins = []; S.phone = {scr:'fl', fl:'onboard', shade:false}; S.mirroring = false; }
  else { S.devs = d === 'lots' ? genDevices() : BASEDEV.map(x => ({...x})); S.linked = true; if (!S.devs.find(x => x.id === S.dev)) S.dev = 'ph'; S.mirroring = true; if (S.phone.fl === 'onboard') S.phone = {scr:'home', fl:'home', shade:false}; }
}
S = fresh(); setData('few');
const cur = () => S.devs.find(d => d.id === S.dev) || S.devs[0];
const pc = () => PCNAME[S.os];
const caps = d => d ? CAPS[d.k] : ['home'];

/* ---------------- phone screens (shared by the phone, the mirror and previews) ---------------- */
function statusBar() {
  const live = S.linked && S.mirroring && !S.offline ? `<span class="chip-live">${I('cast', 1)}${esc(pc())}</span>` : '';
  const cam = S.webcam ? `<span class="chip-live" style="background:#30d158">${I('videocam', 1)}Webcam</span>` : '';
  return `<div class="sb" data-a="shade"><span>9:41${live}${cam}</span><span>${S.usb ? I('usb') : ''}${I('wifi', 1)}${I('signal_cellular_alt', 1)}<span class="bat">${I('battery_5_bar', 1)}82%</span></span></div>`;
}
function launcher() {
  const grid = APPS.slice(0, 11);
  return `<div class="pbody wall">
    <div class="clock"><b>9:41</b><span>Monday, December 21</span></div>
    <div class="pill-search">${I('search')}Search apps and the web</div>
    <div class="lgrid">${grid.map(a => `<button class="lapp" data-a="papp" data-id="${a.id}">${ico(a)}<span>${esc(a.n)}</span></button>`).join('')}
      <button class="lapp" data-a="pfl">${flIco()}<span>FluidLink</span></button></div>
    <div class="dock">${['fmsg','fcam','fgal','fmus'].map(id => `<button class="lapp" data-a="papp" data-id="${id}">${ico(app(id))}</button>`).join('')}</div>
  </div>`;
}
function appScreen(id) {
  const a = app(id), h = t => `<div class="ah" style="--c:${a.c}">${I(a.i, 1)}${esc(t || a.n)}</div>`;
  const wrap = b => `<div class="appscr" style="--c:${a.c}">${b}</div>`;
  switch (id) {
    case 'fmsg': return wrap(h() + `<div class="alist">${CONVS.slice(0, 5).map((c, k) => `<div class="ali" data-a="openconv" data-k="${k}"><span class="av" style="background:hsl(${hue(c.n)} 50% 42%)">${c.g ? I('group', 1) : esc(c.n[0])}</span><span class="tx"><b>${esc(c.n)}</b><small>${esc(c.m[c.m.length - 1][1])}</small></span><small class="mut">${c.m[c.m.length - 1][2]}</small></div>`).join('')}</div>`);
    case 'notes': return wrap(h('Packing list') + `<textarea class="notearea" data-in="note" aria-label="Note">${esc(NOTE)}</textarea>`);
    case 'fmus': return wrap(h() + `<div class="np">Low Tide<br><small style="font-weight:500">The Wavelengths</small></div><div class="ctrls"><span class="i">skip_previous</span><button class="pp" data-a="play" style="border:0">${I(S.playing ? 'pause' : 'play_arrow', 1)}</button><span class="i">skip_next</span></div>`);
    case 'maps': return wrap(h() + `<div class="mapv"><svg viewBox="0 0 300 400" width="100%" height="100%" preserveAspectRatio="xMidYMid slice"><rect width="300" height="400" fill="#1d2b23"/><path d="M-10 120 C80 100 120 180 310 150" stroke="#3b4a40" stroke-width="26" fill="none"/><path d="M90 -10 L140 410" stroke="#4a5a50" stroke-width="16"/><path d="M-10 300 L310 260" stroke="#4a5a50" stroke-width="12"/><path d="M60 330 C100 250 150 200 180 120" stroke="#0a84ff" stroke-width="6" fill="none" stroke-linecap="round"/><circle cx="60" cy="330" r="9" fill="#0a84ff" stroke="#fff" stroke-width="3"/><circle cx="180" cy="120" r="9" fill="#ff453a"/></svg></div><div class="card" style="margin:10px"><b>12 min</b> · 0.9 mi walk to Corner Café</div>`);
    case 'wx': return wrap(h() + `<div class="big">48°</div><div style="margin:0 16px" class="mut">Light rain until 3 PM · Low 39°</div><div class="alist" style="margin-top:12px">${['Tue 51° rain','Wed 46° cloudy','Thu 44° sunny','Fri 50° sunny'].map(x => `<div class="ali">${I('wb_cloudy')}<span class="tx">${x}</span></div>`).join('')}</div>`);
    case 'cal': return wrap(h() + `<div class="alist">${[['Today','Dinner with Maya · 7:00 PM'],['Tomorrow','Dentist · 10:30 AM'],['Wed','Team standup · 9:00 AM'],['Thu','Train to the coast · 8:15 AM']].map(([d, e]) => `<div class="ali"><span class="av" style="background:var(--c);border-radius:12px;font-size:12px">${d.slice(0, 3)}</span><span class="tx"><b>${e.split(' · ')[0]}</b><small>${d} · ${e.split(' · ')[1]}</small></span></div>`).join('')}</div>`);
    case 'bank': return wrap(h() + `<div class="card" style="margin:0 12px"><small class="mut">Everyday account</small><div class="big" style="margin:4px 0">$2,418.20</div></div><div class="alist" style="margin-top:8px">${[['Corner Café','-$18.40'],['Groceries','-$64.12'],['Pay day','+$2,140.00']].map(([n, v]) => `<div class="ali"><span class="tx"><b>${n}</b></span><b>${v}</b></div>`).join('')}</div>`);
    case 'fit': return wrap(h() + `<div class="rings"><svg width="170" height="170" viewBox="0 0 170 170"><circle cx="85" cy="85" r="70" stroke="#3a1a12" stroke-width="16" fill="none"/><circle cx="85" cy="85" r="70" stroke="#ff6b3d" stroke-width="16" fill="none" stroke-dasharray="440" stroke-dashoffset="40" stroke-linecap="round" transform="rotate(-90 85 85)"/><circle cx="85" cy="85" r="48" stroke="#123a1f" stroke-width="16" fill="none"/><circle cx="85" cy="85" r="48" stroke="#30d158" stroke-width="16" fill="none" stroke-dasharray="301" stroke-dashoffset="90" stroke-linecap="round" transform="rotate(-90 85 85)"/></svg></div><div class="big" style="text-align:center">10,214</div><div class="mut" style="text-align:center">steps today</div>`);
    case 'fcam': return wrap(`<div class="vf"></div><div class="shutter"><button data-a="shoot" style="border:0;background:none" aria-label="Take photo"><span style="display:block;width:64px;height:64px;border-radius:50%;border:5px solid #fff;background:rgba(255,255,255,.2)"></span></button></div>`);
    case 'fgal': return wrap(h() + `<div class="pgrid">${Array.from({length: 18}, (_, i) => `<div style="background:${thumb(i)}"></div>`).join('')}</div>`);
    case 'term': return wrap(`<div style="background:#111;color:#8ef0b2;font-family:ui-monospace,Menlo,monospace;padding:12px;flex:1;white-space:pre-wrap;font-size:13px">sam@workshop:~$ cargo build --release\n   Compiling fluidlink-core v0.1.0\n    Finished release in 41.2s\nsam@workshop:~$ ▌</div>`);
    default: return wrap(h() + `<div class="alist">${['Recent','Favourites','Shared with me','Settings'].map(x => `<div class="ali">${I('chevron_right')}<span class="tx">${x}</span></div>`).join('')}</div><div class="empty" style="padding:24px">${I(a.i, 1)}<p>${esc(a.n)} running on ${esc(cur() ? cur().n : 'your phone')}</p></div>`);
  }
}
function flPhone() {
  const p = S.phone.fl, d = cur();
  const back = `<button class="ib" data-a="flback" aria-label="Back">${I('arrow_back')}</button>`;
  if (p === 'onboard') return `<div class="pbody"><div class="ph">${flIco('sm')}<h2>FluidLink</h2></div>
    <div style="padding:0 18px;display:grid;gap:12px"><h3 style="margin:8px 0 0;font-size:24px;line-height:1.15">Link a computer</h3><p class="mut" style="margin:0">Open FluidLink on your computer. It shows up here by itself.</p>
    <div class="card" style="display:grid;gap:4px"><div class="sec" style="margin:0 0 4px">Nearby ${I('progress_activity')}</div>
    <button class="row" data-a="pickpc">${I('computer')}<span class="tx"><b>${esc(pc())}</b><small>${S.os === 'win' ? 'Windows 11' : S.os === 'mac' ? 'macOS 15' : 'Fedora Linux'} · same Wi-Fi</small></span>${I('chevron_right')}</button></div>
    <button class="btn" data-a="toast" data-m="Camera opens to scan the QR code on your computer">${I('qr_code_scanner')}Scan QR code</button>
    <button class="btn t" data-a="toast" data-m="Type the address and code shown on your computer">Type an address instead</button></div></div>`;
  if (p === 'match') return `<div class="pbody"><div class="ph">${back}<h2>Check the code</h2></div><div style="padding:10px 18px;display:grid;gap:14px;text-align:center">
    ${I('computer')}<p class="mut" style="margin:0">Make sure ${esc(pc())} shows the same code.</p><div class="code">482 913</div>
    <button class="btn p" data-a="linkdone">Connect</button><button class="btn t" data-a="linkno">Not this one</button></div></div>`;
  if (p === 'perm') return `<div class="pbody"><div class="ph">${flIco('sm')}<h2>FluidLink</h2></div><div style="padding:10px 18px;display:grid;gap:12px">
    <div class="card" style="display:grid;gap:10px;text-align:center">${I('cast')}<b style="font-size:19px">Let ${esc(pc())} see and control this screen?</b><span class="mut">It sees everything on the screen, including notifications. You can stop it from the notification at any time.</span>
    <button class="btn p" data-a="permok" data-v="always">Always allow for ${esc(pc())}</button><button class="btn" data-a="permok" data-v="once">Only this time</button><button class="btn t" data-a="permno">Don’t allow</button></div></div></div>`;
  if (p === 'touchpad') return `<div class="pbody"><div class="ph">${back}<h2>Touchpad</h2><button class="ib" data-a="toast" data-m="Keyboard opens: what you type goes to ${esc(pc())}">${I('keyboard')}</button></div>
    <div class="tpad">Move with one finger · scroll with two · tap to click</div><div class="kb"><button data-a="toast" data-m="Left click on ${esc(pc())}">Left click</button><button data-a="toast" data-m="Right click on ${esc(pc())}">Right click</button></div></div>`;
  if (p === 'remote') return `<div class="pbody"><div class="ph">${back}<h2>Presenter</h2></div><div style="display:grid;gap:12px;padding:14px">
    <div class="card" style="text-align:center"><b>Slide 4 of 18</b><div class="mut">Controls whatever is in front on ${esc(pc())}</div></div>
    <div class="kb" style="margin:0"><button data-a="toast" data-m="Previous slide">${I('arrow_back')}</button><button data-a="toast" data-m="Next slide" style="background:var(--p);color:#fff">${I('arrow_forward')}</button></div>
    <button class="btn" data-a="toast" data-m="Laser pointer on">${I('highlight')}Laser pointer</button></div></div>`;
  if (p === 'webcam') return `<div class="pbody" style="background:#000"><div class="vf" style="flex:1"></div><div style="padding:14px;display:grid;gap:8px"><div class="card" style="text-align:center"><b>In use as a webcam by ${esc(pc())}</b><div class="mut">Back camera · 1080p · microphone off</div></div><div class="kb" style="margin:0"><button data-a="toast" data-m="Switched to the front camera">${I('cameraswitch')}Flip</button><button data-a="webcamoff" style="background:var(--err);color:#fff">Stop</button></div></div></div>`;
  const others = S.devs.filter(x => x.k !== 'phone').slice(0, 3);
  const perms = [['See and control the screen','Always allowed','cast',1],['Photos and files','Allowed','photo_library',1],['Notifications','All apps except Bank','notifications',1],['Messages and calls','Allowed','chat',1],['Clipboard','Shared automatically','content_paste',S.set.clip],['Camera as webcam','Asks each time','videocam',0]];
  return `<div class="pbody" data-k="flh"><div class="ph">${flIco('sm')}<h2>FluidLink</h2><button class="ib" aria-label="Settings">${I('settings')}</button></div>
    <div style="padding:0 14px;display:grid;gap:10px">
      <div class="card" style="display:grid;gap:8px;background:linear-gradient(135deg,color-mix(in srgb,var(--p) 30%,var(--s1)),var(--s1))">
        <div style="display:flex;gap:12px;align-items:center">${I('computer')}<span style="flex:1;display:grid;line-height:1.25"><b style="font-size:17px">${esc(pc())}</b><small class="mut">${S.offline ? 'Out of range · reconnects by itself' : `Connected · ${S.usb ? 'USB cable · 3 ms' : 'Wi-Fi · 12 ms'}`}</small></span><span class="dot${S.offline ? ' off' : ''}"></span></div>
        ${S.mirroring && !S.offline ? `<div style="display:flex;gap:8px;align-items:center;font-size:13px"><span class="chip on">${I('cast')}Screen shared</span><button class="btn sm" data-a="stopmirror">Stop</button></div>` : ''}
      </div>
      <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px">${[['upload_file','Send files','sendfiles'],['touch_app','Touchpad','touchpad'],['slideshow','Presenter','remote'],['content_paste','Clipboard','clipsend'],['terminal','Commands','cmds'],['volume_up','Find PC','findpc']].map(([i, l, a]) => `<button class="card" data-a="${a}" style="border:0;display:grid;justify-items:center;gap:4px;padding:12px 4px;font-size:12.5px;font-weight:600;color:var(--ink)">${I(i)}${l}</button>`).join('')}</div>
      <div class="sec" style="margin:8px 4px 0">What ${esc(pc())} can use</div>
      <div class="card" style="padding:4px">${perms.map(([l, s, i, on]) => `<div class="row">${I(i)}<span class="tx"><b style="white-space:normal">${l}</b><small>${s}</small></span>${sw(on, 'noop')}</div>`).join('')}</div>
      <div class="sec" style="margin:8px 4px 0">Other devices <span>${S.devs.length > 4 ? fmt(S.devs.length - 1) + ' more' : ''}</span></div>
      <div class="card" style="padding:4px;margin-bottom:14px">${others.map(o => `<div class="row">${I(o.ic)}<span class="tx"><b>${esc(o.n)}</b><small>${o.on ? 'Online · ' + o.conn : 'Offline · ' + o.last}</small></span><span class="dot${o.on ? '' : ' off'}"></span></div>`).join('')}<button class="row" data-a="toast" data-m="Looking for devices nearby…">${I('add')}<span class="tx"><b>Link a device</b></span></button></div>
    </div></div>`;
}
function shade() {
  if (!S.phone.shade) return '';
  return `<div class="shade" data-a="noop">
    <div class="qs">${[['wifi',1],['bluetooth',1],['cast',S.mirroring],['do_not_disturb_on',0],['flashlight_on',0],['wifi_tethering',0],['screen_rotation',0],['dark_mode',1]].map(([i, on]) => `<button class="${on ? 'on' : ''}">${I(i)}</button>`).join('')}</div>
    ${S.linked ? `<div class="ncard"><div class="nh">${flIco('xs')}FluidLink · now</div><b>Linked to ${esc(pc())}</b><span class="mut">${S.mirroring ? 'Your screen is shared' : 'Ready'} · clipboard and notifications on</span><div class="acts">${S.mirroring ? `<button class="btn sm" data-a="stopmirror">Stop sharing screen</button>` : ''}<button class="btn sm" data-a="pfl">Open</button></div></div>` : ''}
    ${NOTIFS.slice(0, 3).map(n => `<div class="ncard"><div class="nh">${ico(app(n.a), 'xs')}${esc(app(n.a).n)} · ${n.w}</div><b>${esc(n.t)}</b><span>${esc(n.b)}</span></div>`).join('')}
    <button class="btn t" data-a="shade">Close</button></div>`;
}
function phoneHTML(ctx) {
  if (S.screenOff && ctx === 'p' && S.mirroring) return `<div class="pbody" style="background:#000;display:grid;place-items:center;text-align:center;color:#555;font-size:13px;padding:20px">Screen off to save battery<br>Mirroring to ${esc(pc())}</div>`;
  let body;
  if (S.phone.scr === 'app') body = `<div class="pbody" data-k="pa-${ctx}">${appScreen(S.phone.app)}</div>`;
  else if (S.phone.scr === 'fl') body = flPhone();
  else body = launcher();
  return statusBar() + body + `<button class="gest" data-a="phome" aria-label="Home"></button>` + shade();
}
const scaledPhone = (s, ctx, land) => { const w = land ? 744 : 344, h = land ? 344 : 744; return `<div style="width:${w * s}px;height:${h * s}px;border-radius:${36 * s}px;overflow:hidden"><div class="scr sf${themeCls()}" style="width:${w}px;height:${h}px;transform:scale(${s});transform-origin:0 0;border-radius:36px;--p:${S.accent}">${phoneHTML(ctx)}</div></div>`; };
const themeCls = () => S.theme === 'light' ? ' light' : S.theme === 'dark' ? ' gray' : '';

/* ---------------- FluidLink on the computer ---------------- */
function pageTitle() {
  const d = cur();
  if (!S.linked) return 'Welcome to FluidLink';
  return {home:'Devices', screen:'Screen', apps:'Apps', photos:'Photos', files:'Files', messages:'Messages', tools:'Tools', settings:'Settings', more:'More'}[S.page] + (d && !['home','settings','more'].includes(S.page) ? ` <small>${esc(d.n)}</small>` : '');
}
function navHTML(w) {
  const d = cur(), cp = caps(d);
  const devsw = d ? `<button class="devsw" data-a="go" data-p="home">${I(d.ic)}<span class="tx"><b>${esc(d.n)}</b><small><span class="dot${d.on ? '' : ' off'}"></span>${d.on ? (d.id === 'ph' && S.usb ? 'USB cable' : d.conn) : 'Offline'}${d.bat != null && d.on ? ' · ' + d.bat + '%' : ''}</small></span><span class="i exp">unfold_more</span></button>` : '';
  const items = NAV.map(([p, l, i]) => `<button class="nb${S.page === p ? ' on' : ''}${S.linked && cp.includes(p) ? '' : ' dis'}" data-a="go" data-p="${p}">${I(i, S.page === p)}<span>${l}</span>${p === 'messages' && S.linked ? '<span class="n">2</span>' : ''}</button>`).join('');
  return `<nav class="nav" aria-label="FluidLink">${devsw}${items}<div style="margin-top:auto"></div><button class="nb${S.page === 'settings' ? ' on' : ''}" data-a="go" data-p="settings">${I('settings', S.page === 'settings')}<span>Settings</span></button></nav>`;
}
function bnavHTML() {
  const it = [['home','Devices','devices'],['screen','Screen','cast'],['apps','Apps','apps'],['photos','Photos','photo_library'],['more','More','menu']];
  return `<nav class="bnav">${it.map(([p, l, i]) => `<button class="${S.page === p || (p === 'more' && ['files','messages','tools','settings'].includes(S.page)) ? 'on' : ''}" data-a="go" data-p="${p}">${I(i, S.page === p)}${l}</button>`).join('')}</nav>`;
}
function headerActions() {
  const n = S.linked ? (S.data === 'lots' ? 128 : NOTIFS.length) : 0;
  return `<button class="ib" data-a="palette" aria-label="Search and commands (Ctrl K)" title="Search and commands (Ctrl K)">${I('search')}</button>
    <button class="ib${S.notif ? ' on' : ''}" data-a="notif" aria-label="Phone notifications" style="position:relative">${I('notifications')}${n ? `<span style="position:absolute;top:6px;right:5px;background:var(--err);color:#fff;font-size:10px;font-weight:700;border-radius:999px;padding:0 4px">${n > 99 ? '99+' : n}</span>` : ''}</button>
    <button class="btn p sm" data-a="link">${I('add')}Link</button>`;
}

function onboarding() {
  return `<div style="max-width:760px;margin:0 auto;display:grid;gap:16px;padding-top:6px">
    <div class="hero" style="grid-template-columns:minmax(0,1fr)"><div><h3>Your phone, on your computer</h3><p class="mut" style="margin:8px 0 14px">See and control its screen, open its apps in their own windows, grab photos and files, and answer texts, all without picking it up. Works with Android phones, tablets, Linux machines, TVs and other computers.</p>
    <div class="qa"><button class="btn p" data-a="link">${I('add_link')}Link a device</button><button class="btn" data-a="sample">${I('science')}Try the sample</button></div></div></div>
    <div class="fgrid">${[['wifi_find','Find nearby','Install FluidLink on the phone. It appears here by itself; both screens show the same 6-digit code.'],['qr_code_2','Scan a QR code','For a phone on another network, or a VPN like Tailscale.'],['keyboard','Type it in','Any address and port, a pairing code and an optional fingerprint.'],['lock','Private by design','No account and no cloud. Devices talk directly, end-to-end encrypted.']].map(([i, b, s]) => `<div class="feat">${I(i)}<b>${b}</b><span>${s}</span></div>`).join('')}</div>
    <p class="mut" style="text-align:center;margin:0">Step 1 of 3 · <button class="btn t sm" data-a="toast" data-m="Restore: pick a FluidLink settings backup">Restore from backup</button></p></div>`;
}

function homePage(w) {
  if (!S.linked) return onboarding();
  const d = cur(), devs = S.devs;
  const on = devs.filter(x => x.on).length, off = devs.length - on;
  const phoneLike = d.k === 'phone' || d.k === 'tablet';
  const mini = phoneLike ? `<div class="mini" data-a="go" data-p="screen" style="cursor:pointer;width:${344 * .34 + 8}px;height:${744 * .34 + 8}px">${scaledPhone(.34, 'h')}</div>` : `<div style="width:150px;height:110px;border-radius:14px;background:var(--s2);display:grid;place-items:center">${I(d.ic)}</div>`;
  const status = d.on ? `<span>${I('battery_5_bar', 1)}${d.bat != null ? d.bat + '%' + (d.chg ? ' charging' : '') : 'Plugged in'}</span><span>${I(d.id === 'ph' && S.usb ? 'usb' : d.conn === 'Wi-Fi' ? 'wifi' : d.conn === 'USB cable' ? 'usb' : 'vpn_lock', 1)}${d.id === 'ph' && S.usb ? 'USB cable · 3 ms' : d.conn + ' · ' + d.ms + ' ms'}</span>${d.free ? `<span>${I('storage', 1)}${d.free}</span>` : ''}` : `<span>${I('cloud_off')}Offline · last seen ${d.last || 'just now'}</span>`;
  const qa = d.on ? caps(d).filter(p => p !== 'home').slice(0, 5).map(p => { const n = NAV.find(x => x[0] === p); return `<button class="btn${p === 'screen' ? ' p' : ''} sm" data-a="go" data-p="${p}">${I(n[2])}${p === 'screen' ? 'Mirror screen' : n[1]}</button>`; }).join('') + (phoneLike ? `<button class="btn sm" data-a="ring">${I('ring_volume')}Ring</button>` : '')
    : `<button class="btn p sm" data-a="toast" data-m="Wake signal sent to ${esc(d.n)}">${I('power_settings_new')}Wake it</button><button class="btn sm" data-a="testconn">${I('network_check')}Test connection</button>`;
  // device list: summary first, problems first, preview then "show all"
  let list = devs;
  if (S.dfilter === 'on') list = devs.filter(x => x.on); if (S.dfilter === 'off') list = devs.filter(x => !x.on);
  if (S.dq) list = list.filter(x => (x.n + ' ' + x.os + ' ' + x.conn).toLowerCase().includes(S.dq.toLowerCase()));
  list = [...list].sort((a, b) => (a.id === S.dev ? -1 : b.id === S.dev ? 1 : 0) || (a.on - b.on) * (S.dfilter === 'all' ? -1 : 0) || 0);
  const big = devs.length > 6, cap = big && !S.devAll ? 6 : list.length;
  const cards = list.slice(0, cap).map(x => `<button class="dcard${x.id === S.dev ? ' on' : ''}" data-a="pickdev" data-id="${x.id}"><span class="top">${I(x.ic)}<span class="tx" style="display:grid;flex:1;line-height:1.25"><b>${esc(x.n)}</b><small class="mut">${esc(x.os)}</small></span><span class="dot${x.on ? '' : ' off'}"></span></span><span class="meta">${x.on ? `<span>${esc(x.conn)}</span>${x.bat != null ? `<span>${x.bat}%</span>` : ''}<span>${x.ms} ms</span>` : `<span>Offline · ${esc(x.last || '')}</span>`}</span></button>`).join('');
  const feats = phoneLike ? [['cast','Mirror and control','Click, type and scroll on the phone from here.','screen'],['open_in_new','Phone apps as windows','Open any app in its own window. Pin it to your ' + TB[S.os] + '.','apps'],['photo_library','Photos, instantly','New photos show up here seconds after you take them.','photos'],['edit','Edit in your editor','Open in ' + EDITORS[S.os][S.os === 'lin' ? 0 : 2][0] + ' or any app; saves go back to the phone.','photos'],['folder_open','Files like a drive','Browse, edit, drag and drop. Shows in ' + FM[S.os] + ' too.','files'],['chat','Texts and calls','Answer from here, or hand off to FluidMessages.','messages'],['content_paste','Shared clipboard','Copy on one, paste on the other.','tools'],['videocam','Phone as webcam','Use its camera in any video app.','tools']] : [];
  return `${S.offline && d.id === 'ph' ? `<div class="card" style="display:flex;gap:12px;align-items:center;margin-bottom:12px;background:color-mix(in srgb,var(--warn) 14%,var(--s1))">${I('wifi_off')}<span style="flex:1"><b>My phone is out of range</b><br><span class="mut">Reconnects by itself. 2 photos and 1 text are queued and send when it’s back.</span></span><button class="btn sm" data-a="back">Reconnect now</button></div>` : ''}
    <div class="hero">${mini}<div><h3>${esc(d.n)}</h3><div class="stats">${status}</div><div class="qa">${qa}</div></div></div>
    <div class="sec">Your devices <button class="btn t sm" data-a="link">${I('add')}Link a device</button></div>
    <div class="sumchips"><button class="chip${S.dfilter === 'all' ? ' on' : ''}" data-a="dfilter" data-v="all">${fmt(devs.length)} devices</button><button class="chip${S.dfilter === 'on' ? ' on' : ''}" data-a="dfilter" data-v="on"><span class="dot"></span>${fmt(on)} online</button><button class="chip${S.dfilter === 'off' ? ' on' : ''}" data-a="dfilter" data-v="off"><span class="dot off"></span>${fmt(off)} offline</button>${big ? `<label class="search" style="max-width:280px;min-height:36px">${I('search')}<input id="dq" data-in="dq" placeholder="Search devices" value="${esc(S.dq)}"></label>` : ''}</div>
    ${list.length ? `<div class="dgrid">${cards}</div>` : `<div class="empty">${I('search_off')}<h3>No devices match</h3><button class="btn" data-a="dclear">Clear filters</button></div>`}
    ${big ? `<p class="mut" style="margin:10px 4px">Showing ${fmt(Math.min(cap, list.length))} of ${fmt(list.length)} ${list.length > cap ? `· <button class="btn t sm" data-a="devall">Show all ${fmt(list.length)} →</button>` : ''}</p>` : ''}
    ${feats.length ? `<div class="sec">What you can do with ${esc(d.n)}</div><div class="fgrid">${feats.map(([i, b, s, p]) => `<button class="feat" data-a="go" data-p="${p}">${I(i)}<b>${b}</b><span>${s}</span></button>`).join('')}</div>` : ''}`;
}

function screenPage(w) {
  const d = cur();
  if (!d.on) return `<div class="empty">${I('cloud_off')}<h3>${esc(d.n)} is offline</h3><p>Last seen ${esc(d.last || 'a moment ago')}. Turn it on or bring it closer, and the screen shows up here.</p><button class="btn p" data-a="toast" data-m="Wake signal sent">Wake it</button></div>`;
  if (d.k === 'pc') return `<div class="mirror-wrap"><div class="pcscreen">
      <div class="pw" style="left:6%;top:8%;width:52%;height:58%"><div class="t">Terminal</div><div class="term">sam@workshop:~$ cargo build --release\n   Compiling fluidlink-core v0.1.0\n    Finished release in 41.2s\nsam@workshop:~$ ▌</div></div>
      <div class="pw" style="left:44%;top:30%;width:48%;height:52%"><div class="t">Files · Projects</div><div style="padding:8px;display:grid;gap:4px">${['FluidLink','FluidGallery','FluidMessages','notes.md'].map(f => `<div>${I(f.includes('.') ? 'description' : 'folder')} ${f}</div>`).join('')}</div></div>
      <div class="pbar">${PCAPPS.slice(0, 4).map(a => ico(a, 'xs')).join('')}<span style="margin-left:auto;color:#cfd3df">9:41</span></div></div>
    <div class="mtools"><div class="lat"><span><b>●</b> Live</span><span>${d.ms} ms</span><span>60 fps</span><span>${esc(d.conn)}</span></div>
      <div class="grid">${[['keyboard','Keyboard'],['mouse','Mouse'],['content_paste','Clipboard'],['screenshot_monitor','Screenshot'],['desktop_windows','Display 1'],['visibility','View only'],['lock','Lock'],['open_in_full','Full screen']].map(([i, l]) => `<button data-a="toast" data-m="${l}">${I(i)}${l}</button>`).join('')}</div>
      <p class="mut" style="margin:0">Control another computer like it’s in front of you. Works across Windows, macOS and Linux.</p></div></div>`;
  if (d.k === 'tv') return `<div class="empty">${I('tv')}<h3>Remote for ${esc(d.n)}</h3></div>`;
  if (S.permWait) return `<div class="empty">${I('phonelink_lock')}<h3>Check your phone</h3><p>Allow ${esc(pc())} to see and control the screen. Choose “Always allow” and you won’t be asked again.</p><button class="btn" data-a="permok" data-v="once">Simulate: allowed</button></div>`;
  if (!S.mirroring) return `<div class="empty">${I('cast')}<h3>Screen sharing is off</h3><p>Start it to see and control ${esc(d.n)} here. The phone shows a notification while it’s shared.</p><button class="btn p" data-a="startmirror">${I('cast')}Start mirroring</button></div>`;
  const sc = Math.max(.5, Math.min(w === 's' ? .78 : 1, ((S.mainH || 700) - 120) / (S.land ? 344 : 744)));
  return `<div class="mirror-wrap"><div class="mirror${S.land ? ' land' : ''}" style="width:auto;height:auto;padding:6px">${scaledPhone(sc, 'm', S.land)}</div>
    <div class="mtools">
      <div class="lat"><span><b>●</b> Live</span><span>${S.usb ? '3' : '12'} ms</span><span>60 fps</span><span>${S.usb ? 'USB cable' : 'Wi-Fi'}</span><span>${S.quality}</span></div>
      <div class="grid">${[['arrow_back','Back','pback'],['circle','Home','phome'],['crop_square','Recents','toast'],['screen_rotation','Rotate','rotate'],['screenshot','Screenshot','shot'],['radio_button_checked','Record','toast'],['volume_down','Vol −','toast'],['volume_up','Vol +','toast'],['keyboard','Keyboard','toast'],['mobile_off','Screen off','screenoff'],['open_in_full','Full screen','fson'],['open_in_new','As a window','screenapp'],['push_pin','Pin to ' + TB[S.os],'screenpin'],['content_paste','Paste','toast']].map(([i, l, a]) => `<button data-a="${a}" data-m="${l}"${a === 'screenoff' && S.screenOff ? ' class="on"' : ''}>${I(i)}${l}</button>`).join('')}</div>
      <div class="srow" style="background:var(--s1)"><span class="tx"><b>Quality</b><small>Auto adjusts to your connection</small></span><select data-in="quality" id="quality">${['Auto','Sharpest','Smoothest','Data saver'].map(q => `<option${q === S.quality ? ' selected' : ''}>${q}</option>`).join('')}</select></div>
      <p class="mut" style="margin:0;font-size:13px">Click and scroll on the phone to control it. Your keyboard types on the phone, and drag files onto it to send them. <button class="btn t sm" data-a="stopmirror">Stop sharing</button></p>
    </div></div>`;
}

function appsPage(w) {
  const d = cur();
  if (!d.on) return `<div class="empty">${I('cloud_off')}<h3>${esc(d.n)} is offline</h3><p>Its apps show up here when it’s back.</p></div>`;
  let list = d.k === 'pc' ? PCAPPS : d.k === 'tv' ? TVAPPS : S.data === 'lots' ? [...APPS, ...MORE_APPS] : APPS;
  const total = list.length;
  if (S.afilter === 'Pinned') list = list.filter(a => S.pinned.includes(a.id));
  if (S.afilter === 'Recent') list = S.recent.map(app).filter(a => list.includes(a));
  if (S.aq) list = list.filter(a => a.n.toLowerCase().includes(S.aq.toLowerCase()));
  const tile = a => `<button class="atile" data-a="openapp" data-id="${a.id}" data-ctx="appmenu" title="${esc(a.n)}">${ico(a, 'lg')}<span class="nm">${esc(a.n)}</span>${S.pinned.includes(a.id) ? `<span class="i f pin">keep</span>` : ''}</button>`;
  let grid;
  if (!list.length) grid = `<div class="empty">${I('search_off')}<h3>No apps match “${esc(S.aq)}”</h3><button class="btn" data-a="aclear">Clear search</button></div>`;
  else if (S.data === 'lots' && !S.aq && S.afilter === 'All') {
    const groups = {}; [...list].sort((a, b) => a.n.localeCompare(b.n)).forEach(a => (groups[a.n[0]] ||= []).push(a));
    grid = Object.entries(groups).map(([l, as]) => `<div class="letter">${l} · ${as.length}</div><div class="agrid">${as.map(tile).join('')}</div>`).join('');
  } else grid = `<div class="agrid">${list.map(tile).join('')}</div>`;
  return `<div class="card" style="display:flex;gap:12px;align-items:center;margin-bottom:12px;flex-wrap:wrap">${I('open_in_new')}<span style="flex:1;min-width:200px">Apps open in their own windows, next to your other apps. ${d.k === 'phone' ? 'Each runs on its own virtual screen, so you can keep using the phone.' : ''} Right-click to pin one to your ${TB[S.os]} or ${MENU[S.os]}.</span></div>
    <div class="pbar2"><label class="search" style="max-width:320px">${I('search')}<input id="aq" data-in="aq" placeholder="Search ${fmt(total)} apps" value="${esc(S.aq)}"></label>${['All','Pinned','Recent'].map(f => `<button class="chip${S.afilter === f ? ' on' : ''}" data-a="afilter" data-v="${f}">${f}</button>`).join('')}<span class="mut" style="margin-left:auto">${list.length === total ? fmt(total) + ' apps' : `Showing ${fmt(list.length)} of ${fmt(total)}`}</span></div>
    ${S.afilter === 'All' && !S.aq && d.k !== 'pc' ? `<div class="card" style="display:flex;gap:12px;align-items:center;margin-bottom:6px;flex-wrap:wrap"><span class="ico sm" style="--c:${SCREEN_APP.c}">${I('smartphone', 1)}</span><span style="flex:1;min-width:180px"><b>The whole screen, as an app</b><br><span class="mut">${esc(d.n)}’s full screen in its own window, pinned to your ${TB[S.os]} like any other app.</span></span><button class="btn sm p" data-a="screenapp">Open</button><button class="btn sm" data-a="screenpin">${S.pinned.includes('screen') ? 'Unpin' : 'Pin'}</button></div>` : ''}
    ${S.afilter === 'All' && !S.aq && d.k === 'phone' ? `<div class="sec" style="margin-top:4px">Recent</div><div class="agrid">${S.recent.map(app).map(tile).join('')}</div><div class="sec">All apps</div>` : ''}${grid}`;
}

function photoList() {
  const n = PCOUNT[S.data] + S.newPhoto, out = [];
  if (!S.linked) return out;
  for (let k = 0; k < n; k++) {
    const i = k - S.newPhoto; // new photos get negative indices (taken just now)
    if (S.deleted.has(i)) continue;
    if (S.pfilter === 'Camera' && (isShot(i) || isVid(i))) continue;
    if (S.pfilter === 'Screenshots' && !isShot(i)) continue;
    if (S.pfilter === 'Videos' && !isVid(i)) continue;
    if (S.pfilter === 'Favorites' && !isFav(i)) continue;
    out.push(i);
  }
  return out;
}
function photosPage(w) {
  if (!cur().on) return `<div class="empty">${I('cloud_off')}<h3>${esc(cur().n)} is offline</h3><p>Photos you already opened are still here. New ones arrive when it’s back.</p></div>`;
  const list = photoList(), all = PCOUNT[S.data] + S.newPhoto;
  if (!all) return `<div class="empty">${I('photo_camera')}<h3>No photos yet</h3><p>Take one on ${esc(cur().n)} and it shows up here in a few seconds.</p><button class="btn" data-a="sim" data-v="photo">Simulate a new photo</button></div>`;
  const shown = list.slice(0, S.shown);
  let html = '', lastDay = null;
  shown.forEach(i => {
    const d = i < 0 ? 0 : pdate(i);
    if (d !== lastDay) { if (lastDay !== null) html += '</div>'; html += `<div class="dateh">${dayLabel(d)}</div><div class="pg${S.sel.size ? ' sel' : ''}" style="--tile:${S.tile}px">`; lastDay = d; }
    html += `<button class="ptile${S.sel.has(i) ? ' on' : ''}" style="background:${thumb(i)}" data-a="photo" data-i="${i}" draggable="true" data-drag="${i}" aria-label="${esc(pname(i))}"><span class="ck" data-a="psel" data-i="${i}">${I('check')}</span>${isVid(i) ? `<span class="vd">${I('play_arrow', 1)}0:${String(10 + (i * 7) % 49).padStart(2, '0')}</span>` : ''}${i < 0 ? '<span class="new">New</span>' : ''}</button>`;
  });
  if (shown.length) html += '</div>';
  const vids = Math.floor(PCOUNT[S.data] / 11);
  const bulk = S.sel.size ? `<div class="bulk"><button class="ib" data-a="pclear" aria-label="Clear selection">${I('close')}</button><b>${fmt(S.sel.size)} selected</b>${S.sel.size < list.length ? `<button class="btn sm t" data-a="pall">Select all ${fmt(list.length)}</button>` : ''}<span style="flex:1"></span><button class="btn sm p" data-a="editor">${I('edit')}Open in…</button><button class="btn sm" data-a="savepc">${I('download')}Save to ${S.os === 'mac' ? 'Mac' : 'PC'}</button><button class="btn sm" data-a="move">${I('drive_file_move')}Move</button><button class="btn sm err" data-a="pdel">${I('delete')}Delete</button></div>` : '';
  return `<div class="pbar2"><span class="mut" style="flex-basis:100%">${fmt(all)} photos and videos · ${fmt(vids)} videos · ${S.data === 'lots' ? '38.6 GB' : '412 MB'} on ${esc(cur().n)}</span>
    ${['All','Camera','Screenshots','Videos','Favorites'].map(f => `<button class="chip${S.pfilter === f ? ' on' : ''}" data-a="pfilter" data-v="${f}">${f}</button>`).join('')}
    <span style="flex:1"></span><label class="ctl" style="color:var(--mut)">${I('photo_size_select_large')}<input type="range" id="tile" data-in="tile" min="72" max="220" value="${S.tile}" aria-label="Tile size" style="width:90px"></label>
    <button class="btn sm" data-a="toast" data-m="Opens ${esc(cur().n)}’s albums: Camera, Screenshots, Trips, Receipts…">${I('photo_album')}Albums</button></div>
    ${list.length ? html : `<div class="empty">${I('search_off')}<h3>No ${S.pfilter.toLowerCase()} here</h3><button class="btn" data-a="pfilter" data-v="All">Show all photos</button></div>`}
    ${list.length > S.shown ? `<p class="mut" style="text-align:center">Showing ${fmt(S.shown)} of ${fmt(list.length)} · more load as you scroll <button class="btn sm" data-a="pmore">Load more</button></p>` : ''}
    ${bulk}`;
}
function viewerHTML() {
  if (S.viewer === null) return '';
  const i = S.viewer, ed = S.editor === 'ask' ? null : S.editor;
  return `<div class="viewer"><div class="vt"><button class="ib" data-a="vclose" aria-label="Close">${I('arrow_back')}</button><span class="tx"><b>${esc(pname(i))}</b><small>${dayLabel(i < 0 ? 0 : pdate(i))} · ${isShot(i) ? '1080 × 2400' : '4080 × 3072'} · ${isVid(i) ? '24 MB' : (2 + (Math.abs(i) * 7) % 5) + '.' + Math.abs(i) % 10 + ' MB'}</small></span>
    <span class="split"><button class="btn p sm" data-a="${ed ? 'openin' : 'editor'}" data-v="${esc(ed || '')}">${I('edit')}${ed ? 'Edit in ' + esc(ed) : 'Open in…'}</button><button class="btn p sm" data-a="editor" aria-label="Choose editor">${I('expand_more')}</button></span>
    <button class="btn sm" data-a="savepc">${I('download')}Save</button><button class="btn sm" data-a="move">${I('drive_file_move')}Move</button><button class="ib" data-a="toast" data-m="Copied the photo. Paste it anywhere." aria-label="Copy">${I('content_copy')}</button><button class="ib" data-a="toast" data-m="${isFav(i) ? 'Removed from' : 'Added to'} Favorites on the phone" aria-label="Favorite">${I('favorite', isFav(i))}</button><button class="ib" data-a="pdel" aria-label="Delete">${I('delete')}</button></div>
    <div class="img" style="background:${thumb(i)};background-size:cover" draggable="true" data-drag="${i}"><button class="nav2" style="left:10px" data-a="vstep" data-v="-1" aria-label="Previous">${I('chevron_left')}</button><button class="nav2" style="right:10px" data-a="vstep" data-v="1" aria-label="Next">${I('chevron_right')}</button>${isVid(i) ? `<span style="position:absolute;inset:0;display:grid;place-items:center">${I('play_circle', 1)}</span>` : ''}</div>
    <div class="info"><span>${I('photo_camera')} Back camera · f/1.7 · 1/120 s</span><span>${I('location_on')} Harbor Park</span><span>${I('smartphone')} ${esc(cur().n)} › DCIM › Camera</span><span>Drag it straight into any app</span></div></div>`;
}

function filesPage(w) {
  const d = cur();
  if (!d.on) return `<div class="empty">${I('cloud_off')}<h3>${esc(d.n)} is offline</h3><p>Files show up again when it’s back.</p></div>`;
  const here = S.path[S.path.length - 1];
  let items = (FS[here] || []).map(x => [...x]);
  if (S.data === 'none') items = here === 'Internal storage' ? FS[here].map(x => [x[0], x[1], 0]) : [];
  if (S.data === 'lots' && here === 'Download') { for (let k = 0; k < 1234; k++) items.push([`file-${String(k + 1).padStart(4, '0')}.${['pdf','jpg','zip','mp3'][k % 4]}`, ['pdf','img','zip','audio'][k % 4], `${(k * 37) % 900 + 12} KB`, `Nov ${1 + k % 28}`]); }
  if (!FS[here] && S.data !== 'none') items = Array.from({length: S.data === 'lots' ? 60 : 8}, (_, k) => [here === 'DCIM' ? pname(k) : `${here.slice(0, -1) || here} item ${k + 1}`, here === 'DCIM' || here === 'Pictures' ? 'img' : 'doc', `${1 + k % 9} MB`, `Dec ${20 - k % 19}`]);
  const total = items.length, shown = items.slice(0, 100);
  const row = ([n, t, sz, dt]) => { const [ic, c] = FICON[t] || FICON.doc; return `<tr class="${S.fsel === n ? 'on' : ''}" data-a="fsel" data-n="${esc(n)}" data-t="${t}" draggable="true" data-dragf="${esc(n)}"><td><span class="fn" style="--fc:${c}">${I(ic, 1)}${esc(n)}</span></td><td class="hide-s">${t === 'd' ? (sz ? fmt(sz) + ' items' : 'Empty') : esc(sz)}</td><td class="hide-s">${esc(dt || '')}</td></tr>`; };
  const sel = S.fsel && items.find(x => x[0] === S.fsel);
  const acts = sel ? `<div class="bulk" style="position:static;margin:0 0 10px"><b>${esc(sel[0])}</b><span style="flex:1"></span>${sel[1] === 'd' ? `<button class="btn sm p" data-a="fopen" data-n="${esc(sel[0])}">Open</button>` : `<button class="btn sm p" data-a="fopen" data-n="${esc(sel[0])}">${I('open_in_new')}Open</button><button class="btn sm" data-a="toast" data-m="Choose an app to open ${esc(sel[0])}">Open with…</button>`}<button class="btn sm" data-a="savepc">${I('download')}Save to ${S.os === 'mac' ? 'Mac' : 'PC'}</button><button class="btn sm" data-a="move">${I('drive_file_move')}Move</button><button class="btn sm" data-a="toast" data-m="Rename ${esc(sel[0])}">Rename</button><button class="btn sm err" data-a="fdel" data-n="${esc(sel[0])}">${I('delete')}</button></div>` : '';
  const phonePane = `<div class="pane"><h4>${I('smartphone')}${esc(d.n)}</h4>
    <div class="crumbs">${S.path.map((p, k) => `<button data-a="crumb" data-k="${k}">${esc(p)}</button>${k < S.path.length - 1 ? I('chevron_right') : ''}`).join('')}</div>${acts}
    ${total ? `<table class="ftab"><thead><tr><th>Name</th><th class="hide-s">Size</th><th class="hide-s">Modified</th></tr></thead><tbody>${shown.map(row).join('')}</tbody></table>${total > 100 ? `<p class="mut">Showing 100 of ${fmt(total)} · type to search all of them</p>` : ''}` : `<div class="empty">${I('folder_off')}<h3>This folder is empty</h3><p>Drag files here to send them to ${esc(d.n)}.</p></div>`}
    <div class="drop${S.dragOver ? ' over' : ''}" data-drop="phone">${I('upload')} Drop files here to send them to ${esc(d.n)} › ${esc(here)}</div></div>`;
  const pcPane = `<div class="pane"><h4>${I('computer')}${esc(pc())}</h4>${[['Desktop','desktop_windows'],['Documents','description'],['Downloads','download'],['Pictures','image'],['Pictures › FluidLink','photo_library']].map(([n, i]) => `<div class="row hov">${I(i)}<span class="tx"><b>${n}</b></span></div>`).join('')}<div class="drop">${I('download')} Drop phone files here to copy them</div></div>`;
  return `${S.set.fmShow ? `<div class="card" style="display:flex;gap:12px;align-items:center;margin-bottom:12px;flex-wrap:wrap">${I('folder_special')}<span style="flex:1;min-width:200px">${esc(d.n)} also shows up in ${FM[S.os]}, like a drive. Edit a file there and it saves back to the phone.</span><button class="btn sm" data-a="toast" data-m="Opening ${esc(d.n)} in ${FM[S.os]}">Open in ${FM[S.os]}</button></div>` : ''}
    <div class="panes">${phonePane}${w === 's' || w === 'm' ? '' : pcPane}</div>`;
}

function messagesPage(w) {
  const d = cur();
  const reco = S.fm ? `<div class="reco">${ico(app('fmsg'))}<div class="tx"><b>Texts open in FluidMessages</b><span class="mut">It’s installed on both devices, so your texts, Matrix, XMPP, email and IRC chats live there, with locked chats, replies and reactions.</span></div><button class="btn p" data-a="toast" data-m="Opening FluidMessages…">Open FluidMessages</button><button class="btn t" data-a="fmoff">Use basic texts here</button></div>`
    : S.fmHide ? '' : `<div class="reco">${ico(app('fmsg'))}<div class="tx"><b>Want more than texts?</b><span class="mut">FluidMessages adds Matrix, XMPP, email and IRC in the same inbox, plus replies, reactions and locked chats. FluidLink hands off to it when it’s installed.</span></div><button class="btn p" data-a="fmget">Get FluidMessages</button><button class="btn t" data-a="fmhide">Not now</button></div>`;
  if (S.fm) return reco + `<div class="empty">${I('forum')}<h3>Your texts are in FluidMessages</h3><p>Notifications still show here, and you can reply to them from the bell.</p></div>`;
  const convs = S.data === 'lots' ? [...CONVS, ...Array.from({length: 2334}, (_, k) => ({n: `${FIRST[k % 16]} ${LAST[(k * 5) % 12]}`, m:[['t', ['See you soon','Thanks!','Call me later?','On my way','Got it'][k % 5], `Dec ${(k % 15) + 1}`]]}))] : S.data === 'none' ? [] : CONVS;
  if (!convs.length) return reco + `<div class="empty">${I('chat')}<h3>No texts yet</h3><p>Texts sent to ${esc(d.n)} show up here, and you can reply from your keyboard.</p></div>`;
  const c = convs[S.conv] || convs[0];
  const msgs = [...c.m, ...(S.sent[S.conv] || [])];
  return reco + `<div class="pbar2"><div class="seg">${['Messages','Calls'].map(t => `<button data-a="mtab" data-v="${t}" aria-pressed="${S.mtab === t}">${t}</button>`).join('')}</div>${convs.length > 20 ? `<span class="mut">${fmt(convs.length)} conversations · showing the 50 most recent</span>` : ''}</div>` +
    (S.mtab === 'Calls' ? `<div class="card" style="padding:6px">${[['Maya Ortiz','Missed · 8:02','call_missed','var(--err)'],['Sam Lee','Outgoing · 4 min · Yesterday','call_made','var(--ok)'],['Mum','Incoming · 22 min · Sun','call_received','var(--p2)']].map(([n, s, i, col]) => `<div class="row hov"><span class="av" style="background:hsl(${hue(n)} 50% 42%)">${n[0]}</span><span class="tx"><b>${n}</b><small><span class="i" style="font-size:15px;color:${col}">${i}</span> ${s}</small></span><button class="btn sm" data-a="sim" data-v="call">${I('call')}Call</button></div>`).join('')}<p class="mut" style="margin:8px 12px">Calls use this computer’s speakers and mic over Bluetooth.</p></div>` :
    `<div class="msgs"><div class="clist">${convs.slice(0, 50).map((x, k) => `<button class="row" data-a="conv" data-k="${k}" style="${k === S.conv ? 'background:var(--s2)' : ''}"><span class="av" style="background:hsl(${hue(x.n)} 50% 42%)">${x.g ? I('group', 1) : esc(x.n[0])}</span><span class="tx"><b>${esc(x.n)}</b><small>${esc(x.m[x.m.length - 1][1])}</small></span></button>`).join('')}</div>
    <div class="thread"><div class="ph" style="border-bottom:1px solid var(--line)"><span class="av" style="background:hsl(${hue(c.n)} 50% 42%);margin-left:8px">${esc(c.n[0])}</span><h2 style="font-size:17px">${esc(c.n)}</h2><button class="ib" data-a="sim" data-v="call" aria-label="Call">${I('call')}</button></div>
      <div class="tb" data-k="tb">${msgs.map(([who, t, tm]) => `<div class="bub${who === 'me' ? ' me' : ''}">${esc(t)}<small>${esc(tm)}</small></div>`).join('')}</div>
      <form class="compose" data-form="send"><input id="msgin" placeholder="Text message" aria-label="Message" autocomplete="off"><button class="ib on" aria-label="Send">${I('send', 1)}</button></form></div></div>`);
}

function toolsPage(w) {
  const d = cur();
  if (d.k === 'tv') return `<div class="card" style="display:grid;justify-items:center;gap:14px;max-width:360px;margin:0 auto">${I('settings_remote')}<b>Remote for ${esc(d.n)}</b><div style="display:grid;grid-template-columns:repeat(3,60px);gap:8px">${['','keyboard_arrow_up','','keyboard_arrow_left','radio_button_checked','keyboard_arrow_right','','keyboard_arrow_down',''].map(i => i ? `<button class="btn" style="padding:0" data-a="toast" data-m="Sent to ${esc(d.n)}">${I(i)}</button>` : '<span></span>').join('')}</div><div class="qa"><button class="btn sm">${I('arrow_back')}Back</button><button class="btn sm">${I('home')}Home</button><button class="btn sm">${I('volume_up')}</button></div></div>`;
  const t = (i, b, s, ctl) => `<div class="feat" style="align-content:start">${I(i)}<b>${b}</b><span>${s}</span><div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;align-items:center">${ctl}</div></div>`;
  return `<div class="fgrid" style="grid-template-columns:repeat(auto-fill,minmax(240px,1fr))">
    ${t('ring_volume', 'Find my ' + (d.k === 'pc' ? 'laptop' : 'phone'), 'Rings at full volume, even on silent.', `<button class="btn sm p" data-a="ring">Ring it</button>`)}
    ${t('content_paste', 'Shared clipboard', 'Last from ' + esc(d.n) + ': “Gate code 4821” · 2 min ago', `${sw(S.set.clip, 'set', 'data-k="clip"')}<button class="btn sm" data-a="toast" data-m="Pasted “Gate code 4821”">Paste</button><button class="btn sm t" data-a="toast" data-m="Clipboard history: 25 items, kept on this computer only">History</button>`)}
    ${d.k !== 'pc' ? t('videocam', 'Use as a webcam', 'Its camera shows up as “FluidLink camera” in any video app.', `<button class="btn sm${S.webcam ? ' err' : ''}" data-a="${S.webcam ? 'webcamoff' : 'webcam'}">${S.webcam ? 'Stop' : 'Start'}</button>`) : ''}
    ${d.k === 'phone' ? t('wifi_tethering', 'Instant hotspot', 'Get online through the phone’s data, with one click.', `<button class="btn sm" data-a="toast" data-m="Connected to My phone’s hotspot">Connect</button>`) : ''}
    ${t('touch_app', 'Phone as touchpad and keyboard', 'Control this computer from the couch.', `<button class="btn sm" data-a="touchpad">Open on phone</button>`)}
    ${t('slideshow', 'Presenter remote', 'Next slide, previous slide, laser pointer.', `<button class="btn sm" data-a="remote">Open on phone</button>`)}
    ${t('music_note', 'Now playing on ' + esc(d.n), 'Low Tide · The Wavelengths (FluidMusic)', `<button class="ib" aria-label="Previous">${I('skip_previous')}</button><button class="ib on" data-a="play" aria-label="Play or pause">${I(S.playing ? 'pause' : 'play_arrow', 1)}</button><button class="ib" aria-label="Next">${I('skip_next')}</button>`)}
    ${t('terminal', 'Commands', 'Buttons on the phone that run things here: Lock screen, Sleep, Mute, Open project.', `<button class="btn sm" data-a="toast" data-m="Add a command: name it and type what it runs">Add command</button>`)}
    ${t('link', 'Send a link or text', 'Opens on ' + esc(d.n) + ' right away.', `<button class="btn sm" data-a="sendlink">Send…</button>`)}
    ${t('battery_5_bar', 'Battery and storage', `${d.bat ?? '—'}% · ${esc(d.free || '')} · alerts at 15%`, `<button class="btn sm t" data-a="go" data-p="settings">Alerts</button>`)}
    ${t('do_not_disturb_on', 'Do not disturb, together', 'Quiet on one means quiet on both.', sw(S.set.dnd, 'set', 'data-k="dnd"'))}
  </div>`;
}

const SET = [
  {id:'link', n:'Linked devices', i:'devices', sum:() => `${fmt(S.devs.length)} devices · ${fmt(S.devs.filter(d => d.on).length)} online`},
  {id:'screen', n:'Screen and apps', i:'cast', sum:() => `${S.quality} quality · apps in windows`, rows:[['Mirroring quality','Auto picks the best for your connection',['sel','quality',['Auto','Sharpest','Smoothest','Data saver']]],['Turn the phone screen off while mirroring','Saves battery. The phone wakes when you pick it up.',['sw','off']],['Open phone apps in their own windows','Each app runs on its own virtual screen, so the phone stays free',['sw','winApps']],['Sound plays on','',['sel','snd',['This computer','The phone']]],['Before control starts','Asks on the phone, or always allows this computer',['sel','ask',['Ask each time','Always allow']]]]},
  {id:'photos', n:'Photos', i:'photo_library', sum:() => `Open in: ${S.editor === 'ask' ? 'ask each time' : S.editor}`, rows:[['Open photos in','Your editor of choice, or ask each time',['sel','editor',null]],['Edits save back to the phone','As a new version. The original is kept.',['sw','edits']],['Save photos to','Pictures › FluidLink',['btn','Change']],['Remove location when saving','',['sw','loc']],['Convert HEIC to JPEG','For apps that can’t open HEIC',['sw','heic']]]},
  {id:'files', n:'Files', i:'folder', sum:() => S.set.fmShow ? 'Shown in ' + FM[S.os] : 'Hidden in ' + FM[S.os], rows:[[`Show the phone in ${FM[S.os]}`,'Browse it like a drive. Edits save back to the phone.',['sw','fmShow']],['Dragging onto the phone','',['sel','drag',['Copies','Moves']]],['When a file already exists','',['sel','dup',['Ask','Keep both','Replace','Skip']]],['Received files go to','Downloads › FluidLink',['btn','Change']]]},
  {id:'msg', n:'Messages and calls', i:'chat', sum:() => S.set.fmUse ? 'FluidMessages when installed' : 'Basic texts here', rows:[['Use FluidMessages when it’s installed','For Matrix, XMPP, email, IRC and locked chats',['sw','fmUse']],['Calls through this computer','Uses Bluetooth for call audio',['sw','calls']],['Show message text in notifications','',['sw','ntext']]]},
  {id:'notif', n:'Notifications', i:'notifications', sum:() => '23 apps on · 4 off', rows:[['Show phone notifications here','',['sw','notif']],['Which apps','23 apps on · 4 off',['btn','Choose']],['Combine them','“5 new messages”, not five banners',['sw','combine']],['Do not disturb follows this computer','',['sw','dnd']]]},
  {id:'clip', n:'Clipboard', i:'content_paste', sum:() => S.set.clip ? 'Shared automatically' : 'Off', rows:[['Share the clipboard','Copy on one device, paste on another',['sw','clip']],['Keep history','On this computer only',['sel','hist',['Off','Last 25','Last 100']]]]},
  {id:'conn', n:'Connection', i:'wifi', sum:() => S.usb ? 'USB cable' : 'Wi-Fi · find nearby on', rows:[['Find devices nearby','Uses UDP 5353 and port 47823',['sw','near']],['Prefer USB when plugged in','Faster and steadier',['sw','usbPref']],['Connect from anywhere','Through your own VPN (Tailscale, WireGuard, ZeroTier) or domain. No relay server.',['sw','inet']],['Port','47823',['btn','Change']]]},
  {id:'look', n:'Appearance', i:'palette', sum:() => ({black:'Black', dark:'Dark', light:'Light'})[S.theme] + ' · ' + S.density, rows:[['Theme','',['theme']],['Accent colour','',['accent']],['Density','',['sel','density',['Compact','Comfortable','Large']]]]},
  {id:'a11y', n:'Accessibility', i:'accessibility_new', sum:() => `Text ${S.text}%`, rows:[['Text size','85% to 200%',['sel','text',['85%','100%','125%','150%','200%']]],['Motion','Follows the system',['sel','motion',['Standard','Quick','Off']]],['High contrast','',['sw','hc']]]},
  {id:'priv', n:'Privacy and security', i:'shield', sum:() => 'Telemetry: none', rows:[['Telemetry','None. FluidLink sends nothing about you.',null],['Encryption','TLS 1.3 with each device’s own pinned key, plus a post-quantum key exchange',null],['Lock FluidLink','Ask for your PIN or system login when it opens',['sw','lock']],['FluidLink’s own connections','Only your linked devices and the daily update check',['btn','Show']],['Running now','Screen mirroring · ' + S.wins.length + ' app windows',['btn','Show']]]},
  {id:'about', n:'About and updates', i:'info', sum:() => 'Version 0.1.0 · up to date', rows:[['Version','0.1.0 (mockup)',null],['Updates','Checks daily and tells you. Stable channel.',['btn','Check now']],['Genuine copy','Signed with FluidLink’s release key',['btn','Verify']],['Report a problem','Opens a prefilled GitHub issue and copies diagnostics',['btn','Report']],['Watch the intro again','',['btn','Play']]]},
];
const SYN = {wipe:'reset', colour:'appearance', color:'appearance', theme:'appearance', dark:'appearance', pair:'linked', phone:'linked', editor:'photos', gimp:'photos', photoshop:'photos', sms:'messages', text:'messages', usb:'connection', vpn:'connection', tailscale:'connection', copy:'clipboard', paste:'clipboard', explorer:'files', finder:'files'};
function setRow([l, s, c]) {
  let ctl = '';
  if (c && c[0] === 'sw') ctl = sw(S.set[c[1]], 'set', `data-k="${c[1]}"`);
  else if (c && c[0] === 'sel') { const opts = c[2] || ['Ask each time', ...EDITORS[S.os].map(e => e[0])]; const v = c[1] === 'editor' ? (S.editor === 'ask' ? 'Ask each time' : S.editor) : c[1] === 'quality' ? S.quality : c[1] === 'density' ? S.density : c[1] === 'text' ? S.text + '%' : S.set[c[1]]; ctl = `<select data-in="setsel" data-k="${c[1]}" id="set-${c[1]}">${opts.map(o => `<option${o === v ? ' selected' : ''}>${esc(o)}</option>`).join('')}</select>`; }
  else if (c && c[0] === 'btn') ctl = `<button class="btn sm" data-a="toast" data-m="${esc(l)}: ${esc(c[1])}">${esc(c[1])}</button>`;
  else if (c && c[0] === 'theme') ctl = `<div class="seg">${[['black','Black'],['dark','Dark'],['light','Light']].map(([v, n]) => `<button data-a="theme" data-v="${v}" aria-pressed="${S.theme === v}">${n}</button>`).join('')}</div>`;
  else if (c && c[0] === 'accent') ctl = `<div class="swatches">${['#0a84ff','#30d158','#ff9f0a','#ff375f','#bf5af2','#64d2ff'].map(x => `<button style="--c:${x}" class="${S.accent === x ? 'on' : ''}" data-a="accent" data-v="${x}" aria-label="Accent ${x}"></button>`).join('')}</div>`;
  return `<div class="srow"><span class="tx"><b>${esc(l)}</b>${s ? `<small>${esc(s)}</small>` : ''}</span>${ctl}</div>`;
}
function settingsPage(w) {
  const q = S.sq.trim().toLowerCase(), qq = SYN[q] || q;
  let det;
  if (q) {
    const hits = [];
    SET.forEach(g => (g.rows || []).forEach(r => { if ((g.n + ' ' + r[0] + ' ' + r[1]).toLowerCase().includes(q) || g.n.toLowerCase().includes(qq)) hits.push(setRow(r)); }));
    det = hits.length ? `<div class="sec" style="margin-top:0">${hits.length} settings match “${esc(S.sq)}”</div>${hits.join('')}` : `<div class="empty">${I('search_off')}<h3>No setting matches “${esc(S.sq)}”</h3><button class="btn" data-a="sclear">Clear search</button></div>`;
  } else {
    const g = SET.find(x => x.id === S.sgroup);
    if (g.id === 'link') {
      const devs = S.devs;
      det = `<div class="sec" style="margin-top:0">${fmt(devs.length)} devices · ${fmt(devs.filter(d => d.on).length)} online · ${fmt(devs.filter(d => !d.on).length)} offline</div>
        <div class="srow"><span class="tx"><b>Link a device</b><small>Find nearby, scan a QR code, or type an address</small></span><button class="btn sm p" data-a="link">Link</button></div>
        <div class="srow"><span class="tx"><b>Test all connections</b><small>${devs.length ? 'Last test: all reachable except offline devices' : 'Nothing linked yet'}</small></span><button class="btn sm" data-a="testconn">Test all</button></div>
        ${devs.slice(0, 6).map(d => `<div class="srow">${I(d.ic)}<span class="tx"><b>${esc(d.n)}</b><small>${esc(d.os)} · ${d.on ? esc(d.conn) + ' · ' + d.ms + ' ms' : 'Offline · ' + esc(d.last || '')}</small></span><button class="btn sm t" data-a="toast" data-m="Rename ${esc(d.n)}">Rename</button><button class="btn sm err" data-a="unlink" data-id="${d.id}">Unlink</button></div>`).join('')}
        ${devs.length > 6 ? `<button class="btn t" data-a="go" data-p="home">Show all ${fmt(devs.length)} →</button>` : ''}`;
    } else det = (g.rows || []).map(setRow).join('');
    det = (w === 's' || w === 'm' ? `<button class="btn t sm" data-a="sgroup" data-v="" style="justify-self:start">${I('arrow_back')}All settings</button>` : '') + `<h3 style="margin:0 0 8px;font-size:20px">${g.n}</h3>` + det + `<button class="btn t sm" style="justify-self:start" data-a="toast" data-m="${g.n} reset to defaults · Undo">Reset ${g.n.toLowerCase()} to defaults</button>`;
  }
  const narrow = w === 's' || w === 'm';
  const groups = `<div class="sgroups">${SET.map(g => `<button class="row" data-a="sgroup" data-v="${g.id}" style="${!q && S.sgroup === g.id && !narrow ? 'background:var(--pc)' : ''}">${I(g.i)}<span class="tx"><b>${g.n}</b><small>${esc(g.sum())}</small></span></button>`).join('')}</div>`;
  return `<label class="search" style="max-width:520px;margin-bottom:14px">${I('search')}<input id="sq" data-in="sq" placeholder="Search settings" value="${esc(S.sq)}"></label>
    <div class="set">${narrow ? (q || S.sgroup ? '' : groups) : groups}<div class="sdet">${narrow && !q && !S.sgroup ? '' : det}</div></div>`;
}
function morePage() {
  return `<div class="card" style="padding:6px">${[['files','Files','folder'],['messages','Messages','chat'],['tools','Tools','widgets'],['settings','Settings','settings']].map(([p, l, i]) => `<button class="row" data-a="go" data-p="${p}">${I(i)}<span class="tx"><b>${l}</b></span>${I('chevron_right')}</button>`).join('')}</div>`;
}

/* overlays inside the FluidLink window */
function modalHTML() {
  const m = S.modal; if (!m) return '';
  const dlg = (h, body, acts) => `<div class="scrim" data-a="mclose"><div class="dlg" data-a="noop" role="dialog" aria-label="${esc(h)}"><h3>${h}</h3>${body}<div class="acts">${acts}</div></div></div>`;
  const n = S.viewer !== null ? 1 : S.sel.size || 1, what = S.viewer !== null ? esc(pname(S.viewer)) : S.fsel && S.page === 'files' ? esc(S.fsel) : `${fmt(n)} photo${n > 1 ? 's' : ''}`;
  if (m.t === 'editor') {
    const eds = EDITORS[S.os].filter(e => e[0].toLowerCase().includes((m.q || '').toLowerCase()));
    return dlg(`Open ${what} in…`, `<label class="search">${I('search')}<input id="edq" data-in="edq" placeholder="Search apps" value="${esc(m.q || '')}"></label>
      <div class="picker">${eds.map(([e, c]) => `<button class="row" data-a="pickeditor" data-v="${esc(e)}" style="${m.pick === e ? 'background:var(--pc)' : ''}"><span class="ico sm" style="--c:${c}">${I('brush', 1)}</span><span class="tx"><b>${esc(e)}</b>${e.startsWith('Fluid') ? '<small>From the Fluid apps</small>' : ''}</span>${m.pick === e ? I('check') : ''}</button>`).join('')}<button class="row" data-a="toast" data-m="Pick any app on this computer">${I('more_horiz')}<span class="tx"><b>Choose another app…</b></span></button></div>
      <div class="row">${I('sync')}<span class="tx"><b>Save edits back to ${esc(cur().n)}</b><small>As a new version. The original is kept.</small></span>${sw(S.set.edits, 'set', 'data-k="edits"')}</div>
      <div class="row">${I('push_pin')}<span class="tx"><b>Always use this app</b><small>Change it any time in Settings › Photos</small></span>${sw(m.always, 'malways')}</div>`,
      `<button class="btn t" data-a="mclose">Cancel</button><button class="btn p" data-a="openin" data-v="${esc(m.pick || EDITORS[S.os][0][0])}">Open</button>`);
  }
  if (m.t === 'save') return dlg(`Save ${what} to this ${S.os === 'mac' ? 'Mac' : 'computer'}`, `<div class="picker">${['Pictures › FluidLink','Desktop','Downloads','Pictures','Choose a folder…'].map(f => `<button class="row" data-a="mpick" data-v="${f}" style="${(m.pick || 'Pictures › FluidLink') === f ? 'background:var(--pc)' : ''}">${I(f.startsWith('Choose') ? 'create_new_folder' : 'folder', 1)}<span class="tx"><b>${f}</b></span></button>`).join('')}</div>
    <div class="seg" style="justify-self:start">${['Keep on phone','Move off the phone'].map(v => `<button data-a="mkeep" data-v="${v}" aria-pressed="${(m.keep || 'Keep on phone') === v}">${v}</button>`).join('')}</div>
    ${(m.keep || '') === 'Move off the phone' ? `<p>Frees about ${n * 3} MB on ${esc(cur().n)}. They go to Recently deleted there for 30 days, just in case.</p>` : ''}
    <div class="row">${I('location_off')}<span class="tx"><b>Remove location</b></span>${sw(S.set.loc, 'set', 'data-k="loc"')}</div>`, `<button class="btn t" data-a="mclose">Cancel</button><button class="btn p" data-a="dosave">Save</button>`);
  if (m.t === 'move') return dlg(`Move ${what}`, `<div class="sec" style="margin:0">On ${esc(cur().n)}</div><div class="picker" style="max-height:none">${(S.page === 'files' ? ['Documents','Download','Pictures','Recordings'] : ['Camera','Favorites','Trips','Receipts','New album…']).map(f => `<button class="row" data-a="domove" data-v="${f}">${I(f.endsWith('…') ? 'add' : S.page === 'files' ? 'folder' : 'photo_album')}<span class="tx"><b>${f}</b></span></button>`).join('')}</div>
    <div class="sec" style="margin:4px 0 0">To another device</div><div class="picker">${S.devs.filter(d => d.id !== S.dev).slice(0, 3).map(d => `<button class="row" data-a="domove" data-v="${esc(d.n)}">${I(d.ic)}<span class="tx"><b>${esc(d.n)}</b><small>${d.on ? 'Online' : 'Offline · moves when it’s back'}</small></span></button>`).join('')}</div>`, `<button class="btn t" data-a="mclose">Cancel</button>`);
  if (m.t === 'link') {
    const tabs = `<div class="seg" style="justify-self:start">${[['near','Find nearby'],['qr','QR code'],['type','Type it in']].map(([v, l]) => `<button data-a="ltab" data-v="${v}" aria-pressed="${m.tab === v}">${l}</button>`).join('')}</div>`;
    let body;
    if (m.step === 'code') body = `<p>Check that the phone shows the same code, then tap Connect on the phone.</p><div class="code">482 913</div><p style="text-align:center">${I('progress_activity')} Waiting for the phone…</p>`;
    else if (m.tab === 'qr') body = `<p>Scan this with FluidLink on the phone. It works on the same Wi-Fi, over Tailscale, or through your own domain.</p><div class="qr">${qr()}</div><p style="text-align:center">Single-use code · expires in 9:41</p>`;
    else if (m.tab === 'type') body = `<p>On the other device, open FluidLink › Link › Type it in.</p>${[['Address','192.168.1.24:47823'],['Pairing code','QX7-4KD-29P'],['Fingerprint (optional)','7F3A 91C2 … C21E']].map(([l, v]) => `<div class="srow" style="background:var(--s2)"><span class="tx"><small>${l}</small><b>${v}</b></span><button class="btn sm" data-a="toast" data-m="Copied">${I('content_copy')}Copy</button></div>`).join('')}`;
    else body = `<p>Open FluidLink on the phone, tablet or computer. It shows up here.</p><div class="picker">${[['smartphone','New phone','Android 16 · same Wi-Fi'],['laptop','Garage laptop','Ubuntu 24.04 · same Wi-Fi']].map(([i, nm, s]) => `<button class="row" data-a="lpick" data-v="${nm}">${I(i)}<span class="tx"><b>${nm}</b><small>${s}</small></span>${I('chevron_right')}</button>`).join('')}</div><p class="mut" style="font-size:13px">${I('progress_activity')} Still looking… Not showing up? Use a QR code, or check the firewall allows port 47823.</p>`;
    return dlg('Link a device', (m.step === 'code' ? '' : tabs) + body, `<button class="btn t" data-a="mclose">Cancel</button>`);
  }
  if (m.t === 'note') return dlg('Packing list.txt', `<p>Editing on ${esc(cur().n)} › Documents. Saving writes straight to the phone.</p><textarea class="notearea" id="noteed" style="margin:0;min-height:160px">${esc(NOTE)}</textarea>`, `<button class="btn t" data-a="mclose">Cancel</button><button class="btn p" data-a="savenote">Save to phone</button>`);
  if (m.t === 'appmenu') { const a = app(m.id); return dlg(esc(a.n), `<div class="picker" style="max-height:none">${[['open_in_new','Open in a window','openapp'],['fullscreen','Open full screen','openappfs'],['push_pin',(S.pinned.includes(a.id) ? 'Unpin from ' : 'Pin to ') + TB[S.os],'pin'],['apps','Add to ' + MENU[S.os],'toast'],['add_to_home_screen','Create a desktop shortcut','toast'],['info','App info','toast']].map(([i, l, act]) => `<button class="row" data-a="${act}" data-id="${a.id}" data-m="${esc(l)}: ${esc(a.n)}">${I(i)}<span class="tx"><b>${l}</b></span></button>`).join('')}</div>`, `<button class="btn t" data-a="mclose">Close</button>`); }
  if (m.t === 'sendlink') return dlg(`Send to ${esc(cur().n)}`, `<label class="search" style="border-radius:12px">${I('link')}<input id="linkin" placeholder="Paste a link or type a note" value="https://example.com/recipe"></label>`, `<button class="btn t" data-a="mclose">Cancel</button><button class="btn p" data-a="dosendlink">Send</button>`);
  return '';
}
function qr() { let s = '<svg viewBox="0 0 25 25" width="100%" height="100%" shape-rendering="crispEdges">'; for (let y = 0; y < 25; y++) for (let x = 0; x < 25; x++) { const f = (x < 7 && y < 7) || (x > 17 && y < 7) || (x < 7 && y > 17); const on = f ? (x % 6 === 0 || y % 6 === 0 || (x > 17 && (x === 18 || x === 24)) || (y > 17 && (y === 18 || y === 24)) || ((x % 24 > 1 && x % 24 < 5 || x > 19 && x < 23) && (y % 24 > 1 && y % 24 < 5 || y > 19 && y < 23))) : ((x * 7 + y * 13 + x * y) % 5 < 2); if (on) s += `<rect x="${x}" y="${y}" width="1" height="1" fill="#000"/>`; } return s + '</svg>'; }
function notifHTML() {
  if (!S.notif) return '';
  if (!S.linked) return `<div class="notifpanel"><div class="empty" style="padding:20px">${I('notifications_off')}<p>Link a phone to see its notifications here.</p></div></div>`;
  if (S.data === 'lots') return `<div class="notifpanel"><div class="sec" style="margin:4px">128 notifications from 23 apps <button class="btn t sm" data-a="toast" data-m="Cleared on this computer and the phone">Clear all</button></div>${[['fmsg','14 new messages from 6 chats'],['cal','3 reminders'],['bank','9 card payments'],['fit','2 goals reached'],['shop','5 deliveries']].map(([a, t]) => `<div class="ncard"><div class="nh">${ico(app(a), 'xs')}${app(a).n}</div><b>${t}</b><button class="btn sm t" style="justify-self:start">Show</button></div>`).join('')}<button class="btn t sm">Daily digest · mute by app</button></div>`;
  return `<div class="notifpanel"><div class="sec" style="margin:4px">From ${esc(cur().n)} <button class="btn t sm" data-a="toast" data-m="Cleared on this computer and the phone">Clear all</button></div>${NOTIFS.map(n => `<div class="ncard"><div class="nh">${ico(app(n.a), 'xs')}${esc(app(n.a).n)} · ${n.w}</div><b>${esc(n.t)}</b><span>${esc(n.b)}</span>${n.reply ? `<form class="compose" data-form="nreply" style="padding:6px 0 0;border:0"><input id="nrep" placeholder="Reply"><button class="ib on" aria-label="Send">${I('send', 1)}</button></form>` : ''}</div>`).join('')}</div>`;
}
function paletteItems() {
  const items = [...NAV, ['settings','Settings','settings']].map(([p, l, i]) => ({l: 'Go to ' + l, i, a: 'go', d: {p}}));
  S.devs.slice(0, 50).forEach(d => items.push({l: 'Switch to ' + d.n, i: d.ic, a: 'pickdev', d: {id: d.id}}));
  [['Phone screen full screen','open_in_full','fson'],['Phone screen in its own window','open_in_new','screenapp'],['Ring my phone','ring_volume','ring'],['Take a screenshot of the phone','screenshot','shot'],['Link a device','add_link','link'],['Use the phone as a webcam','videocam','webcam'],['Send a link to the phone','link','sendlink']].forEach(([l, i, a]) => items.push({l, i, a, d: {}}));
  APPS.forEach(a => items.push({l: 'Open ' + a.n, i: a.i, a: 'openapp', d: {id: a.id}}));
  SET.forEach(g => items.push({l: 'Settings › ' + g.n, i: g.i, a: 'sgroupgo', d: {v: g.id}}));
  const q = S.pq.toLowerCase();
  return items.filter(x => x.l.toLowerCase().includes(q)).slice(0, 8);
}
function paletteHTML() {
  if (!S.palette) return '';
  const it = paletteItems();
  return `<div class="scrim" style="place-items:start center;background:rgba(0,0,0,.35)" data-a="pclose"><div class="palette" data-a="noop"><label class="search">${I('search')}<input id="pq" data-in="pq" placeholder="Search devices, apps, actions and settings" value="${esc(S.pq)}" autocomplete="off"></label>
    ${it.map((x, k) => `<button class="row" data-a="${x.a}" ${Object.entries(x.d).map(([kk, v]) => `data-${kk}="${esc(v)}"`).join(' ')} style="${k === S.pi ? 'background:var(--s2)' : ''}">${I(x.i)}<span class="tx"><b>${esc(x.l)}</b></span>${k === S.pi ? '<kbd>Enter</kbd>' : ''}</button>`).join('') || `<p class="mut" style="padding:10px">Nothing matches “${esc(S.pq)}”</p>`}</div></div>`;
}
function sidePanel() {
  if (!S.linked) return '';
  const d = cur();
  return `<aside class="side"><div class="sec" style="margin-top:6px">${esc(d.n)} right now</div>
    ${d.k === 'phone' || d.k === 'tablet' ? `<div style="display:grid;justify-items:center"><div class="mini" style="border-radius:22px;background:#000;padding:4px;cursor:pointer" data-a="go" data-p="screen">${scaledPhone(.5, 's')}</div></div>` : ''}
    <div class="sec">Notifications</div>${NOTIFS.slice(0, 3).map(n => `<div class="ncard" style="margin-bottom:6px;background:var(--s2)"><div class="nh">${ico(app(n.a), 'xs')}${esc(app(n.a).n)} · ${n.w}</div><b>${esc(n.t)}</b><span>${esc(n.b)}</span></div>`).join('')}
    <div class="sec">Clipboard</div><div class="ncard" style="background:var(--s2)"><b>Gate code 4821</b><span class="mut">From ${esc(d.n)} · 2 min ago</span></div></aside>`;
}
function flHTML(w, hh) {
  const pages = {home: homePage, screen: screenPage, apps: appsPage, photos: photosPage, files: filesPage, messages: messagesPage, tools: toolsPage, settings: settingsPage, more: morePage};
  const page = S.linked || S.page === 'settings' ? pages[S.page](w) : onboarding();
  return `<div class="fl" data-w="${w}" data-h="${hh || 'n'}" style="position:relative;zoom:${S.text / 100}">
    ${navHTML(w)}
    <div class="main"><div class="mh"><h2>${pageTitle()}</h2>${headerActions()}</div><div class="mb" data-k="mb-${S.page}" data-dropzone="1">${page}</div>${bnavHTML()}</div>
    ${(w === 'xl' || w === 'xxl') && hh === 'n' ? sidePanel() : ''}
    ${notifHTML()}${viewerHTML()}${modalHTML()}${paletteHTML()}</div>`;
}

/* ---------------- the computer: desktop, windows, taskbar ---------------- */
function dims() {
  let [w, h, mode] = SIZES[S.size];
  if (S.orient === 'port' && w > h || S.orient === 'land' && h > w) [w, h] = [h, w];
  return [w, h, mode];
}
function titlebar(id, title, sub, extra = '') {
  const os = S.os;
  const ctl = os === 'mac' ? '' : `<div class="wc">${extra}<button data-a="wmin" data-id="${id}" aria-label="Minimize">${os === 'lin' ? `<span>${I('remove')}</span>` : I('remove')}</button><button data-a="wmax" data-id="${id}" aria-label="Maximize">${os === 'lin' ? `<span>${I('crop_square')}</span>` : I('crop_square')}</button><button class="x" data-a="wclose" data-id="${id}" aria-label="Close">${os === 'lin' ? `<span>${I('close')}</span>` : I('close')}</button></div>`;
  const tl = os === 'mac' ? `<div class="tl"><button class="r" data-a="wclose" data-id="${id}" aria-label="Close"></button><button class="y" data-a="wmin" data-id="${id}" aria-label="Minimize"></button><button class="g" data-a="wmax" data-id="${id}" aria-label="Zoom"></button></div>` : '';
  return `<div class="wt" data-drag-win="${id}">${tl}<span class="ttl" style="${os === 'mac' ? 'justify-content:center' : ''}">${title}${sub ? `<small>${sub}</small>` : ''}</span>${os === 'mac' ? `<span style="width:60px;display:flex;justify-content:flex-end">${extra}</span>` : ''}${ctl}</div>`;
}
function screenWin(x, full, W, H) {
  const w = full ? W : x.w, h = full ? H - 56 : x.h - 38;
  const s = Math.max(.3, Math.min((w - 16) / (S.land ? 744 : 344), (h - 16) / (S.land ? 344 : 744)));
  return `<div style="flex:1;display:grid;place-items:center;background:#000">${scaledPhone(s, 'w' + x.id, S.land)}</div>`;
}
function mirrorFs() {
  if (!S.mirrorFs) return '';
  const [W, H] = dims(), s = Math.min((H - 96) / (S.land ? 344 : 744), (W - 40) / (S.land ? 744 : 344));
  return `<div class="mfs sf${themeCls()}" style="--p:${S.accent}"><div class="mfsc">${scaledPhone(s, 'f', S.land)}</div>
    <div class="mfsbar">${[['arrow_back','Back','pback'],['circle','Home','phome'],['crop_square','Recents','toast'],['screen_rotation','Rotate','rotate'],['screenshot','Screenshot','shot'],['keyboard','Keyboard','toast'],['open_in_new','Open as a window','screenapp'],['close_fullscreen','Exit full screen','fsoff']].map(([i, l, a]) => `<button class="ib" data-a="${a}" data-m="${l}" title="${l}" aria-label="${l}">${I(i)}</button>`).join('')}<span class="mut" style="font-size:12px;padding:0 8px">${esc(cur().n)} · Esc to exit</span></div></div>`;
}
function mainRect(W, H) {
  if (S.main) return S.main;
  const top = S.os === 'mac' ? 40 : 14, bottom = S.os === 'mac' ? 84 : 66;
  const w = S.size === 'wide' ? 1180 : Math.min(W - 120, 1020);
  return {x: S.os === 'mac' || S.size === 'wide' ? 110 : 100, y: top, w, h: H - top - bottom};
}
function deskHTML() {
  const [W, H, mode] = dims(), os = S.os, tc = themeCls(), full = mode !== 'win';
  const r = full ? {x:0, y:0, w:W, h:H} : mainRect(W, H);
  S.mainH = r.h;
  // layout comes from the space the window has, width and height, never the device type
  const hh = r.h < 360 ? 'xs' : r.h < 560 ? 'short' : 'n';
  let ww = mode === 'tv' ? 'tv' : r.w < 600 ? 's' : r.w < 880 ? 'm' : r.w < 1100 ? 'l' : r.w < 1800 ? 'xl' : 'xxl';
  if (ww === 's' && hh !== 'n' && r.w > r.h) ww = 'm'; // short and wide: navigation moves to the side
  S.layout = {s:'narrow and tall', m:'medium', l:'wide', xl:'wide', xxl:'very wide', tv:'TV'}[ww] + (hh === 'short' ? ', short' : hh === 'xs' ? ', very short' : '');
  let h = '';
  if (!full && os === 'mac') h += `<div class="menubar"><span class="i f" style="font-size:16px">deployed_code</span><b>FluidLink</b><span>File</span><span>Edit</span><span>View</span><span>Device</span><span>Window</span><span class="r">${I('cast')}${I('wifi')}${I('battery_5_bar')}<span>Mon Dec 21 9:41</span></span></div>`;
  if (!full) h += `<div class="dicons">${S.desktopFiles.map(f => `<button class="dicon">${f.i != null ? `<span class="th" style="background:${thumb(f.i)}"></span>` : I('description', 1)}<span>${esc(f.n)}</span></button>`).join('')}</div>`;
  if (!S.minimized || full) h += `<section class="w sf${tc}${full ? ' fs' : ''}${S.focus === 'main' ? ' focus' : ''}" data-win="main" style="left:${r.x}px;top:${r.y}px;width:${r.w}px;height:${r.h}px;--p:${S.accent}">${full ? '' : titlebar('main', `<img src="logo.svg" width="18" height="18" alt="">FluidLink`, '')}<div class="wb">${flHTML(ww, hh)}</div>${full ? '' : '<span class="rsz" data-resize="main" title="Drag to resize"></span>'}</section>`;
  S.wins.forEach((x, k) => {
    if (x.min) return;
    const a = app(x.app);
    const st = full ? '' : `left:${x.x}px;top:${x.y}px;width:${x.w}px;height:${x.h}px`;
    h += `<section class="w awin sf${tc}${full ? ' fs' : ''}${S.focus === x.id ? ' focus' : ''}" data-win="${x.id}" style="${st};--p:${S.accent}">${full ? `<div class="ph" style="background:var(--s1)"><button class="ib" data-a="wclose" data-id="${x.id}" aria-label="Back">${I('arrow_back')}</button>${ico(a, 'xs')}<h2 style="font-size:16px">${esc(a.n)}</h2><span class="mut" style="font-size:12px;padding-right:12px">on ${esc(cur().n)}</span></div>` : titlebar(x.id, `${ico(a, 'xs')}${esc(a.n)}`, `<span class="tag">${esc(cur().n)}</span>`, `<button data-a="pin" data-id="${a.id}" aria-label="Pin" title="Pin to ${TB[os]}" style="${os === 'mac' ? 'border:0;background:none;color:var(--mut)' : ''}">${os === 'lin' ? `<span>${I('push_pin', S.pinned.includes(a.id))}</span>` : I('push_pin', S.pinned.includes(a.id))}</button>`)}<div class="wb">${x.app === 'screen' ? screenWin(x, full, W, H) : `<div class="appscr" data-k="aw-${x.id}" style="overflow:auto">${appScreen(x.app)}</div>`}</div>${full ? '' : `<span class="rsz" data-resize="${x.id}"></span>`}</section>`;
  });
  if (!full) {
    const pinned = S.pinned.map(app), running = S.wins.map(x => x.app).filter(id => !S.pinned.includes(id)).map(app);
    const sysApps = os === 'win' ? [['grid_view','Start','#0a84ff'],['folder','File Explorer','#ffca28'],['public','Browser','#2fa84f']] : os === 'mac' ? [['sentiment_satisfied','Finder','#3d9bff'],['public','Browser','#2fa84f'],['mail','Mail','#3aa0e8']] : [['apps','Apps','#3d7be0'],['folder','Files','#3d7be0'],['public','Browser','#e8632b']];
    h += `<div class="tbar">${sysApps.map(([i, n, c]) => `<button class="tbi" title="${n}" data-a="toast" data-m="${n}">${os === 'win' && i === 'grid_view' ? `<span class="i f" style="color:#5ab0ff;font-size:26px">grid_view</span>` : `<span class="ico" style="--c:${c}">${I(i, 1)}</span>`}</button>`).join('')}
      <button class="tbi run" title="FluidLink" data-a="focusmain"><img src="logo.svg" width="${os === 'mac' ? 44 : 30}" height="${os === 'mac' ? 44 : 30}" alt="FluidLink"></button>
      ${[...pinned, ...running].map(a => `<button class="tbi${S.wins.some(x => x.app === a.id) ? ' run' : ''}" title="${esc(a.n)} (on ${esc(cur() ? cur().n : 'phone')})" data-a="openapp" data-id="${a.id}">${ico(a)}<span class="badge">${I('smartphone', 1)}</span></button>`).join('')}
      ${os !== 'mac' ? `<span class="tbtime">9:41<br>12/21/2026</span>` : ''}</div>`;
  }
  if (S.toast) h += `<div class="toast" role="status">${S.toast.m}${(S.toast.acts || []).map(([l, a, v]) => `<button data-a="${a}" data-v="${esc(v || '')}">${l}</button>`).join('')}<button data-a="tclose" aria-label="Dismiss">${I('close')}</button></div>`;
  if (S.call) h += `<div class="call sf${tc}" style="--p:${S.accent}"><div class="who"><span class="av" style="background:hsl(${hue(S.call)} 50% 42%);width:48px;height:48px">${esc(S.call[0])}</span><span style="display:grid"><b>${esc(S.call)}</b><small class="mut">Incoming call · ${esc(cur() ? cur().n : '')}</small></span></div><div class="qa"><button class="btn p" data-a="callans" style="background:var(--ok)">${I('call', 1)}Answer here</button><button class="btn err" data-a="calldecl">${I('call_end', 1)}Decline</button></div><button class="btn t sm" data-a="callmsg" style="justify-self:start">Reply “Can’t talk, I’ll call you back”</button></div>`;
  h += mirrorFs();
  if (S.dragOver && !full) h += `<div class="dropzone-hint">Drop to save on the desktop</div>`;
  return h;
}

/* ---------------- render ---------------- */
let renderQueued = false;
function render() {
  const keep = {}; document.querySelectorAll('[data-k]').forEach(e => { if (e.scrollTop) keep[e.dataset.k + (e.closest('#phone') ? 'P' : 'D')] = e.scrollTop; });
  const ae = document.activeElement, aid = ae && ae.id, ss = ae && ae.selectionStart;
  document.querySelectorAll('[data-g]').forEach(b => b.setAttribute('aria-pressed', S[b.dataset.g] === b.dataset.v));
  $('#size').value = S.size; $('#data').value = S.data;
  $('#phoneWrap').hidden = S.view === 'desk'; $('#deskWrap').hidden = S.view === 'phone';
  const ph = $('#phone'); ph.className = 'scr sf' + themeCls(); ph.style.setProperty('--p', S.accent); ph.innerHTML = phoneHTML('p');
  const [W, H, mode] = dims(), desk = $('#desk');
  desk.className = `desk os-${S.os}${mode === 'full' ? ' full' : mode === 'tv' ? ' tvf' : ''}`;
  desk.style.width = W + 'px'; desk.style.height = H + 'px';
  desk.innerHTML = deskHTML();
  fit();
  $('#deskCap').textContent = `${{phone:'Linux phone', fold:'Foldable', tablet:'Tablet', laptop:'Laptop', wide:'Wide desktop', ultra:'Ultrawide', short:'Short window', split:'Split screen (top half)', tv:'TV'}[S.size]} · ${{win:'Windows', mac:'macOS', lin:'Linux'}[S.os]} · ${W} × ${H} · layout: ${S.layout}${S.scale < 1 ? ` · shown at ${Math.round(S.scale * 100)}%` : ''}`;
  document.querySelectorAll('[data-k]').forEach(e => { const v = keep[e.dataset.k + (e.closest('#phone') ? 'P' : 'D')]; if (v) e.scrollTop = v; });
  if (aid) { const e = document.getElementById(aid); if (e) { e.focus(); try { if (ss != null) e.setSelectionRange(ss, ss); } catch (_) {} } }
  const tb = document.querySelector('.tb'); if (tb) tb.scrollTop = tb.scrollHeight;
}
function fit() {
  const [W, H] = dims();
  const stageW = $('.stage').clientWidth - 24 - (S.view === 'both' && innerWidth >= 1000 ? 360 + 28 : 0);
  const s = Math.min(1, stageW / W, S.view === 'both' ? 1 : 1);
  S.scale = s;
  $('#desk').style.transform = `scale(${s})`;
  $('#deskFit').style.width = W * s + 'px'; $('#deskFit').style.height = H * s + 'px';
}
let tt;
function toast(m, acts) { S.toast = {m, acts}; clearTimeout(tt); tt = setTimeout(() => { S.toast = null; render(); }, 6500); }

/* ---------------- actions ---------------- */
function openApp(id, fs) {
  if (id !== 'screen') S.recent = [id, ...S.recent.filter(x => x !== id)].slice(0, 6);
  const ex = S.wins.find(x => x.app === id);
  if (ex) { ex.min = false; S.focus = ex.id; return; }
  const [W, H, mode] = dims(), n = S.wins.length;
  const h = Math.min(id === 'screen' ? 720 : 640, H - (S.os === 'mac' ? 130 : 110)), w = id === 'screen' ? Math.round((h - 38) * 344 / 744 + 16) : Math.round(h * .5);
  const win = {id: 'w' + Date.now(), app: id, x: Math.max(20, W - w - 40 - n * 36), y: (S.os === 'mac' ? 44 : 20) + n * 30, w, h, min: false};
  S.wins.push(win); S.focus = win.id;
  if (mode === 'win' && !fs) toast(`${esc(app(id).n)} opened in its own window`, S.pinned.includes(id) ? [] : [[`Pin to ${TB[S.os]}`, 'pin', id]]);
}
const A = {
  noop() {},
  go(d) { S.page = d.p; S.notif = false; S.palette = false; S.viewer = null; if (d.p === 'settings' && !S.sgroup) S.sgroup = 'link'; },
  pickdev(d) { S.dev = d.id; S.palette = false; const cp = caps(cur()); if (!cp.includes(S.page)) S.page = 'home'; },
  dfilter(d) { S.dfilter = d.v; }, dclear() { S.dfilter = 'all'; S.dq = ''; }, devall() { S.devAll = true; },
  shade() { S.phone.shade = !S.phone.shade; },
  papp(d) { S.phone = {...S.phone, scr:'app', app:d.id, shade:false}; },
  pfl() { S.phone = {...S.phone, scr:'fl', shade:false, fl: S.linked ? (S.phone.fl === 'onboard' ? 'home' : S.phone.fl) : 'onboard'}; },
  phome() { S.phone = {...S.phone, scr:'home', shade:false}; },
  pback() { if (S.phone.scr === 'app' || S.phone.scr === 'fl') S.phone.scr = 'home'; },
  flback() { S.phone.fl = 'home'; },
  play() { S.playing = !S.playing; },
  shoot() { A.sim({v:'photo'}); },
  openconv(d) { S.conv = +d.k; if (S.linked && S.page !== 'messages') toast('Tip: answer texts from your keyboard in Messages', [['Open', 'go2', 'messages']]); },
  go2(d) { S.page = d.v; S.toast = null; },
  startmirror() { S.permWait = true; S.phone = {scr:'fl', fl:'perm', shade:false}; },
  stopmirror() { S.mirroring = false; S.phone.shade = false; toast('Screen sharing stopped'); },
  permok(d) { S.permWait = false; S.mirroring = true; S.phone = {scr:'home', fl:'home', shade:false}; S.page = 'screen'; toast(d.v === 'always' ? `${esc(pc())} can now see and control the phone. Change this on the phone in FluidLink.` : 'Allowed this time'); },
  permno() { S.permWait = false; S.phone = {scr:'home', fl:'home', shade:false}; toast('The phone said no. Nothing was shared.'); },
  rotate() { S.land = !S.land; },
  shot() { S.newPhoto++; toast('Screenshot saved to Photos and copied', [['Open', 'openphoto', String(-S.newPhoto + 0)]]); },
  screenoff() { S.screenOff = !S.screenOff; toast(S.screenOff ? 'The phone’s screen is off. It keeps mirroring here.' : 'The phone’s screen is back on'); },
  popout() { openApp(S.phone.scr === 'app' ? S.phone.app : 'notes'); },
  fson() { S.mirrorFs = true; S.mirroring = true; },
  fsoff() { S.mirrorFs = false; },
  screenapp() { S.mirrorFs = false; S.mirroring = true; openApp('screen'); },
  screenpin() { A.pin({id:'screen'}); },
  ring() { toast(`Ringing ${esc(cur().n)} at full volume`, [['Stop', 'tclose']]); },
  openapp(d) { S.modal = null; S.palette = false; openApp(d.id); },
  openappfs(d) { S.modal = null; openApp(d.id, true); const x = S.wins.find(w => w.app === d.id); if (x) { x.x = 0; x.y = 0; const [W, H] = dims(); x.w = W; x.h = H - (S.os === 'mac' ? 84 : 52); } },
  appmenu(d) { S.modal = {t:'appmenu', id:d.id}; },
  pin(d) { const id = d.id || d.v; S.modal = null; if (S.pinned.includes(id)) { S.pinned = S.pinned.filter(x => x !== id); toast(`Unpinned ${esc(app(id).n)}`); } else { S.pinned.push(id); toast(`Pinned ${esc(app(id).n)} to your ${TB[S.os]}. It opens from there like any app.`); } },
  afilter(d) { S.afilter = d.v; }, aclear() { S.aq = ''; },
  focusmain() { S.minimized = false; S.focus = 'main'; },
  wmin(d) { if (d.id === 'main') S.minimized = true; else { const x = S.wins.find(w => w.id === d.id); if (x) x.min = true; } },
  wmax(d) { const [W, H] = dims(); const top = S.os === 'mac' ? 28 : 0, bot = S.os === 'mac' ? 0 : 52; if (d.id === 'main') S.main = S.main && S.main.max ? null : {x:0, y:top, w:W, h:H - top - bot, max:1}; else { const x = S.wins.find(w => w.id === d.id); if (x) Object.assign(x, x.max ? x.max : {max:{x:x.x, y:x.y, w:x.w, h:x.h}, x:0, y:top, w:W, h:H - top - bot}), x.max && x.w !== W ? 0 : 0; } },
  wclose(d) { if (d.id === 'main') { S.minimized = true; toast('FluidLink closed. Phone app windows keep working.', [['Open again', 'focusmain']]); } else S.wins = S.wins.filter(w => w.id !== d.id); },
  photo(d, el, ev) { const i = +d.i; if (ev.shiftKey && S.last !== null) { const l = photoList(), a = l.indexOf(S.last), b = l.indexOf(i); l.slice(Math.min(a, b), Math.max(a, b) + 1).forEach(x => S.sel.add(x)); S.last = i; return; } if (S.sel.size || ev.ctrlKey || ev.metaKey) return A.psel(d); S.viewer = i; },
  openphoto(d) { S.page = 'photos'; S.viewer = +d.v; S.toast = null; },
  psel(d) { const i = +d.i; S.sel.has(i) ? S.sel.delete(i) : S.sel.add(i); S.last = i; },
  pclear() { S.sel.clear(); }, pall() { photoList().forEach(i => S.sel.add(i)); },
  pfilter(d) { S.pfilter = d.v; S.shown = 120; }, pmore() { S.shown += 240; },
  vclose() { S.viewer = null; },
  vstep(d) { const l = photoList(), k = l.indexOf(S.viewer) + +d.v; if (l[k] !== undefined) S.viewer = l[k]; },
  editor() { S.modal = {t:'editor', q:'', pick: S.editor === 'ask' ? EDITORS[S.os][S.os === 'lin' ? 0 : 2][0] : S.editor, always:false}; },
  pickeditor(d) { S.modal.pick = d.v; },
  malways() { S.modal.always = !S.modal.always; },
  openin(d) { const e = d.v || S.editor; if (S.modal && S.modal.always) S.editor = e; const n = S.viewer !== null ? pname(S.viewer) : `${S.sel.size || 1} photos`; S.modal = null; toast(`Opened ${esc(n)} in ${esc(e)}.${S.set.edits ? ' When you save, it goes back to the phone.' : ''}`, [['Show in folder', 'tclose']]); setTimeout(() => { if (S.set.edits) { toast(`Saved from ${esc(e)}: ${esc(n.replace('.jpg', ' (edited).jpg'))} is on ${esc(cur().n)}. The original is kept.`); render(); } }, 4200); },
  savepc() { S.modal = {t:'save'}; }, mpick(d) { S.modal.pick = d.v; }, mkeep(d) { S.modal.keep = d.v; },
  dosave() { const n = S.viewer !== null ? 1 : S.page === 'files' ? 1 : S.sel.size || 1, f = S.modal.pick || 'Pictures › FluidLink', mv = S.modal.keep === 'Move off the phone'; S.modal = null; S.sel.clear(); toast(`${mv ? 'Moved' : 'Saved'} ${fmt(n)} item${n > 1 ? 's' : ''} to ${f}`, [['Show in folder', 'tclose'], ['Undo', 'tclose']]); },
  move() { S.modal = {t:'move'}; },
  domove(d) { const n = S.page === 'files' ? 1 : S.viewer !== null ? 1 : S.sel.size || 1; S.modal = null; S.sel.clear(); toast(`Moved ${fmt(n)} item${n > 1 ? 's' : ''} to ${esc(d.v)}`, [['Undo', 'tclose']]); },
  pdel() { const ids = S.viewer !== null ? [S.viewer] : [...S.sel]; ids.forEach(i => S.deleted.add(i)); S.sel.clear(); if (S.viewer !== null) A.vstep({v:1}); if (ids.includes(S.viewer)) S.viewer = null; S.lastDel = ids; toast(`Moved ${fmt(ids.length)} to Recently deleted on ${esc(cur().n)}`, [['Undo', 'undodel']]); },
  undodel() { (S.lastDel || []).forEach(i => S.deleted.delete(i)); S.toast = null; },
  crumb(d) { S.path = S.path.slice(0, +d.k + 1); S.fsel = null; },
  fsel(d, el, ev) { if (ev.detail === 2 || S.fsel === d.n) return A.fopen(d); S.fsel = d.n; },
  fopen(d) { const it = Object.values(FS).flat().find(x => x[0] === d.n); const t = it ? it[1] : (d.t || 'doc'); if (t === 'd' || (!it && !d.n.includes('.'))) { S.path.push(d.n); S.fsel = null; return; } if (t === 'txt') { S.modal = {t:'note'}; return; } toast(`Opened ${esc(d.n)}. Changes save back to ${esc(cur().n)}.`); },
  fdel(d) { S.fsel = null; toast(`Moved ${esc(d.n)} to the phone’s trash`, [['Undo', 'tclose']]); },
  savenote() { NOTE = $('#noteed').value; S.modal = null; toast(`Saved Packing list.txt on ${esc(cur().n)}`); },
  conv(d) { S.conv = +d.k; }, mtab(d) { S.mtab = d.v; },
  fmget() { toast('Opens FluidMessages’ download page'); }, fmhide() { S.fmHide = true; }, fmoff() { S.fm = false; },
  sgroup(d) { S.sgroup = d.v; S.sq = ''; }, sgroupgo(d) { S.page = 'settings'; S.sgroup = d.v; S.palette = false; }, sclear() { S.sq = ''; },
  set(d) { S.set[d.k] = !S.set[d.k]; if (d.k === 'off') S.screenOff = S.set.off; },
  theme(d) { S.theme = d.v; }, accent(d) { S.accent = d.v; },
  link() { S.modal = {t:'link', tab:'near', step:'list'}; S.palette = false; },
  ltab(d) { S.modal.tab = d.v; },
  lpick() { S.modal.step = 'code'; S.phone = {scr:'fl', fl:'match', shade:false}; },
  pickpc() { S.phone = {scr:'fl', fl:'match', shade:false}; S.modal = {t:'link', tab:'near', step:'code'}; },
  linkdone() {
    const first = !S.linked;
    if (first) { S.devs = [{...BASEDEV[0]}]; S.linked = true; S.dev = 'ph'; S.page = 'home'; }
    else if (!S.devs.find(d => d.id === 'new')) S.devs.splice(1, 0, {id:'new', n:'New phone', k:'phone', os:'Android 16', on:1, conn:'Wi-Fi', ms:9, bat:100, ic:'smartphone', free:'480 GB free'});
    S.modal = null; S.phone = {scr:'fl', fl:'home', shade:false};
    toast(first ? 'My phone is linked. Next: choose what this computer can use, on the phone.' : 'New phone is linked');
  },
  linkno() { S.modal = null; S.phone.fl = S.linked ? 'home' : 'onboard'; toast('Nothing was linked'); },
  sample() { setData('few'); toast('This is the sample. Nothing here is real, and nothing is sent.'); },
  testconn() { toast('Testing… found on Wi-Fi ✓ · secure link ✓ · key matches ✓ · 12 ms'); },
  unlink(d) { const dv = S.devs.find(x => x.id === d.id); S.devs = S.devs.filter(x => x.id !== d.id); if (S.dev === d.id && S.devs[0]) S.dev = S.devs[0].id; if (!S.devs.length) { S.linked = false; } S.undoDev = dv; toast(`Unlinked ${esc(dv.n)}. Its key stops working right away.`, [['Undo', 'undounlink']]); },
  undounlink() { if (S.undoDev) { S.devs.push(S.undoDev); S.linked = true; } S.toast = null; },
  notif() { S.notif = !S.notif; }, palette() { S.palette = !S.palette; S.pq = ''; S.pi = 0; setTimeout(() => { const e = $('#pq'); if (e) e.focus(); }); }, pclose() { S.palette = false; },
  tclose() { S.toast = null; }, mclose() { S.modal = null; }, toast(d) { toast(esc(d.m)); },
  callans() { const n = S.call; S.call = null; toast(`On a call with ${esc(n)} · using this computer’s speakers and mic`, [['Hang up', 'tclose']]); },
  calldecl() { S.call = null; }, callmsg() { const n = S.call; S.call = null; toast(`Declined and texted ${esc(n)}`); },
  webcam() { S.webcam = true; S.phone = {scr:'fl', fl:'webcam', shade:false}; toast('The phone is now a webcam. Pick “FluidLink camera” in your video app.'); },
  webcamoff() { S.webcam = false; S.phone = {scr:'fl', fl:'home', shade:false}; toast('Webcam stopped'); },
  touchpad() { S.phone = {scr:'fl', fl:'touchpad', shade:false}; },
  remote() { S.phone = {scr:'fl', fl:'remote', shade:false}; },
  sendfiles() { toast(`Pick files on the phone to send to ${esc(pc())}`); },
  clipsend() { toast(`Sent the phone’s clipboard to ${esc(pc())}: “Gate code 4821”`); },
  cmds() { toast(`Commands on ${esc(pc())}: Lock screen · Sleep · Mute · Open project`); },
  findpc() { toast(`${esc(pc())} is playing a sound`); },
  sendlink() { S.modal = {t:'sendlink'}; },
  dosendlink() { const v = $('#linkin').value; S.modal = null; toast(`Sent to ${esc(cur().n)}. It opens there now.`); },
  back() { S.offline = false; S.devs.forEach(d => { if (d.id === 'ph') { d.on = 1; d.last = ''; } }); toast('My phone is back. 2 photos and 1 text came through.'); },
  sim(d) { sim(d.v); },
};
function sim(v) {
  S.toast = null;
  if (v === 'reset') { const view = S.view; S = fresh(); S.view = view; setData('few'); return; }
  if (v === 'first') { setData('none'); return; }
  if (S.data === 'none' && v !== 'palette') setData('few');
  if (v === 'photo') { S.newPhoto++; const i = -S.newPhoto; toast(`New photo from ${esc(cur().n)}`, [['Open', 'openphoto', String(i)], ['Open in editor', 'editornew', String(i)]]); }
  if (v === 'call') S.call = 'Maya Ortiz';
  if (v === 'text') { S.notif = true; S.page = S.page; toast('Maya Ortiz: “Perfect, see you there”', [['Reply', 'notif']]); }
  if (v === 'perm') { S.mirroring = false; S.page = 'screen'; A.startmirror(); }
  if (v === 'offline') { S.offline = true; S.dev = 'ph'; S.devs.forEach(d => { if (d.id === 'ph') { d.on = 0; d.last = 'just now'; } }); S.mirroring = true; S.page = 'home'; }
  if (v === 'usb') { S.usb = true; toast('Switched to the USB cable: faster and steadier (3 ms). Unplug any time.'); }
  if (v === 'webcam') A.webcam();
  if (v === 'touchpad') A.touchpad();
  if (v === 'fm') { S.fm = true; S.page = 'messages'; }
  if (v === 'palette') A.palette();
}
A.editornew = d => { S.viewer = +d.v; S.page = 'photos'; A.editor(); };

/* ---------------- events ---------------- */
document.addEventListener('click', e => {
  const t = e.target.closest('[data-a]');
  const g = e.target.closest('[data-g]');
  if (g) { const k = g.dataset.g; S[k] = g.dataset.v; if (k === 'os') { S.main = null; S.wins.forEach((w, n) => { const [W] = dims(); w.x = Math.max(20, W - w.w - 40 - n * 36); }); } render(); return; }
  if (!t) return;
  const a = t.dataset.a;
  if (a === 'mclose' && e.target !== t) return; // clicks inside a dialog don't close it
  if (a === 'pclose' && e.target !== t) return;
  if (a === 'noop' && e.target === t) { e.stopPropagation(); return; }
  if (A[a]) { e.preventDefault(); A[a]({...t.dataset}, t, e); render(); }
});
document.addEventListener('contextmenu', e => { const t = e.target.closest('[data-ctx]'); if (t) { e.preventDefault(); A[t.dataset.ctx]({...t.dataset}); render(); } });
document.addEventListener('input', e => {
  const t = e.target, k = t.dataset.in; if (!k) return;
  if (k === 'note') { NOTE = t.value; return; }
  if (k === 'dq') S.dq = t.value; if (k === 'aq') S.aq = t.value; if (k === 'sq') S.sq = t.value; if (k === 'pq') { S.pq = t.value; S.pi = 0; }
  if (k === 'tile') S.tile = +t.value; if (k === 'edq') S.modal.q = t.value;
  if (k === 'quality') S.quality = t.value;
  if (k === 'setsel') { const kk = t.dataset.k; if (kk === 'editor') S.editor = t.value === 'Ask each time' ? 'ask' : t.value; else if (kk === 'quality') S.quality = t.value; else if (kk === 'density') S.density = t.value; else if (kk === 'text') S.text = parseInt(t.value); else S.set[kk] = t.value; }
  render();
});
document.addEventListener('submit', e => {
  e.preventDefault(); const f = e.target.dataset.form;
  if (f === 'send') { const v = $('#msgin').value.trim(); if (!v) return; (S.sent[S.conv] ||= []).push(['me', v, S.offline ? 'Queued · sends when the phone is back' : 'Sent from My phone']); render(); const i = $('#msgin'); if (i) i.focus(); }
  if (f === 'nreply') { S.notif = false; toast('Replied to Maya Ortiz from My phone'); render(); }
});
document.addEventListener('keydown', e => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); A.palette(); render(); return; }
  if ((e.ctrlKey || e.metaKey) && e.key === ',') { e.preventDefault(); A.go({p:'settings'}); render(); return; }
  if (S.palette) { const it = paletteItems(); if (e.key === 'ArrowDown') { S.pi = Math.min(it.length - 1, S.pi + 1); render(); e.preventDefault(); } if (e.key === 'ArrowUp') { S.pi = Math.max(0, S.pi - 1); render(); e.preventDefault(); } if (e.key === 'Enter' && it[S.pi]) { e.preventDefault(); const x = it[S.pi]; S.palette = false; A[x.a](x.d); render(); } }
  if (e.key === 'Escape') { if (S.mirrorFs) S.mirrorFs = false; else if (S.palette) S.palette = false; else if (S.modal) S.modal = null; else if (S.viewer !== null) S.viewer = null; else if (S.notif) S.notif = false; else if (S.phone.shade) S.phone.shade = false; else if (S.sel.size) S.sel.clear(); render(); }
  if (S.viewer !== null && !S.modal && (e.key === 'ArrowRight' || e.key === 'ArrowLeft')) { A.vstep({v: e.key === 'ArrowRight' ? 1 : -1}); render(); }
});
$('#size').addEventListener('change', e => { S.size = e.target.value; S.orient = S.size === 'phone' || S.size === 'fold' ? 'port' : 'land'; S.main = null; S.wins.forEach(w => { const [W, H] = dims(); w.h = Math.min(w.h, H - 120); w.w = Math.round(w.h * .5); w.x = Math.max(10, Math.min(w.x, W - w.w - 20)); w.y = Math.min(w.y, 60); }); render(); });
$('#data').addEventListener('change', e => { setData(e.target.value); render(); });
$('#sim').addEventListener('change', e => { if (e.target.value) sim(e.target.value); e.target.value = ''; render(); });
addEventListener('resize', () => { fit(); });

/* window dragging and resizing (in desktop coordinates, so divide by the zoom) */
let drag = null, rq = 0;
document.addEventListener('pointerdown', e => {
  const h = e.target.closest('[data-drag-win]'), r = e.target.closest('[data-resize]');
  if (h && !e.target.closest('button')) {
    const id = h.dataset.dragWin, el = h.closest('.w');
    if (id === 'main' && !S.main) { const [W, H] = dims(); S.main = {...mainRect(W, H)}; }
    const o = id === 'main' ? S.main : S.wins.find(w => w.id === id);
    if (!o || el.classList.contains('fs')) return;
    drag = {o, el, sx:e.clientX, sy:e.clientY, x:o.x, y:o.y, mode:'move'};
    if (S.focus !== id) { S.focus = id; document.querySelectorAll('.w.focus').forEach(w => w.classList.remove('focus')); el.classList.add('focus'); }
  } else if (r) {
    if (r.dataset.resize === 'main' && !S.main) { const [W, H] = dims(); S.main = {...mainRect(W, H)}; }
    const o = r.dataset.resize === 'main' ? S.main : S.wins.find(w => w.id === r.dataset.resize); const el = r.closest('.w');
    drag = {o, el, sx:e.clientX, sy:e.clientY, w:o.w, h:o.h, mode:'size'};
  } else {
    const w = e.target.closest('.w'); if (w && w.dataset.win && S.focus !== w.dataset.win) { S.focus = w.dataset.win; document.querySelectorAll('.w.focus').forEach(x => x.classList.remove('focus')); w.classList.add('focus'); }
  }
});
document.addEventListener('pointermove', e => {
  if (!drag) return;
  const dx = (e.clientX - drag.sx) / S.scale, dy = (e.clientY - drag.sy) / S.scale;
  if (drag.mode === 'move') { drag.o.x = Math.round(drag.x + dx); drag.o.y = Math.max(0, Math.round(drag.y + dy)); drag.el.style.left = drag.o.x + 'px'; drag.el.style.top = drag.o.y + 'px'; }
  else { const main = drag.o === S.main; drag.o.w = Math.max(main ? 320 : 260, Math.round(drag.w + dx)); drag.o.h = Math.max(main ? 240 : 300, Math.round(drag.h + dy)); if (main) { drag.o.max = 0; if (!rq) rq = requestAnimationFrame(() => { rq = 0; render(); drag && (drag.el = document.querySelector('[data-win="main"]')); }); } else { drag.el.style.width = drag.o.w + 'px'; drag.el.style.height = drag.o.h + 'px'; } }
});
document.addEventListener('pointerup', () => { if (drag && drag.mode === 'size') render(); drag = null; });

/* drag photos and files out to the desktop, or files onto the phone */
document.addEventListener('dragstart', e => {
  const p = e.target.closest('[data-drag]'), f = e.target.closest('[data-dragf]');
  if (p) e.dataTransfer.setData('text/plain', 'p:' + p.dataset.drag);
  else if (f) e.dataTransfer.setData('text/plain', 'f:' + f.dataset.dragf);
});
document.addEventListener('dragover', e => {
  const onDesk = e.target.closest('#desk') && !e.target.closest('.w'), onDrop = e.target.closest('[data-drop]');
  if (onDesk || onDrop) { e.preventDefault(); if (onDesk && !S.dragOver) { S.dragOver = true; const d = $('#desk'); if (!d.querySelector('.dropzone-hint') && dims()[2] === 'win') d.insertAdjacentHTML('beforeend', '<div class="dropzone-hint">Drop to save on the desktop</div>'); } }
});
document.addEventListener('dragleave', e => { if (e.target.id === 'desk') { S.dragOver = false; const h = document.querySelector('.dropzone-hint'); if (h) h.remove(); } });
document.addEventListener('drop', e => {
  const v = e.dataTransfer.getData('text/plain') || '', onDrop = e.target.closest('[data-drop]'), onDesk = e.target.closest('#desk') && !e.target.closest('.w');
  S.dragOver = false;
  if (!onDesk && !onDrop) { render(); return; }
  e.preventDefault();
  const files = e.dataTransfer.files;
  if (onDrop) { const n = files.length || 1; toast(`Sending ${n} file${n > 1 ? 's' : ''} to ${esc(cur().n)} › ${esc(S.path[S.path.length - 1])}…`); }
  else if (v.startsWith('p:')) { const i = +v.slice(2); const ids = S.sel.has(i) ? [...S.sel] : [i]; ids.slice(0, 6).forEach(x => S.desktopFiles.push({n: pname(x), i: x})); toast(`Saved ${ids.length} to the desktop. The ${ids.length > 1 ? 'originals stay' : 'original stays'} on the phone.`); }
  else if (v.startsWith('f:')) { S.desktopFiles.push({n: v.slice(2)}); toast(`Copied ${esc(v.slice(2))} to the desktop`); }
  else if (files.length) toast(`That’s a file from your computer. Drop it on Files › “Drop here” to send it to the phone.`);
  render();
});

render();
}
