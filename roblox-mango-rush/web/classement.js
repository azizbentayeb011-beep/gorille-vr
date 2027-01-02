// Classement partage entre les joueurs de la page : un document par joueur, avec son meilleur
// temps dans chaque mode et l'appareil (mobile ou pc) de ce record.
// Sans base de donnees (page ouverte ailleurs, visiteur sans compte), l'etat est "coupe".
const field = mode => mode === 'normal' ? 'time' : 't_' + mode; // "time" : nom d'avant les modes
const valid = t => Number.isFinite(t) && t > 0;

export class Ranking {
  constructor(onChange) {
    this.rows = [];
    this.mode = 'normal';
    this.state = 'attente'; // attente, ok, coupe
    this.refused = false;
    this.onChange = onChange;
    this.queue = Promise.resolve();
    this.start().catch(e => { console.warn(e); this.set('coupe'); });
  }
  set(state) { this.state = state; this.onChange(); }
  async start() {
    const use = name => window.claude?.use(name) ?? null;
    this.timer = setTimeout(() => this.state === 'attente' && this.set('coupe'), 10000);
    const [db, user] = await Promise.all([use('db'), use('user')]);
    this.db = db;
    this.id = await user?.id();
    if (!db) { clearTimeout(this.timer); this.set('coupe'); return; }
    this.ready = true;
    this.listen();
    if (this.pending) this.send(...this.pending);
  }
  // Change de mode : on ecoute les 100 meilleurs temps de ce mode
  watch(mode) {
    if (mode === this.mode) return;
    this.mode = mode;
    if (this.ready) this.listen();
  }
  listen() {
    const mode = this.mode, key = field(mode);
    this.stop?.();
    this.stop = null;
    this.rows = [];
    this.set('attente');
    const stop = this.db.collection('scores').orderBy(key, 'desc').limit(100).onSnapshot(snap => {
      if (mode !== this.mode) return; // reponse d'un onglet deja quitte
      if (!snap.metadata.fromCache) clearTimeout(this.timer);
      this.rows = snap.docs.map(d => { const r = d.data(); return { id: d.id, pseudo: r.pseudo, time: r[key], device: r['d_' + mode] }; })
        .filter(r => valid(r.time)).sort((a, b) => b.time - a.time);
      this.set('ok');
    }, () => { if (mode === this.mode) { clearTimeout(this.timer); this.set('coupe'); } });
    if (typeof stop === 'function') this.stop = stop;
  }
  // times : { mode: centiemes }, devices : { mode: 'mobile' | 'pc' }.
  // Garde toujours le meilleur temps ; une seule ecriture a la fois
  send(times, devices, pseudo) {
    this.pending = [times, devices, pseudo];
    if (!this.ready || !this.id || !Object.values(times).some(valid)) return;
    this.queue = this.queue.then(async () => {
      if (!this.pending) return;
      const [times, devices, name] = this.pending;
      this.pending = null;
      const doc = this.db.doc('scores/' + this.id), old = (await doc.get()).data() ?? {};
      const next = { ...old, pseudo: name || old.pseudo || '' };
      for (const mode in times) {
        const key = field(mode), t = times[mode];
        if (!valid(t) || t < (old[key] ?? 0)) continue;
        next[key] = t;
        if (devices[mode]) next['d_' + mode] = devices[mode];
      }
      next.time ??= 0;
      if (Object.keys(next).every(k => next[k] === old[k])) return;
      await doc.set(next);
      this.refused = false;
    }).catch(e => { console.warn(e); this.refused = true; this.onChange(); });
  }
}
