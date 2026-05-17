import { createContext, useContext, useEffect, useState, useRef } from 'react';
import { io } from 'socket.io-client';
import { useAuth } from './AuthContext';

const SocketContext = createContext(null);

const SOCKET_URL = import.meta.env.VITE_API_URL?.replace('/api', '') || 'http://localhost:5000';

/**
 * SocketProvider — Manages Socket.IO connection and online users
 * 
 * Provides:
 * - socket: the Socket.IO client instance
 * - onlineUsers: array of online user IDs
 * - isConnected: socket connection status
 */
export function SocketProvider({ children }) {
  const { token, user } = useAuth();
  const [onlineUsers, setOnlineUsers] = useState([]);
  const [isConnected, setIsConnected] = useState(false);
  const socketRef = useRef(null);
  // Track socket instance in state so consumers re-render on change
  const [socket, setSocket] = useState(null);

  useEffect(() => {
    if (token && user) {
      // Create socket connection with JWT authentication
      const newSocket = io(SOCKET_URL, {
        auth: { token },
        reconnection: true,
        reconnectionDelay: 1000,
        reconnectionAttempts: 10, // Limit reconnection attempts to prevent zombie connections
        reconnectionDelayMax: 5000,
      });

      newSocket.on('connect', () => {
        setIsConnected(true);
      });

      newSocket.on('disconnect', () => {
        setIsConnected(false);
      });

      newSocket.on('online-users', (users) => {
        setOnlineUsers(users);
      });

      newSocket.on('connect_error', (err) => {
        console.error('Socket connection error:', err.message);
        setIsConnected(false);
      });

      socketRef.current = newSocket;
      setSocket(newSocket);

      return () => {
        newSocket.disconnect();
        socketRef.current = null;
        setSocket(null);
      };
    }
  }, [token, user]);

  return (
    <SocketContext.Provider value={{
      socket,
      onlineUsers,
      isConnected,
    }}>
      {children}
    </SocketContext.Provider>
  );
}

export const useSocket = () => {
  const context = useContext(SocketContext);
  if (!context) throw new Error('useSocket must be used within SocketProvider');
  return context;
};
