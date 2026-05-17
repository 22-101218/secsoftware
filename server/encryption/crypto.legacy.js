/**
 * LEGACY server-side AES-256-GCM module.
 *
 * Kept ONLY for the /api/security/try-server-decrypt demo endpoint, which
 * proves that the server cannot decrypt E2EE messages — it has no private key
 * and the ciphertext was produced with a per-message AES key wrapped under
 * the recipient's RSA public key, not under ENCRYPTION_KEY.
 *
 * No active route uses encrypt() anymore — encryption happens client-side.
 */

const crypto = require('crypto');

const ALGORITHM = 'aes-256-gcm';
const IV_LENGTH = 12;

function getEncryptionKey() {
  const key = process.env.ENCRYPTION_KEY;
  if (!key) throw new Error('ENCRYPTION_KEY is not set');
  if (key.length !== 64) throw new Error('ENCRYPTION_KEY must be 64 hex chars');
  return Buffer.from(key, 'hex');
}

function encrypt(plaintext) {
  const key = getEncryptionKey();
  const iv = crypto.randomBytes(IV_LENGTH);
  const cipher = crypto.createCipheriv(ALGORITHM, key, iv);
  let encrypted = cipher.update(plaintext, 'utf8', 'hex');
  encrypted += cipher.final('hex');
  const authTag = cipher.getAuthTag();
  return { ciphertext: encrypted, iv: iv.toString('hex'), authTag: authTag.toString('hex') };
}

function decrypt(ciphertext, ivHex, authTagHex) {
  const key = getEncryptionKey();
  const iv = Buffer.from(ivHex, 'hex');
  const authTag = Buffer.from(authTagHex, 'hex');
  const decipher = crypto.createDecipheriv(ALGORITHM, key, iv);
  decipher.setAuthTag(authTag);
  let decrypted = decipher.update(ciphertext, 'hex', 'utf8');
  decrypted += decipher.final('utf8');
  return decrypted;
}

module.exports = { encrypt, decrypt };
