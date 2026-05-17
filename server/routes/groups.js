const express = require('express');
const protect = require('../middleware/protect');
const { v4: uuidv4 } = require('uuid');
const supabase = require('../config/supabase');
const { randomGroupColor, formatGroup, formatMessage, logAudit } = require('../helpers');
const rateLimit = require('express-rate-limit');

const router = express.Router();

const groupCreationLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: 10,
  message: { success: false, message: 'Too many groups created. Please try again later.' },
  keyGenerator: (req) => req.user?.id || req.ip,
  skip: (req) => req.method !== 'POST' || req.path !== '/',
});

/** POST /api/groups — Create a group */
router.post('/', protect,groupCreationLimiter, async (req, res) => {
  try {
    const { name, memberIds } = req.body;

    if (!name || typeof name !== 'string' || name.trim().length < 1 || name.length > 100) {
      return res.status(400).json({ success: false, message: 'Group name must be 1-100 characters' });
    }

    if (!Array.isArray(memberIds) || memberIds.length === 0) {
      return res.status(400).json({ success: false, message: 'At least one member required' });
    }

    const allMembers = [...new Set([req.user.id, ...memberIds])];

    if (allMembers.length > 100) {
      return res.status(400).json({ success: false, message: 'Group cannot have more than 100 members' });
    }

    const { data: group, error: gErr } = await supabase
      .from('groups')
      .insert({ name: name.trim(), admin_id: req.user.id, avatar_color: randomGroupColor() })
      .select('id, name, admin_id, avatar_color, created_at, updated_at')
      .single();

    if (gErr) throw gErr;

    const memberRows = allMembers.map((uid) => ({ group_id: group.id, user_id: uid }));
    const { error: mErr } = await supabase.from('group_members').insert(memberRows);
    if (mErr) throw mErr;

    await logAudit(supabase, {
      event: 'GROUP_CREATED',
      userId: req.user.id,
      ip: req.ip,
      details: { groupId: group.id, groupName: name, memberCount: allMembers.length },
    });

    res.status(201).json({
      success: true,
      group: { ...formatGroup({ ...group, group_members: memberRows.map((r) => ({ user_id: r.user_id })) }) },
    });
  } catch (error) {
    console.error('Create group error:', error);
    res.status(500).json({ success: false, message: 'Error creating group' });
  }
});

/** GET /api/groups — List groups the user belongs to */
router.get('/', protect,async (req, res) => {
  try {
    const skip = Math.max(0, parseInt(req.query.skip) || 0);
    const limit = Math.min(100, parseInt(req.query.limit) || 50);

    const { data: memberRows, error: mErr } = await supabase
      .from('group_members')
      .select('group_id')
      .eq('user_id', req.user.id);

    if (mErr) throw mErr;
    if (!memberRows || memberRows.length === 0) {
      return res.json({ success: true, groups: [], total: 0, skip, limit });
    }

    const groupIds = memberRows.map((r) => r.group_id);

    const { data: groups, error: gErr } = await supabase
      .from('groups')
      .select('*, group_members(user_id)')
      .in('id', groupIds)
      .order('updated_at', { ascending: false })
      .range(skip, skip + limit - 1);

    if (gErr) throw gErr;

    res.json({
      success: true,
      groups: groups.map(formatGroup),
      total: groupIds.length,
      skip,
      limit,
    });
  } catch (error) {
    console.error('Get groups error:', error);
    res.status(500).json({ success: false, message: 'Error fetching groups' });
  }
});

/** GET /api/groups/:id/members — Returns member ids + public keys (for E2EE envelope) */
router.get('/:id/members', protect,async (req, res) => {
  try {
    const groupId = req.params.id;

    const { data: membership } = await supabase
      .from('group_members')
      .select('user_id')
      .eq('group_id', groupId)
      .eq('user_id', req.user.id)
      .maybeSingle();

    if (!membership) {
      return res.status(403).json({ success: false, message: 'Not a member of this group' });
    }

    const { data: rows, error } = await supabase
      .from('group_members')
      .select('user_id, users:user_id(id, username, public_key)')
      .eq('group_id', groupId);

    if (error) throw error;

    const members = (rows || [])
      .filter((r) => r.users)
      .map((r) => ({ _id: r.users.id, username: r.users.username, publicKey: r.users.public_key }));

    res.json({ success: true, members });
  } catch (error) {
    console.error('Get group members error:', error);
    res.status(500).json({ success: false, message: 'Error fetching group members' });
  }
});

