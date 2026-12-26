
import * as THREE from './vendor/three.module.js';

const $ = id => document.getElementById(id);
const canvas = $('world');
const mapCanvas = $('minimap');
const mapCtx = mapCanvas.getContext('2d');
const ui = {
  heading:$('heading'), progressBar:$('progressBar'), progressText:$('progressText'), inventoryCount:$('inventoryCount'),
  objectiveList:$('objectiveList'), questTitle:$('questTitle'), questText:$('questText'), interaction:$('interaction'),
  interactTitle:$('interactTitle'), interactSub:$('interactSub'), toast:$('toast'), toastText:$('toastText'),
  staminaBar:$('staminaBar'), location:$('locationName'), startTip:$('startTip'), loading:$('loading')
};
const clamp = (value, min, max) => Math.max(min, Math.min(max, value));
const WORLD = 100;
const hash = (a, b = 0) => {
  const n = Math.sin(a * 127.1 + b * 311.7 + 74.7) * 43758.5453;
  return n - Math.floor(n);
};
const pathPoints = [[0, 9], [5, -12], [27, -39], [-3, -30], [-47, -17], [-16, 16], [20, 28], [38, 47], [6, 26], [0, -88]];
function groundHeight(x, z) {
  const rolling = Math.sin(x * .045 + z * .018) * 1.25 + Math.cos(z * .052 - x * .021) * 1.1;
  const ridge = Math.sin((x + z * .36) * .027) * 2.5;
  const basin = Math.exp(-((x + 2) ** 2 + (z - 4) ** 2) / 950) * -1.3;
  return rolling + ridge + basin;
}
function inClearing(x, z) {
  if (Math.hypot(x + 3, z - 5) < 9 || Math.hypot(x, z + 88) < 7) return true;
  return [[27,-39],[-47,-17],[38,47]].some(([rx, rz]) => Math.hypot(x-rx,z-rz) < 5.5);
}
function distanceToSegment(px, pz, ax, az, bx, bz) {
  const dx = bx - ax, dz = bz - az, length = dx * dx + dz * dz;
  const t = length ? clamp(((px - ax) * dx + (pz - az) * dz) / length, 0, 1) : 0;
  return Math.hypot(px - (ax + t * dx), pz - (az + t * dz));
}
const scene = new THREE.Scene();
scene.background = new THREE.Color('#91a89b');
scene.fog = new THREE.FogExp2('#91a89b', .0082);
const camera = new THREE.PerspectiveCamera(56, innerWidth / innerHeight, .1, 260);
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: false, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, 1.7));
renderer.setSize(innerWidth, innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.12;
const hemi = new THREE.HemisphereLight('#d9e3ce', '#344337', 1.65); scene.add(hemi);
const sun = new THREE.DirectionalLight('#ffe1ad', 2.1);
sun.position.set(-38, 68, 28); sun.castShadow = true;
sun.shadow.mapSize.set(1024, 1024);
sun.shadow.camera.left = -90; sun.shadow.camera.right = 90; sun.shadow.camera.top = 90; sun.shadow.camera.bottom = -90;
sun.shadow.bias = -.00025; scene.add(sun);

const terrainGeometry = new THREE.BufferGeometry();
const terrainPositions = [], terrainColors = [], terrainIndices = [];
const terrainCount = 150, terrainSpan = 220, terrainStep = terrainSpan / terrainCount;
const terrainColor = new THREE.Color();
for (let iz = 0; iz <= terrainCount; iz++) for (let ix = 0; ix <= terrainCount; ix++) {
  const x = -terrainSpan/2 + ix*terrainStep, z = -terrainSpan/2 + iz*terrainStep;
  const y = groundHeight(x,z);
  terrainPositions.push(x,y,z);
  const variation = hash(Math.floor(x*2),Math.floor(z*2));
  terrainColor.set(variation > .52 ? '#526b4d' : '#5d7452');
  terrainColor.offsetHSL(0, 0, clamp(y*.008 + (variation-.5)*.11, -.11, .1));
  terrainColors.push(terrainColor.r,terrainColor.g,terrainColor.b);
  if (ix < terrainCount && iz < terrainCount) {
    const a = iz*(terrainCount+1)+ix, b=a+1, c=a+terrainCount+1, d=c+1;
    terrainIndices.push(a,c,b,b,c,d);
  }
}
terrainGeometry.setAttribute('position',new THREE.Float32BufferAttribute(terrainPositions,3));
terrainGeometry.setAttribute('color',new THREE.Float32BufferAttribute(terrainColors,3));
terrainGeometry.setIndex(terrainIndices); terrainGeometry.computeVertexNormals();
const ground = new THREE.Mesh(terrainGeometry,new THREE.MeshStandardMaterial({vertexColors:true,roughness:1}));
ground.receiveShadow=true; scene.add(ground);

const trunkMat = new THREE.MeshStandardMaterial({color:'#594634',roughness:1});
const barkLight = new THREE.MeshStandardMaterial({color:'#725941',roughness:1});
const foliageMats = ['#263e35','#314b3b','#3d5941','#4b6346'].map(color => new THREE.MeshStandardMaterial({color,roughness:.95,flatShading:true}));
const obstacleTrees = [];
function addTree(x,z,seed,scale=1) {
  const g = new THREE.Group(); g.position.set(x,groundHeight(x,z),z); g.rotation.y=seed*Math.PI*2; g.scale.setScalar(scale);
  const h=4.4+seed*2.2, trunk=new THREE.Mesh(new THREE.CylinderGeometry(.17,.34,h*.56,7),trunkMat);
  trunk.position.y=h*.28; trunk.castShadow=true; trunk.receiveShadow=true; g.add(trunk);
  for(let tier=0;tier<3;tier++) {
    const r=(1.9-tier*.36)*(0.85+seed*.25), height=2.8-tier*.12;
    const crown=new THREE.Mesh(new THREE.ConeGeometry(r,height,7,1),foliageMats[Math.floor(seed*foliageMats.length)%foliageMats.length]);
    crown.position.y=h*.42+tier*1.2; crown.castShadow=true; crown.receiveShadow=true; g.add(crown);
  }
  scene.add(g); obstacleTrees.push({x,z,r:1.25*scale});
}
let treeIndex=0;
for(let i=0;i<720;i++) {
  const x=(hash(i,3)*2-1)*96, z=(hash(i,9)*2-1)*96;
  if(inClearing(x,z)) continue;
  let nearTrail=false;
  for(let j=0;j<pathPoints.length-1;j++) if(distanceToSegment(x,z,...pathPoints[j],...pathPoints[j+1])<3.2){nearTrail=true;break;}
  if(nearTrail) continue;
  if(hash(i,5)>.46) continue;
  const size=.68+hash(i,15)*.7;
  addTree(x,z,hash(i,17),size); treeIndex++;
}
// Scattered understory boulders soften the trail edges without blocking landmarks.
const rockMat = new THREE.MeshStandardMaterial({color:'#727967',roughness:1,flatShading:true});
for(let i=0;i<48;i++) {
  const x=(hash(i,31)*2-1)*88,z=(hash(i,35)*2-1)*88;
  if(inClearing(x,z)||pathPoints.slice(0,-1).some((p,j)=>distanceToSegment(x,z,...p,...pathPoints[j+1])<2.4)) continue;
  const rock=new THREE.Mesh(new THREE.DodecahedronGeometry(.35+hash(i,38)*.65,0),rockMat);
  rock.position.set(x,groundHeight(x,z)+.25,z); rock.scale.y=.58; rock.rotation.set(hash(i,39),hash(i,40)*3,hash(i,41)); rock.castShadow=true;rock.receiveShadow=true;scene.add(rock);
}

const pathMat = new THREE.MeshStandardMaterial({ color: '#b0a17b', roughness: 1, side: THREE.DoubleSide });
function buildTrail(points) {
  const curve = new THREE.CatmullRomCurve3(points.map(([x, z]) => new THREE.Vector3(x, groundHeight(x, z) + .045, z)));
  const divisions = 240, width = 1.25, positions = [], indices = [];
  for (let i = 0; i <= divisions; i++) {
    const t = i / divisions, point = curve.getPoint(t), tangent = curve.getTangent(t);
    const side = new THREE.Vector3(-tangent.z, 0, tangent.x).normalize().multiplyScalar(width * (.8 + .2 * Math.sin(t * 88)));
    positions.push(point.x + side.x, groundHeight(point.x + side.x, point.z + side.z) + .065, point.z + side.z);
    positions.push(point.x - side.x, groundHeight(point.x - side.x, point.z - side.z) + .065, point.z - side.z);
    if (i < divisions) { const a = i * 2; indices.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
  }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3)); geo.setIndex(indices); geo.computeVertexNormals();
  const trail = new THREE.Mesh(geo, pathMat); trail.receiveShadow = true; scene.add(trail);
}
buildTrail(pathPoints);

