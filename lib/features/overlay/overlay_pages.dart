import 'studio_overlays.dart';

/// Browser-source overlays served by [OverlayServer]. Add them in OBS,
/// TikTok LIVE Studio, Streamlabs etc. as a "Browser source" / "Link".
/// Transparent backgrounds, neon 4Leaf styling.
class OverlayPages {
  static const overlays = [
    ('alerts', 'Alerts', 'Follows, gifts, milestones and giveaway winners pop up here.', '800 x 300'),
    ('chat', 'Chat box', 'Chat from every platform, colored by platform.', '520 x 700'),
    ('spotlight', 'Spotlight', 'The chat message you pin with 📌 shows here as a note.', '1920 x 1080'),
    ('goals', 'Goal bars', 'Like / follower / coin goals with progress bars.', '600 x 260'),
    ('top', 'Top gifters', 'Leaderboard of today\'s biggest supporters.', '380 x 420'),
    ...StudioOverlays.overlays,
  ];

  static String? page(String path) {
    switch (path) {
      case '/':
        return _index;
      case '/alerts':
        return wrap('Alerts', _alertsCss, '<div id="stage"></div>', _alertsJs);
      case '/chat':
        return wrap('Chat', _chatCss, '<div id="chat"></div>', _chatJs);
      case '/spotlight':
        return wrap('Spotlight', _spotCss, '<div id="spot"></div>', _spotJs);
      case '/goals':
        return wrap('Goals', _goalsCss, '<div id="goals"></div>', _goalsJs);
      case '/top':
        return wrap('Top gifters', _topCss, '<div id="top"><div class="hd">🏆 Top gifters</div><div id="list"></div></div>', _topJs);
    }
    return StudioOverlays.page(path);
  }

  static String wrap(String title, String css, String body, String js) => '''<!doctype html>
<html><head><meta charset="utf-8"><title>Leafious – $title</title>
<style>
:root{--g:#39ff14;--l:#b6ff3b;--p:#b04cff;--bg:rgba(6,16,9,.86);--pc:#39ff14}
[data-pf="tiktok"]{--pc:#25F4EE}[data-pf="twitch"]{--pc:#9146FF}[data-pf="youtube"]{--pc:#FF0000}[data-pf="kick"]{--pc:#53FC18}[data-pf="velora"]{--pc:#F5B82E}
.tag{display:inline-block;font:800 10px/1 'Segoe UI',Arial;letter-spacing:.8px;text-transform:uppercase;background:var(--pc);color:#000;padding:3px 7px;border-radius:99px;margin-left:6px;vertical-align:middle}
[data-pf="twitch"] .tag,[data-pf="youtube"] .tag{color:#fff}
html,body{margin:0;background:transparent;font-family:'Segoe UI',Roboto,Arial,sans-serif;color:#fff;overflow:hidden}
.av{width:44px;height:44px;border-radius:50%;object-fit:cover;border:2px solid var(--g);box-shadow:0 0 10px var(--g)}
$css
</style></head><body>$body
<script>
function esc(s){return String(s==null?'':s).replace(/[&<>"]/g,function(c){return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]})}
var LABEL={tiktok:'TikTok',twitch:'Twitch',youtube:'YouTube',kick:'Kick',velora:'Velora'};
function tag(p){return p&&LABEL[p]?'<span class="tag">'+LABEL[p]+'</span>':''}
var LOGO=(function(){var l=new URLSearchParams(location.search).get('logo');return l?'/media/'+encodeURIComponent(l):'/logo.png'})();
function connect(on){var ws=new WebSocket('ws://'+location.host+'/ws');ws.onmessage=function(e){try{on(JSON.parse(e.data))}catch(x){}};ws.onclose=function(){setTimeout(function(){connect(on)},2000)}}
(function(){var q=new URLSearchParams(location.search),r=document.documentElement.style;
 if(q.get('accent'))r.setProperty('--g','#'+q.get('accent'));if(q.get('accent2'))r.setProperty('--l','#'+q.get('accent2'));
 if(q.get('accent3'))r.setProperty('--p','#'+q.get('accent3'));
 if(q.get('box')!=null)r.setProperty('--bg','rgba(6,16,9,'+(Math.max(0,Math.min(100,+q.get('box')))/100)+')');
 var f=q.get('font');if(f){var l=document.createElement('link');l.rel='stylesheet';l.href='https://fonts.googleapis.com/css2?family='+encodeURIComponent(f)+':wght@400;700;900&display=swap';document.head.appendChild(l);document.body.style.fontFamily="'"+f+"',Segoe UI,Arial,sans-serif"}
 if(q.get('size'))document.body.style.zoom=q.get('size');})();
$js
</script></body></html>''';

