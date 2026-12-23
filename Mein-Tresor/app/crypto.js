// Verschlüsselung des Tresors. Nutzt nur die im Browser eingebaute WebCrypto-Schnittstelle.
//
// Ein zufälliger 256-Bit-Tresorschlüssel verschlüsselt alle Einträge (AES-256-GCM).
// Der Tresorschlüssel selbst liegt mehrfach verpackt vor: einmal mit dem Master-Passwort,
// einmal mit dem Notfallcode und auf Wunsch einmal mit Touch ID / Face ID.

export const FORMAT = 'mein-tresor';
export const ITERATIONS = 600000; // OWASP-Empfehlung für PBKDF2-HMAC-SHA256
const MAX_ITERATIONS = 5000000;

const enc = new TextEncoder();
const dec = new TextDecoder();
const random = (n) => crypto.getRandomValues(new Uint8Array(n));

export class WrongSecretError extends Error {}
export class InvalidFileError extends Error {}

export function toB64(bytes) {
  const u8 = new Uint8Array(bytes);
  let s = '';
  for (let i = 0; i < u8.length; i += 0x8000) s += String.fromCharCode(...u8.subarray(i, i + 0x8000));
  return btoa(s);
}
export const fromB64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

// iPad-Tastaturen ersetzen gerade Anführungszeichen und doppelte Striche gern durch
// typografische Zeichen. Das Master-Passwort muss trotzdem immer gleich ankommen.
export function normalizePassword(s) {
  return s.normalize('NFKC').replace(/[„“”«»]/g, '"').replace(/[‚‘’]/g, "'").replace(/-{2,}|[–—]/g, '-');
}

const B32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
export function newRecoveryCode() {
  const chars = [...random(25)].map((b) => B32[b & 31]).join(''); // 125 Bit
  return chars.match(/.{5}/g).join('-');
}
export function normalizeRecoveryCode(s) {
  return s.toUpperCase().replace(/O/g, '0').replace(/[IL]/g, '1').replace(/[^0-9A-Z]/g, '');
}

async function passwordKey(secret, salt, iterations) {
  const base = await crypto.subtle.importKey('raw', enc.encode(secret), 'PBKDF2', false, ['deriveKey']);
  return crypto.subtle.deriveKey(
    { name: 'PBKDF2', hash: 'SHA-256', salt, iterations },
    base, { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'],
  );
}

async function prfKey(prf, salt) {
  const base = await crypto.subtle.importKey('raw', prf, 'HKDF', false, ['deriveKey']);
  return crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt, info: enc.encode(FORMAT + '/passkey') },
    base, { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'],
  );
}

const aad = (purpose) => enc.encode(`${FORMAT}/1/${purpose}`);

async function seal(key, purpose, bytes) {
  const iv = random(12);
  const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: aad(purpose) }, key, bytes);
  return { iv: toB64(iv), ct: toB64(ct) };
}
async function open(key, purpose, box) {
  try {
    return new Uint8Array(await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: fromB64(box.iv), additionalData: aad(purpose) }, key, fromB64(box.ct),
    ));
  } catch {
    throw new WrongSecretError(purpose);
  }
}

const normalizers = { password: normalizePassword, recovery: normalizeRecoveryCode };

export async function wrap(rawKey, purpose, secret) {
  const salt = random(16);
  const key = await passwordKey(normalizers[purpose](secret), salt, ITERATIONS);
  return { salt: toB64(salt), iterations: ITERATIONS, ...(await seal(key, purpose, rawKey)) };
}
export async function unwrap(record, purpose, secret) {
  const w = record[purpose];
  const key = await passwordKey(normalizers[purpose](secret), fromB64(w.salt), w.iterations);
  return open(key, purpose, w);
}

export async function wrapWithPrf(rawKey, prf) {
  const salt = random(16);
  return { salt: toB64(salt), ...(await seal(await prfKey(prf, salt), 'passkey', rawKey)) };
}
export async function unwrapWithPrf(box, prf) {
  return open(await prfKey(prf, fromB64(box.salt)), 'passkey', box);
}

export const importVaultKey = (raw) =>
  crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt', 'decrypt']);

export const sealVault = (key, vault) => seal(key, 'vault', enc.encode(JSON.stringify(vault)));
export const openVault = async (key, box) => JSON.parse(dec.decode(await open(key, 'vault', box)));

export async function createRecord(password, recoveryCode, vault) {
  const raw = random(32);
  const key = await importVaultKey(raw);
  const record = {
    format: FORMAT, version: 1, rev: 1, savedAt: new Date().toISOString(),
    password: await wrap(raw, 'password', password),
    recovery: await wrap(raw, 'recovery', recoveryCode),
    vault: await sealVault(key, vault),
  };
  raw.fill(0);
  return { record, key };
}

// Die Sicherungsdatei enthält nur verschlüsselte Daten. Touch ID bleibt an das Gerät gebunden.
export function toBackup(record) {
  const { format, version, rev, savedAt, password, recovery, vault } = record;
  return JSON.stringify({ format, version, rev, savedAt, password, recovery, vault });
}

export function parseBackup(text) {
  let r;
  try { r = JSON.parse(text); } catch { throw new InvalidFileError('json'); }
  const b64 = (s) => typeof s === 'string' && /^[A-Za-z0-9+/]+={0,2}$/.test(s);
  const box = (b) => b && b64(b.iv) && b64(b.ct);
  const wrapped = (w) => box(w) && b64(w.salt) && Number.isInteger(w.iterations)
    && w.iterations >= ITERATIONS && w.iterations <= MAX_ITERATIONS;
  if (!r || r.format !== FORMAT || r.version !== 1 || !box(r.vault) || !wrapped(r.password) || !wrapped(r.recovery)) {
    throw new InvalidFileError('format');
  }
  return JSON.parse(toBackup({ ...r, rev: Number.isInteger(r.rev) ? r.rev : 1, savedAt: String(r.savedAt) }));
}