const relics = [
  { x: 27, z: -39, name: 'Sunwake stone', color: '#f0cc86', found: false },
  { x: -47, z: -17, name: 'Mossheart stone', color: '#a7d1a0', found: false },
  { x: 38, z: 47, name: 'Tideglass stone', color: '#93c6c0', found: false }
];
const relicMeshes = [];
const relicMaterial = new THREE.MeshStandardMaterial({ color: '#b8d5b6', roughness: .32, metalness: .12, emissive: '#6f9b7b', emissiveIntensity: .65, flatShading: true });
const goldMaterial = new THREE.MeshStandardMaterial({ color: '#d8b56c', roughness: .38, metalness: .45, emissive: '#87612b', emissiveIntensity: .22 });
const markerMaterial = new THREE.MeshBasicMaterial({ color: '#f3d68e', transparent: true, opacity: .12, side: THREE.DoubleSide, depthWrite: false });
function buildWaystone(relic, index) {
  const baseY = groundHeight(relic.x, relic.z), group = new THREE.Group();
  group.position.set(relic.x, baseY, relic.z);
  const plinth = new THREE.Mesh(new THREE.CylinderGeometry(.92, 1.08, .34, 7), new THREE.MeshStandardMaterial({ color: '#687663', roughness: .9, flatShading: true }));
  plinth.position.y = .17; plinth.castShadow = true; plinth.receiveShadow = true; group.add(plinth);
  const foot = new THREE.Mesh(new THREE.CylinderGeometry(.58, .76, .38, 6), relicMaterial); foot.position.y = .48; foot.castShadow = true; group.add(foot);
  const stone = new THREE.Mesh(new THREE.CylinderGeometry(.12, .5, 2.25, 5, 1), relicMaterial);
  stone.position.y = 1.72; stone.rotation.y = index * .7; stone.castShadow = true; group.add(stone);
  const ring = new THREE.Mesh(new THREE.TorusGeometry(.7, .055, 6, 24), goldMaterial);
  ring.rotation.x = Math.PI / 2; ring.position.y = .44; group.add(ring);
  const crystal = new THREE.Mesh(new THREE.OctahedronGeometry(.34, 0), new THREE.MeshStandardMaterial({ color: relic.color, emissive: relic.color, emissiveIntensity: .9, roughness: .2, metalness: .1 }));
  crystal.position.y = 3.02; crystal.rotation.set(.2, .4, .2); crystal.castShadow = true; group.add(crystal);
  const halo = new THREE.Mesh(new THREE.TorusGeometry(.56, .018, 5, 40), new THREE.MeshBasicMaterial({ color: relic.color, transparent: true, opacity: .72 }));
  halo.rotation.x = Math.PI / 2; halo.position.y = 2.65; group.add(halo);
  const light = new THREE.PointLight(relic.color, 2, 14, 2); light.position.y = 2.2; group.add(light);
  const beacon = new THREE.Mesh(new THREE.CylinderGeometry(.035, .08, 12, 8, 1, true), markerMaterial.clone()); beacon.material.color.set(relic.color); beacon.position.y = 8; group.add(beacon);
  scene.add(group); relicMeshes.push({ group, crystal, halo, beacon, light, relic, baseY });
}
relics.forEach(buildWaystone);

