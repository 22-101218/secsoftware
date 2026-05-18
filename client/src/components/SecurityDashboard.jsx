import { useState, useEffect } from 'react';
import { useSocket } from '../context/SocketContext';
import { securityAPI } from '../services/api';
import E2EE from '../services/e2ee';
import TabAttacks from './security/TabAttacks';
import TabCoverage from './security/TabCoverage';
import JwtDecoder from './security/JwtDecoder';
import InfoButton from './security/InfoButton';

/**
 * SecurityDashboard — Live security audit report with CIA-triad + E2EE keypair showcase
 */
export default function SecurityDashboard({ onClose }) {
  const { socket } = useSocket();
  const [report, setReport] = useState(null);
  const [snapshot, setSnapshot] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [expandedLog, setExpandedLog] = useState(null);

  // Live demo state
  const [demoInput, setDemoInput] = useState('Hello E2EE world!');
  const [demoOut, setDemoOut] = useState(null);
  const [demoRecovered, setDemoRecovered] = useState(null);
  const [demoError, setDemoError] = useState(null);

  // Server-decrypt attempt
  const [serverAttempt, setServerAttempt] = useState(null);

  // Top-level tab navigation: 0 Dashboard, 1 Crypto, 2 Attacks, 3 Auth, 4 Database, 5 Coverage
  // For now Dashboard hosts the legacy content; new tabs are dedicated panels.
  const [activeTab, setActiveTab] = useState(0);

  // In-page modal for the Reset E2EE Keys flow (replaces window.confirm / alert).
  const [resetModal, setResetModal] = useState(null); // null | 'confirm' | 'done' | 'error'
  const [resetMsg, setResetMsg] = useState('');

  // Socket status tracking
  const [socketStatus, setSocketStatus] = useState({ connected: false, latency: 0, rooms: [] });
  const [onlineCount, setOnlineCount] = useState(0);

  const fetchReport = async () => {
    setLoading(true);
    setError('');
    try {
      const [r, s] = await Promise.all([
        securityAPI.getReport(),
        securityAPI.getDbSnapshot(),
      ]);
      setReport(r.data.report);
      setSnapshot(s.data.snapshot);
    } catch (err) {
      setError('Failed to load security report');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => { fetchReport(); }, []);

  // Socket status tracking
  useEffect(() => {
    if (!socket) return;
    const updateStatus = () => {
      setSocketStatus({
        connected: socket.connected,
        latency: socket.io?.engine?.transport?.pollInterval || 0,
        rooms: Object.keys(socket.rooms || {}),
      });
    };
    updateStatus();
    socket.on('connect', updateStatus);
    socket.on('disconnect', updateStatus);
    socket.on('online-users', (users) => setOnlineCount(users?.length || 0));
    return () => {
      socket.off('connect', updateStatus);
      socket.off('disconnect', updateStatus);
      socket.off('online-users');
    };
  }, [socket]);

  // Auto-refresh every 3 seconds (silent — doesn't toggle loading spinner)
  const [lastRefreshed, setLastRefreshed] = useState(null);
  useEffect(() => {
    const tick = async () => {
      try {
        const [r, s] = await Promise.all([
          securityAPI.getReport(),
          securityAPI.getDbSnapshot(),
        ]);
        setReport(r.data.report);
        setSnapshot(s.data.snapshot);
        setLastRefreshed(new Date());
      } catch { /* silent */ }
    };
    const id = setInterval(tick, 3000);
    return () => clearInterval(id);
  }, []);

  // ----- Live E2EE Demo -----
  const runDemo = async () => {
    setDemoError(null);
    setDemoRecovered(null);
    setDemoOut(null);
    try {
      if (!E2EE.hasKeys) throw new Error('No keys in memory — log out and log back in.');
      const aesKey = E2EE.randomBytes(32);
      const parts = await E2EE.aesGcmEncryptParts(aesKey, new TextEncoder().encode(demoInput));
      const wrapped = await E2EE.rsaOaepEncrypt(E2EE.publicKey, aesKey);
      setDemoOut({
        aesKeyHex: E2EE.bytesToHex(aesKey),
        iv: parts.iv,
        ciphertext: parts.ciphertext,
        authTag: parts.authTag,
        wrapped,
        pubJwkPreview: E2EE.publicKeyJwk?.slice(0, 100) + '…',
      });
      const unwrapped = await E2EE.rsaOaepDecrypt(E2EE.privateKey, wrapped);
      const pt = await E2EE.aesGcmDecryptParts({
        keyBytes: unwrapped,
        ciphertextB64: parts.ciphertext,
        ivB64: parts.iv,
        authTagB64: parts.authTag,
      });
      setDemoRecovered(new TextDecoder().decode(pt));
    } catch (e) {
      setDemoError(e.message);
    }
  };

  const tryServerDecrypt = async (messageId) => {
    setServerAttempt(null);
    try {
      const res = await securityAPI.tryServerDecrypt(messageId);
      setServerAttempt(res.data);
    } catch (e) {
      setServerAttempt({ serverAttempt: { ok: false, error: e.message } });
    }
  };

  // Open the in-page confirmation modal. The actual wipe runs only after the
  // user confirms inside the styled dialog (no OS-level window.confirm).
  const resetE2EEKeys = () => setResetModal('confirm');

  const doResetE2EEKeys = () => {
    try {
      localStorage.removeItem('userKeys');
      localStorage.removeItem('userPublicKey');
      setResetMsg('E2EE keys cleared. Please log out and log back in to generate new keys.');
      setResetModal('done');
    } catch (e) {
      setResetMsg('Error resetting keys: ' + (e.message || String(e)));
      setResetModal('error');
    }
  };

  const StatusBadge = ({ status }) => (
    <span className={`sec-badge ${status === 'ACTIVE' ? 'green' : status === 'WARNING' ? 'yellow' : 'red'}`}>
      {status}
    </span>
  );

  const CheckRow = ({ label, value, ok }) => (
    <div className="sec-check-row">
      <span className="sec-check-icon" style={{color: ok ? 'var(--accent-primary)' : 'var(--text-danger)', fontWeight: 700, fontSize: 11}}>{ok ? 'OK' : '!'}</span>
      <span className="sec-check-label">{label}</span>
      <span className="sec-check-value">{String(value)}</span>
    </div>
  );

  const eventIcons = {
    REGISTER: '+', LOGIN_SUCCESS: 'IN', LOGIN_FAILED: 'X', LOGOUT: 'OUT',
    MESSAGE_SENT: '>', REPLAY_BLOCKED: '!', RATE_LIMITED: '~',
    GROUP_CREATED: 'G+', GROUP_MESSAGE_SENT: 'G>',
  };

  const eventColors = {
    REGISTER: '#53bdeb', LOGIN_SUCCESS: '#00a884', LOGIN_FAILED: '#ef4444',
    MESSAGE_SENT: '#8b5cf6', REPLAY_BLOCKED: '#f97316', RATE_LIMITED: '#eab308',
  };

  const formatTime = (ts) => {
    const d = new Date(ts);
    return d.toLocaleString([], { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit', second: '2-digit' });
  };

  // Generate written explanation for an audit log entry
  const explainEvent = (log) => {
    const time = formatTime(log.timestamp);
    const user = log.username ? `User "${log.username}"` : 'An unknown user';
    const ip = log.ip || 'unknown IP';

    switch (log.event) {
      case 'REGISTER':
        return `${user} created a new account at ${time} from IP ${ip}. Their password was securely hashed using the bcrypt algorithm with ${log.details?.saltRounds || 12} salt rounds before being stored. The original plaintext password was never saved to the database.`;

      case 'LOGIN_SUCCESS':
        return `${user} successfully authenticated at ${time} from IP ${ip}. Their password was verified against the stored bcrypt hash using a timing-safe comparison. A new JWT token was issued with a 24-hour expiration.`;

      case 'LOGIN_FAILED':
        return `A failed login attempt was recorded at ${time} from IP ${ip} for email "${log.details?.email || 'unknown'}". Reason: ${log.details?.reason || 'unknown'}. The system returned a generic error message to prevent user enumeration.`;

      case 'MESSAGE_SENT': {
        const enc = log.details?.encryption;
        if (enc) {
          return `${user} sent an encrypted message at ${time}. The plaintext was encrypted using ${enc.algorithm} with a randomly generated 12-byte IV. The resulting ciphertext (${enc.ciphertextLength} characters) was stored in the database along with the IV and a 128-bit authentication tag for integrity verification. The original plaintext was NOT stored in the database (plaintextStored: ${enc.plaintextStored ? 'true' : 'false'}). Nonce "${log.details?.nonce}" ensures this message cannot be replayed.`;
        }
        return `${user} sent a message at ${time}. Encryption details were not captured for this entry.`;
      }

      case 'REPLAY_BLOCKED':
        return `A potential replay attack was blocked at ${time} from IP ${ip}. Reason: ${log.details?.reason || 'unknown'}. The nonce "${log.details?.nonce || 'N/A'}" was either already used or the timestamp was outside the 30-second validity window. This is the replay protection system working as intended.`;

      case 'GROUP_CREATED':
        return `${user} created a new group at ${time}.`;

      case 'GROUP_MESSAGE_SENT':
        return `${user} sent an encrypted group message at ${time}.`;

      default:
        return `Event "${log.event}" occurred at ${time} from IP ${ip}.`;
    }
  };

  return (
    <div className="modal-overlay" onClick={onClose}>
      <div className="security-dashboard" onClick={(e) => e.stopPropagation()}>
        <div className="sec-header">
          <div>
            <h2>Security Report</h2>
            <p className="sec-sub">
              <span style={{
                display: 'inline-block', width: 8, height: 8, borderRadius: '50%',
                background: 'var(--accent-primary)', marginRight: 6, animation: 'pulse 1.5s infinite',
              }} />
              LIVE · auto-refresh every 3s
              {lastRefreshed && (
                <span style={{ marginLeft: 8, opacity: 0.7 }}>
                  · last update {lastRefreshed.toLocaleTimeString()}
                </span>
              )}
            </p>
          </div>
          <div className="sec-header-actions">
            <button className="sec-refresh-btn" onClick={fetchReport} disabled={loading}>Refresh</button>
            <button className="sec-close-btn" onClick={onClose}>Close</button>
          </div>
        </div>

        {/* TAB STRIP */}
        <div style={{
          display: 'flex', gap: 4, padding: '0 16px', borderBottom: '1px solid var(--border-color)',
          background: 'var(--bg-secondary)', overflowX: 'auto',
        }}>
          {['Dashboard', 'Attacks', 'JWT Decoder', 'Coverage'].map((label, i) => (
            <button
              key={i}
              onClick={() => setActiveTab(i)}
              style={{
                background: 'transparent', border: 'none', cursor: 'pointer',
                padding: '12px 14px', fontSize: 13, fontWeight: 600, whiteSpace: 'nowrap',
                color: activeTab === i ? 'var(--accent-primary)' : 'var(--text-secondary)',
                borderBottom: activeTab === i ? '2px solid var(--accent-primary)' : '2px solid transparent',
                marginBottom: -1,
              }}
            >
              {label}
            </button>
          ))}
        </div>

        {/* TAB CONTENT */}
        {activeTab === 1 && <TabAttacks />}
        {activeTab === 2 && (
          <div style={{ padding: 16 }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 4, marginBottom: 10 }}>
              <strong style={{ color: 'var(--text-primary)', fontSize: 15 }}>JWT Decoder</strong>
              <InfoButton infoKey="jwt" />
            </div>
            <JwtDecoder />
          </div>
        )}
        {activeTab === 3 && <TabCoverage onJump={(i) => {
          // Map Flutter tab indices (0..5) to React tabs:
          // 0 Overview -> 0 Dashboard, 1 Crypto -> 0 Dashboard, 2 Attacks -> 1,
          // 3 Auth -> 2 (JWT), 4 Database -> 0 Dashboard, 5 Coverage -> 3
          const map = [0, 0, 1, 2, 0, 3];
          setActiveTab(map[i] ?? 0);
        }} />}

        {activeTab === 0 && (loading ? (
          <div className="sec-loading"><div className="spinner" /> Loading report...</div>
        ) : error ? (
          <div className="sec-error">{error}</div>
        ) : report ? (
          <div className="sec-content">

            {/* CIA TRIAD CHECKLIST */}
            <div className="sec-section" style={{ background: 'rgba(255,45,139,0.05)', border: '1px solid rgba(255,45,139,0.25)', borderRadius: 10 }}>
              <h3>CIA Triad Compliance</h3>
              <p className="sec-explanation">
                Confidentiality: Messages encrypted end-to-end with AES-256-GCM. Server has no access to plaintext.
                Integrity: HMAC-SHA256 signatures on every request + GCM auth tags on messages prevent tampering.
                Availability: Live socket updates, rate limiting prevents abuse, and redundant auth methods ensure reliable access.
              </p>
              <div className="sec-cia-grid">
                <div className="sec-cia-item">
                  <div className="sec-cia-emoji" style={{fontSize: 28, fontWeight: 800, color: 'var(--accent-primary)', lineHeight: 1}}>C</div>
                  <div className="sec-cia-label">Confidentiality</div>
                  <div className="sec-cia-check">E2EE on all messages</div>
                  <div className="sec-cia-detail">AES-256-GCM + RSA-OAEP</div>
                </div>
                <div className="sec-cia-item">
                  <div className="sec-cia-emoji" style={{fontSize: 28, fontWeight: 800, color: 'var(--accent-primary)', lineHeight: 1}}>I</div>
                  <div className="sec-cia-label">Integrity</div>
                  <div className="sec-cia-check">HMAC + GCM auth tags</div>
                  <div className="sec-cia-detail">HMAC-SHA256 on requests</div>
                </div>
                <div className="sec-cia-item">
                  <div className="sec-cia-emoji" style={{fontSize: 28, fontWeight: 800, color: 'var(--accent-primary)', lineHeight: 1}}>A</div>
                  <div className="sec-cia-label">Availability</div>
                  <div className="sec-cia-check">Live socket connected</div>
                  <div className="sec-cia-detail">{onlineCount} users online</div>
                </div>
              </div>
            </div>

            {/* MY KEYPAIR CARD */}
            <div className="sec-section" style={{ background: 'rgba(255,128,171,0.06)', border: '1px solid rgba(255,128,171,0.25)', borderRadius: 10, padding: 14 }}>
              <h3>Your E2EE Keypair</h3>
              <p className="sec-explanation">
                Your 2048-bit RSA keypair is generated on login. The public key is stored on the server so others can wrap their messages to you.
                Your private key is encrypted with PBKDF2(password) and stored encrypted on the server — only your browser can decrypt it.
              </p>
              <div className="sec-keypair-card">
                <div className="sec-keypair-row">
                  <span className="sec-keypair-label">Public Key Status</span>
                  <span style={{ color: E2EE.publicKey ? '#00a884' : '#ef4444' }}>
                    {E2EE.publicKey ? 'Loaded in memory' : 'Not loaded'}
                  </span>
                </div>
                <div className="sec-keypair-row">
                  <span className="sec-keypair-label">Private Key Status</span>
                  <span style={{ color: E2EE.privateKey ? '#00a884' : '#ef4444' }}>
                    {E2EE.privateKey ? 'Loaded in memory' : 'Not loaded'}
                  </span>
                </div>
                <div className="sec-keypair-row">
                  <span className="sec-keypair-label">Key Size</span>
                  <span>2048-bit RSA</span>
                </div>
                <div className="sec-keypair-row">
                  <span className="sec-keypair-label">Server Storage</span>
                  <span>PBKDF2-encrypted private key + plaintext public key</span>
                </div>
                {E2EE.hasKeys && (
                  <button
                    onClick={resetE2EEKeys}
                    style={{
                      marginTop: 12,
                      width: '100%',
                      padding: '8px 12px',
                      background: 'rgba(239,68,68,0.2)',
                      color: '#ef4444',
                      border: '1px solid rgba(239,68,68,0.4)',
                      borderRadius: 6,
                      cursor: 'pointer',
                      fontSize: 12,
                      fontWeight: 500,
                    }}
                    onMouseEnter={(e) => e.target.style.background = 'rgba(239,68,68,0.3)'}
                    onMouseLeave={(e) => e.target.style.background = 'rgba(239,68,68,0.2)'}
                  >
                    Reset E2EE Keys
                  </button>
                )}
              </div>
            </div>

            {/* LIVE SOCKET STATUS */}
            <div className="sec-section" style={{ background: socketStatus.connected ? 'rgba(255,45,139,0.05)' : 'rgba(239,68,68,0.06)', border: `1px solid ${socketStatus.connected ? 'rgba(255,45,139,0.25)' : 'rgba(239,68,68,0.3)'}`, borderRadius: 10, padding: 14 }}>
              <h3>Live Socket Connection</h3>
              <div className="sec-socket-status">
                <div className="sec-socket-row">
                  <span className="sec-socket-label">Status</span>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                    <span style={{
                      width: 8,
                      height: 8,
                      borderRadius: '50%',
                      background: socketStatus.connected ? '#00a884' : '#ef4444',
                      animation: socketStatus.connected ? 'pulse 1.5s infinite' : 'none',
                    }} />
                    <span style={{ color: socketStatus.connected ? '#00a884' : '#ef4444' }}>
                      {socketStatus.connected ? 'Connected' : 'Disconnected'}
                    </span>
                  </div>
                </div>
                <div className="sec-socket-row">
                  <span className="sec-socket-label">Online Users</span>
                  <span>{onlineCount}</span>
                </div>
                <div className="sec-socket-row">
                  <span className="sec-socket-label">Joined Rooms</span>
                  <span>{socketStatus.rooms.length} room{socketStatus.rooms.length !== 1 ? 's' : ''}</span>
                </div>
                {socketStatus.rooms.length > 0 && (
                  <div className="sec-socket-row">
                    <span className="sec-socket-label">Room IDs</span>
                    <code style={{ fontSize: 11, maxHeight: 60, overflow: 'auto' }}>
                      {socketStatus.rooms.join(', ')}
                    </code>
                  </div>
                )}
              </div>
            </div>

            {/* System */}
            <div className="sec-section">
              <h3>System Status</h3>
              <p className="sec-explanation">
                The server is using {report.system.database}. Running for {report.system.uptime} on Node.js {report.system.nodeVersion}.
                All user data, encrypted messages, and audit logs are persisted in Postgres via Supabase. With RLS disabled, access control is enforced in the Node.js layer (JWT + HMAC + replay protection).
              </p>
              <CheckRow label="Database" value={report.system.database} ok />
              <CheckRow label="Node.js" value={report.system.nodeVersion} ok />
              <CheckRow label="Uptime" value={report.system.uptime} ok />
            </div>

            {/* Users */}
            <div className="sec-section">
              <h3>Users</h3>
              <p className="sec-explanation">
                There {report.users.total === 1 ? 'is' : 'are'} {report.users.total} registered user{report.users.total !== 1 ? 's' : ''} in the system.
                Currently {report.users.online} {report.users.online === 1 ? 'is' : 'are'} online and {report.users.offline} {report.users.offline === 1 ? 'is' : 'are'} offline.
                Each user's password is stored as a bcrypt hash — never in plaintext.
              </p>
              <div className="sec-stats">
                <div className="sec-stat"><span className="sec-stat-num">{report.users.total}</span><span className="sec-stat-label">Total</span></div>
                <div className="sec-stat"><span className="sec-stat-num green">{report.users.online}</span><span className="sec-stat-label">Online</span></div>
                <div className="sec-stat"><span className="sec-stat-num dim">{report.users.offline}</span><span className="sec-stat-label">Offline</span></div>
              </div>
            </div>

            {/* End-to-End Encryption */}
            <div className="sec-section">
              <h3>End-to-End Encryption <StatusBadge status={report.encryption.status} /></h3>
              <p className="sec-explanation">
                Messages are encrypted <strong>in your browser</strong> before being sent. The server only ever sees ciphertext.
                The scheme is hybrid: a fresh {report.encryption.keyLength || 'AES-256'} symmetric key is generated for each message and used to encrypt the body with {report.encryption.ivLength} IV and {report.encryption.authTagLength} GCM authentication tag. That symmetric key is then wrapped using each recipient's RSA-OAEP-2048 public key — for groups, one wrap per member (per-recipient envelope).
                Your private RSA key never leaves your device in plaintext: it is encrypted under a PBKDF2-derived key from your password before being uploaded, so the server cannot read it.
                {report.encryption.serverCanDecrypt === false
                  ? ' The server has cryptographically no way to read your messages.'
                  : ' Server-side decryption appears possible — E2EE may not be configured correctly.'}
              </p>
              <CheckRow label="Mode" value={report.encryption.mode || 'End-to-End'} ok />
              <CheckRow label="Algorithm" value={report.encryption.algorithm} ok />
              <CheckRow label="IV Length" value={report.encryption.ivLength} ok />
              <CheckRow label="Auth Tag" value={report.encryption.authTagLength} ok />
              <CheckRow label="Server can decrypt?" value={report.encryption.serverCanDecrypt ? 'YES' : 'NO'} ok={!report.encryption.serverCanDecrypt} />
              <CheckRow label="Private key storage" value={report.encryption.privateKeyStorage || ''} ok />
              <CheckRow label="Messages Encrypted" value={report.messages.allEncrypted || report.messages.total === 0 ? 'Yes' : 'No'} ok={report.messages.allEncrypted || report.messages.total === 0} />
              <CheckRow label="Plaintext in DB" value={report.messages.plaintextInDb ? 'YES' : 'No'} ok={!report.messages.plaintextInDb} />
              {report.messages.sampleCiphertext && (
                <div className="sec-ciphertext">
                  <span className="sec-check-label">Sample ciphertext from database:</span>
                  <code>{report.messages.sampleCiphertext}</code>
                </div>
              )}
            </div>

            {/* HMAC Request Signing */}
            {report.hmac && (
              <div className="sec-section">
                <h3>HMAC Request Signing <StatusBadge status={report.hmac.status} /></h3>
                <p className="sec-explanation">
                  Every authenticated API call is signed client-side with {report.hmac.algorithm} over METHOD + PATH + BODY + TIMESTAMP using a per-user secret issued at registration.
                  The server recomputes the signature with the stored secret and rejects requests whose signature does not match — proving the body was not modified by any party that lacks the per-user secret. Timestamps outside ±{report.hmac.windowSeconds}s are also rejected.
                  This is integrity on top of TLS + JWT: it stops a compromised proxy from rewriting your messages without breaking the cipher.
                </p>
                <CheckRow label="Algorithm" value={report.hmac.algorithm} ok />
                <CheckRow label="Headers" value={(report.hmac.signedHeaders || []).join(', ')} ok />
                <CheckRow label="Window" value={`±${report.hmac.windowSeconds}s`} ok />
              </div>
            )}

            {/* Live E2EE Demo */}
            <div className="sec-section">
              <h3>Live E2EE Demo</h3>
              <p className="sec-explanation">
                Type a message and watch the hybrid pipeline run in your browser. Nothing leaves this tab — this is the same math used for real messages.
              </p>
              <div style={{ display: 'flex', gap: 8, marginBottom: 10 }}>
                <input
                  value={demoInput}
                  onChange={(e) => setDemoInput(e.target.value)}
                  placeholder="Plaintext"
                  style={{ flex: 1, padding: '8px 10px', background: '#1f2c34', color: '#e9edef', border: '1px solid #2a3942', borderRadius: 6 }}
                />
                <button className="sec-refresh-btn" onClick={runDemo}>Encrypt → Decrypt</button>
              </div>
              {demoError && <div className="sec-error">{demoError}</div>}
              {demoOut && (
                <div className="audit-encryption-proof">
                  <div className="audit-detail-row"><span className="audit-detail-key">1. AES-256 key</span><code className="audit-code">{demoOut.aesKeyHex}</code></div>
                  <div className="audit-detail-row"><span className="audit-detail-key">2. IV (12 bytes)</span><code className="audit-code">{demoOut.iv}</code></div>
                  <div className="audit-detail-row"><span className="audit-detail-key">3. AES-GCM ciphertext</span><code className="audit-code">{demoOut.ciphertext}</code></div>
                  <div className="audit-detail-row"><span className="audit-detail-key">4. GCM auth tag</span><code className="audit-code">{demoOut.authTag}</code></div>
                  <div className="audit-detail-row"><span className="audit-detail-key">5. Your public key (JWK)</span><code className="audit-code">{demoOut.pubJwkPreview}</code></div>
                  <div className="audit-detail-row"><span className="audit-detail-key">6. Wrapped key (RSA-OAEP)</span><code className="audit-code">{demoOut.wrapped}</code></div>
                  {demoRecovered && (
                    <div className="audit-detail-row" style={{ background: 'rgba(0,168,132,0.15)', padding: 8, borderRadius: 6 }}>
                      <span className="audit-detail-key">Recovered</span>
                      <span style={{ color: '#e9edef' }}>{demoRecovered}</span>
                    </div>
                  )}
                </div>
              )}
            </div>

            {/* Database Snapshot */}
            {snapshot && (
              <div className="sec-section">
                <h3>Database Snapshot</h3>
                <p className="sec-explanation">
                  Real rows from the Postgres tables. Notice: no plaintext passwords (just bcrypt hashes — redacted), no plaintext private keys (just AES-GCM blobs), and no plaintext messages (just ciphertext + a JSON map of RSA-wrapped symmetric keys).
                </p>

                <h4 style={{ color: '#53bdeb', fontSize: 13, marginTop: 12 }}>users table (latest 5)</h4>
                {(snapshot.users || []).map((u) => (
                  <div key={u.id} className="audit-entry" style={{ cursor: 'default' }}>
                    {Object.entries(u).map(([k, v]) => (
                      <div key={k} className="audit-detail-row">
                        <span className="audit-detail-key">{k}</span>
                        <code className="audit-code">{v === null ? 'null' : String(v)}</code>
                      </div>
                    ))}
                  </div>
                ))}

                <h4 style={{ color: '#53bdeb', fontSize: 13, marginTop: 12 }}>messages table (latest 5)</h4>
                {(snapshot.messages || []).length === 0 && (
                  <div className="empty-list-msg">No messages yet — send one then refresh.</div>
                )}
                {(snapshot.messages || []).map((m) => (
                  <div key={m.id} className="audit-entry" style={{ cursor: 'default' }}>
                    {Object.entries(m).map(([k, v]) => {
                      let display;
                      if (k === 'encrypted_keys' && v && typeof v === 'object') {
                        display = JSON.stringify(v).slice(0, 120) + '…';
                      } else if (typeof v === 'string' && v.length > 80) {
                        display = v.slice(0, 80) + '…';
                      } else {
                        display = v === null ? 'null' : String(v);
                      }
                      return (
                        <div key={k} className="audit-detail-row">
                          <span className="audit-detail-key">{k}</span>
                          <code className="audit-code">{display}</code>
                        </div>
                      );
                    })}
                  </div>
                ))}

                {false && serverAttempt && serverAttempt.serverAttempt && (
                  <div style={{
                    marginTop: 12, padding: 12, borderRadius: 8,
                    background: serverAttempt.serverAttempt.ok ? 'rgba(239,68,68,0.15)' : 'rgba(0,168,132,0.15)',
                    border: `1px solid ${serverAttempt.serverAttempt.ok ? '#ef4444' : '#00a884'}`,
                  }}>
                    <strong style={{ color: serverAttempt.serverAttempt.ok ? '#ef4444' : '#00a884' }}>
                      {serverAttempt.serverAttempt.ok ? 'Server CAN decrypt — E2EE broken!' : 'Server CANNOT decrypt — E2EE works'}
                    </strong>
                    <p style={{ marginTop: 6, color: '#e9edef', fontSize: 13 }}>
                      {serverAttempt.serverAttempt.explanation || serverAttempt.serverAttempt.error}
                    </p>
                  </div>
                )}
              </div>
            )}

            {/* Authentication */}
            <div className="sec-section">
              <h3>Authentication</h3>
              <p className="sec-explanation">
                Users authenticate using {report.authentication.method}. Upon successful login, the server issues a signed token that expires after {report.authentication.tokenExpiry}.
                The token contains only the user's ID — no sensitive data like passwords or emails.
                Passwords are hashed with {report.authentication.passwordHashing} before storage. The bcrypt algorithm is intentionally slow, making brute-force password cracking impractical.
                {report.authentication.passwordsSecure
                  ? ' A database check confirms that stored passwords are properly hashed (start with "$2a$" or "$2b$").'
                  : ''}
              </p>
              <CheckRow label="Method" value={report.authentication.method} ok />
              <CheckRow label="Token Expiry" value={report.authentication.tokenExpiry} ok />
              <CheckRow label="Password Hashing" value={report.authentication.passwordHashing} ok />
              <CheckRow label="Passwords Secure" value={report.authentication.passwordsSecure ? 'Yes (bcrypt)' : 'Unknown'} ok={report.authentication.passwordsSecure} />
            </div>

            {/* Replay Protection */}
            <div className="sec-section">
              <h3>Replay Protection <StatusBadge status={report.replayProtection.status} /></h3>
              <p className="sec-explanation">
                Every message includes a UUID v4 nonce (a unique random identifier) and a timestamp.
                The server rejects messages if: (1) the nonce has already been used (duplicate = possible replay attack), or (2) the timestamp is older than 30 seconds (stale = captured and delayed message).
                {report.replayProtection.totalMessages > 0
                  ? ` Out of ${report.replayProtection.totalMessages} messages, ${report.replayProtection.totalNonces} unique nonces were found. ${report.replayProtection.allUnique ? 'All nonces are unique — no replays detected.' : 'Some nonces may be duplicated.'}`
                  : ' No messages processed yet.'}
              </p>
              <CheckRow label="Method" value={report.replayProtection.method} ok />
              <CheckRow label="Total Messages" value={report.replayProtection.totalMessages} ok />
              <CheckRow label="Unique Nonces" value={report.replayProtection.totalNonces} ok />
              <CheckRow label="All Unique" value={report.replayProtection.allUnique ? 'Yes' : 'No'} ok={report.replayProtection.allUnique} />
            </div>

            {/* Rate Limiting */}
            <div className="sec-section">
              <h3>Rate Limiting <StatusBadge status={report.rateLimiting.status} /></h3>
              <p className="sec-explanation">
                Authentication endpoints are limited to {report.rateLimiting.authEndpoints}. The limit is tracked per user (email + IP combination), so locking one account does not affect other accounts — even on the same network.
                General API endpoints are limited to {report.rateLimiting.generalEndpoints} to prevent denial-of-service attacks.
                When the limit is exceeded, the server responds with HTTP 429 (Too Many Requests).
              </p>
              <CheckRow label="Auth Endpoints" value={report.rateLimiting.authEndpoints} ok />
              <CheckRow label="General Endpoints" value={report.rateLimiting.generalEndpoints} ok />
            </div>

            {/* Headers */}
            <div className="sec-section">
              <h3>HTTP Headers <StatusBadge status={report.headers.helmet} /></h3>
              <p className="sec-explanation">
                The Helmet.js middleware automatically sets security-related HTTP headers on every response.
                "X-Content-Type-Options: {report.headers.contentTypeOptions}" prevents browsers from MIME-type sniffing.
                "X-Frame-Options: {report.headers.frameOptions}" prevents the app from being embedded in iframes (clickjacking protection).
                CORS is restricted to the configured client URL only — requests from any other origin are blocked.
              </p>
              <CheckRow label="Helmet.js" value={report.headers.helmet} ok />
              <CheckRow label="CORS" value={report.headers.cors} ok />
              <CheckRow label="Content-Type-Options" value={report.headers.contentTypeOptions} ok />
              <CheckRow label="Frame Options" value={report.headers.frameOptions} ok />
            </div>

            {/* Input Validation */}
            <div className="sec-section">
              <h3>Input Validation <StatusBadge status={report.inputValidation.status} /></h3>
              <p className="sec-explanation">
                All user input is validated and sanitized using {report.inputValidation.library} before processing.
                Password policy enforces: {report.inputValidation.passwordPolicy}.
                Usernames must be 3-30 characters (alphanumeric + underscores). Emails are normalized. Messages are limited to 5000 characters.
                This prevents NoSQL injection, XSS attacks, and malformed data from reaching the database.
              </p>
              <CheckRow label="Library" value={report.inputValidation.library} ok />
              <CheckRow label="Password Policy" value={report.inputValidation.passwordPolicy} ok />
            </div>

            {/* AUDIT LOG */}
            {report.auditLog && (
              <div className="sec-section">
                <h3>Activity Log ({report.auditLog.totalEvents} events)</h3>
                <p className="sec-explanation">
                  Every security-relevant operation is recorded below. This includes user registrations, login attempts (successful and failed), messages sent (with encryption proof), and any blocked replay attacks.
                  Click on any entry to expand it and see the full technical details, including cryptographic evidence that encryption was applied.
                  Logs are automatically deleted after 7 days to conserve storage.
                </p>

                {/* Event count summary */}
                <div className="audit-summary">
                  {Object.entries(report.auditLog.eventCounts).map(([event, count]) => (
                    <div key={event} className="audit-count-chip" style={{ borderColor: eventColors[event] || '#666' }}>
                      <span>{eventIcons[event] || '📌'}</span>
                      <span className="audit-count-label">{event.replace(/_/g, ' ')}</span>
                      <span className="audit-count-num" style={{ color: eventColors[event] || '#ccc' }}>{count}</span>
                    </div>
                  ))}
                </div>

                {/* Timeline */}
                <div className="audit-timeline">
                  {report.auditLog.recentEvents.map((log, i) => (
                    <div
                      key={i}
                      className={`audit-entry ${expandedLog === i ? 'expanded' : ''}`}
                      onClick={() => setExpandedLog(expandedLog === i ? null : i)}
                    >
                      <div className="audit-entry-header">
                        <span className="audit-icon">{eventIcons[log.event] || '📌'}</span>
                        <span className="audit-event-name" style={{ color: eventColors[log.event] || '#ccc' }}>
                          {log.event.replace(/_/g, ' ')}
                        </span>
                        {log.username && <span className="audit-user">@{log.username}</span>}
                        <span className="audit-time">{formatTime(log.timestamp)}</span>
                      </div>

                      {expandedLog === i && (
                        <div className="audit-details">
                          {/* Written explanation */}
                          <p className="audit-explanation">{explainEvent(log)}</p>

                          {/* Technical details */}
                          {log.ip && (
                            <div className="audit-detail-row">
                              <span className="audit-detail-key">IP</span>
                              <span>{log.ip}</span>
                            </div>
                          )}
                          {Object.entries(log.details).map(([key, value]) => {
                            if (key === 'encryption') {
                              return (
                                <div key={key} className="audit-encryption-proof">
                                  <div className="audit-detail-row"><span className="audit-detail-key">Algorithm</span><span>{value.algorithm}</span></div>
                                  <div className="audit-detail-row"><span className="audit-detail-key">Ciphertext</span><code className="audit-code">{value.ciphertextPreview}</code></div>
                                  <div className="audit-detail-row"><span className="audit-detail-key">Cipher Length</span><span>{value.ciphertextLength} chars</span></div>
                                  <div className="audit-detail-row"><span className="audit-detail-key">IV</span><code className="audit-code">{value.iv}</code></div>
                                  <div className="audit-detail-row"><span className="audit-detail-key">Auth Tag</span><code className="audit-code">{value.authTag}</code></div>
                                  <div className="audit-detail-row">
                                    <span className="audit-detail-key">Plaintext Stored</span>
                                    <span style={{ color: value.plaintextStored ? '#ef4444' : '#00a884' }}>
                                      {value.plaintextStored ? 'YES' : 'NO'}
                                    </span>
                                  </div>
                                </div>
                              );
                            }
                            return (
                              <div key={key} className="audit-detail-row">
                                <span className="audit-detail-key">{key}</span>
                                <span>{typeof value === 'object' ? JSON.stringify(value) : String(value)}</span>
                              </div>
                            );
                          })}
                        </div>
                      )}
                    </div>
                  ))}
                  {report.auditLog.recentEvents.length === 0 && (
                    <div className="empty-list-msg">No events recorded yet. Start chatting!</div>
                  )}
                </div>
              </div>
            )}

            <div className="sec-footer">
              <p>Report generated: {new Date(report.generatedAt).toLocaleString()}</p>
              <p>Total messages: {report.messages.total} | All encrypted: {report.messages.allEncrypted || report.messages.total === 0 ? 'yes' : 'no'}</p>
            </div>
          </div>
        ) : null)}

        {/* RESET-KEYS IN-PAGE MODAL (replaces window.confirm + alert) */}
        {resetModal && (
          <div
            onClick={() => setResetModal(null)}
            style={{
              position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.65)',
              display: 'flex', alignItems: 'center', justifyContent: 'center',
              zIndex: 10000, padding: 16,
            }}
          >
            <div
              onClick={(e) => e.stopPropagation()}
              style={{
                background: 'var(--bg-secondary)', borderRadius: 12,
                padding: 22, maxWidth: 460, width: '100%',
                border: '1px solid var(--border-color)',
                boxShadow: '0 12px 50px rgba(0,0,0,0.55)',
              }}
            >
              <h3 style={{ color: 'var(--text-primary)', margin: '0 0 10px', fontSize: 16, fontWeight: 700 }}>
                {resetModal === 'confirm' ? 'Reset E2EE Keys?' : resetModal === 'done' ? 'Keys cleared' : 'Reset failed'}
              </h3>
              <p style={{ color: 'var(--text-secondary)', margin: '0 0 16px', fontSize: 13.5, lineHeight: 1.5 }}>
                {resetModal === 'confirm'
                  ? 'This will delete your local E2EE keys and force a re-login. Messages already on the server stay encrypted; you will not be able to decrypt past messages until you re-login.'
                  : resetMsg}
              </p>
              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
                {resetModal === 'confirm' ? (
                  <>
                    <button
                      onClick={() => setResetModal(null)}
                      style={{ background: 'var(--bg-tertiary)', color: 'var(--text-primary)', border: '1px solid var(--border-color)', padding: '8px 14px', borderRadius: 6, cursor: 'pointer', fontSize: 13, fontWeight: 600 }}
                    >Cancel</button>
                    <button
                      onClick={doResetE2EEKeys}
                      style={{ background: 'var(--text-danger)', color: '#fff', border: 'none', padding: '8px 14px', borderRadius: 6, cursor: 'pointer', fontSize: 13, fontWeight: 600 }}
                    >Reset Keys</button>
                  </>
                ) : (
                  <button
                    onClick={() => setResetModal(null)}
                    style={{ background: 'var(--accent-primary)', color: '#fff', border: 'none', padding: '8px 14px', borderRadius: 6, cursor: 'pointer', fontSize: 13, fontWeight: 600 }}
                  >OK</button>
                )}
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
