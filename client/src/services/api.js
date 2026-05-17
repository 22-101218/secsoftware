import axios from 'axios';
import { signRequest } from './hmac';

const API_URL = import.meta.env.VITE_API_URL || 'http://localhost:5000/api';

if (import.meta.env.PROD && !API_URL.startsWith('https://')) {
  console.error('API URL must use HTTPS in production for security');
}

const api = axios.create({
  baseURL: API_URL,
  headers: { 'Content-Type': 'application/json' },
});

/**
 * Request interceptor — attaches JWT token AND HMAC signature.
 * The body string used for signing must be identical to the one sent on the
 * wire. axios serializes objects with JSON.stringify by default; we replicate
 * that here so the signature matches what the server recomputes.
 */
api.interceptors.request.use(
  async (config) => {
    const token = localStorage.getItem('token');
    if (token) config.headers.Authorization = `Bearer ${token}`;

    const hmacSecret = localStorage.getItem('hmacSecret');
    if (hmacSecret) {
      const ts = Date.now();
      // path the server signs: full /api/... path WITHOUT query string
      const url = new URL(config.url, config.baseURL ?? API_URL);
      const pathForSign = url.pathname; // includes /api prefix
      const bodyStr =
        config.data !== undefined && config.data !== null
          ? typeof config.data === 'string'
            ? config.data
            : JSON.stringify(config.data)
          : '';
      const sig = await signRequest({
        secretHex: hmacSecret,
        method: (config.method || 'get').toUpperCase(),
        path: pathForSign,
        body: bodyStr,
        timestampMs: ts,
      });
      config.headers['X-Timestamp'] = String(ts);
      config.headers['X-Signature'] = sig;
      // Ensure axios sends exactly the body we signed (string, not re-serialized)
      if (bodyStr && typeof config.data !== 'string') {
        config.data = bodyStr;
        config.headers['Content-Type'] = 'application/json';
      }
    }
    return config;
  },
  (error) => Promise.reject(error)
);

api.interceptors.response.use(
  (response) => response,
  (error) => {
    if (error.response?.status === 401) {
      localStorage.removeItem('token');
      localStorage.removeItem('user');
      localStorage.removeItem('hmacSecret');
      if (!window.location.pathname.includes('/login') &&
          !window.location.pathname.includes('/register')) {
        window.location.href = '/login';
      }
    }
    return Promise.reject(error);
  }
);

export const authAPI = {
  register: (data) => api.post('/auth/register', data),
  login: (data) => api.post('/auth/login', data),
  getMe: () => api.get('/auth/me'),
};

export const usersAPI = {
  getAll: (skip = 0, limit = 50) => api.get('/users', { params: { skip, limit } }),
  getById: (id) => api.get(`/users/${id}`),
};

export const keysAPI = {
  getPublicKey: (userId) => api.get(`/keys/${userId}`),
};

export const messagesAPI = {
  getConversation: (userId, skip = 0, limit = 100) =>
    api.get(`/messages/${userId}`, { params: { skip, limit } }),
  send: (data) => api.post('/messages', data),
};

export const groupsAPI = {
  getAll: (skip = 0, limit = 50) => api.get('/groups', { params: { skip, limit } }),
  create: (data) => api.post('/groups', data),
  getMembers: (groupId) => api.get(`/groups/${groupId}/members`),
  getMessages: (groupId, skip = 0, limit = 100) =>
    api.get(`/groups/${groupId}/messages`, { params: { skip, limit } }),
  sendMessage: (groupId, payload) => api.post(`/groups/${groupId}/message`, payload),
  removeMember: (groupId, memberId) => api.delete(`/groups/${groupId}/members/${memberId}`),
};

export const securityAPI = {
  getReport: () => api.get('/security/report'),
  getDbSnapshot: () => api.get('/security/db-snapshot'),
  tryServerDecrypt: (messageId) => api.post('/security/try-server-decrypt', { messageId }),
};

export default api;
