const express = require('express');
const protect = require('../middleware/protect');
const supabase = require('../config/supabase');
const { formatUser } = require('../helpers');

const router = express.Router();

/** GET /api/users — List all users except self */
router.get('/', protect, async (req, res) => {
  try {
    const skip = Math.max(0, parseInt(req.query.skip) || 0);
    const limit = Math.min(100, parseInt(req.query.limit) || 50);

    const { data: users, error, count } = await supabase
      .from('users')
      .select('id, username, email, avatar_color, is_online, last_seen', { count: 'exact' })
      .neq('id', req.user.id)
      .order('is_online', { ascending: false })
      .order('username', { ascending: true })
      .range(skip, skip + limit - 1);

    if (error) throw error;

    res.json({
      success: true,
      users: users.map(formatUser),
      total: count,
      skip,
      limit,
    });
  } catch (error) {
    console.error('Get users error:', error);
    res.status(500).json({ success: false, message: 'Error fetching users' });
  }
});

/** GET /api/users/:id — Get specific user */
router.get('/:id', protect, async (req, res) => {
  try {
    const { data: user, error } = await supabase
      .from('users')
      .select('id, username, email, avatar_color, is_online, last_seen')
      .eq('id', req.params.id)
      .single();

    if (error || !user) {
      return res.status(404).json({ success: false, message: 'User not found' });
    }

    res.json({ success: true, user: formatUser(user) });
  } catch (error) {
    console.error('Get user error:', error);
    res.status(500).json({ success: false, message: 'Error fetching user' });
  }
});

module.exports = router;
