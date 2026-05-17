import { useState } from 'react';
import { useSocket } from '../context/SocketContext';

/**
 * Sidebar — Users list, Groups list, Create Group modal
 */
export default function Sidebar({
  users,
  groups,
  selectedUser,
  selectedGroup,
  onSelectUser,
  onSelectGroup,
  onCreateGroup,
  typingUsers,
  onLogout,
  activeTab,
  onTabChange,
  onShowSecurity,
}) {
  const [search, setSearch] = useState('');
  const { onlineUsers } = useSocket();
  const [showCreateGroup, setShowCreateGroup] = useState(false);
  const [groupName, setGroupName] = useState('');
  const [selectedMembers, setSelectedMembers] = useState([]);

  const filteredUsers = users.filter((u) =>
    u.username.toLowerCase().includes(search.toLowerCase())
  );

  const filteredGroups = (groups || []).filter((g) =>
    g.name.toLowerCase().includes(search.toLowerCase())
  );

  const isOnline = (userId) => onlineUsers.includes(userId) || onlineUsers.includes(userId?.toString());
  const isTyping = (userId) => typingUsers.includes(userId);

  const formatLastSeen = (date) => {
    if (!date) return '';
    const d = new Date(date);
    const now = new Date();
    const diffMins = Math.floor((now - d) / 60000);
    if (diffMins < 1) return 'just now';
    if (diffMins < 60) return `${diffMins}m ago`;
    if (diffMins < 1440) return `${Math.floor(diffMins / 60)}h ago`;
    return d.toLocaleDateString();
  };

  const toggleMember = (userId) => {
    setSelectedMembers((prev) =>
      prev.includes(userId) ? prev.filter((id) => id !== userId) : [...prev, userId]
    );
  };

  const handleCreateGroup = async () => {
    if (!groupName.trim() || selectedMembers.length === 0) return;
    await onCreateGroup(groupName.trim(), selectedMembers);
    setShowCreateGroup(false);
    setGroupName('');
    setSelectedMembers([]);
    onTabChange('groups');
  };

  return (
    <div className="sidebar">
      {/* Header */}
      <div className="sidebar-header">
        <div className="sidebar-header-left">
          <span className="sidebar-header-logo">🔐</span>
          <h2>Redacted</h2>
        </div>
        <div style={{ display: 'flex', gap: '8px' }}>
          <button className="security-btn" onClick={onShowSecurity} title="Security Report">
            🛡️
          </button>
          <button className="logout-btn" onClick={onLogout} id="logout-btn">
            Logout
          </button>
        </div>
      </div>

      {/* Tabs */}
      <div className="sidebar-tabs">
        <button
          className={`sidebar-tab ${activeTab === 'users' ? 'active' : ''}`}
          onClick={() => onTabChange('users')}
        >
          👤 Users
        </button>
        <button
          className={`sidebar-tab ${activeTab === 'groups' ? 'active' : ''}`}
          onClick={() => onTabChange('groups')}
        >
          👥 Groups
        </button>
      </div>

      {/* Search */}
      <div className="sidebar-search">
        <div className="search-input-wrapper">
          <span className="search-icon">🔍</span>
          <input
            type="text"
            className="search-input"
            placeholder={activeTab === 'users' ? 'Search users...' : 'Search groups...'}
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            id="search-input"
          />
        </div>
      </div>

      {/* Content */}
      <div className="user-list">
        {activeTab === 'users' ? (
          /* ---- User List ---- */
          filteredUsers.length === 0 ? (
            <div className="empty-list-msg">
              {search ? 'No users found' : 'No users available'}
            </div>
          ) : (
            filteredUsers.map((u) => (
              <div
                key={u._id}
                className={`user-item ${selectedUser?._id === u._id ? 'active' : ''}`}
                onClick={() => onSelectUser(u)}
                id={`user-${u._id}`}
              >
                <div className="user-avatar" style={{ backgroundColor: u.avatarColor || '#6C5CE7' }}>
                  {u.username.charAt(0).toUpperCase()}
                  <span className={`status-dot ${isOnline(u._id) ? 'online' : 'offline'}`} />
                </div>
                <div className="user-info">
                  <h4>{u.username}</h4>
                  {isTyping(u._id) ? (
                    <p className="typing-text">typing...</p>
                  ) : (
                    <p>
                      {isOnline(u._id)
                        ? 'Online'
                        : `Last seen ${formatLastSeen(u.lastSeen)}`}
                    </p>
                  )}
                </div>
              </div>
            ))
          )
        ) : (
          /* ---- Group List ---- */
          <>
            <div
              className="user-item create-group-btn"
              onClick={() => setShowCreateGroup(true)}
            >
              <div className="user-avatar" style={{ backgroundColor: '#00a884' }}>＋</div>
              <div className="user-info">
                <h4>Create New Group</h4>
                <p>Start a group conversation</p>
              </div>
            </div>

            {filteredGroups.length === 0 ? (
              <div className="empty-list-msg">
                {search ? 'No groups found' : 'No groups yet'}
              </div>
            ) : (
              filteredGroups.map((g) => (
                <div
                  key={g._id}
                  className={`user-item ${selectedGroup?._id === g._id ? 'active' : ''}`}
                  onClick={() => onSelectGroup(g)}
                  id={`group-${g._id}`}
                >
                  <div className="user-avatar" style={{ backgroundColor: g.avatarColor || '#6C5CE7' }}>
                    {g.name.charAt(0).toUpperCase()}
                  </div>
                  <div className="user-info">
                    <h4>{g.name}</h4>
                    <p>{g.members?.length || 0} members</p>
                  </div>
                </div>
              ))
            )}
          </>
        )}
      </div>

      {/* Create Group Modal */}
      {showCreateGroup && (
        <div className="modal-overlay" onClick={() => setShowCreateGroup(false)}>
          <div className="modal-card" onClick={(e) => e.stopPropagation()}>
            <h3>Create Group</h3>
            <input
              type="text"
              className="form-input"
              placeholder="Group name"
              value={groupName}
              onChange={(e) => setGroupName(e.target.value)}
              autoFocus
            />
            <div className="modal-member-list">
              <p className="modal-label">Select members:</p>
              {users.map((u) => (
                <label key={u._id} className="member-checkbox">
                  <input
                    type="checkbox"
                    checked={selectedMembers.includes(u._id)}
                    onChange={() => toggleMember(u._id)}
                  />
                  <span
                    className="user-avatar user-avatar-small"
                    style={{ backgroundColor: u.avatarColor || '#6C5CE7' }}
                  >
                    {u.username.charAt(0).toUpperCase()}
                  </span>
                  <span>{u.username}</span>
                </label>
              ))}
            </div>
            <div className="modal-actions">
              <button className="modal-btn cancel" onClick={() => setShowCreateGroup(false)}>
                Cancel
              </button>
              <button
                className="modal-btn confirm"
                onClick={handleCreateGroup}
                disabled={!groupName.trim() || selectedMembers.length === 0}
              >
                Create ({selectedMembers.length} selected)
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
