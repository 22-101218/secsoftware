/**
 * End-to-End Encryption (browser side, Web Crypto API).
 *
 * Same hybrid scheme as the Flutter client:
 *   - RSA-OAEP-2048 (SHA-256) keypair per user
 *   - AES-256-GCM symmetric key per message
 *   - PBKDF2-HMAC-SHA256 (120 000 iters) derives a KEK from password
 *
 * Keys travel as JWK JSON strings so the React and Flutter clients
 * interoperate.
 */

// ============================================================
// Helpers
// ============================================================
function b64(u8) {
  let s = '';
  for (const b of new Uint8Array(u8)) s += String.fromCharCode(b);
  return btoa(s);
}
function unb64(s) {
  const bin = atob(s);
  const u8 = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) u8[i] = bin.charCodeAt(i);
  return u8;
}
function concat(a, b) {
  const out = new Uint8Array(a.length + b.length);
  out.set(a, 0);
  out.set(b, a.length);
  return out;
}

// In-memory session keys
let _sessionPriv = null; // CryptoKey
let _sessionPub = null;  // CryptoKey
let _sessionPubJwk = null; // JSON string

export const E2EE = {
  get hasKeys() { return !!_sessionPriv && !!_sessionPub; },
  get publicKey() { return _sessionPub; },
  get privateKey() { return _sessionPriv; },
  get publicKeyJwk() { return _sessionPubJwk; },

  clearKeys() { _sessionPriv = null; _sessionPub = null; _sessionPubJwk = null; },

  // ----------------------------------------------------------
  // KEY GENERATION & SERIALIZATION
  // ----------------------------------------------------------
  async generateKeyPair() {
    const pair = await crypto.subtle.generateKey(
      { name: 'RSA-OAEP', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
      true,
      ['encrypt', 'decrypt']
    );
    return pair;
  },

  async exportPublicJwk(key) {
    const jwk = await crypto.subtle.exportKey('jwk', key);
    // Make algorithm/use explicit and strip key_ops for portability
    delete jwk.key_ops;
    delete jwk.ext;
    jwk.alg = 'RSA-OAEP-256';
    jwk.use = 'enc';
    return JSON.stringify(jwk);
  },

  async exportPrivateJwk(key) {
    const jwk = await crypto.subtle.exportKey('jwk', key);
    delete jwk.key_ops;
    delete jwk.ext;
    jwk.alg = 'RSA-OAEP-256';
    jwk.use = 'enc';
    return JSON.stringify(jwk);
  },

  async importPublicJwk(jwkJson) {
    const jwk = JSON.parse(jwkJson);
    return crypto.subtle.importKey(
      'jwk',
      jwk,
      { name: 'RSA-OAEP', hash: 'SHA-256' },
      true,
      ['encrypt']
    );
  },

  async importPrivateJwk(jwkJson) {
    const jwk = JSON.parse(jwkJson);
    return crypto.subtle.importKey(
      'jwk',
      jwk,
      { name: 'RSA-OAEP', hash: 'SHA-256' },
      true,
      ['decrypt']
    );
  },

  /** Loads keypair into the session. */
  async setKeyPair(pub, priv) {
    _sessionPub = pub;
    _sessionPriv = priv;
    _sessionPubJwk = await this.exportPublicJwk(pub);
  },

  // ----------------------------------------------------------
  // PBKDF2
  // ----------------------------------------------------------
  async derivePBKDF2(password, salt, iterations = 120000) {
    const baseKey = await crypto.subtle.importKey(
      'raw',
      new TextEncoder().encode(password),
      'PBKDF2',
      false,
      ['deriveBits']
    );
    const bits = await crypto.subtle.deriveBits(
      { name: 'PBKDF2', salt, iterations, hash: 'SHA-256' },
      baseKey,
      256
    );
    return new Uint8Array(bits);
  },

  // ----------------------------------------------------------
  // AES-256-GCM
  // ----------------------------------------------------------
  async aesGcmEncryptBlob(keyBytes, plaintextBytes) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'AES-GCM' }, false, ['encrypt']);
    const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv, tagLength: 128 }, key, plaintextBytes));
    // Pack iv|ct||tag (Web Crypto already appends tag at the end of ct)
    return b64(concat(iv, ct));
  },

  async aesGcmDecryptBlob(keyBytes, blobB64) {
    const blob = unb64(blobB64);
    const iv = blob.slice(0, 12);
    const body = blob.slice(12);
    const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'AES-GCM' }, false, ['decrypt']);
    const pt = await crypto.subtle.decrypt({ name: 'AES-GCM', iv, tagLength: 128 }, key, body);
    return new Uint8Array(pt);
  },

  /** Returns {ciphertext, iv, authTag} all base64 — separated for interop with Flutter. */
  async aesGcmEncryptParts(keyBytes, plaintextBytes) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'AES-GCM' }, false, ['encrypt']);
    const ctTag = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv, tagLength: 128 }, key, plaintextBytes));
    const tag = ctTag.slice(ctTag.length - 16);
    const ct = ctTag.slice(0, ctTag.length - 16);
    return { ciphertext: b64(ct), iv: b64(iv), authTag: b64(tag) };
  },

  async aesGcmDecryptParts({ keyBytes, ciphertextB64, ivB64, authTagB64 }) {
    const iv = unb64(ivB64);
    const ct = unb64(ciphertextB64);
    const tag = unb64(authTagB64);
    const combined = concat(ct, tag);
    const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'AES-GCM' }, false, ['decrypt']);
    const pt = await crypto.subtle.decrypt({ name: 'AES-GCM', iv, tagLength: 128 }, key, combined);
    return new Uint8Array(pt);
  },

  // ----------------------------------------------------------
  // RSA-OAEP-SHA256
  // ----------------------------------------------------------
  async rsaOaepEncrypt(pubKey, data) {
    const ct = await crypto.subtle.encrypt({ name: 'RSA-OAEP' }, pubKey, data);
    return b64(new Uint8Array(ct));
  },
  async rsaOaepDecrypt(privKey, b64Str) {
    const pt = await crypto.subtle.decrypt({ name: 'RSA-OAEP' }, privKey, unb64(b64Str));
    return new Uint8Array(pt);
  },

  // ----------------------------------------------------------
  // High-level: encrypt/decrypt a chat message
  // ----------------------------------------------------------
  async encryptMessage({ plaintext, recipientPublicKeys }) {
    const aesKey = crypto.getRandomValues(new Uint8Array(32));
    const parts = await this.aesGcmEncryptParts(aesKey, new TextEncoder().encode(plaintext));
    const encryptedKeys = {};
    for (const [userId, jwkJson] of Object.entries(recipientPublicKeys)) {
      const pub = await this.importPublicJwk(jwkJson);
      encryptedKeys[userId] = await this.rsaOaepEncrypt(pub, aesKey);
    }
    return { ...parts, encryptedKeys };
  },

  async decryptMessage({ myUserId, ciphertext, iv, authTag, encryptedKeys }) {
    if (!_sessionPriv) throw new Error('No private key loaded');
    const wrapped = encryptedKeys?.[myUserId];
    if (!wrapped) throw new Error('No envelope entry for current user');
    const aesKey = await this.rsaOaepDecrypt(_sessionPriv, wrapped);
    const pt = await this.aesGcmDecryptParts({
      keyBytes: aesKey,
      ciphertextB64: ciphertext,
      ivB64: iv,
      authTagB64: authTag,
    });
    return new TextDecoder().decode(pt);
  },

  // ----------------------------------------------------------
  // Private-key-at-rest protection (encrypted under PBKDF2(password))
  // ----------------------------------------------------------
  async encryptPrivateKeyForServer({ password, salt, privateKey }) {
    const kek = await this.derivePBKDF2(password, salt);
    const jwk = await this.exportPrivateJwk(privateKey);
    return this.aesGcmEncryptBlob(kek, new TextEncoder().encode(jwk));
  },

  async decryptPrivateKeyFromServer({ password, salt, blobB64 }) {
    const kek = await this.derivePBKDF2(password, salt);
    const jwkBytes = await this.aesGcmDecryptBlob(kek, blobB64);
    return this.importPrivateJwk(new TextDecoder().decode(jwkBytes));
  },

  randomBytes(n) {
    return crypto.getRandomValues(new Uint8Array(n));
  },

  bytesToHex(u8) {
    return Array.from(u8).map((b) => b.toString(16).padStart(2, '0')).join('');
  },

  b64,
  unb64,
};

export default E2EE;
