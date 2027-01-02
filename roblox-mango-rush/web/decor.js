// Transforme les pieces exportees du jeu Roblox (world.json) en maillages three.js.
// Tout un troncon de ville tient dans un seul maillage : c'est ce qui garde le jeu fluide.
import * as T from 'three';

const SHAPES = (() => {
  const wedge = new T.BufferGeometry();
  const v = [[-.5, -.5, -.5], [.5, -.5, -.5], [-.5, -.5, .5], [.5, -.5, .5], [-.5, .5, .5], [.5, .5, .5]];
  const t = [0, 4, 5, 0, 5, 1, 2, 3, 5, 2, 5, 4, 0, 2, 4, 1, 5, 3, 0, 1, 3, 0, 3, 2];
  wedge.setAttribute('position', new T.Float32BufferAttribute(t.flatMap(i => v[i]), 3));
  wedge.computeVertexNormals();
  wedge.setIndex(t.map((_, i) => i));
  return [new T.BoxGeometry(), new T.SphereGeometry(.5, 12, 8), new T.CylinderGeometry(.5, .5, 1, 14).rotateZ(Math.PI / 2), wedge]
    .map(g => ({ p: g.attributes.position.array, n: g.attributes.normal.array, f: g.index.array }));
})();

// Nombres du fichier : ecart avec le point d'avant (0, -1, 1, -2, 2...). Ca se compresse
// bien mieux pendant le telechargement. Sur deux octets : tous les faibles, puis tous les forts.
function numbers(text, Type) {
  const raw = atob(text), wide = Type.BYTES_PER_ELEMENT === 2, n = wide ? raw.length / 2 : raw.length, out = new Type(n), last = [0, 0, 0];
  for (let i = 0; i < n; i++) {
    const z = wide ? raw.charCodeAt(i) | raw.charCodeAt(n + i) << 8 : raw.charCodeAt(i);
    out[i] = last[i % 3] += z & 1 ? -(z + 1) / 2 : z / 2;
  }
  return out;
}

