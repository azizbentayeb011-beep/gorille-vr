// Petit film d'introduction, joue une seule fois. Copie de src/client/Intro.luau.
// Il pilote une vraie course (Sim) et dit ou mettre la camera.
// Positions : [x, hauteur, recul], recul = distance derriere le coureur.
const PI = Math.PI;
const smooth = (a, b, t) => { const k = Math.max(0, Math.min(1, (t - a) / (b - a))); return k * k * (3 - 2 * k); };
const mix = (a, b, k) => a + (b - a) * k;
const mix3 = (a, b, k) => a.map((v, i) => mix(v, b[i], k));
const START = 600, WAVE = 60;

export class Intro {
  constructor(sim) {
    this.sim = sim;
    this.t = this.run = this.end = 0;
    this.sounds = [];
    this.text = '';
    sim.generate = () => {};
    for (let i = sim.obstacles.length - 1; i >= 0; i--) sim.removeObstacle(i);
    for (let i = sim.pickups.length - 1; i >= 0; i--) sim.removePickup(i);
    sim.z = sim.lastZ = sim.viewZ = START;
    sim.addObstacle('low', 0, START + 58, sim.cfg.BARRIER_LENGTH, 0, sim.cfg.LOW_TOP);
    // pieces du film : affichees, mais inconnues du jeu, donc impossibles a toucher
    for (let i = 0; i <= WAVE; i++) sim.addPickup('coin', 0, START, -100);
    this.coins = sim.pickups;
    sim.pickups = [];
    this.update(0);
  }
  cue(at, name, before) { if (before < at && this.t >= at) this.sounds.push(name); }
  update(dt) {
    const sim = this.sim, before = this.t, t = this.t += dt;
    this.cue(3.3, 'ting', before);
    this.cue(3.62, 'ting', before);
    this.cue(4.3, 'vague', before);
    this.cue(6.1, 'depart', before);

    // la course : salto au ralenti par-dessus la barriere
    let step = dt;
    if (t > 6.1) {
      if (!this.jumped && this.run >= 1) { this.jumped = true; sim.jump(); }
      const flying = this.jumped && !this.landed;
      if (flying) step = dt * .42;
      this.run += step;
      sim.step(step);
      if (flying && this.run > 1.1 && sim.grounded) this.landed = true;
      if (this.landed) {
        if (this.end < .3 && this.end + dt >= .3) this.sounds.push('titre');
        this.end += dt;
      }
    }
    this.step = step;
    this.still = t < 5.8;
    this.yaw = PI * (1 - smooth(5.6, 6.05, t));
    this.title = this.end >= .3;
    this.done = this.end > 2;

    // l'agent et la vague de pieces arrivent par derriere
    const back = this.landed ? mix(9, 4, smooth(0, .8, this.end)) : t < 6.1 ? mix(70, 15, smooth(4.2, 6.1, t)) : mix(15, 9, smooth(0, 1.2, this.run));
    // apres le saut il passe du cote oppose a la camera (hors champ)
    this.guard = t >= 4.3 ? { x: this.landed ? -3.6 : 3.6, back } : null;
    this.coins.forEach((c, i) => {
      if (i === 0) { // la premiere piece tombe du ciel et rebondit
        const k = t - 2.85;
        c.lane = -.22;
        c.y = k < 0 ? -100 : k < .45 ? 1.7 + 14 * (1 - (k / .45) ** 2) : 1.7 + 2.4 * Math.max(0, Math.sin((k - .45) / .32 * PI)) * (k < .77 ? 1 : 0);
        c.z = START - 1.2;
        return;
      }
      const a = i * 2.4;
      c.lane = Math.sin(a * 1.7) * 1.25;
      c.y = t < 4.3 ? -100 : 1.6 + (i * 7 % 10) + Math.sin(t * 5 + a) * .8;
      c.z = sim.viewZ - Math.max(back + 6, 18) - (i * 13 % WAVE) * .75;
    });

    // plans de camera
    this.shift = -1;
    if (t < 2.8) { // du ciel jusqu'au perso
      const k = smooth(0, 2.7, t);
      this.eye = mix3([0, 36, 62], [-1.4, 3.6, 10], k);
      this.look = mix3([0, 14, -40], [0, 2.9, 0], k);
      this.fov = mix(60, 42, k);
    } else if (t < 4.3) { // gros plan
      const k = smooth(2.8, 4.3, t);
      this.eye = mix3([.9, 3.7, 6.6], [.6, 3.6, 5.6], k);
      this.look = [-.7, 3, 0];
      this.fov = 46;
    } else if (t < 6.1) { // ce qu'il voit
      const k = smooth(4.3, 6.1, t);
      this.eye = mix3([-2.8, 5, -8], [-2.4, 4.4, -6.5], k);
      this.look = [1.6, 3.6, 20];
      this.fov = 58;
      this.shift = -4;
    } else if (!this.jumped) { // il fonce vers nous
      this.eye = [4.6, 2.6, -11];
      this.look = [.9, 2.7, 6];
      this.fov = 56;
      this.shift = -4;
    } else if (!this.landed) { // salto vu de cote
      const k = smooth(1, 1.75, this.run);
      this.eye = mix3([10, 3, -6], [9, 5, 7], k);
      this.look = [0, 2.6 + sim.viewY * .75, 0];
      this.fov = 54;
      this.shift = -2;
    } else { // on passe derriere lui : la camera du jeu
      const k = smooth(0, 1, this.end);
      this.eye = mix3([9, 5, 7], [0, 9.2, 13.5], k);
      this.look = mix3([0, 2.6, 0], [0, 3, -22], k);
      this.fov = mix(54, 64, k);
    }
    this.text = t > .5 && t < 2.6 ? 'Une ville tranquille…'
      : t > 2.9 && t < 4.2 ? '…jusqu\'à la première pièce.'
      : t > 4.5 && t < 6 ? 'Surtout, n\'en touche aucune !'
      : t > 6.1 && !this.jumped ? 'Cours !' : '';
  }
}
