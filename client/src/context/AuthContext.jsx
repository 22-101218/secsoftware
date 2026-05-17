import { createContext, useContext, useState, useEffect } from 'react';
import { authAPI } from '../services/api';
import E2EE from '../services/e2ee';

const AuthContext = createContext(null);

/**
 * Stores JWT + hmacSecret + user, generates RSA keypair on register, and
 * decrypts the encrypted private key on login. The decrypted private key
 * lives in E2EE.privateKey (module-level, in memory only) for the session.
 */
export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [token, setToken] = useState(localStorage.getItem('token'));
  const [loading, setLoading] = useState(true);
  const [keysLoaded, setKeysLoaded] = useState(false);

  useEffect(() => {
    const verifyToken = async () => {
      if (token) {
        try {
          const res = await authAPI.getMe();
          setUser(res.data.user);
          // NB: on page refresh, the in-memory private key is GONE. The user
          // must re-enter their password (via login) to recover it. For now
          // we mark keys as not loaded; pages that need E2EE will prompt or
          // gracefully degrade. This is the standard trade-off for E2EE in
          // a stateless web client.
          setKeysLoaded(E2EE.hasKeys);
        } catch {
          localStorage.removeItem('token');
          localStorage.removeItem('user');
          localStorage.removeItem('hmacSecret');
          setToken(null);
          setUser(null);
        }
      }
      setLoading(false);
    };
    verifyToken();
  }, [token]);

  const login = async (email, password) => {
    const res = await authAPI.login({ email, password });
    const { token: newToken, hmacSecret, user: userData } = res.data;

    localStorage.setItem('token', newToken);
    if (hmacSecret) localStorage.setItem('hmacSecret', hmacSecret);
    localStorage.setItem('user', JSON.stringify(userData));
    setToken(newToken);
    setUser(userData);

    // Decrypt the private key locally using the password
    if (userData.encryptedPrivateKey && userData.keySalt && userData.publicKey) {
      const salt = E2EE.unb64(userData.keySalt);
      const priv = await E2EE.decryptPrivateKeyFromServer({
        password,
        salt,
        blobB64: userData.encryptedPrivateKey,
      });
      const pub = await E2EE.importPublicJwk(userData.publicKey);
      await E2EE.setKeyPair(pub, priv);
      setKeysLoaded(true);
    }

    return res.data;
  };

  const register = async (username, email, password) => {
    // 1. Generate RSA-2048 keypair locally
    const pair = await E2EE.generateKeyPair();
    const publicKey = await E2EE.exportPublicJwk(pair.publicKey);

    // 2. Derive KEK and encrypt the private key
    const salt = E2EE.randomBytes(16);
    const encryptedPrivateKey = await E2EE.encryptPrivateKeyForServer({
      password,
      salt,
      privateKey: pair.privateKey,
    });
    const keySalt = E2EE.b64(salt);

    const res = await authAPI.register({
      username,
      email,
      password,
      publicKey,
      encryptedPrivateKey,
      keySalt,
    });
    const { token: newToken, hmacSecret, user: userData } = res.data;

    localStorage.setItem('token', newToken);
    if (hmacSecret) localStorage.setItem('hmacSecret', hmacSecret);
    localStorage.setItem('user', JSON.stringify(userData));
    setToken(newToken);
    setUser(userData);

    await E2EE.setKeyPair(pair.publicKey, pair.privateKey);
    setKeysLoaded(true);

    return res.data;
  };

  const logout = () => {
    localStorage.removeItem('token');
    localStorage.removeItem('user');
    localStorage.removeItem('hmacSecret');
    E2EE.clearKeys();
    setToken(null);
    setUser(null);
    setKeysLoaded(false);
  };

  return (
    <AuthContext.Provider value={{ user, token, login, register, logout, loading, keysLoaded }}>
      {children}
    </AuthContext.Provider>
  );
}

export const useAuth = () => {
  const context = useContext(AuthContext);
  if (!context) throw new Error('useAuth must be used within AuthProvider');
  return context;
};
