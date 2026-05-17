const crypto = require('crypto');

const USER_COLORS = [
  '#6C5CE7', '#00B894', '#E17055', '#0984E3',
  '#E84393', '#00CEC9', '#FDCB6E', '#D63031',
  '#A29BFE', '#55A3E8', '#FF7675', '#74B9FF',
];

const GROUP_COLORS = ['#6C5CE7', '#00B894', '#E17055', '#0984E3', '#E84393', '#00CEC9'];

function avatarColorForUsername(username) {
  const hash = crypto.createHash('md5').update(username).digest('hex');
  const index = parseInt(hash.substring(0, 8), 16) % USER_COLORS.length;
  return USER_COLORS[index];
}

function randomGroupColor() {
  return GROUP_COLORS[Math.floor(Math.random() * GROUP_COLORS.length)];
}

function formatUser(u) {
  if (!u) return null;
  return {
    _id: u.id,
    id: u.id,
    username: u.username,
    email: u.email,
    avatarColor: u.avatar_color,
    isOnline: u.is_online,
    lastSeen: u.last_seen,
    createdAt: u.created_at,
    updatedAt: u.updated_at,
  };
}

function formatMessage(m) {
  const sender = m.sender
    ? { _id: m.sender.id, username: m.sender.username, avatarColor: m.sender.avatar_color }
    : m.sender_id;
  return {
    _id: m.id,
    sender,
    receiver: m.receiver_id,
    isGroup: m.is_group,
    // Raw E2EE fields — client decrypts these
    ciphertext: m.ciphertext,
    iv: m.iv,
    authTag: m.auth_tag,
    encryptedKeys: m.encrypted_keys || {},
    nonce: m.nonce,
    read: m.read,
    createdAt: m.created_at,
  };
}

function formatGroup(g) {
  const memberIds = (g.group_members || []).map((gm) => gm.user_id);
  return {
    _id: g.id,
    name: g.name,
    admin: g.admin_id,
    members: memberIds,
    avatarColor: g.avatar_color,
    createdAt: g.created_at,
    updatedAt: g.updated_at,
  };
}

async function logAudit(supabase, { event, userId, username, ip, details }) {
  try {
    await supabase.from('audit_logs').insert({
      event,
      user_id: userId || null,
      username: username || null,
      ip: ip || null,
      details: details || {},
    });
  } catch (err) {
    console.error('Audit log insert error:', err.message);
  }
}

module.exports = {
  avatarColorForUsername,
  randomGroupColor,
  formatUser,
  formatMessage,
  formatGroup,
  logAudit,
};
