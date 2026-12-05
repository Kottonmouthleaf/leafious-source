import 'overlay_pages.dart';

/// The bigger overlays: media "My Actions" screens, Wheel of Actions, gift
/// overlays, last-X, subathon timer, points animation and viewer games.
/// All accept the style options (?accent=, ?font=, ?size=, ?box=).
class StudioOverlays {
  static const overlays = [
    ('actions', 'My Actions (screen 1)', 'Videos, GIFs and pictures from your actions. Use ?screen=2 … 8 for more screens.', '1920 x 1080'),
    ('wheel', 'Wheel of Actions', 'The wheel spins when an action says so and runs the action it lands on.', '700 x 700'),
    ('topgift', 'Top gift', 'The biggest single gift this stream.', '420 x 140'),
    ('topstreak', 'Top streak', 'The longest gift combo this stream.', '420 x 140'),
    ('giftcount', 'Gift counter', 'Gifts and coins received this stream.', '420 x 120'),
    ('last?kind=follower', 'Last follower', 'Also ?kind=gifter, ?kind=sub or ?kind=chatter.', '420 x 110'),
    ('subathon', 'Subathon timer', 'Countdown that grows with gifts, follows and subs.', '520 x 160'),
    ('points', 'Points animation', 'Pops up the picture and points each viewer wins.', '600 x 400'),
    ('game/penalty', 'Game: Penalty shootout', 'Every gift is a shot on goal. Top scorers on the board.', '900 x 600'),
    ('game/coinmatch', 'Game: Coin Match', 'Timed auction: viewers bid with gifts to reach the top.', '520 x 640'),
    ('credits', 'Credits', 'End-of-stream credits. Roll them from Studio → Credits.', '1920 x 1080'),
  ];

  static String? page(String path) => switch (path) {
        '/actions' => OverlayPages.wrap('My Actions', _mediaCss, '<div id="stage"></div>', _mediaJs),
        '/wheel' => OverlayPages.wrap('Wheel', _wheelCss, _wheelBody, _wheelJs),
        '/topgift' => OverlayPages.wrap('Top gift', _cardCss, '<div class="card" id="c"></div>', _topGiftJs),
        '/topstreak' => OverlayPages.wrap('Top streak', _cardCss, '<div class="card" id="c"></div>', _topStreakJs),
        '/giftcount' => OverlayPages.wrap('Gift counter', _cardCss, '<div class="card" id="c"></div>', _giftCountJs),
        '/last' => OverlayPages.wrap('Last', _cardCss, '<div class="card" id="c"></div>', _lastJs),
        '/subathon' => OverlayPages.wrap('Subathon', _timerCss, '<div class="timer"><div class="lb">⏱️ SUBATHON</div><div id="t">0:00:00</div></div>', _timerJs),
        '/points' => OverlayPages.wrap('Points', _pointsCss, '<div id="stage"></div>', _pointsJs),
        '/game/penalty' => OverlayPages.wrap('Penalty shootout', _penaltyCss, _penaltyBody, _penaltyJs),
        '/game/coinmatch' => OverlayPages.wrap('Coin Match', _coinCss, _coinBody, _coinJs),
        '/credits' => OverlayPages.wrap('Credits', _creditsCss, '<div id="roll"></div>', _creditsJs),
        _ => null,
      };

  // ------------------------------------------------------------ media
  static const _mediaCss = r'''
#stage{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;flex-direction:column}
#stage video,#stage img.m{max-width:80vw;max-height:70vh;border-radius:18px;filter:drop-shadow(0 0 18px var(--g))}
#stage .cap{margin-top:14px;font-size:34px;font-weight:900;text-align:center;text-shadow:0 0 12px var(--g),0 3px 0 #000;max-width:90vw}
.in{animation:in .5s cubic-bezier(.2,1.4,.4,1) both}.out{animation:out .45s ease forwards}
@keyframes in{from{transform:scale(.6);opacity:0}}@keyframes out{to{transform:scale(.8);opacity:0}}''';
  static const _mediaJs = r'''
var screen=+(new URLSearchParams(location.search).get('screen')||1),q=[],busy=false,stage=document.getElementById('stage');
function done(box){box.className='out';setTimeout(function(){stage.innerHTML='';busy=false;next()},450)}
function next(){if(busy||!q.length)return;busy=true;var m=q.shift();var box=document.createElement('div');box.className='in';
 box.style.cssText='display:flex;flex-direction:column;align-items:center';
 var el;if(m.kind==='video'){el=document.createElement('video');el.src=m.url;el.autoplay=true;el.playsInline=true;el.volume=(m.volume==null?1:m.volume);
  el.onended=function(){done(box)};el.onerror=function(){done(box)};}
 else{el=document.createElement('img');el.className='m';el.src=m.url;}
 box.appendChild(el);if(m.text){var c=document.createElement('div');c.className='cap';c.textContent=m.text;box.appendChild(c)}
 stage.appendChild(box);var ms=m.kind==='video'?120000:Math.max(1,m.seconds||6)*1000;setTimeout(function(){if(box.parentNode)done(box)},ms)}
connect(function(m){if(m.type==='media'&&(m.screen||1)===screen){q.push(m);next()}});''';

