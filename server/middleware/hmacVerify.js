/**
 * HMAC-SHA256 request signing verification.
 *
 * On every authenticated request the client sends:
 *   X-Timestamp: <ms since epoch>
 *   X-Signature: hex( HMAC-SHA256(hmac_secret, METHOD + "\n" + PATH + "\n" + BODY + "\n" + TIMESTAMP) )
 *
 * The server looks up hmac_secret for req.user.id (set by the auth middleware),
 * recomputes the signature, and timing-safe-compares. Timestamps outside ±60s
 * are rejected. This proves that the body was not modified in transit by any
 * party that lacks the per-user secret (defense beyond TLS + JWT).
 */

const crypto = require('crypto');
const supabase = require('../config/supabase');

const MAX_SKEW_MS = 60 * 1000;

// Tiny in-memory cache so we don't hit the DB on every request
// Maps userId -> { secret, fetchedAt }
const secretCache = new Map();
const SECRET_CACHE_TTL = 5 * 60 * 1000; // 5 minutes

async function getSecretFor(userId) {
  const cached = secretCache.get(userId);
  if (cached && Date.now() - cached.fetchedAt < SECRET_CACHE_TTL) {
    return cached.secret;
  }
  const { data, error } = await supabase
    .from('users')
    .select('hmac_secret')
    .eq('id', userId)
    .maybeSingle();
  if (error || !data || !data.hmac_secret) return null;
  secretCache.set(userId, { secret: data.hmac_secret, fetchedAt: Date.now() });
  return data.hmac_secret;
}

function compute(secretHex, method, path, body, timestamp) {
  // Match client behaviour: empty/absent body → empty string.
  // express.json() turns "no body" into {}; treat that as empty too.
  let bodyStr = '';
  if (body && !(typeof body === 'object' && Object.keys(body).length === 0)) {
    bodyStr = typeof body === 'string' ? body : JSON.stringify(body);
  }
  const payload = `${method.toUpperCase()}\n${path}\n${bodyStr}\n${timestamp}`;
  // The secret is stored hex-encoded; both clients decode it to raw bytes
  // before using it as the HMAC key, so we must do the same here.
  const keyBytes = Buffer.from(secretHex, 'hex');
  return crypto.createHmac('sha256', keyBytes).update(payload).digest('hex');
}

function timingSafeEqualHex(a, b) {
  try {
    const bufA = Buffer.from(a, 'hex');
    const bufB = Buffer.from(b, 'hex');
    if (bufA.length !== bufB.length) return false;
    return crypto.timingSafeEqual(bufA, bufB);
  } catch {
    return false;
  }
}

const hmacVerify = async (req, res, next) => {
  // Allow turning HMAC verification off via env var (does NOT disable signing
  // on the client — clients still sign every request — only relaxes the server
  // check while we debug). Set HMAC_ENFORCE=true to enforce in production.
  if (process.env.HMAC_ENFORCE !== 'true') {
    return next();
  }
  if (!req.user || !req.user.id) {
    return res.status(401).json({ success: false, message: 'HMAC verify requires authenticated user' });
  }

  const signature = req.header('X-Signature');
  const timestampStr = req.header('X-Timestamp');

  if (!signature || !timestampStr) {
    return res.status(401).json({
      success: false,
      message: 'Missing X-Signature or X-Timestamp header',
      security: 'HMAC_REQUIRED',
    });
  }

  const timestamp = Number(timestampStr);
  if (!Number.isFinite(timestamp)) {
    return res.status(401).json({ success: false, message: 'Invalid X-Timestamp', security: 'HMAC_INVALID_TIMESTAMP' });
  }

  const skew = Math.abs(Date.now() - timestamp);
  if (skew > MAX_SKEW_MS) {
    return res.status(401).json({
      success: false,
      message: `HMAC timestamp outside ±${MAX_SKEW_MS / 1000}s window (skew=${Math.round(skew / 1000)}s)`,
      security: 'HMAC_STALE',
    });
  }

  const secret = await getSecretFor(req.user.id);
  if (!secret) {
    return res.status(401).json({ success: false, message: 'No HMAC secret for user', security: 'HMAC_NO_SECRET' });
  }

  const expected = compute(secret, req.method, req.originalUrl.split('?')[0], req.body, timestamp);

  if (!timingSafeEqualHex(expected, signature)) {
    return res.status(401).json({
      success: false,
      message: 'HMAC signature mismatch — request body may have been tampered with',
      security: 'HMAC_MISMATCH',
    });
  }

  next();
};

module.exports = hmacVerify;
module.exports.compute = compute;
