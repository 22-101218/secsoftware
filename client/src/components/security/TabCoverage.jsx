import InfoButton from './InfoButton';

const TOPICS = [
  {
    title: 'Confidentiality, Integrity, Authenticity (CIA)',
    status: 'ACTIVE',
    description: "The three guarantees a secure system must provide. This app addresses all three together: AES-256-GCM encryption keeps message bodies confidential, the same GCM auth tag plus a per-request HMAC enforces integrity, and JWT + HMAC together prove authenticity of every authenticated call.",
    infoKey: 'cia', jumpTo: 0, jumpLabel: 'Overview',
  },
  {
    title: 'Symmetric Encryption (AES-256-GCM)',
    status: 'ACTIVE',
    description: "Every message body is encrypted on the sender's device with a fresh 256-bit AES key in GCM mode before it leaves. The ciphertext, the 12-byte IV, and the 16-byte authentication tag are sent to the server as separate fields. The server stores all three but holds no key, so it cannot read the body. The Crypto tab's Live Demo encrypts a sentence you type and shows the same three values that get written to the database.",
    infoKey: 'aes_gcm', jumpTo: 1, jumpLabel: 'Crypto',
  },
  {
    title: 'Asymmetric Encryption (RSA-OAEP-2048)',
    status: 'ACTIVE',
    description: "Each user generates a 2048-bit RSA keypair on registration. The public key goes to the server; the private key is encrypted client-side with a PBKDF2-derived key from the password and stored as an opaque blob the server cannot read. When sending, the sender encrypts the AES key with each recipient's public key — only the recipient's private key can unwrap it.",
    infoKey: 'rsa_oaep', jumpTo: 1, jumpLabel: 'Crypto',
  },
  {
    title: 'Diffie–Hellman Key Exchange',
    status: 'DOCUMENTED',
    description: "DH lets two parties agree on a shared secret over a public channel. This app uses RSA-OAEP for the same purpose (wrapping the per-message AES key for each recipient). The trade-off: RSA is simpler but does not provide forward secrecy. A production messenger would replace RSA wrap with an ephemeral X25519 exchange and a key-ratchet protocol like Signal's.",
  },
  {
    title: 'Cryptographic Hashes & HMAC',
    status: 'ACTIVE',
    description: "Every authenticated API request carries an HMAC-SHA256 signature over the HTTP method, path, body, and timestamp. The server holds a separate 256-bit hmac_secret per user and recomputes the same hash to verify. A timing-safe comparison stops side-channel leaks. This catches body tampering that JWT alone cannot.",
    infoKey: 'hmac', jumpTo: 3, jumpLabel: 'Auth',
  },
  {
    title: 'SSL/TLS & HTTPS',
    status: 'DOCUMENTED',
    description: "The server sets Helmet's Strict-Transport-Security header to force HTTPS in production. The dev server runs over HTTP only for emulator/localhost convenience. In production, a TLS-terminating reverse proxy (Caddy, nginx, Cloudflare) would front the Node process and HSTS preload would prevent any HTTP fallback.",
    infoKey: 'helmet',
  },
  {
    title: 'Multi-Factor Authentication & Biometrics',
    status: 'OUT OF SCOPE',
    description: "Not implemented in this submission. Adding TOTP (Google Authenticator) would slot into the login flow as a second step after password verification: scan a QR code at registration, prompt for a 6-digit code on login, validate server-side with otplib. Biometric unlock on the Flutter side would use local_auth to gate access to the app itself.",
  },
  {
    title: 'Password Security & Hashing',
    status: 'ACTIVE',
    description: "Passwords are hashed with bcrypt at cost factor 12 before storage. The plaintext password is never persisted. The password policy (8+ chars, uppercase, lowercase, digit, special) is enforced both client-side as a visual strength meter and server-side with express-validator. The Attacks tab demonstrates that brute-forcing through the rate limiter is infeasible.",
    infoKey: 'bcrypt', jumpTo: 3, jumpLabel: 'Auth',
  },
  {
    title: 'Secure Session Management',
    status: 'ACTIVE',
    description: "Sessions are stateless JWTs valid for 24 hours, signed HS256 with a 32+ character server secret. The token rides in the Authorization header on every request and is re-verified by the protect middleware. The JWT Decoder card on the Auth tab shows the live token broken into header, payload, signature, and time-to-expiry.",
    infoKey: 'jwt', jumpTo: 3, jumpLabel: 'Auth',
  },
  {
    title: 'Packet Sniffing & MITM Defences',
    status: 'IMPLEMENTED',
    description: "An attacker on the wire sees only base64 ciphertext + RSA-wrapped envelope keys + an HMAC signature. Without the recipient's private RSA key the body is unreadable; without the sender's HMAC secret the request body cannot be modified. In production, TLS layers transport-level encryption on top, but the E2EE design is robust even without it.",
    infoKey: 'mitm',
  },
  {
    title: 'Replay Attack Mitigation',
    status: 'ACTIVE',
    description: "Every message includes a fresh UUID nonce and a millisecond timestamp. The server enforces nonce uniqueness via a database UNIQUE constraint and requires the timestamp to be within the last 30 seconds. The Attacks tab includes one-click demonstrations: replay a captured nonce → 409 Conflict; submit a stale timestamp → 400 Bad Request.",
    infoKey: 'replay_nonce', jumpTo: 2, jumpLabel: 'Attacks',
  },
  {
    title: 'API Security',
    status: 'ACTIVE',
    description: "Multiple layers: Helmet sets safe HTTP headers; CORS restricts origins to the configured client URL; express-rate-limit caps login attempts and general calls; express-validator rejects malformed input before it reaches business logic; protect middleware re-verifies JWT + HMAC on every authenticated route.",
    infoKey: 'rate_limit', jumpTo: 2, jumpLabel: 'Attacks',
  },
  {
    title: 'SQL Injection Prevention',
    status: 'ACTIVE',
    description: "Two layers: input validation rejects any username that is not strictly alphanumeric+underscore, and every database call uses Supabase's parameterised query API which treats every input as data, never as code. The Attacks tab includes a button that submits a classic injection payload as a username and shows the validator rejection.",
    infoKey: 'sql_injection', jumpTo: 2, jumpLabel: 'Attacks',
  },
  {
    title: 'Cross-Site Scripting (XSS) Defences',
    status: 'ACTIVE',
    description: "The Flutter chat renders strings via the Text widget, which has no HTML parser — there is no script-execution path at all. The React web client uses JSX, which auto-escapes any rendered value. Helmet's Content-Security-Policy on the server adds defence-in-depth. The Attacks tab demonstrates a <script> payload rendering as literal text.",
    infoKey: 'xss', jumpTo: 2, jumpLabel: 'Attacks',
  },
  {
    title: 'Threat Modelling (STRIDE)',
    status: 'DOCUMENTED',
    description: "STRIDE is Microsoft's six-category framework for cataloguing threats: Spoofing, Tampering, Repudiation, Information disclosure, Denial of service, Elevation of privilege. The STRIDE matrix at the bottom of this tab maps every category to the concrete mitigation in this app and links to where you can see it in action.",
    infoKey: 'stride',
  },
  {
    title: 'Memory Safety & Input Validation',
    status: 'ACTIVE',
    description: "Both Dart (Flutter client) and Node.js (server) are memory-safe languages with garbage collection — no buffer overflows, no use-after-free. On top of that, express-validator enforces strict types, lengths, formats, and character sets on every untrusted input before the request reaches a route handler. The Attacks tab demonstrates several reject paths.",
    jumpTo: 2, jumpLabel: 'Attacks',
  },
  {
    title: 'Fuzzing, SAST, DAST',
    status: 'DOCUMENTED',
    description: "These are three complementary program-analysis techniques. Fuzzing throws random/malformed inputs at a running program and watches for crashes. SAST analyses source code without executing it. DAST probes a running app from the outside, like an attacker would. A mature CI pipeline runs all three on every commit. This project does not currently include them but would integrate them via GitHub Actions in a follow-up.",
    infoKey: 'fuzzing_sast_dast',
  },
  {
    title: 'Access Control & Zero Trust',
    status: 'IMPLEMENTED',
    description: "No request is implicitly trusted. The protect middleware on every authenticated route re-checks the JWT signature and expiration, the HMAC body signature, and group membership when relevant. The Audit Log records every access. There is no \"internal\" path that bypasses these checks.",
    infoKey: 'zero_trust', jumpTo: 4, jumpLabel: 'Database',
  },
  {
    title: 'OS-Level Isolation & Sandboxing',
    status: 'OUT OF SCOPE',
    description: "Not in scope for this submission. In a production deployment the Node server would run in a Docker container with a minimal base image, dropped Linux capabilities, a read-only root filesystem, and a non-root user. SELinux/AppArmor policies would further constrain what the process can touch. These belong in the deployment story rather than the codebase.",
  },
];