  // ------------------------------------------------------------ wheel
  static const _wheelCss = r'''
#w{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;flex-direction:column;opacity:0;transition:opacity .4s}
#w.on{opacity:1}
#wrap{position:relative;width:min(78vh,92vw);height:min(78vh,92vw)}
canvas{width:100%;height:100%;filter:drop-shadow(0 0 18px var(--g))}
#ptr{position:absolute;top:-6px;left:50%;transform:translateX(-50%);width:0;height:0;border-left:22px solid transparent;
 border-right:22px solid transparent;border-top:44px solid #fff;filter:drop-shadow(0 0 6px var(--g)) drop-shadow(0 3px 0 #000);z-index:2}
#res{margin-top:8px;font-size:min(34px,5vh);font-weight:900;text-align:center;text-shadow:0 0 12px var(--g),0 3px 0 #000;min-height:1.3em}''';
  static const _wheelBody = '<div id="w"><div id="wrap"><div id="ptr"></div><canvas id="c" width="560" height="560"></canvas></div><div id="res"></div></div>';
  static const _wheelJs = r'''
var cv=document.getElementById('c'),cx=cv.getContext('2d'),w=document.getElementById('w'),res=document.getElementById('res');
var COLORS=['#39ff14','#b04cff','#25F4EE','#ffd35a','#ff4fd8','#53FC18','#ff8a5b','#9146FF'];
function draw(segs,rot){var n=segs.length,R=270;cx.clearRect(0,0,560,560);cx.save();cx.translate(280,280);cx.rotate(rot);
 for(var i=0;i<n;i++){var a0=i*2*Math.PI/n,a1=(i+1)*2*Math.PI/n;cx.beginPath();cx.moveTo(0,0);cx.arc(0,0,R,a0,a1);cx.closePath();
  cx.fillStyle=segs[i].color||COLORS[i%COLORS.length];cx.fill();cx.strokeStyle='#07130c';cx.lineWidth=4;cx.stroke();
  cx.save();cx.rotate((a0+a1)/2);cx.fillStyle='#07130c';cx.font='bold 22px Segoe UI,Arial';cx.textAlign='right';cx.fillText(String(segs[i].label).slice(0,18),R-18,8);cx.restore();}
 cx.beginPath();cx.arc(0,0,34,0,2*Math.PI);cx.fillStyle='#07130c';cx.fill();cx.strokeStyle='#39ff14';cx.lineWidth=5;cx.stroke();cx.restore();}
var q=[],busy=false;
function spin(m){busy=true;w.className='on';res.textContent=m.by?m.by+' spins…':'';var n=m.segments.length;
 var target=-Math.PI/2-(m.result+0.5)*2*Math.PI/n+2*Math.PI*6,t0=null,dur=m.spinMs||6000;
 function f(t){if(!t0)t0=t;var p=Math.min(1,(t-t0)/dur),e=1-Math.pow(1-p,4);draw(m.segments,target*e);
  if(p<1)requestAnimationFrame(f);else{res.textContent='🎉 '+m.segments[m.result].label;setTimeout(function(){w.className='';setTimeout(function(){busy=false;if(q.length)spin(q.shift())},500)},4000)}}
 requestAnimationFrame(f);}
connect(function(m){if(m.type!=='wheel'||!m.segments||!m.segments.length)return;if(busy)q.push(m);else spin(m)});''';

