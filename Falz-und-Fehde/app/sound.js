/* Falz & Fehde: Geräusche und Musik, vollständig im Browser erzeugt (WebAudio). */
(function (root) {
  const FF = (root.FF = root.FF || {});
  let ctx = null; let sfxBus; let musicBus; let noise; let timer = null; let beat = 0; let nextAt = 0;
  const on = { sfx: true, music: true };

  function start() {
    if (ctx) { ctx.resume(); return; }
    const AC = root.AudioContext || root.webkitAudioContext;
    if (!AC) return;
    try {
      ctx = new AC();
      sfxBus = ctx.createGain(); sfxBus.gain.value = 0.5; sfxBus.connect(ctx.destination);
      musicBus = ctx.createGain(); musicBus.gain.value = 0.16;
      const delay = ctx.createDelay(1); delay.delayTime.value = 0.42;
      const back = ctx.createGain(); back.gain.value = 0.3;
      musicBus.connect(ctx.destination); musicBus.connect(delay); delay.connect(back); back.connect(delay); back.connect(ctx.destination);
      noise = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
      const data = noise.getChannelData(0);
      for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
      setMusic(on.music);
    } catch { ctx = null; }
  }

  /** Papierrascheln: gefiltertes Rauschen mit wandernder Tonhöhe. */
  function rustle(t, len, f0, f1, vol, q = 1.2) {
    const s = ctx.createBufferSource(); s.buffer = noise; s.loop = true;
    const f = ctx.createBiquadFilter(); f.type = 'bandpass'; f.Q.value = q;
    f.frequency.setValueAtTime(f0, t); f.frequency.exponentialRampToValueAtTime(f1, t + len);
    const g = ctx.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + len * 0.2); g.gain.exponentialRampToValueAtTime(0.001, t + len);
    s.connect(f); f.connect(g); g.connect(sfxBus); s.start(t, Math.random() * 0.5); s.stop(t + len + 0.02);
  }
  function tone(bus, t, freq, len, vol, type = 'triangle', to = freq) {
    const o = ctx.createOscillator(); o.type = type;
    o.frequency.setValueAtTime(freq, t); o.frequency.exponentialRampToValueAtTime(to, t + len);
    const g = ctx.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + 0.008); g.gain.exponentialRampToValueAtTime(0.0008, t + len);
    o.connect(g); g.connect(bus); o.start(t); o.stop(t + len + 0.02);
  }

  const FX = {
    draw: (t) => rustle(t, 0.14, 1800, 4200, 0.5),
    place: (t) => { rustle(t, 0.1, 2600, 900, 0.7); tone(sfxBus, t + 0.04, 150, 0.12, 0.4, 'sine', 70); },
    fold: (t) => { rustle(t, 0.09, 3200, 5200, 0.6); rustle(t + 0.1, 0.12, 1500, 3000, 0.5); },
    cut: (t) => { rustle(t, 0.07, 6000, 3000, 0.9, 4); tone(sfxBus, t, 2600, 0.07, 0.16, 'square', 1700); rustle(t + 0.13, 0.16, 5200, 1800, 0.7); },
    hit: (t) => { tone(sfxBus, t, 190, 0.24, 0.8, 'sine', 48); rustle(t, 0.13, 900, 300, 0.7); },
    heal: (t) => [523, 659, 880].forEach((f, i) => tone(sfxBus, t + i * 0.07, f, 0.35, 0.2)),
    spell: (t) => [440, 587, 698].forEach((f, i) => tone(sfxBus, t + i * 0.05, f, 0.3, 0.17)),
    trap: (t) => [392, 311, 233].forEach((f, i) => tone(sfxBus, t + i * 0.07, f, 0.3, 0.2)),
    fuse: (t) => [220, 277, 330, 440, 554].forEach((f, i) => tone(sfxBus, t + i * 0.08, f, 0.6, 0.2)),
    win: (t) => [392, 494, 587, 784, 988].forEach((f, i) => tone(sfxBus, t + i * 0.13, f, 0.8, 0.25)),
    lose: (t) => [330, 294, 247, 196].forEach((f, i) => tone(sfxBus, t + i * 0.2, f, 0.9, 0.25)),
  };
  function play(name) {
    if (!ctx || !on.sfx || !FX[name]) return;
    FX[name](ctx.currentTime + 0.01);
  }

  // Musik: gezupfte Töne über einem langsamen 5/4-Bass, laufend neu gewürfelt.
  const SCALE = [0, 2, 3, 5, 7, 9, 10]; // dorisch
  const BASS = [0, 3, 4, 0, 5, 3, 6, 4];
  const hz = (step, oct) => 146.83 * 2 ** (oct + Math.floor(step / 7) + SCALE[((step % 7) + 7) % 7] / 12);
  let walk = 4;
  function schedule() {
    while (nextAt < ctx.currentTime + 0.4) {
      const bar = Math.floor(beat / 10) % BASS.length;
      const inBar = beat % 10;
      const base = BASS[bar];
      if (inBar === 0) tone(musicBus, nextAt, hz(base, -1), 2.4, 0.8, 'sine');
      if (inBar === 6) tone(musicBus, nextAt, hz(base + 4, -1), 1.6, 0.45, 'sine');
      const strong = [0, 3, 6, 8].includes(inBar);
      if (Math.random() < (strong ? 0.72 : 0.2)) {
        walk = Math.max(0, Math.min(11, walk + [-2, -1, -1, 1, 1, 2][Math.floor(Math.random() * 6)]));
        const step = strong ? base + [0, 2, 4, 7][Math.floor(Math.random() * 4)] : walk;
        tone(musicBus, nextAt, hz(step, 1), 1.1, 0.34, 'triangle');
      }
      nextAt += 0.31;
      beat++;
    }
  }
  function setMusic(v) {
    on.music = v;
    clearInterval(timer); timer = null;
    if (v && ctx) { nextAt = ctx.currentTime + 0.1; timer = setInterval(schedule, 120); }
  }
  root.document?.addEventListener('visibilitychange', () => { if (ctx) (document.hidden ? ctx.suspend() : ctx.resume()); });

  FF.sound = { start, play, on, setMusic, setSfx: (v) => { on.sfx = v; } };
})(typeof globalThis !== 'undefined' ? globalThis : window);
