// Entsperren mit Touch ID / Face ID über einen Passkey mit PRF-Erweiterung (ab iPadOS 18).
import { toB64, fromB64 } from './crypto.js';

const PRF_INPUT = new TextEncoder().encode('mein-tresor/entsperren/v1');
const rnd = (n) => crypto.getRandomValues(new Uint8Array(n));

export async function available() {
  try {
    return !!window.PublicKeyCredential
      && await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
  } catch { return false; }
}

export async function evaluate(credentialId) {
  const cred = await navigator.credentials.get({
    publicKey: {
      challenge: rnd(32),
      allowCredentials: [{ type: 'public-key', id: fromB64(credentialId), transports: ['internal'] }],
      userVerification: 'required',
      extensions: { prf: { eval: { first: PRF_INPUT } } },
    },
  });
  const out = cred.getClientExtensionResults().prf?.results?.first;
  if (!out) throw new Error('prf-unsupported');
  return new Uint8Array(out);
}

export async function register() {
  const cred = await navigator.credentials.create({
    publicKey: {
      challenge: rnd(32),
      rp: { name: 'Mein Tresor' },
      user: { id: rnd(16), name: 'Mein Tresor', displayName: 'Mein Tresor' },
      pubKeyCredParams: [{ type: 'public-key', alg: -7 }, { type: 'public-key', alg: -257 }],
      authenticatorSelection: { authenticatorAttachment: 'platform', residentKey: 'required', userVerification: 'required' },
      extensions: { prf: { eval: { first: PRF_INPUT } } },
    },
  });
  const ext = cred.getClientExtensionResults().prf;
  if (!ext?.enabled && !ext?.results?.first) throw new Error('prf-unsupported');
  return toB64(cred.rawId);
}