  // ------------------------------------------------- small stat cards
  static const _cardCss = r'''
.card{margin:8px;display:flex;align-items:center;gap:14px;background:var(--bg);border:2px solid var(--g);border-radius:20px;padding:12px 16px;
 box-shadow:0 0 16px rgba(57,255,20,.5);min-height:60px;animation:in .5s ease both}
.card .av{width:56px;height:56px}.card .k{font-size:14px;font-weight:800;letter-spacing:1px;text-transform:uppercase;color:var(--l)}
.card .v{font-size:26px;font-weight:900;text-shadow:0 0 10px var(--g)}.card .s{font-size:16px;opacity:.9}
.card .big{font-size:36px;font-weight:900;color:#ffd84d;text-shadow:0 0 12px #ffb300}
@keyframes in{from{transform:translateY(20px);opacity:0}}''';
  static const _topGiftJs = r'''
var c=document.getElementById('c');c.innerHTML='<div><div class="k">🏆 Top gift</div><div class="s">No gifts yet</div></div>';
connect(function(m){if(m.type!=='stats'||!m.topGift)return;var g=m.topGift;
 c.innerHTML=(g.avatar?'<img class="av" src="'+esc(g.avatar)+'" referrerpolicy="no-referrer">':'')+'<div><div class="k">🏆 Top gift</div><div class="v">'+esc(g.name)+'</div><div class="s">'+esc(g.gift)+' · 🪙 '+(g.coins||0).toLocaleString()+'</div></div>'});''';
  static const _topStreakJs = r'''
var c=document.getElementById('c');c.innerHTML='<div><div class="k">🔥 Top streak</div><div class="s">No combos yet</div></div>';
connect(function(m){if(m.type!=='stats'||!m.topStreak)return;var g=m.topStreak;
 c.innerHTML=(g.avatar?'<img class="av" src="'+esc(g.avatar)+'" referrerpolicy="no-referrer">':'')+'<div><div class="k">🔥 Top streak</div><div class="v">'+esc(g.name)+'</div><div class="s">'+esc(g.gift)+' ×'+g.count+'</div></div>'});''';
  static const _giftCountJs = r'''
var c=document.getElementById('c');
function show(g,co){c.innerHTML='<div class="big">🎁 '+g.toLocaleString()+'</div><div><div class="k">gifts</div><div class="v">🪙 '+co.toLocaleString()+' coins</div></div>'}
show(0,0);connect(function(m){if(m.type==='stats')show(m.gifts||0,m.coins||0)});''';
  static const _lastJs = r'''
var kind=new URLSearchParams(location.search).get('kind')||'follower',c=document.getElementById('c');
var T={follower:'➕ Last follower',gifter:'🎁 Last gifter',sub:'⭐ Last subscriber',chatter:'💬 Last chatter'};
c.innerHTML='<div><div class="k">'+(T[kind]||kind)+'</div><div class="s">—</div></div>';
connect(function(m){if(m.type!=='stats'||!m.last||!m.last[kind])return;var l=m.last[kind];
 c.innerHTML=(l.avatar?'<img class="av" src="'+esc(l.avatar)+'" referrerpolicy="no-referrer">':'')+'<div><div class="k">'+(T[kind]||kind)+'</div><div class="v">'+esc(l.name)+'</div>'+(l.detail?'<div class="s">'+esc(l.detail)+'</div>':'')+'</div>'});''';

  // ---------------------------------------------------------- subathon
  static const _timerCss = r'''
.timer{margin:10px;text-align:center;background:var(--bg);border:3px solid var(--g);border-radius:24px;padding:10px 20px;box-shadow:0 0 22px var(--g)}
.lb{font-weight:900;letter-spacing:3px;color:var(--l)}#t{font-size:72px;font-weight:900;font-variant-numeric:tabular-nums;text-shadow:0 0 16px var(--g)}
.plus{position:absolute;right:30px;top:10px;font-size:30px;font-weight:900;color:#ffd84d;animation:up 1.6s ease forwards}
@keyframes up{to{transform:translateY(-40px);opacity:0}}''';
  static const _timerJs = r'''
var st={running:false,remaining:0,endsAt:0},el=document.getElementById('t'),lastRem=0;
function fmt(ms){ms=Math.max(0,ms);var s=Math.floor(ms/1000),h=Math.floor(s/3600),m=Math.floor(s/60)%60;s=s%60;return h+':'+(m<10?'0':'')+m+':'+(s<10?'0':'')+s}
setInterval(function(){el.textContent=fmt(st.running?st.endsAt-Date.now():st.remaining)},250);
connect(function(m){if(m.type!=='subathon')return;var before=st.running?st.endsAt-Date.now():st.remaining;st=m;
 var now=st.running?st.endsAt-Date.now():st.remaining;if(m.added>0){var p=document.createElement('div');p.className='plus';p.textContent='+'+m.added+'s';document.body.appendChild(p);setTimeout(function(){p.remove()},1700)}});''';

