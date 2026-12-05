/// Small Leafious panels made to sit inside OBS / Meld / XSplit as docks, or
/// in any browser window: activity feed, live stats and quick controls.
/// They read the same live feed as ChatLeaf (/events).
class DockPages {
  static const docks = [
    ('chatleaf/', '💬', 'ChatLeaf chat', 'All your chat from every platform in one place. Reply, pin and put messages on stream.', '400 × 700'),
    ('dock/activity', '🎁', 'Activity feed', 'Gifts, Volts, Super Chats, bits, subs, follows and raids from every platform.', '360 × 600'),
    ('dock/stats', '📊', 'Live stats', 'Viewers per platform, total audience, peak, chat count and support.', '360 × 420'),
    ('dock/controls', '🎛️', 'Quick controls', 'Test alerts, clear the on-stream message and play any sound with one click.', '360 × 520'),
  ];

  static String? page(String path) => switch (path) {
        '/dock/activity' => _wrap('Activity', _activityBody, _activityJs),
        '/dock/stats' => _wrap('Live stats', _statsBody, _statsJs),
        '/dock/controls' => _wrap('Quick controls', _controlsBody, _controlsJs),
        '/dock' || '/dock/' => _wrap('Docks', _indexBody, ''),
        _ => null,
      };

  static String _wrap(String title, String body, String js) => '''<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Leafious · $title</title>
<style>
:root{--bg:#07130c;--card:#0f2117;--line:#1f3a29;--text:#e8ffe9;--muted:#8fb59a;--neon:#39ff88;--gold:#ffd35a;--pink:#ff4fd8;
--tiktok:#25F4EE;--twitch:#9146FF;--youtube:#FF3B3B;--kick:#53FC18;--velora:#F5B82E}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:14px/1.35 "Segoe UI",system-ui,sans-serif}
header{display:flex;align-items:center;gap:8px;padding:10px 12px;border-bottom:1px solid var(--line);position:sticky;top:0;background:var(--bg);z-index:2}
header img{width:24px;height:24px;border-radius:50%;box-shadow:0 0 10px var(--neon)}
header b{font-size:15px;background:linear-gradient(90deg,var(--neon),#25F4EE);-webkit-background-clip:text;color:transparent}
header .dot{margin-left:auto;width:9px;height:9px;border-radius:50%;background:#555}header .dot.on{background:var(--neon);box-shadow:0 0 8px var(--neon)}
main{padding:10px}.muted{color:var(--muted)}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:10px;margin-bottom:8px}
.pf{display:inline-block;font-size:10px;font-weight:800;padding:1px 6px;border-radius:6px;color:#000;text-transform:uppercase}
[data-p=tiktok] .pf,.pf[data-p=tiktok]{background:var(--tiktok)}[data-p=twitch] .pf,.pf[data-p=twitch]{background:var(--twitch);color:#fff}
[data-p=youtube] .pf,.pf[data-p=youtube]{background:var(--youtube);color:#fff}[data-p=kick] .pf,.pf[data-p=kick]{background:var(--kick)}
[data-p=velora] .pf,.pf[data-p=velora]{background:var(--velora)}
button{font:inherit;font-weight:700;color:var(--text);background:var(--card);border:1px solid var(--line);border-radius:10px;padding:9px 10px;cursor:pointer}
button:hover{border-color:var(--neon);box-shadow:0 0 10px rgba(57,255,136,.25)}button.pri{background:linear-gradient(90deg,#1fdc6f,#25F4EE);color:#002b12;border:0}
a{color:var(--neon)}
</style></head><body>
<header><img src="/logo.png" alt=""><b>Leafious</b><span class="muted">· $title</span><span class="dot" id="dot" title="Connected to Leafious"></span></header>
<main>$body</main>
<script>
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const LABEL={tiktok:'TikTok',twitch:'Twitch',youtube:'YouTube',kick:'Kick',velora:'Velora'};
function feed(on){const es=new EventSource('/events');es.onopen=()=>document.getElementById('dot').classList.add('on');
es.onerror=()=>document.getElementById('dot').classList.remove('on');es.onmessage=e=>{try{on(JSON.parse(e.data))}catch(_){}};}
$js
</script></body></html>''';

  static const _indexBody = '''<div class="card"><b>Docks</b><p class="muted">Add any of these as a Custom Browser Dock in OBS
(Docks → Custom Browser Docks), a Browser dock in Meld, or a custom extension in XSplit.</p>
<p><a href="/chatleaf/">/chatleaf/</a> · <a href="/dock/activity">/dock/activity</a> · <a href="/dock/stats">/dock/stats</a> ·
<a href="/dock/controls">/dock/controls</a></p></div>''';

