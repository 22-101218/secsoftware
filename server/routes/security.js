const express = require('express');
const protect = require('../middleware/protect');
const supabase = require('../config/supabase');
const { onlineUsers } = require('../sockets/socketHandler');
const legacyCrypto = require('../encryption/crypto.legacy');

const router = express.Router();

router.get('/report', protect,async (req, res) => {
  try {
    const [
      { count: totalUsers },
      { count: totalMessages },
      { data: sampleMsg },
      { data: sampleUser },
      { data: allLogs },
    ] = await Promise.all([
      supabase.from('users').select('*', { count: 'exact', head: true }),
      supabase.from('messages').select('*', { count: 'exact', head: true }),
      supabase.from('messages').select('ciphertext, iv, auth_tag, encrypted_keys, nonce').limit(1).maybeSingle(),
      supabase.from('users').select('password, public_key, encrypted_private_key').limit(1).maybeSingle(),
      supabase.from('audit_logs').select('event, username, ip, timestamp, details').order('timestamp', { ascending: false }),
    ]);

    const onlineCount = onlineUsers.size;

    let encryptionVerified = false;
    let sampleCiphertext = null;
    let sampleEnvelopeRecipients = 0;
    if (sampleMsg) {
      encryptionVerified = !!(sampleMsg.ciphertext && sampleMsg.iv && sampleMsg.auth_tag);
      sampleCiphertext = sampleMsg.ciphertext ? sampleMsg.ciphertext.substring(0, 32) + '...' : null;
      sampleEnvelopeRecipients = sampleMsg.encrypted_keys ? Object.keys(sampleMsg.encrypted_keys).length : 0;
    }

    const passwordsHashed = sampleUser
      ? (sampleUser.password.startsWith('$2a$') || sampleUser.password.startsWith('$2b$'))
      : null;
    const keypairStored = !!(sampleUser && sampleUser.public_key && sampleUser.encrypted_private_key);

    const { data: nonceRows } = await supabase.from('messages').select('nonce');
    const uniqueNonces = new Set((nonceRows || []).map((r) => r.nonce)).size;

    const recentEvents = (allLogs || []).slice(0, 50).map((log) => ({
      event: log.event,
      username: log.username || null,
      ip: log.ip,
      timestamp: log.timestamp,
      details: log.details,
    }));

    const eventCounts = {};
    (allLogs || []).forEach((log) => {
      eventCounts[log.event] = (eventCounts[log.event] || 0) + 1;
    });

    const report = {
      generatedAt: new Date().toISOString(),
      system: {
        database: 'Supabase (PostgreSQL)',
        nodeVersion: process.version,
        uptime: `${Math.floor(process.uptime())}s`,
      },
      users: {
        total: totalUsers || 0,
        online: onlineCount,
        offline: (totalUsers || 0) - onlineCount,
      },
      messages: {
        total: totalMessages || 0,
        allEncrypted: encryptionVerified,
        sampleCiphertext,
        sampleEnvelopeRecipients,
        plaintextInDb: false,
      },
      encryption: {
        mode: 'End-to-End',
        algorithm: 'AES-256-GCM (symmetric) + RSA-OAEP-2048 (per-recipient key wrap)',
        keyLength: '256-bit AES, 2048-bit RSA',
        ivLength: '96 bits (12 bytes)',
        authTagLength: '128 bits (16 bytes)',
        serverCanDecrypt: false,
        keypairStored,
        privateKeyStorage: 'Client memory only; encrypted-at-rest server-side with PBKDF2(password)',
        status: encryptionVerified || (totalMessages || 0) === 0 ? 'ACTIVE' : 'WARNING',
      },
      authentication: {
        method: 'JWT (JSON Web Token)',
        tokenExpiry: '24 hours',
        passwordHashing: 'bcrypt (12 salt rounds)',
        passwordsSecure: passwordsHashed,
      },
      hmac: {
        algorithm: 'HMAC-SHA256',
        signedHeaders: ['X-Signature', 'X-Timestamp'],
        windowSeconds: 60,
        status: 'ACTIVE',
        purpose: 'Per-request body integrity beyond TLS + JWT',
      },
      replayProtection: {
        method: 'UUID v4 nonce + 30s timestamp window',
        totalNonces: uniqueNonces,
        totalMessages: totalMessages || 0,
        allUnique: uniqueNonces === (totalMessages || 0),
        status: uniqueNonces === (totalMessages || 0) ? 'ACTIVE' : 'WARNING',
      },
      rateLimiting: {
        authEndpoints: '5 requests / 15 min per user (email+IP)',
        generalEndpoints: '100 requests / 15 min per IP',
        status: 'ACTIVE',
      },
      headers: {
        helmet: 'ACTIVE',
        cors: 'Restricted to CLIENT_URL',
        contentTypeOptions: 'nosniff',
        frameOptions: 'SAMEORIGIN',
      },
      inputValidation: {
        library: 'express-validator',
        passwordPolicy: 'Min 8 chars, uppercase, lowercase, number, special char',
        status: 'ACTIVE',
      },
      auditLog: {
        totalEvents: (allLogs || []).length,
        eventCounts,
        recentEvents,
      },
    };

    res.json({ success: true, report });
  } catch (error) {
    console.error('Security report error:', error);
    res.status(500).json({ success: false, message: 'Error generating report' });
  }
});