  // ------------------------------------------------------------ points
  static const _pointsCss = r'''
#stage{position:absolute;inset:0}
.pt{position:absolute;display:flex;align-items:center;gap:10px;background:var(--bg);border:2px solid var(--g);border-radius:99px;padding:6px 16px 6px 6px;
 box-shadow:0 0 14px var(--g);font-size:22px;font-weight:900;animation:float 2.6s ease forwards}
.pt .av{width:40px;height:40px}.pt b{color:#ffd84d}
@keyframes float{0%{transform:translateY(30px) scale(.6);opacity:0}15%{transform:none;opacity:1}80%{opacity:1}100%{transform:translateY(-120px);opacity:0}}''';
  static const _pointsJs = r'''
var stage=document.getElementById('stage');
connect(function(m){if(m.type!=='points')return;var d=document.createElement('div');d.className='pt';
 d.style.left=(10+Math.random()*60)+'%';d.style.top=(40+Math.random()*40)+'%';
 d.innerHTML=(m.avatar?'<img class="av" src="'+esc(m.avatar)+'" referrerpolicy="no-referrer">':'🍀')+'<span>'+esc(m.name)+' <b>+'+m.amount+'</b></span>';
 stage.appendChild(d);setTimeout(function(){d.remove()},2700)});''';

  // ----------------------------------------------------------- credits
  static const _creditsCss = r'''
#roll{position:absolute;left:0;right:0;top:100%;text-align:center;text-shadow:0 0 12px var(--g),0 3px 0 #000}
#roll h1{font-size:56px;margin:0 0 30px}#roll h2{font-size:36px;margin:50px 0 14px;color:var(--l)}#roll p{font-size:28px;margin:6px 0;font-weight:700}''';
  static const _creditsJs = r'''
var roll=document.getElementById('roll'),anim;
connect(function(m){if(m.type!=='credits')return;var h='<h1>🍀 Thanks for watching!</h1>';
 (m.sections||[]).forEach(function(s){h+='<h2>'+esc(s.title)+'</h2>'+s.names.map(function(n){return '<p>'+esc(n)+'</p>'}).join('')});
 roll.innerHTML=h;if(anim)anim.cancel();var H=roll.offsetHeight+window.innerHeight;
 anim=roll.animate([{transform:'translateY(0)'},{transform:'translateY(-'+H+'px)'}],{duration:Math.max(15000,H*12),easing:'linear',fill:'forwards'})});''';

  // ----------------------------------------------------------- penalty
  static const _penaltyCss = r'''
#g{position:absolute;inset:0;display:flex;gap:16px;padding:16px}
#pitch{flex:1;position:relative;background:linear-gradient(#0d3b1a,#0a2a13);border:3px solid var(--g);border-radius:22px;overflow:hidden;box-shadow:0 0 20px var(--g)}
#goal{position:absolute;left:50%;top:40px;transform:translateX(-50%);width:62%;height:42%;border:6px solid #fff;border-bottom:none;
 background:repeating-linear-gradient(90deg,rgba(255,255,255,.15) 0 2px,transparent 2px 18px),repeating-linear-gradient(0deg,rgba(255,255,255,.15) 0 2px,transparent 2px 18px)}
#keeper{position:absolute;left:50%;top:calc(40px + 42% - 70px);font-size:64px;transform:translateX(-50%);transition:left .35s ease}
#ball{position:absolute;left:50%;bottom:40px;font-size:42px;transform:translateX(-50%);transition:all .55s cubic-bezier(.2,.8,.3,1)}
#msg{position:absolute;left:0;right:0;bottom:110px;text-align:center;font-size:40px;font-weight:900;text-shadow:0 0 14px var(--g),0 3px 0 #000}
#who{position:absolute;left:0;right:0;bottom:16px;text-align:center;font-size:20px;font-weight:800}
#board{width:280px;background:var(--bg);border:2px solid var(--p);border-radius:20px;padding:12px;box-shadow:0 0 14px var(--p)}
#board h3{margin:0 0 8px;text-align:center}.r{display:flex;gap:8px;padding:4px 0;font-weight:700}.r b{margin-left:auto;color:#ffd84d}''';
  static const _penaltyBody = '<div id="g"><div id="pitch"><div id="goal"></div><div id="keeper">🧤</div><div id="ball">⚽</div><div id="msg">Send a gift to shoot!</div><div id="who"></div></div><div id="board"><h3>⚽ Top scorers</h3><div id="list"></div></div></div>';
  static const _penaltyJs = r'''
var score={},q=[],busy=false,ball=document.getElementById('ball'),keeper=document.getElementById('keeper'),msg=document.getElementById('msg'),who=document.getElementById('who');
function board(){var a=Object.keys(score).map(function(k){return[k,score[k]]}).sort(function(x,y){return y[1]-x[1]}).slice(0,8);
 document.getElementById('list').innerHTML=a.map(function(e,i){return '<div class="r"><span>'+(i+1)+'.</span><span>'+esc(e[0])+'</span><b>'+e[1]+'</b></div>'}).join('')}
function shot(m){busy=true;who.textContent=m.name+' shoots! ('+m.gift+')';var spots=[22,50,78],aim=spots[Math.floor(Math.random()*3)],
 dive=spots[Math.floor(Math.random()*3)],chance=Math.min(.9,.45+Math.log10(1+(m.coins||1))*.15),goal=Math.random()<chance&&aim!==dive||Math.random()<.15;
 if(!goal)dive=aim;keeper.style.left=dive+'%';ball.style.left=aim+'%';ball.style.bottom='62%';ball.style.fontSize='30px';
 setTimeout(function(){msg.textContent=goal?'⚽ GOAL! '+m.name:'🧤 SAVED!';if(goal){score[m.name]=(score[m.name]||0)+1;board()}
  setTimeout(function(){ball.style.transition='none';ball.style.left='50%';ball.style.bottom='40px';ball.style.fontSize='42px';keeper.style.left='50%';
   setTimeout(function(){ball.style.transition='';msg.textContent='Send a gift to shoot!';busy=false;if(q.length)shot(q.shift())},80)},1800)},650)}
connect(function(m){if(m.type==='gift'){if(busy)q.push(m);else shot(m)}if(m.type==='game'&&m.game==='penalty'&&m.action==='reset'){score={};board()}});''';

