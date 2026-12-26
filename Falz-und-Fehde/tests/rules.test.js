// Regeltests. Aufruf: node --test tests/
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('path');
for (const f of ['engine', 'cards', 'ai']) require(path.join(__dirname, '..', 'app', f + '.js'));
const { Duel, DECKS, CARDS } = globalThis.FF;

// Agent, der einer Liste von Antworten folgt. Eine Antwort ist eine Funktion (Anfrage) -> Indizes.
const script = (...steps) => ({
  answer: async (d, req) => {
    const i = steps.findIndex((s) => s.type === req.type);
    if (i >= 0) return steps.splice(i, 1)[0].pick(req);
    return req.type === 'respond' || req.min === 0 ? [] : Array.from({ length: req.min }, (_, k) => k);
  },
});
const respond = (id) => ({ type: 'respond', pick: (r) => { const i = r.options.findIndex((o) => o.card.def.id === id); return i < 0 ? [] : [i]; } });
const pickId = (id) => ({ type: 'pick', pick: (r) => [r.options.findIndex((c) => c.def.id === id)] });

function setup(a = script(), b = script()) {
  const d = new Duel({ seed: 1, first: 0, decks: [DECKS.aschemarsch, DECKS.moosarchiv], agents: [a, b] });
  d.turn = 5;
  d.active = 0;
  d.phase = 'main1';
  return d;
}
async function put(d, p, id, { zone = 'field', faceUp = true, pos = 'atk' } = {}) {
  const card = d.create(id, p, zone);
  if (zone === 'field' || zone === 'back') {
    card.zone = 'hand';
    d.players[p].hand.push(card);
    await d.place(card, p, zone, { faceUp, pos });
    card.placed = card.moved = 1;
  } else d.players[p][zone].push(card);
  return card;
}
const act = (d, card, kind = 'activate') => d.mainActions(card.controller).find((x) => x.card === card && x.kind === kind);
async function fight(d, attacker, target) { d.phase = 'battle'; await d.attack(0, attacker, target); await d.settle(); }

test('Decks: 40 Karten, Kopien im Rahmen', () => {
  for (const deck of Object.values(DECKS)) {
    assert.equal(deck.main.length, 40);
    for (const id of new Set(deck.main)) assert.ok(deck.main.filter((x) => x === id).length <= (CARDS[id].limit || 3), id);
  }
});

test('Angriff gegen Angriff: Differenz als Schaden, Verlierer in die Ablage', async () => {
  const d = setup();
  const a = await put(d, 0, 'fassgolem');
  const b = await put(d, 1, 'brandbote');
  await fight(d, a, b);
  assert.equal(d.players[1].life, 77);
  assert.equal(b.zone, 'grave');
  assert.equal(a.zone, 'field');
});

test('Gleichstand zerstört beide ohne Schaden', async () => {
  const d = setup();
  const a = await put(d, 0, 'fassgolem');
  const b = await put(d, 1, 'fassgolem');
  await fight(d, a, b);
  assert.deepEqual([a.zone, b.zone, d.players[0].life, d.players[1].life], ['grave', 'grave', 80, 80]);
});

test('Verteidigung: kein Schaden beim Zerstören, Rückschaden bei zu wenig Kraft, Durchschlag', async () => {
  let d = setup();
  await fight(d, await put(d, 0, 'fassgolem'), await put(d, 1, 'wurzelhirte', { pos: 'def' }));
  assert.equal(d.players[1].life, 80);
  d = setup();
  const wall = await put(d, 1, 'borkenwaechter', { pos: 'def' });
  await fight(d, await put(d, 0, 'fassgolem'), wall);
  assert.deepEqual([d.players[0].life, wall.zone], [72, 'field']);
  d = setup();
  await fight(d, await put(d, 0, 'aschenlaeufer'), await put(d, 1, 'wurzelhirte', { pos: 'def' }));
  assert.equal(d.players[1].life, 77);
});

test('Verdecktes Wesen wird durch Angriff aufgedeckt und sein Effekt wirkt', async () => {
  const d = setup();
  const a = await put(d, 0, 'fassgolem');
  const b = await put(d, 1, 'klecksotter', { faceUp: false, pos: 'def' });
  await fight(d, a, b);
  assert.equal(b.zone, 'grave');
  assert.deepEqual([a.faceUp, a.pos], [false, 'def']);
  a.attacked = false; // setzt sonst der Zugbeginn zurück
  d.turn = 6;
  assert.equal(act(d, a, 'flip'), undefined, 'bis zum Ende des nächsten Zuges gesperrt');
  d.turn = 7;
  assert.ok(act(d, a, 'flip'));
});