const portal = { x: 0, z: -88, active: false };
const portalGroup = new THREE.Group();
portalGroup.position.set(portal.x, groundHeight(portal.x, portal.z), portal.z);
const portalStone = new THREE.MeshStandardMaterial({ color: '#697868', roughness: .92, flatShading: true });
for (const side of [-1, 1]) {
  const pillar = new THREE.Mesh(new THREE.CylinderGeometry(.48, .64, 4.1, 7), portalStone);
  pillar.position.set(side * 1.7, 2.05, 0); pillar.castShadow = true; pillar.receiveShadow = true; portalGroup.add(pillar);
  const cap = new THREE.Mesh(new THREE.BoxGeometry(1.25, .38, 1.2), goldMaterial); cap.position.set(side * 1.7, 4.15, 0); cap.castShadow = true; portalGroup.add(cap);
}
const arch = new THREE.Mesh(new THREE.TorusGeometry(1.7, .38, 7, 12, Math.PI), portalStone);
arch.position.y = 4.15; arch.rotation.z = Math.PI; arch.castShadow = true; portalGroup.add(arch);
const portalRing = new THREE.Mesh(new THREE.TorusGeometry(1.35, .035, 7, 36), new THREE.MeshBasicMaterial({ color: '#d6c18b', transparent: true, opacity: .4 }));
portalRing.position.y = 2.2; portalGroup.add(portalRing);
const portalCore = new THREE.Mesh(new THREE.CircleGeometry(1.3, 32), new THREE.MeshBasicMaterial({ color: '#87b6a0', transparent: true, opacity: .16, side: THREE.DoubleSide, depthWrite: false }));
portalCore.position.set(0, 2.2, -.06); portalGroup.add(portalCore);
const portalLight = new THREE.PointLight('#9bcdb3', .35, 12, 2); portalLight.position.y = 2.5; portalGroup.add(portalLight);
scene.add(portalGroup);

