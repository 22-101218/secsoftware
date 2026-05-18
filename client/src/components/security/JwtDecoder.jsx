import InfoButton from './InfoButton';

function b64UrlDecode(s) {
  try {
    const pad = s.length % 4 === 2 ? '==' : s.length % 4 === 3 ? '=' : '';
    return atob((s + pad).replace(/-/g, '+').replace(/_/g, '/'));
  } catch {
    return null;
  }
}

export default function JwtDecoder() {
  const token = localStorage.getItem('token');
  if (!token) {
    return (
      <div style={{
        background: 'rgba(28,28,28,0.5)', border: '1px solid var(--border-color)',
        borderRadius: 8, padding: 12, color: 'var(--text-muted)',
      }}>
        No JWT in memory — log in to inspect a token.
      </div>
    );
  }
  const parts = token.split('.');
  if (parts.length !== 3) {
    return (
      <div style={{ color: 'var(--text-danger)' }}>Token is not a 3-part JWT.</div>
    );
  }

  const headerRaw = b64UrlDecode(parts[0]) || '';
  const payloadRaw = b64UrlDecode(parts[1]) || '';
  let prettyPayload = payloadRaw;
  let expiryLine = '';
  try {
    const decoded = JSON.parse(payloadRaw);
    prettyPayload = JSON.stringify(decoded, null, 2);
    if (typeof decoded.exp === 'number') {
      const ms = decoded.exp * 1000;
      const diff = ms - Date.now();
      if (diff <= 0) {
        expiryLine = 'EXPIRED';
      } else {
        const h = Math.floor(diff / 3_600_000);
        const m = Math.floor((diff % 3_600_000) / 60_000);
        expiryLine = `Expires in ${h}h ${m}m`;
      }
    }
  } catch { /* keep raw */ }

  const sigPreview = parts[2].length > 32 ? parts[2].slice(0, 32) + '…' : parts[2];

  const Block = ({ label, content, mono = true }) => (
    <>
      <div style={{ color: 'var(--accent-secondary)', fontSize: 11, fontWeight: 700, letterSpacing: 0.6, marginTop: 12 }}>
        {label}
      </div>
      <pre style={{
        background: 'var(--bg-primary)', color: mono ? 'var(--text-primary)' : 'var(--text-muted)',
        fontFamily: 'monospace', fontSize: 11.5, padding: 8, borderRadius: 6,
        margin: '4px 0', whiteSpace: 'pre-wrap', wordBreak: 'break-all', lineHeight: 1.4,
      }}>{content}</pre>
    </>
  );

  return (
    <div style={{
      background: 'rgba(28,28,28,0.5)', border: '1px solid var(--border-color)',
      borderRadius: 8, padding: 12,
    }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 4, marginBottom: -8 }}>
        <strong style={{ color: 'var(--text-primary)', fontSize: 13 }}>JWT Decoder</strong>
        <InfoButton infoKey="jwt" />
      </div>
      <Block label="HEADER" content={headerRaw} />
      <Block label="PAYLOAD" content={prettyPayload} />
      <Block label="SIGNATURE" content={sigPreview} mono={false} />
      <p style={{ color: 'var(--text-muted)', fontSize: 11.5, margin: '6px 0 0', lineHeight: 1.4 }}>
        HS256 over base64url(header).base64url(payload) using the server's secret. Only the server can verify it.
      </p>
      {expiryLine && (
        <div style={{
          marginTop: 10, display: 'inline-block', padding: '6px 10px', borderRadius: 6,
          color: expiryLine === 'EXPIRED' ? 'var(--text-danger)' : 'var(--accent-primary)',
          background: expiryLine === 'EXPIRED' ? 'rgba(239,68,68,0.15)' : 'rgba(255,45,139,0.15)',
          border: `1px solid ${expiryLine === 'EXPIRED' ? 'var(--text-danger)' : 'var(--accent-primary)'}`,
          fontWeight: 700, fontSize: 12,
        }}>{expiryLine}</div>
      )}
    </div>
  );
}