  // ---------------------------------------------------------------- alerts
  static const _alertsCss = '''
#stage{position:absolute;inset:0;display:flex;align-items:center;justify-content:center}
.alert{display:flex;align-items:center;gap:18px;padding:18px 28px;border-radius:22px;background:var(--bg);
 border:3px solid var(--pc);box-shadow:0 0 22px var(--pc),inset 0 0 18px rgba(176,76,255,.45);max-width:90vw;
 animation:in .6s cubic-bezier(.2,1.4,.4,1) both}
.alert.out{animation:out .5s ease forwards}
.alert img.logo{width:64px;height:64px;border-radius:50%;box-shadow:0 0 14px var(--g)}
.alert .av{width:64px;height:64px}
.alert .t{font-size:30px;font-weight:800;text-shadow:0 0 12px var(--g),0 2px 0 #000}
.alert.big{flex-direction:column;text-align:center;padding:18px}
.alert .media{max-width:min(70vw,560px);max-height:55vh;border-radius:16px;display:block}
@keyframes in{from{transform:translateY(60px) scale(.6);opacity:0}to{transform:none;opacity:1}}
@keyframes out{to{transform:translateY(-40px) scale(.8);opacity:0}}''';
  static const _alertsJs = '''
var q=[],busy=false,stage=document.getElementById('stage');
function next(){if(busy||!q.length)return;busy=true;var m=q.shift();
 var img=m.avatar?'<img class="av" src="'+esc(m.avatar)+'">':'<img class="logo" src="'+LOGO+'">';
 if(m.image){img=m.imageKind==='video'?'<video class="media" src="'+esc(m.image)+'" autoplay playsinline></video>':'<img class="media" src="'+esc(m.image)+'">'}
 var d=document.createElement('div');d.className=m.image?'alert big':'alert';if(m.platform)d.setAttribute('data-pf',m.platform);d.innerHTML=img+'<div class="t">'+esc(m.text)+tag(m.platform)+'</div>';
 stage.appendChild(d);if(m.sound){try{new Audio('/sounds/'+m.sound+'.wav').play()}catch(e){}}
 setTimeout(function(){d.className='alert out';setTimeout(function(){d.remove();busy=false;next()},500)},m.duration||5000)}
connect(function(m){if(m.type==='alert'){q.push(m);next()}});''';

  // ------------------------------------------------------------------ chat
  static const _chatCss = '''
#chat{position:absolute;left:0;right:0;bottom:0;padding:10px;display:flex;flex-direction:column;gap:8px}
.msg{display:flex;gap:10px;align-items:flex-start;background:var(--bg);border-left:4px solid var(--pc);
 border-radius:14px;padding:8px 12px;box-shadow:0 0 10px rgba(57,255,20,.35);animation:pop .35s ease both}
.msg .n{font-weight:800;color:var(--l);text-shadow:0 0 8px rgba(57,255,20,.7)}
.msg .x{font-size:17px;line-height:1.3;word-break:break-word}
.msg .av{width:34px;height:34px;border-color:var(--pc);box-shadow:0 0 8px var(--pc)}
@keyframes pop{from{transform:translateX(-30px);opacity:0}to{transform:none;opacity:1}}''';
  static const _chatJs = '''
var box=document.getElementById('chat');
var only=new URLSearchParams(location.search).get('platform');
connect(function(m){if(m.type!=='chat')return;if(only&&m.platform!==only)return;var d=document.createElement('div');d.className='msg';if(m.platform)d.setAttribute('data-pf',m.platform);
 d.innerHTML=(m.avatar?'<img class="av" src="'+esc(m.avatar)+'" referrerpolicy="no-referrer">':'')+'<div><div class="n">'+esc(m.name)+tag(m.platform)+'</div><div class="x">'+esc(m.text)+'</div></div>';
 box.appendChild(d);while(box.children.length>12)box.removeChild(box.firstChild)});''';