function buildCamp() {
  const g = new THREE.Group(); g.position.set(-3, groundHeight(-3, 5), 5);
  const canvasMaterial = new THREE.MeshStandardMaterial({ color: '#c29b62', roughness: 1, side: THREE.DoubleSide });
  const tent = new THREE.Mesh(new THREE.ConeGeometry(1.6, 2.15, 4, 1, true), canvasMaterial);
  tent.rotation.y = Math.PI / 4; tent.position.set(-2.2, 1.08, -1); tent.castShadow = true; g.add(tent);
  const entrance = new THREE.Mesh(new THREE.ConeGeometry(.7, 1.48, 3, 1, true), new THREE.MeshStandardMaterial({ color: '#554b3a', roughness: 1, side: THREE.DoubleSide }));
  entrance.rotation.set(Math.PI, Math.PI / 4, 0); entrance.position.set(-2.2, .76, -2.53); g.add(entrance);
  const bedroll = new THREE.Mesh(new THREE.CylinderGeometry(.32, .32, 1.65, 8), new THREE.MeshStandardMaterial({ color: '#687c65', roughness: 1 }));
  bedroll.rotation.z = Math.PI / 2; bedroll.position.set(-2.2, .27, -.6); g.add(bedroll);
  for (const [x, z] of [[1.4, 1.2], [2, .8], [1.7, 1.8], [-.6, 2.5], [.2, 3]]) {
    const log = new THREE.Mesh(new THREE.CylinderGeometry(.09, .12, 1.05, 7), trunkMat);
    log.rotation.z = Math.PI / 2; log.rotation.y = hash(x, z) * .3; log.position.set(x, .19, z); log.castShadow = true; g.add(log);
  }
  const firePit = new THREE.Mesh(new THREE.CylinderGeometry(.68, .76, .2, 12), new THREE.MeshStandardMaterial({ color: '#656553', roughness: 1 }));
  firePit.position.set(1.7, .1, 1.5); g.add(firePit);
  const ember = new THREE.Mesh(new THREE.ConeGeometry(.25, .85, 5), new THREE.MeshBasicMaterial({ color: '#e6914f' }));
  ember.position.set(1.7, .55, 1.5); g.add(ember);
  const flame = new THREE.Mesh(new THREE.ConeGeometry(.17, .6, 5), new THREE.MeshBasicMaterial({ color: '#f5cb76' }));
  flame.position.set(1.7, .62, 1.5); g.add(flame);
  const fireLight = new THREE.PointLight('#e99a59', 1.7, 8, 2); fireLight.position.set(1.7, .9, 1.5); g.add(fireLight);
  const crate = new THREE.Mesh(new THREE.BoxGeometry(.78, .62, .7), new THREE.MeshStandardMaterial({ color: '#806748', roughness: 1 }));
  crate.position.set(2.7, .31, -1); crate.rotation.y = .3; crate.castShadow = true; g.add(crate);
  const cup = new THREE.Mesh(new THREE.CylinderGeometry(.12, .1, .25, 7), new THREE.MeshStandardMaterial({ color: '#bd8b54', roughness: .7 }));
  cup.position.set(2.7, .76, -1); g.add(cup);
  scene.add(g);
  return { fireLight, ember, flame, tent };
}
const camp = buildCamp();