test('Opferbeschwörung: Anzahl der Opfer und nur eine Beschwörung pro Zug', async () => {
  const d = setup();
  const big = await put(d, 0, 'hochofenwurm', { zone: 'hand' });
  const small = await put(d, 0, 'zundermaus', { zone: 'hand' });
  const x = await put(d, 0, 'brandbote');
  assert.equal(act(d, big, 'summon'), undefined);
  const y = await put(d, 0, 'dochtwicht');
  await d.doMain(0, act(d, big, 'summon'));
  assert.deepEqual([big.zone, x.zone, y.zone], ['field', 'grave', 'grave']);
  assert.equal(d.atk(big), 28, '+1 je Glut-Wesen in der Ablage');
  assert.equal(act(d, small, 'summon'), undefined);
});

test('Falle erst im nächsten Zug, dann stoppt sie den Angriff', async () => {
  const d = setup(script(), script(respond('knickfalle')));
  const a = await put(d, 0, 'fassgolem');
  const trap = await put(d, 1, 'knickfalle', { zone: 'back', faceUp: false });
  trap.placed = d.turn;
  const ctx = { window: [{ type: 'attack', card: a, target: null, player: 0 }], chain: [] };
  assert.equal(d.activations(1, ctx).length, 0);
  trap.placed = 1;
  await fight(d, a, null);
  assert.deepEqual([a.zone, trap.zone, d.players[1].life], ['grave', 'grave', 80]);
});

test('Kette: Konterfalle hebt Zauber auf, Kosten bleiben bezahlt', async () => {
  const d = setup(script(), script(respond('einspruch')));
  const spell = await put(d, 0, 'scherenschlag', { zone: 'hand' });
  const foe = await put(d, 1, 'flechtenritter');
  await put(d, 1, 'einspruch', { zone: 'back', faceUp: false });
  const cost = await put(d, 1, 'moosigel', { zone: 'hand' });
  await d.doMain(0, act(d, spell));
  assert.deepEqual([foe.zone, spell.zone, cost.zone, d.players[0].life], ['field', 'grave', 'grave', 74]);
});

test('Auf Konter antwortet nur Konter', async () => {
  const d = setup();
  await put(d, 0, 'briefoeffner', { zone: 'back', faceUp: false });
  await put(d, 0, 'einspruch', { zone: 'back', faceUp: false });
  await put(d, 0, 'zundermaus', { zone: 'hand' });
  await put(d, 1, 'knickfalle', { zone: 'back', faceUp: false });
  const counter = await put(d, 1, 'einspruch', { zone: 'back' });
  const chain = [{ player: 1, card: counter, eff: counter.def.effects[0] }];
  assert.deepEqual(d.activations(0, { window: [], chain }).map((a) => a.card.def.id), ['einspruch']);
});

test('Verschmelzung: Rohbogen ersetzt höchstens ein Volk', async () => {
  const d = setup(script(pickId('koehlerhirsch')));
  const leim = await put(d, 0, 'leim', { zone: 'hand' });
  const raw = await put(d, 0, 'rohbogen', { zone: 'hand' });
  await put(d, 0, 'rohbogen', { zone: 'hand' });
  assert.equal(act(d, leim), undefined, 'zwei Rohbögen genügen nicht');
  const mouse = await put(d, 0, 'zundermaus');
  await d.doMain(0, act(d, leim));
  assert.deepEqual(d.creatures(0).map((c) => c.def.id), ['koehlerhirsch']);
  assert.deepEqual([raw.zone, mouse.zone], ['grave', 'grave']);
});

test('Borgschein: Wesen kehrt am Zugende zurück und greift nicht direkt an', async () => {
  const d = setup();
  const foe = await put(d, 1, 'flechtenritter');
  const spell = await put(d, 0, 'borgschein', { zone: 'hand' });
  await d.doMain(0, act(d, spell));
  assert.equal(foe.controller, 0);
  assert.equal(d.battleActions(0).filter((a) => a.kind === 'attack').length, 0);
  await d.giveControl(foe, foe.owner);
  assert.equal(d.players[1].field.includes(foe), true);
});

test('Wachssiegel stärkt und fällt mit dem Wesen', async () => {
  const d = setup();
  const c = await put(d, 0, 'brandbote');
  const seal = await put(d, 0, 'wachssiegel', { zone: 'hand' });
  await d.doMain(0, act(d, seal));
  assert.deepEqual([d.atk(c), d.guard(c), seal.zone], [19, 15, 'back']);
  await d.destroy(c);
  assert.equal(seal.zone, 'grave');
});

test('Borkenwächter in Verteidigung schützt die anderen', async () => {
  const d = setup();
  await put(d, 1, 'sporenkind');
  const wall = await put(d, 1, 'borkenwaechter', { pos: 'def' });
  assert.deepEqual(d.attackTargets(0), [wall]);
});

test('Abbrechen bei der Opferwahl verändert nichts', async () => {
  const d = setup(script({ type: 'pick', pick: () => [] }));
  await put(d, 0, 'brandbote');
  const queen = await put(d, 0, 'kohlenkoenigin', { zone: 'hand' });
  await d.doMain(0, act(d, queen, 'summon'));
  assert.deepEqual([queen.zone, d.players[0].summoned], ['hand', false]);
});
