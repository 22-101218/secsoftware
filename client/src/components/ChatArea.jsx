import { useState, useEffect, useRef } from 'react';
import { useAuth } from '../context/AuthContext';
import { useSocket } from '../context/SocketContext';
import MessageBubble from './MessageBubble';
import TypingIndicator from './TypingIndicator';

/**
 * ChatArea — Main chat panel (supports DM and group chats)
 */
export default function ChatArea({ selectedUser, messages, onSendMessage, isTyping, onBack, currentUserId }) {
  const [input, setInput] = useState('');
  const { user } = useAuth();
  const { socket, onlineUsers } = useSocket();
  const messagesEndRef = useRef(null);
  const typingTimeoutRef = useRef(null);

  const isGroup = selectedUser?.isGroup;
  const isOnline = !isGroup && (
    onlineUsers.includes(selectedUser?._id) ||
    onlineUsers.includes(selectedUser?._id?.toString())
  );

  useEffect(() => {
    messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [messages, isTyping]);

  const handleTyping = () => {
    if (!socket || !selectedUser) return;

    if (isGroup) {
      socket.emit('typing', { groupId: selectedUser._id });
      if (typingTimeoutRef.current) clearTimeout(typingTimeoutRef.current);
      typingTimeoutRef.current = setTimeout(() => {
        socket.emit('stop-typing', { groupId: selectedUser._id });
      }, 2000);
    } else {
      socket.emit('typing', { receiverId: selectedUser._id });
      if (typingTimeoutRef.current) clearTimeout(typingTimeoutRef.current);
      typingTimeoutRef.current = setTimeout(() => {
        socket.emit('stop-typing', { receiverId: selectedUser._id });
      }, 2000);
    }
  };

  const handleSend = (e) => {
    e.preventDefault();
    const trimmed = input.trim();
    if (!trimmed) return;

    // Cancel any pending typing timeout
    if (typingTimeoutRef.current) {
      clearTimeout(typingTimeoutRef.current);
      typingTimeoutRef.current = null;
    }

    onSendMessage(trimmed);
    setInput('');
    if (socket && selectedUser) {
      if (isGroup) {
        socket.emit('stop-typing', { groupId: selectedUser._id });
      } else {
        socket.emit('stop-typing', { receiverId: selectedUser._id });
      }
    }
  };

  // Build a username lookup map for group chats
  const memberMap = {};
  if (isGroup && selectedUser.members) {
    selectedUser.members.forEach((m) => {
      memberMap[m._id] = m.username;
    });
  }

  if (!selectedUser) {
    return (
      <div className="chat-area">
        <div className="no-chat-selected">
          <div className="no-chat-icon">💭</div>
          <h3>Welcome to Redacted</h3>
          <p>Select a user or group from the sidebar to start a secure, encrypted conversation.</p>
          <div className="secure-badge">
            <span>Lock</span>
            <span>AES-256-GCM Encrypted</span>
          </div>
        </div>
      </div>
    );
  }

  const headerSubtext = isGroup
    ? `${selectedUser.members?.length || 0} members`
    : isTyping
      ? 'typing...'
      : isOnline
        ? 'Online'
        : `Last seen ${new Date(selectedUser.lastSeen).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}`;

  return (
    <div className="chat-area">
      {/* Chat Header */}
      <div className="chat-header">
        <button className="back-btn" onClick={onBack}>←</button>
        <div
          className="user-avatar user-avatar-small"
          style={{ backgroundColor: selectedUser.avatarColor || '#6C5CE7' }}
        >
          {isGroup ? 'G' : selectedUser.username.charAt(0).toUpperCase()}
        </div>
        <div className="chat-header-info">
          <h3>{selectedUser.username}</h3>
          <p className={isTyping ? 'typing-text' : isOnline ? 'online-text' : ''}>
            {headerSubtext}
          </p>
        </div>
        <div className="secure-badge">
          <span>Lock</span>
          <span>Encrypted</span>
        </div>
      </div>

      {/* Messages */}
      <div className="messages-container" id="messages-container">
        {messages.length === 0 ? (
          <div style={{
            flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center',
            color: 'var(--text-muted)', fontSize: '0.85rem',
          }}>
            <p>{isGroup ? 'No messages yet. Start the group conversation!' : 'No messages yet. Say hello!'}</p>
          </div>
        ) : (
          messages.map((msg) => (
            <MessageBubble
              key={msg._id}
              message={msg}
              isGroup={isGroup}
              senderName={isGroup ? (memberMap[msg.sender] || 'Unknown') : null}
            />
          ))
        )}
        {isTyping && <TypingIndicator />}
        <div ref={messagesEndRef} />
      </div>

      {/* Input */}
      <form className="message-input-area" onSubmit={handleSend}>
        <input
          type="text"
          className="message-input"
          placeholder="Type a message..."
          value={input}
          onChange={(e) => {
            setInput(e.target.value);
            handleTyping();
          }}
          id="message-input"
          autoComplete="off"
          maxLength={5000}
        />
        <button
          type="submit"
          className="send-btn"
          disabled={!input.trim()}
          id="send-btn"
        >
          ➤
        </button>
      </form>
    </div>
  );
}
