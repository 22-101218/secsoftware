/**
 * Messages route — pure relay, NO server-side crypto.
 * The server stores whatever ciphertext + encrypted_keys the client sends and
 * returns them verbatim on read. Clients do all encrypt/decrypt locally.
 */

const express = require('express');
const protect = require('../middleware/protect');
const { validateMessage } = require('../middleware/validate');
const replayProtection = require('../middleware/replayProtection');
const supabase = require('../config/supabase');
const { formatMessage, logAudit } = require('../helpers');
const rateLimit = require('express-rate-limit');

const router = express.Router();

const messageSendLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 50,
  message: { success: false, message: 'Too many messages sent. Please try again later.' },
  keyGenerator: (req) => req.user?.id || req.ip,
});

/** GET /api/messages/:userId — Returns raw E2EE rows for a 1:1 conversation */
router.get('/:userId', protect,async (req, res) => {
  try {
    const myId = req.user.id;
    const peerId = req.params.userId;
    const skip = Math.max(0, parseInt(req.query.skip) || 0);
    const limit = Math.min(100, parseInt(req.query.limit) || 100);

    const { data: messages, error } = await supabase
      .from('messages')
      .select('*, sender:sender_id(id, username, avatar_color)')
      .or(
        `and(sender_id.eq.${myId},receiver_id.eq.${peerId},is_group.eq.false),` +
        `and(sender_id.eq.${peerId},receiver_id.eq.${myId},is_group.eq.false)`
      )
      .order('created_at', { ascending: true })
      .range(skip, skip + limit - 1);

    if (error) throw error;

    const formatted = messages.map(formatMessage);

    // Mark received messages as read
    await supabase
      .from('messages')
      .update({ read: true })
      .eq('sender_id', peerId)
      .eq('receiver_id', myId)
      .eq('read', false);

    res.json({ success: true, messages: formatted, skip, limit });
  } catch (error) {
    console.error('Get messages error:', error);
    res.status(500).json({ success: false, message: 'Error fetching messages' });
  }
});

/** POST /api/messages — store an E2EE-encrypted message */
router.post('/', protect,messageSendLimiter, validateMessage, replayProtection, async (req, res) => {
  try {
    const { receiverId, ciphertext, iv, authTag, encryptedKeys, nonce, timestamp } = req.body;

    if (receiverId === req.user.id) {
      return res.status(400).json({ success: false, message: 'Cannot send message to yourself' });
    }

    // Sender MUST include themselves in encryptedKeys (so they can decrypt their own sent messages)
    if (!encryptedKeys[req.user.id]) {
      return res.status(400).json({
        success: false,
        message: 'encryptedKeys must include an entry for the sender so they can decrypt their own sent messages',
      });
    }
    if (!encryptedKeys[receiverId]) {
      return res.status(400).json({
        success: false,
        message: 'encryptedKeys must include an entry for the receiver',
      });
    }

    const { data: message, error } = await supabase
      .from('messages')
      .insert({
        sender_id: req.user.id,
        receiver_id: receiverId,
        is_group: false,
        ciphertext,
        iv,
        auth_tag: authTag,
        encrypted_keys: encryptedKeys,
        nonce,
        message_timestamp: Number(timestamp),
        read: false,
      })
      .select('id, created_at')
      .single();

    if (error) {
      if (error.code === '23505') {
        return res.status(409).json({ success: false, message: 'Duplicate nonce — possible replay attack' });
      }
      throw error;
    }

    await logAudit(supabase, {
      event: 'MESSAGE_SENT',
      userId: req.user.id,
      ip: req.ip,
      details: {
        messageId: message.id,
        receiverId,
        nonce,
        timestamp,
        encryption: {
          mode: 'End-to-End',
          algorithm: 'AES-256-GCM (symmetric) + RSA-OAEP-2048 (key wrap)',
          ciphertextPreview: ciphertext.substring(0, 40) + '...',
          ciphertextLength: ciphertext.length,
          iv,
          authTag,
          encryptedKeysRecipients: Object.keys(encryptedKeys),
          plaintextStored: false,
          serverCanDecrypt: false,
        },
      },
    });

    res.status(201).json({
      success: true,
      message: {
        _id: message.id,
        sender: req.user.id,
        receiver: receiverId,
        isGroup: false,
        ciphertext,
        iv,
        authTag,
        encryptedKeys,
        read: false,
        createdAt: message.created_at,
      },
    });
  } catch (error) {
    console.error('Send message error:', error);
    res.status(500).json({ success: false, message: 'Error sending message' });
  }
});

module.exports = router;
