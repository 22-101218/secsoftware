const jwt = require('jsonwebtoken');
const supabase = require('../config/supabase');

// Map of userId → socketId for tracking online users
const onlineUsers = new Map();

function setupSocket(io) {
  io.use((socket, next) => {
    const token = socket.handshake.auth.token;
    if (!token) return next(new Error('Authentication required'));
    try {
      const decoded = jwt.verify(token, process.env.JWT_SECRET);
      socket.userId = decoded.id;
      next();
    } catch {
      return next(new Error('Invalid or expired token'));
    }
  });

  io.on('connection', async (socket) => {
    const userId = socket.userId;
    console.log(`User connected: ${userId}`);

    onlineUsers.set(userId, socket.id);

    try {
      await supabase.from('users').update({ is_online: true }).eq('id', userId);
    } catch (err) {
      console.error('Failed to update online status:', err);
    }

    // Join group rooms
    try {
      const { data: memberRows } = await supabase
        .from('group_members')
        .select('group_id')
        .eq('user_id', userId);
      (memberRows || []).forEach((r) => socket.join(`group:${r.group_id}`));
    } catch (err) {
      console.error('Failed to fetch user groups:', err);
    }

    io.emit('online-users', Array.from(onlineUsers.keys()));

    socket.on('notify-message', (messageData) => {
      if (!messageData || !messageData.receiver) return;
      if (messageData.isGroup) {
        socket.to(`group:${messageData.receiver}`).emit('receive-message', messageData);
      } else {
        const receiverSocketId = onlineUsers.get(messageData.receiver);
        if (receiverSocketId) {
          io.to(receiverSocketId).emit('receive-message', messageData);
        }
      }
    });

    socket.on('join-group', async (groupId) => {
      try {
        if (!groupId || typeof groupId !== 'string') return;
        const { data: membership } = await supabase
          .from('group_members')
          .select('user_id')
          .eq('group_id', groupId)
          .eq('user_id', userId)
          .maybeSingle();
        if (!membership) {
          console.warn(`Unauthorized group join: user ${userId} not in group ${groupId}`);
          return;
        }
        socket.join(`group:${groupId}`);
      } catch (err) {
        console.error('Error joining group:', err);
      }
    });

    socket.on('typing', (data) => {
      const receiverId = typeof data === 'string' ? data : data?.receiverId;
      const groupId = typeof data !== 'string' ? data?.groupId : null;
      if (!receiverId && !groupId) return;
      // SAFETY: never bounce a typing event back to the sender themselves
      if (receiverId === userId) return;

      if (groupId) {
        socket.to(`group:${groupId}`).emit('user-typing', { userId, groupId });
      } else {
        const receiverSocketId = onlineUsers.get(receiverId);
        if (receiverSocketId && receiverSocketId !== socket.id) {
          io.to(receiverSocketId).emit('user-typing', { userId });
        }
      }
    });

    socket.on('stop-typing', (data) => {
      const receiverId = typeof data === 'string' ? data : data?.receiverId;
      const groupId = typeof data !== 'string' ? data?.groupId : null;
      if (!receiverId && !groupId) return;
      if (receiverId === userId) return;

      if (groupId) {
        socket.to(`group:${groupId}`).emit('user-stop-typing', { userId, groupId });
      } else {
        const receiverSocketId = onlineUsers.get(receiverId);
        if (receiverSocketId && receiverSocketId !== socket.id) {
          io.to(receiverSocketId).emit('user-stop-typing', { userId });
        }
      }
    });

    socket.on('mark-read', async ({ senderId }) => {
      try {
        if (!senderId) return;
        await supabase
          .from('messages')
          .update({ read: true })
          .eq('sender_id', senderId)
          .eq('receiver_id', userId)
          .eq('read', false);
        const senderSocketId = onlineUsers.get(senderId);
        if (senderSocketId) {
          io.to(senderSocketId).emit('messages-read', { readBy: userId });
        }
      } catch (err) {
        console.error('Error marking messages as read:', err);
      }
    });

    socket.on('disconnect', async () => {
      console.log(`User disconnected: ${userId}`);
      onlineUsers.delete(userId);
      try {
        await supabase
          .from('users')
          .update({ is_online: false, last_seen: new Date().toISOString() })
          .eq('id', userId);
      } catch (err) {
        console.error('Failed to update disconnect status:', err);
      }
      io.emit('online-users', Array.from(onlineUsers.keys()));
    });
  });
}

module.exports = { setupSocket, onlineUsers };