// ===== Matiere unique : la couleur, le motif et la brillance sont dans les sommets =====
const NOISE = `varying vec3 wp;varying vec3 wn;varying vec3 vTint;varying vec3 vMat;
float H(vec2 p){return fract(sin(dot(mod(p,997.),vec2(127.1,311.7)))*43758.5);}
float N(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(H(i),H(i+vec2(1,0)),f.x),mix(H(i+vec2(0,1)),H(i+1.),f.x),f.y);}
float F(vec2 p){return N(p)*.5+N(p*2.1)*.27+N(p*4.3)*.15+N(p*9.)*.08;}
`;
// Tissus : relief de la matiere. 10 maille du sweat, 11 cuir, 12 toile du pantalon
const CLOTH = `float L1(vec2 u,int K){
if(K==10){vec2 c=u*vec2(62.,50.);float x=fract(c.x),m=abs(x-.5)*2.;return .55*sin(3.1416*x)+.45*(.5+.5*cos(6.2832*(c.y-m*.55)));}
if(K==12)return (.5+.5*sin(6.2832*(u.x+u.y*.8)*40.))*(.75+.5*H(floor(u*vec2(80.,20.))));
return N(u*26.);}
float L3(vec3 p,vec3 w,int K){return w.x*L1(p.zy,K)+w.y*L1(p.xz,K)+w.z*L1(p.xy,K);}
`;
const WEAVE = `#include <normal_fragment_maps>
if(vMat.x>9.5&&vMat.x<12.5){int C=int(vMat.x+.5);vec3 w=pow(abs(normalize(wn)),vec3(6.));w/=w.x+w.y+w.z;
vec3 px=dFdx(wp),py=dFdy(wp);float near=1.-smoothstep(.004,.012,max(length(px),length(py)));
if(near>0.){float h0=L3(wp,w,C);vec3 sx=dFdx(-vViewPosition),sy=dFdy(-vViewPosition),r1=cross(sy,normal),r2=cross(normal,sx);float det=dot(sx,r1);
vec2 dh=(vec2(L3(wp+px,w,C),L3(wp+py,w,C))-h0)*near*(C==11?.002:.0028);
normal=normalize(abs(det)*normal-sign(det)*(dh.x*r1+dh.y*r2));diffuseColor.rgb*=mix(1.,(C==11?.9:.74)+(C==11?.2:.46)*h0,near);}}`;
const PATTERN = `#include <color_fragment>
diffuseColor.rgb*=pow(vTint,vec3(2.2));
int K=int(vMat.x+.5);
if(K>0&&K<20){vec3 an=abs(wn);vec2 u=an.y>.6?wp.xz:(an.x>an.z?wp.zy:wp.xy);float d=exp(-length(vViewPosition)*.012);float q=1.;
if(K==1){vec2 b=u*vec2(.6,1.6);b.x+=.5*mod(floor(b.y),2.);vec2 g=fract(b);float mo=step(.06,g.x)*step(.12,g.y);q=mix(1.25,.75+.5*H(floor(b)),mo);q=mix(1.,q,d)*(.8+.4*F(u*.15));}
else if(K==2){q=.72+.5*F(u*.35)+.12*(F(u*3.)-.5)*d;}
else if(K==3){vec2 g=fract(u*.25);q=(.75+.4*F(u*.6))*mix(1.,.72,d*(1.-step(.04,g.x)*step(.04,g.y)));}
else if(K==4){q=.75+.35*F(u*.2)+.35*(H(floor(u*9.))-.5)*d;}
else if(K==5){q=mix(1.,.45+1.1*N(u*2.6)*(.6+.8*H(floor(u*2.))),d);}
else if(K==6){float f=F(u*.8);diffuseColor.rgb=mix(diffuseColor.rgb,vec3(.16,.06,.025),smoothstep(.45,.65,f)*.7);q=.7+.5*f;}
else if(K==7){q=.65+.6*F(u*vec2(4.,.5));}
else if(K==8){q=mix(1.,.35+1.3*N(u*2.2)*(.5+N(u*5.)),.35+.65*d);}
else if(K==9){vec2 g=fract(u*1.2+.5*floor(u.yx*1.2));q=1.-.3*d*step(abs(g.x-g.y),.15);}
else if(K==11){q=.85+.3*F(u*5.);}
else if(K==10||K==12){q=.66+.44*F(u*2.3)+.3*N(u*vec2(14.,42.));}
else{q=.9+.2*N(u*12.);}
diffuseColor.rgb*=q;}`;

export function surface(options) {
  const m = new T.MeshStandardMaterial({ roughness: 1, metalness: 1, ...options });
  m.onBeforeCompile = h => {
    h.vertexShader = 'attribute vec3 tint;attribute vec3 mat;varying vec3 wp;varying vec3 wn;varying vec3 vTint;varying vec3 vMat;\n'
      + h.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nwp=position;wn=normal;vTint=tint;vMat=mat;');
    h.fragmentShader = NOISE + CLOTH + h.fragmentShader
      .replace('#include <color_fragment>', PATTERN)
      .replace('#include <roughnessmap_fragment>', 'float roughnessFactor=vMat.y*.01;')
      .replace('#include <metalnessmap_fragment>', 'float metalnessFactor=vMat.z*.01;')
      .replace('#include <normal_fragment_maps>', WEAVE)
      // duvet du tissu : les bords accrochent la lumiere
      .replace('#include <opaque_fragment>', 'if(vMat.x>9.5&&vMat.x<12.5)outgoingLight*=1.+1.3*pow(1.-abs(dot(normal,normalize(vViewPosition))),3.);\nif(vMat.x>19.5)outgoingLight=diffuseColor.rgb*(vMat.x>20.5?4.:1.5);\n#include <opaque_fragment>');
  };
  return m;
}

