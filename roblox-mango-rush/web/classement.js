// Classement partage entre les joueurs de la page : un document par joueur, son meilleur temps.
// Sans base de donnees (page ouverte ailleurs, visiteur sans compte), ok reste faux.
export class Ranking {
  constructor(onChange) {
    this.rows = [];
    this.state = 'attente'; // attente, ok, coupe
    this.refused = false;
    this.onChange = onChange;
    this.queue = Promise.resolve();
    this.start().catch(e => { console.warn(e); this.set('coupe'); });
  }
  set(state) { this.state = state; this.onChange(); }
  async start() {
    const use = name => window.claude?.use(name) ?? null;
    const timer = setTimeout(() => this.state === 'attente' && this.set('coupe'), 10000);
    const [db, user] = await Promise.all([use('db'), use('user')]);
    this.db = db;
    this.id = await user?.id();
    if (!db) { clearTimeout(timer); this.set('coupe'); return; }
    db.collection('scores').orderBy('time', 'desc').limit(10).onSnapshot(snap => {
      if (!snap.metadata.fromCache) clearTimeout(timer);
      this.rows = snap.docs.map(d => ({ id: d.id, ...d.data() })).filter(r => Number.isFinite(r.time) && r.time > 0);
      this.set('ok');
    }, () => { clearTimeout(timer); this.set('coupe'); });
    this.ready = true;
    if (this.pending) this.send(...this.pending);
  }
  // Garde toujours le meilleur temps ; une seule ecriture a la fois
  send(time, pseudo) {
    this.pending = [time, pseudo];
    if (!this.ready || !this.id || !time) return;
    this.queue = this.queue.then(async () => {
      if (!this.pending) return;
      const [t, name] = this.pending;
      this.pending = null;
      const doc = this.db.doc('scores/' + this.id), old = (await doc.get()).data();
      const best = Math.max(t, old?.time ?? 0), label = name || old?.pseudo || '';
      if (old && old.time === best && old.pseudo === label) return;
      await doc.set({ time: best, pseudo: label });
      this.refused = false;
    }).catch(e => { console.warn(e); this.refused = true; this.onChange(); });
  }
}