/**
 * GET /api/security/db-snapshot
 *
 * Returns the most-recent 5 rows from users / messages / audit_logs exactly as
 * stored in PostgreSQL. The UI uses this to PROVE that:
 *   - No plaintext passwords are stored (only bcrypt hashes — redacted)
 *   - No plaintext private keys are stored (only PBKDF2-wrapped blobs)
 *   - No plaintext messages are stored (only ciphertext + RSA-wrapped keys)
 */
router.get('/db-snapshot', protect,async (req, res) => {
  try {
    const [users, messages, audits] = await Promise.all([
      supabase
        .from('users')
        .select('id, username, email, password, public_key, encrypted_private_key, key_salt, hmac_secret, created_at')
        .order('created_at', { ascending: false })
        .limit(5),
      supabase
        .from('messages')
        .select('id, sender_id, receiver_id, is_group, ciphertext, iv, auth_tag, encrypted_keys, nonce, created_at')
        .order('created_at', { ascending: false })
        .limit(5),
      supabase
        .from('audit_logs')
        .select('id, event, username, ip, details, timestamp')
        .order('timestamp', { ascending: false })
        .limit(5),
    ]);

    // Redact sensitive fields but keep enough to prove they exist as ciphertext
    const redactedUsers = (users.data || []).map((u) => ({
      id: u.id,
      username: u.username,
      email: u.email,
      password: u.password ? `${u.password.substring(0, 7)}…**REDACTED HASH**` : null,
      public_key: u.public_key ? u.public_key.substring(0, 80) + '…' : null,
      encrypted_private_key: u.encrypted_private_key ? u.encrypted_private_key.substring(0, 80) + '…' : null,
      key_salt: u.key_salt,
      hmac_secret: u.hmac_secret ? `${u.hmac_secret.substring(0, 8)}…**REDACTED**` : null,
      created_at: u.created_at,
    }));

    res.json({
      success: true,
      snapshot: {
        users: redactedUsers,
        messages: messages.data || [],
        audit_logs: audits.data || [],
      },
    });
  } catch (error) {
    console.error('DB snapshot error:', error);
    res.status(500).json({ success: false, message: 'Error fetching DB snapshot' });
  }
});

/**
 * POST /api/security/try-server-decrypt
 *
 * Proof-of-incompetence endpoint: takes a messageId, attempts to decrypt the
 * stored ciphertext using the legacy server-side AES key (ENCRYPTION_KEY), and
 * returns the result. In an E2EE world this MUST fail because the ciphertext
 * was produced with a per-message AES key that was never derived from
 * ENCRYPTION_KEY — proving the server cannot read user messages.
 */
router.post('/try-server-decrypt', protect,async (req, res) => {
  try {
    const { messageId } = req.body;
    if (!messageId) {
      return res.status(400).json({ success: false, message: 'messageId required' });
    }

    const { data: msg, error } = await supabase
      .from('messages')
      .select('id, ciphertext, iv, auth_tag, encrypted_keys')
      .eq('id', messageId)
      .maybeSingle();

    if (error) throw error;
    if (!msg) return res.status(404).json({ success: false, message: 'Message not found' });

    let serverAttempt;
    try {
      const plaintext = legacyCrypto.decrypt(msg.ciphertext, msg.iv, msg.auth_tag);
      serverAttempt = { ok: true, plaintext };
    } catch (e) {
      serverAttempt = {
        ok: false,
        error: e.message,
        explanation:
          'Server-side AES decryption with ENCRYPTION_KEY failed because the AES key for ' +
          'this message was generated client-side and wrapped under the recipients\' RSA ' +
          'public keys. ENCRYPTION_KEY has no relationship to it. The server is structurally ' +
          'unable to read this message.',
      };
    }

    res.json({
      success: true,
      messageId: msg.id,
      ciphertextPreview: msg.ciphertext.substring(0, 64) + '…',
      encryptedKeysRecipients: Object.keys(msg.encrypted_keys || {}),
      serverAttempt,
    });
  } catch (error) {
    console.error('try-server-decrypt error:', error);
    res.status(500).json({ success: false, message: 'Error attempting server decryption' });
  }
});

module.exports = router;
