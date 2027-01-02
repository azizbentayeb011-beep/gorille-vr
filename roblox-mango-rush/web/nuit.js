// Accueil : la ville la nuit (construite dans src/client/Lobby.luau), ses lueurs, ses feux d'artifice et ses confettis.
import * as T from 'three';

const ROCKETS = 6, SPARKS = 80, CONFETTI = 40;
const COLORS = ['#ffc446', '#46c8ff', '#ff5ab4', '#aa6eff', '#78ffaa'].map(c => new T.Color(c));

export class Night {
  constructor(kit, data) {
    this.group = new T.Group();
    this.group.add(kit.build(kit.bake(data.lobby)));

    // ciel : du bleu nuit au rose, avec des etoiles
    const c = document.createElement('canvas'), g = c.getContext('2d');
    c.width = 1024; c.height = 512;
    const fill = g.createLinearGradient(0, 0, 0, 512);
    for (const [k, color] of [[0, '#0a082a'], [.6, '#1c105c'], [.78, '#561c84'], [.9, '#ce3892'], [1, '#ff7882']]) fill.addColorStop(k, color);
    g.fillStyle = fill;
    g.fillRect(0, 0, 1024, 512);
    for (let i = 0; i < 260; i++) { g.fillStyle = `rgba(255,255,255,${.2 + Math.random() * .6})`; g.fillRect(Math.random() * 1024, 190 + Math.random() * 190, 1, 1); }
    const map = new T.CanvasTexture(c);
    map.colorSpace = T.SRGBColorSpace;
    const sky = new T.Mesh(new T.BoxGeometry(1900, 620, 1), new T.MeshBasicMaterial({ map, fog: false, toneMapped: false }));
    sky.position.set(0, 260, -330);
    this.group.add(sky);

    // halo autour de chaque ampoule
    const h = document.createElement('canvas'), k = h.getContext('2d');
    h.width = h.height = 64;
    const halo = k.createRadialGradient(32, 32, 0, 32, 32, 32);
    for (const [at, a] of [[0, 1], [.12, .75], [.3, .22], [.6, .05], [1, 0]]) halo.addColorStop(at, `rgba(255,255,255,${a})`);
    k.fillStyle = halo;
    k.fillRect(0, 0, 64, 64);
    const dot = new T.CanvasTexture(h);
    const points = (size, pos, col) => {
      const geo = new T.BufferGeometry();
      geo.setAttribute('position', new T.Float32BufferAttribute(pos, 3));
      geo.setAttribute('color', new T.Float32BufferAttribute(col, 3));
      const p = new T.Points(geo, new T.PointsMaterial({ map: dot, size, vertexColors: true, transparent: true, blending: T.AdditiveBlending, depthWrite: false, fog: false, toneMapped: false }));
      p.frustumCulled = false;
      this.group.add(p);
      return p;
    };
    const bulbs = {};
    for (const p of data.lobby) {
      if (p[0] !== 1 || data.mats[p[1]][0] !== 20) continue;
      const b = bulbs[p[3]] ??= { pos: [], col: [] };
      b.pos.push(p[9], p[10], p[11]);
      b.col.push(...new T.Color(`rgb(${p[6]},${p[7]},${p[8]})`).toArray());
    }
    for (const [size, b] of Object.entries(bulbs)) points(size * 5.5, b.pos, b.col);

    const n = ROCKETS * SPARKS * 3;
    this.fire = points(5, new Array(n).fill(0), new Array(n).fill(0));
    this.dirs = Array.from({ length: SPARKS }, (_, i) => { // directions regulieres sur une sphere
      const y = 1 - 2 * (i + .5) / SPARKS, a = i * 2.4, r = Math.sqrt(1 - y * y);
      return [Math.cos(a) * r, y, Math.sin(a) * r];
    });

    this.paper = new T.InstancedMesh(new T.BoxGeometry(.2, .02, .13), new T.MeshBasicMaterial(), CONFETTI);
    this.paper.frustumCulled = false;
    for (let i = 0; i < CONFETTI; i++) this.paper.setColorAt(i, COLORS[i % COLORS.length]);
    this.group.add(this.paper);
    this.m = new T.Matrix4(); this.p = new T.Vector3(); this.q = new T.Quaternion(); this.e = new T.Euler(); this.one = new T.Vector3(1, 1, 1);
  }
  update(now) {
    const { position, color } = this.fire.geometry.attributes;
    for (let r = 0; r < ROCKETS; r++) {
      const beat = now / 4.2 + r / ROCKETS, turn = Math.floor(beat), t = beat - turn, s = turn * ROCKETS + r;
      const x = (r % 2 ? 1 : -1) * (62 + s * 37 % 74), y = 52 + s * 23 % 44, c = COLORS[s % COLORS.length];
      const age = (t - .2) / .5, grow = 27 * (1 - Math.exp(-3.2 * age));
      for (let i = 0; i < SPARKS; i++) {
        const j = r * SPARKS + i, d = this.dirs[i];
        if (age < 0) { // la fusee monte, avec une petite trainee
          const up = Math.max(0, t / .2 - i * .004), glow = i < 14 ? .9 - i * .06 : 0;
          position.setXYZ(j, x, -10 + (y + 10) * (1 - (1 - up) ** 2), -240);
          color.setXYZ(j, glow, glow * .8, glow * .6);
        } else {
          const k = grow * (i % 3 ? 1 : .62), glow = age > 1 ? 0 : (1 - age) ** 1.3 * (age > .5 && (i + Math.floor(now * 14)) % 3 === 0 ? .35 : 1), white = Math.max(0, 1 - age * 4);
          position.setXYZ(j, x + d[0] * k, y + d[1] * k - 9 * age * age, -240 + d[2] * k);
          color.setXYZ(j, (c.r + white) * glow, (c.g + white) * glow, (c.b + white) * glow);
        }
      }
    }
    position.needsUpdate = color.needsUpdate = true;
    for (let i = 0; i < CONFETTI; i++) {
      const a = i * 2.4, t = (now * (.05 + i % 5 * .012) + i * .137) % 1;
      this.p.set(Math.sin(a * 1.7) * 11 + Math.sin(now + a), 10 - 13 * t, Math.cos(a) * 9 - 3);
      this.paper.setMatrixAt(i, this.m.compose(this.p, this.q.setFromEuler(this.e.set(now * 2 + a, now * 1.3 + a, 0)), this.one));
    }
    this.paper.instanceMatrix.needsUpdate = true;
  }
}
