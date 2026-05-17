/**
 * Message Model
 * 
 * Stores encrypted messages between users.
 * 
 * SECURITY FEATURES:
 * - Messages are stored as ciphertext (AES-256-GCM encrypted)
 * - Each message has a unique IV (Initialization Vector) for encryption
 * - Auth tag ensures message integrity (detects tampering)
 * - Nonce field prevents replay attacks (unique index)
 * - Timestamp validates message freshness
 * 
 * IMPORTANT: Plaintext is NEVER stored in the database.
 * The encryption/decryption happens in the application layer.
 */

const mongoose = require('mongoose');

const messageSchema = new mongoose.Schema(
  {
    sender: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    // Receiver can be a User ID (DM) or Group ID (group chat)
    receiver: {
      type: mongoose.Schema.Types.ObjectId,
      required: true,
    },
    // Whether this is a group message
    isGroup: {
      type: Boolean,
      default: false,
    },
    // Encrypted message content (Base64 encoded ciphertext)
    ciphertext: {
      type: String,
      required: true,
    },
    // Initialization Vector used for AES-256-GCM encryption
    // Each message gets a unique IV to ensure identical plaintexts
    // produce different ciphertexts (semantic security)
    iv: {
      type: String,
      required: true,
    },
    // Authentication Tag from AES-256-GCM
    // Used to verify message integrity — if the ciphertext is
    // tampered with, decryption will fail
    authTag: {
      type: String,
      required: true,
    },
    // Unique nonce for replay attack protection
    // Each message must have a unique nonce; duplicates are rejected
    nonce: {
      type: String,
      required: true,
      unique: true,
      index: true,
    },
    // Timestamp of when the message was created (for replay protection)
    messageTimestamp: {
      type: Number,
      required: true,
    },
    // Whether the receiver has read the message
    read: {
      type: Boolean,
      default: false,
    },
  },
  {
    timestamps: true,
  }
);

// Compound index for efficient conversation queries
// This allows fast lookup of messages between two users
messageSchema.index({ sender: 1, receiver: 1, createdAt: -1 });

module.exports = mongoose.model('Message', messageSchema);