  // --------------------------------------------------------- coin match
  static const _coinCss = r'''
#cm{margin:10px;background:var(--bg);border:3px solid var(--g);border-radius:24px;padding:14px;box-shadow:0 0 20px var(--g)}
#cm h2{margin:0;text-align:center;font-size:30px;text-shadow:0 0 12px var(--g)}#clock{text-align:center;font-size:54px;font-weight:900;color:#ffd84d;font-variant-numeric:tabular-nums}
#st{text-align:center;font-weight:700;opacity:.9;margin-bottom:8px}.r{display:flex;align-items:center;gap:10px;padding:7px 8px;margin:5px 0;border-radius:14px;background:rgba(57,255,20,.08);font-size:20px;font-weight:800}
.r.lead{background:linear-gradient(90deg,rgba(255,211,90,.35),rgba(57,255,20,.1));box-shadow:0 0 12px #ffd35a}.r .av{width:36px;height:36px}.r b{margin-left:auto;color:#ffd84d}''';
  static const _coinBody = '<div id="cm"><h2>🪙 COIN MATCH</h2><div id="clock">--:--</div><div id="st">Waiting to start</div><div id="list"></div></div>';
  static const _coinJs = r'''
var bids={},avs={},end=0,running=false,clock=document.getElementById('clock'),st=document.getElementById('st'),list=document.getElementById('list');
function draw(){var a=Object.keys(bids).map(function(k){return[k,bids[k]]}).sort(function(x,y){return y[1]-x[1]}).slice(0,8);
 list.innerHTML=a.map(function(e,i){return '<div class="r'+(i===0?' lead':'')+'">'+(i===0?'👑':(i+1)+'.')+(avs[e[0]]?'<img class="av" src="'+esc(avs[e[0]])+'" referrerpolicy="no-referrer">':'')+'<span>'+esc(e[0])+'</span><b>🪙 '+e[1].toLocaleString()+'</b></div>'}).join('')}
setInterval(function(){if(!running)return;var s=Math.max(0,Math.ceil((end-Date.now())/1000));clock.textContent=Math.floor(s/60)+':'+(s%60<10?'0':'')+s%60;
 if(s<=0){running=false;var a=Object.keys(bids).sort(function(x,y){return bids[y]-bids[x]});st.textContent=a.length?'🏆 Winner: '+a[0]+'!':'No bids this round';}},250);
connect(function(m){if(m.type==='game'&&m.game==='coinmatch'){if(m.action==='start'){bids={};running=true;end=Date.now()+(m.seconds||120)*1000;st.textContent='Send gifts to bid!';draw()}
 if(m.action==='stop'){end=Date.now()}}
 if(m.type==='gift'&&running){bids[m.name]=(bids[m.name]||0)+(m.coins||0);if(m.avatar)avs[m.name]=m.avatar;draw()}});''';
}