function addGrassTuft(x, z, seed) {
  const material = new THREE.MeshStandardMaterial({ color: seed > .5 ? '#9b9b66' : '#8b9a6c', roughness: 1, side: THREE.DoubleSide });
  const group = new THREE.Group(); group.position.set(x, groundHeight(x, z), z); group.rotation.y = seed * 6;
  for (let i = 0; i < 3; i++) {
    const blade = new THREE.Mesh(new THREE.ConeGeometry(.07, .48 + seed * .22, 3), material);
    blade.position.set((i - 1) * .12, .22, 0); blade.rotation.z = (i - 1) * .22; group.add(blade);
  }
  scene.add(group);
}
for (let i = 0; i < 85; i++) {
  const a = hash(i, 8) * Math.PI * 2, r = 7 + hash(i, 21) * 12;
  const x = Math.cos(a) * r - 3, z = Math.sin(a) * r + 5;
  if (!inClearing(x, z)) addGrassTuft(x, z, hash(i, 12));
}

const player = { x: 0, z: 9, yaw: 0, pitch: -.16, stamina: 100 };
const keys = {};
let joyX = 0, joyY = 0, draggingLook = false, lastPointer = { x: 0, y: 0 }, foundCount = 0;
let nearby = null, toastTimer = 0;

const playerShadow = new THREE.Mesh(new THREE.CircleGeometry(.48, 24), new THREE.MeshBasicMaterial({ color: '#1d2a21', transparent: true, opacity: .28, depthWrite: false }));
playerShadow.rotation.x = -Math.PI / 2; scene.add(playerShadow);

function showToast(text) {
  ui.toastText.textContent = text; ui.toast.classList.add('show');
  clearTimeout(toastTimer); toastTimer = setTimeout(() => ui.toast.classList.remove('show'), 2600);
}

function interact() {
  if (!nearby) return;
  if (nearby.type === 'relic') {
    const relic = nearby.relic;
    if (relic.found) return;
    relic.found = true; foundCount++;
    const mesh = relicMeshes.find(item => item.relic === relic);
    mesh.group.scale.set(.001, .001, .001);
    ui.progressBar.style.width = `${foundCount / 3 * 100}%`;
    ui.progressText.textContent = `${foundCount} / 3`;
    ui.inventoryCount.innerHTML = `${foundCount} <small>/ 3</small>`;
    ui.objectiveList.innerHTML = relics.map((item, i) => `<span class="objective ${item.found ? 'done' : i === foundCount ? 'active' : ''}"><i></i>${item.found ? item.name : ['Seek the first glimmer', 'Follow the eastern light', 'Search the western ridge'][i]}</span>`).join('');
    showToast(`${relic.name} restored · ${foundCount} of 3`);
    if (foundCount === 3) {
      portal.active = true;
      ui.questTitle.textContent = 'The heart remembers'; ui.questText.textContent = 'The old portal at the northern trail has awakened.';
      ui.objectiveList.innerHTML = '<span class="objective active"><i></i> Return to the ancient portal</span>';
      portalLight.intensity = 2.8; portalRing.material.opacity = 1; portalCore.material.opacity = .34;
    }
  } else if (nearby.type === 'portal' && portal.active) {
    showToast('The Wildwood is restored — your journey continues');
    ui.questTitle.textContent = 'Wildwood restored'; ui.questText.textContent = 'The valley breathes again. Wander wherever the old trail leads.';
  } else if (nearby.type === 'portal') {
    showToast(`${3 - foundCount} waystone${3 - foundCount === 1 ? '' : 's'} remain to awaken the portal`);
  }
}

window.addEventListener('keydown', event => {
  keys[event.code] = true;
  if (event.code === 'KeyE') interact();
  if (event.code === 'Escape') document.exitPointerLock?.();
});
window.addEventListener('keyup', event => { keys[event.code] = false; });
canvas.addEventListener('pointerdown', event => { draggingLook = true; lastPointer = { x: event.clientX, y: event.clientY }; canvas.setPointerCapture?.(event.pointerId); });
canvas.addEventListener('pointermove', event => {
  if (!draggingLook) return;
  const dx = event.clientX - lastPointer.x, dy = event.clientY - lastPointer.y;
  lastPointer = { x: event.clientX, y: event.clientY }; player.yaw -= dx * .004; player.pitch = clamp(player.pitch - dy * .0025, -.48, .24);
});
canvas.addEventListener('pointerup', () => { draggingLook = false; });
canvas.addEventListener('contextmenu', event => event.preventEvent?.());

