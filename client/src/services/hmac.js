/**
 * HMAC-SHA256 request signing — mirror of server/middleware/hmacVerify.js
 * and flutter_client/lib/services/hmac_service.dart.
 *
 * Payload format: METHOD + "\n" + PATH + "\n" + JSON_BODY + "\n" + TIMESTAMP_MS
 */

function hexToBytes(hex) {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.substr(i * 2, 2), 16);
  }
  return out;
}

function bytesToHex(bytes) {
  return Array.from(new Uint8Array(bytes))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

/**
 * Returns a hex HMAC-SHA256 signature for the given request.
 * @param {string} secretHex - hex-encoded user HMAC secret
 * @param {string} method - HTTP method (GET, POST, ...)
 * @param {string} path - request path WITHOUT query string (e.g. "/api/users")
 * @param {string} body - JSON body string (or empty)
 * @param {number} timestampMs - milliseconds since epoch
 */
export async function signRequest({ secretHex, method, path, body, timestampMs }) {
  const enc = new TextEncoder();
  const keyData = hexToBytes(secretHex);
  const key = await crypto.subtle.importKey(
    'raw',
    keyData,
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign']
  );
  const payload = `${method.toUpperCase()}\n${path}\n${body || ''}\n${timestampMs}`;
  const sig = await crypto.subtle.sign('HMAC', key, enc.encode(payload));
  return bytesToHex(sig);
}
