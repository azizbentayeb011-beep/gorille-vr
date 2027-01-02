// Coin Runner - logique d'une course. Copie fidele de src/shared/Sim.luau et Config.luau.
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));

export const Config = {
  LANE_WIDTH: 9, VIEW: 450, START_SPEED: 45, MAX_SPEED: 110, ACCEL: 0.4,
  LANE_CHANGE_SPEED: 64, GRAVITY: 122, JUMP: 43, SUPER_JUMP: 59, ROLL_TIME: 0.6, JET_HEIGHT: 28,
  TRAIN_HEIGHT: 11, CAR_LENGTH: 40, RAMP_LENGTH: 16, LOW_TOP: 3.5, HIGH_BOTTOM: 3.2, HIGH_TOP: 6, BARRIER_LENGTH: 5,
  BOARD_TIME: 30, BOARD_PRICE: 300, START_BOARDS: 3, MAX_LEVEL: 5, SLOW_FACTOR: 0.65, COINS_PER_SECOND: 5,
  // accessoires de la boutique (memes listes que Config.luau)
  CAPES: [
    { id: 'createur', name: 'Cape Creator', price: 0, creator: true, colors: ['#18141e', '#ffc43c'] },
    { id: 'cc', name: 'Cape CC', price: 0, gift: true, colors: ['#3ce650', '#5a28be'] }, // seulement offerte par le createur
    { id: 'noire', name: 'Cape noire', price: 300, colors: ['#2c2c32', '#101014'] },
    { id: 'rouge', name: 'Cape rouge', price: 300, colors: ['#c81a22', '#6e0812'] },
    { id: 'camo', name: 'Cape camo', price: 600, colors: ['#70744a', '#343a24'] },
    { id: 'royale', name: 'Cape royale', price: 900, colors: ['#7a143c', '#f0ece2'] },
    { id: 'flammes', name: 'Cape en feu', price: 1200, colors: ['#1e0e0e', '#ff8214'] },
    { id: 'galaxie', name: 'Cape galaxie', price: 2000, colors: ['#181450', '#be46d2'] },
  ],
  SKINS: [
    { id: 'ninja', name: 'Ninja', price: 0, colors: ['#28282e', '#141418'] },
    { id: 'street', name: 'Capuche rouge', price: 400, colors: ['#d61a18', '#e2e2e6'] },
    { id: 'casual', name: 'Teddy', price: 500, colors: ['#1c2c60', '#eee4cc'] },
    { id: 'soldat', name: 'Soldat', price: 800, colors: ['#70744a', '#343a24'] },
    { id: 'neon', name: 'Néon', price: 1200, colors: ['#00ecff', '#ff2eaa'] },
    { id: 'galaxie-skin', name: 'Galaxie', price: 1500, colors: ['#301e82', '#c850d2'] },
    { id: 'glace', name: 'Glace', price: 1800, colors: ['#f0faff', '#185cc8'] },
    { id: 'dragon', name: 'Dragon', price: 2500, colors: ['#e8301e', '#f6b432'] },
    { id: 'or', name: 'Tout en or', price: 3000, colors: ['#ffd65a', '#be7c14'] },
  ],
  rarity: i => i.creator ? ['Unique', '#ff4c8c'] : i.gift ? ['Vidéaste', '#22c24a'] : i.price >= 1800 ? ['Légendaire', '#ffa81e'] : i.price >= 900 ? ['Épique', '#b04cff'] : i.price >= 400 ? ['Rare', '#2c9cff'] : ['Commun', '#8c94ac'],
  POWERS: [
    { id: 'repel', name: 'Anti-aimant', icon: '🧲', desc: 'Repousse les pièces', base: 8, perLevel: 2, price: 250 },
    { id: 'sneakers', name: 'Super baskets', icon: '👟', desc: 'Saute jusque sur les trains', base: 8, perLevel: 2, price: 250 },
    { id: 'slow', name: 'Ralenti', icon: '🐌', desc: 'La course ralentit', base: 6, perLevel: 1, price: 250 },
    { id: 'jet', name: 'Jetpack', icon: '🚀', desc: 'Vole au-dessus des trains', base: 6, perLevel: 1, price: 400 },
  ],
};

