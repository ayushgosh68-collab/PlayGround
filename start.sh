#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
DIST_DIR="$PROJECT_DIR/dist"
DEPLOYMENT_FILE="/home/runner/work/_temp/omgithub-web/deployment-output.json"

/usr/bin/time -p mkdir -p "$DIST_DIR"

if [[ -f "$PROJECT_DIR/package.json" ]]; then
  if [[ ! -d "$PROJECT_DIR/node_modules" ]]; then
    if [[ -f "$PROJECT_DIR/package-lock.json" ]]; then
      /usr/bin/time -p npm ci --no-audit --no-fund
    else
      /usr/bin/time -p npm install --no-audit --no-fund
    fi
  fi
  if [[ ! -f "$DIST_DIR/index.html" || "$PROJECT_DIR/package.json" -nt "$DIST_DIR/index.html" || ( -f "$PROJECT_DIR/package-lock.json" && "$PROJECT_DIR/package-lock.json" -nt "$DIST_DIR/index.html" ) ]]; then
    /usr/bin/time -p npm run build
  fi
elif [[ -f "$PROJECT_DIR/index.html" ]]; then
  if [[ ! -f "$DIST_DIR/index.html" || "$PROJECT_DIR/index.html" -nt "$DIST_DIR/index.html" ]]; then
    /usr/bin/time -p cp "$PROJECT_DIR/index.html" "$DIST_DIR/index.html"
  fi
fi

# This repository has no checked-in app source yet. Generate its self-contained
# playable open-world build in dist so startup remains reproducible and self-contained.
if [[ ! -f "$DIST_DIR/index.html" ]]; then
  /usr/bin/time -p tee "$DIST_DIR/index.html" >/dev/null <<'HTML'
