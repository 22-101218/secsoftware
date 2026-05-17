const express = require('express');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const protect = require('../middleware/protect');
const { validateRegister, validateLogin } = require('../middleware/validate');
const supabase = require('../config/supabase');
const { avatarColorForUsername, formatUser, logAudit } = require('../helpers');

const router = express.Router();

function generateToken(userId) {
  return jwt.sign({ id: userId }, process.env.JWT_SECRET, { expiresIn: '24h' });
}

/** POST /api/auth/register */
router.post('/register', validateRegister, async (req, res) => {
  try {
    const {
      username,
      email,
      password,
      publicKey,             // JWK JSON string of RSA public key (client-generated)
      encryptedPrivateKey,   // AES-GCM blob of private key under PBKDF2(password) (client-generated)
      keySalt,               // base64 salt used for PBKDF2 (client-generated)
    } = req.body;

    if (!publicKey || !encryptedPrivateKey || !keySalt) {
      return res.status(400).json({
        success: false,
        message: 'Missing E2EE key material (publicKey, encryptedPrivateKey, keySalt).',
      });
    }

    const { data: byEmail } = await supabase
      .from('users')
      .select('id, email')
      .eq('email', email.toLowerCase())
      .maybeSingle();

    if (byEmail) {
      return res.status(400).json({ success: false, message: 'An account with this email already exists' });
    }

    const { data: byUsername } = await supabase
      .from('users')
      .select('id, username')
      .eq('username', username)
      .maybeSingle();

    if (byUsername) {
      return res.status(400).json({ success: false, message: 'This username is already taken' });
    }

    const hashedPassword = await bcrypt.hash(password, 12);
    const avatarColor = avatarColorForUsername(username);
    const hmacSecret = crypto.randomBytes(32).toString('hex');

    const { data: user, error } = await supabase
      .from('users')
      .insert({
        username,
        email: email.toLowerCase(),
        password: hashedPassword,
        avatar_color: avatarColor,
        public_key: publicKey,
        encrypted_private_key: encryptedPrivateKey,
        key_salt: keySalt,
        hmac_secret: hmacSecret,
      })
      .select('id, username, email, avatar_color, public_key, encrypted_private_key, key_salt')
      .single();

    if (error) throw error;

    const token = generateToken(user.id);

    await logAudit(supabase, {
      event: 'REGISTER',
      userId: user.id,
      username: user.username,
      ip: req.ip,
      details: {
        email: user.email,
        passwordHashAlgorithm: 'bcrypt',
        saltRounds: 12,
        e2ee: {
          publicKeyStored: true,
          privateKeyStored: 'encrypted-with-PBKDF2(password)',
          serverCanDecryptPrivateKey: false,
        },
        hmacSecretGenerated: true,
      },
    });

    res.status(201).json({
      success: true,
      message: 'Account created successfully',
      token,
      hmacSecret,
      user: {
        _id: user.id,
        id: user.id,
        username: user.username,
        email: user.email,
        avatarColor: user.avatar_color,
        publicKey: user.public_key,
        encryptedPrivateKey: user.encrypted_private_key,
        keySalt: user.key_salt,
      },
    });
  } catch (error) {
    console.error('Registration error:', error);
    res.status(500).json({ success: false, message: 'Error creating account. Please try again.' });
  }
});

/** POST /api/auth/login */
router.post('/login', validateLogin, async (req, res) => {
  try {
    const { email, password } = req.body;

    const { data: user } = await supabase
      .from('users')
      .select('id, username, email, password, avatar_color, is_online, public_key, encrypted_private_key, key_salt, hmac_secret')
      .eq('email', email.toLowerCase())
      .maybeSingle();

    if (!user) {
      await logAudit(supabase, { event: 'LOGIN_FAILED', ip: req.ip, details: { email, reason: 'User not found' } });
      return res.status(401).json({ success: false, message: 'Invalid email or password' });
    }

    const isValid = await bcrypt.compare(password, user.password);

    if (!isValid) {
      await logAudit(supabase, {
        event: 'LOGIN_FAILED', userId: user.id, username: user.username, ip: req.ip,
        details: { email, reason: 'Wrong password' },
      });
      return res.status(401).json({ success: false, message: 'Invalid email or password' });
    }

    await supabase.from('users').update({ is_online: true }).eq('id', user.id);

    const token = generateToken(user.id);

    await logAudit(supabase, {
      event: 'LOGIN_SUCCESS', userId: user.id, username: user.username, ip: req.ip,
      details: { email: user.email },
    });

    res.json({
      success: true,
      message: 'Login successful',
      token,
      hmacSecret: user.hmac_secret,
      user: {
        _id: user.id,
        id: user.id,
        username: user.username,
        email: user.email,
        avatarColor: user.avatar_color,
        publicKey: user.public_key,
        encryptedPrivateKey: user.encrypted_private_key,
        keySalt: user.key_salt,
      },
    });
  } catch (error) {
    console.error('Login error:', error);
    res.status(500).json({ success: false, message: 'Error logging in. Please try again.' });
  }
});

/** GET /api/auth/me */
router.get('/me', protect, async (req, res) => {
  try {
    const { data: user, error } = await supabase
      .from('users')
      .select('id, username, email, avatar_color, is_online, last_seen, public_key, encrypted_private_key, key_salt')
      .eq('id', req.user.id)
      .single();

    if (error || !user) {
      return res.status(404).json({ success: false, message: 'User not found' });
    }

    res.json({
      success: true,
      user: {
        ...formatUser(user),
        publicKey: user.public_key,
        encryptedPrivateKey: user.encrypted_private_key,
        keySalt: user.key_salt,
      },
    });
  } catch (error) {
    console.error('Get user error:', error);
    res.status(500).json({ success: false, message: 'Error fetching user data' });
  }
});

module.exports = router;