const STEP = 1 / 120, STEP_UP = 2, PLAYER_HALF = 1.05, STAND_HEIGHT = 4.2, ROLL_HEIGHT = 2;
const COIN_RADIUS = 1.15, LOW_COIN = 1.6, HIGH_COIN = 4.7, STUMBLE_TIME = 6;
const TRAIN_APPROACH = 0.5, TRAIN_WAKE = 200;
const HALF_WIDTH = { train: 4, ramp: 4, low: 4, high: 4 };

function surfaceOf(o, near, z) {
  return o.kind === 'ramp' ? o.top * clamp((z - near) / o.len, 0, 1) : o.top;
}

// On se pose aussi sur les barrieres, mais il faut arriver presque au-dessus
const stepOf = o => o.kind === 'train' || o.kind === 'ramp' ? STEP_UP : 1;

export class Sim {
  constructor(config, { rng, durations, boards = 0 }) {
    Object.assign(this, {
      cfg: config, rng, durations, boards,
      lastX: 0, lastY: 0, lastZ: 0, viewX: 0, viewY: 0, viewZ: 0,
      time: 0, clean: 0, stopped: false, z: 0, cruise: config.START_SPEED, speed: config.START_SPEED,
      lane: 0, x: 0, y: 0, vy: 0, grounded: true, sinceGround: 0, jumpBuffer: 0,
      roll: 0, invuln: 0, stumble: 0, board: 0,
      powers: { repel: 0, sneakers: 0, slow: 0, jet: 0 },
      dead: false, obstacles: [], pickups: [], events: [], nextId: 0, accumulator: 0,
      path: 0, pathLog: [], busy: { '-1': 0, 0: 0, 1: 0 }, rowZ: 0, nextRow: 150, nextPower: 350,
    });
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
  addPickup(kind, lane, z, y, power) {
    const p = { id: ++this.nextId, kind, lane, z, y, power, push: 0 };
    this.pickups.push(p);
    this.emit('spawn', p);
  }
  addBarrier(lane, z) {
    const c = this.cfg;
    if (this.rng() < 0.55) return this.addObstacle('low', lane, z, c.BARRIER_LENGTH, 0, c.LOW_TOP);
    return this.addObstacle('high', lane, z, c.BARRIER_LENGTH, c.HIGH_BOTTOM, c.HIGH_TOP);
  }
  addCoinHurdle(lane, z) {
    if (this.rng() < 0.5) {
      this.addPickup('coin', lane, z, LOW_COIN);
      return 'low';
    }
    this.addPickup('coin', lane, z, HIGH_COIN);
    this.addPickup('coin', lane, z, HIGH_COIN + 2.6);
    return 'high';
  }
  // rangees de pieces sur le toit : a sauter ou a passer en glissade (voir Sim.luau)
  addRoofCoins(lane, z, len) {
    const H = this.cfg.TRAIN_HEIGHT;
    for (let d = Math.min(Math.max(20, this.cruise * .4), len / 2); d <= len - 12; d += Math.max(38, this.cruise * 1.05)) {
      if (this.rng() < .6) for (const k of [-3.5, 0, 3.5]) this.addPickup('coin', lane, z + d + k, H + LOW_COIN);
      else for (const k of [-2, 2]) for (const y of [0, 2.6]) this.addPickup('coin', lane, z + d + k, H + HIGH_COIN + y);
    }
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
    } else if (r < 0.65 && z > 700) {
      this.addObstacle('train', lane, z, len, 0, H, { cars, color, moving: true });
      this.busy[lane] = z + len + TRAIN_WAKE * TRAIN_APPROACH + 10;
    } else {
      this.addObstacle('train', lane, z, len, 0, H, { cars, color });
      this.addRoofCoins(lane, z, len);
      this.busy[lane] = z + len;
    }
  }
  generateRow() {
    const prev = this.rowZ, z = this.nextRow, rng = this.rng;
    // 1. Le couloir sur : il ne bouge que vers un couloir libre
    const oldPath = this.path;
    const options = [oldPath - 1, oldPath + 1].filter(l => l >= -1 && l <= 1 && this.busy[l] <= prev + 6);
    if (options.length && rng() < 0.5) this.path = options[Math.floor(rng() * options.length)];
    const path = this.path;
    let kind = 'none';
    const choice = rng();
    if (choice < 0.4) kind = this.addBarrier(path, z).kind;
    else if (choice < 0.8) kind = this.addCoinHurdle(path, z);
    this.pathLog.push({ z, lane: path, kind });
    const busy = { ...this.busy };
    // 2. Les autres couloirs (le milieu d'abord)
    for (const lane of [0, -1, 1]) {
      if (lane !== path && this.busy[lane] + this.cruise * 0.55 <= z) {
        const r = rng();
        const trapped = lane !== 0 && path === -lane && this.busy[0] > z;
        if (r < 0.5) this.addTrain(lane, z, trapped);
        else if (r < 0.7) this.addBarrier(lane, z);
        else this.addCoinHurdle(lane, z);
      }
    }
    // 3. Murs de pieces dans les mauvais couloirs
    const wall = Math.min(0.9, 0.45 + z / 12000);
    const start = prev + Math.max(33, this.cruise * 0.6);
    for (let lane = -1; lane <= 1; lane++) {
      if (lane !== path && rng() < wall) {
        for (let d = Math.max(start, busy[lane] + this.cruise * 0.55); d <= z - 9; d += 6) this.addPickup('coin', lane, d, 2.5);
      }
    }
    if (z >= this.nextPower) {
      const powers = this.cfg.POWERS;
      this.addPickup('power', path, (prev + z) / 2, 3, powers[Math.floor(rng() * powers.length)].id);
      this.nextPower = z + 500 + rng() * 400;
    }
    this.rowZ = z;
    this.nextRow = z + Math.max(55, this.cruise * 1.05);
  }
  generate() { while (this.nextRow < this.z + this.cfg.VIEW) this.generateRow(); }

