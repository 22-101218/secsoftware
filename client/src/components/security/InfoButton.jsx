import { useState } from 'react';
import { INFO, INFO_TITLE } from './infoCopy';

export default function InfoButton({ infoKey }) {
  const [open, setOpen] = useState(false);
  const text = INFO[infoKey] || `No description available for '${infoKey}'.`;
  const title = INFO_TITLE[infoKey] || infoKey;

  return (
    <>
      <button
        type="button"
        onClick={() => setOpen(true)}
        title="Learn more"
        style={{
          background: 'transparent',
          border: 'none',
          color: 'var(--text-muted)',
          cursor: 'pointer',
          padding: '0 4px',
          fontSize: 14,
          display: 'inline-flex',
          alignItems: 'center',
        }}
        aria-label={`More info: ${title}`}
      >
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
          <circle cx="12" cy="12" r="10" />
          <line x1="12" y1="16" x2="12" y2="12" />
          <line x1="12" y1="8" x2="12.01" y2="8" />
        </svg>
      </button>

      {open && (
        <div
          onClick={() => setOpen(false)}
          style={{
            position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.6)',
            display: 'flex', alignItems: 'center', justifyContent: 'center',
            zIndex: 9999, padding: 16,
          }}
        >
          <div
            onClick={(e) => e.stopPropagation()}
            style={{
              background: 'var(--bg-secondary)', borderRadius: 12,
              padding: 20, maxWidth: 480, width: '100%',
              border: '1px solid var(--border-color)',
              boxShadow: '0 10px 40px rgba(0,0,0,0.5)',
            }}
          >
            <h3 style={{ color: 'var(--text-primary)', margin: '0 0 10px 0', fontSize: 16, fontWeight: 700 }}>
              {title}
            </h3>
            <p style={{ color: 'var(--text-secondary)', margin: 0, fontSize: 13.5, lineHeight: 1.5 }}>
              {text}
            </p>
            <div style={{ marginTop: 16, textAlign: 'right' }}>
              <button
                onClick={() => setOpen(false)}
                style={{
                  background: 'var(--accent-primary)', color: '#fff',
                  border: 'none', padding: '8px 16px', borderRadius: 6,
                  cursor: 'pointer', fontWeight: 600, fontSize: 13,
                }}
              >
                Got it
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  );
}
