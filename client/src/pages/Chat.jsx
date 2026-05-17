import { useState, useEffect, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
import { v4 as uuidv4 } from 'uuid';
import { useAuth } from '../context/AuthContext';
import { useSocket } from '../context/SocketContext';
import { usersAPI, messagesAPI, groupsAPI, keysAPI } from '../services/api';
import E2EE from '../services/e2ee';
import Sidebar from '../components/Sidebar';
import ChatArea from '../components/ChatArea';
import SecurityDashboard from '../components/SecurityDashboard';

/**
 * Chat page — E2EE wires here:
 *   - Outgoing messages are encrypted locally; only ciphertext+envelope leave the browser.
 *   - Incoming messages (REST + socket) are decrypted locally before display.
 */
export default function Chat() {
  const { user, logout, keysLoaded } = useAuth();
  const { socket } = useSocket();
  const navigate = useNavigate();

  const [users, setUsers] = useState([]);
  const [groups, setGroups] = useState([]);
  const [selectedUser, setSelectedUser] = useState(null);
  const [selectedGroup, setSelectedGroup] = useState(null);
  const [messages, setMessages] = useState([]);
  const [typingUsers, setTypingUsers] = useState([]);
  const [chatOpen, setChatOpen] = useState(false);
  const [activeTab, setActiveTab] = useState('users');
  const [showSecurity, setShowSecurity] = useState(false);

  // Cache: userId -> JWK string
  const [publicKeyCache, setPublicKeyCache] = useState({});

  const myId = user?.id || user?._id;

  // ------------------------------------------------------------
  // Helpers
  // ------------------------------------------------------------
  const fetchPublicKey = useCallback(async (userId) => {
    if (publicKeyCache[userId]) return publicKeyCache[userId];
    const res = await keysAPI.getPublicKey(userId);
    const pk = res.data?.key?.publicKey;
    if (pk) setPublicKeyCache((prev) => ({ ...prev, [userId]: pk }));
    return pk;
  }, [publicKeyCache]);

  const decryptRow = useCallback(async (msg) => {
    if (!msg.ciphertext) return msg; // already plain or legacy
    try {
      const content = await E2EE.decryptMessage({
        myUserId: myId,
        ciphertext: msg.ciphertext,
        iv: msg.iv,
        authTag: msg.authTag,
        encryptedKeys: msg.encryptedKeys || {},
      });
      return { ...msg, content };
    } catch (e) {
      return { ...msg, content: `[Decryption failed: ${e.message}]`, decryptionFailed: true };
    }
  }, [myId]);

  const decryptAll = useCallback(async (rows) => {
    return Promise.all((rows || []).map(decryptRow));
  }, [decryptRow]);

  // ------------------------------------------------------------
  // Initial fetch
  // ------------------------------------------------------------
  useEffect(() => {
    (async () => {
      try {
        const [usersRes, groupsRes] = await Promise.all([
          usersAPI.getAll(),
          groupsAPI.getAll(),
        ]);
        setUsers(usersRes.data.users);
        setGroups(groupsRes.data.groups);
      } catch (err) {
        console.error('Failed to fetch data:', err);
      }
    })();
  }, []);

  useEffect(() => {
    (async () => {
      try {
        if (selectedUser) {
          const res = await messagesAPI.getConversation(selectedUser._id);
          setMessages(await decryptAll(res.data.messages));
        } else if (selectedGroup) {
          const res = await groupsAPI.getMessages(selectedGroup._id);
          setMessages(await decryptAll(res.data.messages));
        }
      } catch (err) {
        console.error('Failed to fetch messages:', err);
      }
    })();
  }, [selectedUser, selectedGroup, decryptAll]);

  useEffect(() => {
    const handleVisibility = async () => {
      if (document.visibilityState !== 'visible') return;
      try {
        if (selectedUser) {
          const res = await messagesAPI.getConversation(selectedUser._id);
          setMessages(await decryptAll(res.data.messages));
        } else if (selectedGroup) {
          const res = await groupsAPI.getMessages(selectedGroup._id);
          setMessages(await decryptAll(res.data.messages));
        }
      } catch {/* ignore */}
    };
    document.addEventListener('visibilitychange', handleVisibility);
    return () => document.removeEventListener('visibilitychange', handleVisibility);
  }, [selectedUser, selectedGroup, decryptAll]);

  // ------------------------------------------------------------
  // Sockets
  // ------------------------------------------------------------
  useEffect(() => {
    if (!socket) return;

    const handleReceiveMessage = async (msg) => {
      const isCurrentDM =
        selectedUser &&
        !msg.isGroup &&
        (msg.sender === selectedUser._id || msg.receiver === selectedUser._id);
      const isCurrentGroup =
        selectedGroup && msg.isGroup && msg.receiver === selectedGroup._id;

      if (isCurrentDM || isCurrentGroup) {
        const decrypted = await decryptRow(msg);
        setMessages((prev) => {
          if (prev.find((m) => m._id === decrypted._id)) return prev;
          return [...prev, decrypted];
        });
        if (!msg.isGroup && msg.sender === selectedUser?._id) {
          socket.emit('mark-read', { senderId: selectedUser._id });
        }
      }
    };

    const handleUserTyping = ({ userId }) => {
      setTypingUsers((prev) => (prev.includes(userId) ? prev : [...prev, userId]));
    };
    const handleUserStopTyping = ({ userId }) => {
      setTypingUsers((prev) => prev.filter((id) => id !== userId));
    };
    const handleMessagesRead = ({ readBy }) => {
      if (selectedUser && readBy === selectedUser._id) {
        setMessages((prev) =>
          prev.map((m) => (m.sender === myId ? { ...m, read: true } : m))
        );
      }
    };

    socket.on('receive-message', handleReceiveMessage);
    socket.on('user-typing', handleUserTyping);
    socket.on('user-stop-typing', handleUserStopTyping);
    socket.on('messages-read', handleMessagesRead);

    return () => {
      socket.off('receive-message', handleReceiveMessage);
      socket.off('user-typing', handleUserTyping);
      socket.off('user-stop-typing', handleUserStopTyping);
      socket.off('messages-read', handleMessagesRead);
    };
  }, [socket, selectedUser, selectedGroup, myId, decryptRow]);

  // ------------------------------------------------------------
  // Send (E2EE encrypt locally, then POST + socket-notify the envelope)
  // ------------------------------------------------------------
  const handleSendMessage = useCallback(
    async (content) => {
      if (!content.trim()) return;
      if (!E2EE.hasKeys) {
        alert('Your encryption keys are not loaded. Log out and log back in.');
        return;
      }

      try {
        let msg;
        const optimisticId = `opt_${Date.now()}`;

        // Add optimistic message immediately
        if (selectedGroup) {
          const memRes = await groupsAPI.getMembers(selectedGroup._id);
          const pubMap = {};
          for (const m of memRes.data.members) {
            if (m.publicKey) pubMap[m._id] = m.publicKey;
          }
          if (!pubMap[myId]) pubMap[myId] = user.publicKey;
          const env = await E2EE.encryptMessage({ plaintext: content, recipientPublicKeys: pubMap });

          // Add optimistic message
          const optimistic = {
            _id: optimisticId,
            sender: myId,
            receiver: selectedGroup._id,
            content,
            isGroup: true,
            ciphertext: env.ciphertext,
            iv: env.iv,
            authTag: env.authTag,
            encryptedKeys: env.encryptedKeys,
            createdAt: new Date().toISOString(),
          };
          setMessages((prev) => [...prev, optimistic]);

          const res = await groupsAPI.sendMessage(selectedGroup._id, env);
          msg = { ...res.data.message, content };
        } else if (selectedUser) {
          const recPub = await fetchPublicKey(selectedUser._id);
          if (!recPub) throw new Error('Recipient has no public key');
          const selfPub = user.publicKey;
          const env = await E2EE.encryptMessage({
            plaintext: content,
            recipientPublicKeys: { [selectedUser._id]: recPub, [myId]: selfPub },
          });

          // Add optimistic message
          const optimistic = {
            _id: optimisticId,
            sender: myId,
            receiver: selectedUser._id,
            content,
            ciphertext: env.ciphertext,
            iv: env.iv,
            authTag: env.authTag,
            encryptedKeys: env.encryptedKeys,
            createdAt: new Date().toISOString(),
          };
          setMessages((prev) => [...prev, optimistic]);

          const res = await messagesAPI.send({
            receiverId: selectedUser._id,
            ...env,
            nonce: uuidv4(),
            timestamp: Date.now(),
          });
          msg = { ...res.data.message, content };
        } else {
          return;
        }

        // Replace optimistic with real message
        setMessages((prev) => {
          const filtered = prev.filter((m) => m._id !== optimisticId);
          if (filtered.find((m) => m._id === msg._id)) return filtered;
          return [...filtered, msg];
        });

        // Notify peers via socket WITH the encrypted envelope (no plaintext on the wire)
        if (socket) {
          const { content: _ignored, ...wireMsg } = msg;
          socket.emit('notify-message', wireMsg);
        }
      } catch (err) {
        console.error('Failed to send message:', err);
        // Remove optimistic message on error
        setMessages((prev) => prev.filter((m) => !m._id?.startsWith('opt_')));
        alert(err.response?.data?.message || err.message || 'Failed to send');
      }
    },
    [selectedUser, selectedGroup, socket, myId, user, fetchPublicKey]
  );

  const handleCreateGroup = async (name, memberIds) => {
    try {
      const res = await groupsAPI.create({ name, memberIds });
      setGroups((prev) => [res.data.group, ...prev]);
      if (socket) socket.emit('join-group', res.data.group._id);
      return res.data.group;
    } catch (err) {
      console.error('Failed to create group:', err);
      alert(err.response?.data?.message || 'Failed to create group');
    }
  };

  const handleSelectUser = (u) => {
    setSelectedUser(u);
    setSelectedGroup(null);
    setMessages([]);
    setChatOpen(true);
    if (socket) socket.emit('mark-read', { senderId: u._id });
  };
  const handleSelectGroup = (g) => {
    setSelectedGroup(g);
    setSelectedUser(null);
    setMessages([]);
    setChatOpen(true);
  };
  const handleLogout = () => { logout(); navigate('/login'); };
  const handleBack = () => { setChatOpen(false); setSelectedUser(null); setSelectedGroup(null); };

  const isSelectedUserTyping = selectedUser
    ? typingUsers.includes(selectedUser._id)
    : false;

  const chatTarget = selectedGroup
    ? { _id: selectedGroup._id, username: selectedGroup.name, avatarColor: selectedGroup.avatarColor, isGroup: true, members: selectedGroup.members }
    : selectedUser;

  return (
    <div className={`chat-layout ${chatOpen ? 'chat-open' : ''}`}>
      {!keysLoaded && (
        <div style={{
          position: 'fixed', top: 0, left: 0, right: 0, background: '#553', color: 'white',
          padding: '8px 12px', textAlign: 'center', zIndex: 10000, fontSize: 13,
        }}>
          E2EE keys not loaded — please log out and log back in to enable encrypted messaging.
        </div>
      )}
      <Sidebar
        users={users}
        groups={groups}
        selectedUser={selectedUser}
        selectedGroup={selectedGroup}
        onSelectUser={handleSelectUser}
        onSelectGroup={handleSelectGroup}
        onCreateGroup={handleCreateGroup}
        typingUsers={typingUsers}
        onLogout={handleLogout}
        activeTab={activeTab}
        onTabChange={setActiveTab}
        onShowSecurity={() => setShowSecurity(true)}
      />
      <ChatArea
        selectedUser={chatTarget}
        messages={messages}
        onSendMessage={handleSendMessage}
        isTyping={isSelectedUserTyping}
        onBack={handleBack}
        currentUserId={myId}
      />
      {showSecurity && <SecurityDashboard onClose={() => setShowSecurity(false)} />}
    </div>
  );
}
