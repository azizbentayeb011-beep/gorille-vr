// Squelette et poses : copie de src/client/Human.luau
import * as T from 'three';

const REST = {
  pitch: 0, yaw: 0, roll: 0, spine: 0, twist: 0, bend: 0, nod: 0, look: 0, up: 0,
  hipL: 0, kneeL: .05, ankleL: 0, hipR: 0, kneeR: .05, ankleR: 0, apart: .06,
  armL: .05, outL: .14, elbowL: .25, armR: .05, outR: .14, elbowR: .25,
};
const pose = v => ({ ...REST, ...v });
export const POSES = {
  idle(t) {
    const sway = Math.sin(t * 2.6);
    const beat = 0.5 + 0.5 * Math.sin(t * 5.2);
    return pose({
        up: 0, bend: 0.035 * sway, roll: 0.03 * sway, yaw: 0.05 * sway, spine: -0.02 + 0.025 * beat, nod: 0.05 + 0.09 * beat, look: 0.3 * Math.sin(t * 0.55), twist: 0.07 * sway,
        hipL: 0.05 + 0.09 * beat, kneeL: 0.1 + 0.18 * beat, ankleL: 0.05 + 0.09 * beat, hipR: 0.12 + 0.09 * beat, kneeR: 0.24 + 0.18 * beat, ankleR: 0.12 + 0.09 * beat, apart: 0.12,
        armL: 0.05 + 0.1 * sway, armR: 0.05 - 0.1 * sway, outL: 0.2 + 0.05 * beat, outR: 0.2 + 0.05 * beat, elbowL: 0.4 + 0.12 * beat, elbowR: 0.4 + 0.12 * beat,
    });
  },
  // foulee legere : sur la pointe des pieds, corps en l'air quand les jambes sont ouvertes
  run(phase, power) {
    const leg = p => [.36 + (.76 + .2 * power) * Math.sin(p), .2 + (1.6 + .3 * power) * Math.max(0, Math.cos(p)) ** 1.25, -.3 + .28 * Math.max(0, -Math.sin(p))];
    const [hipL, kneeL, ankleL] = leg(phase), [hipR, kneeR, ankleR] = leg(phase + Math.PI), s = Math.sin(phase), c = Math.cos(phase);
    return pose({
      pitch: -.09 - .09 * power, spine: -.1, twist: -.32 * s, yaw: .16 * s, roll: .045 * c, bend: -.07 * c,
      nod: .15, look: .16 * s, up: .05 + (.34 + .1 * power) * s * s, hipL, kneeL, ankleL, hipR, kneeR, ankleR,
      armL: -.12 - .95 * s, armR: -.12 + .95 * s, outL: .2 + .08 * c, outR: .2 - .08 * c, elbowL: 1.4 - .5 * s, elbowR: 1.4 + .5 * s,
    });
  },
  skate(t) {
    const sway = Math.sin(t * 3.2);
    return pose({
        yaw: -1.15, pitch: -0.1, spine: -0.2 + 0.04 * sway, bend: 0.07 * sway, look: 0.9, apart: 0.42,
        hipL: 0.72 + 0.1 * sway, kneeL: 1 + 0.18 * sway, ankleL: 0.3 + 0.08 * sway, hipR: 0.72 + 0.1 * sway, kneeR: 1 + 0.18 * sway, ankleR: 0.3 + 0.08 * sway,
        armL: 0.25, outL: 1.05 + 0.16 * sway, elbowL: 0.4, armR: 0.2, outR: 0.95 - 0.16 * sway, elbowR: 0.5,
    });
  },
  fly(t) {
    const sway = Math.sin(t * 2.4);
    const kick = Math.sin(t * 7);
    return pose({
        pitch: -0.85 + 0.05 * sway, roll: 0.06 * sway, spine: 0.2, nod: 0.55, hipL: 0.02 + 0.22 * kick, kneeL: 0.4 - 0.2 * kick, ankleL: -0.6, hipR: 0.02 - 0.22 * kick, kneeR: 0.4 + 0.2 * kick, ankleR: -0.6,
        armL: -0.4, outL: 0.75 + 0.12 * sway, elbowL: 0.25, armR: -0.4, outR: 0.75 - 0.12 * sway, elbowR: 0.25,
    });
  },
  grab: pose({ pitch: -0.05, yaw: -0.35, spine: -0.3, nod: 0.1, hipL: 1.75, kneeL: 1.9, ankleL: -0.3, hipR: 0.55, kneeR: 1.5, ankleR: -0.5, apart: 0.2, armL: 0.75, elbowL: 0.25, outL: 0.25, armR: 0.4, elbowR: 0.35, outR: 2.1 }),
  spin: pose({ pitch: -0.04, spine: -0.06, hipL: 0.9, kneeL: 1.5, ankleL: -0.5, hipR: -0.1, kneeR: 0.45, ankleR: -0.6, armL: 0.9, elbowL: 1.7, outL: 0.25, armR: 0.7, elbowR: 1.7, outR: 0.25, look: 0.3 }),
  flip: pose({ pitch: -0.1, spine: -0.6, nod: -0.4, hipL: 1.95, kneeL: 2.1, ankleL: -0.3, hipR: 1.8, kneeR: 2.15, ankleR: -0.3, apart: 0.12, armL: 1.15, elbowL: 0.9, outL: 0.15, armR: 1.15, elbowR: 0.9, outR: 0.15 }),
  fall: pose({ pitch: -0.1, spine: -0.06, hipL: 0.75, kneeL: 0.85, ankleL: -0.35, hipR: 0.05, kneeR: 0.45, ankleR: -0.45, apart: 0.12, armL: 0.35, outL: 1.35, elbowL: 0.4, armR: 0.15, outR: 1.35, elbowR: 0.4 }),
  slide: pose({ pitch: 1.1, yaw: -0.3, roll: 0.12, spine: -0.35, nod: -0.5, look: 0.25, hipL: 0.5, kneeL: 0.08, ankleL: 0.1, hipR: 1.25, kneeR: 1.75, armL: -0.8, outL: 0.45, elbowL: 0.25, armR: 0.9, outR: 1.3, elbowR: 0.5 }),
  ollie: pose({ yaw: -1.15, pitch: -0.1, spine: -0.35, nod: 0.15, hipL: 1.5, kneeL: 1.85, ankleL: 0.35, hipR: 1.35, kneeR: 1.8, ankleR: 0.35, apart: 0.34, look: 0.9, armL: 0.2, outL: 1.5, elbowL: 0.35, armR: 0.1, outR: 1.35, elbowR: 0.45 }),
  crouch: pose({ yaw: -1.15, pitch: -.35, spine: -.75, nod: .5, hipL: 1.75, kneeL: 2.25, ankleL: .45, hipR: 1.75, kneeR: 2.25, ankleR: .45, apart: .4, look: .9, armL: .9, outL: .8, elbowL: .5, armR: .1, outR: .9, elbowR: .5 }),
  down: pose({ pitch: 1.5, spine: .05, hipL: .35, kneeL: .7, hipR: .02, kneeR: .15, apart: .2, armL: .3, outL: 1.15, elbowL: .5, armR: .2, outR: 1.3, elbowR: .4, look: .4 }),
};