/** POST /api/groups/:id/message — Store an E2EE-encrypted group message */
router.post('/:id/message', protect,async (req, res) => {
  try {
    const { ciphertext, iv, authTag, encryptedKeys } = req.body;
    const groupId = req.params.id;

    if (!ciphertext || !iv || !authTag || !encryptedKeys || typeof encryptedKeys !== 'object') {
      return res.status(400).json({ success: false, message: 'Missing E2EE fields' });
    }

    const { data: membership } = await supabase
      .from('group_members')
      .select('user_id')
      .eq('group_id', groupId)
      .eq('user_id', req.user.id)
      .maybeSingle();

    if (!membership) {
      return res.status(403).json({ success: false, message: 'Not a member of this group' });
    }

    if (!encryptedKeys[req.user.id]) {
      return res.status(400).json({
        success: false,
        message: 'encryptedKeys must include an entry for the sender',
      });
    }

    const nonce = uuidv4();

    const { data: message, error } = await supabase
      .from('messages')
      .insert({
        sender_id: req.user.id,
        receiver_id: groupId,
        is_group: true,
        ciphertext,
        iv,
        auth_tag: authTag,
        encrypted_keys: encryptedKeys,
        nonce,
        message_timestamp: Date.now(),
        read: false,
      })
      .select('id, created_at')
      .single();

    if (error) {
      if (error.code === '23505') {
        return res.status(409).json({ success: false, message: 'Message already sent' });
      }
      throw error;
    }

    await logAudit(supabase, {
      event: 'GROUP_MESSAGE_SENT',
      userId: req.user.id,
      ip: req.ip,
      details: {
        groupId,
        messageId: message.id,
        nonce,
        encryption: {
          mode: 'End-to-End',
          algorithm: 'AES-256-GCM + RSA-OAEP-2048 per-recipient envelope',
          ciphertextPreview: ciphertext.substring(0, 40) + '...',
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
        receiver: groupId,
        isGroup: true,
        ciphertext,
        iv,
        authTag,
        encryptedKeys,
        read: false,
        createdAt: message.created_at,
      },
    });
  } catch (error) {
    console.error('Send group message error:', error);
    res.status(500).json({ success: false, message: 'Error sending group message' });
  }
});

/** GET /api/groups/:id/messages — Get encrypted group message history */
router.get('/:id/messages', protect,async (req, res) => {
  try {
    const groupId = req.params.id;
    const skip = Math.max(0, parseInt(req.query.skip) || 0);
    const limit = Math.min(100, parseInt(req.query.limit) || 100);

    const { data: membership } = await supabase
      .from('group_members')
      .select('user_id')
      .eq('group_id', groupId)
      .eq('user_id', req.user.id)
      .maybeSingle();

    if (!membership) {
      return res.status(403).json({ success: false, message: 'Not a member' });
    }

    const { data: messages, error } = await supabase
      .from('messages')
      .select('*, sender:sender_id(id, username, avatar_color)')
      .eq('receiver_id', groupId)
      .eq('is_group', true)
      .order('created_at', { ascending: true })
      .range(skip, skip + limit - 1);

    if (error) throw error;

    res.json({ success: true, messages: messages.map(formatMessage), skip, limit });
  } catch (error) {
    console.error('Get group messages error:', error);
    res.status(500).json({ success: false, message: 'Error fetching group messages' });
  }
});

/** DELETE /api/groups/:id/members/:memberId — Remove member */
router.delete('/:id/members/:memberId', protect,async (req, res) => {
  try {
    const { id: groupId, memberId } = req.params;

    const { data: group, error: gErr } = await supabase
      .from('groups')
      .select('id, admin_id')
      .eq('id', groupId)
      .single();

    if (gErr || !group) {
      return res.status(404).json({ success: false, message: 'Group not found' });
    }

    const isAdmin = group.admin_id === req.user.id;
    const isLeaving = memberId === req.user.id;

    if (!isAdmin && !isLeaving) {
      return res.status(403).json({ success: false, message: 'Only admin can remove members' });
    }

    const { error: delErr } = await supabase
      .from('group_members')
      .delete()
      .eq('group_id', groupId)
      .eq('user_id', memberId);

    if (delErr) throw delErr;

    await supabase.from('groups').update({ updated_at: new Date().toISOString() }).eq('id', groupId);

    await logAudit(supabase, {
      event: isLeaving ? 'LEFT_GROUP' : 'REMOVED_FROM_GROUP',
      userId: req.user.id,
      ip: req.ip,
      details: { groupId, memberId },
    });

    res.json({ success: true, message: 'Member removed from group' });
  } catch (error) {
    console.error('Remove group member error:', error);
    res.status(500).json({ success: false, message: 'Error removing member' });
  }
});

module.exports = router;
