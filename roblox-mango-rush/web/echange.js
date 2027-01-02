// Ecran des echanges. Dans Roblox on echange avec les vrais joueurs de la partie ; sur le site
// on est seul, alors un robot sert d'essai et rien ne change vraiment.
// Regles : les memes que src/shared/Trade.luau
export const MAX_ITEMS = 4, COUNTDOWN = 3;

export class Echange {
  // jeu : { Config, has(id), owned(id), coins(), number(n), toast(texte), sound() }
  constructor(root, jeu) {
    Object.assign(this, { root, jeu, trade: null, timers: [] });
    root.addEventListener('click', e => {
      const b = e.target.closest('button');
      if (!b || b.disabled) return;
      if (b.dataset.inviter) this.start();
      else if (b.dataset.echange) this.toggle(b.dataset.echange);
      else if (b.dataset.pas) this.offer(this.trade.mine.items, this.trade.mine.coins + +b.dataset.pas);
      else if (b.dataset.accord !== undefined) this.accept();
    });
  }
  list() { const { CAPES, SKINS } = this.jeu.Config; return [...SKINS.map(i => ({ ...i, kind: 'skin' })), ...CAPES.map(i => ({ ...i, kind: 'cape' }))].filter(i => !i.creator && !i.gift && i.price > 0); }
  later(seconds, run) { const trade = this.trade; this.timers.push(setTimeout(() => { if (this.trade === trade && !this.root.hidden) run(); }, seconds * 1000)); }
  stop() { this.timers.forEach(clearTimeout); this.timers = []; this.trade = null; }
  open(text) { this.stop(); this.note = text; this.draw(); }

  start() {
    this.trade = { mine: { items: [], coins: 0 }, theirs: { items: [], coins: 0 }, readyMine: false, readyTheirs: false, locked: false, end: 0 };
    this.draw();
    this.later(1.2, () => { // le robot pose quelque chose que tu n'as pas
      const wish = this.list().filter(i => !this.jeu.has(i.id));
      const item = wish[Math.floor(Math.random() * wish.length)];
      this.trade.theirs = { items: item ? [item.id] : [], coins: 250 };
      this.trade.locked = true;
      this.later(1.5, () => { this.trade.locked = false; this.draw(); });
      this.changed();
    });
  }
  // le moindre changement annule les deux "J'accepte"
  changed() { Object.assign(this.trade, { readyMine: false, readyTheirs: false, end: 0 }); this.draw(); }
  offer(items, coins) { this.trade.mine = { items, coins: Math.max(0, Math.min(this.jeu.coins(), coins)) }; this.changed(); }
  toggle(id) {
    const { items, coins } = this.trade.mine;
    if (items.includes(id)) this.offer(items.filter(i => i !== id), coins);
    else if (items.length < MAX_ITEMS) this.offer([...items, id], coins);
  }
  accept() {
    const t = this.trade;
    t.readyMine = !t.readyMine;
    t.end = 0;
    if (!t.readyMine) t.readyTheirs = false;
    else this.later(1, () => {
      if (!t.readyMine || t.readyTheirs) return;
      t.readyTheirs = true;
      const end = t.end = Date.now() + COUNTDOWN * 1000;
      for (let s = 1; s < COUNTDOWN; s++) this.later(s, () => t.end === end && this.draw());
      this.later(COUNTDOWN, () => { if (t.end === end) { this.jeu.sound(); this.open('Échange réussi ! (essai : rien n\'a changé)'); } });
      this.draw();
    });
    this.draw();
  }
  tile(item, what, on, dim) {
    const tag = what === 'case' ? 'div' : 'button';
    return `<${tag} class="lot${on ? ' choisi' : ''}"${what === 'case' ? '' : ` data-echange="${item.id}" aria-pressed="${on}"`} style="--r:${this.jeu.Config.rarity(item)[1]}"><img src="boutique/${item.kind}-${item.id}.webp" alt=""><span>${item.name}</span></${tag}>`;
  }
  draw() {
    const t = this.trade, q = s => this.root.querySelector(s), { number } = this.jeu, all = this.list(), by = id => all.find(i => i.id === id);
    q('[data-avec]').textContent = t ? 'avec Robot d\'essai' : this.note || 'Choisis un joueur';
    q('.salle').hidden = !!t;
    q('.table').hidden = !t;
    if (!t) return;
    for (const [name, title, offer, ready] of [['mine', 'Tu donnes', t.mine, t.readyMine], ['theirs', 'Tu reçois', t.theirs, t.readyTheirs]]) {
      const p = q(`[data-cote=${name}]`);
      p.classList.toggle('pret', ready);
      p.innerHTML = `<h3>${title}${ready ? ' ✓' : ''}<b>${offer.coins ? number(offer.coins) + ' pièces' : ''}</b></h3><div class="lots">${offer.items.map(id => this.tile(by(id), name === 'mine' ? 'bouton' : 'case', false)).join('')}</div>`;
    }
    const mine = all.filter(i => this.jeu.owned(i.id)), shelf = q('.reserve'), top = shelf.scrollTop;
    shelf.innerHTML = mine.map(i => this.tile(i, 'bouton', t.mine.items.includes(i.id))).join('') || '<p>Achète un skin ou une cape pour pouvoir l\'échanger.</p>';
    shelf.scrollTop = top;
    const none = o => !o.items.length && !o.coins, nothing = none(t.mine) && none(t.theirs);
    q('.etat').textContent = t.end ? `Échange dans ${Math.max(1, Math.ceil((t.end - Date.now()) / 1000 - .05))}...` : t.locked ? 'Son offre a changé : regarde bien' : t.readyMine ? 'On attend Robot d\'essai'
      : nothing ? 'Touche tes objets pour les proposer' : none(t.theirs) ? 'Attention : tu ne reçois rien' : 'D\'accord tous les deux ?';
    const b = q('[data-accord]');
    b.textContent = t.readyMine ? 'Attends !' : 'J\'accepte';
    b.className = t.readyMine ? 'non' : '';
    b.disabled = t.locked || nothing;
  }
}