const move = (x, y, z) => new T.Matrix4().makeTranslation(x, y, z);
const turn = (x, y, z) => new T.Matrix4().makeRotationFromEuler(new T.Euler(x, y, z)); // ordre X, Y, Z comme CFrame.Angles
const mul = (...m) => m.reduce((a, b) => a.multiply(b), new T.Matrix4());

const CAPE_BANDS = 12, CAPE_LENGTH = 2.6; // comme dans Body.luau

export class Human {
  constructor(kit, data, material) {
    this.group = new T.Group();
    this.girth = data.girth;
    this.scale = data.scale;
    this.long = data.long ?? { spine: 1, arm: 1, fore: 1, thigh: 1, shin: 1 }; // un enfant a des membres plus courts
    this.pose = { ...REST };
    this.kit = kit;
    this.material = material;
    this.parts = { body: {}, cape: {} };
    this.bands = Array(CAPE_BANDS).fill(.15);
    this.bandSpeed = Array(CAPE_BANDS).fill(0);
    this.sides = Array(CAPE_BANDS).fill(0);
    this.sideSpeed = Array(CAPE_BANDS).fill(0);
    this.slide = 0;
    this.wind = this.gust = this.capeTime = 0;
    this.dress('body', data.items);
  }
  // Remplace les morceaux du corps ('body') ou de la cape ('cape')
  dress(slot, items) {
    for (const o of Object.values(this.parts[slot])) {
      this.group.remove(o);
      o.traverse(m => m.geometry?.dispose());
    }
    const byBone = {}, parts = this.parts[slot] = {};
    for (const p of items) (byBone[p[13].bone] ??= []).push(p);
    for (const [bone, list] of Object.entries(byBone)) {
      const o = this.kit.build(this.kit.bake(list), this.material);
      o.matrixAutoUpdate = false;
      parts[bone] = o;
      this.group.add(o);
    }
  }
  // Fait vivre la cape (meme calcul que Human.luau). speed : vent de face (0 a 1) ;
  // rise : vitesse verticale ; x : position sur la largeur, elle traine quand on change de voie
  updateCape(dt, speed, rise, x) {
    dt = Math.max(.001, Math.min(.05, dt));
    this.wind += (speed - this.wind) * (1 - Math.exp(-dt * 5));
    this.gust = Math.max(0, this.gust - dt * .9);
    const wind = Math.min(1, this.wind + this.gust * .7), n = this.bands.length;
    this.capeTime += dt * (2.4 + 9 * wind);
    const slide = Math.max(-60, Math.min(60, (x - (this.lastX ?? x)) / dt));
    this.lastX = x;
    this.slide += (slide - this.slide) * (1 - Math.exp(-dt * 18));
    const time = this.capeTime, pull = Math.abs(this.slide) / 60;
    const lift = Math.max(-.35, Math.min(.7, -rise * .026)); // s'ouvre en grand quand on retombe
    for (let i = 0; i < n; i++) {
      const f = (i + 1) / n;
      const wave = (.05 + .24 * wind) * f * (Math.sin(time - f * 5.5) + .35 * Math.sin(time * 1.9 - f * 10));
      const drift = (.05 + .1 * wind) * (.3 + .7 * f) * Math.sin(time * .55 - f * 3);
      const target = (.1 + .85 * wind + lift + .35 * pull) * (.6 + .45 * f) + wave;
      const side = -this.slide * .017 * (.35 + .65 * f) + drift;
      const k = 190 - 110 * f, damp = .9 * Math.sqrt(k); // ressort : le bas suit en retard et depasse un peu
      this.bandSpeed[i] += ((target - this.bands[i]) * k - this.bandSpeed[i] * damp) * dt;
      this.sideSpeed[i] += ((side - this.sides[i]) * k - this.sideSpeed[i] * damp * .7) * dt;
      this.bands[i] += this.bandSpeed[i] * dt;
      this.sides[i] += this.sideSpeed[i] * dt;
    }
  }
  blend(target, dt, rate, add = {}) {
    const k = 1 - Math.exp(-dt * rate);
    for (const n in REST) this.pose[n] += (target[n] + (add[n] ?? 0) - this.pose[n]) * k;
  }
  place(base, fixed, float = 0) {
    const p = this.pose, b = {}, g = this.girth, L = this.long;
    const solve = height => {
      b.root = mul(move(0, height, 0), turn(0, p.yaw, 0), turn(p.pitch, 0, p.roll));
      for (const [S, s] of [['L', -1], ['R', 1]]) {
        b['thigh' + S] = mul(b.root, move(s * .27 * g, -.12, 0), turn(0, 0, s * p.apart), turn(p['hip' + S], 0, 0));
        b['shin' + S] = mul(b['thigh' + S], move(0, -1.36 * L.thigh, 0), turn(-p['knee' + S], 0, 0));
        b['foot' + S] = mul(b['shin' + S], move(0, -1.25 * L.shin, 0), turn(p['ankle' + S], 0, -s * p.apart));
      }
    };
    let height = fixed;
    if (height == null) {
      solve(0);
      let lowest = Infinity;
      for (const S of ['L', 'R']) for (const z of [.28, -.6]) lowest = Math.min(lowest, new T.Vector3(0, -.31, z).applyMatrix4(b['foot' + S]).y);
      height = p.up - lowest;
      height += (.14 + 1.36 * L.thigh + 1.25 * L.shin - height) * float;
    }
    solve(height);
    b.spine = mul(b.root, move(0, .28, 0), turn(p.spine, p.twist, p.bend));
    b.head = mul(b.spine, move(0, 2.08, -.02), turn(p.nod, p.look, 0));
    for (const [S, s] of [['L', -1], ['R', 1]]) {
      b['arm' + S] = mul(b.spine, move(s * .66 * g, 1.27 * L.spine, .02), turn(0, 0, s * p['out' + S]), turn(p['arm' + S], 0, 0));
      b['fore' + S] = mul(b['arm' + S], move(0, -.98 * L.arm, 0), turn(p['elbow' + S], 0, 0));
      b['hand' + S] = mul(b['fore' + S], move(0, -.95 * L.fore, 0));
    }
    if (this.parts.cape.cape1) {
      // la cape pend des epaules, contre le dos au moins, et jamais sous le sol
      const long = CAPE_LENGTH / CAPE_BANDS, back = -(p.pitch + p.spine) + .04, facing = (p.yaw + p.twist) * (1 - .75 * Math.min(1, this.wind));
      const at = new T.Vector3(0, 1.42 * L.spine, .7).applyMatrix4(b.spine);
      this.bands.forEach((angle, i) => {
        const f = (i + 1) / CAPE_BANDS, room = (at.y - .1) / long;
        angle = Math.max(angle, back * (1 - .4 * f));
        if (room < 1) angle = Math.max(angle, Math.acos(Math.max(-.5, room)));
        const m = b['cape' + (i + 1)] = mul(move(at.x, at.y, at.z), turn(0, facing + this.sides[i] * .8, 0), turn(0, 0, this.sides[i] * .6), turn(-angle, 0, 0));
        at.set(0, -long, 0).applyMatrix4(m);
      });
    }
    for (const n in b) {
      const e = b[n].elements;
      e[12] *= this.scale; e[13] *= this.scale; e[14] *= this.scale;
      b[n].premultiply(base);
      for (const slot of ['body', 'cape']) this.parts[slot][n]?.matrix.copy(b[n]);
    }
    this.bones = b;
  }
}

