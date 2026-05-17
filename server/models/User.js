/**
 * User Model
 * 
 * Stores user credentials and profile information.
 * 
 * SECURITY FEATURES:
 * - Password is hashed with bcrypt (12 salt rounds) before storage
 * - Password field excluded from queries by default (select: false)
 * - Email and username are unique to prevent duplicate accounts
 * - Input is trimmed and lowercased to normalize data
 */

const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');

const userSchema = new mongoose.Schema(
  {
    username: {
      type: String,
      required: [true, 'Username is required'],
      unique: true,
      trim: true,
      minlength: [3, 'Username must be at least 3 characters'],
      maxlength: [30, 'Username cannot exceed 30 characters'],
    },
    email: {
      type: String,
      required: [true, 'Email is required'],
      unique: true,
      trim: true,
      lowercase: true,
      match: [/^\S+@\S+\.\S+$/, 'Please enter a valid email'],
    },
    password: {
      type: String,
      required: [true, 'Password is required'],
      minlength: [8, 'Password must be at least 8 characters'],
      select: false, // Don't include password in queries by default
    },
    avatarColor: {
      type: String,
      default: function () {
        // Generate deterministic color based on username hash
        // This ensures the same user always gets the same color
        const colors = [
          '#6C5CE7', '#00B894', '#E17055', '#0984E3',
          '#E84393', '#00CEC9', '#FDCB6E', '#D63031',
          '#A29BFE', '#55A3E8', '#FF7675', '#74B9FF',
        ];
        const hash = crypto.createHash('md5').update(this.username).digest('hex');
        const index = parseInt(hash.substring(0, 8), 16) % colors.length;
        return colors[index];
      },
    },
    isOnline: {
      type: Boolean,
      default: false,
      index: true, // Index for fast "find online users" queries
    },
    lastSeen: {
      type: Date,
      default: Date.now,
    },
  },
  {
    timestamps: true, // Adds createdAt and updatedAt automatically
  }
);

/**
 * Pre-save middleware: Hash password before saving to database
 * 
 * SECURITY: Uses bcrypt with 12 salt rounds.
 * Only hashes if the password field has been modified (prevents
 * re-hashing on profile updates).
 */
userSchema.pre('save', async function (next) {
  if (!this.isModified('password')) return next();

  const salt = await bcrypt.genSalt(12);
  this.password = await bcrypt.hash(this.password, salt);
  next();
});

/**
 * Instance method: Compare a candidate password with the stored hash
 * 
 * SECURITY: Uses bcrypt.compare which is timing-safe to prevent
 * timing attacks on password verification.
 */
userSchema.methods.comparePassword = async function (candidatePassword) {
  return await bcrypt.compare(candidatePassword, this.password);
};

module.exports = mongoose.model('User', userSchema);