  // ------------------------------------------------------------- spotlight
  static const _spotCss = '''
#spot{position:absolute;left:56px;bottom:56px}
.note{position:relative;max-width:640px;background:#0c1910;color:#eaffe9;padding:26px 30px 22px;border-radius:8px 8px 24px 8px;
 border:2px solid var(--pc);box-shadow:0 0 26px var(--pc),0 24px 50px rgba(0,0,0,.5);transform:rotate(-1.6deg);animation:drop .7s cubic-bezier(.2,1.4,.35,1) both}
.note .pin{position:absolute;top:-16px;left:24px;background:var(--pc);color:#000;font:900 13px/1 'Segoe UI',Arial;letter-spacing:.6px;text-transform:uppercase;padding:7px 14px;border-radius:5px;transform:rotate(-2deg)}
[data-pf="twitch"] .pin,[data-pf="youtube"] .pin{color:#fff}
.note .q{font:800 30px/1.3 'Segoe UI',Arial;word-wrap:break-word}
.note .by{display:flex;align-items:center;gap:10px;margin-top:14px;font-weight:800;font-size:19px;color:var(--l)}
.note .av{width:36px;height:36px;border-color:var(--pc)}
.note.out{animation:lift .4s ease-in forwards}
@keyframes drop{from{opacity:0;transform:translateY(-40px) rotate(4deg) scale(.95)}}
@keyframes lift{to{opacity:0;transform:translateY(-24px) rotate(-5deg)}}''';
  static const _spotJs = '''
var spot=document.getElementById('spot'),hideT;
function clear(){var n=spot.querySelector('.note');if(n){n.className='note out';setTimeout(function(){n.remove()},400)}}
connect(function(m){if(m.type==='spotlight-clear'){clear();return}if(m.type!=='spotlight')return;spot.innerHTML='';
 var d=document.createElement('div');d.className='note';if(m.platform)d.setAttribute('data-pf',m.platform);
 d.innerHTML='<div class="pin">📌 '+(LABEL[m.platform]||'Chat')+'</div><div class="q">“'+esc(m.text)+'”</div><div class="by">'+(m.avatar?'<img class="av" src="'+esc(m.avatar)+'" referrerpolicy="no-referrer">':'')+esc(m.name)+'</div>';
 spot.appendChild(d);clearTimeout(hideT);if(m.seconds>0)hideT=setTimeout(clear,m.seconds*1000+300)});''';

  // ----------------------------------------------------------------- goals
  static const _goalsCss = '''
#goals{padding:10px;display:flex;flex-direction:column;gap:14px}
.goal{background:var(--bg);border:2px solid var(--p);border-radius:18px;padding:10px 14px;box-shadow:0 0 14px rgba(176,76,255,.6)}
.goal .top{display:flex;justify-content:space-between;font-weight:800;font-size:18px;margin-bottom:8px}
.bar{height:22px;border-radius:12px;background:#0b1a0e;overflow:hidden;border:1px solid rgba(57,255,20,.5)}
.fill{height:100%;background:linear-gradient(90deg,var(--g),var(--l));box-shadow:0 0 16px var(--g);transition:width .8s ease}''';
  static const _goalsJs = '''
var root=document.getElementById('goals');var only=new URLSearchParams(location.search).get('id');
connect(function(m){if(m.type!=='goals')return;root.innerHTML='';m.goals.forEach(function(g){if(only&&g.id!==only)return;
 var pct=Math.min(100,Math.round(100*g.current/Math.max(1,g.target)));var d=document.createElement('div');d.className='goal';
 d.innerHTML='<div class="top"><span>'+esc(g.emoji+' '+g.title)+'</span><span>'+g.current.toLocaleString()+' / '+g.target.toLocaleString()+'</span></div><div class="bar"><div class="fill" style="width:'+pct+'%"></div></div>';
 root.appendChild(d)})});''';

  // ------------------------------------------------------------------- top
  static const _topCss = '''
#top{margin:10px;background:var(--bg);border:2px solid var(--g);border-radius:20px;padding:12px 14px;box-shadow:0 0 16px rgba(57,255,20,.5)}
.hd{font-weight:900;font-size:22px;margin-bottom:8px;text-shadow:0 0 10px var(--g)}
.row{display:flex;align-items:center;gap:10px;padding:6px 0;font-size:18px}
.row .r{width:30px;font-weight:900;color:var(--l)}.row .c{margin-left:auto;font-weight:800;color:#ffd84d}
.row .av{width:32px;height:32px}''';
  static const _topJs = '''
var list=document.getElementById('list');var medals=['🥇','🥈','🥉'];
connect(function(m){if(m.type!=='top')return;list.innerHTML='';m.list.slice(0,8).forEach(function(r,i){var d=document.createElement('div');d.className='row';
 d.innerHTML='<span class="r">'+(medals[i]||('#'+(i+1)))+'</span>'+(r.avatar?'<img class="av" src="'+esc(r.avatar)+'">':'')+'<span>'+esc(r.name)+'</span><span class="c">🪙 '+r.coins.toLocaleString()+'</span>';
 list.appendChild(d)})});''';

  // ----------------------------------------------------------------- index
  static const _index = '''<!doctype html><html><head><meta charset="utf-8"><title>Leafious overlays</title>
<style>body{background:#07110a;color:#eaffea;font-family:Segoe UI,Roboto,Arial;padding:30px}
a{color:#39ff14}li{margin:10px 0}img{width:90px;border-radius:50%;box-shadow:0 0 18px #39ff14}</style></head>
<body><img src="/logo.png"><h1>Leafious overlays</h1><p>Add any of these as a Browser source / Link in OBS or TikTok LIVE Studio.</p>
<ul><li><a href="/alerts">/alerts</a> – alerts</li><li><a href="/chat">/chat</a> – chat box</li>
<li><a href="/spotlight">/spotlight</a> – pinned chat message</li><li><a href="/goals">/goals</a> – goal bars</li><li><a href="/top">/top</a> – top gifters</li></ul></body></html>''';
}
