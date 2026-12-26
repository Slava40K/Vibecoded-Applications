/* Falz & Fehde: Regel-Engine.
 *
 * Kennt weder DOM noch Uhrzeit. Beide Seiten werden über "Agenten" gefragt
 * (Mensch über die Oberfläche, Computer über ai.js). Jede Antwort landet in
 * duel.answers. Weil der Zufall aus einem Startwert kommt, lässt sich ein Duell
 * aus Startwert + Antworten jederzeit exakt wiederherstellen.
 */
(function (root) {
  const FF = (root.FF = root.FF || {});

  const RULES = { life: 80, hand: 5, handLimit: 6, slots: 5, deck: 40, copies: 3 };

  function makeRng(seed) {
    let a = seed >>> 0;
    return () => {
      a = (a + 0x6d2b79f5) >>> 0;
      let t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  class DuelOver extends Error {}
  class DuelStopped extends Error {}

  class Duel {
    /**
     * @param {object} o
     * @param {number} o.seed      Startwert des Zufalls
     * @param {Array}  o.decks     zwei Decks: { main: [id...], fusion: [id...] }
     * @param {Array}  o.agents    zwei Objekte mit async answer(duel, request) -> number[]
     * @param {number} [o.first]   Spieler, der beginnt (sonst Los)
     * @param {number[][]} [o.replay] bereits gegebene Antworten
     * @param {Function} [o.emit]  async (ereignis) für Anzeige und Animation
     */
    constructor({ seed, decks, agents, first, replay = [], emit }) {
      this.rng = makeRng(seed);
      this.agents = agents;
      this.emitFn = emit || (async () => {});
      this.replay = replay;
      this.answers = [];
      this.nextUid = 1;
      this.turn = 0;
      this.phase = 'start';
      this.events = [];
      this.chain = [];
      this.battle = null;
      this.winner = null;
      this.reason = '';
      this.stopped = false;
      this.players = decks.map((deck, p) => {
        const pl = {
          life: RULES.life, deck: [], hand: [], grave: [], banished: [], fusion: [],
          field: Array(RULES.slots).fill(null), back: Array(RULES.slots).fill(null),
          summoned: false,
        };
        pl.deck = deck.main.map((id) => this.create(id, p, 'deck'));
        pl.fusion = deck.fusion.map((id) => this.create(id, p, 'fusion'));
        return pl;
      });
      this.players.forEach((pl) => this.shuffle(pl.deck));
      const coin = this.rng() < 0.5 ? 0 : 1;
      this.active = first === undefined ? coin : first;
    }

    get replaying() { return this.answers.length < this.replay.length; }

    create(id, owner, zone) {
      const def = FF.CARDS[id];
      if (!def) throw new Error('Unbekannte Karte: ' + id);
      return {
        uid: this.nextUid++, def, owner, controller: owner, zone, idx: -1, stamp: 0,
        faceUp: false, pos: 'atk', placed: 0, moved: 0, attacked: false, mods: [],
        lock: 0, used: {}, equip: null, borrowed: false, damp: false,
      };
    }

    shuffle(list) {
      for (let i = list.length - 1; i > 0; i--) {
        const j = Math.floor(this.rng() * (i + 1));
        [list[i], list[j]] = [list[j], list[i]];
      }
    }

    // ───────── Abfragen ─────────
    opp(p) { return 1 - p; }
    creatures(p) { return this.players[p].field.filter(Boolean); }
    backs(p) { return this.players[p].back.filter(Boolean); }
    openCreatures(p) { return this.creatures(p).filter((c) => c.faceUp); }
    freeSlots(p, zone = 'field') { return this.players[p][zone].filter((c) => !c).length; }
    onField(card) { return card.zone === 'field' || card.zone === 'back'; }

    equipsOf(card) {
      return [...this.backs(0), ...this.backs(1)].filter((e) => e.equip === card && e.faceUp);
    }
    stat(card, key) {
      let v = card.def[key] || 0;
      if (card.zone === 'field') {
        if (card.faceUp && card.def.passive && card.def.passive[key]) v += card.def.passive[key](this, card);
        for (const m of card.mods) v += m[key] || 0;
        for (const e of this.equipsOf(card)) v += (e.def.equip && e.def.equip[key]) || 0;
      }
      return Math.max(0, v);
    }
    atk(card) { return this.stat(card, 'atk'); }
    guard(card) { return this.stat(card, 'guard'); }

    // ───────── Fragen an die Agenten ─────────
    /** Antwort ist immer eine Liste von Indizes in request.options. */
    async ask(p, request) {
      const req = { min: 1, max: 1, ...request, player: p };
      let answer;
      if (this.replaying) answer = this.replay[this.answers.length];
      else answer = await this.agents[p].answer(this, req);
      if (this.stopped) throw new DuelStopped();
      const n = req.options.length;
      const ok = Array.isArray(answer) && new Set(answer).size === answer.length &&
        answer.every((i) => Number.isInteger(i) && i >= 0 && i < n) &&
        ((answer.length >= req.min && answer.length <= req.max) || (req.cancel && answer.length === 0));
      if (!ok) throw new Error('Ungültige Antwort auf ' + req.type + ': ' + JSON.stringify(answer));
      this.answers.push(answer);
      return answer;
    }

    /** Karten auswählen lassen. Liefert Karten, oder null bei Abbruch. */
    async pick(p, cards, { min = 1, max = 1, purpose = '', prompt = '', cancel = false } = {}) {
      if (!cards.length) return [];
      const lo = Math.min(min, cards.length);
      const hi = Math.min(max, cards.length);
      const answer = await this.ask(p, { type: 'pick', options: cards, min: lo, max: hi, purpose, prompt, cancel });
      if (cancel && lo > 0 && !answer.length) return null;
      return answer.map((i) => cards[i]);
    }

    async option(p, labels, { purpose = '', prompt = '', card = null } = {}) {
      return (await this.ask(p, { type: 'option', options: labels, purpose, prompt, card }))[0];
    }

    async emit(type, data = {}) {
      await this.emitFn({ type, ...data });
      if (this.stopped) throw new DuelStopped();
    }
    note(type, data = {}) { this.events.push({ type, ...data }); }

    // ───────── Kartenbewegung ─────────
    detach(card) {
      const pl = this.players[card.controller];
      if (card.zone === 'field' || card.zone === 'back') pl[card.zone][card.idx] = null;
      else {
        const list = this.players[card.owner][card.zone];
        const i = list.indexOf(card);
        if (i >= 0) list.splice(i, 1);
      }
    }

    /** Grundlegende Bewegung. zone: hand, deck, deckBottom, grave, banished */
    async move(card, zone, { silent = false } = {}) {
      const from = card.zone;
      const wasField = this.onField(card);
      const equips = from === 'field' ? this.equipsOf(card) : [];
      this.detach(card);
      let dest = zone === 'deckBottom' ? 'deck' : zone;
      if (card.def.type === 'fusion' && (dest === 'hand' || dest === 'deck')) dest = 'fusion';
      card.zone = dest;
      card.controller = card.owner;
      Object.assign(card, {
        idx: -1, stamp: card.stamp + 1, faceUp: dest === 'grave' || dest === 'banished',
        pos: 'atk', mods: [], attacked: false, lock: 0, used: {}, equip: null, borrowed: false, damp: false,
      });
      const list = this.players[card.owner][dest];
      if (zone === 'deckBottom' && dest === 'deck') list.unshift(card);
      else list.push(card);
      if (!silent) await this.emit('move', { card, from, to: dest });
      if (dest === 'grave') this.note('grave', { card, from, wasField });
      for (const e of equips) if (e.zone === 'back') await this.move(e, 'grave');
    }

    async place(card, p, zone, { faceUp, pos = 'atk' }) {
      const slots = this.players[p][zone];
      const order = zone === 'field' || zone === 'back' ? [2, 1, 3, 0, 4] : [];
      const idx = order.find((i) => !slots[i]);
      if (idx === undefined) return false;
      const from = card.zone;
      this.detach(card);
      slots[idx] = card;
      Object.assign(card, {
        zone, idx, controller: p, faceUp, pos, stamp: card.stamp + 1, placed: this.turn,
        moved: this.turn, attacked: false, mods: [], lock: 0, used: {}, equip: null, damp: false,
      });
      return from;
    }

    // Das oberste Deckblatt liegt am Ende der Liste.
    async draw(p, n = 1) {
      for (let i = 0; i < n; i++) {
        const deck = this.players[p].deck;
        if (!deck.length) return this.finish(this.opp(p), 'deck');
        const card = deck[deck.length - 1];
        this.detach(card);
        card.zone = 'hand';
        card.stamp++;
        this.players[p].hand.push(card);
        await this.emit('draw', { player: p, card });
      }
    }

    async destroy(cards, by = 'effect') {
      const list = [].concat(cards).filter((c) => this.onField(c));
      for (const card of list) {
        if (!this.onField(card)) continue;
        const info = { card, by, controller: card.controller, level: card.def.level, creature: card.zone === 'field' };
        await this.emit('destroy', info);
        await this.move(card, 'grave', { silent: true });
        this.note('destroyed', info);
      }
    }

    async discard(p, n, { prompt = 'Lege ab', random = false } = {}) {
      const hand = this.players[p].hand;
      let cards;
      if (random) cards = hand.length ? [hand[Math.floor(this.rng() * hand.length)]] : [];
      else cards = await this.pick(p, hand.slice(), { min: n, max: n, purpose: 'discard', prompt });
      for (const c of cards) await this.move(c, 'grave');
      return cards;
    }

    async damage(p, n, { battle = false, source = null } = {}) {
      if (n <= 0) return;
      const pl = this.players[p];
      pl.life = Math.max(0, pl.life - n);
      await this.emit('damage', { player: p, amount: n, battle });
      if (battle && source) this.note('hurt', { card: source, player: p, amount: n });
      if (pl.life === 0) this.finish(this.opp(p), 'life');
    }
    async heal(p, n) {
      if (n <= 0) return;
      this.players[p].life += n;
      await this.emit('heal', { player: p, amount: n });
    }
    async payLife(p, n) {
      this.players[p].life -= n;
      await this.emit('damage', { player: p, amount: n, cost: true });
    }

    async summon(card, p, { how = 'special', pos = 'atk' } = {}) {
      const from = await this.place(card, p, 'field', { faceUp: true, pos });
      if (from === false) return false;
      await this.emit('summon', { player: p, card, how, from });
      this.note('summoned', { card, how, player: p });
      return true;
    }

    async askPosition(p, card) {
      const i = await this.option(p, ['Angriff', 'Verteidigung'], { purpose: 'position', prompt: `Position für ${card.def.name}`, card });
      return i === 0 ? 'atk' : 'def';
    }

    async turnDown(card, lockTurns = 0) {
      if (card.zone !== 'field' || !card.faceUp || card.def.type === 'fusion') return false;
      for (const e of this.equipsOf(card)) await this.destroy(e);
      card.faceUp = false;
      card.pos = 'def';
      card.mods = [];
      card.used = {};
      card.lock = lockTurns ? this.turn + lockTurns : 0;
      await this.emit('position', { card, down: true });
      return true;
    }

    async setPosition(card, pos) {
      if (card.zone !== 'field' || card.pos === pos) return;
      card.pos = pos;
      await this.emit('position', { card });
    }

    finish(winner, reason) {
      this.winner = winner;
      this.reason = reason;
      throw new DuelOver();
    }

    // ───────── Effekte ─────────
    /**
     * Darf Spieler p diesen Effekt gerade benutzen?
     * ctx: { window: Ereignisse, chain: Kette } bei Reaktionen, sonst null.
     */
    canActivate(p, card, eff, ctx) {
      const pl = this.players[p];
      const chain = ctx ? ctx.chain : [];
      const type = card.def.type;
      if (eff.on) return false;
      const speed = eff.speed || 1;
      if (ctx && speed < Math.max(2, chain.length ? chain[chain.length - 1].eff.speed || 1 : 2)) return false;
      if (!ctx && eff.react) return false;
      if (type === 'spell' || type === 'trap') {
        if (card.zone === 'hand') {
          if (type === 'trap' || this.active !== p || !this.freeSlots(p, 'back')) return false;
        } else if (card.zone === 'back') {
          if (eff.whileOpen ? !card.faceUp : card.faceUp) return false;
          if (!card.faceUp && speed >= 2 && card.placed === this.turn) return false;
        } else return false;
      } else {
        const from = eff.from || 'field';
        if (card.zone !== from || (from === 'field' && !card.faceUp)) return false;
      }
      if (card.controller !== p) return false;
      if (eff.once && card.used[eff.key || 'x'] === this.turn) return false;
      if (chain.some((l) => l.card === card)) return false;
      if (eff.life && pl.life <= eff.life) return false;
      if (eff.discard && pl.hand.filter((c) => c !== card).length < eff.discard) return false;
      if (eff.react && !this.findReact(p, card, eff, ctx)) return false;
      if (eff.targets && this.targetList(p, card, eff).length < (eff.targets.min ?? 1)) return false;
      if (eff.can && !eff.can(this, p, card, ctx)) return false;
      return true;
    }

    /** Das Ereignis oder Kettenglied, auf das reagiert wird. */
    findReact(p, card, eff, ctx) {
      if (eff.react === 'chain') {
        const top = ctx.chain[ctx.chain.length - 1];
        return top && top.player !== p && eff.when(this, p, top, card) ? top : null;
      }
      if (ctx.chain.length && !eff.inChain && ctx.chain.some((l) => l.player === p)) return null;
      return ctx.window.find((ev) => ev.type === eff.react && (!eff.when || eff.when(this, p, ev, card))) || null;
    }

    targetList(p, card, eff) {
      return eff.targets.list(this, p, card).filter((c) => c !== card);
    }

    /** Alle aktivierbaren Effekte eines Spielers. */
    activations(p, ctx) {
      const out = [];
      const pl = this.players[p];
      const cards = [...pl.hand, ...this.backs(p), ...this.creatures(p), ...pl.grave];
      for (const card of cards) {
        for (const eff of card.def.effects || []) {
          if (this.canActivate(p, card, eff, ctx)) out.push({ kind: 'activate', card, eff });
        }
      }
      return out;
    }

    /** Ziele und Kosten erfragen, dann als Kettenglied ablegen. false = abgebrochen. */
    async activate(p, card, eff, ctx, { cancel = false, ev = null } = {}) {
      let targets = [];
      if (eff.targets) {
        const t = eff.targets;
        const got = await this.pick(p, this.targetList(p, card, eff), {
          min: t.min ?? 1, max: t.max ?? 1, purpose: t.purpose, prompt: t.prompt || 'Wähle ein Ziel', cancel,
        });
        if (got === null) return false;
        targets = got;
      }
      let cost = [];
      if (eff.discard) {
        const got = await this.pick(p, this.players[p].hand.filter((c) => c !== card), {
          min: eff.discard, max: eff.discard, purpose: 'discard', prompt: 'Kosten: Lege 1 Handkarte ab', cancel,
        });
        if (got === null) return false;
        cost = got;
      }
      const react = eff.react && ctx ? this.findReact(p, card, eff, ctx) : null;
      if (card.def.type === 'spell' || card.def.type === 'trap') {
        if (card.zone === 'hand') await this.place(card, p, 'back', { faceUp: true });
        else card.faceUp = true;
      }
      if (eff.once) card.used[eff.key || 'x'] = this.turn;
      const link = {
        player: p, card, eff, ev: ev || react, stamp: card.stamp, negated: false,
        targets: targets.map((c) => ({ card: c, stamp: c.stamp })),
      };
      this.chain.push(link);
      await this.emit('activate', { player: p, card, eff, link: this.chain.length, targets });
      if (eff.life) await this.payLife(p, eff.life);
      for (const c of cost) await this.move(c, 'grave');
      if (eff.banishSelf) { await this.move(card, 'banished'); link.stamp = card.stamp; }
      return true;
    }

    /** Beide Seiten dürfen abwechselnd reagieren, bis beide passen. */
    async buildChain(window) {
      let passes = 0;
      let p = this.chain.length ? this.opp(this.chain[this.chain.length - 1].player) : this.opp(this.active);
      while (passes < 2) {
        const ctx = { window, chain: this.chain };
        const acts = this.activations(p, ctx);
        let done = false;
        if (acts.length) {
          const [i] = await this.ask(p, { type: 'respond', options: acts, min: 0, window, chain: this.chain });
          if (i !== undefined) done = await this.activate(p, acts[i].card, acts[i].eff, ctx);
        }
        passes = done ? 0 : passes + 1;
        p = this.opp(p);
      }
    }

    async resolveChain() {
      const links = this.chain.slice();
      for (let i = links.length - 1; i >= 0; i--) {
        const link = links[i];
        const { card, eff, player } = link;
        link.live = link.targets.filter((t) => t.card.stamp === t.stamp).map((t) => t.card);
        const isBack = card.def.type === 'spell' || card.def.type === 'trap';
        const stays = card.def.stay;
        const gone = isBack && stays && (card.zone !== 'back' || card.stamp !== link.stamp);
        if (links.length > 1 || link.negated) await this.emit('resolve', { card, link: i + 1, negated: link.negated });
        if (!link.negated && !gone && eff.resolve) await eff.resolve(this, player, link);
        if (isBack && card.zone === 'back' && card.stamp === link.stamp && (!stays || (card.def.equip && !card.equip))) {
          await this.move(card, 'grave');
        }
      }
      this.chain = [];
      await this.emit('chainEnd');
    }

    collectTriggers(events) {
      const found = [];
      for (const ev of events) {
        const cards = new Set([...this.openCreatures(0), ...this.openCreatures(1),
          ...this.backs(0).filter((c) => c.faceUp), ...this.backs(1).filter((c) => c.faceUp)]);
        if (ev.card) cards.add(ev.card);
        for (const card of cards) {
          for (const eff of card.def.effects || []) {
            if (eff.on !== ev.type) continue;
            if (!eff.any && ev.card !== card) continue;
            const p = ev.controller !== undefined && ev.card === card ? ev.controller : card.controller;
            if (eff.when && !eff.when(this, p, ev, card)) continue;
            found.push({ p, card, eff, ev });
          }
        }
      }
      return found.sort((a, b) => (a.p === this.active ? 0 : 1) - (b.p === this.active ? 0 : 1));
    }

    static REACTABLE = new Set(['summoned', 'attack', 'phase', 'destroyed', 'flipped']);

    /** Wickelt alles ab, was nach einer Aktion folgt: Auslöser, Reaktionen, Kette. */
    async settle() {
      for (let guard = 0; guard < 60; guard++) {
        const window = this.events;
        this.events = [];
        if (!window.length && !this.chain.length) return;
        for (const t of this.collectTriggers(window)) {
          if (t.eff.targets && this.targetList(t.p, t.card, t.eff).length < (t.eff.targets.min ?? 1)) continue;
          if (t.eff.can && !t.eff.can(this, t.p, t.card)) continue;
          if (t.eff.optional) {
            const i = await this.option(t.p, ['Effekt nutzen', 'Verzichten'], { purpose: 'trigger', prompt: t.eff.label || t.card.def.name, card: t.card });
            if (i === 1) continue;
          }
          await this.activate(t.p, t.card, t.eff, null, { ev: t.ev });
        }
        if (this.chain.length || window.some((e) => Duel.REACTABLE.has(e.type))) await this.buildChain(window);
        if (this.chain.length) await this.resolveChain();
      }
    }

    // ───────── Aktionen im Zug ─────────
    tributesFor(def) { return def.level >= 7 ? 2 : def.level >= 5 ? 1 : 0; }

    mainActions(p) {
      const pl = this.players[p];
      const acts = [];
      for (const card of pl.hand) {
        if (card.def.type === 'creature' && !pl.summoned) {
          const need = this.tributesFor(card.def);
          if (this.creatures(p).length >= need && (need > 0 || this.freeSlots(p))) {
            acts.push({ kind: 'summon', card, need }, { kind: 'setCreature', card, need });
          }
        }
        if ((card.def.type === 'spell' || card.def.type === 'trap') && this.freeSlots(p, 'back')) {
          acts.push({ kind: 'setBack', card });
        }
      }
      for (const card of this.creatures(p)) {
        if (card.moved === this.turn || card.attacked || card.lock >= this.turn) continue;
        if (!card.faceUp) acts.push({ kind: 'flip', card });
        else acts.push({ kind: 'turn', card, to: card.pos === 'atk' ? 'def' : 'atk' });
      }
      acts.push(...this.activations(p, null));
      if (this.phase === 'main1' && this.turn > 1) acts.push({ kind: 'battle' });
      acts.push({ kind: 'end' });
      return acts;
    }

    async doMain(p, act) {
      const pl = this.players[p];
      const { card } = act;
      if (act.kind === 'summon' || act.kind === 'setCreature') {
        let tributes = [];
        if (act.need) {
          tributes = await this.pick(p, this.creatures(p), {
            min: act.need, max: act.need, purpose: 'tribute', cancel: true,
            prompt: `Opfere ${act.need === 1 ? '1 Wesen' : act.need + ' Wesen'} für ${card.def.name}`,
          });
          if (!tributes) return;
        }
        pl.summoned = true;
        for (const t of tributes) await this.move(t, 'grave');
        if (act.kind === 'summon') await this.summon(card, p, { how: act.need ? 'tribute' : 'normal' });
        else {
          await this.place(card, p, 'field', { faceUp: false, pos: 'def' });
          await this.emit('set', { player: p, card });
        }
      } else if (act.kind === 'setBack') {
        await this.place(card, p, 'back', { faceUp: false });
        await this.emit('set', { player: p, card });
      } else if (act.kind === 'flip') {
        card.faceUp = true;
        card.pos = 'atk';
        card.moved = this.turn;
        await this.emit('flip', { player: p, card });
        this.note('flipped', { card, controller: p });
        this.note('summoned', { card, how: 'flip', player: p });
      } else if (act.kind === 'turn') {
        card.moved = this.turn;
        await this.setPosition(card, act.to);
      } else if (act.kind === 'activate') {
        await this.activate(p, card, act.eff, null, { cancel: true });
      }
      await this.settle();
    }

    async mainPhase(p, phase) {
      await this.setPhase(phase);
      for (;;) {
        const acts = this.mainActions(p);
        const [i] = await this.ask(p, { type: 'main', options: acts });
        if (acts[i].kind === 'battle' || acts[i].kind === 'end') return acts[i].kind;
        await this.doMain(p, acts[i]);
      }
    }

    attackTargets(p) {
      const foes = this.creatures(this.opp(p));
      if (!foes.length) return [null];
      const walls = foes.filter((c) => c.faceUp && c.pos === 'def' && c.def.wall);
      return walls.length ? walls : foes;
    }

    canAttack(card) { return card.faceUp && card.pos === 'atk' && !card.attacked; }

    battleActions(p) {
      const targets = this.attackTargets(p);
      const acts = [];
      for (const card of this.creatures(p)) {
        if (!this.canAttack(card)) continue;
        for (const target of targets) if (target || !card.damp) acts.push({ kind: 'attack', card, target });
      }
      acts.push({ kind: 'main2' }, { kind: 'end' });
      return acts;
    }

    async battlePhase(p) {
      await this.setPhase('battle');
      this.note('phase', { phase: 'battle' });
      await this.settle();
      for (;;) {
        const acts = this.battleActions(p);
        const [i] = await this.ask(p, { type: 'battle', options: acts });
        if (acts[i].kind !== 'attack') return acts[i].kind;
        await this.attack(p, acts[i].card, acts[i].target);
        await this.settle();
      }
    }

    async attack(p, attacker, target) {
      attacker.attacked = true;
      const stamp = attacker.stamp;
      const fight = (this.battle = { attacker, target, stopped: false, safe: null });
      await this.emit('attack', { player: p, card: attacker, target });
      this.note('attack', { card: attacker, target, player: p });
      const targetStamp = target && target.stamp;
      await this.settle();
      const ready = () => !fight.stopped && attacker.stamp === stamp && attacker.zone === 'field' && attacker.faceUp && attacker.pos === 'atk';
      if (ready()) {
        const lost = target ? target.stamp !== targetStamp || target.controller === p : this.creatures(this.opp(p)).length > 0;
        if (lost) {
          const options = this.attackTargets(p).filter((t) => t || !attacker.damp).map((t) => ({ kind: 'attack', card: attacker, target: t }));
          options.push({ kind: 'stop' });
          const [i] = await this.ask(p, { type: 'battle', options, again: true });
          if (options[i].kind === 'stop') { this.battle = null; return; }
          target = fight.target = options[i].target;
        }
        await this.damageStep(p, attacker, target);
      } else await this.emit('attackStopped', { card: attacker });
      this.battle = null;
    }

    async damageStep(p, attacker, target) {
      const foe = this.opp(p);
      const power = this.atk(attacker);
      if (!target) {
        await this.emit('clash', { card: attacker, target: null });
        await this.damage(foe, power, { battle: true, source: attacker });
        return;
      }
      let flipped = false;
      if (!target.faceUp) {
        target.faceUp = true;
        flipped = true;
        await this.emit('flip', { player: foe, card: target, inBattle: true });
      }
      await this.emit('clash', { card: attacker, target });
      const kill = async (card, killer) => {
        if (this.safe && this.safe.turn === this.turn && this.safe.player === card.controller) {
          await this.emit('saved', { card });
          return;
        }
        await this.destroy(card, 'battle');
        if (killer.zone === 'field') this.note('kill', { card: killer, victim: card });
      };
      // Flip zuerst merken, damit der Effekt vor den Kampffolgen in die Kette kommt.
      if (flipped) this.note('flipped', { card: target, controller: foe });
      if (target.pos === 'atk') {
        const diff = power - this.atk(target);
        if (diff > 0) {
          await kill(target, attacker);
          await this.damage(foe, diff, { battle: true, source: attacker });
        } else if (diff < 0) {
          await kill(attacker, target);
          await this.damage(p, -diff, { battle: true, source: target });
        } else if (power > 0) {
          await kill(target, attacker);
          await kill(attacker, target);
        }
      } else {
        const diff = power - this.guard(target);
        if (diff > 0) {
          await kill(target, attacker);
          if (attacker.def.pierce) await this.damage(foe, diff, { battle: true, source: attacker });
        } else if (diff < 0) await this.damage(p, -diff, { battle: true });
      }
    }

    async setPhase(phase) {
      this.phase = phase;
      await this.emit('phase', { phase, player: this.active });
    }

    async playTurn() {
      const p = this.active;
      const pl = this.players[p];
      this.turn++;
      pl.summoned = false;
      for (const c of this.creatures(p)) c.attacked = false;
      await this.emit('turn', { player: p, turn: this.turn });
      await this.setPhase('draw');
      await this.draw(p, 1);
      await this.setPhase('standby');
      this.note('standby', { player: p });
      await this.settle();
      let next = await this.mainPhase(p, 'main1');
      if (next === 'battle') {
        next = await this.battlePhase(p);
        if (next === 'main2') await this.mainPhase(p, 'main2');
      }
      await this.setPhase('end');
      this.note('phase', { phase: 'end' });
      this.note('endphase', { player: p });
      await this.settle();
      for (const c of this.creatures(p).filter((x) => x.borrowed)) {
        c.borrowed = false;
        await this.giveControl(c, c.owner);
      }
      for (const q of [0, 1]) for (const c of this.creatures(q)) c.mods = c.mods.filter((m) => !m.turn);
      const extra = pl.hand.length - RULES.handLimit;
      if (extra > 0) await this.discard(p, extra, { prompt: `Handlimit ${RULES.handLimit}: Lege ${extra} ab` });
      // Beim Abwerfen am Zugende entsteht kein Reaktionsfenster mehr.
      this.events = [];
      await this.emit('refresh');
      this.active = this.opp(p);
    }

    async giveControl(card, p) {
      if (!this.freeSlots(p)) return this.move(card, 'grave');
      const { faceUp, pos, mods, attacked } = card;
      const equips = this.equipsOf(card);
      await this.place(card, p, 'field', { faceUp, pos });
      card.mods = mods;
      card.attacked = attacked;
      card.moved = 0;
      for (const e of equips) e.equip = card;
      await this.emit('control', { card, player: p });
    }

    async run() {
      try {
        await this.emit('begin', { first: this.active });
        for (let i = 0; i < RULES.hand; i++) for (const p of [this.active, this.opp(this.active)]) await this.draw(p, 1);
        for (;;) await this.playTurn();
      } catch (e) {
        if (e instanceof DuelStopped) return null;
        if (!(e instanceof DuelOver)) throw e;
        await this.emitFn({ type: 'over', winner: this.winner, reason: this.reason });
        return this.winner;
      }
    }

    // ───────── Verschmelzung ─────────
    /** Alle gültigen Materialgruppen für eine Fusionskarte. */
    fusionCombos(p, fusionCard) {
      const pool = [...this.players[p].hand, ...this.creatures(p)].filter((c) => c.def.type === 'creature' || c.def.type === 'fusion');
      const need = fusionCard.def.materials;
      const out = [];
      const walk = (i, chosen, wild) => {
        if (i === need.length) {
          if (this.freeSlots(p) || chosen.some((c) => c.zone === 'field')) out.push(chosen.slice());
          return;
        }
        for (const c of pool) {
          if (chosen.includes(c)) continue;
          const fits = c.def.clan === need[i];
          if (!fits && !(c.def.wild && !wild)) continue;
          chosen.push(c);
          walk(i + 1, chosen, wild || !fits);
          chosen.pop();
        }
      };
      walk(0, [], false);
      return out;
    }

    async fuse(p) {
      const options = this.players[p].fusion.filter((c) => this.fusionCombos(p, c).length);
      if (!options.length) return;
      const [result] = await this.pick(p, options, { purpose: 'fusion', prompt: 'Welche Verschmelzung?' });
      let combos = this.fusionCombos(p, result);
      const chosen = [];
      for (let i = 0; i < result.def.materials.length; i++) {
        const cards = [...new Set(combos.map((c) => c[i]))];
        const [m] = await this.pick(p, cards, { purpose: 'material', prompt: `Material ${i + 1} (${FF.CLANS[result.def.materials[i]].name}) für ${result.def.name}` });
        chosen.push(m);
        combos = combos.filter((c) => c[i] === m);
      }
      for (const m of chosen) await this.move(m, 'grave');
      await this.summon(result, p, { how: 'fusion', pos: await this.askPosition(p, result) });
    }
  }

  Object.assign(FF, { Duel, RULES, makeRng });
})(typeof globalThis !== 'undefined' ? globalThis : window);