const STRIDE = [
  ['Spoofing', 'Pretending to be another user.', 'JWT + HMAC sign every request; bcrypt password verification.', 3],
  ['Tampering', 'Modifying data in transit or at rest.', 'AES-GCM auth tags + HMAC body signature + DB unique constraints.', 1],
  ['Repudiation', 'Denying you took an action.', 'Append-only audit log records IP, user, event, and timestamp.', 4],
  ['Information Disclosure', 'Leaking message contents or credentials.', 'End-to-end encryption + bcrypt + redacted DB snapshot view.', 1],
  ['Denial of Service', 'Flooding the API to knock it offline.', 'express-rate-limit (5/15min auth, 100/15min general).', 2],
  ['Elevation of Privilege', 'Gaining rights beyond your account.', 'protect middleware re-checks JWT + HMAC + group membership on every call.', 2],
];

function statusStyle(status) {
  const map = {
    ACTIVE: { color: 'var(--accent-primary)', bg: 'rgba(255,45,139,0.15)' },
    IMPLEMENTED: { color: 'var(--accent-secondary)', bg: 'rgba(255,128,171,0.15)' },
    DOCUMENTED: { color: 'var(--text-muted)', bg: 'rgba(107,93,122,0.18)' },
    'OUT OF SCOPE': { color: 'var(--offline)', bg: 'rgba(107,93,122,0.18)' },
  };
  return map[status] || map.DOCUMENTED;
}