const joystick = $('joystick'), joyKnob = $('joyKnob');
let joyActive = false;
function updateJoy(event) {
  if (!joyActive) return;
  const rect = joystick.getBoundingClientRect();
  let dx = event.clientX - (rect.left + rect.width / 2), dy = event.clientY - (rect.top + rect.height / 2);
  const dist = Math.hypot(dx, dy), max = 38;
  if (dist > max) { dx = dx / dist * max; dy = dy / dist * max; }
  joyX = dx / max; joyY = dy / max; joyKnob.style.transform = `translate(${dx}px,${dy}px)`;
}
joystick.addEventListener('pointerdown', event => { joyActive = true; joystick.setPointerCapture(event.pointerId); updateJoy(event); });
joystick.addEventListener('pointermove', updateJoy);
function endJoy() { joyActive = false; joyX = 0; joyY = 0; joyKnob.style.transform = 'translate(0,0)'; }
joystick.addEventListener('pointerup', endJoy); joystick.addEventListener('pointercancel', endJoy);
$('actionButton').addEventListener('pointerdown', event => { event.preventDefault(); interact(); });
$('dismissTip').addEventListener('click', () => ui.startTip.classList.add('hidden'));
$('mapToggle').addEventListener('click', () => showToast('Map: follow the gold trail glimmers'));

function resolveCollisions(nx, nz) {
  if (Math.abs(nx) > WORLD - 5 || Math.abs(nz) > WORLD - 5) return [player.x, player.z];
  for (const obstacle of obstacleTrees) {
    const dx = nx - obstacle.x, dz = nz - obstacle.z;
    if (dx * dx + dz * dz < obstacle.r * obstacle.r) return [player.x, player.z];
  }
  return [nx, nz];
}

function updateMap() {
  const w = mapCanvas.width, h = mapCanvas.height, scale = w / (WORLD * 2 * 1.08), cx = w / 2, cy = h / 2;
  mapCtx.clearRect(0, 0, w, h);
  mapCtx.fillStyle = 'rgba(18,43,38,.72)'; mapCtx.beginPath(); mapCtx.ellipse(cx, cy, w * .47, h * .43, 0, 0, Math.PI * 2); mapCtx.fill();
  mapCtx.strokeStyle = 'rgba(191,187,145,.22)'; mapCtx.lineWidth = 1;
  for (let r = 25; r < w * .48; r += 26) { mapCtx.beginPath(); mapCtx.ellipse(cx, cy, r, r * .75, 0, 0, Math.PI * 2); mapCtx.stroke(); }
  mapCtx.strokeStyle = 'rgba(220,208,157,.38)'; mapCtx.lineWidth = 3; mapCtx.beginPath();
  pathPoints.forEach(([x, z], i) => { const px = cx + x * scale, py = cy + z * scale; i ? mapCtx.lineTo(px, py) : mapCtx.moveTo(px, py); }); mapCtx.stroke();
  relics.forEach(relic => { if (relic.found) return; mapCtx.fillStyle = '#dabe78'; mapCtx.beginPath(); mapCtx.arc(cx + relic.x * scale, cy + relic.z * scale, 3.5, 0, Math.PI * 2); mapCtx.fill(); });
  mapCtx.save(); mapCtx.translate(cx + player.x * scale, cy + player.z * scale); mapCtx.rotate(-player.yaw);
  mapCtx.fillStyle = '#ecf0d7'; mapCtx.beginPath(); mapCtx.moveTo(0, -5); mapCtx.lineTo(3.7, 4); mapCtx.lineTo(0, 2); mapCtx.lineTo(-3.7, 4); mapCtx.closePath(); mapCtx.fill(); mapCtx.restore();
}

