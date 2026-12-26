/* Falz & Fehde: alle Karten und die drei fertigen Decks.
 *
 * Effekt-Felder:
 *   on       löst bei einem Ereignis aus (summoned, flipped, destroyed, kill, hurt, attack, standby, endphase)
 *   any      löst auch bei Ereignissen anderer Karten aus
 *   react    Reaktion auf ein Ereignis (oder 'chain' = auf die letzte Aktivierung)
 *   speed    1 normal, 2 schnell, 3 Konter
 *   once     einmal pro Zug
 *   targets  { list, min, max, purpose, prompt }
 *   discard / life / banishSelf   Kosten
 */
(function (root) {
  const FF = (root.FF = root.FF || {});

  const CLANS = {
    tusche: { name: 'Tusche', hint: 'Klare Züge, verdeckte Absichten' },
    glut: { name: 'Glut', hint: 'Angriff und direkter Schaden' },
    moos: { name: 'Moos', hint: 'Mauern, Leben, Wiederkehr' },
    kraft: { name: 'Packpapier', hint: 'Gehört zu keinem Volk' },
  };

  // Häufige Ziel-Listen
  const foesOpen = (d, p) => d.openCreatures(d.opp(p));
  const allOpen = (d) => [...d.openCreatures(0), ...d.openCreatures(1)];
  const allCreatures = (d) => [...d.creatures(0), ...d.creatures(1)];
  const foeHidden = (d, p) => d.backs(d.opp(p)).filter((c) => !c.faceUp);
  const isCreature = (c) => c.def.type === 'creature' || c.def.type === 'fusion';

  const downable = (c) => c.def.type !== 'fusion';
  const boost = (d, card, m) => { if (card.zone === 'field') card.mods.push({ ...m, turn: true }); };

  const C = {};
  const creature = (id, name, clan, level, atk, guard, text, more = {}) =>
    (C[id] = { id, name, type: 'creature', clan, level, atk, guard, text, ...more });
  const fusion = (id, name, clan, level, atk, guard, materials, text, more = {}) =>
    (C[id] = { id, name, type: 'fusion', clan, level, atk, guard, materials, text, ...more });
  const spell = (id, name, kind, text, more) => (C[id] = { id, name, type: 'spell', kind, text, ...more });
  const trap = (id, name, kind, text, more) => (C[id] = { id, name, type: 'trap', kind, text, ...more });

  // ───────── Tusche ─────────
  creature('klecksotter', 'Klecksotter', 'tusche', 2, 6, 11,
    'Aufgedeckt: Drehe 1 offenes Wesen des Gegners in verdeckte Verteidigung. Es bleibt bis zum Ende des nächsten Zuges so liegen.', {
      effects: [{ on: 'flipped', targets: { list: (d, p) => foesOpen(d, p).filter(downable), purpose: 'weaken', prompt: 'Welches Wesen zuklappen?' },
        resolve: async (d, p, l) => { for (const c of l.live) await d.turnDown(c, 1); } }],
    });
  creature('registerkraehe', 'Registerkrähe', 'tusche', 3, 9, 12,
    'Aufgedeckt: Sieh dir die obersten 3 Karten deines Decks an. Nimm 1 davon auf die Hand und lege die anderen unter dein Deck.', {
      effects: [{ on: 'flipped', can: (d, p) => d.players[p].deck.length > 3,
        resolve: async (d, p) => {
          const top = d.players[p].deck.slice(-3).reverse();
          const [keep] = await d.pick(p, top, { purpose: 'gain', prompt: 'Welche Karte behalten?' });
          for (const c of top) await d.move(c, c === keep ? 'hand' : 'deckBottom', { silent: c !== keep });
        } }],
    });
  creature('siegelkroete', 'Siegelkröte', 'tusche', 4, 10, 19,
    'Aufgedeckt: Gib 1 verdeckte Zauber- oder Fallenkarte des Gegners auf die Hand zurück.', {
      effects: [{ on: 'flipped', targets: { list: foeHidden, purpose: 'weaken', prompt: 'Welche verdeckte Karte zurückgeben?' },
        resolve: async (d, p, l) => { for (const c of l.live) await d.move(c, 'hand'); } }],
    });
  creature('federfuchser', 'Federfuchser', 'tusche', 4, 16, 10,
    'Fügt dieses Wesen dem Gegner Kampfschaden zu, legt der Gegner 1 Handkarte seiner Wahl unter sein Deck.', {
      effects: [{ on: 'hurt', when: (d, p, ev) => ev.player !== p && d.players[ev.player].hand.length > 0,
        resolve: async (d, p) => {
          const foe = d.opp(p);
          const got = await d.pick(foe, d.players[foe].hand.slice(), { purpose: 'discard', prompt: 'Federfuchser: Lege 1 Handkarte unter dein Deck' });
          for (const c of got) await d.move(c, 'deckBottom');
        } }],
    });
  creature('fassgolem', 'Tintenfass-Golem', 'tusche', 4, 18, 9, '', {
    flavor: 'Hat den Korken verlegt und ist seitdem schlecht gelaunt.',
  });
  creature('randnotiz', 'Randnotiz', 'tusche', 1, 3, 3,
    'Wird dieses Wesen im Kampf zerstört, ziehe 1 Karte.', {
      effects: [{ on: 'destroyed', when: (d, p, ev) => ev.by === 'battle', resolve: (d, p) => d.draw(p, 1) }],
    });
  creature('kalligraph', 'Kalligraph der Tiefe', 'tusche', 6, 23, 17,
    'Einmal pro Zug: Drehe 1 anderes eigenes offenes Wesen in verdeckte Verteidigung. Es darf in diesem Zug wieder aufgedeckt werden.', {
      effects: [{ once: true, label: 'Zuklappen', targets: { list: (d, p) => d.openCreatures(p).filter(downable), purpose: 'reuse', prompt: 'Welches eigene Wesen zuklappen?' },
        resolve: async (d, p, l) => { for (const c of l.live) if (await d.turnDown(c)) { c.moved = 0; c.attacked = false; } } }],
    });
  creature('ungelesener', 'Der Ungelesene', 'tusche', 8, 28, 24,
    'Durch Opfer beschworen: Zerstöre bis zu 2 verdeckte Zauber- oder Fallenkarten des Gegners.', {
      effects: [{ on: 'summoned', when: (d, p, ev) => ev.how === 'tribute', targets: { list: foeHidden, min: 1, max: 2, purpose: 'destroy', prompt: 'Zerstöre bis zu 2 verdeckte Karten' },
        resolve: (d, p, l) => d.destroy(l.live) }],
    });

  // ───────── Glut ─────────
  creature('zundermaus', 'Zundermaus', 'glut', 2, 10, 3,
    'Wird dieses Wesen auf dem Feld zerstört, erleidet der Gegner 4 Schaden.', {
      effects: [{ on: 'destroyed', resolve: (d, p) => d.damage(d.opp(p), 4) }],
    });
  creature('aschenlaeufer', 'Aschenläufer', 'glut', 4, 17, 8,
    'Durchschlag: Greift er ein Wesen in Verteidigung an, geht überschüssige Kraft als Schaden an den Gegner.', { pierce: true });
  creature('funkenschmied', 'Funkenschmied', 'glut', 4, 14, 12,
    'Einmal pro Zug: Lege 1 Handkarte ab. Zerstöre 1 offenes Wesen des Gegners, dessen Kraft höchstens so hoch ist wie die dieses Wesens.', {
      effects: [{ once: true, label: 'Einschmelzen', discard: 1,
        targets: { list: (d, p, card) => foesOpen(d, p).filter((c) => d.atk(c) <= d.atk(card)), purpose: 'destroy', prompt: 'Welches Wesen einschmelzen?' },
        resolve: (d, p, l) => d.destroy(l.live) }],
    });
  creature('russbaer', 'Rußbär', 'glut', 4, 20, 4,
    'Am Ende deines Zuges verlierst du 3 Leben, solange dieses Wesen offen liegt.', {
      effects: [{ on: 'endphase', any: true, when: (d, p, ev, card) => ev.player === p && card.zone === 'field', resolve: (d, p) => d.damage(p, 3) }],
    });
  creature('dochtwicht', 'Dochtwicht', 'glut', 3, 12, 9,
    'Normal beschworen: Du darfst 1 Glut-Wesen der Stufe 1 oder 2 aus deiner Hand dazu beschwören.', {
      effects: [{ on: 'summoned', optional: true, label: 'Dochtwicht: ein kleines Glut-Wesen aus der Hand beschwören?',
        when: (d, p, ev) => ev.how === 'normal',
        can: (d, p) => d.freeSlots(p) > 0 && d.players[p].hand.some((c) => isCreature(c) && c.def.clan === 'glut' && c.def.level <= 2),
        resolve: async (d, p) => {
          if (!d.freeSlots(p)) return;
          const list = d.players[p].hand.filter((c) => isCreature(c) && c.def.clan === 'glut' && c.def.level <= 2);
          const [c] = await d.pick(p, list, { purpose: 'gain', prompt: 'Welches Wesen beschwören?' });
          if (c) await d.summon(c, p);
        } }],
    });
  creature('brandbote', 'Brandbote', 'glut', 4, 15, 11,
    'Zerstört dieses Wesen im Kampf ein anderes, erleidet der Gegner 5 Schaden.', {
      effects: [{ on: 'kill', resolve: (d, p) => d.damage(d.opp(p), 5) }],
    });
  creature('kohlenkoenigin', 'Kohlenkönigin', 'glut', 6, 24, 12,
    'Durch Opfer beschworen: Du darfst 1 offenes Wesen des Gegners zerstören. Tust du es, verlierst du 5 Leben.', {
      effects: [{ on: 'summoned', optional: true, label: 'Kohlenkönigin: 5 Leben für ein gegnerisches Wesen?', when: (d, p, ev) => ev.how === 'tribute',
        can: (d, p) => d.players[p].life > 5, life: 5,
        targets: { list: foesOpen, purpose: 'destroy', prompt: 'Welches Wesen zerstören?' }, resolve: (d, p, l) => d.destroy(l.live) }],
    });
  creature('hochofenwurm', 'Hochofen-Wurm', 'glut', 7, 26, 18,
    'Durchschlag. Erhält +1 Kraft für jedes Glut-Wesen in deiner Ablage.', {
      pierce: true,
      passive: { atk: (d, card) => d.players[card.controller].grave.filter((c) => c.def.clan === 'glut').length },
    });

  // ───────── Moos ─────────
  creature('moosigel', 'Moosigel', 'moos', 3, 8, 19,
    'Wird dieses offene Wesen angegriffen, erhältst du 4 Leben.', {
      effects: [{ on: 'attack', any: true, when: (d, p, ev, card) => ev.target === card, resolve: (d, p) => d.heal(p, 4) }],
    });
  creature('wurzelhirte', 'Wurzelhirte', 'moos', 4, 15, 14,
    'Normal beschworen: Nimm 1 Moos-Wesen der Stufe 3 oder niedriger aus deiner Ablage auf die Hand.', {
      effects: [{ on: 'summoned', when: (d, p, ev) => ev.how === 'normal',
        targets: { list: (d, p) => d.players[p].grave.filter((c) => c.def.clan === 'moos' && c.def.level <= 3), purpose: 'gain', prompt: 'Welches Wesen zurückholen?' },
        resolve: async (d, p, l) => { for (const c of l.live) await d.move(c, 'hand'); } }],
    });
  creature('flechtenritter', 'Flechtenritter', 'moos', 4, 19, 11, '', {
    flavor: 'Steht seit vierzig Jahren still. Nennt es Taktik.',
  });
  creature('sporenkind', 'Sporenkind', 'moos', 1, 2, 5,
    'Wird dieses Wesen im Kampf zerstört, beschwöre 1 anderes Moos-Wesen der Stufe 3 oder niedriger aus deinem Deck in Verteidigung.', {
      effects: [{ on: 'destroyed', when: (d, p, ev) => ev.by === 'battle',
        resolve: async (d, p) => {
          const list = d.players[p].deck.filter((c) => c.def.clan === 'moos' && c.def.level <= 3 && c.def.id !== 'sporenkind');
          if (!list.length || !d.freeSlots(p)) return;
          const [c] = await d.pick(p, list, { purpose: 'wall', prompt: 'Welches Wesen wächst nach?' });
          await d.summon(c, p, { pos: 'def' });
          d.shuffle(d.players[p].deck);
        } }],
    });
  creature('kompostdrossel', 'Kompostdrossel', 'moos', 2, 10, 10,
    'Liegt diese Karte in deiner Ablage, darfst du sie in deinem Zug verbannen: 1 eigenes offenes Wesen erhält bis Zugende +6 Kraft.', {
      effects: [{ from: 'grave', label: 'Verbannen: +6 Kraft', banishSelf: true,
        targets: { list: (d, p) => d.openCreatures(p), purpose: 'boost', prompt: 'Welches Wesen stärken?' },
        resolve: (d, p, l) => { for (const c of l.live) boost(d, c, { atk: 6 }); return d.emit('refresh'); } }],
    });
  creature('borkenwaechter', 'Borkenwächter', 'moos', 5, 20, 26,
    'Solange dieses Wesen offen in Verteidigung liegt, kann der Gegner nur Wesen mit dieser Fähigkeit angreifen.', { wall: true });
  creature('hutewald', 'Alter Hutewald', 'moos', 7, 25, 28,
    'Durch Opfer beschworen: Mische bis zu 3 Wesen aus deiner Ablage in dein Deck. Ziehe danach 1 Karte und erhalte 6 Leben.', {
      effects: [{ on: 'summoned', when: (d, p, ev) => ev.how === 'tribute',
        targets: { list: (d, p) => d.players[p].grave.filter(isCreature), min: 1, max: 3, purpose: 'recycle', prompt: 'Bis zu 3 Wesen zurückmischen' },
        resolve: async (d, p, l) => {
          for (const c of l.live) await d.move(c, 'deck');
          d.shuffle(d.players[p].deck);
          await d.draw(p, 1);
          await d.heal(p, 6);
        } }],
    });

  // ───────── Packpapier ─────────
  creature('kranichpilger', 'Kranichpilger', 'kraft', 4, 14, 15,
    'Einmal pro Zug: Ändere die Position von 1 anderen offenen Wesen auf dem Feld.', {
      effects: [{ once: true, label: 'Umfalten', targets: { list: allOpen, purpose: 'shift', prompt: 'Wessen Position ändern?' },
        resolve: async (d, p, l) => { for (const c of l.live) await d.setPosition(c, c.pos === 'atk' ? 'def' : 'atk'); } }],
    });
  creature('rohbogen', 'Rohbogen', 'kraft', 3, 11, 10,
    'Darf in einer Verschmelzung 1 Wesen eines beliebigen Volkes ersetzen (höchstens 1 Ersatz pro Verschmelzung).', { wild: true });

  // ───────── Verschmelzungen ─────────
  fusion('rauchschreiber', 'Rauchschreiber', 'tusche', 6, 25, 18, ['tusche', 'glut'],
    'Verschmolzen: Der Gegner legt 1 zufällige Handkarte ab.', {
      effects: [{ on: 'summoned', when: (d, p, ev) => ev.how === 'fusion', resolve: (d, p) => d.discard(d.opp(p), 1, { random: true }) }],
    });
  fusion('moorlaterne', 'Moorlaterne', 'tusche', 6, 21, 26, ['tusche', 'moos'],
    'Einmal pro Zug: Drehe 1 offenes Wesen des Gegners in verdeckte Verteidigung.', {
      effects: [{ once: true, label: 'Irrlicht', targets: { list: (d, p) => foesOpen(d, p).filter(downable), purpose: 'weaken', prompt: 'Welches Wesen zuklappen?' },
        resolve: async (d, p, l) => { for (const c of l.live) await d.turnDown(c); } }],
    });
  fusion('koehlerhirsch', 'Köhlerhirsch', 'glut', 6, 26, 20, ['glut', 'moos'],
    'Fügt dieses Wesen dem Gegner Kampfschaden zu, erhältst du halb so viel Leben (aufgerundet).', {
      effects: [{ on: 'hurt', when: (d, p, ev) => ev.player !== p, resolve: (d, p, l) => d.heal(p, Math.ceil(l.ev.amount / 2)) }],
    });
  fusion('dreiblatt', 'Das Dreifache Blatt', 'kraft', 9, 32, 30, ['tusche', 'glut', 'moos'],
    'Durchschlag. Verschmolzen: Zerstöre alle Zauber- und Fallenkarten des Gegners.', {
      pierce: true,
      effects: [{ on: 'summoned', when: (d, p, ev) => ev.how === 'fusion', can: (d, p) => d.backs(d.opp(p)).length > 0,
        resolve: (d, p) => d.destroy(d.backs(d.opp(p))) }],
    });

  // ───────── Zauber ─────────
  spell('leim', 'Leim und Nadel', 'normal',
    'Verschmilz Wesen aus deiner Hand oder von deinem Feld zu 1 Wesen aus deinem Fusionsstapel.', {
      effects: [{ can: (d, p) => d.players[p].fusion.some((f) => d.fusionCombos(p, f).length), resolve: (d, p) => d.fuse(p) }],
    });
  spell('abschrift', 'Zweite Abschrift', 'normal',
    'Ziehe 2 Karten. Lege danach 1 Handkarte unter dein Deck.', {
      effects: [{ can: (d, p) => d.players[p].deck.length > 2, resolve: async (d, p) => {
        await d.draw(p, 2);
        const [c] = await d.pick(p, d.players[p].hand.slice(), { purpose: 'discard', prompt: 'Welche Karte kommt unter dein Deck?' });
        if (c) await d.move(c, 'deckBottom');
      } }],
    });
  spell('scherenschlag', 'Scherenschlag', 'normal',
    'Bezahle 6 Leben. Zerstöre 1 offenes Wesen des Gegners.', {
      limit: 1,
      effects: [{ life: 6, targets: { list: foesOpen, purpose: 'destroy', prompt: 'Welches Wesen zerschneiden?' }, resolve: (d, p, l) => d.destroy(l.live) }],
    });
  spell('kehraus', 'Kehraus', 'normal',
    'Zerstöre alle Wesen, die in Angriffsposition stehen, auf beiden Seiten.', {
      limit: 1,
      effects: [{ can: (d) => allCreatures(d).some((c) => c.pos === 'atk'), resolve: (d) => d.destroy(allCreatures(d).filter((c) => c.pos === 'atk')) }],
    });
  spell('briefoeffner', 'Brieföffner', 'schnell',
    'Zerstöre 1 verdeckte Zauber- oder Fallenkarte des Gegners. Der Gegner erhält 3 Leben.', {
      effects: [{ speed: 2, targets: { list: foeHidden, purpose: 'destroy', prompt: 'Welche verdeckte Karte öffnen?' },
        resolve: async (d, p, l) => { if (l.live.length) { await d.destroy(l.live); await d.heal(d.opp(p), 3); } } }],
    });
  spell('nachgluehen', 'Nachglühen', 'schnell',
    '1 offenes Wesen erhält bis Zugende +7 Kraft.', {
      effects: [{ speed: 2, targets: { list: allOpen, purpose: 'boost', prompt: 'Welches Wesen stärken?' },
        resolve: (d, p, l) => { for (const c of l.live) boost(d, c, { atk: 7 }); return d.emit('refresh'); } }],
    });
  spell('wiedervorlage', 'Wiedervorlage', 'normal',
    'Beschwöre 1 Wesen der Stufe 4 oder niedriger aus deiner Ablage in Verteidigung.', {
      limit: 2,
      effects: [{ can: (d, p) => d.freeSlots(p) > 0,
        targets: { list: (d, p) => d.players[p].grave.filter((c) => c.def.type === 'creature' && c.def.level <= 4), purpose: 'gain', prompt: 'Welches Wesen zurückholen?' },
        resolve: async (d, p, l) => { for (const c of l.live) await d.summon(c, p, { pos: 'def' }); } }],
    });
  spell('wachssiegel', 'Wachssiegel', 'anhang',
    'Hefte diese Karte an 1 eigenes offenes Wesen. Es erhält +4 Kraft und +4 Schutz.', {
      stay: true, equip: { atk: 4, guard: 4 },
      effects: [{ targets: { list: (d, p) => d.openCreatures(p), purpose: 'boost', prompt: 'An welches Wesen heften?' },
        resolve: async (d, p, l) => { if (l.live[0] && l.live[0].faceUp) { l.card.equip = l.live[0]; await d.emit('refresh'); } } }],
    });
  spell('loeschblatt', 'Löschblatt', 'normal',
    'Erhalte 3 Leben für jede Karte in deiner Hand.', {
      effects: [{ can: (d, p, card) => d.players[p].hand.some((c) => c !== card), resolve: (d, p) => d.heal(p, 3 * d.players[p].hand.length) }],
    });
  spell('stillepost', 'Stille Post', 'normal',
    'Beide Spieler mischen ihre Hand in ihr Deck. Danach zieht jeder so viele Karten, wie der Spieler mit der größeren Hand zurückgemischt hat, höchstens 4.', {
      limit: 1,
      effects: [{ resolve: async (d, p) => {
        const n = Math.min(4, Math.max(...d.players.map((q) => q.hand.length)));
        for (const q of [p, d.opp(p)]) {
          for (const c of d.players[q].hand.slice()) await d.move(c, 'deck', { silent: true });
          d.shuffle(d.players[q].deck);
        }
        await d.emit('refresh');
        for (const q of [p, d.opp(p)]) await d.draw(q, n);
      } }],
    });
  spell('moorkalender', 'Moorkalender', 'dauer',
    'Zu Beginn deines Zuges erhältst du 3 Leben für jedes eigene offene Moos-Wesen.', {
      stay: true,
      effects: [{}, { on: 'standby', any: true, when: (d, p, ev) => ev.player === p && d.openCreatures(p).some((c) => c.def.clan === 'moos'),
        resolve: (d, p) => d.heal(p, 3 * d.openCreatures(p).filter((c) => c.def.clan === 'moos').length) }],
    });
  spell('funkenregen', 'Funkenregen', 'normal', 'Der Gegner erleidet 8 Schaden.', {
    effects: [{ resolve: (d, p) => d.damage(d.opp(p), 8) }],
  });
  spell('borgschein', 'Borgschein', 'normal',
    'Übernimm bis zum Ende deines Zuges 1 offenes Wesen des Gegners. Es kann in diesem Zug nicht direkt angreifen.', {
      limit: 1,
      effects: [{ can: (d, p) => d.freeSlots(p) > 0, targets: { list: foesOpen, purpose: 'steal', prompt: 'Welches Wesen ausleihen?' },
        resolve: async (d, p, l) => { for (const c of l.live) if (d.freeSlots(p)) { await d.giveControl(c, p); c.borrowed = c.owner !== p; c.attacked = false; c.damp = true; } } }],
    });
  spell('karteikasten', 'Karteikasten', 'normal',
    'Nimm 1 Wesen der Stufe 3 oder niedriger aus deinem Deck auf die Hand.', {
      limit: 2,
      effects: [{ can: (d, p) => d.players[p].deck.some((c) => c.def.level <= 3),
        resolve: async (d, p) => {
          const [c] = await d.pick(p, d.players[p].deck.filter((x) => x.def.level <= 3).sort((a, b) => a.def.name.localeCompare(b.def.name, 'de')), { purpose: 'gain', prompt: 'Welches Wesen suchen?' });
          if (c) await d.move(c, 'hand');
          d.shuffle(d.players[p].deck);
        } }],
    });

  // ───────── Fallen ─────────
  const foeAttacks = (d, p, ev) => ev.player !== p;
  trap('knickfalle', 'Knickfalle', 'normal',
    'Wenn ein Wesen des Gegners angreift: Stoppe den Angriff und zerstöre den Angreifer.', {
      limit: 2,
      effects: [{ speed: 2, react: 'attack', when: foeAttacks,
        resolve: async (d, p, l) => { if (d.battle) d.battle.stopped = true; if (l.ev.card.controller !== p) await d.destroy(l.ev.card); } }],
    });
  trap('stolperdraht', 'Stolperdraht', 'normal',
    'Wenn der Gegner ein Wesen mit 15 oder mehr Kraft offen beschwört: Drehe es in verdeckte Verteidigung. Es bleibt bis zum Ende des nächsten Zuges so liegen.', {
      effects: [{ speed: 2, react: 'summoned', when: (d, p, ev) => ev.player !== p && ev.card.zone === 'field' && ev.card.faceUp && d.atk(ev.card) >= 15 && downable(ev.card),
        resolve: async (d, p, l) => { if (l.ev.card.zone === 'field') await d.turnDown(l.ev.card, 1); } }],
    });
  trap('tintenregen', 'Tintenregen', 'normal',
    'Wenn ein Wesen des Gegners angreift: Drehe alle Wesen des Gegners in Verteidigungsposition. Der Angriff endet.', {
      effects: [{ speed: 2, react: 'attack', when: foeAttacks,
        resolve: async (d, p) => { if (d.battle) d.battle.stopped = true; for (const c of d.openCreatures(d.opp(p))) await d.setPosition(c, 'def'); } }],
    });
  trap('einspruch', 'Einspruch', 'konter',
    'Wenn der Gegner eine Zauber- oder Fallenkarte aktiviert: Lege 1 Handkarte ab. Hebe die Aktivierung auf und zerstöre die Karte.', {
      effects: [{ speed: 3, react: 'chain', discard: 1, when: (d, p, top) => top.card.def.type === 'spell' || top.card.def.type === 'trap',
        resolve: async (d, p, l) => { l.ev.negated = true; await d.destroy(l.ev.card); } }],
    });
  trap('nachruf', 'Nachruf', 'normal',
    'Wenn ein eigenes Wesen zerstört wurde: Beschwöre 1 Wesen mit niedrigerer Stufe aus deiner Ablage.', {
      effects: [{ speed: 2, react: 'destroyed',
        when: (d, p, ev) => ev.creature && ev.controller === p && d.freeSlots(p) > 0 && d.players[p].grave.some((c) => c.def.type === 'creature' && c.def.level < ev.level),
        resolve: async (d, p, l) => {
          const list = d.players[p].grave.filter((c) => c.def.type === 'creature' && c.def.level < l.ev.level);
          if (!list.length || !d.freeSlots(p)) return;
          const [c] = await d.pick(p, list, { purpose: 'gain', prompt: 'Welches Wesen kehrt zurück?' });
          await d.summon(c, p, { pos: await d.askPosition(p, c) });
        } }],
    });
  trap('zehrfeuer', 'Zehrfeuer', 'dauer',
    'Zu Beginn des gegnerischen Zuges: Hat der Gegner mehr Handkarten als du, erleidet er 5 Schaden.', {
      stay: true,
      effects: [{ speed: 2 }, { on: 'standby', any: true, when: (d, p, ev) => ev.player !== p && d.players[ev.player].hand.length > d.players[p].hand.length,
        resolve: (d, p) => d.damage(d.opp(p), 5) }],
    });
  trap('eselsohr', 'Eselsohr', 'normal',
    'Eigene Wesen können in diesem Zug nicht im Kampf zerstört werden. Ziehe 1 Karte.', {
      effects: [{ speed: 2, can: (d) => d.phase === 'battle', resolve: async (d, p) => { d.safe = { player: p, turn: d.turn }; await d.draw(p, 1); } }],
    });
  trap('schuldschein', 'Schuldschein', 'normal',
    'Bezahle 10 Leben. Zerstöre 1 offenes Wesen auf dem Feld.', {
      limit: 2,
      effects: [{ speed: 2, life: 10, targets: { list: allOpen, purpose: 'destroy', prompt: 'Welches Wesen einfordern?' }, resolve: (d, p, l) => d.destroy(l.live) }],
    });

  // ───────── Decks ─────────
  const list = (o) => Object.entries(o).flatMap(([id, n]) => Array(n).fill(id));
  const DECKS = {
    tintenkabinett: {
      name: 'Tintenkabinett', clan: 'tusche', face: 'ungelesener',
      text: 'Lege Wesen verdeckt und lass den Gegner in ihre Effekte laufen. Belohnt Geduld.',
      main: list({
        klecksotter: 3, registerkraehe: 3, siegelkroete: 2, federfuchser: 3, fassgolem: 3, randnotiz: 1, kalligraph: 2, ungelesener: 1,
        rohbogen: 1, funkenschmied: 2, kranichpilger: 1,
        leim: 1, abschrift: 2, scherenschlag: 1, kehraus: 1, briefoeffner: 2, borgschein: 1, karteikasten: 1, stillepost: 1,
        knickfalle: 2, stolperdraht: 2, einspruch: 2, schuldschein: 1, tintenregen: 1,
      }),
      fusion: ['rauchschreiber', 'rauchschreiber', 'moorlaterne', 'dreiblatt'],
    },
    aschemarsch: {
      name: 'Aschemarsch', clan: 'glut', face: 'hochofenwurm',
      text: 'Hohe Kraft, direkter Schaden, wenig Rücksicht auf eigene Verluste. Gut für den Einstieg.',
      main: list({
        zundermaus: 3, aschenlaeufer: 3, funkenschmied: 2, russbaer: 3, dochtwicht: 3, brandbote: 3, kohlenkoenigin: 2, hochofenwurm: 1,
        fassgolem: 1, rohbogen: 1,
        leim: 1, abschrift: 1, scherenschlag: 1, kehraus: 1, briefoeffner: 2, nachgluehen: 2, funkenregen: 2, wiedervorlage: 1, borgschein: 1,
        knickfalle: 1, zehrfeuer: 1, nachruf: 2, schuldschein: 1, stolperdraht: 1,
      }),
      fusion: ['rauchschreiber', 'rauchschreiber', 'koehlerhirsch', 'dreiblatt'],
    },
    moosarchiv: {
      name: 'Moosarchiv', clan: 'moos', face: 'hutewald',
      text: 'Halte die Mauer, sammle Leben, hole Verlorenes zurück und gewinne das lange Spiel.',
      main: list({
        moosigel: 3, wurzelhirte: 3, flechtenritter: 3, sporenkind: 2, kompostdrossel: 2, borkenwaechter: 2, hutewald: 2,
        brandbote: 2, federfuchser: 1, rohbogen: 1, kranichpilger: 1,
        leim: 2, abschrift: 1, scherenschlag: 1, kehraus: 1, briefoeffner: 1, wiedervorlage: 1, moorkalender: 1, loeschblatt: 1, wachssiegel: 2,
        knickfalle: 2, tintenregen: 1, eselsohr: 1, einspruch: 1, schuldschein: 1, stolperdraht: 1,
      }),
      fusion: ['koehlerhirsch', 'koehlerhirsch', 'moorlaterne', 'dreiblatt'],
    },
  };

  Object.assign(FF, { CARDS: C, CLANS, DECKS });
})(typeof globalThis !== 'undefined' ? globalThis : window);
