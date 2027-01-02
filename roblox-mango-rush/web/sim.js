// Coin Runner - logique d'une course. Copie fidele de src/shared/Sim.luau et Config.luau.
const BUMP_GRACE = .7; // secondes ou un meme choc ne compte pas deux fois
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));

export const Config = {
  LANE_WIDTH: 9, VIEW: 450, START_SPEED: 45, MAX_SPEED: 110, ACCEL: .8,
  // modes de jeu : copie de Config.luau
  BARRIERS: .4, HURDLES: .8, HARD: .2, FIGURES: .22,
  MODES: [
    { id: 'normal', name: 'Normal', info: 'De plus en plus vite' },
    { id: 'lave', name: 'Sol en lave', info: 'Reste sur les trains !', LAVA: true, MAX_SPEED: 95, ACCEL: .7 },
    { id: 'blitz', name: 'Blitz', info: 'Très vite dès le départ', START_SPEED: 65, MAX_SPEED: 130, ACCEL: 1, HARD: .3 },
    { id: 'impossible', name: 'Impossible', info: 'À fond, des pièces partout', START_SPEED: 85, MAX_SPEED: 140, ACCEL: 1, HARD: .25, FIGURES: .08, BARRIERS: .3, HURDLES: 1, WALL: 1, DENSE: true },
  ],
  LANE_CHANGE_SPEED: 64, GRAVITY: 122, JUMP: 46, ROLL_TIME: 0.6, DANGER_TIME: 4,
  TRAIN_HEIGHT: 11, LAVA_LEVEL: .6, LAVA_BOUNCES: 2, LAVA_JUMP: 61, CAR_LENGTH: 40, RAMP_LENGTH: 16, LOW_TOP: 3.5, HIGH_BOTTOM: 3.2, HIGH_TOP: 6.4, BARRIER_LENGTH: 1.4,
  COINS_PER_SECOND: 5,
  // accessoires de la boutique (memes listes que Config.luau)
  CAPES: [
    { id: 'createur', name: 'Cape Creator', price: 0, creator: true, colors: ['#18141e', '#ffc43c'] },
    { id: 'cc', name: 'Cape CC', short: 'CC', price: 0, gift: true, colors: ['#3ce650', '#5a28be'] }, // seulement offerte par le createur
    { id: 'noire', name: 'Cape noire', price: 300, colors: ['#2c2c32', '#101014'] },
    { id: 'rouge', name: 'Cape rouge', price: 300, colors: ['#c81a22', '#6e0812'] },
    { id: 'camo', name: 'Cape camo', price: 600, colors: ['#70744a', '#343a24'] },
    { id: 'royale', name: 'Cape royale', price: 900, colors: ['#7a143c', '#f0ece2'] },
    { id: 'flammes', name: 'Cape en feu', price: 1200, colors: ['#1e0e0e', '#ff8214'] },
    { id: 'saphir', name: 'Cape saphir', price: 1500, colors: ['#3032be', '#eef7ff'] },
    { id: 'rubis', name: 'Cape rubis', price: 1500, colors: ['#b20e2a', '#ffece2'] },
    { id: 'spectre', name: 'Cape spectre', price: 1800, colors: ['#2e185c', '#e2b4ff'] },
    { id: 'galaxie', name: 'Cape galaxie', price: 2000, colors: ['#181450', '#be46d2'] },
    { id: 'aurore', name: 'Cape aurore', price: 2500, colors: ['#0a6e78', '#d6ffe8'] },
  ],
  SKINS: [
    { id: 'ninja', name: 'Ninja', price: 0, colors: ['#28282e', '#141418'] },
    { id: 'street', name: 'Capuche rouge', price: 400, colors: ['#d61a18', '#e2e2e6'] },
    { id: 'casual', name: 'Teddy', price: 500, colors: ['#1c2c60', '#eee4cc'] },
    { id: 'soldat', name: 'Soldat', price: 800, colors: ['#70744a', '#343a24'] },
    { id: 'renard', name: 'Renard', price: 1000, colors: ['#e8701e', '#f6eee2'] },
    { id: 'neon', name: 'Néon', price: 1200, colors: ['#00ecff', '#ff2eaa'] },
    { id: 'aviateur', name: 'Aviateur', price: 1300, colors: ['#8c5836', '#f0e2c6'] },
    { id: 'galaxie-skin', name: 'Galaxie', price: 1500, colors: ['#301e82', '#c850d2'] },
    { id: 'lagon', name: 'Lagon', price: 1600, colors: ['#28d6c8', '#102c54'] },
    { id: 'glace', name: 'Glace', price: 1800, colors: ['#f0faff', '#185cc8'] },
    { id: 'volcan', name: 'Volcan', price: 2200, colors: ['#ff7014', '#2c262a'] },
    { id: 'dragon', name: 'Dragon', price: 2500, colors: ['#e8301e', '#f6b432'] },
    { id: 'lumineux', name: 'Lumineux', price: 3500, colors: ['#ffffff', '#7df0ff'] },
    { id: 'or', name: 'Tout en or', price: 3000, colors: ['#ffd65a', '#be7c14'] },
  ],
  CREATOR_NAME: 'Noxey', // affiche quand le createur offre quelque chose
  rarity: i => i.creator ? ['Unique', '#ff4c8c'] : i.gift ? ['Vidéaste', '#22c24a'] : i.price >= 1800 ? ['Légendaire', '#ffa81e'] : i.price >= 900 ? ['Épique', '#b04cff'] : i.price >= 400 ? ['Rare', '#2c9cff'] : ['Commun', '#8c94ac'],
};

