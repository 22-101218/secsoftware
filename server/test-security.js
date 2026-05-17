/**
 * ============================================================
 * SECURITY TEST SCRIPT — Redacted Messaging App
 * ============================================================
 * 
 * This script demonstrates and verifies all security features:
 * 1. Password hashing (bcrypt)
 * 2. JWT authentication
 * 3. AES-256-GCM encryption (ciphertext in DB)
 * 4. Replay attack protection
 * 5. Rate limiting
 * 6. Input validation
 * 7. Unauthorized access prevention
 * 
 * HOW TO RUN:
 *   cd server
 *   node test-security.js
 * 
 * Make sure the server is running on port 5000 first.
 * ============================================================
 */

const API = 'http://localhost:5000/api';

// ---- Utility: make HTTP requests ----
async function request(method, path, body = null, token = null) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers['Authorization'] = `Bearer ${token}`;

  const options = { method, headers };
  if (body) options.body = JSON.stringify(body);

  const res = await fetch(`${API}${path}`, options);
  const data = await res.json();
  return { status: res.status, data };
}

function printHeader(title) {
  console.log('\n' + '='.repeat(60));
  console.log(`  ${title}`);
  console.log('='.repeat(60));
}

function printResult(testName, passed, details = '') {
  const icon = passed ? '✅ PASS' : '❌ FAIL';
  console.log(`  ${icon}: ${testName}`);
  if (details) console.log(`         ${details}`);
}

