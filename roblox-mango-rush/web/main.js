// Coin Runner, version navigateur : affichage, commandes, interface et sons.
import * as T from 'three';
import { Sky } from 'three/Sky';
import { Sim, Config } from './sim.js';
import { loadKit, surface } from './decor.js';
import { Intro } from './intro.js';
import { Ranking } from './classement.js';
import { Gifts } from './cadeaux.js';
import { Human, Moves, POSES } from './humain.js';

const $ = id => document.getElementById(id);
const LW = Config.LANE_WIDTH, CHUNK = 120, CHUNKS = 6;
const phone = matchMedia('(pointer:coarse)').matches;

// ===== Sauvegarde (dans ce navigateur seulement) =====
const KEY = 'coin-runner-v1';
const save = { coins: 0, boards: Config.START_BOARDS, levels: { repel: 0, sneakers: 0, slow: 0, jet: 0 }, times: [], pseudo: '', film: false, owned: ['ninja'], skin: 'ninja', cape: null, gifts: {}, received: { coins: 0, boards: 0 } };
try {
  const old = JSON.parse(localStorage.getItem(KEY) ?? '{}');
  Object.assign(save, old, { levels: { ...save.levels, ...old.levels } });
} catch { /* premiere visite, ou stockage bloque */ }
const store = () => { try { localStorage.setItem(KEY, JSON.stringify(save)); } catch { /* tant pis */ } };
const number = n => String(Math.floor(n)).replace(/\B(?=(\d{3})+$)/g, ' ');
const clock = h => `${Math.floor(h / 6000)}:${String(Math.floor(h / 100) % 60).padStart(2, '0')}.${String(h % 100).padStart(2, '0')}`;

// ===== Sons =====
let audio;
function sound(from, to, time, type = 'square', volume = .08) {
  if (audio?.state !== 'running') return;
  const o = audio.createOscillator(), g = audio.createGain(), t = audio.currentTime;
  o.type = type;
  o.frequency.setValueAtTime(from, t);
  o.frequency.exponentialRampToValueAtTime(to, t + time);
  g.gain.setValueAtTime(volume, t);
  g.gain.exponentialRampToValueAtTime(.001, t + time);
  o.connect(g).connect(audio.destination);
  o.start(t);
  o.stop(t + time);
}

// Vrais enregistrements (voir sons/LICENCE.txt), prets avant la premiere course
const SAMPLES = { pas: 6, bois: 4, saut: 2, chute: 2, glisse: 0, piece: 0 }, samples = {}, lastPick = {};
const files = Object.entries(SAMPLES).flatMap(([name, n]) => (n ? Array.from({ length: n }, (_, i) => name + (i + 1)) : [name]))
  .map(file => [file, fetch(`./sons/${file}.wav`).then(r => (r.ok ? r.arrayBuffer() : null)).catch(() => null)]);
async function decodeSamples() {
  for (const [file, loading] of files.splice(0)) {
    const bytes = await loading;
    if (bytes) samples[file] = await audio.decodeAudioData(bytes).catch(() => null);
  }
}
// Joue un enregistrement : jamais deux fois le meme de suite, hauteur et force un peu differentes
function sample(name, volume = 1, rate = 1, side = 0) {
  if (audio?.state !== 'running') return;
  let file = name;
  if (SAMPLES[name]) {
    let n = Math.floor(Math.random() * SAMPLES[name]);
    if (n === lastPick[name]) n = (n + 1) % SAMPLES[name];
    lastPick[name] = n;
    file += n + 1;
  }
  if (!samples[file]) return;
  const s = audio.createBufferSource(), g = audio.createGain();
  s.buffer = samples[file];
  s.playbackRate.value = rate * (.95 + Math.random() * .1);
  g.gain.value = volume * (.85 + Math.random() * .15);
  s.connect(g);
  if (side && audio.createStereoPanner) {
    const p = audio.createStereoPanner();
    p.pan.value = side;
    g.connect(p).connect(audio.destination);
  } else g.connect(audio.destination);
  s.start();
}

// ===== Chargement =====
const progress = v => $('charge').children[1].style.setProperty('--v', v + '%');
const fail = e => { $('charge').lastElementChild.textContent = 'Le jeu n\'a pas pu démarrer sur cet appareil. Recharge la page ou essaie un autre navigateur.'; console.error(e); };
function units() {
  document.documentElement.style.fontSize = 10 * Math.max(.5, Math.min(1.4, innerWidth / 560, innerHeight / 640)) + 'px';
}
units();

