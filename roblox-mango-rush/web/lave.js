// Mode Sol en lave : la rue inondee de lave et les braises qui montent.
import * as T from 'three';

const TILE = 30, LONG = 900, EMBERS = 110;

// Croute sombre et fissures brulantes, qui se repetent sans raccord
function crust() {
  const n = 256, cells = 6, c = document.createElement('canvas'), g = c.getContext('2d'), img = g.createImageData(n, n);
  c.width = c.height = n;
  const spots = Array.from({ length: cells * cells }, () => [Math.random(), Math.random(), Math.random()]);
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const wave = k => Math.sin((x * 2 + y * k) / n * 6.2832) * .13 + Math.sin((y * 5 - x * k) / n * 6.2832) * .07;
    const u = x / n * cells + wave(3), v = y / n * cells + wave(1);
    let a = 9, b = 9, shade = 0;
    for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
      const cx = Math.floor(u) + i, cy = Math.floor(v) + j, s = spots[(cx + cells * 2) % cells + (cy + cells * 2) % cells * cells];
      const d = Math.hypot(cx + s[0] - u, cy + s[1] - v);
      if (d < a) { b = a; a = d; shade = s[2]; } else if (d < b) b = d;
    }
    const heat = Math.max(0, 1 - (b - a) * (1.5 + shade * 1.6)), core = heat ** 3, k = (y * n + x) * 4;
    img.data[k] = 70 + shade * 40 + 185 * heat ** .8;
    img.data[k + 1] = 10 + 90 * heat ** 1.5 + 130 * core;
    img.data[k + 2] = 6 + 70 * core * heat;
    img.data[k + 3] = 255;
  }
  g.putImageData(img, 0, 0);
  const map = new T.CanvasTexture(c);
  map.colorSpace = T.SRGBColorSpace;
  map.wrapS = map.wrapT = T.RepeatWrapping;
  map.anisotropy = 4;
  return map;
}

export class Lava {
  constructor(level) {
    this.group = new T.Group();
    this.map = crust();
    this.map.repeat.set(62 / TILE, LONG / TILE);
    this.sea = new T.Mesh(new T.BoxGeometry(62, 1, LONG), new T.MeshBasicMaterial({ map: this.map, toneMapped: false }));
    this.sea.position.y = level - .5;
    const geo = new T.BufferGeometry();
    geo.setAttribute('position', new T.Float32BufferAttribute(new Array(EMBERS * 3).fill(0), 3));
    this.embers = new T.Points(geo, new T.PointsMaterial({ color: '#ffb040', size: .42, transparent: true, opacity: .9, blending: T.AdditiveBlending, depthWrite: false, toneMapped: false }));
    this.sea.frustumCulled = this.embers.frustumCulled = false;
    this.group.add(this.sea, this.embers);
  }
  // z : position du coureur a l'ecran ; run : distance courue, pour que la lave reste en place sous les trains
  update(now, z, run) {
    this.sea.position.z = z - LONG / 2 + 60;
    this.map.offset.set(Math.sin(now * .13) * .05, (run / TILE + now * .05) % 1);
    this.sea.material.color.setScalar(1 + Math.sin(now * 1.7) * .1);
    const p = this.embers.geometry.attributes.position;
    for (let i = 0; i < EMBERS; i++) {
      const t = (now * (.16 + i % 7 * .03) + i * .618) % 1, far = (i * 37.7 - run % 200 + 200) % 200;
      p.setXYZ(i, Math.sin(i * 2.4) * 29 + Math.sin(now * 2 + i) * .8, .6 + t * 22, z + 12 - far);
    }
    p.needsUpdate = true;
  }
}