let previous = performance.now();
function animate(now) {
  const dt = Math.min((now - previous) / 1000, .05); previous = now;
  let forward = (keys.KeyW ? 1 : 0) - (keys.KeyS ? 1 : 0) - joyY;
  let strafe = (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0) + joyX;
  const magnitude = Math.hypot(forward, strafe);
  if (magnitude > 1) { forward /= magnitude; strafe /= magnitude; }
  const sprint = keys.ShiftLeft || keys.ShiftRight;
  let speed = sprint && player.stamina > 5 ? 7.2 : 4.1;
  if (magnitude > 0.02) {
    if (sprint) player.stamina = Math.max(0, player.stamina - dt * 17); else player.stamina = Math.min(100, player.stamina + dt * 8);
  } else player.stamina = Math.min(100, player.stamina + dt * 12);
  const sx = Math.sin(player.yaw), cx = Math.cos(player.yaw);
  const dx = (cx * strafe + sx * forward) * speed * dt;
  const dz = (-sx * strafe + cx * forward) * speed * dt;
  [player.x, player.z] = resolveCollisions(player.x + dx, player.z + dz);
  const ground = groundHeight(player.x, player.z);
  playerShadow.position.set(player.x, ground + .04, player.z);

  const targetX = player.x - Math.sin(player.yaw) * 8.2;
  const targetZ = player.z - Math.cos(player.yaw) * 8.2;
  const targetY = ground + 4.6 + player.pitch * 5;
  camera.position.lerp(new THREE.Vector3(targetX, targetY, targetZ), 1 - Math.pow(.001, dt));
  const look = new THREE.Vector3(player.x + Math.sin(player.yaw) * 12, ground + 1.65 + player.pitch * 8, player.z + Math.cos(player.yaw) * 12);
  camera.lookAt(look);

  let nearest = null, nearestDistance = 3.6;
  for (const mesh of relicMeshes) {
    const distance = Math.hypot(player.x - mesh.relic.x, player.z - mesh.relic.z);
    mesh.crystal.rotation.y += dt * .9; mesh.crystal.position.y = 3.02 + Math.sin(now * .002 + mesh.relic.x) * .09;
    mesh.halo.rotation.z += dt * .35;
    if (!mesh.relic.found && distance < nearestDistance) { nearestDistance = distance; nearest = { type: 'relic', relic: mesh.relic }; }
  }
  if (!portal.active) portalCore.material.opacity = .12 + Math.sin(now * .0017) * .04;
  else portalCore.material.opacity = .34 + Math.sin(now * .002) * .08;
  portalRing.rotation.z += dt * .12;
  const portalDistance = Math.hypot(player.x - portal.x, player.z - portal.z);
  if (portalDistance < 4.2) nearest = { type: 'portal' };

  if (nearest !== nearby) {
    nearby = nearest;
    ui.interaction.classList.toggle('show', !!nearby);
    if (nearby?.type === 'relic') { ui.interactTitle.textContent = nearby.relic.name; ui.interactSub.textContent = 'Press to gather'; }
    if (nearby?.type === 'portal') { ui.interactTitle.textContent = portal.active ? 'Ancient portal' : 'Dormant portal'; ui.interactSub.textContent = portal.active ? 'Press to awaken the wilds' : 'Three waystones are needed'; }
  }

  camp.fireLight.intensity = 1.4 + Math.sin(now * .008) * .28 + Math.random() * .16;
  camp.ember.scale.y = .9 + Math.sin(now * .011) * .12;
  camp.flame.scale.y = .9 + Math.sin(now * .015) * .18;
  ui.heading.textContent = `${(((-player.yaw * 180 / Math.PI) % 360 + 360) % 360).toFixed(0).padStart(3, '0')}°`;
  ui.staminaBar.style.width = `${player.stamina}%`;
  ui.location.textContent = player.z < -55 ? 'The Ancient North' : player.x < -36 ? 'Mossheart Ridge' : player.x > 30 && player.z > 25 ? 'Tideglass Reach' : 'Mosslight Valley';
  updateMap();
  renderer.render(scene, camera);
  requestAnimationFrame(animate);
}

function resize() {
  camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); renderer.setSize(innerWidth, innerHeight); renderer.setPixelRatio(Math.min(devicePixelRatio || 1, 1.7));
}
window.addEventListener('resize', resize);

setTimeout(() => ui.loading.classList.add('done'), 650);
showToast('Follow the trail · gather the three lost stones');
requestAnimationFrame(animate);