<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no"><meta name="theme-color" content="#101912"><title>Wildbound — Open World</title><style>
:root{color-scheme:dark;font-family:Inter,ui-sans-serif,system-ui,-apple-system,Segoe UI,sans-serif}*{box-sizing:border-box}html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#101912;color:#f4f4e9}body{touch-action:none}canvas{display:block;width:100vw;height:100dvh}.brand{position:fixed;top:24px;left:28px;display:flex;gap:12px;align-items:center;text-shadow:0 2px 12px #111}.sigil{width:38px;height:38px;border:1px solid #d5bd85;border-radius:50%;display:grid;place-items:center;color:#e5ca87;font-size:20px}.brand strong{letter-spacing:.16em;font-size:12px}.brand small{display:block;color:#b8c2ad;letter-spacing:.13em;font-size:9px;margin-top:3px}.hud{position:fixed;top:24px;right:26px;display:flex;gap:10px}.chip,.quest,.mapbox,.help{background:#121c17d9;border:1px solid #ffffff20;backdrop-filter:blur(12px);box-shadow:0 8px 36px #07100b50}.chip{padding:10px 14px;border-radius:9px;font-size:11px;color:#d7dfd0}.chip b{color:#e6cb83}.quest{position:fixed;left:28px;top:92px;width:242px;padding:17px;border-radius:12px}.eyebrow{font-size:9px;letter-spacing:.19em;color:#d1b879}.quest h1{font-size:17px;margin:9px 0 7px}.quest p{font-size:11px;line-height:1.55;color:#abb8a9;margin:0}.meter{height:3px;background:#34443a;border-radius:5px;margin-top:14px}.meter i{height:100%;display:block;width:0;background:#d6bd7e;transition:width .25s}.mapbox{position:fixed;right:26px;bottom:26px;padding:8px;border-radius:12px}.mapbox canvas{width:126px;height:126px;border-radius:8px}.help{position:fixed;bottom:27px;left:28px;border-radius:9px;padding:10px 13px;color:#d2dacd;font-size:10px;line-height:1.8}.key{display:inline-block;border:1px solid #667166;border-radius:4px;padding:0 5px;color:#e8e4d2}.toast{position:fixed;left:50%;top:24px;transform:translate(-50%,-20px);padding:11px 18px;background:#18231c;border:1px solid #d6bd7e70;border-radius:30px;font-size:12px;opacity:0;transition:.3s;pointer-events:none}.toast.show{opacity:1;transform:translate(-50%,0)}.touch{display:none;position:fixed;bottom:28px;left:50%;transform:translateX(-50%);gap:8px}.touch button{width:50px;height:50px;border-radius:15px;border:1px solid #ffffff55;background:#152019cc;color:#f7f2df;font-size:20px;touch-action:none}.touch .col{display:grid;gap:8px}
@media(max-width:700px){.brand{top:14px;left:14px}.sigil{width:32px;height:32px}.brand strong{font-size:10px}.hud{top:14px;right:12px;gap:5px}.chip{padding:8px;font-size:9px}.quest{left:12px;top:62px;width:196px;padding:12px}.quest h1{font-size:14px}.quest p{font-size:10px}.mapbox{right:12px;bottom:18px}.mapbox canvas{width:92px;height:92px}.help{left:12px;bottom:17px;font-size:9px;padding:7px 9px}.touch{display:flex;bottom:128px}.touch button{width:44px;height:44px}.toast{top:60px;font-size:10px;white-space:nowrap}}
</style></head><body><canvas id="world" aria-label="Open world game"></canvas><div class="brand"><div class="sigil">✳</div><div><strong>WILDBOUND</strong><small>THE GREENWILD FRONTIER</small></div></div><div class="hud"><div class="chip">DAY <b id="day">01</b></div><div class="chip">✧ <b id="count">0</b> / 5</div></div><section class="quest"><div class="eyebrow">FIELD JOURNAL · 01</div><h1>Light the old beacons</h1><p>Explore the wilds and gather five sunshards to awaken the forest waystones.</p><div class="meter"><i id="progress"></i></div></section><div class="help"><span class="key">W A S D</span> / arrows · move &nbsp; <span class="key">E</span> gather<br>Roam freely. The frontier is yours.</div><div class="mapbox"><canvas id="map"></canvas></div><div class="toast" id="toast">Sunshard gathered</div><div class="touch"><div class="col"><button data-key="w">▲</button><div><button data-key="a">◀</button><button data-key="s">▼</button><button data-key="d">▶</button></div></div></div><script>
(()=>{'use strict';const c=document.querySelector('#world'),ctx=c.getContext('2d'),map=document.querySelector('#map'),mx=map.getContext('2d'),W=1800,H=1800,keys=new Set(),player={x:900,y:900},camera={x:0,y:0};let shards=0,day=1,toastTimer=0;const rand=(n)=>{let x=Math.sin(n*127.1+311.7)*43758.5453;return x-Math.floor(x)};const points=[];for(let i=0;i<165;i++){let x=rand(i+1)*W,y=rand(i+200)*H;points.push({x,y,r:5+rand(i+500)*16,type:rand(i+700)})}const crystals=[];for(let i=0;i<18;i++)crystals.push({x:100+rand(i+900)*1600,y:100+rand(i+1200)*1600,taken:false});const trees=[];for(let i=0;i<350;i++)trees.push({x:rand(i+1800)*W,y:rand(i+2100)*H,s:9+rand(i+2400)*15});function resize(){let d=Math.min(devicePixelRatio||1,2);c.width=innerWidth*d;c.height=innerHeight*d;ctx.setTransform(d,0,0,d,0,0);map.width=252;map.height=252}addEventListener('resize',resize);resize();function notify(text){const t=document.querySelector('#toast');t.textContent=text;t.classList.add('show');clearTimeout(toastTimer);toastTimer=setTimeout(()=>t.classList.remove('show'),1800)}function nearCrystal(){return crystals.find(o=>!o.taken&&Math.hypot(o.x-player.x,o.y-player.y)<56)}function gather(){let o=nearCrystal();if(!o){notify('No sunshard nearby — keep exploring');return}o.taken=true;shards++;document.querySelector('#count').textContent=shards;document.querySelector('#progress').style.width=(shards/5*100)+'%';notify(shards>=5?'The old beacons awaken!':'Sunshard gathered · '+shards+' of 5');if(shards===5)day++}addEventListener('keydown',e=>{let k=e.key.toLowerCase();if(['w','a','s','d','arrowup','arrowdown','arrowleft','arrowright',' '].includes(k))e.preventDefault();keys.add(k);if(k==='e'&&!e.repeat)gather()});addEventListener('keyup',e=>keys.delete(e.key.toLowerCase()));document.querySelectorAll('[data-key]').forEach(b=>{let k=b.dataset.key;b.onpointerdown=e=>{e.preventDefault();keys.add(k)};for(const ev of ['pointerup','pointerleave','pointercancel'])b.addEventListener(ev,()=>keys.delete(k))});function draw(){const vw=innerWidth,vh=innerHeight;let dx=(keys.has('d')||keys.has('arrowright'))-(keys.has('a')||keys.has('arrowleft')),dy=(keys.has('s')||keys.has('arrowdown'))-(keys.has('w')||keys.has('arrowup'));if(dx||dy){let l=Math.hypot(dx,dy);player.x=Math.max(24,Math.min(W-24,player.x+dx/l*3.1));player.y=Math.max(24,Math.min(H-24,player.y+dy/l*3.1))}camera.x=Math.max(0,Math.min(W-vw,player.x-vw/2));camera.y=Math.max(0,Math.min(H-vh,player.y-vh/2));ctx.fillStyle='#253c2c';ctx.fillRect(0,0,vw,vh);ctx.save();ctx.translate(-camera.x,-camera.y);ctx.fillStyle='#304d36';ctx.fillRect(0,0,W,H);for(let i=0;i<points.length;i++){let p=points[i];ctx.fillStyle=p.type>.5?'#38583c':'#2c4834';ctx.beginPath();ctx.ellipse(p.x,p.y,p.r*2.7,p.r*1.6,0,0,7);ctx.fill()}ctx.strokeStyle='#7d7a54';ctx.lineWidth=28;ctx.lineCap='round';ctx.beginPath();ctx.moveTo(-20,1100);ctx.bezierCurveTo(400,1050,350,620,780,700);ctx.bezierCurveTo(1150,770,1090,1180,1840,480);ctx.stroke();ctx.strokeStyle='#a49a69';ctx.lineWidth=2;ctx.stroke();for(const t of trees){ctx.fillStyle='#162d20';ctx.beginPath();ctx.ellipse(t.x+4,t.y+8,t.s*.88,t.s*.48,0,0,7);ctx.fill();ctx.fillStyle='#496d43';ctx.beginPath();ctx.arc(t.x,t.y,t.s,0,7);ctx.fill();ctx.fillStyle='#648052';ctx.beginPath();ctx.arc(t.x-t.s*.24,t.y-t.s*.25,t.s*.53,0,7);ctx.fill()}for(const o of crystals){if(o.taken)continue;let pulse=1+Math.sin(performance.now()/220+o.x)*.12;ctx.shadowColor='#f3d681';ctx.shadowBlur=22;ctx.fillStyle='#f0d47d';ctx.beginPath();ctx.moveTo(o.x,o.y-12*pulse);ctx.lineTo(o.x+8,o.y);ctx.lineTo(o.x,o.y+12*pulse);ctx.lineTo(o.x-8,o.y);ctx.closePath();ctx.fill();ctx.shadowBlur=0}ctx.fillStyle='#cfbf91';ctx.beginPath();ctx.arc(1370,430,23,0,7);ctx.fill();ctx.strokeStyle='#e3d29d';ctx.lineWidth=3;ctx.beginPath();ctx.arc(1370,430,35,0,7);ctx.stroke();ctx.fillStyle='#132119';ctx.beginPath();ctx.arc(player.x,player.y+8,11,0,7);ctx.fill();ctx.fillStyle='#e5c985';ctx.beginPath();ctx.arc(player.x,player.y,8,0,7);ctx.fill();ctx.fillStyle='#fff4c9';ctx.beginPath();ctx.arc(player.x-2,player.y-2,3,0,7);ctx.fill();ctx.restore();let grad=ctx.createRadialGradient(vw/2,vh/2,Math.min(vw,vh)*.25,vw/2,vh/2,Math.max(vw,vh)*.72);grad.addColorStop(0,'#0000');grad.addColorStop(1,'#08120a99');ctx.fillStyle=grad;ctx.fillRect(0,0,vw,vh);mx.fillStyle='#294331';mx.fillRect(0,0,252,252);for(let t of trees){mx.fillStyle='#628054';mx.fillRect(t.x/W*252,t.y/H*252,1.4,1.4)}for(let o of crystals)if(!o.taken){mx.fillStyle='#f1d780';mx.fillRect(o.x/W*252-1,o.y/H*252-1,3,3)}mx.fillStyle='#fff0c1';mx.beginPath();mx.arc(player.x/W*252,player.y/H*252,4,0,7);mx.fill();requestAnimationFrame(draw)}draw();})();
</script></body></html>
HTML
fi