// ===== Inscriptions : toutes dans une seule grande image =====
const HIGH = 2560;
class Atlas {
  constructor() {
    this.c = document.createElement('canvas');
    this.c.width = 2048;
    this.c.height = HIGH;
    this.g = this.c.getContext('2d');
    this.x = this.y = this.row = 0;
    this.known = new Map();
    this.map = new T.CanvasTexture(this.c);
    this.map.colorSpace = T.SRGBColorSpace;
    this.map.anisotropy = 4;
  }
  add(t, ratio) {
    const key = [t.text, t.font, t.c, ratio.toFixed(1)].join();
    if (this.known.has(key)) return this.known.get(key);
    const g = this.g, h = 88, w = Math.min(1000, Math.ceil(h * ratio));
    if (this.x + w > 2048) { this.x = 0; this.y += h + 4; }
    const font = { PermanentMarker: 'Tag', RobotoMono: 'monospace' }[t.font] ?? '"Arial Black",Montserrat,sans-serif';
    let size = h * .78;
    g.font = `${size}px ${font}`;
    size *= Math.min(1, w * .92 / g.measureText(t.text).width);
    g.font = `${size}px ${font}`;
    g.fillStyle = `rgb(${t.c.map(x => Math.round(x * 255))})`;
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText(t.text, this.x + w / 2, this.y + h / 2 + 3, w);
    if (this.y + h > HIGH) console.warn('image des inscriptions trop petite');
    const uv = [this.x / 2048, 1 - (this.y + h) / HIGH, (this.x + w) / 2048, 1 - this.y / HIGH];
    this.x += w + 4;
    this.known.set(key, uv);
    this.map.needsUpdate = true;
    return uv;
  }
}

// orientation de chaque face, puis axes largeur / hauteur / profondeur
const Q = Math.PI / 2;
const FACES = { Top: [-Q, 0, 0, 2, 1, 1], Bottom: [Q, 0, 0, 2, 1, -1], Right: [0, Q, 2, 1, 0, 1], Left: [0, -Q, 2, 1, 0, -1], Back: [0, 0, 0, 1, 2, 1], Front: [0, Math.PI, 0, 1, 2, -1] };

