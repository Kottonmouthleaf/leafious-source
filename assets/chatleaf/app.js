/* Chatleaf — one chat for Kick, TikTok, YouTube & Twitch.
   Chatleaf's own engine connects straight to each platform; this page shows and controls it.
   Everything stays local: settings, viewer notes and history live in this browser's localStorage. */
(() => {
'use strict';

/* ================= constants ================= */
const PLATFORMS = ['kick', 'tiktok', 'youtube', 'twitch', 'velora'];
const P = {
  kick:    { label: 'Kick',    color: 'var(--kick)',
             icon: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M3 3h6v5h2V6h2V4h2V3h6v6h-2v2h-2v2h2v2h2v6h-6v-1h-2v-2h-2v-2H9v5H3z"/></svg>' },
  tiktok:  { label: 'TikTok',  color: 'var(--tiktok)',
             icon: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M16.6 2h-3.4v13.3a2.9 2.9 0 1 1-2.1-2.8V9a6.4 6.4 0 1 0 5.5 6.3V8.6a8 8 0 0 0 4.7 1.5V6.7A4.7 4.7 0 0 1 16.6 2z"/></svg>' },
  youtube: { label: 'YouTube', color: 'var(--youtube)',
             icon: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M23 7.2a3 3 0 0 0-2.1-2.1C19 4.6 12 4.6 12 4.6s-7 0-8.9.5A3 3 0 0 0 1 7.2 31 31 0 0 0 .5 12a31 31 0 0 0 .5 4.8 3 3 0 0 0 2.1 2.1c1.9.5 8.9.5 8.9.5s7 0 8.9-.5a3 3 0 0 0 2.1-2.1 31 31 0 0 0 .5-4.8 31 31 0 0 0-.5-4.8zM9.7 15.1V8.9l5.8 3.1z"/></svg>' },
  twitch:  { label: 'Twitch',  color: 'var(--twitch)',
             icon: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M4.3 2 3 5.4v14h4.7V22h2.6l2.6-2.6h3.9l5.2-5.2V2zm16 11.3-3 3h-4.7l-2.6 2.6v-2.6h-4V3.8h14.3zM17.4 7v5.2h-1.8V7zm-4.8 0v5.2h-1.8V7z"/></svg>' },
  velora:  { label: 'Velora',  color: 'var(--velora)',
             icon: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M2.5 4h4.6L12 15.2 16.9 4h4.6l-7.3 16h-4.4z"/></svg>' },
};
const ICON = {
  cast: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8"/></svg>',
  reply: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 14 4 9l5-5"/><path d="M4 9h10a6 6 0 0 1 6 6v5"/></svg>',
  pin: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 17v5M5 17h14l-2-4V5h1V3H6v2h1v8z"/></svg>',
  copy: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v1"/></svg>',
  trash: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/></svg>',
  close: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg>',
  gift: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M20 12v9H4v-9M2 7h20v5H2zM12 21V7"/></svg>',
};
const LENSES = [['all', 'Everything'], ['questions', 'Questions'], ['first', 'New faces'], ['regulars', 'Regulars'], ['mods', 'Mods & subs'], ['pinned', 'Pinned'], ['mentions', '@ Me']];
const MAX_MSGS = 600;
const LS = 'chatleaf:';
const $ = (s, r = document) => r.querySelector(s);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const now = () => Date.now();
const fmtTime = (t) => new Date(t).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
const uid = () => Math.random().toString(36).slice(2, 10);
const load = (k, d) => { try { const v = JSON.parse(localStorage.getItem(LS + k)); return v ?? d; } catch { return d; } };
const save = (k, v) => localStorage.setItem(LS + k, JSON.stringify(v));
const num = (v) => { const n = parseFloat(String(v ?? '').replace(/[^0-9.]/g, '')); return isNaN(n) ? 0 : n; };
function debounce(fn, ms) { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; }

/* ================= state ================= */
const settings = Object.assign({
  myNames: '', keywords: '', fontSize: 14, pfLabels: true, compact: false, avatars: true, timestamps: true, theme: 'night',
  overlaySeconds: 12, welcomed: false,
  targets: { kick: true, tiktok: false, youtube: true, twitch: true, velora: true },
}, load('settings', {}));
const saveSettings = () => save('settings', settings);
const people = load('people', {});
const savePeople = debounce(() => save('people', people), 800);

const session = {
  start: now(), msgs: [], events: [], ids: new Set(),
  viewers: Object.fromEntries(PLATFORMS.map((p) => [p, { now: 0, peak: 0, seen: false }])),
  totalPeak: 0, perUser: {}, sent: [], onStream: null, history: [],
};
const ui = { pf: 'all', lens: 'all', q: '', paused: false, pending: 0 };

/* ================= overlay bus ================= */
const bc = 'BroadcastChannel' in window ? new BroadcastChannel('chatleaf') : null;
function bus(payload) {
  payload.nonce = uid(); payload.t = now();
  bc?.postMessage(payload);
  try { localStorage.setItem(LS + 'bus', JSON.stringify(payload)); } catch {}
  // Inside the Chatleaf app (or any http:// copy) the local server relays to overlays in OBS
  if (location.protocol.startsWith('http')) fetch('/bus', { method: 'POST', body: JSON.stringify(payload), keepalive: true }).catch(() => {});
}

/* ================= helpers ================= */
const keyOf = (m) => `${m.platform}:${(m.user.id || m.user.name || '').toString().toLowerCase()}`;
const myNames = () => settings.myNames.split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
const keywords = () => settings.keywords.split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
function hue(name) { let h = 0; for (const c of name || '?') h = (h * 31 + c.charCodeAt(0)) >>> 0; return h % 360; }
const avatarBg = (name) => `hsl(${hue(name)} 55% 58%)`;
function nameColor(name, given) {
  // Twitch users pick a color; keep it but make sure it reads on both themes
  if (given && /^#[0-9a-f]{6}$/i.test(given)) return `color-mix(in srgb, ${given} 70%, var(--ink))`;
  return `hsl(${hue(name)} 50% var(--nl, 38%))`;
}
function toast(text, err) {
  const el = document.createElement('div'); el.className = 'toast' + (err ? ' err' : ''); el.textContent = text;
  $('#toasts').append(el); setTimeout(() => el.remove(), err ? 5500 : 2600);
}
function copy(text) {
  (navigator.clipboard?.writeText(text) ?? Promise.reject()).then(() => toast('Copied'))
    .catch(() => { const t = document.createElement('textarea'); t.value = text; document.body.append(t); t.select(); document.execCommand('copy'); t.remove(); toast('Copied'); });
}
const total = () => PLATFORMS.reduce((s, p) => s + session.viewers[p].now, 0);

/* ================= ingest ================= */
function addChat(m) {
  m.id = m.id || uid(); m.ts = m.ts || now();
  if (session.ids.has(m.platform + m.id)) return;
  session.ids.add(m.platform + m.id);
  const lname = (m.user.name || '').toLowerCase();
  // each platform echoes your own message back — swallow those so it shows once
  if (!m.self && (myNames().includes(lname) || m.user.owner)) {
    const i = session.sent.findIndex((s) => s.text.trim() === m.text.trim() && now() - s.t < 20000 && s.platforms.includes(m.platform));
    if (i > -1) { session.sent[i].platforms = session.sent[i].platforms.filter((p) => p !== m.platform); return; }
  }
  const k = keyOf(m);
  const pu = session.perUser[k] ||= { count: 0, first: m.ts, msgs: [] };
  pu.count++; pu.msgs.push({ t: m.ts, text: m.text }); if (pu.msgs.length > 30) pu.msgs.shift();
  if (!m.self) {
    const per = people[k] ||= { name: m.user.name, platform: m.platform, notes: '', regular: false, total: 0, firstEver: m.ts };
    per.name = m.user.name; per.total++; savePeople();
    m.firstEver = !m.user.owner && (m.firstEver || per.total === 1);
  }
  const lt = m.text.toLowerCase();
  m.mention = myNames().some((n) => lt.includes(n));
  m.hl = m.mention || keywords().some((w) => lt.includes(w));
  m.question = /\?\s*$|^(how|what|why|when|where|who|which|do|does|is|are|can|will)\b/i.test(m.text.trim());
  session.msgs.push(m);
  if (session.msgs.length > MAX_MSGS) { const old = session.msgs.shift(); $(`#m-${CSS.escape(old.id)}`)?.remove(); }
  bus({ kind: 'feed', msg: slim(m) });
  if (matches(m)) {
    appendNode(msgEl(m, $('#feed').lastElementChild));
    if (ui.paused) { ui.pending++; updatePaused(); } else scrollBottom();
  }
}
function addEvent(e) {
  e.id = e.id || uid(); e.ts = e.ts || now();
  if (session.ids.has('ev' + e.platform + e.id)) return;
  session.ids.add('ev' + e.platform + e.id);
  session.events.push(e);
  if (e.big) { bus({ kind: 'event', ev: e }); renderRibbon(e.id); }
  if (e.big && (ui.pf === 'all' || ui.pf === e.platform) && ui.lens === 'all' && !ui.q) { appendNode(ticketEl(e)); if (!ui.paused) scrollBottom(); }
  const act = $('#actList'); if (act) { act.querySelector('.blank')?.remove(); act.prepend(ticketEl(e)); }
}
function setViewers(platform, n) {
  n = Math.max(0, Math.round(num(n)));
  const v = session.viewers[platform]; v.now = n; v.seen = true; v.peak = Math.max(v.peak, n);
  session.totalPeak = Math.max(session.totalPeak, total());
  renderPulse(); renderRail();
  bus({ kind: 'viewers', total: total() });
}
const slim = (m) => ({ id: m.id, platform: m.platform, name: m.user.name, bg: avatarBg(m.user.name), avatar: m.user.avatar, text: m.text, ts: m.ts });

/* ================= rendering ================= */
function matches(m) {
  if (ui.pf !== 'all' && m.platform !== ui.pf && !(m.self && m.sentTo.includes(ui.pf))) return false;
  if (ui.q) { const q = ui.q.toLowerCase(); if (!m.text.toLowerCase().includes(q) && !m.user.name.toLowerCase().includes(q)) return false; }
  const per = people[keyOf(m)];
  switch (ui.lens) {
    case 'questions': return m.question;
    case 'first': return m.firstEver;
    case 'regulars': return !!per?.regular;
    case 'mods': return m.user.mod || m.user.sub || m.user.vip;
    case 'pinned': return m.pinned;
    case 'mentions': return m.mention;
  }
  return true;
}
function avatarHtml(m, pf) {
  return `<div class="ava" data-brand="${pf}" style="--uc:${m.self ? 'var(--iris)' : avatarBg(m.user.name)};--pc:${P[pf].color}">` +
    (m.user.avatar ? `<img src="${esc(m.user.avatar)}" alt="" loading="lazy" referrerpolicy="no-referrer">` : esc((m.user.name || '?')[0].toUpperCase())) +
    `<span class="pb">${P[pf].icon}</span></div>`;
}
function msgEl(m, prev) {
  const el = document.createElement('div');
  const per = people[keyOf(m)];
  const k = m.self ? 'self' : keyOf(m);
  const cont = prev && prev.dataset.key === k && m.ts - +prev.dataset.ts < 90000 && !prev.classList.contains('tix');
  el.className = 'msg' + (cont ? ' cont' : '') + (m.firstEver ? ' first' : '') + (m.hl ? ' hl' : '') + (m.pinned ? ' pinned' : '') +
    (m.self ? ' self' : '') + (m.deleted ? ' deleted' : '') + (session.onStream === m.id ? ' onair' : '');
  el.id = 'm-' + m.id; el.dataset.id = m.id; el.dataset.key = k; el.dataset.ts = m.ts;
  const pf = m.self ? m.sentTo[0] : m.platform;
  if (!m.self) { el.dataset.brand = m.platform; el.style.setProperty('--pc', P[m.platform].color); }
  const tags = [
    m.user.owner && '<span class="tag t-host">you</span>',
    m.user.mod && '<span class="tag t-mod">mod</span>',
    m.user.vip && '<span class="tag t-vip">vip</span>',
    m.user.sub && `<span class="tag t-sub">${m.user.subMonths ? m.user.subMonths + ' mo' : 'sub'}</span>`,
    per?.regular && '<span class="tag t-reg">regular</span>',
    m.firstEver && '<span class="tag t-new">new here</span>',
  ].filter(Boolean).join('');
  el.innerHTML = avatarHtml(m, pf) +
    `<div class="mbody"><div class="mhead"><span class="name" data-act="user" style="color:${m.self ? 'var(--ink)' : nameColor(m.user.name, m.user.color)}">${esc(m.user.name)}</span>${m.self ? '' : `<span class="ptag" data-brand="${m.platform}">${P[m.platform].icon}${P[m.platform].label}</span>`}${tags}<time>${fmtTime(m.ts)}</time></div>` +
    `<div class="text">${esc(m.text).replace(/(https?:\/\/[^\s]+)/g, '<u>$1</u>')}</div>` +
    (m.self ? `<div class="via">sent to ${m.sentTo.map((p) => `<span data-brand="${p}" style="--pc:${P[p].color}" title="${P[p].label}">${P[p].icon}</span>`).join('')}</div>` : '') + '</div>' +
    (m.self ? '' : `<div class="tools">
      <button class="cast" data-act="show" title="Put on stream (or double-click the message)">${ICON.cast}${session.onStream === m.id ? 'Take off' : 'On stream'}</button>
      <button data-act="reply" title="Reply">${ICON.reply}</button>
      <button data-act="pin" title="Pin">${ICON.pin}</button>
      <button data-act="copy" title="Copy text">${ICON.copy}</button>
      <button data-act="del" title="Delete on ${P[m.platform].label}">${ICON.trash}</button></div>`);
  return el;
}
function ticketEl(e) {
  const el = document.createElement('div');
  el.className = 'tix' + (e.big ? '' : ' small'); el.dataset.brand = e.platform; el.style.setProperty('--pc', P[e.platform].color);
  el.innerHTML = `<div class="stub">${P[e.platform].icon}${e.big ? `<small>${P[e.platform].label}</small>` : ''}${e.big && e.amount ? `<b>${esc(e.amount)}</b>` : ''}</div>
    <div class="tb"><span class="who">${esc(e.user || 'Someone')}</span> ${esc(e.label)}${!e.big && e.amount ? ' · ' + esc(e.amount) : ''}
    ${e.text ? `<div class="note">“${esc(e.text)}”</div>` : ''}<time>${fmtTime(e.ts)} · ${P[e.platform].label}</time></div>`;
  return el;
}
function appendNode(node) { const f = $('#feed'); f.querySelector('.blank')?.remove(); f.append(node); }
function blankHtml(text) {
  return `<div class="blank"><div class="orbs">${PLATFORMS.map((p) => `<span data-brand="${p}" style="--pc:${P[p].color}">${P[p].icon}</span>`).join('')}</div>${text}</div>`;
}
function renderFeed() {
  const feed = $('#feed'); feed.innerHTML = '';
  const evs = ui.lens === 'all' && !ui.q ? session.events.filter((e) => e.big && (ui.pf === 'all' || ui.pf === e.platform)) : [];
  const items = [...session.msgs.filter(matches).map((m) => ({ t: m.ts, m })), ...evs.map((e) => ({ t: e.ts, e }))].sort((a, b) => a.t - b.t).slice(-400);
  let prev = null;
  for (const it of items) { const n = it.m ? msgEl(it.m, prev) : ticketEl(it.e); feed.append(n); prev = n; }
  if (!items.length) feed.innerHTML = session.msgs.length ? blankHtml('Nothing here with this filter.') :
    blankHtml(`<div><b>Your chats will flow in here.</b><br>Hook up your platforms, or take it for a spin with fake chat.</div>
      <div class="row"><button class="btn pri" data-open="conn">Connect platforms</button><button class="btn" data-open="demo">Try the demo</button></div>`);
  scrollBottom(true);
}
function scrollBottom(force) { const f = $('#feed'); if (force || !ui.paused) f.scrollTop = f.scrollHeight; }
function renderPulse() {
  $('#total').textContent = total().toLocaleString();
  $('#peak').textContent = `watching · peak ${session.totalPeak.toLocaleString()}`;
  const h = session.history; if (h.length < 2) { $('#spark').innerHTML = ''; return; }
  const max = Math.max(...h, 1), min = Math.min(...h), span = Math.max(max - min, 1);
  const pts = h.map((v, i) => [i / (h.length - 1) * 84, 27 - ((v - min) / span) * 24]);
  const d = pts.map((p, i) => (i ? 'L' : 'M') + p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join('');
  $('#spark').innerHTML = `<path class="a" d="${d}L84 30L0 30Z"/><path class="l" d="${d}"/>`;
}
function renderRail() {
  const st = conn.status();
  $('#rail').innerHTML = `<button class="pbtn all ${ui.pf === 'all' ? 'sel' : ''}" data-pf="all" title="All platforms"><span class="disc">ALL</span><span class="vc">${session.msgs.length}</span></button><hr>` +
    PLATFORMS.map((p) => {
      const v = session.viewers[p];
      return `<button class="pbtn ${st[p]} ${ui.pf === p ? 'sel' : ''}" data-pf="${p}" data-brand="${p}" style="--pc:${P[p].color}" title="${P[p].label} — ${st[p] === 'on' ? 'connected' : st[p] === 'warn' ? 'waiting for the platform' : 'not connected'}${v.seen ? ` · peak ${v.peak}` : ''}">
        <span class="disc">${P[p].icon}</span><span class="vc">${v.seen ? v.now.toLocaleString() : '—'}</span></button>`;
    }).join('');
}
const renderConn = () => { renderRail(); PLATFORMS.forEach(updateCard); };
function renderLenses() {
  $('#lenses').innerHTML = LENSES.map(([k, l]) => `<button class="ln ${ui.lens === k ? 'on' : ''}" data-lens="${k}">${l}</button>`).join('');
}
function renderRibbon(freshId) {
  const big = session.events.filter((e) => e.big).slice(-14).reverse();
  $('#ribbon').innerHTML = `<span class="lead">Support</span>` + (big.length ? big.map((e) =>
    `<button class="rib ${e.id === freshId ? 'fresh' : ''}" data-brand="${e.platform}" style="--pc:${P[e.platform].color}" data-open="activity" title="${esc(e.user + ' ' + e.label)}"><span class="ic">${P[e.platform].icon}</span><b>${esc(e.user)}</b>${e.amount ? `<span class="amt">${esc(e.amount)}</span>` : esc(e.label)}</button>`).join('')
    : '<span class="empty-rib">Gifts, subs, raids and Super Chats from every platform line up here.</span>');
  if (freshId) setTimeout(() => $('#ribbon .rib.fresh')?.classList.remove('fresh'), 4000);
}
const canSendTo = (p) => p !== 'tiktok';
function renderTargets() {
  $('#tg').innerHTML = PLATFORMS.map((p) => `<button class="tgb ${settings.targets[p] && canSendTo(p) ? 'on' : ''}" data-target="${p}" data-brand="${p}" style="--pc:${P[p].color}" title="${canSendTo(p) ? 'Send to ' + P[p].label : ''}" ${canSendTo(p) ? '' : 'disabled'}>${P[p].icon}</button>`).join('');
  const on = PLATFORMS.filter((p) => settings.targets[p] && canSendTo(p));
  $('#say').placeholder = on.length ? (on.length === 3 ? 'Say something to everyone…' : `Say something on ${on.map((p) => P[p].label).join(' & ')}…`) : 'Tap a circle to choose where this goes';
}
function updatePaused() {
  const b = $('#paused');
  b.classList.toggle('hidden', !ui.paused);
  b.querySelector('span').textContent = ui.pending ? `Holding still · ${ui.pending} new` : 'Holding still while you read';
}
function applyLook() {
  document.documentElement.style.setProperty('--fs', settings.fontSize + 'px');
  document.body.classList.toggle('compact', settings.compact);
  document.body.classList.toggle('noav', !settings.avatars);
  document.body.classList.toggle('nots', !settings.timestamps);
  document.body.classList.toggle('nopl', !settings.pfLabels);
  document.body.classList.toggle('night', settings.theme === 'night');
  document.documentElement.style.setProperty('--nl', settings.theme === 'night' ? '72%' : '38%');
}

/* ================= actions ================= */
const findMsg = (id) => session.msgs.find((m) => m.id === id);
function refreshMsg(m) { const el = $(`#m-${CSS.escape(m.id)}`); if (el) el.replaceWith(msgEl(m, el.previousElementSibling)); }
function showOnStream(m) {
  if (session.onStream === m.id) { clearOverlay(); return; }
  const prev = session.onStream && findMsg(session.onStream);
  session.onStream = m.id; if (prev) refreshMsg(prev); refreshMsg(m);
  bus({ kind: 'show', msg: slim(m), seconds: settings.overlaySeconds });
  toast(`On stream: ${m.user.name}`);
  clearTimeout(showOnStream.t);
  if (settings.overlaySeconds > 0) showOnStream.t = setTimeout(clearOverlay, settings.overlaySeconds * 1000);
}
function clearOverlay() {
  const prev = session.onStream && findMsg(session.onStream);
  session.onStream = null; if (prev) refreshMsg(prev);
  bus({ kind: 'clear' });
}
function send() {
  const input = $('#say'); const text = input.value.trim(); if (!text) return;
  const targets = PLATFORMS.filter((p) => settings.targets[p] && canSendTo(p));
  if (!targets.length) { toast('Tap a platform circle first', true); return; }
  const connected = targets.filter((p) => demo.on || conn.st[p].state !== 'off');
  if (!connected.length) { toast('Connect a platform first — Leafious → Settings → Accounts & connections', true); return; }
  const live = connected.filter((p) => conn.canSend(p)), offline = connected.filter((p) => !conn.canSend(p));
  session.sent.push({ text, t: now(), platforms: [...live] });
  for (const p of live) conn.sendMessage(p, text);
  addChat({ self: true, platform: connected[0], sentTo: connected, user: { name: settings.myNames.split(',')[0].trim() || 'You', owner: true }, text });
  if (offline.length && !demo.on) toast(`Shown here only — sign in to ${offline.map((p) => P[p].label).join(' & ')} under Connections to send there`, true);
  input.value = '';
}
function modAction(m, action, duration) {
  if (demo.on) { toast(`Demo · ${action}${duration ? ' ' + duration + 's' : ''} → ${m.user.name}`); return; }
  conn.mod({ platform: m.platform, action, duration, userId: m.user.id, userName: m.user.name, messageId: m.id });
}
function mention(m) {
  if (m.platform !== 'tiktok') for (const p of PLATFORMS) settings.targets[p] = p === m.platform;
  saveSettings(); renderTargets();
  const i = $('#say'); i.value = `@${m.user.handle || m.user.name} `; i.focus();
}

/* ================= drawers ================= */
function drawer(titleHtml, html, onMount) {
  const root = $('#drawerRoot');
  root.innerHTML = `<div class="scrim"></div><aside class="drawer"><header><h2>${titleHtml}</h2><button class="hb x" title="Close">${ICON.close}</button></header><div class="dc">${html}</div></aside>`;
  const close = () => { root.innerHTML = ''; };
  root.querySelector('.x').onclick = close; root.querySelector('.scrim').onclick = close;
  onMount?.(root.querySelector('.dc'), close);
}
function viewerDrawer(m) {
  const k = keyOf(m);
  const per = people[k] ||= { name: m.user.name, platform: m.platform, notes: '', regular: false, total: 0, firstEver: m.ts };
  const pu = session.perUser[k] || { count: 0, msgs: [] };
  const canMod = m.platform !== 'tiktok';
  const days = Math.max(0, Math.floor((now() - per.firstEver) / 86400000));
  drawer('Viewer', `
    <div class="vtop">${avatarHtml(m, m.platform)}<div><div class="nm">${esc(m.user.name)}</div>
      <div class="muted">${P[m.platform].label} · ${[m.user.mod && 'moderator', m.user.vip && 'VIP', m.user.sub && 'subscriber'].filter(Boolean).join(', ') || 'viewer'}</div></div></div>
    <div class="stats3"><div><b>${pu.count}</b><span>today</span></div><div><b>${per.total}</b><span>all time</span></div><div><b>${days ? days + 'd' : 'new'}</b><span>known for</span></div></div>
    <div class="card"><h3>Notes <span class="muted" style="font-weight:400;margin-left:auto;font-size:11px">private to you</span></h3>
      <textarea class="notes" id="vNotes" rows="3" style="margin-top:8px" placeholder="Anything worth remembering — their dog's name, their main game, inside jokes…">${esc(per.notes)}</textarea>
      <div class="opt" style="margin-top:6px">Treat as a regular <input type="checkbox" id="vReg" ${per.regular ? 'checked' : ''}></div></div>
    <div class="card"><h3>Said today</h3><div class="history">${pu.msgs.slice().reverse().map((x) => `<div><time>${fmtTime(x.t)}</time>${esc(x.text)}</div>`).join('') || '<div class="muted">Nothing yet</div>'}</div></div>
    ${canMod ? `<div class="card"><h3>Moderate on ${P[m.platform].label}</h3>
      <div class="muted" style="margin-top:6px">Time out for</div>
      <div class="modgrid"><button class="btn sm" data-to="60">1 min</button><button class="btn sm" data-to="600">10 min</button><button class="btn sm" data-to="3600">1 hour</button><button class="btn sm" data-to="86400">1 day</button></div>
      <div class="row" style="margin-top:8px"><button class="btn sm warn" id="vBan">Ban</button><button class="btn sm" id="vUnban">Unban</button></div></div>`
      : '<p class="muted">TikTok only allows moderation inside the TikTok LIVE app.</p>'}
    <div class="row"><button class="btn pri" id="vMention">Reply to ${esc(m.user.name)}</button><button class="btn" id="vOnly">Only their messages</button></div>`,
  (c, close) => {
    c.querySelector('#vNotes').oninput = (e) => { per.notes = e.target.value; savePeople(); };
    c.querySelector('#vReg').onchange = (e) => { per.regular = e.target.checked; savePeople(); renderFeed(); };
    c.querySelectorAll('[data-to]').forEach((b) => b.onclick = () => modAction(m, 'timeout', +b.dataset.to));
    c.querySelector('#vBan')?.addEventListener('click', () => { if (confirm(`Ban ${m.user.name} on ${P[m.platform].label}?`)) modAction(m, 'ban'); });
    c.querySelector('#vUnban')?.addEventListener('click', () => modAction(m, 'unban'));
    c.querySelector('#vMention').onclick = () => { close(); mention(m); };
    c.querySelector('#vOnly').onclick = () => { ui.q = m.user.name; $('#q').value = m.user.name; renderFeed(); close(); };
  });
}
function activityDrawer() {
  drawer(`${ICON.gift.replace('<svg', '<svg width="20" height="20"')} Support & activity`, `
    <div class="muted" style="margin-bottom:10px">${session.events.filter((e) => e.big).length} gifts, subs & raids · ${session.events.filter((e) => !e.big).length} follows & shares this stream</div>
    <div id="actList"></div>`, (c) => {
    const list = c.querySelector('#actList');
    for (const e of [...session.events].reverse()) list.append(ticketEl(e));
    if (!session.events.length) list.innerHTML = '<div class="blank">Nothing yet — it will show up here the moment it happens.</div>';
  });
}

/* ---------- recap ---------- */
function buildRecap(discord) {
  const B = (s) => discord ? `**${s}**` : s;
  const start = new Date(session.start), end = new Date();
  const mins = Math.round((end - start) / 60000);
  const dur = mins >= 60 ? `${Math.floor(mins / 60)}h ${mins % 60}m` : `${mins}m`;
  const groups = { support: [], members: [], raids: [], follows: [] };
  for (const e of session.events) groups[e.group || 'support']?.push(e);
  const chatters = Object.entries(session.perUser).filter(([k]) => people[k])
    .map(([k, v]) => ({ name: people[k].name, pf: k.split(':')[0], n: v.count })).sort((a, b) => b.n - a.n);
  const perPf = PLATFORMS.map((p) => [p, session.msgs.filter((m) => m.platform === p && !m.self).length]).filter(([, n]) => n);
  const firsts = [...new Set(session.msgs.filter((m) => m.firstEver).map((m) => m.user.name))];
  const L = [];
  L.push(`🍃 ${B('Stream recap')} — ${start.toLocaleDateString([], { weekday: 'long', month: 'short', day: 'numeric' })}, ${fmtTime(start)}–${fmtTime(end)} (${dur})`, '');
  L.push(`${B('Peak audience:')} ${session.totalPeak.toLocaleString()}${PLATFORMS.some((p) => session.viewers[p].seen) ? ' (' + PLATFORMS.filter((p) => session.viewers[p].seen).map((p) => `${P[p].label} ${session.viewers[p].peak}`).join(' · ') + ')' : ''}`);
  L.push(`${B('Chat:')} ${perPf.reduce((s, [, n]) => s + n, 0)} messages from ${chatters.length} people${perPf.length ? ' (' + perPf.map(([p, n]) => `${P[p].label} ${n}`).join(' · ') + ')' : ''}`, '');
  const sec = (title, list) => { if (!list.length) return; L.push(`${B(title)}`); for (const e of list.slice(0, 25)) L.push(`  ${e.user} on ${P[e.platform].label} — ${e.recap || e.label}${e.amount ? ', ' + e.amount : ''}`); if (list.length > 25) L.push(`  + ${list.length - 25} more`); L.push(''); };
  sec('Thank you for the support 💜', groups.support);
  sec('New & returning members', groups.members);
  sec('Raids', groups.raids);
  if (groups.follows.length) L.push(`${B('New followers:')} ${groups.follows.length}`, '');
  if (chatters.length) { L.push(B('Loudest in chat')); chatters.slice(0, 5).forEach((c, i) => L.push(`  ${['🥇', '🥈', '🥉', '4.', '5.'][i]} ${c.name} (${P[c.pf].label}, ${c.n})`)); L.push(''); }
  if (firsts.length) L.push(`${B('Said hi for the first time:')} ${firsts.slice(0, 30).join(', ')}`);
  return L.join('\n').trim();
}
function recapDrawer() {
  drawer('Stream recap', `<div class="card"><p style="margin:0">Everything since ${fmtTime(session.start)} — ready to paste into Discord.</p>
    <pre class="recap">${esc(buildRecap(true))}</pre>
    <div class="row" style="margin-top:10px"><button class="btn pri" id="rD">Copy for Discord</button><button class="btn" id="rP">Copy as text</button><button class="btn" id="rF">Save file</button></div></div>
    <div class="card"><h3>Start fresh</h3><p>Clears today's chat, support and peaks. Your notes on viewers stay.</p><div class="row" style="margin-top:8px"><button class="btn warn" id="rN">New session</button></div></div>`,
  (c, close) => {
    c.querySelector('#rD').onclick = () => copy(buildRecap(true));
    c.querySelector('#rP').onclick = () => copy(buildRecap(false));
    c.querySelector('#rF').onclick = () => { const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([buildRecap(false)], { type: 'text/plain' })); a.download = `chatleaf-recap-${new Date().toISOString().slice(0, 10)}.txt`; a.click(); };
    c.querySelector('#rN').onclick = () => { if (confirm('Start a new session?')) { resetSession(); close(); } };
  });
}
function resetSession() {
  Object.assign(session, { start: now(), msgs: [], events: [], ids: new Set(), perUser: {}, sent: [], totalPeak: 0, onStream: null, history: [] });
  for (const p of PLATFORMS) session.viewers[p] = { now: 0, peak: 0, seen: session.viewers[p].seen };
  renderAll();
}

/* ---------- connections ---------- */
const pageBase = () => location.href.replace(/[^/]*([?#].*)?$/, '');
const STATE_BADGE = { live: '<span class="state ok">Live</span>', connecting: '<span class="state">Connecting…</span>', waiting: '<span class="state warn">Waiting</span>', error: '<span class="state warn">Problem</span>', off: '<span class="state">Off</span>' };
const ABOUT = {
  twitch: 'Type your Twitch channel name. Chat, cheers, subs and raids come straight from Twitch — no login needed to read.',
  youtube: 'Type your YouTube @handle (or paste a stream link). Chatleaf finds your live stream by itself, even if you go live later.',
  velora: 'Type your Velora username. Chat comes straight from Velora — no login needed to read.',
  kick: 'Type your Kick channel name. Chat, subs, gifted subs and Kicks come straight from Kick — no login needed to read.',
  tiktok: 'Type your TikTok @username. Leafious reads chat and gifts from your LIVE page. TikTok doesn\'t let apps post into LIVE chat, so replies go to your other platforms.',
};
const PLACEHOLDER = { twitch: 'your Twitch channel', youtube: '@yourhandle', kick: 'your Kick channel', tiktok: '@yourtiktok', velora: 'your Velora name' };
function cardPieces(p) {
  const s = conn.st[p];
  const detail = s.detail ? `<p class="pdetail">${esc(s.detail)}</p>` : '';
  let sign = '';
  if (p === 'tiktok') {
    sign = `<p class="muted" style="margin-top:6px">TikTok uses your Leafious sign-in (Leafious → Home → Sign in with TikTok). TikTok doesn't let apps post into LIVE chat, so TikTok is read-only.</p>`;
  } else if (s.account) {
    sign = `<div class="opt" style="margin-top:8px"><span>Signed in as <b>${esc(s.account)}</b> — sending &amp; mod buttons on</span><button class="btn sm" data-logout="${p}">Sign out</button></div>`;
  } else if (s.canLogin) {
    sign = `<div class="opt" style="margin-top:8px"><span>Sign in to send messages and use mod buttons</span><button class="btn sm pri" data-login="${p}">Sign in</button></div><div class="logincode" id="code-${p}"></div>`;
  } else {
    sign = `<p class="muted" style="margin-top:8px">Reading works now. Sending &amp; mod buttons from here are coming in a Leafious update.</p>`;
  }
  return { badge: STATE_BADGE[s.state] || STATE_BADGE.off, detail, sign: '' };
}
function connButtons(p) { return ''; }
function connCards() {
  return `<div class="card"><h3>Connect &amp; sign in</h3>
      <p>All your accounts live in one place: <b>Leafious → Settings → Accounts &amp; connections</b>. Sign in to TikTok and add your Twitch, YouTube, Kick and Velora channels there; ChatLeaf picks them up right away.</p>
      <div class="row" style="margin-top:10px"><button class="btn pri" data-ldsettings="1">Open Leafious settings</button></div></div>` +
    PLATFORMS.map((p) => {
      const s = conn.st[p], parts = cardPieces(p);
      return `<div class="card" data-pcard="${p}"><h3><span class="chipicons"><span data-brand="${p}" style="--pc:${P[p].color}">${P[p].icon}</span></span> ${P[p].label} <span class="pbadge">${parts.badge}</span></h3>
      <p>${s.channel ? 'Channel: <b>' + esc(s.channel) + '</b>' : 'Not set up yet.'}${s.account ? ' · signed in as <b>' + esc(s.account) + '</b>' : ''}</p><div class="pdet">${parts.detail}</div>
      <span class="pbtns"></span><div class="psign"></div></div>`;
    }).join('');
}
// update a card in place so typing in its box isn't interrupted
function updateCard(p) {
  const card = document.querySelector(`[data-pcard="${p}"]`); if (!card) return;
  const code = card.querySelector('.logincode')?.innerHTML;
  const parts = cardPieces(p);
  card.querySelector('.pbadge').innerHTML = parts.badge;
  card.querySelector('.pdet').innerHTML = parts.detail;
  card.querySelector('.psign').innerHTML = parts.sign;
  card.querySelector('.pbtns').innerHTML = connButtons(p);
  if (code && card.querySelector('.logincode') && !conn.st[p].account) card.querySelector('.logincode').innerHTML = code;
}
function connDrawer() {
  const link = (label, url) => `<div class="f"><label>${label}</label><div class="copyline"><input readonly value="${esc(url)}"><button class="btn sm" data-copy="${esc(url)}">Copy</button></div></div>`;
  drawer('Connections & settings', `
    ${settings.welcomed ? '' : `<div class="welcome"><h3>Welcome to Chatleaf in Leafious 🍀</h3><p>Connect your platforms in Leafious → Settings → Accounts &amp; connections — that's it, nothing else to install. Want to look around first? The demo fills the room with pretend viewers.</p><button class="btn" data-open="demo">Start the demo</button></div>`}
    <div id="connCards">${connCards()}</div>
    <div class="card"><h3>On-stream overlays</h3>
      <p>Add as a Browser source — OBS: Sources → + → Browser (1920×1080). Meld Studio: Layers → + → Browser.</p>
      ${link('Spotlight — the message you put on stream', pageBase() + 'overlay.html')}
      ${link('Chat — everything, all platforms', pageBase() + 'overlay.html?mode=chat')}
      ${link('Support — gifts, subs, raids', pageBase() + 'overlay.html?mode=alerts')}
      <div class="row" style="margin-top:10px"><button class="btn pri" id="oTest">Send a test</button><button class="btn" id="oClear">Clear</button></div>
      <div class="opt" style="margin-top:8px">Spotlight disappears after <span><input id="oSecs" type="number" min="0" max="600" value="${settings.overlaySeconds}" style="width:58px" class="f"> sec</span></div>
      <p>Keep Leafious running while you stream — the overlays get their updates from it.</p></div>
    <div class="card"><h3>Use it as a dock</h3>
      <p>OBS: Docks → Custom Browser Docks → paste this link. Meld Studio: add a Browser dock. XSplit: Extensions → Add Custom Extension. Streamlabs, TikTok LIVE Studio, vMix: open it in a browser window beside your app. Leafious must be running (it can sit in the background).</p>
      ${link('Chatleaf link', location.href.split(/[?#]/)[0])}</div>
    <div class="card"><h3>About you</h3>
      <div class="f"><label>Your channel names, comma separated — so your own messages only show once and mentions stand out</label><input id="uNames" value="${esc(settings.myNames)}" placeholder="mychannel, mychannel_live"></div>
      <div class="f"><label>Words to highlight</label><input id="uKw" value="${esc(settings.keywords)}" placeholder="giveaway, collab, !discord"></div></div>
    <div class="card"><h3>Look & feel</h3>
      <div class="opt">Night mode <input type="checkbox" id="lNight" ${settings.theme === 'night' ? 'checked' : ''}></div>
      <div class="opt">Text size <input type="range" id="lFs" min="11" max="20" value="${settings.fontSize}"></div>
      <div class="opt">Tighter rows <input type="checkbox" id="lCompact" ${settings.compact ? 'checked' : ''}></div>
      <div class="opt">Avatars <input type="checkbox" id="lAv" ${settings.avatars ? 'checked' : ''}></div>
      <div class="opt">Times <input type="checkbox" id="lTs" ${settings.timestamps ? 'checked' : ''}></div>
      <div class="opt">Platform name on every message <input type="checkbox" id="lPl" ${settings.pfLabels ? 'checked' : ''}></div></div>
    <div class="card"><h3>Something not working?</h3><p>Copies each connection's status and the last few things received, so whoever helps you can see what's going on. No passwords or sign-ins included.</p>
      <div class="row" style="margin-top:8px"><button class="btn" id="bug">Copy troubleshooting info</button></div></div>`,
  (c) => {
    settings.welcomed = true; saveSettings();
    const on = (sel, ev, fn) => c.addEventListener(ev, (e) => { const t = e.target.closest(sel); if (t) fn(t, e); });
    on('[data-copy]', 'click', (t) => copy(t.dataset.copy));
    on('[data-ldsettings]', 'click', () => conn.api('open-settings').then(() => toast('Opened in Leafious — check the Leafious window')).catch((e) => toast(e.message, true)));
    const doConnect = (p) => {
      const ch = c.querySelector(`[data-chan="${p}"]`).value.trim();
      if (!ch) { toast(`Type your ${P[p].label} name first`, true); return; }
      conn.api('connect', { platform: p, channel: ch }).then(() => toast(`Connecting to ${P[p].label}…`)).catch((e) => toast(e.message, true));
      setTimeout(() => { const box = $('#connCards'); if (box) box.innerHTML = connCards(); }, 400);
    };
    on('[data-connect]', 'click', (t) => doConnect(t.dataset.connect));
    on('[data-chan]', 'keydown', (t, e) => { if (e.key === 'Enter') doConnect(t.dataset.chan); });
    on('[data-disconnect]', 'click', (t) => conn.api('disconnect', { platform: t.dataset.disconnect }).then(() => { const box = $('#connCards'); if (box) box.innerHTML = connCards(); }));
    on('[data-login]', 'click', (t) => {
      const p = t.dataset.login;
      conn.api('login', { platform: p }).then((r) => {
        const box = c.querySelector('#code-' + p);
        if (box && r.code) box.innerHTML = `<div class="card" style="margin:8px 0 0;background:var(--iris-soft)">Your browser opened <b>${esc(r.url)}</b>. Enter this code there:<div style="font:800 26px var(--round);letter-spacing:3px;margin-top:6px">${esc(r.code)}</div></div>`;
        else if (box) box.innerHTML = '<p class="muted">Finish signing in in your browser, then come back here.</p>';
      }).catch((e) => toast(e.message, true));
    });
    on('[data-logout]', 'click', (t) => conn.api('logout', { platform: t.dataset.logout }));
    on('[data-tt]', 'click', (t) => conn.api('tiktok/window', { show: t.dataset.tt === 'show' }).catch((e) => toast(e.message, true)));
    on('#oTest', 'click', () => showOnStream({ id: 'test-' + uid(), platform: 'twitch', user: { name: 'Chatleaf' }, text: 'If you can read this on stream, your overlay is working 🍃', ts: now() }));
    on('#oClear', 'click', clearOverlay);
    c.querySelector('#oSecs').onchange = (e) => { settings.overlaySeconds = Math.max(0, +e.target.value || 0); saveSettings(); };
    const text = (id, key) => c.querySelector(id).oninput = (e) => { settings[key] = e.target.value; saveSettings(); };
    text('#uNames', 'myNames'); text('#uKw', 'keywords');
    const look = (id, fn) => c.querySelector(id).oninput = (e) => { fn(e.target); saveSettings(); applyLook(); };
    look('#lNight', (t) => settings.theme = t.checked ? 'night' : 'day');
    look('#lFs', (t) => settings.fontSize = +t.value);
    look('#lCompact', (t) => settings.compact = t.checked);
    look('#lAv', (t) => settings.avatars = t.checked);
    look('#lTs', (t) => settings.timestamps = t.checked);
    look('#lPl', (t) => settings.pfLabels = t.checked);
    c.querySelector('#bug').onclick = () => copy(bugReport());
  });
}
function bugReport() {
  return ['Chatleaf troubleshooting', new Date().toISOString(), navigator.userAgent,
    ...PLATFORMS.map((p) => { const s = conn.st[p]; return `${P[p].label}: ${s.state} channel=${s.channel || '-'} signedIn=${!!s.account} viewers=${s.hasViewers ? s.viewers : '-'} ${s.detail || ''}`; }),
    `Messages: ${session.msgs.length} Events: ${session.events.length}`,
    'Last received:', ...conn.raw.slice(-10).map((r) => JSON.stringify(r).slice(0, 300))].join('\n');
}

/* ================= connections ================= */
// Chatleaf's own engine (inside the app) connects to each platform and streams everything here.
const conn = {
  st: Object.fromEntries(PLATFORMS.map((p) => [p, { platform: p, state: 'off', channel: '', canSend: false, canLogin: false }])),
  raw: [],
  status() {
    const o = {};
    for (const p of PLATFORMS) { const s = this.st[p].state; o[p] = demo.on || s === 'live' ? 'on' : s === 'off' ? 'off' : 'warn'; }
    return o;
  },
  canSend(p) { return demo.on || (p !== 'tiktok' && this.st[p].state !== 'off' && this.st[p].canSend); },
  async api(path, body) {
    const r = await fetch('/api/' + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) });
    const j = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(j.error || `Leafious answered ${r.status}`);
    return j;
  },
  sendMessage(p, text) { if (!demo.on) this.api('send', { platform: p, text }).catch((e) => toast(`${P[p].label}: ${e.message}`, true)); },
  mod(args) {
    this.api('mod', args).then(() => toast(`${args.action}${args.duration ? ' ' + args.duration + 's' : ''} → ${args.userName}`))
      .catch((e) => toast(`${P[args.platform].label}: ${e.message}`, true));
  },
  apply(s) {
    this.st[s.platform] = s;
    if (s.hasViewers) setViewers(s.platform, s.viewers);
    if (s.account) { const names = myNames(); if (!names.includes(s.account.toLowerCase())) { settings.myNames = [settings.myNames, s.account].filter(Boolean).join(', '); saveSettings(); } }
    if (s.channel && ['twitch', 'kick', 'velora'].includes(s.platform) && !myNames().includes(s.channel)) { settings.myNames = [settings.myNames, s.channel].filter(Boolean).join(', '); saveSettings(); }
    renderRail(); renderTargets(); updateCard(s.platform);
  },
  resync() { fetch('/api/state').then((r) => r.json()).then((list) => list.forEach((s) => this.apply(s))).catch(() => {}); },
  start() {
    if (!location.protocol.startsWith('http')) return;
    const es = new EventSource('/events');
    es.onopen = () => this.resync();
    es.onmessage = (e) => { let d; try { d = JSON.parse(e.data); } catch { return; } this.onEvent(d); };
  },
  onEvent(d) {
    if (d.kind && d.kind[0] === 'p') { this.raw.push(d); if (this.raw.length > 30) this.raw.shift(); }
    switch (d.kind) {
      case 'pchat': addChat({ id: d.id, platform: d.platform, user: d.user, text: d.text, firstEver: d.firstEver }); break;
      case 'pevent': addEvent({ id: d.id, platform: d.platform, user: d.user, label: d.label, amount: d.amount, text: d.text, big: d.big, group: d.group, recap: d.recap }); break;
      case 'pviewers': setViewers(d.platform, d.n); break;
      case 'pstatus': this.apply(d.status); break;
      case 'pdelete': { const m = findMsg(d.id); if (m) { m.deleted = true; refreshMsg(m); } break; }
      case 'plogin':
        if (d.ok) toast(`Signed in to ${P[d.platform].label} as ${d.account}`); else toast(`${P[d.platform].label} sign-in: ${d.error}`, true);
        { const box = document.querySelector('#code-' + d.platform); if (box) box.innerHTML = ''; }
        updateCard(d.platform);
        break;
    }
  },
};

/* ================= demo mode ================= */
const demo = {
  on: false, t: null,
  names: { velora: ['GoldRush', 'nova.vee', 'StaticSam', 'luxlive', 'PrismPilot'], kick: ['FrostByte', 'TacoBandit', 'ValkyrieVee', 'GravelGus', 'NeonNomad'], tiktok: ['lilmochi', 'skatepark.sam', 'orbitjay', 'bubbleteaboss', 'dusk.rider'],
    youtube: ['Harper Quill', 'Milo Brandt', 'Ana Ruiz', 'Desmond Ike', 'Kai Rivera'], twitch: ['pixelpaladin', 'saltyspoon', 'wren_on_air', 'cozycactus', 'bytebarista'] },
  lines: ['that clutch was unreal', 'first time catching you live!', 'what settings do you use?', 'GG', 'how long have you been on today?', 'lets gooo',
    'the audio sounds so clean now', 'can you try the other route next round?', 'just got off work, what did I miss', 'W stream', 'this playlist slaps', 'hydrate check 💧',
    'where are you streaming from?', 'go left next time', 'chat is flying lol', 'play of the night right there', 'is the giveaway still on?', 'hi from Brazil 🇧🇷', 'that was so close 😭'],
  start() {
    this.on = true; $('#bDemo').classList.add('on'); $('#bDemo').title = 'Stop demo';
    for (const p of PLATFORMS) setViewers(p, { kick: 96, tiktok: 184, youtube: 23, twitch: 57, velora: 41 }[p]);
    renderConn(); renderTargets(); sampleHistory();
    const tick = () => {
      const r = Math.random(), p = PLATFORMS[Math.floor(Math.random() * PLATFORMS.length)], name = this.names[p][Math.floor(Math.random() * 5)];
      if (r < 0.05) {
        const ev = { velora: { label: 'sent Volts', amount: '250 Volts' }, kick: { label: 'sent Kicks', amount: '500 Kicks' }, tiktok: { label: 'sent 25× Rose', amount: '25 coins', recap: '25× Rose' },
          youtube: { label: 'sent a Super Chat', amount: '$20.00', text: 'Best stream on the internet' }, twitch: { label: 'cheered', amount: '1,000 bits' } }[p];
        addEvent({ platform: p, user: name, big: true, group: 'support', ...ev });
      } else if (r < 0.08) addEvent({ platform: p, user: name, label: 'followed', group: 'follows' });
      else if (r < 0.09) addEvent({ platform: p, user: name, label: p === 'youtube' ? 'became a member' : 'subscribed', big: true, group: 'members' });
      else addChat({ platform: p, user: { id: name, name, mod: name === this.names[p][0], sub: name === this.names[p][1], vip: p === 'twitch' && name === this.names[p][2] }, text: this.lines[Math.floor(Math.random() * this.lines.length)] });
      if (Math.random() < 0.2) setViewers(p, Math.max(1, session.viewers[p].now + Math.round((Math.random() - 0.42) * 7)));
      this.t = setTimeout(tick, 350 + Math.random() * 1200);
    };
    tick();
  },
  stop() { this.on = false; clearTimeout(this.t); $('#bDemo').classList.remove('on'); $('#bDemo').title = 'Demo — fake chat to try things out'; renderConn(); renderTargets(); },
};

/* ================= wiring ================= */
function renderAll() { renderPulse(); renderRail(); renderLenses(); renderRibbon(); renderTargets(); renderFeed(); }
function sampleHistory() { if (PLATFORMS.some((p) => session.viewers[p].seen)) { session.history.push(total()); if (session.history.length > 60) session.history.shift(); renderPulse(); } }

document.addEventListener('click', (e) => {
  const t = e.target.closest('[data-pf],[data-target],[data-lens],[data-open],[data-act]');
  if (!t) return;
  if (t.dataset.pf) { ui.pf = ui.pf === t.dataset.pf ? 'all' : t.dataset.pf; renderRail(); renderFeed(); return; }
  if (t.dataset.lens) { ui.lens = t.dataset.lens; renderLenses(); renderFeed(); return; }
  if (t.dataset.target) { settings.targets[t.dataset.target] = !settings.targets[t.dataset.target]; saveSettings(); renderTargets(); return; }
  if (t.dataset.open) {
    const o = t.dataset.open;
    if (o === 'demo') { $('#drawerRoot').innerHTML = ''; if (!demo.on) demo.start(); }
    else if (o === 'conn') connDrawer(); else if (o === 'activity') activityDrawer();
    return;
  }
  const row = t.closest('.msg'); const m = row && findMsg(row.dataset.id); if (!m) return;
  switch (t.dataset.act) {
    case 'user': if (!m.self) viewerDrawer(m); break;
    case 'show': showOnStream(m); break;
    case 'reply': mention(m); break;
    case 'pin': m.pinned = !m.pinned; refreshMsg(m); break;
    case 'copy': copy(m.text); break;
    case 'del':
      if (m.platform === 'tiktok') toast('TikTok messages can only be removed in the TikTok app', true);
      else { modAction(m, 'delete'); m.deleted = true; refreshMsg(m); }
      break;
  }
});
$('#feed').addEventListener('dblclick', (e) => { const row = e.target.closest('.msg'); const m = row && findMsg(row.dataset.id); if (m && !m.self) { showOnStream(m); getSelection()?.removeAllRanges(); } });

// hold the feed still while the mouse is on it
const feedEl = $('#feed');
feedEl.addEventListener('mouseenter', () => { ui.paused = true; ui.pending = 0; updatePaused(); });
feedEl.addEventListener('mouseleave', () => { ui.paused = false; ui.pending = 0; updatePaused(); scrollBottom(true); });
$('#paused').onclick = () => { ui.pending = 0; scrollBottom(true); updatePaused(); };

$('#q').addEventListener('input', debounce((e) => { ui.q = e.target.value.trim(); renderFeed(); }, 120));
$('#go').onclick = send;
$('#say').addEventListener('keydown', (e) => { if (e.key === 'Enter') send(); });
$('#bConn').onclick = connDrawer;
$('#bRecap').onclick = recapDrawer;
$('#bActivity').onclick = activityDrawer;
$('#bDemo').onclick = () => demo.on ? demo.stop() : demo.start();
$('#bTheme').onclick = () => { settings.theme = settings.theme === 'night' ? 'day' : 'night'; saveSettings(); applyLook(); };
document.addEventListener('keydown', (e) => {
  const typing = /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName);
  if (e.key === '/' && !typing) { e.preventDefault(); $('#q').focus(); }
  // desktop app: Ctrl+T keeps Chatleaf above your game / OBS
  if (e.ctrlKey && e.key.toLowerCase() === 't' && window.chatleafToggleOnTop) {
    e.preventDefault(); window.chatleafToggleOnTop().then((on) => toast(on ? 'Chatleaf will stay on top' : 'Always on top is off'));
  }
  if (e.key === 'Escape') { if ($('#drawerRoot').innerHTML) $('#drawerRoot').innerHTML = ''; else if (session.onStream) clearOverlay(); else if (typing) document.activeElement.blur(); }
});
setInterval(() => {
  const s = Math.floor((now() - session.start) / 1000);
  $('#clock').textContent = `${s >= 3600 ? Math.floor(s / 3600) + ':' + String(Math.floor(s / 60) % 60).padStart(2, '0') : Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}, 1000);
setInterval(sampleHistory, 5000);
bc?.addEventListener('message', (e) => { if (e.data?.kind === 'hello') bus({ kind: 'viewers', total: total() }); });

applyLook(); renderAll();
conn.start();
if (new URLSearchParams(location.search).has('demo')) demo.start();
else if (!settings.welcomed) setTimeout(connDrawer, 300);

window.chatleaf = { addChat, addEvent, setViewers, session, demo };
})();
