/* Falz & Fehde: Oberfläche. Zeichnet den Stand der Engine und beantwortet ihre Fragen. */
(function () {
  const { Duel, Ai, CARDS, CLANS, DECKS, RULES, artSvg, paperOf, sound } = window.FF;
  const SAVE_VERSION = 1; // erhöhen, wenn Karten oder Regeln alte Spielstände unbrauchbar machen
  const ME = 0;
  const FOE = 1;
  const $ = (id) => document.getElementById(id);
  const calm = matchMedia('(prefers-reduced-motion: reduce)');

  // ───────── Speicher (nur Komfort, darf fehlen) ─────────
  const store = {
    get(k, fallback) { try { return JSON.parse(localStorage.getItem('falz-' + k)) ?? fallback; } catch { return fallback; } },
    set(k, v) { try { localStorage.setItem('falz-' + k, JSON.stringify(v)); } catch { /* ohne Speicher weiter */ } },
    del(k) { try { localStorage.removeItem('falz-' + k); } catch { /* egal */ } },
  };
  const settings = { ask: 'auto', speed: 1, sfx: true, music: true, ...store.get('settings', {}) };
  const saveSettings = () => store.set('settings', settings);
  sound.on.sfx = settings.sfx;
  sound.on.music = settings.music;

  // ───────── Kartenansicht ─────────
  const KIND = { normal: '', schnell: 'Schnell', dauer: 'Dauer', anhang: 'Anhang', konter: 'Konter' };
  function kindText(def) {
    if (def.type === 'creature') return `${CLANS[def.clan].name}, Stufe ${def.level}`;
    if (def.type === 'fusion') return `${CLANS[def.clan].name}, Verschmelzung, Stufe ${def.level}`;
    const word = def.type === 'spell' ? 'Zauber' : 'Falle';
    return KIND[def.kind] ? `${word}, ${KIND[def.kind]}` : word;
  }
  const papers = (def) => Object.entries(paperOf(def)).map(([k, v]) => `--${k}:${v}`).join(';');
  const isBody = (def) => def.type === 'creature' || def.type === 'fusion';

  function miniCard(def, { band = true } = {}) {
    const foot = !band ? '' : isBody(def)
      ? `<div class="band"><span>${def.atk}</span><i>${def.guard}</i></div>`
      : `<div class="band word"><span lang="de">${def.name}</span></div>`;
    return `<div class="card" style="${papers(def)}"><div class="pic">${artSvg(def)}</div>${isBody(def) ? `<div class="lvl">${def.level}</div>` : ''}${foot}</div>`;
  }
  function backCard(p, peek) {
    const [a, b, c] = p === ME ? ['#e2553a', '#f58d6d', '#ffd9c6'] : ['#7d3b6c', '#a65c93', '#ecc9e2'];
    return `<div class="card back" style="--k1:${a}"><svg viewBox="0 0 50 70" preserveAspectRatio="none">` +
      `<path fill="${a}" d="M0 0h50v70H0z"/><path fill="${b}" d="M0 0L25 35 0 70zM50 0L25 35 50 70z"/><path fill="${c}" d="M25 14L39 35 25 56 11 35z"/><path fill="${a}" d="M25 14L39 35H11z" opacity=".55"/><path fill="${b}" d="M25 35L39 35 25 56z" opacity=".7"/></svg>` +
      `${peek ? `<div class="peek">${artSvg(peek)}</div>` : ''}</div>`;
  }
  function fullCard(def, extra = '') {
    const nums = isBody(def) ? `<div class="nums"><div>Kraft<b>${def.atk}</b></div><div>Schutz<b>${def.guard}</b></div></div>` : '';
    const mats = def.materials ? `<p class="kind">Material: ${def.materials.map((m) => CLANS[m].name).join(' + ')}</p>` : '';
    return `<article class="full ${isBody(def) ? '' : 'spellish'}" style="${papers(def)}"><div class="pic">${artSvg(def)}</div>` +
      `${isBody(def) ? `<div class="corner" title="Stufe">${def.level}</div>` : ''}<div class="body"><h3>${def.name}</h3><p class="kind">${kindText(def)}</p>${mats}` +
      `<p class="txt ${def.text ? '' : 'flavor'}">${def.text || def.flavor || ''}</p>${nums}${extra}</div></article>`;
  }

  // ───────── Zustand der Oberfläche ─────────
  let duel = null;
  let asking = null; // { req, resolve, chosen:Set, attacker }
  let showFor = null; // Karte im Detailfeld
  const nodes = new Map(); // uid -> Element
  let toastTimer = null;

  const wait = (ms) => new Promise((ok) => setTimeout(ok, ms * settings.speed));
  const owns = (card) => card.controller === ME;
  /** Darf der Mensch die Vorderseite sehen? */
  const known = (card) => card.faceUp || owns(card) || ['grave', 'banished'].includes(card.zone);

  // Spielfeldraster: 7 Spalten, außen Stapel, innen 5 Plätze
  const cells = {};
  function buildBoard() {
    for (const p of [ME, FOE]) {
      const grid = $('grid' + p);
      grid.textContent = '';
      const rows = p === ME ? ['field', 'back'] : ['back', 'field'];
      for (const row of rows) {
        const left = row === 'field' ? 'banished' : 'fusion';
        const right = row === 'field' ? 'grave' : 'deck';
        const order = [left, 0, 1, 2, 3, 4, right];
        if (p === FOE) order.reverse();
        for (const what of order) {
          const isPile = typeof what === 'string';
          const el = document.createElement(isPile ? 'button' : 'div');
          el.className = 'cell ' + (isPile ? 'pile' : 'slot');
          if (isPile) {
            el.addEventListener('click', () => openPile(p, what));
            cells[`${p}-${what}`] = el;
          } else cells[`${p}-${row}-${what}`] = el;
          grid.append(el);
        }
      }
    }
  }

  // ───────── Zeichnen ─────────
  function node(card) {
    let el = nodes.get(card.uid);
    if (!el) {
      el = document.createElement('button');
      el.className = 'k';
      el.addEventListener('click', (ev) => { ev.stopPropagation(); onCard(card, el); });
      el.addEventListener('pointerenter', (ev) => { if (ev.pointerType === 'mouse') showDetail(card); });
      el.addEventListener('focus', () => { if (el.matches(':focus-visible')) showDetail(card); });
      nodes.set(card.uid, el);
      el.fresh = true;
    }
    return el;
  }

  function paint(card, el) {
    const onField = card.zone === 'field';
    const open = known(card) && (card.faceUp || card.zone === 'hand' || card.zone === 'grave' || card.zone === 'banished');
    const face = open ? `o${card.def.id}${onField ? 'f' : ''}` : `b${card.controller}${owns(card) && (onField || card.zone === 'back') ? card.def.id : ''}`;
    const turned = el.face !== undefined && el.face !== face && !el.fresh;
    if (el.face !== face) {
      el.innerHTML = `<span class="spin">${open ? miniCard(card.def, { band: !onField }) : backCard(card.controller, owns(card) && card.zone !== 'hand' ? card.def : null)}</span>`;
      el.face = face;
      if (turned && !calm.matches) el.firstChild.animate([{ transform: 'scaleX(.05)' }, { transform: 'scaleX(1)' }], { duration: 240 * settings.speed, easing: 'ease-out' });
    }
    el.classList.toggle('def', onField && card.pos === 'def');
    const spin = el.firstChild;
    let badge = el.querySelector('.badge');
    if (onField && known(card)) {
      const cls = (now, base) => (now > base ? 'up' : now < base ? 'down' : '');
      const a = duel.atk(card);
      const g = duel.guard(card);
      const html = card.pos === 'atk'
        ? `<b class="${cls(a, card.def.atk)}">${a}</b> / ${g}` : `${a} / <b class="${cls(g, card.def.guard)}">${g}</b>`;
      if (!badge) { badge = document.createElement('span'); badge.className = 'badge'; spin.after(badge); }
      if (badge.html !== html) { badge.innerHTML = html; badge.html = html; }
    } else if (badge) badge.remove();
    const chainAt = duel.chain.findIndex((l) => l.card === card);
    let num = el.querySelector('.num');
    if (chainAt >= 0 && duel.chain.length > 1) {
      if (!num) { num = document.createElement('span'); num.className = 'num'; el.append(num); }
      num.textContent = chainAt + 1;
    } else if (num) num.remove();
    const pos = onField ? (card.pos === 'atk' ? ', Angriff' : ', Verteidigung') : '';
    el.setAttribute('aria-label', known(card) ? `${card.def.name}${isBody(card.def) ? `, Kraft ${duel.atk(card)}, Schutz ${duel.guard(card)}` : ''}${pos}${card.faceUp || card.zone === 'hand' ? '' : ', verdeckt'}` : 'Verdeckte Karte');
  }

  function pileCell(p, what) {
    const pl = duel.players[p];
    const list = pl[what];
    const el = cells[`${p}-${what}`];
    const label = { deck: 'Deck', grave: 'Ablage', banished: 'Verbannt', fusion: 'Fusion' }[what];
    const open = what === 'grave' || what === 'banished';
    if (!el.tag) {
      el.innerHTML = '<div class="holder"></div><span class="tag"></span>';
      el.tag = el.lastChild;
      el.holder = el.firstChild;
    }
    el.tag.textContent = `${label} ${list.length}`;
    el.hidden = false;
    el.style.visibility = what === 'banished' && !list.length ? 'hidden' : '';
    const top = open ? list[list.length - 1] : null;
    const want = top ? 'top' + top.uid : list.length ? 'back' : 'none';
    if (el.want !== want) {
      el.want = want;
      el.holder.textContent = '';
      if (top) el.holder.append(node(top));
      else if (list.length) el.holder.innerHTML = `<div class="stack">${backCard(p)}</div>`;
      else el.holder.innerHTML = '<div class="none"></div>';
    }
    return top;
  }

  const rectOf = (el) => el.getBoundingClientRect();

  /** Bringt die Anzeige auf den Stand der Engine und lässt Karten dorthin gleiten. */
  function sync() {
    if (!duel) return;
    const before = new Map();
    for (const [uid, el] of nodes) if (el.isConnected) before.set(uid, rectOf(el));
    const alive = new Set();
    for (const p of [ME, FOE]) {
      const pl = duel.players[p];
      for (const row of ['field', 'back']) {
        pl[row].forEach((card, i) => {
          const cell = cells[`${p}-${row}-${i}`];
          if (!card) { if (cell.firstChild) cell.textContent = ''; return; }
          const el = node(card);
          if (el.parentNode !== cell) cell.replaceChildren(el);
          alive.add(card.uid);
        });
      }
      const hand = $('hand' + p);
      pl.hand.forEach((card, i) => {
        const el = node(card);
        if (hand.children[i] !== el) hand.insertBefore(el, hand.children[i] || null);
        alive.add(card.uid);
      });
      while (hand.children.length > pl.hand.length) hand.lastChild.remove();
      for (const what of ['deck', 'grave', 'banished', 'fusion']) {
        const top = pileCell(p, what);
        if (top) alive.add(top.uid);
      }
      paintPlate(p);
    }
    squeezeHand();
    const all = [...duel.players[0].hand, ...duel.players[1].hand, ...duel.players.flatMap((pl) => [...pl.field, ...pl.back, ...pl.grave.slice(-1), ...pl.banished.slice(-1)])].filter(Boolean);
    for (const card of all) {
      const el = node(card);
      paint(card, el);
      if (!calm.matches) {
        const now = rectOf(el);
        let old = before.get(card.uid);
        if (!old && el.fresh && card.zone === 'hand') old = rectOf(cells[`${card.owner}-deck`]);
        if (!old && el.fresh && card.zone === 'field') old = rectOf(cells[`${card.owner}-${card.def.type === 'fusion' ? 'fusion' : 'deck'}`]);
        if (old && now.width && (Math.abs(old.left - now.left) > 2 || Math.abs(old.top - now.top) > 2)) {
          const dx = old.left + old.width / 2 - now.left - now.width / 2;
          const dy = old.top + old.height / 2 - now.top - now.height / 2;
          el.animate([{ transform: `translate(${dx}px,${dy}px) scale(${old.height / now.height || 1})`, zIndex: 9 }, { transform: 'none', zIndex: 9 }],
            { duration: 300 * settings.speed, easing: 'cubic-bezier(.3,.8,.3,1)' });
        }
      }
      el.fresh = false;
    }
    for (const [uid, el] of nodes) if (!alive.has(uid)) { el.remove(); nodes.delete(uid); }
    paintStrip();
    mark();
  }

  function squeezeHand() {
    const hand = $('hand0');
    const n = duel.players[ME].hand.length;
    if (!n) return;
    const w = hand.children[0].offsetHeight * 5 / 7 + 4;
    const over = n * w - (hand.clientWidth - 12);
    hand.style.setProperty('--squeeze', over > 0 && n > 1 ? `${over / n}px` : '0px');
  }

  function paintPlate(p) {
    const pl = duel.players[p];
    const el = $('plate' + p);
    el.innerHTML = `<span class="who">${p === ME ? 'Du' : 'Gegner'}</span><span class="life">${pl.life}</span><small>Leben</small><span class="bar"><i style="width:${Math.min(100, (100 * pl.life) / RULES.life)}%"></i></span>`;
    el.setAttribute('aria-label', `${p === ME ? 'Du' : 'Gegner'}: ${pl.life} Leben, ${pl.hand.length} Handkarten`);
  }

  function showDetail(card) {
    if (!duel) return;
    showFor = card;
    const box = $('detail');
    if (!known(card)) {
      box.innerHTML = '<p class="hint">Verdeckte Karte des Gegners.</p>';
      return;
    }
    let now = '';
    if (card.zone === 'field') {
      const notes = [];
      if (duel.atk(card) !== card.def.atk || duel.guard(card) !== card.def.guard) notes.push(`Zurzeit ${duel.atk(card)} / ${duel.guard(card)}.`);
      const eq = duel.equipsOf(card);
      if (eq.length) notes.push(`Angeheftet: ${eq.map((e) => e.def.name).join(', ')}.`);
      if (card.lock >= duel.turn) notes.push('Position gesperrt.');
      if (!card.faceUp) notes.push('Liegt verdeckt. Nur du siehst diese Karte.');
      if (notes.length) now = `<p class="now">${notes.join(' ')}</p>`;
    } else if (card.zone === 'back' && !card.faceUp) now = '<p class="now">Liegt verdeckt. Nur du siehst diese Karte.</p>';
    box.innerHTML = fullCard(card.def, now);
  }
  function detailHint() {
    $('detail').innerHTML = '<p class="hint">Zeige auf eine Karte, um sie hier zu lesen. Leuchtet eine Karte gelb, kannst du gerade etwas mit ihr tun.</p>';
  }

  // ───────── Leiste in der Mitte: Phasen, Fragen, Knöpfe ─────────
  const PHASES = [['draw', 'Ziehen'], ['standby', 'Auftakt'], ['main1', 'Aufbau'], ['battle', 'Kampf'], ['main2', 'Nachbau'], ['end', 'Ende']];
  function paintStrip() {
    const strip = $('strip');
    strip.textContent = '';
    strip.classList.toggle('asking', !!asking && !['main', 'battle'].includes(asking.req.type));
    const say = (text) => {
      const el = document.createElement('p');
      el.className = 'ask';
      el.textContent = text;
      strip.append(el);
    };
    const button = (label, fn, kind = '') => {
      const el = document.createElement('button');
      el.className = 'btn ' + kind;
      el.textContent = label;
      el.addEventListener('click', (ev) => { ev.stopPropagation(); fn(el); });
      strip.append(el);
      return el;
    };
    const phases = () => {
      const ul = document.createElement('ul');
      ul.className = 'phases ' + (duel.active === ME ? 'me' : 'foe');
      ul.innerHTML = PHASES.map(([id, name]) => `<li class="${id === duel.phase ? 'on' : ''}">${name}</li>`).join('');
      strip.append(ul);
    };
    if (!asking) { phases(); return; }
    const { req } = asking;
    if (req.type === 'main') {
      phases();
      const find = (kind) => req.options.findIndex((o) => o.kind === kind);
      if (find('battle') >= 0) button('Kampf', () => reply([find('battle')]), 'primary');
      button('Zug beenden', () => reply([find('end')]), 'plain');
    } else if (req.type === 'battle') {
      if (asking.attacker) {
        const direct = attackIndex(asking.attacker, null);
        say(direct >= 0 ? `${asking.attacker.def.name}: Der Weg ist frei.` : `${asking.attacker.def.name}: Wähle ein Ziel.`);
        if (direct >= 0) button('Direkt angreifen', () => reply([direct]), 'primary');
        if (!req.again) button('Zurück', () => { asking.attacker = null; paintStrip(); mark(); }, 'plain');
      } else phases();
      const find = (kind) => req.options.findIndex((o) => o.kind === kind);
      if (find('stop') >= 0) button('Nicht angreifen', () => reply([find('stop')]), 'plain');
      if (!asking.attacker) {
        if (find('main2') >= 0) button('Nachbau', () => reply([find('main2')]), 'plain');
        if (find('end') >= 0) button('Zug beenden', () => reply([find('end')]), 'plain');
      }
    } else if (req.type === 'respond') {
      say(respondText(req));
      const labels = req.options.map((o, i) => ({ o, i }));
      if (labels.length <= 3) labels.forEach(({ o, i }) => button(o.card.def.name, () => reply([i]), 'primary'));
      button('Nicht reagieren', () => reply([]), 'plain');
    } else if (req.type === 'pick') {
      say(req.prompt + (req.max > 1 ? ` (${asking.chosen.size}/${req.max})` : ''));
      if (asking.tray) button('Auswahl öffnen', () => openTray(), 'primary');
      else if (req.max > 1 && asking.chosen.size >= req.min) button('Bestätigen', () => reply([...asking.chosen]), 'primary');
      if (req.cancel) button('Abbrechen', () => reply([]), 'plain');
    } else if (req.type === 'option') {
      say(req.prompt);
      req.options.forEach((label, i) => button(label, () => reply([i]), i === 0 ? 'primary' : 'plain'));
    }
  }

  function respondText({ window: win, chain }) {
    const top = chain[chain.length - 1];
    if (top) return `${top.player === ME ? 'Du aktivierst' : 'Der Gegner aktiviert'} ${top.card.def.name}. Reagieren?`;
    const has = (t) => win.find((e) => e.type === t);
    const atk = has('attack');
    if (atk) return `${atk.card.def.name} (${duel.atk(atk.card)}) greift ${atk.target ? (known(atk.target) ? atk.target.def.name : 'ein verdecktes Wesen') : atk.player === ME ? 'direkt' : 'dich direkt'} an. Reagieren?`;
    const sum = has('summoned');
    if (sum) return `${sum.player === ME ? 'Du beschwörst' : 'Der Gegner beschwört'} ${sum.card.def.name}. Reagieren?`;
    const gone = has('destroyed');
    if (gone) return `${gone.card.def.name} wurde zerstört. Reagieren?`;
    const ph = has('phase');
    if (ph) return ph.phase === 'end' ? 'Der Zug endet. Vorher noch etwas aktivieren?' : 'Der Kampf beginnt. Vorher etwas aktivieren?';
    return 'Möchtest du reagieren?';
  }

  // ───────── Fragen der Engine beantworten ─────────
  const attackIndex = (card, target) => asking.req.options.findIndex((o) => o.kind === 'attack' && o.card === card && o.target === target);

  const human = {
    answer(d, req) {
      if (req.type === 'respond' && !worthAsking(req)) return Promise.resolve([]);
      return new Promise((resolve) => {
        asking = { req, resolve, chosen: new Set(), attacker: null, tray: false };
        if (req.type === 'battle' && req.again) asking.attacker = req.options[0].card;
        if (req.type === 'pick') {
          asking.tray = !req.options.every((c) => c.zone === 'field' || c.zone === 'back' || (c.zone === 'hand' && owns(c)));
        }
        sync();
        if (req.card) showDetail(req.card);
        if (asking.tray) openTray();
      });
    },
  };

  /** Einstellung "Nachfragen": nur dann unterbrechen, wenn es sich lohnt. */
  function worthAsking({ options, window: win, chain }) {
    if (settings.ask === 'never') return false;
    if (settings.ask === 'always') return true;
    if (options.some((o) => o.eff.react)) return true;
    const top = chain[chain.length - 1];
    if (top) return top.player === FOE;
    return win.some((e) => (e.type === 'attack' && e.player === FOE) || (e.type === 'summoned' && e.player === FOE) ||
      (e.type === 'phase' && e.phase === 'end' && duel.active === FOE));
  }

  function reply(answer) {
    if (!asking) return;
    const { resolve } = asking;
    asking = null;
    closePopover();
    if ($('dialog').open) $('dialog').close();
    $('detail').classList.remove('open');
    resolve(answer);
    paintStrip();
    mark();
  }

  /** Hebt hervor, was anklickbar ist. */
  function mark() {
    const can = new Set();
    const target = new Set();
    const chosen = new Set();
    let plate = false;
    if (asking) {
      const { req } = asking;
      if (req.type === 'main' || req.type === 'respond') req.options.forEach((o) => o.card && can.add(o.card.uid));
      if (req.type === 'battle') {
        if (asking.attacker) {
          chosen.add(asking.attacker.uid);
          req.options.forEach((o) => { if (o.kind === 'attack' && o.card === asking.attacker) { if (o.target) target.add(o.target.uid); else plate = true; } });
        } else req.options.forEach((o) => o.kind === 'attack' && can.add(o.card.uid));
      }
      if (req.type === 'pick' && !asking.tray) {
        req.options.forEach((c, i) => (asking.chosen.has(i) ? chosen : target).add(c.uid));
      }
    }
    for (const [uid, el] of nodes) {
      el.classList.toggle('can', can.has(uid));
      el.classList.toggle('target', target.has(uid));
      el.classList.toggle('chosen', chosen.has(uid));
    }
    $('plate1').classList.toggle('target', plate);
    const graveHas = asking && (asking.req.type === 'main' || asking.req.type === 'respond') && asking.req.options.some((o) => o.card && o.card.zone === 'grave');
    cells['0-grave'].classList.toggle('can', !!graveHas);
  }

  const ACTION = {
    summon: (o) => (o.need ? `Beschwören (${o.need} Opfer)` : 'Beschwören'),
    setCreature: (o) => (o.need ? `Verdeckt legen (${o.need} Opfer)` : 'Verdeckt legen'),
    setBack: () => 'Verdeckt legen',
    flip: () => 'Aufdecken',
    turn: (o) => (o.to === 'atk' ? 'In Angriff drehen' : 'In Verteidigung drehen'),
    activate: (o) => o.eff.label || 'Aktivieren',
  };

  function onCard(card, el) {
    if (['grave', 'banished'].includes(card.zone)) { openPile(card.owner, card.zone); return; }
    showDetail(card);
    closePopover();
    if (!asking) { openSheet(); return; }
    const { req } = asking;
    if (req.type === 'main' || req.type === 'respond') {
      const acts = req.options.map((o, i) => ({ o, i })).filter(({ o }) => o.card === card);
      if (acts.length) { openPopover(el, acts); openSheet(); } else openSheet();
    } else if (req.type === 'battle') {
      if (asking.attacker) {
        const i = attackIndex(asking.attacker, card);
        if (i >= 0) { reply([i]); return; }
      }
      if (!req.again && req.options.some((o) => o.kind === 'attack' && o.card === card)) {
        asking.attacker = asking.attacker === card ? null : card;
        paintStrip();
        mark();
      } else openSheet();
    } else if (req.type === 'pick' && !asking.tray) {
      const i = req.options.indexOf(card);
      if (i >= 0) choose(i); else openSheet();
    } else openSheet();
  }

  function choose(i) {
    const { req, chosen } = asking;
    if (req.max === 1) { reply([i]); return; }
    if (chosen.has(i)) chosen.delete(i);
    else if (chosen.size < req.max) chosen.add(i);
    if (req.min === req.max && chosen.size === req.max && !asking.tray) { reply([...chosen]); return; }
    paintStrip();
    mark();
  }

  // Auf schmalen Geräten erscheint das Detailfeld als Blatt von unten.
  function openSheet() { $('detail').classList.add('open'); }

  function openPopover(el, acts) {
    const box = $('popover');
    box.textContent = '';
    for (const { o, i } of acts) {
      const b = document.createElement('button');
      b.className = 'btn small' + (o.kind === 'activate' || o.kind === 'summon' ? ' primary' : '');
      b.textContent = (ACTION[o.kind] || (() => 'Aktivieren'))(o);
      b.addEventListener('click', (ev) => { ev.stopPropagation(); reply([i]); });
      box.append(b);
    }
    box.hidden = false;
    const r = rectOf(el);
    const w = box.offsetWidth;
    const h = box.offsetHeight;
    box.style.left = `${Math.max(6, Math.min(innerWidth - w - 6, r.left + r.width / 2 - w / 2))}px`;
    const above = r.top - h - 8;
    box.style.top = `${above > 6 ? above : Math.min(innerHeight - h - 6, r.bottom + 8)}px`;
    if (el.matches(':focus-visible')) box.firstChild.focus();
  }
  function closePopover() { $('popover').hidden = true; }

  // ───────── Dialoge ─────────
  function dialog(html, { slim = false, onClose } = {}) {
    const d = $('dialog');
    if (d.open) d.close();
    d.className = slim ? 'slim' : '';
    d.innerHTML = `<div class="dlg">${html}</div>`;
    d.onclose = () => { if (onClose) onClose(); };
    d.querySelectorAll('[data-close]').forEach((b) => b.addEventListener('click', () => d.close()));
    d.showModal();
    d.scrollTop = 0;
    return d;
  }
  const head = (title, close = 'Schließen') => `<div class="dlg-head"><h2>${title}</h2><button class="btn small plain" data-close>${close}</button></div>`;

  /** Kartenraster mit Leseansicht. onPick(i) macht die Karten wählbar. */
  function cardGrid(root, defs, { onPick, chosen } = {}) {
    const grid = root.querySelector('.cards');
    const look = root.querySelector('.look');
    grid.innerHTML = defs.map((def, i) => `<button data-i="${i}" ${onPick ? 'aria-pressed="false"' : ''}>${miniCard(def)}${def.name}</button>`).join('');
    const show = (i) => { if (look) look.innerHTML = fullCard(defs[i]); };
    if (defs.length) show(0);
    grid.querySelectorAll('button').forEach((b) => {
      const i = Number(b.dataset.i);
      b.addEventListener('pointerenter', () => show(i));
      b.addEventListener('focus', () => show(i));
      b.addEventListener('click', () => {
        show(i);
        if (onPick) {
          onPick(i);
          grid.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', chosen().has(Number(x.dataset.i))));
        } else if (getComputedStyle(look).display === 'none') {
          peekCard(defs[i]);
        }
      });
    });
  }

  let reopen = null;
  function peekCard(def) {
    const again = reopen;
    dialog(`${head('Karte', 'Zurück')}${fullCard(def)}`, { slim: true, onClose: () => again && setTimeout(again) });
  }

  function openTray() {
    const { req } = asking;
    const many = req.max > 1;
    const mine = asking;
    const d = dialog(`<div class="dlg-head"><h2>${req.prompt}</h2><button class="btn small plain" data-close>Feld ansehen</button></div><div class="split"><div class="cards"></div><div class="look"></div></div><div class="stackbtn"><button class="btn primary" id="tray-ok">Auswählen</button></div>`);
    const ok = d.querySelector('#tray-ok');
    const refresh = () => {
      ok.disabled = mine.chosen.size < Math.max(1, req.min);
      ok.style.opacity = ok.disabled ? 0.45 : 1;
      const names = [...mine.chosen].map((i) => req.options[i].def.name);
      ok.textContent = names.length ? `${names.join(', ')} auswählen` : 'Wähle eine Karte';
    };
    cardGrid(d, req.options.map((c) => c.def), {
      chosen: () => mine.chosen,
      onPick: (i) => {
        if (!many) mine.chosen.clear();
        if (mine.chosen.has(i)) mine.chosen.delete(i);
        else if (mine.chosen.size < req.max) mine.chosen.add(i);
        refresh();
      },
    });
    ok.addEventListener('click', () => { if (asking === mine) reply([...mine.chosen]); });
    if (req.options.length === 1 && req.min === 1) d.querySelector('.cards button').click();
    refresh();
  }

  function openPile(p, what) {
    if (!duel || (asking && asking.tray)) return;
    if (what === 'deck' || (what === 'fusion' && p === FOE)) return;
    const list = duel.players[p][what].slice().reverse();
    const name = { grave: 'Ablage', banished: 'Verbannte Karten', fusion: 'Fusionsstapel' }[what];
    if (!list.length) return;
    reopen = () => openPile(p, what);
    const acts = asking && (asking.req.type === 'main' || asking.req.type === 'respond')
      ? asking.req.options.map((o, i) => ({ o, i })).filter(({ o }) => o.card && o.card.zone === what && o.card.owner === p) : [];
    const d = dialog(`${head(`${p === ME ? 'Deine' : 'Gegner:'} ${name}`.replace('Deine Fusionsstapel', 'Dein Fusionsstapel'))}${acts.map(({ o, i }) => `<button class="btn primary small" data-act="${i}">${o.card.def.name}: ${ACTION.activate(o)}</button> `).join('')}<div class="split"${acts.length ? ' style="margin-top:14px"' : ''}><div class="cards"></div><div class="look"></div></div>`);
    d.querySelectorAll('[data-act]').forEach((b) => b.addEventListener('click', () => reply([Number(b.dataset.act)])));
    cardGrid(d, list.map((c) => c.def));
  }

  function openGallery() {
    reopen = openGallery;
    const order = Object.values(CARDS);
    const d = dialog(`${head('Alle Karten')}<div class="split"><div class="cards"></div><div class="look"></div></div>`);
    cardGrid(d, order);
  }

  function openRules() {
    dialog(`${head('So wird gespielt')}
      <p>Beide Spieler beginnen mit ${RULES.life} Leben und ${RULES.hand} Karten. Wer kein Leben mehr hat oder keine Karte mehr ziehen kann, verliert.</p>
      <h3>Dein Zug</h3>
      <dl><dt>Ziehen</dt><dd>Du ziehst 1 Karte.</dd>
      <dt>Auftakt</dt><dd>Dauerkarten wie der Moorkalender wirken.</dd>
      <dt>Aufbau</dt><dd>Lege 1 Wesen, offen oder verdeckt. Dazu beliebig viele Zauber und Fallen.</dd>
      <dt>Kampf</dt><dd>Jedes Wesen in Angriffsposition darf einmal angreifen. Im allerersten Zug des Duells gibt es keinen Kampf.</dd>
      <dt>Nachbau</dt><dd>Wie Aufbau, falls du noch kein Wesen gelegt hast oder Karten verdecken willst.</dd>
      <dt>Ende</dt><dd>Hast du mehr als ${RULES.handLimit} Handkarten, legst du den Rest ab.</dd></dl>
      <h3>Wesen</h3>
      <p>Die Zahl in der Ecke ist die Stufe. Bis Stufe 4 kommt ein Wesen einfach so aufs Feld, für Stufe 5 und 6 opferst du 1 eigenes Wesen, ab Stufe 7 sind es 2. Unten stehen Kraft und Schutz.</p>
      <p>Ein Wesen liegt aufrecht im Angriff oder quer in Verteidigung. Einmal pro Zug darfst du es drehen, aber nicht in dem Zug, in dem es gelegt wurde. Verdeckte Wesen liegen immer in Verteidigung. Viele haben einen Effekt, der beim Aufdecken wirkt, auch wenn der Gegner sie durch einen Angriff aufdeckt.</p>
      <h3>Kampf</h3>
      <dl><dt>Kraft gegen Kraft</dt><dd>Das schwächere Wesen wird zerstört, sein Besitzer verliert die Differenz an Leben. Bei Gleichstand gehen beide.</dd>
      <dt>Kraft gegen Schutz</dt><dd>Ist die Kraft höher, wird der Verteidiger zerstört, ohne Schaden. Ist sie niedriger, verliert der Angreifer die Differenz.</dd>
      <dt>Freies Feld</dt><dd>Hat der Gegner keine Wesen, trifft die volle Kraft sein Leben.</dd></dl>
      <h3>Zauber, Fallen und die Kette</h3>
      <p>Zauber spielst du aus der Hand. Fallen legst du zuerst verdeckt und kannst sie frühestens im nächsten Zug auslösen. Schnellzauber gehen aus der Hand in deinem Zug, oder verdeckt gelegt auch im Zug des Gegners.</p>
      <p>Auf fast alles darf der andere reagieren, und darauf wieder du. So entsteht eine Kette. Sie wird rückwärts abgewickelt: Was zuletzt kam, wirkt zuerst. Auf eine Konterfalle kann nur eine weitere Konterfalle antworten.</p>
      <h3>Verschmelzung</h3>
      <p>„Leim und Nadel“ macht aus Wesen in deiner Hand oder auf deinem Feld ein neues aus dem Fusionsstapel. Welche Völker du dafür brauchst, steht auf der Karte.</p>`);
  }

  function openMenu() {
    const opt = (v, label, cur) => `<option value="${v}" ${String(v) === String(cur) ? 'selected' : ''}>${label}</option>`;
    const d = dialog(`${head('Menü')}
      <div class="set"><label for="s-ask">Bei Reaktionen nachfragen</label><select id="s-ask">${opt('auto', 'Wenn es zählt', settings.ask)}${opt('always', 'Immer', settings.ask)}${opt('never', 'Nie', settings.ask)}</select></div>
      <div class="set"><label for="s-speed">Tempo</label><select id="s-speed">${opt(1.4, 'Ruhig', settings.speed)}${opt(1, 'Normal', settings.speed)}${opt(0.45, 'Schnell', settings.speed)}</select></div>
      <div class="set"><label for="s-sfx">Geräusche</label><select id="s-sfx">${opt(true, 'An', settings.sfx)}${opt(false, 'Aus', settings.sfx)}</select></div>
      <div class="set"><label for="s-music">Musik</label><select id="s-music">${opt(true, 'An', settings.music)}${opt(false, 'Aus', settings.music)}</select></div>
      <div class="stackbtn"><button class="btn plain" id="m-rules">Regeln</button><button class="btn plain" id="m-home">Zur Startseite (Duell bleibt gespeichert)</button><button class="btn primary" id="m-quit">Duell aufgeben</button></div>`,
    { slim: true, onClose: () => { if (asking && asking.tray) openTray(); } });
    const on = (id, fn) => d.querySelector(id).addEventListener('change', (e) => { fn(e.target.value); saveSettings(); });
    on('#s-ask', (v) => { settings.ask = v; });
    on('#s-speed', (v) => { settings.speed = Number(v); });
    on('#s-sfx', (v) => { settings.sfx = v === 'true'; sound.setSfx(settings.sfx); });
    on('#s-music', (v) => { settings.music = v === 'true'; sound.setMusic(settings.music); });
    d.querySelector('#m-rules').addEventListener('click', openRules);
    d.querySelector('#m-home').addEventListener('click', () => { d.onclose = null; d.close(); leave(); });
    const quit = d.querySelector('#m-quit');
    quit.addEventListener('click', () => {
      if (quit.dataset.sure) { d.onclose = null; d.close(); giveUp(); } else { quit.dataset.sure = '1'; quit.textContent = 'Wirklich aufgeben?'; }
    });
  }

  function openLog() {
    dialog(`${head('Verlauf')}<ol id="log-copy" style="list-style:none;padding:0;margin:0">${$('log').innerHTML}</ol>`, { slim: true });
  }

  // ───────── Verlauf und Effekte ─────────
  function log(text, cls = '') {
    const li = document.createElement('li');
    li.className = cls;
    li.textContent = text;
    const box = $('log');
    box.append(li);
    if (box.children.length > 250) box.firstChild.remove();
    box.scrollTop = box.scrollHeight;
  }

  const fx = () => $('fx');
  function centre(el) {
    const a = rectOf(el);
    const b = rectOf(fx());
    return { x: a.left - b.left + a.width / 2, y: a.top - b.top + a.height / 2, w: a.width, h: a.height, left: a.left - b.left, top: a.top - b.top };
  }
  async function float(el, text, cls) {
    const { x, y } = centre(el);
    const f = document.createElement('div');
    f.className = 'float ' + cls;
    f.textContent = text;
    f.style.left = x + 'px';
    f.style.top = y + 'px';
    fx().append(f);
    f.animate([{ opacity: 0, translate: '0 14px' }, { opacity: 1, translate: '0 0', offset: 0.2 }, { opacity: 1, offset: 0.7 }, { opacity: 0, translate: '0 -26px' }], { duration: 1100 * settings.speed, fill: 'forwards' }).finished.then(() => f.remove());
  }
  async function banner(text, color, ms = 720) {
    const b = document.createElement('div');
    b.className = 'banner';
    b.style.setProperty('--k1', color);
    b.textContent = text;
    fx().append(b);
    if (!calm.matches) b.animate([{ clipPath: 'inset(0 100% 0 0)' }, { clipPath: 'inset(0 0 0 0)', offset: 0.25 }, { clipPath: 'inset(0 0 0 0)', offset: 0.75 }, { clipPath: 'inset(0 0 0 100%)' }], { duration: ms * settings.speed, fill: 'forwards' });
    await wait(ms);
    b.remove();
  }
  async function showcase(def, text, ms) {
    const s = document.createElement('div');
    s.className = 'show';
    s.innerHTML = `<p></p>${fullCard(def)}`;
    s.firstChild.textContent = text;
    fx().append(s);
    if (!calm.matches) s.firstElementChild.nextSibling.animate([{ transform: 'scaleX(.05)' }, { transform: 'none' }], { duration: 200 * settings.speed, easing: 'ease-out' });
    await wait(ms);
    s.remove();
  }

  /** Zerstörte Karten werden in der Mitte durchgeschnitten. */
  async function cutCard(card) {
    const el = nodes.get(card.uid);
    if (!el || !el.isConnected) return;
    sound.play('cut');
    if (calm.matches) { await wait(150); return; }
    const box = centre(el);
    const cut = [['polygon(0 0,100% 0,100% 38%,0 62%)', -1], ['polygon(0 62%,100% 38%,100% 100%,0 100%)', 1]];
    const runs = cut.map(([clip, dir]) => {
      const h = document.createElement('div');
      h.className = 'half';
      Object.assign(h.style, { left: box.left + 'px', top: box.top + 'px', width: box.w + 'px', height: box.h + 'px', clipPath: clip, rotate: el.classList.contains('def') ? '90deg' : '0deg' });
      h.innerHTML = el.querySelector('.spin').innerHTML;
      fx().append(h);
      return h.animate([{ transform: 'none', opacity: 1 }, { transform: 'none', opacity: 1, offset: 0.2 }, { transform: `translate(${dir * 24}px,${20 + dir * 16}px) rotate(${dir * 17}deg)`, opacity: 0 }],
        { duration: 520 * settings.speed, easing: 'ease-in', fill: 'forwards' }).finished.then(() => h.remove());
    });
    el.style.visibility = 'hidden';
    await Promise.all(runs);
    nodes.delete(card.uid);
    el.remove();
  }

  const who = (p) => (p === ME ? 'Du' : 'Gegner');
  const cls = (p) => (p === ME ? 'me' : 'foe');
  const nameOf = (card) => (known(card) ? card.def.name : 'eine verdeckte Karte');

  // ───────── Ereignisse der Engine ─────────
  const ON = {
    async begin(e) { await banner(e.first === ME ? 'Du beginnst' : 'Der Gegner beginnt', '#123b3f', 1100); },
    async turn(e) {
      log(`Zug ${e.turn}, ${e.player === ME ? 'du' : 'Gegner'}`, 'turn');
      await banner(e.player === ME ? 'Dein Zug' : 'Gegnerischer Zug', e.player === ME ? '#c2402b' : '#7d3b6c');
    },
    async phase(e) { if (e.phase === 'battle') await banner('Kampf', e.player === ME ? '#c2402b' : '#7d3b6c', 560); else await wait(e.player === FOE ? 170 : 60); },
    async draw(e) {
      sound.play('draw');
      if (duel.turn) log(e.player === ME ? `Du ziehst ${e.card.def.name}.` : 'Gegner zieht eine Karte.', cls(e.player));
      await wait(duel.turn ? 260 : 110);
    },
    async summon(e) {
      const how = { normal: 'beschwört', tribute: 'opfert und beschwört', fusion: 'verschmilzt zu', special: 'beschwört' }[e.how];
      const own = { normal: 'beschwörst', tribute: 'opferst und beschwörst', fusion: 'verschmilzt zu', special: 'beschwörst' }[e.how];
      log(`${who(e.player)} ${e.player === ME ? own : how} ${e.card.def.name}.`, cls(e.player));
      sound.play(e.how === 'fusion' ? 'fuse' : 'place');
      if (e.how === 'fusion' || e.how === 'tribute' || (e.player === FOE && !seen.has(e.card.def.id))) await showcase(e.card.def, e.player === ME ? 'Du beschwörst' : 'Gegner beschwört', e.player === ME ? 800 : 1500);
      seen.add(e.card.def.id);
      await wait(320);
    },
    async set(e) {
      sound.play('place');
      log(e.player === ME ? `Du legst ${e.card.def.name} verdeckt.` : `Gegner legt ${e.card.zone === 'field' ? 'ein Wesen' : 'eine Karte'} verdeckt.`, cls(e.player));
      await wait(340);
    },
    async flip(e) { sound.play('fold'); log(`${e.card.def.name} wird aufgedeckt.`, cls(e.player)); showDetail(e.card); await wait(620); },
    async position(e) {
      sound.play('fold');
      log(e.down ? `${e.card.def.name} wird zugeklappt.` : `${e.card.def.name} geht in ${e.card.pos === 'atk' ? 'Angriff' : 'Verteidigung'}.`, cls(e.card.controller));
      await wait(360);
    },
    async activate(e) {
      const trap = e.card.def.type === 'trap';
      sound.play(trap ? 'trap' : 'spell');
      const aim = e.targets.length ? ` (Ziel: ${e.targets.map(nameOf).join(', ')})` : '';
      log(e.eff.on ? `${e.card.def.name} wirkt${aim}.` : `${e.player === ME ? 'Du nutzt' : 'Gegner nutzt'} ${e.card.def.name}${aim}.`, cls(e.player));
      e.targets.forEach((t) => nodes.get(t.uid)?.classList.add('target'));
      if (e.player === FOE) await showcase(e.card.def, e.link > 1 && !e.eff.on ? `Gegner reagiert (Kette ${e.link})` : e.eff.on ? 'Effekt des Gegners' : 'Gegner aktiviert', seen.has(e.card.def.id) ? 1100 : 1900);
      else { showDetail(e.card); await wait(420); }
      seen.add(e.card.def.id);
    },
    async resolve(e) { if (e.negated) { log(`${e.card.def.name} wurde aufgehoben.`); await wait(300); } else await wait(160); },
    async attack(e) {
      log(`${e.card.def.name} greift ${e.target ? nameOf(e.target) : 'direkt'} an.`, cls(e.player));
      const el = nodes.get(e.card.uid);
      el?.classList.add('chosen');
      if (e.target) nodes.get(e.target.uid)?.classList.add('target');
      await wait(420);
    },
    async clash(e) {
      const el = nodes.get(e.card.uid);
      const to = e.target ? nodes.get(e.target.uid) : $('plate' + (1 - e.card.controller));
      if (el && to && !calm.matches) {
        const a = centre(el);
        const b = centre(to);
        el.style.zIndex = 8;
        const run = el.animate([{ transform: 'none' }, { transform: `translate(${(a.x - b.x) * 0.08}px,${(a.y - b.y) * 0.12}px)`, offset: 0.35 }, { transform: `translate(${(b.x - a.x) * 0.82}px,${(b.y - a.y) * 0.82}px)`, offset: 0.62 }, { transform: 'none' }],
          { duration: 520 * settings.speed, easing: 'ease-in-out' });
        await wait(320);
        sound.play('hit');
        to.animate([{ translate: '0' }, { translate: '5px 3px' }, { translate: '-4px -2px' }, { translate: '0' }], { duration: 180 });
        await run.finished;
        el.style.zIndex = '';
      } else { sound.play('hit'); await wait(200); }
    },
    async attackStopped(e) { log(`Der Angriff von ${e.card.def.name} endet.`); await wait(200); },
    async saved(e) { log(`${e.card.def.name} übersteht den Kampf.`); await wait(200); },
    async destroy(e) { log(`${e.card.faceUp || owns(e.card) ? e.card.def.name : 'Eine verdeckte Karte'} wird zerstört.`, cls(e.controller)); await cutCard(e.card); },
    async damage(e) {
      if (!e.battle) sound.play('hit');
      log(`${e.player === ME ? 'Du verlierst' : 'Gegner verliert'} ${e.amount} Leben.`, cls(e.player));
      float($('plate' + e.player), `−${e.amount}`, 'minus');
      await wait(420);
    },
    async heal(e) {
      sound.play('heal');
      log(`${e.player === ME ? 'Du erhältst' : 'Gegner erhält'} ${e.amount} Leben.`, cls(e.player));
      float($('plate' + e.player), `+${e.amount}`, 'plus');
      await wait(420);
    },
    async move(e) {
      const p = e.card.owner;
      const open = known(e.card) || e.from === 'grave';
      const label = open ? e.card.def.name : 'Eine Karte';
      const where = { hand: 'geht auf die Hand', deck: 'geht ins Deck', grave: 'geht in die Ablage', banished: 'wird verbannt', fusion: 'geht in den Fusionsstapel' }[e.to];
      if (e.from !== 'back' || e.to !== 'grave') log(`${label} ${where}.`, cls(p));
      sound.play('draw');
      await wait(230);
    },
    async control(e) { log(`${e.card.def.name} wechselt zu ${e.player === ME ? 'dir' : 'deinem Gegner'}.`); sound.play('place'); await wait(380); },
    async over(e) { finishDuel(e.winner, e.reason); },
  };
  const seen = new Set();

  async function onEvent(d, e) {
    if (d !== duel) return;
    if (d.replaying) return;
    sync();
    if (showFor && showFor.zone === 'field') showDetail(showFor);
    if (ON[e.type]) await ON[e.type](e);
    if (d === duel && !d.stopped) sync();
  }

  // ───────── Duell starten und beenden ─────────
  function clearBoard() {
    nodes.clear();
    for (const k of Object.keys(cells)) delete cells[k];
    buildBoard();
    for (const id of ['hand0', 'hand1', 'log', 'fx', 'strip']) $(id).textContent = '';
    showFor = null;
    asking = null;
    detailHint();
  }

  async function startDuel(save) {
    stopDuel();
    const replay = save.answers || [];
    document.body.classList.add('playing');
    $('start').hidden = true;
    $('game').hidden = false;
    clearBoard();
    seen.clear();
    const d = new Duel({
      seed: save.seed, decks: [DECKS[save.mine], DECKS[save.foe]], agents: [human, new Ai(FOE)], replay,
      emit: (e) => onEvent(d, e),
    });
    d.meta = save;
    duel = d;
    // Der Zustand wird bei jeder eigenen Entscheidung gesichert.
    const ask = d.ask.bind(d);
    d.ask = async (p, req) => {
      const answer = await ask(p, req);
      if (p === ME && d === duel && !d.replaying) store.set('duel', { ...save, v: SAVE_VERSION, answers: d.answers });
      return answer;
    };
    store.set('duel', { ...save, v: SAVE_VERSION, answers: replay });
    try {
      await d.run();
    } catch (err) {
      console.error(err);
      if (d !== duel) return;
      const old = d.answers.length <= replay.length && replay.length > 0;
      store.del('duel');
      leave();
      dialog(`${head('Das Duell wurde abgebrochen')}<p>${old ? 'Der Spielstand stammt aus einer älteren Fassung des Spiels und lässt sich nicht fortsetzen.' : 'Im Spiel ist ein Fehler aufgetreten.'} Starte bitte ein neues Duell.</p>`, { slim: true });
    }
  }
  function stopDuel() {
    if (duel) {
      duel.stopped = true;
      const pending = asking;
      duel = null;
      asking = null;
      if (pending) pending.resolve([]);
    }
  }
  function leave() {
    stopDuel();
    closePopover();
    $('game').hidden = true;
    $('start').hidden = false;
    document.body.classList.remove('playing');
    paintStart();
  }
  function giveUp() {
    finishDuel(FOE, 'quit');
  }

  function finishDuel(winner, reason) {
    const meta = duel.meta;
    const turns = duel.turn;
    duel.stopped = true;
    asking = null;
    closePopover();
    paintStrip();
    mark();
    store.del('duel');
    const won = winner === ME;
    const rec = store.get('record', { won: 0, lost: 0 });
    rec[won ? 'won' : 'lost']++;
    store.set('record', rec);
    sound.play(won ? 'win' : 'lose');
    const why = {
      life: won ? 'Das Leben deines Gegners ist aufgebraucht.' : 'Dein Leben ist aufgebraucht.',
      deck: won ? 'Dein Gegner konnte keine Karte mehr ziehen.' : 'Du konntest keine Karte mehr ziehen.',
      quit: 'Du hast aufgegeben.',
    }[reason];
    const d = dialog(`<div class="result"><h2>${won ? 'Gewonnen' : 'Verloren'}</h2><p>${why} Das Duell dauerte ${turns} Züge. Der Gegner spielte ${DECKS[meta.foe].name}.</p>
      <div class="stackbtn"><button class="btn primary" id="r-again">Noch ein Duell</button><button class="btn plain" id="r-home">Zur Startseite</button></div></div>`, { slim: true });
    const go = (fn) => () => { d.onclose = null; d.close(); fn(); };
    d.onclose = leave;
    d.querySelector('#r-again').addEventListener('click', go(() => newDuel(meta.mine, meta.wish)));
    d.querySelector('#r-home').addEventListener('click', go(leave));
  }

  function newDuel(mine, wish) {
    const names = Object.keys(DECKS);
    const foe = DECKS[wish] ? wish : names[Math.floor(Math.random() * names.length)];
    startDuel({ seed: Math.floor(Math.random() * 2 ** 31), mine, foe, wish });
  }

  // ───────── Startseite ─────────
  let pickDeck = store.get('deck', 'aschemarsch');
  if (!DECKS[pickDeck]) pickDeck = 'aschemarsch';

  /** Papiertheater: gestaffelte Hügel mit Figuren der drei Völker. */
  function drawStage() {
    const P = window.FF.PAPER;
    const figure = (id, x, y, w) => {
      const svg = artSvg(CARDS[id], { bare: true });
      return svg.replace('<svg ', `<svg x="${x}" y="${y}" width="${w}" height="${w * 0.8}" `).replace('style="', `style="position:static;width:${w}px;height:${w * 0.8}px;`);
    };
    const layer = (d, fill) => `<path d="${d}" fill="#000" opacity=".22" transform="translate(-3 -5)"/><path d="${d}" fill="${fill}"/>`;
    $('stage').innerHTML = `<svg viewBox="0 0 800 520" preserveAspectRatio="xMidYMax slice">
      ${layer('M70 520C40 300 180 60 430 40C640 20 800 60 900 0V520Z', '#ffcf3f')}
      <circle cx="520" cy="226" r="122" fill="#fff2cb"/>
      ${figure('ungelesener', 366, 108, 290)}
      ${layer('M40 520C120 350 230 330 330 372C430 290 560 300 640 350C710 300 780 300 860 320V520Z', P.tusche.b)}
      ${figure('koehlerhirsch', 540, 140, 300)}
      ${figure('klecksotter', 236, 236, 170)}
      ${layer('M20 520C110 410 220 400 320 430C440 370 590 380 700 398L860 380V520Z', P.glut.b)}
      ${figure('wurzelhirte', 128, 250, 225)}
      ${figure('zundermaus', 420, 300, 180)}
      ${layer('M0 520C70 440 190 420 300 452C430 420 560 430 660 450C730 430 800 436 860 430V520Z', P.moos.b)}
      ${figure('moosigel', 560, 330, 200)}
      ${figure('sporenkind', 330, 376, 120)}
      ${layer('M0 520C120 480 300 486 420 496C560 480 700 482 860 474V520Z', P.moos.a)}
    </svg>`;
  }

  function paintStart() {
    $('decks').setAttribute('role', 'radiogroup');
    $('decks').setAttribute('aria-label', 'Dein Deck');
    $('decks').innerHTML = Object.entries(DECKS).map(([id, d]) => `<button class="deck" role="radio" aria-checked="${id === pickDeck}" data-id="${id}" style="${papers({ type: 'creature', clan: d.clan })}">
      <span class="pic">${artSvg(CARDS[d.face])}</span><span class="info"><h3>${d.name}</h3><p>${d.text}</p></span></button>`).join('');
    $('decks').querySelectorAll('button').forEach((b) => b.addEventListener('click', () => {
      pickDeck = b.dataset.id;
      store.set('deck', pickDeck);
      $('decks').querySelectorAll('button').forEach((x) => x.setAttribute('aria-checked', x === b));
    }));
    const save = store.get('duel', null);
    $('resume').hidden = !(save && save.v === SAVE_VERSION && DECKS[save.mine] && DECKS[save.foe]);
    const rec = store.get('record', null);
    $('record').textContent = rec ? `Bisher ${rec.won} gewonnen, ${rec.lost} verloren` : '';
  }

  $('foe-deck').innerHTML = `<option value="zufall">ein zufälliges Deck</option>${Object.entries(DECKS).map(([id, d]) => `<option value="${id}">${d.name}</option>`).join('')}`;
  $('go').addEventListener('click', () => { sound.start(); newDuel(pickDeck, $('foe-deck').value); });
  $('resume').addEventListener('click', () => { sound.start(); const s = store.get('duel', null); if (s) startDuel(s); });
  $('open-rules').addEventListener('click', openRules);
  $('open-gallery').addEventListener('click', openGallery);
  $('menu-btn').addEventListener('click', (e) => { e.stopPropagation(); if (duel) openMenu(); });
  $('log-btn').addEventListener('click', openLog);
  $('plate1').addEventListener('click', () => {
    if (asking && asking.req.type === 'battle' && asking.attacker) { const i = attackIndex(asking.attacker, null); if (i >= 0) reply([i]); }
  });
  document.addEventListener('click', (e) => {
    if (e.target.closest('#popover, .k, #detail')) return;
    closePopover();
    $('detail').classList.remove('open');
  });
  $('detail').addEventListener('click', () => $('detail').classList.remove('open'));
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || $('dialog').open || !asking) return;
    if (!$('popover').hidden) closePopover();
    else if (asking.attacker && !asking.req.again) { asking.attacker = null; paintStrip(); mark(); }
    else if (asking.req.cancel) reply([]);
  });
  addEventListener('resize', () => { closePopover(); if (duel && !duel.replaying) sync(); });

  drawStage();
  paintStart();
  window.FF.debug = { get duel() { return duel; }, get asking() { return asking; }, reply, settings };
})();
