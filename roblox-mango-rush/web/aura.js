// Effets du skin Lumineux : halo, flocons blancs et turquoise, ruban de lumiere. Meme idee que src/client/Aura.luau.
import * as T from 'three';

const COUNT = 30, LIFE = 1.3, LINKS = 26;
// halo : une tache de lumiere par morceau du corps (os, taille, decalage en hauteur)
const SPOTS = [['head', 5.4, .2], ['spine', 4.5, .7], ['root', 3, 0], ['foreL', 2.1, -.4], ['foreR', 2.1, -.4], ['handL', 1.7, 0], ['handR', 1.7, 0], ['shinL', 2.5, -.3], ['shinR', 2.5, -.3], ['footL', 2, 0], ['footR', 2, 0]];

function picture(size, draw) {
  const c = document.createElement('canvas');
  c.width = c.height = size;
  draw(c.getContext('2d'), size);
  const map = new T.CanvasTexture(c);
  map.colorSpace = T.SRGBColorSpace;
  return map;
}
const between = (a, b) => a + Math.random() * (b - a);

export class Aura {
  constructor() {
    this.group = new T.Group();
    const soft = picture(128, (g, s) => {
      const k = g.createRadialGradient(s / 2, s / 2, 0, s / 2, s / 2, s / 2);
      for (const [at, a] of [[0, .5], [.35, .34], [.62, .12], [1, 0]]) k.addColorStop(at, `rgba(236,248,255,${a})`);
      g.fillStyle = k;
      g.fillRect(0, 0, s, s);
    });
    const halo = new T.SpriteMaterial({ map: soft, blending: T.AdditiveBlending, depthWrite: false, toneMapped: false, fog: false });
    this.spots = SPOTS.map(([bone, size, up]) => {
      const s = new T.Sprite(halo);
      s.scale.setScalar(size);
      this.group.add(s);
      return { s, bone, up };
    });
    const star = picture(128, (g, s) => {
      g.translate(s / 2, s / 2);
      g.strokeStyle = '#fff';
      g.lineWidth = 9;
      g.lineCap = 'round';
      for (let i = 0; i < 6; i++) { g.rotate(Math.PI / 3); g.beginPath(); g.moveTo(0, 0); g.lineTo(0, 56); g.moveTo(-17, 50); g.lineTo(0, 33); g.lineTo(17, 50); g.stroke(); }
    });
    const plane = new T.BufferGeometry();
    plane.setAttribute('position', new T.Float32BufferAttribute([-.5, -.5, 0, .5, -.5, 0, .5, .5, 0, -.5, .5, 0], 3));
    plane.setAttribute('uv', new T.Float32BufferAttribute([0, 0, 1, 0, 1, 1, 0, 1], 2));
    plane.setIndex([0, 1, 2, 0, 2, 3]);
    this.flakes = Array.from({ length: COUNT }, (_, i) => {
      const m = new T.Mesh(plane, new T.MeshBasicMaterial({ map: star, color: i % 2 ? '#5af0ff' : '#ffffff', transparent: true, side: T.DoubleSide, depthWrite: false, toneMapped: false, fog: false }));
      m.visible = false;
      this.group.add(m);
      return { m, life: 0 };
    });
    // ruban : les derniers endroits ou il est passe
    this.path = [];
    const g = this.ribbon = new T.BufferGeometry(), index = [], color = [];
    g.setAttribute('position', new T.BufferAttribute(new Float32Array(LINKS * 6), 3));
    for (let i = 0; i < LINKS; i++) {
      const a = .62 * (1 - i / (LINKS - 1)) ** .7;
      color.push(.75, .93, 1, a, .75, .93, 1, a);
      if (i) index.push(i * 2 - 2, i * 2 - 1, i * 2, i * 2, i * 2 - 1, i * 2 + 1);
    }
    g.setAttribute('color', new T.Float32BufferAttribute(color, 4));
    g.setIndex(index);
    this.band = new T.Mesh(g, new T.MeshBasicMaterial({ vertexColors: true, transparent: true, side: T.DoubleSide, depthWrite: false, toneMapped: false, fog: false }));
    this.band.frustumCulled = false;
    this.group.add(this.band);
    this.wait = 0;
  }
  // bones : squelette ; x, y, z : place du coureur (z = distance parcourue) ; worldZ : distance -> place dans la scene
  update(dt, bones, x, y, z, speed, running, worldZ) {
    for (const { s, bone, up } of this.spots) s.position.set(0, up, 0).applyMatrix4(bones[bone]);
    this.wait -= dt;
    for (const f of this.flakes) {
      if (f.life <= 0 && this.wait <= 0 && dt) {
        this.wait = running ? .045 : .16;
        Object.assign(f, {
          life: LIFE, x: x + between(-2.2, 2.2), y: y + between(.4, 4.2), z: z + (running ? between(0, 4) : between(-2, 2)),
          vx: between(-3, 3), vy: between(-1, 3), vz: speed * between(.55, .9), size: between(.5, 1.05),
          spin: [between(-4, 4), between(-5, 5), between(-4, 4)],
        });
      }
      f.m.visible = f.life > 0;
      if (f.life <= 0) continue;
      f.life -= dt;
      f.x += f.vx * dt; f.y += f.vy * dt; f.z += f.vz * dt;
      f.m.position.set(f.x, f.y, worldZ(f.z));
      f.m.rotation.x += f.spin[0] * dt; f.m.rotation.y += f.spin[1] * dt; f.m.rotation.z += f.spin[2] * dt;
      f.m.scale.setScalar(f.size);
      f.m.material.opacity = Math.max(0, Math.min(1, f.life / LIFE * 1.6));
    }
    this.band.visible = running;
    if (!running) { this.path.length = 0; return; }
    const path = this.path, last = path[0];
    if (!last || z - last.z > 1 || z < last.z) path.unshift({ x, y: y + 1.5, z });
    if (path.length > LINKS) path.length = LINKS;
    const p = this.ribbon.attributes.position;
    for (let i = 0; i < LINKS; i++) {
      const at = i ? path[Math.min(i, path.length) - 1] : { x, y: y + 1.5, z };
      p.setXYZ(i * 2, at.x - .38, at.y, worldZ(at.z) + .5);
      p.setXYZ(i * 2 + 1, at.x + .38, at.y, worldZ(at.z) + .5);
    }
    p.needsUpdate = true;
  }
}
