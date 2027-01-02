// Cadeaux du createur : un document par joueur, que seul le proprietaire de la page peut ecrire
// (regle de la base de donnees, pas seulement de l'interface).
// { items: { cc: true }, coins: total donne, boards: total donne }
const clean = d => ({ items: { ...d?.items }, coins: +d?.coins || 0, boards: +d?.boards || 0 });
export class Gifts {
  constructor(onGift) {
    this.queue = Promise.resolve();
    this.ready = this.start(onGift).catch(e => console.warn(e));
  }
  async start(onGift) {
    const use = name => window.claude?.use(name) ?? null;
    const [db, user] = await Promise.all([use('db'), use('user')]);
    this.id = await user?.id();
    if (!db || !this.id) return;
    this.db = db;
    db.doc('gifts/' + this.id).onSnapshot(s => {
      if (s.exists || !s.metadata.fromCache) onGift(clean(s.data()));
    }, e => console.warn(e));
  }
  // Tous ceux qui ont deja un temps au classement
  async players() {
    const snap = await this.db.collection('scores').orderBy('time', 'desc').limit(500).get();
    return snap.docs.map(d => ({ id: d.id, pseudo: String(d.data().pseudo || 'Joueur').slice(0, 14), time: +d.data().time || 0 }));
  }
  async read(id) { return clean((await this.db.doc('gifts/' + id).get()).data()); }
  change(id, edit) {
    const job = this.queue.then(async () => {
      const gift = await this.read(id);
      edit(gift);
      await this.db.doc('gifts/' + id).set(gift);
      return gift;
    });
    this.queue = job.catch(() => {});
    return job;
  }
}
