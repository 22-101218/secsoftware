import { useState, useMemo } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';

/**
 * Password strength rules — each rule has a label, a regex test,
 * and will be displayed as a live checklist under the password field.
 */
const PASSWORD_RULES = [
  { id: 'length',  label: 'At least 8 characters',        test: (pw) => pw.length >= 8 },
  { id: 'upper',   label: 'One uppercase letter (A-Z)',    test: (pw) => /[A-Z]/.test(pw) },
  { id: 'lower',   label: 'One lowercase letter (a-z)',    test: (pw) => /[a-z]/.test(pw) },
  { id: 'number',  label: 'One number (0-9)',              test: (pw) => /[0-9]/.test(pw) },
  { id: 'special', label: 'One special character (!@#$…)',  test: (pw) => /[!@#$%^&*()_+\-=\[\]{};':"\\|,.<>\/?]/.test(pw) },
];

/**
 * Compute password strength as a score 0–5 and a label.
 */
function getPasswordStrength(pw) {
  if (!pw) return { score: 0, label: '', color: '' };

  const passed = PASSWORD_RULES.filter((r) => r.test(pw)).length;

  if (passed <= 1) return { score: passed, label: 'Very Weak', color: '#ef4444' };
  if (passed === 2) return { score: passed, label: 'Weak',      color: '#f97316' };
  if (passed === 3) return { score: passed, label: 'Fair',      color: '#eab308' };
  if (passed === 4) return { score: passed, label: 'Strong',    color: '#22c55e' };
  return               { score: passed, label: 'Very Strong', color: '#00a884' };
}

/**
 * Register Page — Creates new user accounts
 */
export default function Register() {
  const [username, setUsername] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const { register } = useAuth();
  const navigate = useNavigate();

  // Live password strength
  const strength = useMemo(() => getPasswordStrength(password), [password]);
  const allRulesPassed = strength.score === PASSWORD_RULES.length;

  const handleSubmit = async (e) => {
    e.preventDefault();
    setError('');

    if (username.length < 3) {
      setError('Username must be at least 3 characters');
      return;
    }

    if (!allRulesPassed) {
      setError('Please meet all password requirements');
      return;
    }

    if (password !== confirmPassword) {
      setError('Passwords do not match');
      return;
    }

    setLoading(true);

    try {
      await register(username, email, password);
      navigate('/');
    } catch (err) {
      const msg = err.response?.data?.message ||
                  err.response?.data?.errors?.[0]?.message ||
                  'Registration failed. Please try again.';
      setError(msg);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="auth-container">
      <div className="auth-card">
        <div className="auth-logo">
          <div className="auth-logo-icon">🔐</div>
          <h1>Redacted</h1>
          <p>Create your secure account</p>
        </div>

        {error && (
          <div className="auth-error" id="register-error">
            <span>⚠️</span>
            <span>{error}</span>
          </div>
        )}

        <form className="auth-form" onSubmit={handleSubmit}>
          <div className="form-group">
            <label htmlFor="register-username">Username</label>
            <input
              type="text"
              id="register-username"
              className="form-input"
              placeholder="Choose a username"
              value={username}
              onChange={(e) => setUsername(e.target.value)}
              required
              minLength={3}
              maxLength={30}
              autoComplete="username"
            />
          </div>

          <div className="form-group">
            <label htmlFor="register-email">Email</label>
            <input
              type="email"
              id="register-email"
              className="form-input"
              placeholder="Enter your email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
              autoComplete="email"
            />
          </div>

          <div className="form-group">
            <label htmlFor="register-password">Password</label>
            <input
              type="password"
              id="register-password"
              className="form-input"
              placeholder="Enter a strong password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
              autoComplete="new-password"
            />

            {/* ---- Password Strength Meter ---- */}
            {password && (
              <div className="pw-strength">
                <div className="pw-strength-bar-track">
                  <div
                    className="pw-strength-bar-fill"
                    style={{
                      width: `${(strength.score / PASSWORD_RULES.length) * 100}%`,
                      background: strength.color,
                    }}
                  />
                </div>
                <span className="pw-strength-label" style={{ color: strength.color }}>
                  {strength.label}
                </span>
              </div>
            )}

            {/* ---- Requirements Checklist ---- */}
            <ul className="pw-rules">
              {PASSWORD_RULES.map((rule) => {
                const passed = password ? rule.test(password) : false;
                return (
                  <li key={rule.id} className={`pw-rule ${passed ? 'passed' : ''}`}>
                    <span className="pw-rule-icon">{passed ? '✓' : '○'}</span>
                    <span>{rule.label}</span>
                  </li>
                );
              })}
            </ul>
          </div>

          <div className="form-group">
            <label htmlFor="register-confirm">Confirm Password</label>
            <input
              type="password"
              id="register-confirm"
              className="form-input"
              placeholder="Confirm your password"
              value={confirmPassword}
              onChange={(e) => setConfirmPassword(e.target.value)}
              required
              autoComplete="new-password"
            />
            {confirmPassword && password !== confirmPassword && (
              <span className="pw-mismatch">Passwords do not match</span>
            )}
          </div>

          <button
            type="submit"
            className="auth-btn"
            disabled={loading}
            id="register-btn"
          >
            {loading && <span className="spinner" />}
            {loading ? 'Creating account...' : 'Create Account'}
          </button>
        </form>

        <div className="auth-footer">
          Already have an account?{' '}
          <Link to="/login">Sign in</Link>
        </div>
      </div>
    </div>
  );
}
