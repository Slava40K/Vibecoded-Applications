// Lässt den Computer gegen sich selbst spielen und prüft nach jedem Ereignis die Buchhaltung.
// Aufruf: node tests/simulation.js [Anzahl je Paarung]
const path = require('path');
for (const f of ['engine', 'cards', 'ai']) require(path.join(__dirname, '..', 'app', f + '.js'));
const { Duel, Ai, DECKS, CARDS } = globalThis.FF;
const N = Number(process.argv[2] || 60);

function check(d) {
  const seen = new Set();
  d.players.forEach((pl, p) => {
    for (const zone of ['deck', 'hand', 'grave', 'banished', 'fusion', 'field', 'back']) {
      pl[zone].forEach((c, i) => {
        if (!c) return;
        if (seen.has(c.uid)) throw new Error('Karte doppelt: ' + c.def.name);
        seen.add(c.uid);
        if (c.zone !== zone) throw new Error(`${c.def.name} liegt in ${zone}, glaubt aber ${c.zone}`);
        if ((zone === 'field' || zone === 'back') && (c.idx !== i || c.controller !== p)) throw new Error('Platz falsch: ' + c.def.name);
        if (zone === 'field' && !c.faceUp && c.pos !== 'def') throw new Error('Verdeckt im Angriff: ' + c.def.name);
      });
    }
  });
  if (seen.size !== 88) throw new Error('Kartenzahl ' + seen.size);
}

(async () => {
  const names = Object.keys(DECKS);
  const wins = Object.fromEntries(names.map((n) => [n, 0]));
  const used = {};
  const reasons = {};
  let turns = 0; let games = 0; let firstWins = 0; const t0 = Date.now();
  for (const a of names) for (const b of names) {
    for (let s = 0; s < N; s++) {
      const seed = games * 7919 + 13;
      const opts = { seed, decks: [DECKS[a], DECKS[b]], agents: [new Ai(0), new Ai(1)] };
      let first;
      const d = new Duel({ ...opts, emit: async (e) => {
        if (e.type === 'begin') first = e.first;
        if (e.type === 'activate') used[e.card.def.id] = (used[e.card.def.id] || 0) + 1;
        if (e.type !== 'over') check(d);
        if (d.turn > 200) throw new Error('Endlos');
      } });
      let w;
      try { w = await d.run(); } catch (e) { console.error(`Fehler: ${a} gegen ${b}, Startwert ${seed}, Zug ${d.turn}`); throw e; }
      games++; turns += d.turn; reasons[d.reason] = (reasons[d.reason] || 0) + 1;
      if (w === first) firstWins++;
      if (a !== b) wins[w === 0 ? a : b]++;
      if (s < 3) { // Wiederherstellung aus Startwert + Antworten
        const r = new Duel({ ...opts, replay: d.answers });
        const w2 = await r.run();
        if (w2 !== w || r.turn !== d.turn || r.players[0].life !== d.players[0].life) throw new Error('Wiederholung weicht ab');
      }
    }
  }
  const per = N * (names.length - 1) * 2;
  console.log(`${games} Duelle, ø ${(turns / games).toFixed(1)} Züge, Startspieler gewinnt ${(100 * firstWins / games).toFixed(0)} %, ${Date.now() - t0} ms`);
  for (const n of names) console.log(`  ${DECKS[n].name}: ${(100 * wins[n] / per).toFixed(0)} % Siege gegen andere Decks`);
  console.log('  Ende durch:', reasons);
  const never = Object.values(CARDS).filter((c) => (c.effects || []).length && !used[c.id]).map((c) => c.name);
  console.log('  Nie aktiviert:', never.join(', ') || 'keine');
})().catch((e) => { console.error(e); process.exit(1); });