const STEP = 1 / 120, STEP_UP = 2, PLAYER_HALF = 1.05, TRIP = 24, LATE_JUMP = 0.08, STAND_HEIGHT = 4.2, ROLL_HEIGHT = 2;
const COIN_RADIUS = 1.15, LOW_COIN = 1.6, HIGH_COIN = 4.7;
const TRAIN_APPROACH = 0.5, TRAIN_WAKE = 200;
const HALF_WIDTH = { train: 4, ramp: 4, low: 3.5, high: 3.5 };

function surfaceOf(o, near, z) {
  return o.kind === 'ramp' ? o.top * clamp((z - near) / o.len, 0, 1) : o.top;
}

// On se pose aussi sur les barrieres, des qu'on arrive presque au-dessus
const stepOf = o => o.kind === 'low' ? 1.9 : o.kind === 'high' ? 2.5 : STEP_UP;

export class Sim {
  constructor(config, { rng }) {
    Object.assign(this, {
      cfg: config, rng,
      lastX: 0, lastY: 0, lastZ: 0, viewX: 0, viewY: 0, viewZ: 0,
      time: 0, clean: 0, stopped: false, z: 0, cruise: config.START_SPEED, speed: config.START_SPEED,
      lane: 0, x: 0, y: 0, vy: 0, grounded: true, sinceGround: 0, jumpBuffer: 0,
      roll: 0,
      dead: false, bumped: null, bumps: 0, passing: null, warned: null, bounces: 0, rebound: false, obstacles: [], pickups: [], events: [], nextId: 0, accumulator: 0,
      path: 0, pathLog: [], busy: { '-1': 0, 0: 0, 1: 0 }, rowZ: 0, nextRow: 150,
    });
    if (config.LAVA) { // on part sur un toit
      this.y = this.lastY = this.viewY = config.TRAIN_HEIGHT;
      this.addPlatform(0, -30, 4);
      this.nextRow = this.busy[0];
    }
    this.generate();
  }
  emit(kind, obj) { this.events.push({ kind, obj }); }
  drainEvents() { const e = this.events; this.events = []; return e; }

