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
    const b = Math.sin(t * 1.8);
    return pose({ spine: .02 * b, hipR: .06, kneeR: .14, ankleR: .06, apart: .11, twist: .05, look: .25 * Math.sin(t * .5), outL: .16 + .02 * b, outR: .16 + .02 * b, armL: .02, armR: .08 });
  },
  run(phase, power) {
    const leg = p => [.28 + (.72 + .2 * power) * Math.sin(p), .28 + (1.45 + .3 * power) * Math.max(0, Math.cos(p)) ** 1.3, -.15 + .45 * Math.max(0, -Math.sin(p))];
    const [hipL, kneeL, ankleL] = leg(phase), [hipR, kneeR, ankleR] = leg(phase + Math.PI), s = Math.sin(phase);
    return pose({
      pitch: -.1 - .06 * power, spine: -.14, twist: -.2 * s, yaw: .1 * s, nod: .2, look: .1 * s, up: .16 * Math.cos(phase) ** 2,
      hipL, kneeL, ankleL, hipR, kneeR, ankleR, armL: -.1 - .85 * s, armR: -.1 + .85 * s, outL: .16, outR: .16, elbowL: 1.5 - .3 * s, elbowR: 1.5 + .3 * s,
    });
  },
  jump: pose({ pitch: -.12, spine: -.1, hipL: 1.25, kneeL: 1.5, ankleL: -.3, hipR: -.25, kneeR: .75, ankleR: -.5, armL: -.7, elbowL: 1, outL: .5, armR: 1.5, elbowR: 1.1, outR: .35 }),
  fall: pose({ pitch: -.08, hipL: .7, kneeL: .95, hipR: .15, kneeR: .6, ankleR: -.3, armL: .4, outL: 1.1, elbowL: .6, armR: .4, outR: 1.1, elbowR: .6 }),
  slide: pose({ pitch: 1.12, spine: -.3, nod: -.45, hipL: .12, kneeL: .1, ankleL: .1, hipR: .75, kneeR: 1.35, armL: -.75, outL: .5, elbowL: .3, armR: .7, outR: .3, elbowR: .7 }),
  skate: pose({ yaw: -1.15, pitch: -.12, spine: -.22, hipL: .75, kneeL: 1.05, ankleL: .3, hipR: .75, kneeR: 1.05, ankleR: .3, apart: .42, look: .9, armL: .3, outL: .95, elbowL: .45, armR: .25, outR: .85, elbowR: .6 }),
  crouch: pose({ yaw: -1.15, pitch: -.35, spine: -.75, nod: .5, hipL: 1.75, kneeL: 2.25, ankleL: .45, hipR: 1.75, kneeR: 2.25, ankleR: .45, apart: .4, look: .9, armL: .9, outL: .8, elbowL: .5, armR: .1, outR: .9, elbowR: .5 }),
  fly: pose({ pitch: -.85, spine: .18, nod: .55, hipL: -.1, kneeL: .35, ankleL: -.6, hipR: .15, kneeR: .6, ankleR: -.6, armL: -.35, outL: .5, elbowL: .3, armR: -.35, outR: .5, elbowR: .3 }),
  down: pose({ pitch: 1.5, spine: .05, hipL: .35, kneeL: .7, hipR: .02, kneeR: .15, apart: .2, armL: .3, outL: 1.15, elbowL: .5, armR: .2, outR: 1.3, elbowR: .4, look: .4 }),
};

const move = (x, y, z) => new T.Matrix4().makeTranslation(x, y, z);
const turn = (x, y, z) => new T.Matrix4().makeRotationFromEuler(new T.Euler(x, y, z)); // ordre X, Y, Z comme CFrame.Angles
const mul = (...m) => m.reduce((a, b) => a.multiply(b), new T.Matrix4());

export class Human {
  constructor(kit, data, material) {
    this.group = new T.Group();
    this.girth = data.girth;
    this.scale = data.scale;
    this.pose = { ...REST };
    this.parts = {};
    const byBone = {};
    for (const p of data.items) (byBone[p[13].bone] ??= []).push(p);
    for (const [bone, parts] of Object.entries(byBone)) {
      const o = kit.build(kit.bake(parts), material);
      o.matrixAutoUpdate = false;
      this.parts[bone] = o;
      this.group.add(o);
    }
  }
  blend(target, dt, rate) {
    const k = 1 - Math.exp(-dt * rate);
    for (const n in REST) this.pose[n] += (target[n] - this.pose[n]) * k;
  }
  place(base, fixed) {
    const p = this.pose, b = {}, g = this.girth;
    const solve = height => {
      b.root = mul(move(0, height, 0), turn(0, p.yaw, 0), turn(p.pitch, 0, p.roll));
      for (const [S, s] of [['L', -1], ['R', 1]]) {
        b['thigh' + S] = mul(b.root, move(s * .27 * g, -.12, 0), turn(0, 0, s * p.apart), turn(p['hip' + S], 0, 0));
        b['shin' + S] = mul(b['thigh' + S], move(0, -1.36, 0), turn(-p['knee' + S], 0, 0));
        b['foot' + S] = mul(b['shin' + S], move(0, -1.25, 0), turn(p['ankle' + S], 0, -s * p.apart));
      }
    };
    let height = fixed;
    if (height == null) {
      solve(0);
      let lowest = Infinity;
      for (const S of ['L', 'R']) for (const z of [.28, -.6]) lowest = Math.min(lowest, new T.Vector3(0, -.31, z).applyMatrix4(b['foot' + S]).y);
      height = p.up - lowest;
    }
    solve(height);
    b.spine = mul(b.root, move(0, .28, 0), turn(p.spine, p.twist, p.bend));
    b.head = mul(b.spine, move(0, 2.08, -.02), turn(p.nod, p.look, 0));
    for (const [S, s] of [['L', -1], ['R', 1]]) {
      b['arm' + S] = mul(b.spine, move(s * .66 * g, 1.27, .02), turn(0, 0, s * p['out' + S]), turn(p['arm' + S], 0, 0));
      b['fore' + S] = mul(b['arm' + S], move(0, -.98, 0), turn(p['elbow' + S], 0, 0));
      b['hand' + S] = mul(b['fore' + S], move(0, -.95, 0));
    }
    for (const n in b) {
      const e = b[n].elements;
      e[12] *= this.scale; e[13] *= this.scale; e[14] *= this.scale;
      b[n].premultiply(base);
      if (this.parts[n]) this.parts[n].matrix.copy(b[n]);
    }
    this.bones = b;
  }
}
