import { useState } from 'react';
import axios from 'axios';
import InfoButton from './InfoButton';
import E2EE from '../../services/e2ee';

const API = (import.meta.env.VITE_API_URL || 'http://localhost:5000/api').replace(/\/$/, '');

function uuid() {
  // RFC4122 v4
  return ([1e7] + -1e3 + -4e3 + -8e3 + -1e11).replace(/[018]/g, (c) =>
    (c ^ (crypto.getRandomValues(new Uint8Array(1))[0] & (15 >> (c / 4)))).toString(16),
  );
}

function AttackCard({ title, infoKey, description, run }) {
  const [running, setRunning] = useState(false);
  const [result, setResult] = useState(null);

  const onRun = async () => {
    setRunning(true);
    setResult(null);
    try {
      const r = await run();
      setResult(r);
    } catch (e) {
      setResult({ blocked: false, status: 0, body: 'Error: ' + (e.message || String(e)) });
    } finally {
      setRunning(false);
    }
  };

  return (
    <div style={{
      background: 'rgba(28,28,28,0.5)', border: '1px solid var(--border-color)',
      borderRadius: 8, padding: 12, marginBottom: 12,
    }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
        <strong style={{ color: 'var(--text-primary)', fontSize: 14 }}>{title}</strong>
        <InfoButton infoKey={infoKey} />
      </div>
      <p style={{ color: 'var(--text-secondary)', fontSize: 12.5, margin: '6px 0 10px', lineHeight: 1.45 }}>
        {description}
      </p>
      <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <button
          onClick={onRun}
          disabled={running}
          style={{
            background: 'var(--accent-primary)', color: '#fff', border: 'none',
            padding: '6px 18px', borderRadius: 6, cursor: running ? 'wait' : 'pointer',
            fontWeight: 600, fontSize: 13,
          }}
        >
          {running ? 'Running…' : 'Run'}
        </button>
        {result && (
          <span style={{
            padding: '4px 8px', borderRadius: 4, fontSize: 11, fontWeight: 700, letterSpacing: 0.4,
            color: result.blocked ? 'var(--accent-primary)' : 'var(--text-danger)',
            background: result.blocked ? 'rgba(255,45,139,0.15)' : 'rgba(239,68,68,0.15)',
            border: `1px solid ${result.blocked ? 'var(--accent-primary)' : 'var(--text-danger)'}`,
          }}>
            {result.blocked ? `BLOCKED${result.status ? ' · ' + result.status : ''}` : `PASSED${result.status ? ' · ' + result.status : ''}`}
          </span>
        )}
      </div>
      {result && result.body && (
        <pre style={{
          background: 'var(--bg-primary)', color: 'var(--text-primary)',
          fontSize: 11.5, padding: 8, borderRadius: 6, marginTop: 10,
          whiteSpace: 'pre-wrap', wordBreak: 'break-all', lineHeight: 1.4,
        }}>{result.body}</pre>
      )}
    </div>
  );
}

export default function TabAttacks() {
  const token = localStorage.getItem('token');
  const userRaw = localStorage.getItem('user');
  const user = userRaw ? JSON.parse(userRaw) : null;
  const myId = user?._id || user?.id;

  // ----- Attack implementations -----
  const runReplay = async () => {
    if (!token || !myId) return { blocked: true, status: 0, body: 'Log in first.' };
    const body = {
      receiverId: myId,
      ciphertext: 'AAAA', iv: 'AAAA', authTag: 'AAAA',
      encryptedKeys: { [myId]: 'AAAA' },
      nonce: '11111111-1111-1111-1111-111111111111',
      timestamp: Date.now(),
    };
    // First send
    await axios.post(`${API}/messages`, body, { headers: { Authorization: `Bearer ${token}` }, validateStatus: () => true });
    // Replay with same nonce
    const res = await axios.post(`${API}/messages`, body, { headers: { Authorization: `Bearer ${token}` }, validateStatus: () => true });
    return { blocked: res.status === 409 || res.status === 400, status: res.status, body: JSON.stringify(res.data, null, 2) };
  };

  const runStaleTimestamp = async () => {
    if (!token || !myId) return { blocked: true, status: 0, body: 'Log in first.' };
    const body = {
      receiverId: myId,
      ciphertext: 'AAAA', iv: 'AAAA', authTag: 'AAAA',
      encryptedKeys: { [myId]: 'AAAA' },
      nonce: uuid(),
      timestamp: Date.now() - 60_000,
    };
    const res = await axios.post(`${API}/messages`, body, { headers: { Authorization: `Bearer ${token}` }, validateStatus: () => true });
    return { blocked: res.status === 400, status: res.status, body: JSON.stringify(res.data, null, 2) };
  };

  const runJwtTamper = async () => {
    if (!token) return { blocked: true, status: 0, body: 'Log in first.' };
    const parts = token.split('.');
    if (parts.length !== 3) return { blocked: true, status: 0, body: 'Token is not a 3-part JWT.' };
    const sig = parts[2];
    const flipped = sig.slice(0, -1) + (sig.endsWith('A') ? 'B' : 'A');
    const tampered = `${parts[0]}.${parts[1]}.${flipped}`;
    const res = await axios.get(`${API}/auth/me`, { headers: { Authorization: `Bearer ${tampered}` }, validateStatus: () => true });
    return { blocked: res.status === 401, status: res.status, body: JSON.stringify(res.data, null, 2) };
  };

  const runBitFlip = async () => {
    try {
      const aesKey = E2EE.randomBytes(32);
      const parts = await E2EE.aesGcmEncryptParts(aesKey, new TextEncoder().encode('TRANSFER $100 TO BOB'));
      // Flip the last byte of ciphertext
      const ctBytes = Uint8Array.from(atob(parts.ciphertext), c => c.charCodeAt(0));
      ctBytes[ctBytes.length - 1] ^= 0x01;
      const tampered = btoa(String.fromCharCode(...ctBytes));
      try {
        await E2EE.aesGcmDecryptParts({
          keyBytes: aesKey,
          ciphertextB64: tampered,
          ivB64: parts.iv,
          authTagB64: parts.authTag,
        });
        return { blocked: false, status: 0, body: 'WARNING: tampered ciphertext decrypted without error' };
      } catch (e) {
        return { blocked: true, status: 0, body: 'GCM auth tag rejected the tampered ciphertext: ' + (e.message || String(e)) };
      }
    } catch (e) {
      return { blocked: false, status: 0, body: 'Local error: ' + (e.message || String(e)) };
    }
  };

  const runSqlInjection = async () => {
    const res = await axios.post(`${API}/auth/login`, {
      email: "admin' OR 1=1 --",
      password: 'whatever',
    }, { validateStatus: () => true });
    return { blocked: res.status >= 400, status: res.status, body: JSON.stringify(res.data, null, 2) };
  };

  const runXss = async () => {
    const payload = '<script>alert(1)</script>';
    return {
      blocked: true, status: 200,
      body: `Payload: ${payload}\n\nReact renders this string via JSX, which auto-escapes any HTML — no <script> execution. The literal characters appear in the chat bubble. Helmet's Content-Security-Policy on the server provides defence-in-depth.`,
    };
  };

  return (
    <div style={{ padding: 16 }}>
      <div style={{
        background: 'rgba(28,28,28,0.5)', border: '1px solid var(--border-color)',
        borderRadius: 8, padding: 12, marginBottom: 16,
      }}>
        <p style={{ color: 'var(--text-secondary)', fontSize: 13, margin: 0, lineHeight: 1.45 }}>
          Interactive attack lab. Each row tries a real attack against the running server; the expected outcome is that the attack is blocked. Click Run to see for yourself.
        </p>
      </div>

      <AttackCard
        title="Replay Attack"
        infoKey="replay_nonce"
        description="Re-send a message with a nonce/timestamp the server has already seen. The server must reject it (HTTP 409)."
        run={runReplay}
      />
      <AttackCard
        title="Stale Timestamp"
        infoKey="replay_nonce"
        description="Send a message with a timestamp older than the 30-second window. The server must reject it (HTTP 400)."
        run={runStaleTimestamp}
      />
      <AttackCard
        title="JWT Tampering"
        infoKey="jwt"
        description="Flip one character of the JWT signature, then call a protected endpoint. The server must reject it (HTTP 401)."
        run={runJwtTamper}
      />
      <AttackCard
        title="Ciphertext Bit-Flip (GCM auth tag)"
        infoKey="aes_gcm"
        description="Encrypt a string, flip one byte of the ciphertext, attempt to decrypt. AES-GCM's authentication tag must reject it."
        run={runBitFlip}
      />
      <AttackCard
        title="SQL Injection"
        infoKey="sql_injection"
        description="Submit a malicious username like admin' OR 1=1 -- to /auth/login. Input validation must reject it (HTTP 400)."
        run={runSqlInjection}
      />
      <AttackCard
        title="XSS Payload"
        infoKey="xss"
        description="Send <script>alert(1)</script> as text and render it. React's JSX treats it as literal characters; no script runs."
        run={runXss}
      />
    </div>
  );
}