// Style des mouvements : copie de src/client/Moves.luau
const TAU = Math.PI * 2;
const TRICKS = ['grab', 'spin', 'flip'], BOARD_TRICKS = ['kickflip', 'spin'];

export class Moves {
  constructor() {
    Object.assign(this, { time: 0, phase: 0, lean: 0, leanSpeed: 0, dash: 0, land: 0, float: 0, slope: 0, lastY: 0, lastZ: 0, turn: 0, air: 0, airTime: 1, jumps: 0, airborne: false, state: '', since: 0, trick: null });
  }
  update(human, dt, sim, menu, gravity) {
    this.time += dt;
    const flying = sim.powers.jet > 0, boarding = sim.board > 0 && !flying;
    const gap = menu || sim.dead ? 0 : sim.lane * 9 - sim.viewX;
    // inclinaison : douce, sans rebond
    const steps = Math.max(1, Math.ceil(dt * 120));
    for (let i = 0; i < steps; i++) {
      this.leanSpeed += ((gap * .035 - this.lean) * 200 - this.leanSpeed * 29) * dt / steps;
      this.lean += this.leanSpeed * dt / steps;
    }
    this.dash += (Math.max(-1, Math.min(1, gap / 9)) - this.dash) * (1 - Math.exp(-dt * 12));

    // figures
    const airborne = !(menu || sim.dead || flying || sim.grounded);
    if (airborne && !this.airborne) {
      this.air = this.turn = 0;
      this.trick = null;
      if (sim.vy > 20) {
        const list = boarding ? BOARD_TRICKS : TRICKS;
        this.trick = list[this.jumps++ % list.length];
        this.airTime = 2 * sim.vy / gravity;
      }
    } else if (this.airborne && sim.grounded && !sim.dead) this.land = 1;
    this.airborne = airborne;
    this.land = Math.max(0, this.land - dt * 5);
    let p = 1;
    if (airborne && sim.roll <= 0 && this.trick) {
      this.air += dt;
      p = Math.min(1, this.air / (this.airTime * .72));
      this.turn = this.trick === 'grab' ? 0 : TAU * p * p * (3 - 2 * p);
    } else if (this.turn > 0) { // figure interrompue : on finit le tour tres vite
      this.turn += (TAU - this.turn) * (1 - Math.exp(-dt * 20));
      if (TAU - this.turn < .06) this.turn = 0;
    }
    this.float += ((airborne && sim.roll <= 0 ? .8 : 0) - this.float) * (1 - Math.exp(-dt * 12));
    // pente du sol (rampes), pour poser les quatre roues du skate
    const ahead = sim.viewZ - this.lastZ;
    if (ahead > .01 || ahead < 0) {
      const rise = airborne || ahead < 0 ? 0 : Math.atan2(sim.viewY - this.lastY, ahead);
      this.slope += (Math.max(0, Math.min(.7, rise)) - this.slope) * (1 - Math.exp(-dt * 25));
      this.lastY = sim.viewY; this.lastZ = sim.viewZ;
    }

    // pose
    let state = 'run', target, rate = 16;
    if (menu) { state = 'menu'; target = POSES.idle(this.time); }
    else if (sim.dead) { state = 'dead'; target = POSES.down; rate = 9; }
    else if (flying) { state = 'fly'; target = POSES.fly(this.time); rate = 9; }
    else if (sim.roll > 0) { state = 'roll'; target = boarding ? POSES.crouch : POSES.slide; rate = 24; }
    else if (airborne) {
      if (p < .8 && this.trick) { state = this.trick; target = boarding ? POSES.ollie : POSES[this.trick]; }
      else { state = 'fall'; target = boarding ? POSES.skate(this.time) : POSES.fall; rate = 12; }
    } else if (boarding) { state = 'skate'; target = POSES.skate(this.time); rate = 12; }
    else { this.phase += dt * (10 + sim.speed * .06); target = POSES.run(this.phase, (sim.speed - 45) / 65); rate = 40; }
    if (state !== this.state) { this.state = state; this.since = 0; }
    this.since += dt;
    rate = Math.min(rate, 13 + this.since * 130); // passage en douceur d'un mouvement a l'autre

    const add = {};
    if (state === 'run' || state === 'skate') {
      const d = this.dash, a = Math.abs(d), soft = this.land ** 2;
      add.up = (state === 'run' ? .6 : .15) * a; // bond de cote
      add.outL = add.outR = .5 * a;
      add.bend = -.14 * d;
      add.look = -.25 * d;
      add.kneeL = add.kneeR = .7 * soft; // amorti
      add.hipL = add.hipR = .4 * soft;
      add.spine = -.16 * soft;
    }
    human.blend(target, dt, rate, add);
  }
  spinBody(scale) {
    if (this.turn > 0 && this.trick === 'flip') return mul(move(0, 2.7 * scale, 0), turn(-this.turn, 0, 0), move(0, -2.7 * scale, 0));
    return turn(0, this.turn > 0 && this.trick === 'spin' ? this.turn : 0, 0);
  }
  spinBoard() {
    if (this.turn <= 0) return new T.Matrix4();
    return this.trick === 'kickflip' ? turn(0, 0, this.turn) : turn(0, this.turn, 0);
  }
}