async function start() {
  const renderer = new T.WebGLRenderer({ canvas: $('vue'), antialias: !phone, powerPreference: 'high-performance' });
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = T.PCFShadowMap;
  renderer.toneMapping = T.ACESFilmicToneMapping;
  renderer.toneMappingExposure = .72;
  let ratio = Math.min(devicePixelRatio, phone ? 1.5 : 1.75);

  const response = await fetch('world.json');
  if (!response.ok) throw new Error('world.json ' + response.status);
  const reader = response.body.getReader(), pieces = [];
  for (let size = 0; ;) {
    const { done, value } = await reader.read();
    if (done) break;
    pieces.push(value);
    size += value.length;
    progress(Math.min(70, size / 39e5 * 70));
  }
  const data = JSON.parse(await new Blob(pieces).text());
  await Promise.allSettled(['20px Tag', '20px Titre', '20px Texte'].map(f => document.fonts.load(f)));
  const images = await Promise.all(['g1.png', 'g2.png', 'g3.png'].map(async f => {
    const map = await new T.TextureLoader().loadAsync(f);
    map.wrapS = map.wrapT = T.RepeatWrapping;
    map.anisotropy = 4;
    return map;
  }));
  progress(75);

  const scene = new T.Scene(), camera = new T.PerspectiveCamera(60, 1, .5, 3000);
  scene.fog = new T.FogExp2('#e0a088', .0022);

  // ciel calcule une fois, puis garde comme image
  const sky = new Sky(), skyScene = new T.Scene(), u = sky.material.uniforms;
  sky.scale.setScalar(900);
  u.mieCoefficient.value = .0125; u.rayleigh.value = 2.6;
  u.sunPosition.value.set(.35, .16, -1).normalize();
  skyScene.add(sky);
  const pmrem = new T.PMREMGenerator(renderer);
  scene.environment = pmrem.fromScene(skyScene, 0, .1, 2000).texture;
  scene.environmentIntensity = .3;
  const cube = new T.WebGLCubeRenderTarget(512, { type: T.HalfFloatType });
  new T.CubeCamera(.1, 2000, cube).update(renderer, skyScene);
  scene.background = cube.texture;

  const sunDir = new T.Vector3(.8, .5, -.35).normalize();
  const sunRight = new T.Vector3(0, 1, 0).cross(sunDir).normalize(), sunUp = sunDir.clone().cross(sunRight);
  const sun = new T.DirectionalLight('#ffb070', 3.4);
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, { left: -95, right: 95, top: 95, bottom: -95, far: 420 });
  sun.shadow.mapSize.setScalar(phone ? 1536 : 3072);
  sun.shadow.bias = -.0006;
  sun.shadow.normalBias = .12;
  scene.add(sun, sun.target, new T.HemisphereLight('#c8a8d8', '#a08c90', 3.2));

  const kit = await loadKit(data, images);
  const chunks = [];
  for (const parts of data.chunks) {
    const o = kit.build(kit.bake(parts));
    chunks.push(o);
    scene.add(o);
    progress(75 + chunks.length * 3);
    await new Promise(r => setTimeout(r));
  }
  const skin = surface({ side: T.DoubleSide }); // a part : clignote quand on est invincible
  const runner = new Human(kit, data.runner, skin), guard = new Human(kit, data.guard);
  const skate = kit.build(kit.bake(data.skate)), jet = kit.build(kit.bake(data.jet));
  jet.matrixAutoUpdate = skate.matrixAutoUpdate = false;
  const moves = new Moves(), K = runner.scale / .88; // skate et jetpack suivent la taille du perso
  const flames = [-1, 1].map(s => {
    const f = new T.Mesh(new T.ConeGeometry(.34, 1.8, 10).rotateX(Math.PI), new T.MeshBasicMaterial({ color: '#ffa030', transparent: true, opacity: .85 }));
    f.position.set(s * .5 * K, -2 * K, K);
    f.scale.setScalar(K);
    jet.add(f);
    return f;
  });
  scene.add(runner.group, guard.group, skate, jet);

  // ===== Tenue =====
  let creator = false, gifts, tab = 'bonus', tried = {}, showYaw = Math.PI; // tried : ce qu'on essaie dans la boutique
  const worn = { skin: 'ninja', cape: '' };
  const has = id => save.owned.includes(id) || save.gifts[id] === true || (creator && (id === 'createur' || id === 'cc'));
  // la cape Creator est mise d'office tant que le createur n'a rien choisi
  const chosen = kind => kind === 'skin' ? (has(save.skin) ? save.skin : 'ninja') : has(save.cape) ? save.cape : save.cape === null && creator ? 'createur' : '';
  function dress() {
    const skinId = tried.skin ?? chosen('skin'), cape = tried.cape ?? chosen('cape');
    if (skinId !== worn.skin) runner.dress('body', data.skins[worn.skin = skinId]);
    if (cape !== worn.cape) { runner.dress('cape', data.capes[worn.cape = cape] ?? []); runner.gust = 1; }
  }
  // etiquettes au-dessus de la tete : Creator (createur du jeu) et CC (cape CC)
  const makeTag = (word, crowned, from, to) => {
    const c = document.createElement('canvas'), g = c.getContext('2d');
    c.width = 1024; c.height = 352;
    g.font = `${crowned ? 170 : 250}px Titre,Texte,sans-serif`;
    g.textBaseline = 'middle';
    g.lineJoin = 'round';
    const room = crowned ? 205 : 0, w = g.measureText(word).width, left = (1024 - w - room) / 2, x = left + room;
    const crown = new Path2D('M-82 62h164l20-122-54 40-48-78-48 78-54-40z');
    const shade = (from, to, a, b) => { const k = g.createLinearGradient(0, a, 0, b); k.addColorStop(.15, from); k.addColorStop(.85, to); return k; };
    // dessin : ombre epaisse vers le bas, gros contour noir, couleur, reflet
    const draw = (stroke, fill) => {
      const black = '#0e0a14';
      for (const dy of [18, 9, 0]) { g.save(); g.translate(0, dy); g.strokeStyle = g.fillStyle = black; g.lineWidth = 40; stroke(); fill(); g.restore(); }
      g.fillStyle = shade(from, to, -85, 85);
      fill();
    };
    g.translate(0, 176);
    g.translate(512, 0); g.rotate(-.05); g.translate(-512, 0);
    draw(() => g.strokeText(word, x, 6), () => g.fillText(word, x, 6));
    if (crowned) {
    g.save();
    g.translate(left + 92, 0);
    g.rotate(-.2);
    draw(() => g.stroke(crown), () => g.fill(crown));
    for (const [cx, cy, color] of [[-44, 30, '#ff4c8c'], [0, 24, '#2ca8ff'], [44, 30, '#ff4c8c']]) { // pierres
      g.beginPath(); g.arc(cx, cy, 15, 0, 7); g.lineWidth = 9; g.strokeStyle = '#0e0a14'; g.fillStyle = color; g.stroke(); g.fill();
    }
    g.restore();
    }
    const map = new T.CanvasTexture(c);
    map.colorSpace = T.SRGBColorSpace;
    const s = new T.Sprite(new T.SpriteMaterial({ map, toneMapped: false, fog: false, depthWrite: false }));
    s.scale.set(4.4, 4.4 * 352 / 1024, 1);
    s.visible = false;
    scene.add(s);
    return s;
  };
  const creatorTag = makeTag('Creator', true, '#ffec46', '#ff7a2c'), ccTag = makeTag('CC', false, '#a4ff7a', '#14c83c');
  // Seul le proprietaire de la page est le createur : c'est Claude qui le dit, pas le joueur
  (async () => {
    const user = await window.claude?.use('user');
    creator = (await user?.isOwner()) === true;
    if (creator) { dress(); if (!$('boutique').hidden) drawShop(); }
  })().catch(e => console.warn(e));

  // pieces : un seul dessin pour toutes
  const coinGroup = kit.bake(data.objs.coin).map(({ g }) => {
    const m = new T.InstancedMesh(g, kit.solid, 400);
    m.frustumCulled = false;
    m.castShadow = true;
    scene.add(m);
    return m;
  });

  // etincelles et poussiere
  const dots = Array.from({ length: 60 }, () => {
    const m = new T.Mesh(new T.IcosahedronGeometry(.16, 0), new T.MeshBasicMaterial({ transparent: true }));
    m.visible = false;
    m.life = 0;
    m.v = new T.Vector3();
    scene.add(m);
    return m;
  });
  function burst(n, color, speed, size) {
    for (const d of dots) {
      if (d.life > 0 || n-- <= 0) continue;
      d.life = 1;
      d.visible = true;
      d.size = size;
      d.material.color.set(color);
      d.position.set(sim.viewX, sim.viewY + (size > 2 ? .3 : 2.5), worldZ(sim.viewZ));
      d.v.set(Math.random() - .5, Math.random() * .8, Math.random() - .5).multiplyScalar(speed);
      d.v.z -= sim.dead ? 0 : sim.speed * .9;
    }
  }

  // ===== Etat =====
  let mode = 'menu', intro = null, sim, origin = 0, views = new Map(), pool = {}, baked = {};
  let landed = 0, guardNear = 0, guardSide = 1, guardPhase = 0, fallen = 0, overIn = 0;
  let camH = 0, camX = 0, wordLeft = 0;
  const worldZ = z => origin - z;

  function newSim() {
    for (const v of views.values()) release(v);
    views.clear();
    origin = 0;
    guardNear = fallen = 0;
    const durations = Object.fromEntries(Config.POWERS.map(p => [p.id, p.base + p.perLevel * save.levels[p.id]]));
    sim = new Sim(Config, { rng: Math.random, durations, boards: save.boards });
  }
  const keyOf = o => o.kind === 'train' ? `train${o.cars}${o.color}${o.moving ? 'm' : ''}` : o.kind + (o.power ?? '');
  function spawn(o) {
    if (o.kind === 'coin') { views.set(o.id, { o }); return; }
    const key = keyOf(o);
    const inst = pool[key]?.pop() ?? kit.build(baked[key] ??= kit.bake(data.objs[key]));
    scene.add(inst);
    views.set(o.id, { o, key, inst });
  }
  function release(v) {
    if (!v.inst) return;
    scene.remove(v.inst);
    (pool[v.key] ??= []).push(v.inst);
  }

  // ===== Interface =====
  const screens = ['menu', 'intro', 'course', 'boutique', 'classement', 'pausee', 'fin'];
  function show(name) {
    for (const s of screens) $(s).hidden = !(s === name || (s === 'course' && name === 'pausee'));
    if (name === 'menu') { mode = 'menu'; newSim(); }
    tried = {};
    if (name === 'boutique') { tab = 'bonus'; drawShop(); }
    dress();
    if (name === 'classement') drawRanking();
    refresh();
  }
  function refresh() {
    for (const e of document.querySelectorAll('[data-pieces]')) e.textContent = number(save.coins);
    for (const e of document.querySelectorAll('[data-record]')) e.textContent = save.times[0] ? clock(save.times[0]) : '-';
  }
  function say(text, seconds = 1.5) {
    $('mot').textContent = text;
    wordLeft = seconds;
    $('mot').animate?.([{ scale: .5 }, { scale: 1.15 }, { scale: 1 }], 260);
  }
  // Onglets : bonus, capes, skins. Une cape ou un skin s'essaie avant d'acheter.
  let picked = null;
  function drawShop() {
    for (const b of document.querySelectorAll('[data-onglet]')) {
      b.className = b.dataset.onglet === tab ? 'orange' : 'gris';
      b.setAttribute('aria-pressed', b.dataset.onglet === tab);
    }
    $('boutique').classList.toggle('essai', tab !== 'bonus');
    $('achat').hidden = tab === 'bonus';
    if (tab !== 'bonus') { drawItems(); return; }
    const rows = [...Config.POWERS.map(p => ({ ...p, level: save.levels[p.id] })), { id: 'board', name: 'Skate', icon: '🛹' }];
    $('rayon').innerHTML = rows.map(p => {
      const price = p.id === 'board' ? Config.BOARD_PRICE : p.level < Config.MAX_LEVEL ? p.price * 2 ** p.level : 0;
      const info = p.id === 'board' ? 'Te protège une fois' : p.desc;
      const color = !price ? 'jaune' : save.coins >= price ? 'vert' : 'gris';
      return `<div class="ligne"><i>${p.icon}</i><div>${p.name} ${p.id === 'board' ? '×' + save.boards : ''}<small>${info}</small>${p.id === 'board' ? '' : `<span class="points" role="img" aria-label="Niveau ${p.level} sur ${Config.MAX_LEVEL}">${Array.from({ length: Config.MAX_LEVEL }, (_, k) => `<i${k < p.level ? ' class="on"' : ''}></i>`).join('')}</span>`}</div><button class="${color}" data-id="${p.id}" data-prix="${price}">${price ? `<span class="piece"></span>${number(price)}` : 'MAX'}</button></div>`;
    }).join('');
  }
  const items = () => (tab === 'cape' ? Config.CAPES : Config.SKINS).filter(i => i.gift ? has(i.id) : !i.creator || creator);
  function drawItems() {
    const on = chosen(tab), list = items(), item = list.find(i => i.id === picked);
    const scroll = $('rayon').firstElementChild, old = scroll?.dataset.genre === tab ? [scroll.scrollLeft, scroll.scrollTop] : null;
    $('rayon').innerHTML = `<div class="grille" data-genre="${tab}">${list.map(i => {
      const [rare, color] = Config.rarity(i), kind = tab === 'cape' ? 'cape' : 'skin';
      return `<button class="carte${i.id === picked ? ' choisi' : ''}${i.id === on ? ' mis' : ''}" style="--r:${color}" data-essai="${i.id}"><img src="boutique/${kind}-${i.id}.webp" alt=""><em>${rare}</em><span class="bas">${i.name}<small>${i.id === on ? 'Sur toi' : has(i.id) ? 'À toi' : `<span class="piece"></span>${number(i.price)}`}</small></span></button>`;
    }).join('')}</div>`;
    const grid = $('rayon').firstElementChild;
    if (old) grid.scrollTo({ left: old[0], top: old[1], behavior: 'instant' });
    grid.querySelector('.choisi')?.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: old ? 'smooth' : 'instant' });
    const [text, color] = !item ? [tab === 'cape' ? 'Choisis une cape' : 'Choisis une tenue', 'gris']
      : !has(item.id) ? [`Acheter : ${number(item.price)}`, save.coins >= item.price ? 'vert' : 'gris']
      : item.id !== on ? ['Mettre', 'vert'] : tab === 'cape' ? ['Enlever', 'rouge'] : ['Sur toi', 'jaune'];
    $('achat').textContent = text;
    $('achat').className = color;
  }
  for (const b of document.querySelectorAll('[data-onglet]')) b.onclick = () => {
    tab = b.dataset.onglet;
    tried = {};
    picked = tab === 'bonus' ? null : chosen(tab);
    dress();
    drawShop();
  };
  $('achat').onclick = () => {
    const item = items().find(i => i.id === picked);
    if (!item) return;
    if (!has(item.id)) {
      if (save.coins < item.price) return;
      save.coins -= item.price;
      save.owned.push(item.id);
      save[tab] = item.id;
    } else save[tab] = tab === 'cape' && chosen('cape') === item.id ? '' : item.id;
    store();
    sound(600, 1200, .2);
    tried = {};
    dress();
    drawShop();
    refresh();
  };
  $('rayon').addEventListener('click', e => {
    const card = e.target.closest('[data-essai]');
    if (card) {
      picked = card.dataset.essai;
      tried = { [tab]: picked };
      dress();
      runner.gust = 1;
      drawItems();
      $('rayon').querySelector(`[data-essai="${picked}"]`).focus({ preventScroll: true });
      return;
    }
    const b = e.target.closest('button'), price = +b?.dataset.prix;
    if (!price || save.coins < price) return;
    save.coins -= price;
    if (b.dataset.id === 'board') save.boards++; else save.levels[b.dataset.id]++;
    store();
    sound(600, 1200, .2);
    drawShop();
    refresh();
  });
  function drawRanking() {
    $('liste').replaceChildren(...ranking.rows.map((r, i) => {
      const li = document.createElement('li'), rank = document.createElement('b'), who = document.createElement('span'), t = document.createElement('span');
      rank.className = 't';
      rank.textContent = i + 1;
      who.className = 'qui';
      who.textContent = (typeof r.pseudo === 'string' && r.pseudo.slice(0, 14)) || 'Joueur';
      t.textContent = clock(Math.floor(r.time));
      if (r.id === ranking.id) li.className = 'moi';
      li.append(rank, who, t);
      return li;
    }));
    $('nom').hidden = ranking.state !== 'ok' || !ranking.id;
    $('etat').textContent = ranking.state === 'attente' ? 'Chargement…'
      : ranking.state === 'coupe' ? 'Le classement n\'est pas disponible ici. Ouvre le jeu connecté à ton compte Claude.'
      : ranking.refused ? 'Ton temps n\'a pas été envoyé : le créateur du jeu doit te donner le droit de participer.'
      : ranking.rows.length ? '' : 'Personne pour l\'instant. Sois le premier !';
  }
  const ranking = new Ranking(() => { if (!$('classement').hidden) drawRanking(); });
  const sendBest = () => ranking.send(save.times[0] ?? 0, save.pseudo);
  $('pseudo').value = save.pseudo;
  $('pseudo').onchange = () => {
    save.pseudo = $('pseudo').value.trim().slice(0, 14);
    store();
    sendBest();
  };
  sendBest(); // un record fait avant le classement compte aussi
  // ===== Cadeaux du createur =====
  const catalog = [...Config.CAPES.map(i => ({ ...i, kind: 'cape' })), ...Config.SKINS.map(i => ({ ...i, kind: 'skin' }))].filter(i => !i.creator && i.id !== 'ninja');
  let toastTimer;
  function toast(text) {
    $('cadeau').textContent = text;
    $('cadeau').hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { $('cadeau').hidden = true; }, 5000);
  }
  gifts = new Gifts(gift => {
    const news = [];
    for (const item of catalog) {
      if (gift.items[item.id] !== true || save.gifts[item.id]) continue;
      news.push(item.name);
      if (!creator) save[item.kind] = item.id; // mis tout de suite
    }
    save.gifts = Object.fromEntries(catalog.filter(i => gift.items[i.id] === true).map(i => [i.id, true]));
    for (const [key, word] of [['coins', 'pièces'], ['boards', 'skates']]) {
      const more = gift[key] - save.received[key];
      if (!(more > 0)) continue;
      save[key] += more;
      save.received[key] = gift[key];
      news.push(`+${number(more)} ${word}`);
    }
    store();
    dress();
    refresh();
    if (!$('boutique').hidden) drawShop();
    if (news.length) { toast('🎁 Cadeau : ' + news.join(', ')); sound(600, 1200, .25); }
  });

  // Menu F2, seulement pour le createur. La base de donnees refuse les cadeaux de tous les autres.
  const admin = { players: [], target: null, gift: null };
  function adminNote(text) { $('admin-note').textContent = text; }
  function drawPlayers() {
    const wanted = $('admin-pseudo').value.trim().toLowerCase();
    const list = [{ id: gifts.id, pseudo: 'Moi' }, ...admin.players.filter(p => p.id !== gifts.id)].filter((p, i) => wanted ? p.pseudo.toLowerCase().includes(wanted) : i < 30).slice(0, 30);
    $('admin-joueurs').replaceChildren(...list.map(p => {
      const b = document.createElement('button'), time = document.createElement('small');
      b.className = p.id === admin.target?.id ? 'vert' : 'gris';
      b.textContent = p.pseudo;
      time.textContent = p.time ? clock(Math.floor(p.time)) : '';
      b.append(time);
      b.onclick = () => pickPlayer(p);
      return b;
    }));
    if (!list.length) $('admin-joueurs').textContent = 'Aucun joueur avec ce pseudo. Il doit avoir fait au moins une partie.';
  }
  function drawGifts() {
    for (const b of $('admin-objets').children) {
      const on = admin.gift?.items[b.dataset.offre] === true;
      b.classList.toggle('mis', on);
      b.setAttribute('aria-pressed', on);
      b.querySelector('small').textContent = on ? 'Offert' : 'Offrir';
    }
    for (const b of document.querySelectorAll('#admin [data-offre]')) b.disabled = !admin.gift;
  }
  async function pickPlayer(p) {
    admin.target = p;
    admin.gift = null;
    drawPlayers();
    drawGifts();
    adminNote('Cadeaux pour ' + p.pseudo);
    try {
      const gift = await gifts.read(p.id);
      if (admin.target === p) { admin.gift = gift; drawGifts(); }
    } catch (e) { console.warn(e); adminNote('Cadeaux illisibles, réessaie'); }
  }
  async function give(what, amount) {
    const p = admin.target, item = catalog.find(i => i.id === what);
    if (!p || !admin.gift) return;
    const on = !admin.gift.items[what], name = item ? item.name : `+${number(amount)} ${what === 'coins' ? 'pièces' : 'skates'}`;
    try {
      const gift = await gifts.change(p.id, g => { if (!item) g[what] += amount; else if (on) g.items[what] = true; else delete g.items[what]; });
      if (admin.target === p) { admin.gift = gift; drawGifts(); }
      adminNote(item && !on ? `${name} : repris à ${p.pseudo}` : `${name} : offert à ${p.pseudo} !`);
    } catch (e) { console.warn(e); adminNote('Raté, réessaie'); }
  }
  $('admin-objets').innerHTML = catalog.map(i => `<button class="carte" style="--r:${Config.rarity(i)[1]}" data-offre="${i.id}"><img src="boutique/${i.kind}-${i.id}.webp" alt="" loading="lazy"><em>${Config.rarity(i)[0]}</em><span class="bas">${i.name}<small>Offrir</small></span></button>`).join('');
  $('admin').addEventListener('click', e => {
    const b = e.target.closest('[data-offre]');
    if (b) give(b.dataset.offre, +b.dataset.nombre);
  });
  $('admin-pseudo').oninput = drawPlayers;
  async function toggleAdmin() {
    if (!$('admin').hidden) { $('admin').hidden = true; document.activeElement?.blur(); return; }
    if (!creator || mode === 'intro' || (mode === 'run' && sim.dead)) return;
    pause();
    $('admin').hidden = false;
    $('admin-pseudo').value = '';
    $('admin-pseudo').focus();
    adminNote('Chargement…');
    await gifts.ready;
    if (!gifts.db) { adminNote('Les cadeaux ne sont pas disponibles ici'); return; }
    pickPlayer({ id: gifts.id, pseudo: 'Moi' });
    try { admin.players = await gifts.players(); drawPlayers(); } catch (e) { console.warn(e); adminNote('Liste des joueurs illisible'); }
  }
  $('admin-fermer').onclick = toggleAdmin;
  const bars = {};
  for (const { id, icon } of [{ id: 'board', icon: '🛹' }, ...Config.POWERS]) {
    const d = document.createElement('div');
    d.className = 'barre';
    d.innerHTML = `<i>${icon}</i><div></div>`;
    $('barres').append(d);
    bars[id] = d;
  }
  let shownTime = '';
  function updateHud(dt) {
    const h = Math.floor(sim.clean * 100), text = clock(h);
    if (text !== shownTime) $('chrono').lastElementChild.textContent = shownTime = text;
    $('chrono').classList.toggle('stop', sim.stopped || sim.dead);
    $('chrono').style.color = save.times[0] && h > save.times[0] ? '#ffd02c' : '#fff';
    $('skate').hidden = !(sim.boards > 0 && sim.board <= 0);
    if ($('skate').textContent !== `🛹 ${sim.boards}`) $('skate').textContent = `🛹 ${sim.boards}`;
    for (const id in bars) {
      const left = id === 'board' ? sim.board : sim.powers[id], total = id === 'board' ? Config.BOARD_TIME : sim.durations[id];
      bars[id].hidden = left <= 0;
      if (left > 0) bars[id].lastElementChild.style.setProperty('--v', left / total * 100 + '%');
    }
    wordLeft -= dt;
    $('mot').hidden = wordLeft <= 0;
    if (sim.time > 4 || sim.dead) $('aide').hidden = true;
  }

  // ===== Deroulement =====
  function play() {
    if (mode === 'run' || mode === 'pause' || mode === 'intro') return;
    unlockSound();
    document.activeElement?.blur();
    begin();
  }
  // Le navigateur n'autorise le son qu'apres un premier clic ou une touche
  function unlockSound() {
    if (audio?.state === 'running') return;
    try {
      if (navigator.audioSession) navigator.audioSession.type = 'playback'; // iPhone : du son meme en mode silencieux
      audio ??= new AudioContext(); audio.resume(); decodeSamples();
    } catch { /* sans son */ }
  }
  // Le film : la toute premiere fois qu'on entre dans le jeu, avant le menu
  function startIntro() {
    newSim();
    intro = new Intro(sim);
    moves.jumps = 2; // le prochain saut est un salto
    mode = 'intro';
    $('grand-titre').hidden = true;
    show('intro');
    unlockSound(); // marche tout de suite si le navigateur est d'accord
  }
  function endIntro() {
    if (!intro) return;
    intro = null;
    save.film = true;
    store();
    $('eclair').hidden = false;
    setTimeout(() => { $('eclair').hidden = true; }, 500);
    show('menu');
  }
  function begin() {
    newSim();
    camH = camX = 0;
    mode = 'run';
    show('course');
    say('Évite les pièces !', 2.5);
    $('aide').hidden = save.times.length >= 3; // rappel des commandes aux premieres parties
    $('aide').innerHTML = phone ? 'Glisse ton doigt : ← → voie · ↑ sauter · ↓ glisser<br>Touche 2 fois l\'écran : skate' : '← → changer de voie · ↑ sauter · ↓ glisser<br>E : skate · P : pause · R : recommencer';
  }
  // Enregistre le temps de la course
  function record() {
    const h = Math.floor(sim.clean * 100), won = Math.floor(h * Config.COINS_PER_SECOND / 100);
    const best = save.times[0] ?? 0;
    save.coins += won;
    save.times = [...save.times, h].sort((a, b) => b - a).slice(0, 8);
    store();
    sendBest();
    return { h, won, best };
  }
  // Touche R : nouvelle partie tout de suite, le temps en cours est garde
  function restart() {
    if (mode === 'intro') endIntro();
    else if (mode === 'run' || mode === 'pause') { record(); begin(); }
    else play();
  }
  function finish() {
    mode = 'over';
    const { h, won, best } = record();
    $('raison').textContent = sim.deathReason === 'caught' ? 'Attrapé !' : sim.dead ? 'Aïe !' : 'Terminé';
    $('temps').textContent = clock(h);
    $('gain').textContent = '+' + number(won);
    $('detail').textContent = h > best ? 'Nouveau record !' : 'Record : ' + clock(best);
    show('fin');
  }
  const pause = () => { if (mode === 'run' && !sim.dead) { mode = 'pause'; show('pausee'); } };
  const resume = () => { if (mode === 'pause') { mode = 'run'; document.activeElement?.blur(); show('course'); } };
  function useBoard() {
    if (mode === 'run' && sim.useBoard()) { save.boards--; store(); }
  }
  const act = { left: () => sim.move(-1), right: () => sim.move(1), jump: () => sim.jump(), slide: () => sim.slide(), board: useBoard };
  const command = name => { if (mode === 'run') act[name](); };
  $('jouer').onclick = $('rejouer').onclick = play;
  $('passer').onclick = endIntro;
  $('pause').onclick = pause;
  $('continuer').onclick = resume;
  $('abandon').onclick = finish;
  $('skate').onclick = useBoard;
  for (const b of document.querySelectorAll('[data-va]')) b.onclick = () => show(b.dataset.va);

  // les touches suivent leur place : WASD = ZQSD sur un clavier AZERTY
  const KEYS = { ArrowLeft: 'left', KeyA: 'left', ArrowRight: 'right', KeyD: 'right', ArrowUp: 'jump', KeyW: 'jump', Space: 'jump', ArrowDown: 'slide', KeyS: 'slide', KeyE: 'board' };
  addEventListener('pointerdown', unlockSound, true);
  addEventListener('pointerup', unlockSound, true);
  addEventListener('keydown', unlockSound, true);
  addEventListener('keydown', e => {
    if (e.code === 'F2' || (e.code === 'Escape' && !$('admin').hidden)) { e.preventDefault(); if (!e.repeat) toggleAdmin(); return; }
    if (!$('admin').hidden) return;
    if (e.target.tagName === 'INPUT') { if (e.key === 'Enter') e.target.blur(); return; }
    if (e.code === 'KeyR' && !e.ctrlKey && !e.metaKey && !e.altKey) { if (!e.repeat) restart(); return; }
    if (mode === 'intro') {
      if (!e.repeat && ['Space', 'Enter', 'Escape'].includes(e.code)) { e.preventDefault(); endIntro(); }
      return;
    }
    if (e.code === 'KeyP' || e.code === 'Escape') { mode === 'pause' ? resume() : pause(); return; }
    if (mode === 'run' && KEYS[e.code]) {
      e.preventDefault();
      if (!e.repeat) command(KEYS[e.code]);
    } else if (e.code === 'Enter' && e.target === document.body && (mode === 'over' || !$('menu').hidden)) play();
  });
  let swipe, lastTap = 0;
  addEventListener('pointerdown', e => { if (!e.target.closest('button,input,label')) swipe = { id: e.pointerId, x: e.clientX, y: e.clientY, t: e.timeStamp }; });
  addEventListener('pointermove', e => {
    if (!swipe || swipe.id !== e.pointerId || swipe.done) return;
    const dx = e.clientX - swipe.x, dy = e.clientY - swipe.y;
    if (Math.max(Math.abs(dx), Math.abs(dy)) < 24) return;
    swipe.done = true;
    command(Math.abs(dx) > Math.abs(dy) ? (dx < 0 ? 'left' : 'right') : dy < 0 ? 'jump' : 'slide');
  });
  const release2 = e => {
    if (!swipe || swipe.id !== e.pointerId) return;
    if (!swipe.done && e.timeStamp - swipe.t < 250) {
      if (e.timeStamp - lastTap < 350) { command('board'); lastTap = 0; } else lastTap = e.timeStamp;
    }
    swipe = null;
  };
  addEventListener('pointerup', release2);
  addEventListener('pointercancel', release2);
  addEventListener('contextmenu', e => e.preventDefault());
  addEventListener('blur', pause);
  document.addEventListener('visibilitychange', () => document.hidden && pause());

  // ===== Evenements de la course =====
  const on = {
    spawn: o => spawn(o),
    remove: o => { const v = views.get(o.id); if (v) { release(v); views.delete(o.id); } },
    coin: () => { sample('piece', .9); burst(30, '#ffcd50', 14, 1.4); },
    timerStop: () => { say('Pièce touchée ! Minuteur arrêté', 2); },
    land: () => { landed = performance.now(); sample('chute', .5); burst(6, '#b8a898', 5, 2.2); },
    power: o => { const p = Config.POWERS.find(p => p.id === o.power); sound(400, 1100, .3); say(`${p.icon} ${p.name} !`); },
    jump: () => { sample('saut', .5); },
    roll: () => sample('glisse', .55),
    board: () => { sound(500, 900, .2); say('🛹 Skate !'); },
    boardBreak: () => { sound(180, 50, .35, 'sawtooth', .2); say('Sauvé par le skate !'); },
    stumble: () => { sound(160, 70, .25, 'sawtooth', .18); say('Attention, il arrive !'); },
    crash: () => { overIn = 1.1; say('Aïe !'); },
  };

  const introSounds = {
    ting: () => sample('piece', .6, 1.1),
    vague: () => { sound(60, 150, 1.7, 'sawtooth', .12); sound(90, 220, 1.7, 'triangle', .15); },
    depart: () => sound(200, 900, .35, 'sine', .2),
    titre: () => { sound(220, 55, .6, 'sawtooth', .25); sound(660, 990, .5, 'triangle', .15); },
  };

  // ===== Image par image =====
  const base = new T.Matrix4(), E = new T.Euler(), P = new T.Vector3(), Qn = new T.Quaternion(), ONE = new T.Vector3(1, 1, 1), I = new T.Matrix4();
  const at = (x, y, z, ry = 0, rz = 0) => base.compose(P.set(x, y, z), Qn.setFromEuler(E.set(0, ry, rz)), ONE);

  function updateWorld(dt) {
    if (sim.viewZ - origin > 3600) origin += 3600;
    const first = Math.floor(sim.viewZ / CHUNK) + (intro ? intro.shift : -1);
    for (let i = first; i < first + CHUNKS; i++) chunks[((i % CHUNKS) + CHUNKS) % CHUNKS].position.z = worldZ(i * CHUNK);
    let n = 0;
    const now = performance.now() / 1000;
    for (const { o, inst } of views.values()) {
      if (o.kind === 'coin') {
        let x = o.lane * LW, y = o.y, z = worldZ(o.z);
        if (o.push > 0) { x += (x < sim.viewX ? -1 : 1) * o.push * 10; y += o.push * 16; z -= o.push * 14; }
        if (n < 400) { I.copy(at(x, y, z, now * 3 - o.z * .05)); for (const m of coinGroup) m.setMatrixAt(n, I); n++; }
      } else if (o.kind === 'power') {
        inst.position.set(o.lane * LW, o.y + Math.sin(now * 4) * .4, worldZ(o.z));
        inst.rotation.y = now * 3;
      } else inst.position.set(o.lane * LW, 0, worldZ(sim.nearOf(o, sim.viewZ)));
    }
    for (const m of coinGroup) { m.count = n; m.instanceMatrix.needsUpdate = true; }

    // l'agent
    if (intro) {
      guard.group.visible = !!intro.guard;
      if (!intro.guard) return;
      guardPhase += dt * 13;
      guard.blend(POSES.run(guardPhase, .7), dt, 40);
      guard.place(at(intro.guard.x, 0, worldZ(sim.viewZ - intro.guard.back)));
      return;
    }
    const wanted = (sim.stumble > 0 || sim.dead || (mode !== 'menu' && sim.time < 2.5)) && sim.powers.jet <= 0;
    guardNear = Math.max(0, Math.min(1, guardNear + (wanted ? dt * 2.5 : -dt)));
    guard.group.visible = guardNear > 0;
    if (guardNear > 0) {
      const side = sim.viewX > 2 ? -1 : 1;
      guardSide += (side - guardSide) * (1 - Math.exp(-dt * 6)); // passe de l'autre cote en douceur
      guardPhase += dt * 13;
      guard.blend(sim.dead ? POSES.idle(guardPhase * .1) : POSES.run(guardPhase, .5), dt, sim.dead ? 8 : 40);
      guard.place(at(sim.viewX + guardSide * 3.6, 0, worldZ(sim.viewZ - 24 + guardNear * 20), sim.dead ? side * .8 : 0));
    }
  }

  function updateRunner(dt) {
    const flying = sim.powers.jet > 0, boarding = sim.board > 0 && !flying, z = worldZ(sim.viewZ), menu = mode === 'menu' || !!intro?.still;
    if (dt) {
      // le pied touche le sol juste avant que les jambes se croisent
      const step = () => Math.floor((moves.phase + .5) / Math.PI), stride = step();
      moves.update(runner, dt, sim, menu, Config.GRAVITY);
      if (moves.state === 'run' && step() !== stride && performance.now() - landed > 130) {
        sample(sim.viewY > 1 ? 'bois' : 'pas', .42, 1, step() % 2 ? -.18 : .18); // gauche, droite
      }
    }
    let fixed = null;
    if (flying) fixed = 2.6;
    else if (sim.dead && !menu) { fixed = Math.max(.42, 2.7 - fallen * 7); fallen += dt; }
    else if (sim.roll > 0 && sim.grounded && !boarding) fixed = .58;
    const { lean } = moves, showing = mode === 'menu' && !$('boutique').hidden && tab !== 'bonus' ? tab : '';
    const sway = Math.sin(performance.now() / 1250), wanted = showing === 'cape' ? .55 + .35 * sway : Math.PI + (showing ? .5 * sway : 0);
    showYaw += (wanted - showYaw) * (1 - Math.exp(-dt * 5)); // se tourne pour montrer sa cape
    runner.updateCape(dt, menu ? .1 : sim.dead ? 0 : Math.max(.3, Math.min(1, sim.speed / 95)), sim.grounded || sim.dead ? 0 : sim.vy, sim.viewX);
    // sur le skate, tout suit la pente du sol ; DECK : hauteur de la planche quand les roues touchent le sol
    const DECK = .67, ground = at(sim.viewX, sim.viewY, z).clone().multiply(new T.Matrix4().makeRotationX(boarding ? moves.slope : 0));
    runner.place(ground.clone().multiply(at(0, boarding ? (DECK + .08) * K : 0, 0, intro ? intro.yaw - lean : menu ? showYaw : -lean, -lean * .6)).multiply(moves.spinBody(runner.scale)), fixed, moves.float);
    runner.group.visible = !(sim.invuln > 0 && !sim.dead && Math.floor(performance.now() / 83) % 3 === 0);
    for (const n in runner.parts.cape) runner.parts.cape[n].visible = !flying; // le jetpack prend sa place
    ccTag.visible = worn.cape === 'cc';
    creatorTag.visible = creator && !ccTag.visible;
    const label = ccTag.visible ? ccTag : creatorTag;
    label.position.setFromMatrixPosition(runner.bones.head).y += 1.6 + Math.sin(performance.now() / 320) * .07;
    skate.visible = boarding;
    skate.matrix.copy(ground).multiply(at(0, DECK * K, 0, -lean * 1.6, -lean * 1.5 * moves.float)).multiply(moves.spinBoard());
    jet.visible = flying;
    if (flying) {
      jet.matrix.copy(runner.bones.spine).multiply(new T.Matrix4().makeTranslation(0, .65 * K, -.2 * K));
      for (const f of flames) f.scale.y = K * (.8 + Math.random() * .6);
    }
    for (const d of dots) {
      if (d.life <= 0) continue;
      d.life -= dt * 2.4;
      d.visible = d.life > 0;
      d.v.y -= dt * 14;
      d.position.addScaledVector(d.v, dt);
      d.scale.setScalar(Math.max(.01, d.life) * d.size);
      d.material.opacity = Math.max(0, d.life);
    }
  }

  function updateCamera(dt) {
    const z = worldZ(sim.viewZ), portrait = innerHeight > innerWidth;
    if (mode === 'menu') {
      const a = Math.sin(performance.now() / 2500) * .35;
      camera.fov = portrait ? 70 : 50;
      camH = camX = 0;
      camera.position.set(Math.sin(a) * 14, 4.2, z + Math.cos(a) * 14);
      camera.lookAt(0, 2, z);
      if (!$('boutique').hidden && tab !== 'bonus') { // le personnage a cote de la fenetre
        const side = portrait ? 0 : 3.6 * Math.min(1.3, innerWidth / innerHeight / 1.78);
        camera.position.set(side, 3.6, z + (portrait ? 12.5 : 9.5));
        camera.lookAt(side, portrait ? -1.7 : 1.9, z);
      }
    } else if (intro) {
      const [ex, ey, ez] = intro.eye, [lx, ly, lz] = intro.look;
      camera.fov = intro.fov * (portrait ? 1.34 : 1);
      camera.position.set(ex, ey, z + ez);
      camera.lookAt(lx, ly, z + lz);
    } else {
      // stable : elle glisse doucement, sans se pencher ni trembler
      camH += (sim.viewY - camH) * (1 - Math.exp(-dt * 6));
      camX += (sim.viewX * .55 - camX) * (1 - Math.exp(-dt * 8));
      camera.fov = (portrait ? 86 : 64) + 8 * (sim.cruise - 45) / 65;
      camera.position.set(camX, camH + 9.2, z + 13.5);
      camera.lookAt(camX, camH + 3, z - 22);
    }
    camera.updateProjectionMatrix();
    // l'ombre avance pile d'un pixel d'ombre a la fois, sinon ses bords scintillent
    const texel = 190 / sun.shadow.mapSize.x, c = P.set(0, 0, z - 62);
    const u = Math.round(c.dot(sunRight) / texel) * texel - c.dot(sunRight), v = Math.round(c.dot(sunUp) / texel) * texel - c.dot(sunUp);
    sun.target.position.copy(c).addScaledVector(sunRight, u).addScaledVector(sunUp, v);
    sun.position.copy(sun.target.position).addScaledVector(sunDir, 200);
  }

  function resize() {
    units();
    renderer.setPixelRatio(ratio);
    renderer.setSize(innerWidth, innerHeight, false);
    camera.aspect = innerWidth / innerHeight;
  }
  addEventListener('resize', resize);
  resize();

  let last = performance.now(), slow = 0, count = 0;
  function frame(now) {
    const real = (now - last) / 1000, dt = Math.min(.1, real);
    last = now;
    // trop lent : on baisse la finesse de l'image
    if (real < .5) { slow += real; count++; }
    if (count === 90) {
      if (slow / count > 1 / 42 && ratio > .7) { ratio = Math.max(.7, ratio * .8); resize(); }
      slow = count = 0;
    }
    if (mode === 'run') {
      sim.step(dt);
      if (sim.dead && (overIn -= dt) <= 0) finish();
    }
    if (intro) {
      intro.update(dt);
      for (const s of intro.sounds.splice(0)) introSounds[s]();
      if ($('legende').textContent !== intro.text) $('legende').textContent = intro.text;
      $('son').hidden = audio?.state === 'running';
      if (intro.title) $('grand-titre').hidden = false;
      if (intro.done) endIntro();
    }
    for (const e of sim.drainEvents()) on[e.kind]?.(e.obj);
    const step = mode === 'pause' ? 0 : intro ? intro.step : dt;
    updateWorld(step);
    updateRunner(step);
    updateCamera(dt);
    if (mode !== 'menu' && !intro) updateHud(mode === 'run' ? dt : 0);
    renderer.render(scene, camera);
  }
  newSim();
  // prepare les trains a l'avance pour eviter les a-coups
  for (const key in data.objs) { baked[key] = kit.bake(data.objs[key]); await new Promise(r => setTimeout(r)); }
  progress(97);
  if (save.film) show('menu'); else startIntro();
  renderer.compile(scene, camera);
  $('charge').hidden = true;
  renderer.setAnimationLoop(frame);
  if (location.hostname === 'localhost') window.jeu = { save, runner, get sim() { return sim; }, get mode() { return mode; }, sons: () => audio, get intro() { return intro; }, info: () => renderer.info.render };
}
start().catch(fail);