  // ===== Generation de la piste =====
  addObstacle(kind, lane, z, len, bottom, top, extra) {
    const o = { id: ++this.nextId, kind, lane, z, len, bottom, top, ...extra };
    this.obstacles.push(o);
    this.emit('spawn', o);
    return o;
  }
  addPickup(kind, lane, z, y) {
    const p = { id: ++this.nextId, kind, lane, z, y };
    this.pickups.push(p);
    this.emit('spawn', p);
  }
  // base : hauteur du sol sous la barriere (0, ou le toit d'un train)
  addBarrier(lane, z, base = 0, kind = this.rng() < 0.55 ? 'low' : 'high') {
    const c = this.cfg;
    if (kind === 'low') return this.addObstacle('low', lane, z, c.BARRIER_LENGTH, base, base + c.LOW_TOP, { base });
    return this.addObstacle('high', lane, z, c.BARRIER_LENGTH, base + c.HIGH_BOTTOM, base + c.HIGH_TOP, { base });
  }
  // part des obstacles difficiles : elle monte avec la distance
  hardness(z) { return z < 300 ? 0 : Math.min(.7, this.cfg.HARD + z / 9000); }
  // barriere sur toute la largeur : changer de couloir ne sert a rien
  addBarrierWall(path, z, wanted) {
    const { kind, len, bottom, top } = this.addBarrier(path, z, 0, wanted);
    for (let lane = -1; lane <= 1; lane++) if (lane !== path && this.busy[lane] + this.cruise * .55 <= z) this.addObstacle(kind, lane, z, len, bottom, top, { base: 0 });
    return kind;
  }
  addCoinHurdle(lane, z) {
    const around = this.cfg.DENSE ? [-4, 0, 4] : [0]; // mode dense : trois rangees au lieu d'une
    const low = this.rng() < 0.5;
    for (const k of around) {
      this.addPickup('coin', lane, z + k, low ? LOW_COIN : HIGH_COIN);
      if (!low) this.addPickup('coin', lane, z + k, HIGH_COIN + 2.6);
    }
    return [low ? 'low' : 'high', z + around[0]];
  }
  // barriere ou pieces sur un toit : renvoie le geste a faire et l'endroit ou ca commence
  addRoofHurdle(lane, z, barrier) {
    const H = this.cfg.TRAIN_HEIGHT;
    if (barrier && this.rng() < barrier) return [this.addBarrier(lane, z, H).kind, z];
    if (this.rng() < .6) { for (const k of [-3.5, 0, 3.5]) this.addPickup('coin', lane, z + k, H + LOW_COIN); return ['low', z - 3.5]; }
    for (const k of [-2, 2]) for (const y of [0, 2.6]) this.addPickup('coin', lane, z + k, H + HIGH_COIN + y);
    return ['high', z];
  }
  // barrieres et rangees de pieces sur le toit (voir Sim.luau)
  addRoofCoins(lane, z, len) {
    for (let d = Math.min(Math.max(20, this.cruise * .4), len / 2); d <= len - 12; d += Math.max(38, this.cruise * 1.05)) {
      this.addRoofHurdle(lane, z + d, d >= this.cruise * .4 ? .6 : 0);
    }
  }
  // ===== Mode Sol en lave (voir Sim.luau) =====
  addPlatform(lane, z, cars) {
    const c = this.cfg, color = 1 + Math.floor(this.rng() * 4);
    for (; cars > 0; cars -= 3) {
      const n = Math.min(3, cars);
      this.addObstacle('train', lane, z, n * c.CAR_LENGTH, 0, c.TRAIN_HEIGHT, { cars: n, color });
      z += n * c.CAR_LENGTH;
    }
    this.busy[lane] = z;
  }
  generateLava() {
    const speed = this.cruise, rng = this.rng, size = this.cfg.CAR_LENGTH, from = this.path;
    let finish = this.busy[from], start, d;
    const options = [from - 1, from + 1].filter(l => l >= -1 && l <= 1 && this.busy[l] <= finish - speed);
    if (options.length && rng() < .6) { // un train a cote commence avant la fin de celui-ci
      this.path = options[Math.floor(rng() * options.length)];
      start = finish - speed * .9; d = finish + speed * .5;
      this.pathLog.push({ z: start + speed * .15, lane: from, kind: 'none' });
      if (rng() < .8) for (let k = finish - speed * .3; k <= finish - 3; k += 5) this.addPickup('coin', from, k, this.cfg.TRAIN_HEIGHT + 2.5); // au bout du train a quitter
    } else { // un trou a sauter
      start = finish + speed * (.2 + rng() * .14); d = start + speed * .9;
      this.pathLog.push({ z: finish, lane: from, kind: 'low' });
    }
    const path = this.path;
    this.addPlatform(path, start, Math.ceil(speed * (1.7 + rng() * 1.7) / size));
    finish = this.busy[path];
    for (; d <= finish - speed * 1.05; d += Math.max(36, speed * (.95 - this.hardness(d) * .15))) {
      const [kind, z] = this.addRoofHurdle(path, d, .35 + this.hardness(d) * .6);
      this.pathLog.push({ z, lane: path, kind });
    }
    for (let lane = -1; lane <= 1; lane++) { // les autres trains
      if (lane === path || rng() >= .9) continue;
      const z = Math.max(this.busy[lane] + speed * .5, start + rng() * speed * .5), room = Math.min(3, Math.floor((finish - speed * 1.2 - z) / size));
      if (room < 1) continue;
      this.addPlatform(lane, z, 1 + Math.floor(rng() * room));
      if (rng() < .8) { for (let k = z + 4; k <= this.busy[lane] - 4; k += 5) this.addPickup('coin', lane, k, this.cfg.TRAIN_HEIGHT + 2.5); }
      else this.addBarrier(lane, (z + this.busy[lane]) / 2, this.cfg.TRAIN_HEIGHT);
    }
    this.nextRow = finish;
  }
  addTrain(lane, z, onlyRamp) {
    const c = this.cfg, H = c.TRAIN_HEIGHT;
    const cars = 1 + Math.floor(this.rng() * 3), len = cars * c.CAR_LENGTH;
    const r = this.rng(), color = 1 + Math.floor(this.rng() * 4);
    if (onlyRamp || r < 0.35) {
      this.addObstacle('ramp', lane, z, c.RAMP_LENGTH, 0, H);
      z += c.RAMP_LENGTH;
      this.addObstacle('train', lane, z, len, 0, H, { cars, color });
      this.addRoofCoins(lane, z, len);
      this.busy[lane] = z + len;
    } else if (r < .55 + this.hardness(z) * .4 && z > 500) {
      this.addObstacle('train', lane, z, len, 0, H, { cars, color, moving: true });
      this.busy[lane] = z + len + TRAIN_WAKE * TRAIN_APPROACH + 10;
    } else {
      this.addObstacle('train', lane, z, len, 0, H, { cars, color });
      this.addRoofCoins(lane, z, len);
      this.busy[lane] = z + len;
    }
  }
  // Figures : des obstacles a la suite sur les trois couloirs. Renvoie l'endroit ou la figure finit.
  generateFigure(path, start, z) {
    const { rng, cfg: { DENSE: dense, CAR_LENGTH, RAMP_LENGTH, TRAIN_HEIGHT } } = this;
    const gap = Math.max(54, this.cruise * .95); // le temps de finir un geste avant le suivant
    const wall = kind => this.pathLog.push({ z, lane: path, kind: this.addBarrierWall(path, z, kind) });
    const hurdle = () => { const [kind, from] = this.addCoinHurdle(path, z); this.pathLog.push({ z: from, lane: path, kind }); };
    const coin = (lane, d, y) => { this.addPickup('coin', lane, d, y); if (dense) this.addPickup('coin', lane, d, y + 2.6); };
    const share = this.cfg.WALL ?? Math.min(.9, .45 + z / 12000);
    const line = (from, to) => { // des pieces dans les mauvais couloirs
      for (let lane = -1; lane <= 1; lane++) if (lane !== path && rng() < share) for (let d = from; d <= to; d += dense ? 4 : 6) coin(lane, d, 2.5);
    };
    const pick = rng(), alley = pick >= .35 && pick < .6 && path === 0;
    if (!alley) line(start, z - 9);
    if (pick < .35) { // trois rangees : haute, basse, haute (ou l'inverse), des pieces entre deux
      const low = rng() < .35;
      for (let i = 1; i <= 3; i++) {
        wall((i % 2 === 1) === low ? 'low' : 'high');
        if (i < 3) {
          if (dense) line(z + gap * .4, z + gap * .85);
          else for (let lane = -1; lane <= 1; lane++) if (lane !== path && rng() < .75) coin(lane, z + gap / 2, 2.5);
          z += gap;
        }
      }
    } else if (alley) { // allee : des pieces des deux cotes, tout se passe au milieu
      const first = z;
      for (const kind of ['low', 'high', 'low']) {
        this.addBarrier(0, z, 0, kind);
        this.pathLog.push({ z, lane: 0, kind });
        z += gap;
      }
      hurdle();
      for (let d = Math.min(start, first); d <= z; d += dense ? 5 : 6) { coin(-1, d, 2.5); coin(1, d, 2.5); }
    } else if (pick < .8) { // barrieres basses, puis un bouquet de pieces
      wall('low');
      z += gap;
      hurdle();
      for (let lane = -1; lane <= 1; lane++) if (lane !== path) for (let k = -1; k <= 1; k++) this.addPickup('coin', lane, z + k * 3, 3.2 + k * 1.7);
    } else { // trois rampes vers trois trains
      const cars = 2 + Math.floor(rng() * 2), len = cars * CAR_LENGTH, roof = z + RAMP_LENGTH;
      this.pathLog.push({ z, lane: path, kind: 'none' });
      for (let lane = -1; lane <= 1; lane++) {
        this.addObstacle('ramp', lane, z, RAMP_LENGTH, 0, TRAIN_HEIGHT);
        this.addObstacle('train', lane, roof, len, 0, TRAIN_HEIGHT, { cars, color: 1 + Math.floor(rng() * 4) });
        this.busy[lane] = roof + len;
        if (lane !== path) this.addRoofCoins(lane, roof, len);
      }
      const d = Math.max(24, this.cruise * .6);
      if (d <= len - this.cruise * .4) {
        const [kind, from] = this.addRoofHurdle(path, roof + d, .6);
        this.pathLog.push({ z: from, lane: path, kind });
      }
      z = roof + len;
      this.pathLog.push({ z, lane: path, kind: 'none' }); // rester sur ce train jusqu'au bout
    }
    return z;
  }
  generateRow() {
    const prev = this.rowZ, rng = this.rng;
    let z = this.nextRow;
    // 1. Le couloir sur : il ne bouge que vers un couloir libre
    const oldPath = this.path;
    const options = [oldPath - 1, oldPath + 1].filter(l => l >= -1 && l <= 1 && this.busy[l] <= prev - 4);
    if (options.length && rng() < 0.5) this.path = options[Math.floor(rng() * options.length)];
    const path = this.path;
    if (Math.max(this.busy[-1], this.busy[0], this.busy[1]) + this.cruise * .55 <= z && rng() < Math.min(.65, this.cfg.FIGURES + z / 12000)) {
      this.rowZ = this.generateFigure(path, prev + Math.max(33, this.cruise * .6), z);
      this.nextRow = this.rowZ + Math.max(55, this.cruise * 1.05);
      return;
    }
    let kind = 'none', from = z;
    const hard = rng() < this.hardness(z), double = hard && rng() < .5;
    const choice = rng();
    if (hard) kind = this.addBarrierWall(path, z);
    else if (choice < this.cfg.BARRIERS) kind = this.addBarrier(path, z).kind;
    else if (choice < this.cfg.HURDLES) [kind, from] = this.addCoinHurdle(path, z);
    this.pathLog.push({ z: from, lane: path, kind });
    const busy = { ...this.busy };
    // 2. Les autres couloirs (le milieu d'abord)
    for (const lane of [0, -1, 1]) {
      if (!hard && lane !== path && this.busy[lane] + this.cruise * 0.55 <= z) {
        const r = rng();
        const trapped = lane !== 0 && path === -lane && this.busy[0] > z;
        if (r < 0.5) this.addTrain(lane, z, trapped);
        else if (r < 0.7) this.addBarrier(lane, z);
        else this.addCoinHurdle(lane, z);
      }
    }
    // 3. Murs de pieces dans les mauvais couloirs
    const wall = this.cfg.WALL ?? Math.min(0.9, 0.45 + z / 12000);
    const dense = this.cfg.DENSE, start = prev + Math.max(33, this.cruise * (dense ? .5 : .6)), gap = dense ? 4 : 6;
    for (let lane = -1; lane <= 1; lane++) {
      if (lane !== path && rng() < wall) {
        for (let d = Math.max(start, busy[lane] + this.cruise * 0.55); d <= z - 9; d += gap) {
          this.addPickup('coin', lane, d, 2.5);
          if (dense) this.addPickup('coin', lane, d, 5.1); // trop haut pour sauter par-dessus
        }
      }
    }
    if (double) { // une deuxieme barriere juste apres : il faut enchainer deux gestes
      z += Math.max(44, this.cruise * .85);
      this.pathLog.push({ z, lane: path, kind: this.addBarrierWall(path, z) });
    }
    this.rowZ = z;
    this.nextRow = z + Math.max(55, this.cruise * (dense ? .95 : 1.05));
  }
  generate() { while (this.nextRow < this.z + this.cfg.VIEW) this.cfg.LAVA ? this.generateLava() : this.generateRow(); }