  // ===== Commandes du joueur =====
  move(dir) { if (!this.dead) this.lane = clamp(this.lane + dir, -1, 1); }
  jump() { this.jumpBuffer = 0.15; }
  slide() {
    if (this.dead || this.powers.jet > 0) return;
    this.roll = this.cfg.ROLL_TIME;
    this.jumpBuffer = 0;
    if (!this.grounded) this.vy = Math.min(this.vy, -90);
    this.emit('roll');
  }
  useBoard() {
    if (this.dead || this.board > 0 || this.boards <= 0) return false;
    this.boards--;
    this.board = this.cfg.BOARD_TIME;
    this.emit('board');
    return true;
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
  clearAhead(distance) {
    for (let i = this.obstacles.length - 1; i >= 0; i--) if (this.nearOf(this.obstacles[i]) < this.z + distance) this.removeObstacle(i);
    for (let i = this.pickups.length - 1; i >= 0; i--) {
      const p = this.pickups[i];
      if (p.kind === 'coin' && p.z < this.z + distance) this.removePickup(i);
    }
  }
  die(reason) { this.dead = true; this.deathReason = reason; this.emit('crash'); }
  breakBoard() {
    this.board = 0;
    this.invuln = 2;
    this.clearAhead(120);
    this.emit('boardBreak');
  }
  hit(o, lateral) {
    if (lateral) {
      const center = o.lane * this.cfg.LANE_WIDTH, side = this.x < center ? -1 : 1;
      this.x = center + side * (HALF_WIDTH[o.kind] + PLAYER_HALF + 0.05);
      this.lane = clamp(o.lane + side, -1, 1);
      if (this.invuln > 0) return;
      if (this.board <= 0) {
        if (this.stumble > 0) this.die('caught');
        else { this.stumble = STUMBLE_TIME; this.emit('stumble'); }
        return;
      }
    }
    if (this.invuln > 0) this.clearAhead(20);
    else if (this.board > 0) this.breakBoard();
    else this.die('crash');
  }
  checkObstacles(prevZ) {
    const height = this.roll > 0 ? ROLL_HEIGHT : STAND_HEIGHT;
    for (const o of this.obstacles) {
      const near = this.nearOf(o);
      if (!this.touches(o, near)) continue;
      const blocked = o.kind === 'train' || o.kind === 'ramp'
        ? this.y < surfaceOf(o, near, this.z) - STEP_UP
        : this.y < o.top - stepOf(o) && this.y + height > o.bottom;
      if (blocked) { this.hit(o, prevZ >= this.nearOf(o, prevZ)); return; }
    }
  }
  checkPickups(prevZ, dt) {
    const height = this.roll > 0 ? ROLL_HEIGHT : STAND_HEIGHT;
    let touched;
    for (let i = this.pickups.length - 1; i >= 0; i--) {
      const p = this.pickups[i], side = Math.abs(p.lane * this.cfg.LANE_WIDTH - this.x);
      if (p.push > 0) {
        p.push += dt * 4;
        if (p.push >= 1) this.removePickup(i);
      } else if (p.z < this.z - 15) this.removePickup(i);
      else if (p.kind === 'power') {
        if (p.z >= prevZ - 2.5 && p.z <= this.z + 2.5 && side < 3.2 && Math.abs(p.y - this.y - 2.5) < 3.8) {
          this.removePickup(i);
          this.powers[p.power] = this.durations[p.power];
          this.emit('power', p);
          if (p.power === 'jet') { this.roll = 0; this.grounded = false; }
        }
      } else if (this.powers.repel > 0 && p.z < this.z + 45 && p.z > this.z) p.push = dt;
      else if (p.z >= prevZ - COIN_RADIUS && p.z <= this.z + COIN_RADIUS && side < PLAYER_HALF + COIN_RADIUS
        && this.y < p.y + COIN_RADIUS && this.y + height > p.y - COIN_RADIUS) {
        this.removePickup(i);
        touched = p;
      }
    }
    if (touched && this.invuln <= 0) {
      this.emit('coin', touched);
      if (this.stopped) return; // le minuteur est deja arrete : plus rien a perdre
      if (this.board > 0) this.breakBoard();
      else { this.stopped = true; this.emit('timerStop'); } // la course continue
    }
  }
  tick(dt) {
    const c = this.cfg, P = this.powers;
    this.time += dt;
    if (!this.stopped) this.clean += dt; // minuteur : temps sans toucher une piece
    this.cruise = Math.min(c.MAX_SPEED, c.START_SPEED + this.time * c.ACCEL);
    this.speed = this.cruise * (P.slow > 0 ? c.SLOW_FACTOR : 1);
    const prevZ = this.z;
    this.z += this.speed * dt;
    const maxMove = c.LANE_CHANGE_SPEED * (0.7 + 0.5 * this.speed / c.MAX_SPEED) * dt;
    this.x += clamp(this.lane * c.LANE_WIDTH - this.x, -maxMove, maxMove);
    for (const k of ['roll', 'invuln', 'stumble', 'jumpBuffer']) this[k] = Math.max(0, this[k] - dt);
    if (this.board > 0) {
      this.board = Math.max(0, this.board - dt);
      if (this.board === 0) this.emit('boardEnd');
    }
    const flying = P.jet > 0;
    for (const k in P) P[k] = Math.max(0, P[k] - dt);
    if (flying) {
      this.vy = 0;
      this.y += (c.JET_HEIGHT - this.y) * Math.min(1, dt * 5);
      this.grounded = false; this.sinceGround = 1;
      if (P.jet <= 0) this.invuln = 2.5;
    } else {
      this.vy -= c.GRAVITY * dt;
      this.y += this.vy * dt;
      const floor = this.floor();
      if (this.y <= floor && this.vy <= 0) {
        if (!this.grounded) this.emit('land');
        this.y = floor; this.vy = 0; this.grounded = true; this.sinceGround = 0;
      } else { this.grounded = false; this.sinceGround += dt; }
      if (this.jumpBuffer > 0 && this.sinceGround < 0.08) {
        this.vy = P.sneakers > 0 ? c.SUPER_JUMP : c.JUMP;
        this.jumpBuffer = 0; this.roll = 0; this.grounded = false; this.sinceGround = 1;
        this.emit('jump');
      }
      this.checkObstacles(prevZ);
    }
    if (!this.dead) this.checkPickups(prevZ, dt);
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