  // ------------------------------------------------------------- activity
  static const _activityBody = '''<div id="list"><p class="muted" id="empty">Gifts, subs, follows and raids from every platform show up here.</p></div>''';
  static const _activityJs = r'''
const list=document.getElementById('list');
feed(d=>{ if(d.kind!=='pevent')return; document.getElementById('empty')?.remove();
  const el=document.createElement('div'); el.className='card'; el.dataset.p=d.platform;
  const big=d.big?'border-color:var(--'+d.platform+');box-shadow:0 0 12px color-mix(in srgb,var(--'+d.platform+') 35%,transparent)':'';
  el.style.cssText=big;
  el.innerHTML='<div><span class="pf">'+esc(LABEL[d.platform]||d.platform)+'</span> <b>'+esc(d.user)+'</b> '+esc(d.label)+
   (d.amount?' <b style="color:var(--gold)">'+esc(d.amount)+'</b>':'')+'</div>'+(d.text?'<div class="muted">'+esc(d.text)+'</div>':'')+
   '<div class="muted" style="font-size:11px">'+new Date().toLocaleTimeString([], {hour:'numeric',minute:'2-digit'})+'</div>';
  list.prepend(el); while(list.children.length>150) list.lastChild.remove(); });
''';

  // ---------------------------------------------------------------- stats
  static const _statsBody = '''<div class="card" style="text-align:center"><div class="muted">Watching now</div>
<div id="total" style="font-size:44px;font-weight:900;color:var(--neon);text-shadow:0 0 14px rgba(57,255,136,.5)">0</div>
<div class="muted" id="peak">peak 0</div></div><div id="pfs"></div>
<div class="card" style="display:flex;justify-content:space-around;text-align:center">
<div><div id="chats" style="font-size:22px;font-weight:900">0</div><div class="muted">chats</div></div>
<div><div id="support" style="font-size:22px;font-weight:900;color:var(--gold)">0</div><div class="muted">support</div></div>
<div><div id="follows" style="font-size:22px;font-weight:900;color:var(--pink)">0</div><div class="muted">follows</div></div></div>''';
  static const _statsJs = r'''
const v={}, st={}; let peak=0, chats=0, support=0, follows=0;
function draw(){ const t=Object.values(v).reduce((a,b)=>a+b,0); peak=Math.max(peak,t);
  document.getElementById('total').textContent=t; document.getElementById('peak').textContent='peak '+peak;
  document.getElementById('chats').textContent=chats; document.getElementById('support').textContent=support;
  document.getElementById('follows').textContent=follows;
  document.getElementById('pfs').innerHTML=Object.keys(LABEL).filter(p=>st[p]&&st[p]!=='off').map(p=>
   '<div class="card" data-p="'+p+'" style="display:flex;align-items:center;gap:8px"><span class="pf">'+LABEL[p]+'</span><span class="muted">'+
   (st[p]==='live'?'live':st[p])+'</span><b style="margin-left:auto;font-size:18px">'+(v[p]??0)+'</b></div>').join(''); }
fetch('/api/state').then(r=>r.json()).then(l=>{l.forEach(s=>{st[s.platform]=s.state; if(s.hasViewers) v[s.platform]=s.viewers;}); draw();}).catch(()=>{});
feed(d=>{ if(d.kind==='pviewers'){v[d.platform]=d.n;} else if(d.kind==='pstatus'){st[d.status.platform]=d.status.state; if(d.status.hasViewers) v[d.status.platform]=d.status.viewers;}
  else if(d.kind==='pchat'){chats++;} else if(d.kind==='pevent'){ if(d.group==='follows') follows++; else support++; } else return; draw(); });
''';

  // ------------------------------------------------------------- controls
  static const _controlsBody = '''<div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-bottom:10px">
<button class="pri" data-a="test">🎉 Test alert</button><button data-a="clear">🧹 Clear on-stream</button></div>
<div class="muted" style="margin:6px 2px">Sounds</div><div id="sounds" style="display:grid;grid-template-columns:1fr 1fr;gap:6px"></div>
<p class="muted" id="msg" style="min-height:1.2em"></p>''';
  static const _controlsJs = r'''
function act(body){ fetch('/api/control',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)})
  .then(r=>r.json()).then(j=>{document.getElementById('msg').textContent=j.error||'Done ✓';}).catch(()=>{document.getElementById('msg').textContent='Leafious is not running';}); }
document.querySelectorAll('[data-a]').forEach(b=>b.onclick=()=>act({action:b.dataset.a}));
fetch('/api/sounds').then(r=>r.json()).then(list=>{ document.getElementById('sounds').innerHTML=list.map(s=>
  '<button data-s="'+esc(s.id)+'">'+esc(s.emoji)+' '+esc(s.name)+'</button>').join('');
  document.querySelectorAll('[data-s]').forEach(b=>b.onclick=()=>act({action:'sound',sound:b.dataset.s})); });
feed(()=>{});
''';
}
