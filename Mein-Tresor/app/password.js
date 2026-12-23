// Passwort-Generator und Stärke-Schätzung.
import { WORDS } from './words.js';

const SETS = {
  upper: 'ABCDEFGHJKLMNPQRSTUVWXYZ',
  lower: 'abcdefghijkmnopqrstuvwxyz',
  digits: '23456789',
  symbols: '!@#$%&*+-=?_',
};

// Gleichverteilte Zufallszahl von 0 bis max-1.
export function randomInt(max) {
  const limit = Math.floor(0x100000000 / max) * max;
  const buf = new Uint32Array(1);
  do crypto.getRandomValues(buf); while (buf[0] >= limit);
  return buf[0] % max;
}
const pick = (list) => list[randomInt(list.length)];

export function generatePassword({ length = 16, upper = true, lower = true, digits = true, symbols = true } = {}) {
  let sets = Object.entries({ upper, lower, digits, symbols }).filter(([, on]) => on).map(([k]) => SETS[k]);
  if (!sets.length) sets = [SETS.lower];
  const all = sets.join('');
  // Verwerfen statt nachbessern: so bleibt jedes gültige Passwort gleich wahrscheinlich.
  for (;;) {
    const pw = Array.from({ length }, () => pick(all)).join('');
    if (sets.every((s) => [...pw].some((c) => s.includes(c)))) return pw;
  }
}

export const generatePassphrase = ({ words = 5, separator = '-' } = {}) =>
  Array.from({ length: words }, () => pick(WORDS)).join(separator);

const known = new Set([...WORDS, 'passwort', 'password', 'hallo', 'geheim', 'schatz', 'mama', 'papa', 'sommer', 'winter',
  'berlin', 'admin', 'login', 'test', 'love', 'liebe', 'qwertz', 'qwerty', 'asdf', 'ipad', 'iphone', 'apple']);
const longest = 12;

// Grobe Schätzung in Bit. Wörter, Jahreszahlen, Wiederholungen und Reihen zählen wenig.
export function estimateBits(pw) {
  const lower = pw.toLowerCase();
  let pool = 0;
  if (/[a-zäöüß]/.test(pw)) pool += 26;
  if (/[A-ZÄÖÜ]/.test(pw)) pool += 26;
  if (/\d/.test(pw)) pool += 10;
  if (/[^A-Za-zÄÖÜäöüß\d]/.test(pw)) pool += 20;
  const perChar = Math.log2(pool || 1);
  let bits = 0;
  for (let i = 0; i < pw.length;) {
    let word = 0;
    for (let n = Math.min(longest, pw.length - i); n >= 4; n--) {
      if (known.has(lower.slice(i, i + n))) { word = n; break; }
    }
    if (word) { bits += Math.min(12.9, word * perChar); i += word; continue; }
    if (/^(19|20)\d\d/.test(pw.slice(i))) { bits += 6; i += 4; continue; }
    const step = i ? lower.charCodeAt(i) - lower.charCodeAt(i - 1) : 9;
    // Trennzeichen zwischen Wörtern sind leicht zu erraten.
    bits += Math.abs(step) <= 1 ? 1 : /[-_. ]/.test(pw[i]) ? 1 : perChar;
    i++;
  }
  return bits;
}

export function strength(pw) {
  const bits = estimateBits(pw);
  if (!pw) return { level: 0, label: '' };
  if (bits < 36) return { level: 1, label: 'Schwach' };
  if (bits < 56) return { level: 2, label: 'Mittel' };
  if (bits < 76) return { level: 3, label: 'Gut' };
  return { level: 4, label: 'Sehr gut' };
}