if [[ ! -f "$DIST_DIR/index.html" ]]; then
  echo "Build did not produce $DIST_DIR/index.html" >&2
  exit 1
fi
/usr/bin/time -p mkdir -p "$(dirname "$DEPLOYMENT_FILE")"
/usr/bin/time -p node -e 'const fs=require("node:fs");const path=require("node:path");const data={project:process.argv[1],directory:process.argv[2]};fs.writeFileSync(process.argv[3],JSON.stringify(data)+"\n")' "$PROJECT_DIR" "$DIST_DIR" "$DEPLOYMENT_FILE"

/usr/bin/time -p node - "$DIST_DIR" "$PORT" <<'NODE'
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const root = path.resolve(process.argv[2]);
const port = Number(process.argv[3]);
const mime = { '.html':'text/html; charset=utf-8', '.js':'text/javascript; charset=utf-8', '.css':'text/css; charset=utf-8', '.json':'application/json', '.svg':'image/svg+xml', '.png':'image/png', '.jpg':'image/jpeg', '.webp':'image/webp', '.ico':'image/x-icon' };
const server = http.createServer((req, res) => {
  let pathname;
  try { pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname); } catch { res.writeHead(400).end('Bad request'); return; }
  let file = path.resolve(root, '.' + pathname);
  if (file !== root && !file.startsWith(root + path.sep)) { res.writeHead(403).end('Forbidden'); return; }
  try {
    if (fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
    const body = fs.readFileSync(file);
    res.writeHead(200, { 'Content-Type': mime[path.extname(file)] || 'application/octet-stream', 'Cache-Control':'no-store' });
    res.end(body);
  } catch { res.writeHead(404, { 'Content-Type':'text/plain; charset=utf-8' }).end('Not found'); }
});
server.listen(port, '0.0.0.0', () => console.log(`Serving ${root} on port ${port}`));
for (const signal of ['SIGINT','SIGTERM']) process.on(signal, () => server.close(() => process.exit(0)));
NODE
