// Coin Runner, version navigateur : affichage, commandes, interface et sons.
import * as T from 'three';
import { Sim, Config } from './sim.js';
import { Lava } from './lave.js';
import { Night } from './nuit.js';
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
const save = { coins: 0, boards: Config.START_BOARDS, times: [], best: {}, mode: 'normal', pseudo: '', film: false, owned: ['ninja'], skin: 'ninja', cape: null, gifts: {}, received: { coins: 0, boards: 0 } };
try {
  const old = JSON.parse(localStorage.getItem(KEY) ?? '{}');
  Object.assign(save, old);
  // les bonus n'existent plus : ce qui a ete depense pour eux est rendu
  for (const id in old.levels ?? {}) save.coins += (id === 'jet' ? 400 : 250) * (2 ** old.levels[id] - 1);
  delete save.levels;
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
// Les tenues et les capes arrivent a part, seulement quand on en a besoin
const outfits = {};
const outfit = name => outfits[name] ??= fetch(`tenues/${name}.json`).then(r => { if (!r.ok) throw new Error(name + ' ' + r.status); return r.json(); })
  .catch(e => { delete outfits[name]; console.warn(e); return null; }); // reseau coupe : on reessaiera
if (save.skin !== 'ninja') outfit('skin-' + save.skin);
if (save.cape) outfit('cape-' + save.cape);
const progress = v => $('charge').children[1].style.setProperty('--v', v + '%');
const fail = e => { $('charge').lastElementChild.textContent = 'Le jeu n\'a pas pu démarrer sur cet appareil. Recharge la page ou essaie un autre navigateur.'; console.error(e); };
function units() {
  document.documentElement.style.fontSize = 10 * Math.max(.5, Math.min(1.4, innerWidth / 560, innerHeight / 640)) + 'px';
}
units();

async function start() {
  const pictures = Promise.all(['g1.png', 'g2.png', 'g3.png'].map(async f => {
    const map = await new T.TextureLoader().loadAsync(f);
    map.wrapS = map.wrapT = T.RepeatWrapping;
    map.anisotropy = 4;
    return map;
  }));
  const fonts = Promise.allSettled(['20px Tag', '20px Titre', '20px Texte'].map(f => document.fonts.load(f)));
  const renderer = new T.WebGLRenderer({ canvas: $('vue'), antialias: !phone, powerPreference: 'high-performance' });
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = T.PCFShadowMap;
  renderer.toneMapping = T.ACESFilmicToneMapping;
  renderer.toneMappingExposure = .72;
  let ratio = Math.min(devicePixelRatio, phone ? 1.5 : 1.75);

  const response = await (window.monde ?? fetch('world.json')); // demande des l'ouverture de la page (voir index.html)
  if (!response.ok) throw new Error('world.json ' + response.status);
  const reader = response.body.getReader(), pieces = [];
  for (let size = 0; ;) {
    const { done, value } = await reader.read();
    if (done) break;
    pieces.push(value);
    size += value.length;
    progress(Math.min(70, size / 3.12e6 * 70));
  }
  const data = JSON.parse(await new Blob(pieces).text());
  await fonts;
  const images = await pictures;
  progress(75);

  const scene = new T.Scene(), camera = new T.PerspectiveCamera(60, 1, .5, 3000);
  scene.fog = new T.FogExp2('#e0a088', .0022);

  // ciel calcule une fois, puis garde comme image
  const sky = new T.Sky(), skyScene = new T.Scene(), u = sky.material.uniforms;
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

  const sunDir = new T.Vector3(), sunRight = new T.Vector3(), sunUp = new T.Vector3();
  const sun = new T.DirectionalLight('#ffb070', 3.4);
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, { left: -95, right: 95, top: 95, bottom: -95, far: 420 });
  sun.shadow.mapSize.setScalar(phone ? 1536 : 3072);
  sun.shadow.bias = -.0006;
  sun.shadow.normalBias = .12;
  const glow = new T.HemisphereLight();
  const city = new T.Group(); // piste, immeubles et pieces : caches pendant l'accueil
  scene.add(city, sun, sun.target, glow);

  const kit = await loadKit(data, images);
  const chunks = [];
  for (const parts of data.chunks) {
    const o = kit.build(kit.bake(parts));
    chunks.push(o);
    city.add(o);
    progress(75 + chunks.length * 3);
    await new Promise(r => setTimeout(r));
  }
  const night = new Night(kit, data);
  scene.add(night.group);
  // Accueil (ville de nuit), course (coucher du soleil) ou course dans la lave
  const lava = new Lava(Config.LAVA_LEVEL);
  city.add(lava.group);
  let dark = null, hot = null;
  function setScenery(on, burning) {
    if (dark === on && hot === burning) return;
    dark = on;
    hot = burning;
    lava.group.visible = hot;
    city.visible = !on;
    night.group.visible = on;
    scene.background = on ? null : cube.texture;
    scene.environmentIntensity = on ? .1 : .3;
    scene.fog.color.set(on ? '#2c1660' : hot ? '#d0502c' : '#e0a088');
    scene.fog.density = on ? .0009 : hot ? .0034 : .0022;
    sun.color.set(on ? '#d8d0ff' : '#ffb070');
    sun.intensity = on ? 1.9 : 3.4;
    sunDir.set(...(on ? [.55, .55, .75] : [.8, .5, -.35])).normalize();
    sunRight.set(0, 1, 0).cross(sunDir).normalize();
    sunUp.copy(sunDir).cross(sunRight);
    glow.color.set(on ? '#8f7cff' : hot ? '#d89890' : '#c8a8d8');
    glow.groundColor.set(on ? '#4a2a78' : hot ? '#ff5a18' : '#a08c90');
    glow.intensity = on ? 2.6 : hot ? 4 : 3.2;
  }
  const skin = surface({ side: T.DoubleSide }); // a part : clignote quand on est invincible
  const runner = new Human(kit, data.runner, skin);
  const skate = kit.build(kit.bake(data.skate));
  skate.matrixAutoUpdate = false;
  const moves = new Moves(), K = runner.scale / .88; // le skate suit la taille du perso
  scene.add(runner.group, skate);

  // ===== Tenue =====
  let creator = false, gifts, tab = 'board', tried = {}, showYaw = Math.PI; // tried : ce qu'on essaie dans la boutique
  const worn = { skin: 'ninja', cape: '' };
  const has = id => save.owned.includes(id) || save.gifts[id] === true || (creator && (id === 'createur' || id === 'cc'));
  // la cape Creator est mise d'office tant que le createur n'a rien choisi
  const chosen = kind => kind === 'skin' ? (has(save.skin) ? save.skin : 'ninja') : has(save.cape) ? save.cape : save.cape === null && creator ? 'createur' : '';
  async function wear(kind, slot, id, plain) {
    if (worn[kind] === id) return;
    worn[kind] = id;
    const file = id && id !== 'ninja' ? await outfit(`${kind}-${id}`) : { items: plain };
    if (worn[kind] !== id) return; // une autre tenue a ete choisie entre-temps
    if (!file) { worn[kind] = undefined; return; }
    kit.add(file.meshes);
    runner.dress(slot, file.items);
    if (kind === 'cape') runner.gust = 1;
  }
  function dress() {
    const skinId = tried.skin ?? chosen('skin'), cape = tried.cape ?? chosen('cape');
    wear('skin', 'body', skinId, data.runner.items);
    wear('cape', 'cape', cape, []);
  }
  // etiquettes au-dessus de la tete : Creator (createur du jeu) et Content Creator (cape CC)
  const makeTag = (word, width, scale, turn, from, to) => {
    const c = document.createElement('canvas'), g = c.getContext('2d');
    c.width = width; c.height = 352;
    g.font = '170px Titre,Texte,sans-serif';
    g.textBaseline = 'middle';
    g.lineJoin = 'round';
    const room = 205, w = g.measureText(word).width, left = (width - w - room) / 2, x = left + room;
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
    g.translate(width / 2, 0); g.rotate(turn); g.translate(-width / 2, 0);
    draw(() => g.strokeText(word, x, 6), () => g.fillText(word, x, 6));
    g.save();
    g.translate(left + 92, 0);
    g.rotate(turn * 4);
    draw(() => g.stroke(crown), () => g.fill(crown));
    for (const [cx, cy, color] of [[-44, 30, '#ff4c8c'], [0, 24, '#2ca8ff'], [44, 30, '#ff4c8c']]) { // pierres
      g.beginPath(); g.arc(cx, cy, 15, 0, 7); g.lineWidth = 9; g.strokeStyle = '#0e0a14'; g.fillStyle = color; g.stroke(); g.fill();
    }
    g.restore();
    const map = new T.CanvasTexture(c);
    map.colorSpace = T.SRGBColorSpace;
    const s = new T.Sprite(new T.SpriteMaterial({ map, toneMapped: false, fog: false, depthWrite: false }));
    s.userData.size = new T.Vector3(scale, scale * 352 / width, 1);
    s.visible = false;
    scene.add(s);
    return s;
  };
  const creatorTag = makeTag('Creator', 1024, 4.4, -.05, '#ffec46', '#ff7a2c'), ccTag = makeTag('Content Creator', 1800, 7.6, 0, '#a4ff7a', '#14c83c');
  // Seul le proprietaire de la page est le createur : c'est Claude qui le dit, pas le joueur
  (async () => {
    const user = await window.claude?.use('user');
    creator = (await user?.isOwner()) === true;
    $('createur').hidden = !creator;
    if (creator) { dress(); if (!$('boutique').hidden) drawShop(); }
  })().catch(e => console.warn(e));

  // pieces : un seul dessin pour toutes
  const coinGroup = kit.bake(data.objs.coin).map(({ g }) => {
    const m = new T.InstancedMesh(g, kit.solid, 400);
    m.frustumCulled = false;
    m.castShadow = true;
    city.add(m);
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
  let landed = 0, fallen = 0, overIn = 0;
  let camH = 0, camX = 0, wordLeft = 0;
  const worldZ = z => origin - z;

  const modeOf = id => Config.MODES.find(m => m.id === id) ?? Config.MODES[0];
  const bestOf = id => (id === 'normal' ? save.times[0] : save.best[id]) ?? 0; // record d'un mode, en centiemes
  // id : mode de jeu ; l'accueil et le film sont toujours sur la piste normale
  function newSim(id = 'normal') {
    for (const v of views.values()) release(v);
    views.clear();
    origin = 0;
    fallen = 0;
    sim = new Sim({ ...Config, ...modeOf(id) }, { rng: Math.random, boards: Math.max(1, save.boards) });
  }
  const keyOf = o => o.kind === 'train' ? `train${o.cars}${o.color}${o.moving ? 'm' : ''}` : o.kind;
  function spawn(o) {
    if (o.kind === 'coin') { views.set(o.id, { o }); return; }
    const key = keyOf(o);
    const inst = pool[key]?.pop() ?? kit.build(baked[key] ??= kit.bake(data.objs[key]));
    city.add(inst);
    views.set(o.id, { o, key, inst });
  }
  function release(v) {
    if (!v.inst) return;
    city.remove(v.inst);
    (pool[v.key] ??= []).push(v.inst);
  }

  // ===== Interface =====
  const screens = ['menu', 'intro', 'course', 'boutique', 'classement', 'pausee', 'fin'];
  function show(name) {
    for (const s of screens) $(s).hidden = !(s === name || (s === 'course' && name === 'pausee'));
    if (name === 'menu') { mode = 'menu'; newSim(); }
    tried = {};
    if (name === 'boutique') { tab = 'board'; drawShop(); }
    dress();
    if (name === 'classement') drawRanking();
    refresh();
  }
  function refresh() {
    for (const e of document.querySelectorAll('[data-pieces]')) e.textContent = number(save.coins);
    const best = bestOf(save.mode);
    for (const e of document.querySelectorAll('[data-record]')) e.textContent = best ? clock(best) : '-';
    for (const b of $('modes').children) {
      const on = b.dataset.mode === save.mode;
      b.setAttribute('aria-checked', on);
      b.lastElementChild.textContent = on ? modeOf(save.mode).info + (best ? '  ·  Record ' + clock(best) : '') : '';
    }
  }
  $('modes').innerHTML = Config.MODES.map(m => `<button role="radio" data-mode="${m.id}">${m.name}<small></small></button>`).join('');
  $('modes').onclick = e => {
    const id = e.target.closest('button')?.dataset.mode;
    if (id) { save.mode = id; store(); refresh(); }
  };
  save.mode = modeOf(save.mode).id;
  function say(text, seconds = 1.5) {
    $('mot').textContent = text;
    wordLeft = seconds;
    $('mot').animate?.([{ scale: .5 }, { scale: 1.15 }, { scale: 1 }], 260);
  }
  // Onglets : skate, capes, skins. Une cape ou un skin s'essaie avant d'acheter.
  let picked = null;
  function drawShop() {
    for (const b of document.querySelectorAll('[data-onglet]')) {
      b.className = b.dataset.onglet === tab ? 'orange' : 'gris';
      b.setAttribute('aria-pressed', b.dataset.onglet === tab);
    }
    $('boutique').classList.toggle('essai', tab !== 'board');
    $('achat').hidden = tab === 'board';
    if (tab !== 'board') { drawItems(); return; }
    $('rayon').innerHTML = `<div class="planche"><i>🛹</i><b>Skate ×${save.boards}</b><small>Te sauve une fois, pendant ${Config.BOARD_TIME} secondes</small><button class="${save.coins >= Config.BOARD_PRICE ? 'vert' : 'gris'}" data-id="board"><span class="piece"></span>${Config.BOARD_PRICE}</button></div>`;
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
    picked = tab === 'board' ? null : chosen(tab);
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
    if (e.target.closest('button')?.dataset.id !== 'board' || save.coins < Config.BOARD_PRICE) return;
    save.coins -= Config.BOARD_PRICE;
    save.boards++;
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
    if (!phone) $('admin-pseudo').focus(); // sur telephone, le clavier cacherait le menu
    adminNote('Chargement…');
    await gifts.ready;
    if (!gifts.db) { adminNote('Les cadeaux ne sont pas disponibles ici'); return; }
    pickPlayer({ id: gifts.id, pseudo: 'Moi' });
    try { admin.players = await gifts.players(); drawPlayers(); } catch (e) { console.warn(e); adminNote('Liste des joueurs illisible'); }
  }
  $('admin-fermer').onclick = $('createur').onclick = toggleAdmin;
  let shownTime = '';
  function updateHud(dt) {
    const h = Math.floor(sim.clean * 100), text = clock(h);
    if (text !== shownTime) $('chrono').lastElementChild.textContent = shownTime = text;
    $('chrono').classList.toggle('stop', sim.stopped || sim.dead);
    const best = bestOf(save.mode);
    $('chrono').style.color = best && h > best ? '#ffd02c' : '#fff';
    $('skate').hidden = !(sim.boards > 0 && sim.board <= 0);
    if ($('skate').textContent !== `🛹 ${sim.boards}`) $('skate').textContent = `🛹 ${sim.boards}`;
    $('reste').hidden = sim.board <= 0;
    if (sim.board > 0) $('reste').lastElementChild.style.setProperty('--v', sim.board / Config.BOARD_TIME * 100 + '%');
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
    newSim(save.mode);
    camH = sim.y;
    camX = 0;
    mode = 'run';
    show('course');
    say(sim.cfg.LAVA ? 'Le sol, c\'est de la lave !' : 'Évite les pièces !', 2.5);
    $('aide').hidden = save.times.length >= 3; // rappel des commandes aux premieres parties
    $('aide').innerHTML = phone ? 'Glisse ton doigt : ← → voie · ↑ sauter · ↓ glisser<br>Touche 2 fois l\'écran : skate' : '← → changer de voie · ↑ sauter · ↓ glisser<br>E : skate · P : pause · R : recommencer';
  }
  // Enregistre le temps de la course
  function record() {
    const h = Math.floor(sim.clean * 100), won = Math.floor(h * Config.COINS_PER_SECOND / 100);
    const best = bestOf(save.mode);
    save.coins += won;
    if (save.mode === 'normal') save.times = [...save.times, h].sort((a, b) => b - a).slice(0, 8);
    else save.best[save.mode] = Math.max(best, h);
    store();
    if (save.mode === 'normal') sendBest(); // le classement ne compte que ce mode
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
    $('raison').textContent = sim.deathReason === 'lava' ? 'Tombé dans la lave !' : sim.dead ? 'Aïe !' : 'Terminé';
    $('temps').textContent = clock(h);
    $('gain').textContent = '+' + number(won);
    $('detail').textContent = h > best ? 'Nouveau record !' : 'Record : ' + clock(best);
    show('fin');
  }
  const pause = () => { if (mode === 'run' && !sim.dead) { mode = 'pause'; show('pausee'); } };
  const resume = () => { if (mode === 'pause') { mode = 'run'; document.activeElement?.blur(); show('course'); } };
  function useBoard() {
    if (mode === 'run' && sim.useBoard()) { save.boards = Math.max(0, save.boards - 1); store(); } // un skate offert par course quand il n'en reste plus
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
    jump: () => { sample('saut', .5); },
    roll: () => sample('glisse', .55),
    board: () => { sound(500, 900, .2); say('🛹 Skate !'); },
    boardBreak: () => { sound(180, 50, .35, 'sawtooth', .2); say('Sauvé par le skate !'); },
    stumble: () => { sound(160, 70, .25, 'sawtooth', .18); say('Oups !'); },
    crash: () => { overIn = 1.1; say('Aïe !'); if (sim.deathReason === 'lava') burst(40, '#ff7a1e', 16, 2); },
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
        if (n < 400) { I.copy(at(o.lane * LW, o.y, worldZ(o.z), now * 3 - o.z * .05)); for (const m of coinGroup) m.setMatrixAt(n, I); n++; }
      } else inst.position.set(o.lane * LW, 0, worldZ(sim.nearOf(o, sim.viewZ)));
    }
    if (hot) lava.update(now, worldZ(sim.viewZ), sim.viewZ);
    for (const m of coinGroup) { m.count = n; m.instanceMatrix.needsUpdate = true; }
  }

  const trying = () => !$('boutique').hidden && tab !== 'board'; // il montre une tenue de la boutique
  function updateRunner(dt) {
    const boarding = sim.board > 0, z = worldZ(sim.viewZ), menu = mode === 'menu' || !!intro?.still;
    moves.posing = mode === 'menu' && !trying();
    if (dt) {
      // le pied touche le sol juste avant que les jambes se croisent
      const step = () => Math.floor((moves.phase + .5) / Math.PI), stride = step();
      moves.update(runner, dt, sim, menu, Config.GRAVITY);
      if (moves.state === 'run' && step() !== stride && performance.now() - landed > 130) {
        sample(sim.viewY > 1 ? 'bois' : 'pas', .42, 1, step() % 2 ? -.18 : .18); // gauche, droite
      }
    }
    let fixed = null;
    if (sim.dead && !menu) { fixed = Math.max(.42, 2.7 - fallen * 7); fallen += dt; }
    else if (sim.roll > 0 && sim.grounded && !boarding) fixed = .58;
    const { lean } = moves, showing = mode === 'menu' && trying() ? tab : '';
    const sway = Math.sin(performance.now() / 1250), wanted = showing === 'cape' ? .55 + .35 * sway : Math.PI + (showing ? .5 * sway : 0);
    showYaw += (wanted - showYaw) * (1 - Math.exp(-dt * 5)); // se tourne pour montrer sa cape
    runner.updateCape(dt, menu ? .1 : sim.dead ? 0 : Math.max(.3, Math.min(1, sim.speed / 95)), sim.grounded || sim.dead ? 0 : sim.vy, sim.viewX);
    // sur le skate, tout suit la pente du sol ; DECK : hauteur de la planche quand les roues touchent le sol
    const DECK = .67, sunk = sim.deathReason === 'lava' ? Math.min(4, fallen * 5) : 0; // il s'enfonce dans la lave
    const ground = at(sim.viewX, sim.viewY - sunk, z).clone().multiply(new T.Matrix4().makeRotationX(boarding ? moves.slope : 0));
    runner.place(ground.clone().multiply(at(0, boarding ? (DECK + .08) * K : 0, 0, intro ? intro.yaw - lean : menu ? showYaw : -lean, -lean * .6)).multiply(moves.spinBody(runner.scale)), fixed, moves.float);
    runner.group.visible = !(sim.invuln > 0 && !sim.dead && Math.floor(performance.now() / 83) % 3 === 0);
    ccTag.visible = worn.cape === 'cc';
    creatorTag.visible = creator && !ccTag.visible;
    const label = ccTag.visible ? ccTag : creatorTag;
    const small = mode === 'menu' ? .55 : 1; // a l'accueil : petit, sous le titre
    label.scale.copy(label.userData.size).multiplyScalar(small);
    label.position.setFromMatrixPosition(runner.bones.head).y += .45 + 1.15 * small + Math.sin(performance.now() / 320) * .07;
    skate.visible = boarding;
    skate.matrix.copy(ground).multiply(at(0, DECK * K, 0, -lean * 1.6, -lean * 1.5 * moves.float)).multiply(moves.spinBoard());
    if (moves.posing) { // accueil : la planche est sous son pied
      skate.visible = true;
      const foot = P.setFromMatrixPosition(runner.bones.footR), { x, z } = foot;
      skate.matrix.copy(at(x, sim.viewY + DECK * K, z, 1.2));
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
      // accueil : le coureur a droite de la liste des modes (au milieu sur un telephone droit)
      const a = Math.sin(performance.now() / 2500) * .05, shift = portrait ? 0 : -1.5 * innerWidth / innerHeight, far = portrait ? 14.5 : 15;
      camera.fov = portrait ? 63 : 42;
      camH = camX = 0;
      camera.position.set(Math.sin(a) * far + shift, portrait ? 5 : 4.6, z + far);
      camera.lookAt(shift, portrait ? 1 : 3.3, z);
      if (trying()) { // le personnage a cote de la fenetre
        camera.fov = portrait ? 70 : 50;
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
      camera.position.set(camX, camH + 11.6, z + 14);
      camera.lookAt(camX, camH + 1.5, z - 22);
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
    setScenery(mode === 'menu', !!sim.cfg.LAVA);
    if (dark) night.update(now / 1000); else updateWorld(step);
    updateRunner(step);
    updateCamera(dt);
    if (mode !== 'menu' && !intro) updateHud(mode === 'run' ? dt : 0);
    renderer.render(scene, camera);
  }
  newSim();
  if (save.film) show('menu'); else startIntro();
  progress(95);
  for (const [on, burning] of [[false, true], [mode !== 'menu', false], [mode === 'menu', false]]) { setScenery(on, burning); await renderer.compileAsync(scene, camera); } // les deux decors, pour ne pas bloquer ensuite
  renderer.setAnimationLoop(frame);
  progress(100);
  $('charge').classList.add('fini');
  setTimeout(() => $('charge').remove(), 400);
  if (location.hostname === 'localhost') window.jeu = { save, runner, get sim() { return sim; }, get mode() { return mode; }, sons: () => audio, get intro() { return intro; }, info: () => renderer.info.render };
  // les autres trains se preparent pendant qu'on est au menu, sans bloquer l'image
  for (const key in data.objs) { await new Promise(r => setTimeout(r, 30)); baked[key] ??= kit.bake(data.objs[key]); }
}
start().catch(fail);