export async function loadKit(data, images) {
  const atlas = new Atlas();
  const solid = surface({ side: T.DoubleSide });
  const glassy = surface({ transparent: true, opacity: .35, depthWrite: false });
  const text = new T.MeshStandardMaterial({ map: atlas.map, transparent: true, roughness: .9, polygonOffset: true, polygonOffsetFactor: -2, depthWrite: false });
  const neon = new T.MeshBasicMaterial({ map: atlas.map, transparent: true, polygonOffset: true, polygonOffsetFactor: -2, depthWrite: false, toneMapped: false });
  const grime = images.map(map => new T.MeshStandardMaterial({ map, transparent: true, vertexColors: true, roughness: .95, polygonOffset: true, polygonOffsetFactor: -1, depthWrite: false }));

  const meshes = {};
  function add(list = {}) {
    for (const [id, m] of Object.entries(list)) {
      if (meshes[id]) continue;
      const shape = m.of ? meshes[m.of] : { p: Float32Array.from(numbers(m.v, Int16Array), x => x / (m.k ?? 2000)), n: Float32Array.from(numbers(m.n, Int8Array), x => x / 127), f: numbers(m.f, Uint16Array) };
      meshes[id] = { ...shape, c: numbers(m.c, Uint8Array) }; // of : autres couleurs d'une forme deja connue
    }
  }
  add(data.meshes);
  const M = new T.Matrix4(), V = new T.Vector3(), R = new T.Matrix3();
  function matrix(p) {
    const r = data.rots[p[12]];
    return M.set(r[0], r[1], r[2], p[9], r[3], r[4], r[5], p[10], r[6], r[7], r[8], p[11], 0, 0, 0, 1);
  }

  // Fond une liste de pieces en un groupe de quelques maillages
  function bake(parts) {
    const bins = {};
    const decals = {};
    for (const p of parts) {
      const extra = p[13];
      const bin = bins[p[2]] ??= { p: [], n: [], c: [], m: [], f: [] };
      const shape = p[0] === 4 ? meshes[extra.mesh] : SHAPES[p[0]];
      const size = p[0] === 4 ? [1, 1, 1] : [p[3], p[4], p[5]];
      const mat = data.mats[p[1]], first = bin.p.length / 3;
      matrix(p);
      R.setFromMatrix4(M);
      for (let i = 0; i < shape.p.length; i += 3) {
        V.set(shape.p[i] * size[0], shape.p[i + 1] * size[1], shape.p[i + 2] * size[2]).applyMatrix4(M);
        bin.p.push(V.x, V.y, V.z);
        V.set(shape.n[i] / size[0], shape.n[i + 1] / size[1], shape.n[i + 2] / size[2]).applyMatrix3(R).normalize();
        bin.n.push(V.x, V.y, V.z);
        if (shape.c) bin.c.push(shape.c[i], shape.c[i + 1], shape.c[i + 2]); else bin.c.push(p[6], p[7], p[8]);
        bin.m.push(mat[0], mat[1], mat[2]);
      }
      for (const i of shape.f) bin.f.push(first + i);

      for (const t of extra?.tex ?? []) {
        const [rx, ry, a, b, n, sign] = FACES[t.f], W = size[a], Hh = size[b];
        const key = t.img ? t.img - 1 : t.glow ? 'neon' : 'text';
        const d = decals[key] ??= { p: [], n: [], uv: [], c: [], f: [] };
        const uv = t.img ? [0, 0, W / t.s, Hh / t.s] : atlas.add(t, W / Hh);
        const turn = new T.Matrix4().makeRotationFromEuler(new T.Euler(rx, ry, 0));
        if (t.rot) turn.multiply(new T.Matrix4().makeRotationZ(-t.rot * Math.PI / 180));
        const shift = [0, 0, 0];
        shift[n] = sign * (size[n] / 2 + .03);
        const at = d.p.length / 3;
        for (const [sx, sy] of [[0, 0], [1, 0], [1, 1], [0, 1]]) {
          V.set((sx - .5) * W, (sy - .5) * Hh, 0).applyMatrix4(turn);
          V.x += shift[0]; V.y += shift[1]; V.z += shift[2];
          V.applyMatrix4(M);
          d.p.push(V.x, V.y, V.z);
          V.set(0, 0, 1).applyMatrix4(turn).applyMatrix3(R);
          d.n.push(V.x, V.y, V.z);
          d.uv.push(uv[sx * 2], uv[1 + sy * 2]);
          const k = t.img ? t.c.map(x => x ** 2.2) : [1, 1, 1];
          d.c.push(...k, t.img ? 1 - t.tr : 1);
        }
        d.f.push(at, at + 1, at + 2, at, at + 2, at + 3);
      }
    }
    const group = [];
    for (const [flag, b] of Object.entries(bins)) {
      const g = new T.BufferGeometry();
      g.setAttribute('position', new T.Float32BufferAttribute(b.p, 3));
      g.setAttribute('normal', new T.Float32BufferAttribute(b.n, 3));
      g.setAttribute('tint', new T.BufferAttribute(new Uint8Array(b.c), 3, true));
      g.setAttribute('mat', new T.BufferAttribute(new Uint8Array(b.m), 3));
      g.setIndex(b.f);
      group.push({ g, m: flag === '2' ? glassy : solid, cast: flag === '1' });
    }
    for (const [key, b] of Object.entries(decals)) {
      const g = new T.BufferGeometry();
      g.setAttribute('position', new T.Float32BufferAttribute(b.p, 3));
      g.setAttribute('normal', new T.Float32BufferAttribute(b.n, 3));
      g.setAttribute('uv', new T.Float32BufferAttribute(b.uv, 2));
      g.setAttribute('color', new T.Float32BufferAttribute(b.c, 4));
      g.setIndex(b.f);
      group.push({ g, m: key === 'neon' ? neon : key === 'text' ? text : grime[key], cast: false });
    }
    return group;
  }
  function build(baked, swap) {
    const o = new T.Group();
    for (const { g, m, cast } of baked) {
      const mesh = new T.Mesh(g, m === solid && swap ? swap : m);
      mesh.castShadow = cast;
      mesh.receiveShadow = m !== glassy;
      o.add(mesh);
    }
    return o;
  }
  return { add, bake, build, solid };
}
