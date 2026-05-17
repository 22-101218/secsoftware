/**
 * Public-key lookup. Clients fetch a recipient's RSA public key here
 * before composing an E2EE message envelope.
 */

const express = require('express');
const protect = require('../middleware/protect');
const supabase = require('../config/supabase');

const router = express.Router();

/** GET /api/keys/:userId — returns { userId, username, publicKey } */
router.get('/:userId', protect,async (req, res) => {
  try {
    const { data, error } = await supabase
      .from('users')
      .select('id, username, public_key')
      .eq('id', req.params.userId)
      .maybeSingle();

    if (error) throw error;
    if (!data) return res.status(404).json({ success: false, message: 'User not found' });
    if (!data.public_key) {
      return res.status(404).json({ success: false, message: 'User has no public key (legacy account)' });
    }

    res.json({
      success: true,
      key: { userId: data.id, username: data.username, publicKey: data.public_key },
    });
  } catch (error) {
    console.error('Get key error:', error);
    res.status(500).json({ success: false, message: 'Error fetching public key' });
  }
});

module.exports = router;