  // ===== Commandes du joueur =====
  move(dir) { if (!this.dead) this.lane = clamp(this.lane + dir, -1, 1); }
  jump() { this.jumpBuffer = .3; }
  slide() {
    if (this.dead) return;
    this.roll = this.cfg.ROLL_TIME;
    this.jumpBuffer = 0;
    if (!this.grounded) this.vy = Math.min(this.vy, -90);
    this.emit('roll');
  }

  // ===== Physique =====
  removePickup(i) { this.emit('remove', this.pickups.splice(i, 1)[0]); }
  removeObstacle(i) { this.emit('remove', this.obstacles.splice(i, 1)[0]); }
  nearOf(o, playerZ = this.z) {
    return o.moving ? o.z + Math.min(o.z - playerZ, TRAIN_WAKE) * TRAIN_APPROACH : o.z;
  }
  touches(o, near) {
    return this.z >= near && this.z <= near + o.len && Math.abs(this.x - o.lane * this.cfg.LANE_WIDTH) < HALF_WIDTH[o.kind] + PLAYER_HALF;
  }
  floor() {
    let best = 0;
    for (const o of this.obstacles) {
      const near = this.nearOf(o);
      if (this.touches(o, near)) {
        const top = surfaceOf(o, near, this.z);
        if (this.y >= top - stepOf(o)) best = Math.max(best, top);
      }
    }
    return best;
  }
  die(reason) { this.dead = true; this.deathReason = reason; this.emit('crash'); }
  // Bords rouges de l'ecran, de 0 a 1 : un flash, puis rouge jusqu'a ce que le choc soit oublie
  danger() {
    if (this.warned === null) return 0;
    const strong = .34 + .66 * Math.max(0, 1 - (this.time - this.warned) / .9);
    if (this.bumped === null || this.bounces >= this.cfg.LAVA_BOUNCES) return strong;
    return strong * clamp((this.cfg.DANGER_TIME - (this.time - this.bumped)) / .5, 0, 1); // il s'efface en douceur a la fin
  }
  // Un choc : on continue, mais un autre dans les 4 secondes fait perdre
  bump() {
    if (this.bumped === null) { this.bumped = this.warned = this.time; this.bumps++; this.emit('bump'); return true; }
    return this.time - this.bumped < BUMP_GRACE;
  }
  // Train en pleine face : perdu. Train de cote ou barriere ratee : un choc (le deuxieme fait perdre)
  hit(o, lateral) {
    const train = o.kind === 'train' || o.kind === 'ramp';
    if (train && (!lateral || !this.bump())) this.die('crash');
    else if (lateral) {
      const center = o.lane * this.cfg.LANE_WIDTH, side = this.x < center ? -1 : 1;
      this.x = center + side * (HALF_WIDTH[o.kind] + PLAYER_HALF + 0.05);
      this.lane = clamp(o.lane + side, -1, 1);
      this.emit('stumble');
    } else {
      this.passing = o;
      this.late ??= { obj: o, time: this.time }; // un saut tout de suite la pardonne
    }
  }
  // Pas de saut a temps : un choc, il trebuche par-dessus la barriere et continue
  missBarrier() {
    const o = this.late.obj;
    this.late = null;
    if (!this.bump()) this.die('crash');
    else if (o.kind === 'low' && this.grounded) { this.vy = TRIP; this.grounded = false; this.sinceGround = 1; }
  }
  checkObstacles(prevZ) {
    const height = this.roll > 0 ? ROLL_HEIGHT : STAND_HEIGHT;
    for (const o of this.obstacles) {
      const near = this.nearOf(o);
      if (this.rebound && o.kind === 'train') continue;
      if (o === this.passing) { if (!this.touches(o, near)) this.passing = null; continue; }
      if (!this.touches(o, near)) continue;
      const wall = o.kind === 'train' || o.kind === 'ramp';
      const blocked = wall
        ? this.y < surfaceOf(o, near, this.z) - STEP_UP
        : this.y < o.top - stepOf(o) && this.y + height > o.bottom;
      if (blocked && !wall && !this.grounded) { this.passing = o; continue; } // en l'air, on passe au-dessus de toutes les barrieres
      if (blocked) { this.hit(o, prevZ >= this.nearOf(o, prevZ)); return; }
    }
  }
  checkPickups(prevZ) {
    const height = this.roll > 0 ? ROLL_HEIGHT : STAND_HEIGHT;
    let touched;
    for (let i = this.pickups.length - 1; i >= 0; i--) {
      const p = this.pickups[i], side = Math.abs(p.lane * this.cfg.LANE_WIDTH - this.x);
      if (p.z < this.z - 15) this.removePickup(i);
      else if (p.z >= prevZ - COIN_RADIUS && p.z <= this.z + COIN_RADIUS && side < PLAYER_HALF + COIN_RADIUS
        && this.y < p.y + COIN_RADIUS && this.y + height > p.y - COIN_RADIUS) {
        this.removePickup(i);
        touched = p;
      }
    }
    if (touched) {
      this.emit('coin', touched);
      if (!this.stopped) { this.stopped = true; this.emit('timerStop'); } // la course continue
    }
  }
  tick(dt) {
    const c = this.cfg;
    this.time += dt;
    if (!this.stopped) this.clean += dt; // minuteur : temps sans toucher une piece
    if (this.bumped !== null && this.time - this.bumped >= c.DANGER_TIME) { // le choc est oublie
      this.bumped = null;
      if (this.bounces < c.LAVA_BOUNCES) this.warned = null;
    }
    this.cruise = Math.min(c.MAX_SPEED, c.START_SPEED + this.time * c.ACCEL);
    this.speed = this.cruise;
    const prevZ = this.z;
    this.z += this.speed * dt;
    const maxMove = c.LANE_CHANGE_SPEED * (0.7 + 0.5 * this.speed / c.MAX_SPEED) * dt;
    this.x += clamp(this.lane * c.LANE_WIDTH - this.x, -maxMove, maxMove);
    for (const k of ['roll', 'jumpBuffer']) this[k] = Math.max(0, this[k] - dt);
    this.vy -= c.GRAVITY * dt;
    this.y += this.vy * dt;
    if (c.LAVA && this.y <= c.LAVA_LEVEL) { // deux rebonds offerts, puis perdu
      if (this.bounces >= c.LAVA_BOUNCES) { this.die('lava'); return; }
      if (++this.bounces === c.LAVA_BOUNCES) this.warned = this.time;
      this.rebound = true; // en remontant, on traverse les trains pour se poser dessus
      this.y = c.LAVA_LEVEL + .01; this.vy = c.LAVA_JUMP;
      this.grounded = false; this.sinceGround = 1; this.roll = 0;
      this.emit('lavaBounce');
    } else if (this.vy <= 0) this.rebound = false;
    const floor = this.floor();
    if (this.y <= floor && this.vy <= 0) {
      if (!this.grounded) this.emit('land');
      this.y = floor; this.vy = 0; this.grounded = true; this.sinceGround = 0;
    } else { this.grounded = false; this.sinceGround += dt; }
    if (this.jumpBuffer > 0 && this.sinceGround < 0.08) {
      this.vy = c.JUMP;
      this.jumpBuffer = 0; this.roll = 0; this.grounded = false; this.sinceGround = 1;
      this.late = null;
      this.emit('jump');
    }
    if (this.late && this.time - this.late.time >= LATE_JUMP) { this.missBarrier(); if (this.dead) return; }
    this.checkObstacles(prevZ);
    if (!this.dead) this.checkPickups(prevZ);
  }
  step(dt) {
    this.accumulator += Math.min(dt, 0.25);
    while (this.accumulator >= STEP && !this.dead) {
      this.accumulator -= STEP;
      this.lastX = this.x; this.lastY = this.y; this.lastZ = this.z;
      this.tick(STEP);
    }
    // position affichee : entre les deux derniers pas, pour que rien ne tremble
    const a = this.dead ? 1 : this.accumulator / STEP;
    this.viewX = this.lastX + (this.x - this.lastX) * a;
    this.viewY = this.lastY + (this.y - this.lastY) * a;
    this.viewZ = this.lastZ + (this.z - this.lastZ) * a;
    for (let i = this.obstacles.length - 1; i >= 0; i--) {
      const o = this.obstacles[i];
      if (this.nearOf(o) + o.len < this.z - 40) this.removeObstacle(i);
    }
    while (this.pathLog[1] && this.pathLog[1].z < this.z - 40) this.pathLog.shift();
    this.generate();
  }
}