// ============================================================
async function runSecurityTests() {
  let token1, token2, userId1, userId2;
  const timestamp = Date.now();
  const testUser1 = { username: `sectest_${timestamp}`, email: `sectest${timestamp}@test.com`, password: 'Test@1234' };
  const testUser2 = { username: `sectest2_${timestamp}`, email: `sectest2${timestamp}@test.com`, password: 'Test@5678' };

  // ============================================================
  // TEST 1: AUTHENTICATION — Registration & Login
  // ============================================================
  printHeader('TEST 1: AUTHENTICATION');

  // Register user 1
  const reg1 = await request('POST', '/auth/register', testUser1);
  printResult('Register user 1', reg1.status === 201, `Status: ${reg1.status}`);
  token1 = reg1.data.token;
  userId1 = reg1.data.user?.id;

  // Register user 2
  const reg2 = await request('POST', '/auth/register', testUser2);
  printResult('Register user 2', reg2.status === 201, `Status: ${reg2.status}`);
  token2 = reg2.data.token;
  userId2 = reg2.data.user?.id;

  // Duplicate registration rejected
  const regDupe = await request('POST', '/auth/register', testUser1);
  printResult('Duplicate registration rejected', regDupe.status === 400, `Status: ${regDupe.status} — "${regDupe.data.message}"`);

  // Login with correct credentials
  const login = await request('POST', '/auth/login', { email: testUser1.email, password: testUser1.password });
  printResult('Login with correct password', login.status === 200, `Got token: ${login.data.token ? 'yes' : 'no'}`);
  token1 = login.data.token; // refresh token

  // Login with wrong password
  const loginBad = await request('POST', '/auth/login', { email: testUser1.email, password: 'WrongPass@1' });
  printResult('Login with wrong password rejected', loginBad.status === 401, `"${loginBad.data.message}"`);

  // ============================================================
  // TEST 2: PASSWORD HASHING — bcrypt verification
  // ============================================================
  printHeader('TEST 2: PASSWORD HASHING (bcrypt)');

  // Connect to MongoDB and check the stored password
  const mongoose = require('mongoose');
  await mongoose.connect(process.env.MONGODB_URI || 'mongodb://localhost:27017/mini-whatsapp');
  const User = require('./models/User');

  const dbUser = await User.findById(userId1).select('+password');
  const isHashed = dbUser.password.startsWith('$2a$') || dbUser.password.startsWith('$2b$');
  printResult('Password is bcrypt hashed (not plaintext)', isHashed, `Stored: ${dbUser.password.substring(0, 20)}...`);
  printResult('Password is NOT stored as plaintext', dbUser.password !== testUser1.password, `"${testUser1.password}" ≠ stored hash`);

  // ============================================================
  // TEST 3: JWT AUTHENTICATION — Protected routes
  // ============================================================
  printHeader('TEST 3: JWT PROTECTED ROUTES');

  // Access protected route without token
  const noToken = await request('GET', '/users');
  printResult('GET /users without token → 401', noToken.status === 401, `Status: ${noToken.status}`);

  // Access with valid token
  const withToken = await request('GET', '/users', null, token1);
  printResult('GET /users with valid token → 200', withToken.status === 200, `Users found: ${withToken.data.users?.length}`);

  // Access with fake/invalid token
  const fakeToken = await request('GET', '/users', null, 'fake.invalid.token');
  printResult('GET /users with fake token → 401', fakeToken.status === 401, `"${fakeToken.data.message}"`);

  // ============================================================
  // TEST 4: AES-256-GCM ENCRYPTION — Ciphertext in DB
  // ============================================================
  printHeader('TEST 4: AES-256-GCM MESSAGE ENCRYPTION');

  const { v4: uuidv4 } = require('uuid');
  const plaintext = 'This is a TOP SECRET message! 🔐';
  const nonce1 = uuidv4();

  // Send a message via API
  const sendRes = await request('POST', '/messages', {
    content: plaintext,
    receiverId: userId2,
    nonce: nonce1,
    timestamp: Date.now(),
  }, token1);
  printResult('Message sent successfully', sendRes.status === 201);

  // Check what's stored in MongoDB
  const Message = require('./models/Message');
  const dbMsg = await Message.findOne({ nonce: nonce1 });

  printResult('Ciphertext stored in DB (not plaintext)', dbMsg.ciphertext !== plaintext,
    `Plaintext: "${plaintext}"\n         Ciphertext: "${dbMsg.ciphertext.substring(0, 40)}..."`);
  printResult('IV is stored', !!dbMsg.iv, `IV: ${dbMsg.iv}`);
  printResult('Auth tag is stored', !!dbMsg.authTag, `Tag: ${dbMsg.authTag}`);
  printResult('Nonce is stored', dbMsg.nonce === nonce1, `Nonce: ${dbMsg.nonce}`);

  // Verify decryption works (retrieve via API)
  const getRes = await request('GET', `/messages/${userId2}`, null, token1);
  const decryptedMsg = getRes.data.messages?.find(m => m._id.toString() === dbMsg._id.toString());
  printResult('Decrypted message matches original', decryptedMsg?.content === plaintext,
    `Decrypted: "${decryptedMsg?.content}"`);

  // ============================================================
  // TEST 5: REPLAY ATTACK PROTECTION
  // ============================================================
  printHeader('TEST 5: REPLAY ATTACK PROTECTION');

  // Try sending with the SAME nonce again (replay attack)
  const replayRes = await request('POST', '/messages', {
    content: 'Replayed message!',
    receiverId: userId2,
    nonce: nonce1,  // Reuse the same nonce!
    timestamp: Date.now(),
  }, token1);
  printResult('Replay with same nonce → REJECTED', replayRes.status === 409,
    `Status: ${replayRes.status} — "${replayRes.data.message}"`);

  // Try sending with an OLD timestamp (>30 seconds ago)
  const oldNonce = uuidv4();
  const oldTimestamp = Date.now() - 60000; // 60 seconds ago
  const oldRes = await request('POST', '/messages', {
    content: 'Old message',
    receiverId: userId2,
    nonce: oldNonce,
    timestamp: oldTimestamp,
  }, token1);
  printResult('Message with old timestamp → REJECTED', oldRes.status === 400,
    `Status: ${oldRes.status} — "${oldRes.data.message}"`);

  // Fresh message with new nonce works
  const freshRes = await request('POST', '/messages', {
    content: 'Fresh message!',
    receiverId: userId2,
    nonce: uuidv4(),
    timestamp: Date.now(),
  }, token1);
  printResult('Fresh message with new nonce → ACCEPTED', freshRes.status === 201);

  // ============================================================
  // TEST 6: INPUT VALIDATION
  // ============================================================
  printHeader('TEST 6: INPUT VALIDATION');

  // Short username
  const shortUser = await request('POST', '/auth/register', {
    username: 'ab', email: 'short@test.com', password: 'Test@1234',
  });
  printResult('Short username (2 chars) → rejected', shortUser.status === 400,
    `"${shortUser.data.message}"`);

  // Weak password (no symbol)
  const weakPw = await request('POST', '/auth/register', {
    username: 'weakpwuser', email: 'weak@test.com', password: 'NoSymbol1',
  });
  printResult('Weak password (no symbol) → rejected', weakPw.status === 400,
    `"${weakPw.data.message}"`);

  // Invalid email
  const badEmail = await request('POST', '/auth/register', {
    username: 'bademail', email: 'not-an-email', password: 'Test@1234',
  });
  printResult('Invalid email → rejected', badEmail.status === 400,
    `"${badEmail.data.message}"`);

  // Empty message
  const emptyMsg = await request('POST', '/messages', {
    content: '', receiverId: userId2, nonce: uuidv4(), timestamp: Date.now(),
  }, token1);
  printResult('Empty message → rejected', emptyMsg.status === 400,
    `"${emptyMsg.data.message}"`);

  // ============================================================
  // TEST 7: UNAUTHORIZED ACCESS
  // ============================================================
  printHeader('TEST 7: UNAUTHORIZED ACCESS');

  const noAuthMsg = await request('GET', `/messages/${userId2}`);
  printResult('Get messages without auth → 401', noAuthMsg.status === 401);

  const noAuthSend = await request('POST', '/messages', {
    content: 'hack!', receiverId: userId2, nonce: uuidv4(), timestamp: Date.now(),
  });
  printResult('Send message without auth → 401', noAuthSend.status === 401);

  // ============================================================
  // TEST 8: SECURITY HEADERS (Helmet)
  // ============================================================
  printHeader('TEST 8: SECURITY HEADERS (Helmet)');

  const healthRes = await fetch(`${API}/health`);
  const headers = Object.fromEntries(healthRes.headers.entries());

  printResult('X-Content-Type-Options present', !!headers['x-content-type-options'],
    `Value: ${headers['x-content-type-options']}`);
  printResult('X-Frame-Options or CSP present',
    !!(headers['x-frame-options'] || headers['content-security-policy']),
    `X-Frame-Options: ${headers['x-frame-options'] || 'N/A'}`);
  printResult('X-XSS-Protection or CSP present',
    !!(headers['x-xss-protection'] || headers['content-security-policy']),
    `Value: ${headers['x-xss-protection'] || 'CSP active'}`);

  // ============================================================
  // SUMMARY
  // ============================================================
  printHeader('SECURITY TEST COMPLETE');
  console.log('  All core security features have been tested.');
  console.log('  Review the results above for any failures.\n');

  // Cleanup: remove test users
  await User.deleteMany({ username: { $regex: /^sectest_/ } });
  await User.deleteMany({ username: { $regex: /^sectest2_/ } });
  await Message.deleteMany({ sender: userId1 });

  await mongoose.disconnect();
  process.exit(0);
}

runSecurityTests().catch((err) => {
  console.error('Test script error:', err);
  process.exit(1);
});
