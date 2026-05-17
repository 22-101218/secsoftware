import { useAuth } from '../context/AuthContext';

/**
 * MessageBubble — Renders a single message with sent/received styling
 * Shows sender name in group chats
 */
export default function MessageBubble({ message, isGroup, senderName }) {
  const { user } = useAuth();
  const isSent = message.sender === user?.id || message.sender === user?._id;

  const time = new Date(message.createdAt).toLocaleTimeString([], {
    hour: '2-digit',
    minute: '2-digit',
  });

  return (
    <div className={`message-wrapper ${isSent ? 'sent' : 'received'}`}>
      <div className={`message-bubble ${message.decryptionFailed ? 'decryption-failed' : ''}`}>
        {isGroup && !isSent && senderName && (
          <span className="group-sender-name">{senderName}</span>
        )}
        <p className="message-content">{message.content}</p>
        <div className="message-meta">
          <span className="message-time">{time}</span>
          {isSent && (
            <span className={`message-status ${message.read ? 'read' : ''}`}>
              {message.read ? '✓✓' : '✓'}
            </span>
          )}
        </div>
      </div>
    </div>
  );
}

