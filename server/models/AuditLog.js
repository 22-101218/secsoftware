/**
 * AuditLog Model
 *
 * Records every security-relevant event in the system:
 * - Login / logout / registration
 * - Messages sent (with encryption proof)
 * - Failed login attempts
 * - Replay attack blocks
 * - Rate limit hits
 */

const mongoose = require('mongoose');

const auditLogSchema = new mongoose.Schema({
  // Type of event
  event: {
    type: String,
    required: true,
    enum: [
      'REGISTER',
      'LOGIN_SUCCESS',
      'LOGIN_FAILED',
      'LOGOUT',
      'MESSAGE_SENT',
      'MESSAGE_DECRYPTED',
      'REPLAY_BLOCKED',
      'RATE_LIMITED',
      'GROUP_CREATED',
      'GROUP_MESSAGE_SENT',
    ],
  },
  // Who triggered it (user ID or IP)
  userId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    default: null,
  },
  // Username for display
  username: {
    type: String,
    default: null,
  },
  // IP address
  ip: {
    type: String,
    default: null,
  },
  // Detailed data specific to each event type
  details: {
    type: mongoose.Schema.Types.Mixed,
    default: {},
  },
  // Timestamp
  timestamp: {
    type: Date,
    default: Date.now,
  },
});

// Auto-expire logs after 7 days to save space
auditLogSchema.index({ timestamp: 1 }, { expireAfterSeconds: 7 * 24 * 60 * 60 });

module.exports = mongoose.model('AuditLog', auditLogSchema);
