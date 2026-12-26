/* Falz & Fehde: Computergegner.
 *
 * Bewertet jede erlaubte Aktion mit Punkten und nimmt die beste. Verdeckte Karten
 * des Menschen und seine Hand werden nicht ausgelesen, nur gezählt.
 */
(function (root) {
  const FF = (root.FF = root.FF || {});
  const HIDDEN_GUARD = 13; // angenommener Schutz eines verdeckten Wesens

  const sum = (list, f) => list.reduce((n, x) => n + f(x), 0);
  const best = (list, f) => list.reduce((b, x) => (b === null || f(x) > f(b) ? x : b), null);

  class Ai {
    constructor(player) { this.p = player; }

    async answer(d, req) {
      return this[req.type](d, req);
    }

    // ───────── Einschätzungen ─────────
    sees(card) { return card.faceUp || card.controller === this.p; }

    /** Wie wertvoll ist eine Karte dort, wo sie liegt? */
    worth(d, card) {
      if (!this.sees(card)) return card.zone === 'field' ? 12 : 11;
      if (card.def.type === 'spell' || card.def.type === 'trap') return card.def.stay && card.faceUp ? 9 : 11;
      const onField = card.zone === 'field';
      const a = onField ? d.atk(card) : card.def.atk;
      const g = onField ? d.guard(card) : card.def.guard;
      return Math.max(a, g * 0.85) + (card.def.effects ? 1.5 : 0) + card.def.level * 0.3;
    }
    handWorth(d, card) {
      const def = card.def;
      if (def.type !== 'creature') return { leim: 13, scherenschlag: 16, kehraus: 14, abschrift: 15, borgschein: 13, knickfalle: 14 }[def.id] || 10;
      const need = d.tributesFor(def);
      const field = d.creatures(this.p).length;
      const same = d.players[this.p].hand.filter((c) => c.def.id === def.id).length;
      return this.worth(d, card) - (need > field ? 9 * (need - field) : 0) - (same > 1 ? 2 : 0) - (def.clan === 'glut' && def.level <= 2 ? 2 : 0);
    }
    maxAtk(d, p) { return Math.max(0, ...d.openCreatures(p).filter((c) => c.lock < d.turn).map((c) => d.atk(c))); }
    threat(d) { return sum(d.openCreatures(d.opp(this.p)), (c) => d.atk(c)); }

    /** Punktwert eines Angriffs, > 0 heißt lohnend. */
    attackValue(d, card, target, bonus = 0) {
      const a = d.atk(card) + bonus;
      const foeLife = d.players[d.opp(this.p)].life;
      if (!target) return a >= foeLife ? 1000 : 20 + a;
      if (!target.faceUp) return a > HIDDEN_GUARD ? 4 + (a - HIDDEN_GUARD) * 0.3 : a >= 12 && d.players[this.p].life > 30 ? 0.5 : -5;
      if (target.pos === 'atk') {
        const t = d.atk(target);
        if (a > t) return a - t >= foeLife ? 1000 : 10 + this.worth(d, target) + (a - t) * 0.5;
        if (a === t) return this.worth(d, target) > this.worth(d, card) + 1 ? 5 : -2;
        return -20;
      }
      const g = d.guard(target);
      if (a > g) return card.def.pierce && a - g >= foeLife ? 1000 : 8 + this.worth(d, target) * 0.7 + (card.def.pierce ? a - g : 0);
      return -10;
    }

    bestAttack(d) {
      if (d.turn < 2) return 0;
      const mine = d.openCreatures(this.p).filter((c) => (c.pos === 'atk' || c.moved !== d.turn) && !c.attacked);
      return Math.max(0, ...mine.flatMap((c) => d.attackTargets(this.p).map((t) => this.attackValue(d, c, t))));
    }

    // ───────── Hauptphase ─────────
    main(d, { options }) {
      const canFight = options.some((a) => a.kind === 'battle');
      let top = -1;
      let topScore = 0;
      options.forEach((a, i) => {
        const s = this.scoreMain(d, a, canFight);
        if (s > topScore) { top = i; topScore = s; }
      });
      if (top >= 0) return [top];
      if (canFight && d.creatures(this.p).some((c) => d.canAttack(c)) && this.bestAttack(d) > 0) return [options.findIndex((a) => a.kind === 'battle')];
      return [options.findIndex((a) => a.kind === 'end')];
    }

    scoreMain(d, a, canFight) {
      const me = this.p;
      const foe = d.opp(me);
      const { card } = a;
      const foeMax = this.maxAtk(d, foe);
      const attackable = d.creatures(foe);
      switch (a.kind) {
        case 'summon': {
          const atk = card.def.atk;
          let s;
          if (a.need) {
            const cheap = d.creatures(me).map((c) => this.worth(d, c)).sort((x, y) => x - y).slice(0, a.need);
            const cost = sum(cheap, (x) => x);
            s = 14 + atk - cost * (a.need === 2 ? 0.55 : 0.75);
            if (atk <= foeMax && card.def.id !== 'kohlenkoenigin') s -= 10;
            if (foeMax >= Math.max(0, ...cheap)) s += 5;
            return s > 12 ? 40 + s : 0;
          }
          const wins = canFight && attackable.some((t) => t.faceUp && this.attackValue(d, { ...card, zone: 'hand', mods: [] }, t) > 0);
          if (this.flipCard(card.def)) return 0;
          if (atk < 12 && foeMax > atk) return 0;
          s = 22 + atk * 0.5;
          if (wins || (canFight && !attackable.length)) s += 12;
          else if (foeMax > atk && !(card.def.id === 'funkenschmied')) return card.def.guard >= atk ? 0 : 6;
          if (card.def.id === 'dochtwicht' && d.players[me].hand.some((c) => c.def.clan === 'glut' && c.def.level <= 2)) s += 6;
          if (card.def.id === 'wurzelhirte' && d.players[me].grave.some((c) => c.def.clan === 'moos' && c.def.level <= 3)) s += 6;
          return s;
        }
        case 'setCreature':
          if (a.need) return card.def.wall && foeMax >= 17 && d.creatures(me).some((c) => this.worth(d, c) < 14) ? 30 : 0;
          return 12 + card.def.guard * 0.5 + (this.flipCard(card.def) ? 9 : 0) - (card.def.atk > 14 ? 4 : 0);
        case 'setBack': {
          if (canFight && this.bestAttack(d) > 0 && card.def.type === 'spell') return 0;
          if (d.backs(me).length >= 4) return 0;
          if (card.def.type === 'trap') return 9;
          return card.def.id === 'nachgluehen' ? 3 : 0;
        }
        case 'flip': {
          const id = card.def.id;
          if (id === 'klecksotter') return d.openCreatures(foe).length ? 26 : 0;
          if (id === 'registerkraehe') return 25;
          if (id === 'siegelkroete') return d.backs(foe).some((c) => !c.faceUp) ? 18 : 0;
          return card.def.atk >= 14 && card.def.atk > foeMax ? 15 : 0;
        }
        case 'turn': {
          const atk = d.atk(card);
          const g = d.guard(card);
          if (a.to === 'atk') {
            if (!canFight || card.def.wall) return 0;
            const val = Math.max(...d.attackTargets(me).map((t) => this.attackValue(d, card, t)));
            return val > 5 && (atk >= foeMax || !attackable.length) ? 16 : 0;
          }
          if (canFight && Math.max(...d.attackTargets(me).map((t) => this.attackValue(d, card, t))) > 0) return 0;
          return foeMax > atk && (g > atk - 6 || d.players[me].life < 30) ? 8 : card.def.wall && attackable.length ? 8 : 0;
        }
        case 'activate': return this.scoreEffect(d, card, a.eff, canFight);
        default: return 0;
      }
    }

    flipCard(def) { return (def.effects || []).some((e) => e.on === 'flipped') || def.id === 'randnotiz' || def.id === 'sporenkind'; }

    scoreEffect(d, card, eff, canFight) {
      const me = this.p;
      const foe = d.opp(me);
      const pl = d.players[me];
      const foes = d.openCreatures(foe);
      const mine = d.creatures(me);
      const topFoe = Math.max(0, ...foes.map((c) => this.worth(d, c)));
      switch (card.def.id) {
        case 'abschrift': return 60;
        case 'karteikasten': return 45;
        case 'leim': {
          const gain = Math.max(...pl.fusion.map((f) => Math.max(-99, ...d.fusionCombos(me, f).map((c) => f.def.atk + 6 - sum(c, (m) => (m.zone === 'field' ? this.worth(d, m) * 0.5 : this.handWorth(d, m) * 0.35))))));
          return gain > 8 ? 34 + gain : 0;
        }
        case 'scherenschlag': return topFoe >= 17 && pl.life > 12 ? 30 + topFoe : 0;
        case 'kehraus': {
          const lose = sum(mine.filter((c) => c.pos === 'atk'), (c) => this.worth(d, c));
          const win = sum(d.creatures(foe).filter((c) => c.pos === 'atk'), (c) => this.worth(d, c));
          return win - lose >= 22 ? 70 + win - lose : 0;
        }
        case 'briefoeffner': return canFight && this.bestAttack(d) > 10 ? 38 : 0;
        case 'nachgluehen': {
          if (!canFight || d.turn < 2) return 0;
          const now = this.bestAttack(d);
          const then = Math.max(0, ...d.openCreatures(me).filter((c) => d.canAttack(c)).flatMap((c) => d.attackTargets(me).map((t) => this.attackValue(d, c, t, 7))));
          return then >= 1000 && now < 1000 ? 90 : now <= 0 && then > 18 ? 15 : 0;
        }
        case 'wiedervorlage': return 20 + Math.max(...pl.grave.filter((c) => c.def.type === 'creature' && c.def.level <= 4).map((c) => this.worth(d, c))) * 0.4;
        case 'wachssiegel': return Math.max(0, ...d.openCreatures(me).map((c) => d.atk(c))) >= 14 ? 21 : 0;
        case 'loeschblatt': return pl.hand.length >= 4 || pl.life < 20 ? 28 : 0;
        case 'stillepost': return pl.hand.length <= 2 && d.players[foe].hand.length >= pl.hand.length ? 11 : 0;
        case 'moorkalender': return 24;
        case 'funkenregen': return d.players[foe].life <= 8 ? 200 : 13;
        case 'borgschein': {
          if (!canFight || !foes.length) return 0;
          const rest = d.creatures(foe).length - 1;
          return topFoe >= 17 && (rest > 0 || mine.some((c) => d.canAttack(c)) || !pl.summoned) ? 32 + topFoe * 0.3 : 0;
        }
        case 'zehrfeuer': return 0;
        case 'funkenschmied': {
          const reach = foes.filter((c) => d.atk(c) <= d.atk(card));
          const cost = Math.min(...pl.hand.map((c) => this.handWorth(d, c)));
          return Math.max(0, ...reach.map((c) => this.worth(d, c))) > cost + 2 ? 27 : 0;
        }
        case 'kalligraph': return d.openCreatures(me).some((c) => c !== card && (c.def.effects || []).some((e) => e.on === 'flipped')) ? 24 : 0;
        case 'moorlaterne': return foes.some((c) => c.def.type !== 'fusion' && c.pos === 'atk') ? 28 : 0;
        case 'kranichpilger': return canFight && this.shiftTarget(d, foes) ? 26 : 0;
        case 'kompostdrossel': {
          if (!canFight) return 0;
          const then = Math.max(0, ...d.openCreatures(me).filter((c) => d.canAttack(c)).flatMap((c) => d.attackTargets(me).map((t) => this.attackValue(d, c, t, 6))));
          return (then >= 1000 && this.bestAttack(d) < 1000) || (this.bestAttack(d) <= 0 && then > 18) ? 17 : 0;
        }
        case 'schuldschein': return 0; // wird gelegt und als Reaktion genutzt
        default: return 0;
      }
    }

    /** Gegnerwesen, das nach einem Positionswechsel schlagbar würde. */
    shiftTarget(d, foes) {
      const power = Math.max(0, ...d.openCreatures(this.p).filter((c) => d.canAttack(c)).map((c) => d.atk(c)));
      return best(foes.filter((c) => {
        const now = c.pos === 'atk' ? d.atk(c) : d.guard(c);
        const then = c.pos === 'atk' ? d.guard(c) : d.atk(c);
        return now >= power && then < power;
      }), (c) => this.worth(d, c));
    }

    // ───────── Kampf ─────────
    battle(d, { options }) {
      let top = -1;
      let topScore = 0;
      options.forEach((a, i) => {
        if (a.kind !== 'attack') return;
        // Schwächere Angreifer zuerst, wenn sie das Ziel ebenso schlagen
        const s = this.attackValue(d, a.card, a.target) - (a.target ? d.atk(a.card) * 0.05 : 0);
        if (s > topScore) { top = i; topScore = s; }
      });
      if (top >= 0) return [top];
      const i = options.findIndex((a) => a.kind === 'main2' || a.kind === 'stop');
      return [i];
    }

    // ───────── Reaktionen ─────────
    respond(d, req) {
      let top = -1;
      let topScore = 0;
      req.options.forEach((a, i) => {
        const s = this.scoreReaction(d, a.card, req);
        if (s > topScore) { top = i; topScore = s; }
      });
      return top >= 0 ? [top] : [];
    }

    scoreReaction(d, card, { window, chain }) {
      const me = this.p;
      const foe = d.opp(me);
      const pl = d.players[me];
      const attack = window.find((e) => e.type === 'attack' && e.player === foe);
      const answered = chain.some((l) => l.player === me);
      const topLink = chain[chain.length - 1];
      let hurt = 0; // Verlust, wenn der Angriff durchkommt
      if (attack) {
        const a = d.atk(attack.card);
        const t = attack.target;
        if (!t) hurt = a;
        else if (t.pos === 'atk') hurt = a >= d.atk(t) ? this.worth(d, t) + a - d.atk(t) : 0;
        else hurt = a > d.guard(t) ? this.worth(d, t) * 0.8 : 0;
      }
      switch (card.def.id) {
        case 'knickfalle': return !answered && (hurt > 6 && this.worth(d, attack.card) >= 13 || hurt >= pl.life) ? 40 : 0;
        case 'tintenregen': return !answered && (hurt >= pl.life || (hurt > 10 && this.threat(d) >= 25)) ? 30 : 0;
        case 'eselsohr': return !answered && attack && attack.target && hurt > 8 ? 15 : 0;
        case 'stolperdraht': return 25;
        case 'nachruf': return 20;
        case 'zehrfeuer': return d.active !== me || d.players[foe].hand.length > pl.hand.length ? 10 : 0;
        case 'einspruch': return topLink && ['scherenschlag', 'kehraus', 'leim', 'borgschein', 'knickfalle', 'tintenregen', 'abschrift', 'einspruch'].includes(topLink.card.def.id) ? 30 : 0;
        case 'schuldschein': {
          if (answered || pl.life <= 14) return 0;
          const top = Math.max(0, ...d.openCreatures(foe).map((c) => this.worth(d, c)));
          return (attack && hurt > 12 && this.worth(d, attack.card) >= top) || top >= 24 ? 22 : 0;
        }
        case 'briefoeffner': return window.some((e) => e.type === 'phase' && e.phase === 'end') && !answered ? 5 : 0;
        case 'nachgluehen': {
          if (answered) return 0;
          const mine = window.find((e) => e.type === 'attack' && e.player === me);
          const f = attack || mine;
          if (!f || !f.target || !f.target.faceUp || f.target.pos !== 'atk') return 0;
          const gap = attack ? d.atk(f.card) - d.atk(f.target) : d.atk(f.target) - d.atk(f.card);
          return gap >= 0 && gap < 7 ? 20 : 0;
        }
        default: return 0;
      }
    }

    // ───────── Auswahl ─────────
    option(d, { purpose, card }) {
      if (purpose === 'position') {
        const strong = Math.max(this.maxAtk(d, d.opp(this.p)), 1);
        return [card.def.atk >= strong || card.def.pierce ? 0 : 1];
      }
      if (card.def.id === 'kohlenkoenigin') {
        const top = Math.max(0, ...d.openCreatures(d.opp(this.p)).map((c) => this.worth(d, c)));
        return [d.players[this.p].life > 9 && top >= 12 ? 0 : 1];
      }
      return [0];
    }

    pick(d, { options, min, max, purpose }) {
      const me = this.p;
      const mine = (c) => c.controller === me;
      const w = (c) => this.worth(d, c);
      const h = (c) => this.handWorth(d, c);
      const fight = d.battle;
      const score = {
        destroy: (c) => (mine(c) ? -100 : 0) + w(c) + (fight && fight.attacker === c ? 5 : 0),
        weaken: (c) => (mine(c) ? -100 : 0) + (c.zone === 'field' ? d.atk(c) + (c.pos === 'atk' ? 4 : 0) : 10),
        steal: w,
        shift: (c) => (c === this.shiftTarget(d, d.openCreatures(d.opp(me))) ? 100 : mine(c) ? -50 : 0),
        boost: (c) => {
          if (!mine(c)) return -100;
          if (fight && (fight.attacker === c || fight.target === c)) return 100;
          return d.atk(c) + (d.canAttack(c) ? 10 : 0);
        },
        reuse: (c) => ((c.def.effects || []).some((e) => e.on === 'flipped') ? 50 : 0) - w(c),
        gain: (c) => (c.zone === 'deck' ? this.handWorth(d, c) : w(c)),
        wall: (c) => c.def.guard,
        recycle: w,
        fusion: (c) => c.def.atk,
        material: (c) => -(c.zone === 'field' ? w(c) + (c.pos === 'atk' && d.atk(c) > 16 ? 4 : 0) - 2 : h(c)),
        tribute: (c) => -w(c) - (c.borrowed ? -60 : 0),
        discard: (c) => -h(c),
      }[purpose] || (() => 0);
      const order = options.map((c, i) => [score(c), i]).sort((a, b) => b[0] - a[0]);
      const n = ['destroy', 'gain', 'recycle', 'weaken'].includes(purpose) ? max : min;
      return order.slice(0, n).map((x) => x[1]);
    }
  }

  FF.Ai = Ai;
})(typeof globalThis !== 'undefined' ? globalThis : window);
