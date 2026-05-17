const supabase = require('../config/supabase');
const { logAudit } = require('../helpers');

const MAX_MESSAGE_AGE_MS = 30 * 1000;

const replayProtection = async (req, res, next) => {
  try {
    const { nonce, timestamp } = req.body;

    const now = Date.now();
    const messageAge = now - timestamp;

    if (messageAge > MAX_MESSAGE_AGE_MS) {
      await logAudit(supabase, {
        event: 'REPLAY_BLOCKED',
        userId: req.user?.id,
        ip: req.ip,
        details: { nonce, timestamp, messageAge: `${Math.round(messageAge / 1000)}s`, reason: 'Timestamp too old' },
      });
      return res.status(400).json({
        success: false,
        message: `Message rejected: timestamp too old (${Math.round(messageAge / 1000)}s). Messages must be sent within ${MAX_MESSAGE_AGE_MS / 1000} seconds.`,
        security: 'REPLAY_PROTECTION: Timestamp validation failed',
      });
    }

    if (messageAge < -5000) {
      return res.status(400).json({
        success: false,
        message: 'Message rejected: timestamp is in the future.',
        security: 'REPLAY_PROTECTION: Future timestamp detected',
      });
    }

    const { data: existing } = await supabase
      .from('messages')
      .select('id')
      .eq('nonce', nonce)
      .maybeSingle();

    if (existing) {
      await logAudit(supabase, {
        event: 'REPLAY_BLOCKED',
        userId: req.user?.id,
        ip: req.ip,
        details: { nonce, reason: 'Duplicate nonce — possible replay attack' },
      });
      return res.status(409).json({
        success: false,
        message: 'Message rejected: duplicate nonce detected. This message has already been processed.',
        security: 'REPLAY_PROTECTION: Nonce reuse detected — possible replay attack',
      });
    }

    next();
  } catch (error) {
    console.error('Replay protection error:', error);
    return res.status(500).json({ success: false, message: 'Security validation error' });
  }
};

module.exports = replayProtection;