export default function TabCoverage({ onJump }) {
  return (
    <div style={{ padding: 16 }}>
      {TOPICS.map((t, i) => {
        const s = statusStyle(t.status);
        return (
          <div key={i} style={{
            background: 'rgba(28,28,28,0.5)', border: '1px solid var(--border-color)',
            borderRadius: 8, padding: 12, marginBottom: 12,
          }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
              <strong style={{ color: 'var(--text-primary)', fontSize: 14, flex: 1 }}>{t.title}</strong>
              {t.infoKey && <InfoButton infoKey={t.infoKey} />}
              <span style={{
                color: s.color, background: s.bg, border: `1px solid ${s.color}`,
                padding: '3px 8px', borderRadius: 4, fontSize: 10, fontWeight: 700, letterSpacing: 0.4,
              }}>{t.status}</span>
            </div>
            <p style={{ color: 'var(--text-secondary)', fontSize: 12.5, margin: '8px 0 0', lineHeight: 1.45 }}>
              {t.description}
            </p>
            {t.jumpTo != null && (
              <button
                onClick={() => onJump?.(t.jumpTo)}
                style={{
                  background: 'transparent', border: 'none', color: 'var(--accent-primary)',
                  cursor: 'pointer', padding: '6px 0 0', fontSize: 12, fontWeight: 600,
                }}
              >→ Jump to {t.jumpLabel}</button>
            )}
          </div>
        );
      })}

      <div style={{ display: 'flex', alignItems: 'center', gap: 4, margin: '20px 0 8px' }}>
        <strong style={{ color: 'var(--text-primary)', fontSize: 14 }}>STRIDE Threat Model</strong>
        <InfoButton infoKey="stride" />
      </div>
      <div style={{
        background: 'rgba(28,28,28,0.5)', border: '1px solid var(--border-color)',
        borderRadius: 8, padding: 12,
      }}>
        {STRIDE.map(([name, threat, mit, tab], i) => (
          <div key={i} style={{ marginBottom: i === STRIDE.length - 1 ? 0 : 12 }}>
            <div style={{ display: 'flex', alignItems: 'center' }}>
              <strong style={{ color: 'var(--accent-primary)', fontSize: 12.5, flex: 1 }}>{name}</strong>
              <button
                onClick={() => onJump?.(tab)}
                style={{
                  background: 'transparent', border: 'none', color: 'var(--accent-secondary)',
                  cursor: 'pointer', padding: 0, fontSize: 11,
                }}
              >Jump</button>
            </div>
            <div style={{ color: 'var(--text-muted)', fontSize: 11.5, fontStyle: 'italic' }}>{threat}</div>
            <div style={{ color: 'var(--text-secondary)', fontSize: 12, lineHeight: 1.35 }}>{mit}</div>
          </div>
        ))}
      </div>
    </div>
  );
}
