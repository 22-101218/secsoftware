# 🔐 Redacted — Complete Project Guide

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Prerequisites & Installation](#2-prerequisites--installation)
3. [How to Run](#3-how-to-run)
4. [How to Use](#4-how-to-use)
5. [Project Structure](#5-project-structure)
6. [Security Features](#6-security-features)
7. [How to Test Security](#7-how-to-test-security)
8. [Data Flow Diagrams](#8-data-flow-diagrams)
9. [Database Schemas](#9-database-schemas)
10. [API Reference](#10-api-reference)
11. [Troubleshooting](#11-troubleshooting)

---

## 1. Project Overview

**Redacted** is a secure real-time messaging platform demonstrating cybersecurity principles.

| Principle | How We Implement It |
|-----------|-------------------|
| **Confidentiality** | AES-256-GCM encryption — messages stored as ciphertext |
| **Integrity** | GCM authentication tag detects tampering |
| **Authentication** | bcrypt (12 rounds) + JWT (24h expiry) |
| **Non-repudiation** | Messages tied to authenticated user IDs via JWT |
| **Replay Protection** | UUID nonce + 30-second timestamp window |
| **Defense in Depth** | Helmet, CORS, per-user rate limiting, validation, audit logs |
| **Audit Trail** | Every event logged with IP, user, encryption proof |

### Key Features

- **DM Chat** — Real-time 1-on-1 encrypted messaging
- **Group Chat** — Create groups, add members, encrypted group messages
- **Security Dashboard** — In-app live audit with encryption proof for every message
- **Audit Logging** — Every login, registration, message, and attack is recorded
- **Per-User Rate Limiting** — 5 login attempts per account (not per IP)
- **Password Strength Meter** — Live feedback with requirements checklist
- **Typing indicators, read receipts, online/offline status**

---

## 2. Prerequisites & Installation

### Required Software

1. **Node.js** (v18 or higher)
   - Download: https://nodejs.org/
   - Verify: open a terminal and run `node --version`

2. **MongoDB** (v6 or higher)
   - Download: https://www.mongodb.com/try/download/community
   - Or use MongoDB Atlas (cloud): https://www.mongodb.com/atlas
   - Verify: the MongoDB service should be running

3. **A web browser** (Brave, Chrome, Firefox, Edge)

### Installation Steps

Open a terminal (PowerShell, Command Prompt, or Git Bash) and run:

```bash
# Step 1: Navigate to the project folder
cd secsoftware

# Step 2: Install root dependencies (concurrently — runs server + client together)
npm install

# Step 3: Install server dependencies
cd server
npm install

# Step 4: Install client dependencies
cd ../client
npm install

# Step 5: Go back to root
cd ..
```

### Environment Configuration

The server uses a `.env` file located at `server/.env`. It is already pre-configured for local development:

```env
PORT=5000                          # Server port
MONGODB_URI=mongodb://localhost:27017/mini-whatsapp   # MongoDB connection
JWT_SECRET=a3f8b2c9d1...           # Secret key for signing JWT tokens
ENCRYPTION_KEY=a1b2c3d4e5...       # 256-bit key for AES encryption (64 hex chars)
CLIENT_URL=http://localhost:5173   # Frontend URL (for CORS)
```

> ⚠️ **For production**: Generate new random keys using:
> ```bash
> node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"   # JWT_SECRET
> node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"   # ENCRYPTION_KEY
> ```

---

## 3. How to Run the Application

### Start Everything (Recommended)

From the project root folder:

```bash
npm run dev
```

This starts **both** the backend server and frontend client simultaneously.

You will see output like:

```
✅ MongoDB connected: localhost
🚀 Redacted Server running on port 5000
📡 API: http://localhost:5000/api
🔌 Socket.IO: ws://localhost:5000
🔒 Security: Helmet, CORS, Rate Limiting, JWT, AES-256-GCM

VITE v8.0.13  ready in 278 ms
➜  Local:   http://localhost:5173/
```

### Start Individually (if needed)

```bash
# Terminal 1 — Start server only
cd server
npm run dev

# Terminal 2 — Start client only
cd client
npm run dev
```

### Access the Application

Open your browser and go to: **http://localhost:5173**

---

## 4. How to Use the Application

### Step 1: Register Account #1

1. Open **http://localhost:5173** in a browser tab
2. Click **"Create one"** to go to the registration page
3. Enter:
   - **Username**: e.g. `alice`
   - **Email**: e.g. `alice@test.com`
   - **Password**: Must meet all 5 requirements:
     - At least 8 characters
     - One uppercase letter (A-Z)
     - One lowercase letter (a-z)
     - One number (0-9)
     - One special character (!@#$%^&*...)
   - Example: `Alice@123`
4. Watch the **password strength meter** fill as you type — all checkmarks must turn green
5. Click **"Create Account"**
6. You will be redirected to the chat page

### Step 2: Register Account #2

1. Open a **private/incognito window** (or a different browser)
2. Go to **http://localhost:5173**
3. Register a second account:
   - **Username**: e.g. `bob`
   - **Email**: e.g. `bob@test.com`
   - **Password**: e.g. `Bob@12345`
4. Click **"Create Account"**

### Step 3: Start a DM Chat

1. In **Alice's tab**: you will see "bob" in the sidebar with a green dot (online)
2. Make sure the **👤 Users** tab is selected in the sidebar
3. Click on **bob** to open the chat
4. Type a message and hit Enter or click the send button (➤)
5. Switch to **Bob's tab**: the message appears instantly in real-time!
6. Reply from Bob — Alice receives it instantly too

### Step 4: Create a Group Chat

1. In the sidebar, click the **👥 Groups** tab
2. Click the **"+ Create New Group"** button at the top
3. A modal will appear:
   - Enter a group name (e.g. "Project Team")
   - Check the boxes next to the users you want to add
   - Click **"Create"**
4. The group appears in your groups list
5. Click the group to open it → type and send messages
6. All members receive messages in real-time

### Step 5: View the Security Dashboard

1. Click the **🛡️** shield button in the sidebar header (next to Logout)
2. The Security Dashboard opens as an overlay. **Every section includes a written explanation** describing what each check means and what the current state is. The sections are:
   - **⚙️ System Status** — database connection, uptime, Node.js version. The explanation confirms whether the database is operational.
   - **👥 Users** — total, online, and offline user counts with a note about password hashing.
   - **🔐 Encryption** — algorithm, key length, IV, auth tag, sample ciphertext from DB. The explanation describes AES-256-GCM, why the IV is randomized, and confirms whether all messages are encrypted.
   - **🔑 Authentication** — JWT method, token expiry, bcrypt status. The explanation covers how tokens work and why bcrypt is used.
   - **🛡️ Replay Protection** — nonce uniqueness check with a written summary of how many nonces are unique vs. total messages.
   - **🚦 Rate Limiting** — per-user limits with an explanation of how email+IP keying works.
   - **📋 HTTP Headers** — Helmet headers with descriptions of what each header prevents (MIME sniffing, clickjacking).
   - **✅ Input Validation** — password policy and sanitization details.
   - **📜 Activity Log** — every event with expandable details.
3. Click any event in the Activity Log to expand it. Each expanded entry shows:
   - **A written paragraph** explaining exactly what happened in plain English (e.g., "User 'alice' sent an encrypted message at... The plaintext was encrypted using AES-256-GCM... The original plaintext was NOT stored in the database.")
   - **Technical details**: IP address, nonce, timestamps
   - For `MESSAGE_SENT`: full encryption proof — ciphertext preview, IV, auth tag, algorithm, "Plaintext Stored: NO ✅"
   - For `LOGIN_FAILED`: email, IP, failure reason
   - For `REPLAY_BLOCKED`: nonce, reason, IP
4. Click **🔄 Refresh** to re-run the audit live
5. Click **✕** or the backdrop to close

### Features to Test

| Feature | How to Test |
|---------|------------|
| **Real-time messaging** | Send messages between tabs — they appear instantly |
| **Typing indicator** | Start typing in one tab — the other tab shows "typing..." |
| **Online/offline status** | Close one tab — the other shows the user as offline |
| **Read receipts** | Send a message, then open the conversation on the receiver's side — sender sees ✓✓ (blue) |
| **Group chat** | Create a group, add members, send messages from multiple accounts |
| **Security dashboard** | Click 🛡️ → inspect encryption proof per message |
| **Per-user rate limiting** | Try 6+ wrong logins on one account → locked. Other account still works |
| **Search** | Type in the search box in the sidebar to filter users or groups |
| **Password strength** | On the Register page, watch the meter and checklist update as you type |
| **Logout** | Click the "Logout" button in the sidebar header |

---

## 5. Project Structure

```
secsoftware/
├── server/                          # BACKEND (Node.js + Express)
│   ├── index.js                     # Entry point: Express, middleware, routes, Socket.IO
│   ├── config/db.js                 # MongoDB connection
│   ├── models/
│   │   ├── User.js                  # User: username, email, bcrypt hash, online status
│   │   ├── Message.js               # Message: ciphertext, IV, authTag, nonce, isGroup
│   │   ├── Group.js                 # Group: name, admin, members, avatarColor
│   │   └── AuditLog.js             # AuditLog: event, userId, IP, details, timestamp
│   ├── encryption/crypto.js         # AES-256-GCM encrypt() / decrypt()
│   ├── middleware/
│   │   ├── auth.js                  # JWT verification
│   │   ├── validate.js              # Input validation (express-validator)
│   │   └── replayProtection.js      # Nonce + timestamp + audit logging
│   ├── routes/
│   │   ├── auth.js                  # POST /register, /login, GET /me + audit
│   │   ├── users.js                 # GET /users
│   │   ├── messages.js              # GET/POST /messages + encryption audit
│   │   ├── groups.js                # Group CRUD + encrypted group messages
│   │   └── security.js              # GET /security/report (live audit)
│   ├── sockets/socketHandler.js     # Socket.IO: DM relay, group rooms, typing
│   ├── test-security.js             # Automated security test script
│   └── .env                         # Secrets (JWT, encryption key, DB URI)
│
├── client/                          # FRONTEND (React + Vite)
│   ├── src/
│   │   ├── App.jsx                  # Router: Login, Register, Chat
│   │   ├── index.css                # Dark-mode design system (1500+ lines)
│   │   ├── context/
│   │   │   ├── AuthContext.jsx      # Auth state + token management
│   │   │   └── SocketContext.jsx    # Socket.IO + infinite reconnection
│   │   ├── pages/
│   │   │   ├── Login.jsx            # Login form
│   │   │   ├── Register.jsx         # Registration + password strength meter
│   │   │   └── Chat.jsx             # Main page: sidebar + chat + security
│   │   ├── components/
│   │   │   ├── Sidebar.jsx          # Users/Groups tabs + create group modal
│   │   │   ├── ChatArea.jsx         # Messages + input (DM & group)
│   │   │   ├── MessageBubble.jsx    # Message with sender name (groups)
│   │   │   ├── SecurityDashboard.jsx # Live security report + audit log
│   │   │   ├── TypingIndicator.jsx  # Animated dots
│   │   │   └── ProtectedRoute.jsx   # Auth guard
│   │   └── services/api.js          # Axios: auth, messages, groups, security
│   └── package.json
│
├── GUIDE.md                         # This file
└── README.md                        # Quick overview
```

---

## 6. Security Features

### 6.1 Password Hashing with bcrypt

**File**: `server/models/User.js`

**What it does**: When a user registers, their password is hashed using bcrypt before being saved to MongoDB. The original plaintext password is NEVER stored.

**How it works**:
1. User submits password: `Alice@123`
2. bcrypt generates a random salt (12 rounds)
3. Password + salt → hashed: `$2a$12$516qeRKcMTreB...` (60 characters)
4. Only the hash is stored in MongoDB
5. On login, `bcrypt.compare()` checks the submitted password against the hash

**Why 12 salt rounds?** Each extra round doubles the computation time. 12 rounds takes ~250ms — slow enough to resist brute-force attacks, fast enough for good UX.

**Why bcrypt and not SHA-256?** SHA-256 is a general-purpose hash — it’s fast, which makes it easy to brute-force. bcrypt is specifically designed for passwords: it’s intentionally slow and includes a salt to prevent rainbow table attacks.

**Password policy**: 8+ chars, uppercase, lowercase, number, special character.

---

### 6.2 JWT (JSON Web Token) Authentication

**Files**: `server/routes/auth.js`, `server/middleware/auth.js`

**What it does**: After login, the server creates a signed token that the client sends with every request to prove their identity.

**How it works**:
1. User logs in with correct credentials
2. Server creates a JWT: `jwt.sign({ id: userId }, SECRET, { expiresIn: '24h' })`
3. Token is sent to the client and stored in localStorage
4. Every API request includes the header: `Authorization: Bearer <token>`
5. Server middleware verifies the token: `jwt.verify(token, SECRET)`
6. If valid, the user ID is extracted and the request proceeds
7. If invalid/expired → 401 Unauthorized

**Token structure** (3 parts separated by dots):
```
eyJhbGciOiJIUzI1NiJ9.eyJpZCI6IjY0YTFiMmMzZDQifQ.signatureHere
 └─── Header ────────┘ └──── Payload ──────────────┘ └── Signature ┘
```

**Security notes**:
- Token payload contains ONLY the user ID (minimal data exposure)
- Token expires after 24 hours (limits damage if stolen)
- Secret key is stored in environment variables (not in code)

---

### 6.3 AES-256-GCM Message Encryption

**File**: `server/encryption/crypto.js`

**What it does**: Every message is encrypted on the server before being stored in MongoDB. The database contains ONLY ciphertext — never plaintext.

**How it works**:

```
ENCRYPTION (when sending):
  Plaintext: "Hello Bob!"
       │
       ▼
  Generate random 12-byte IV (Initialization Vector)
       │
       ▼
  AES-256-GCM encrypt(plaintext, key, IV)
       │
       ├──→ Ciphertext: "7f145ba68acc76c1..."  (unreadable)
       ├──→ IV: "bea50a26b8ddf100..."           (needed for decryption)
       └──→ Auth Tag: "a05b22d40301604f..."     (integrity proof)
       │
       ▼
  Store in MongoDB: { ciphertext, iv, authTag }
  ❌ Plaintext is NOT stored


DECRYPTION (when reading):
  Load { ciphertext, iv, authTag } from MongoDB
       │
       ▼
  AES-256-GCM decrypt(ciphertext, key, IV, authTag)
       │
       ├──→ Verify auth tag (integrity check)
       └──→ Output: "Hello Bob!"  (original plaintext)
```

**Key concepts**:
- **AES-256**: 256-bit key = 2^256 possible keys (unbreakable by brute force)
- **GCM mode**: Provides both encryption (confidentiality) AND authentication (integrity)
- **IV (Initialization Vector)**: Random bytes added to each encryption so the same message produces different ciphertext every time
- **Auth Tag**: A "fingerprint" of the encrypted data — if anyone modifies the ciphertext, the tag won’t match and decryption fails

---

### 6.4 Replay Attack Protection

**File**: `server/middleware/replayProtection.js`

**What is a replay attack?** An attacker intercepts a valid message and re-sends it. For example: capturing "Transfer $100" and replaying it 10 times.

**How we prevent it**:

1. **Nonce (Number Used Once)**:
   - Every message includes a UUID v4 nonce (e.g., `35a17d4d-d9c7-4232-ae6d-f5a6833c6f1f`)
   - The nonce is stored in MongoDB with a **unique index**
   - If the same nonce is sent again → MongoDB rejects it → **409 Conflict**

2. **Timestamp Validation**:
   - Every message includes the current timestamp
   - Server checks: `now - timestamp < 30 seconds`
   - If the message is older than 30 seconds → **400 Bad Request**
   - If the timestamp is in the future (clock manipulation) → also rejected

**Combined effect**: Even if an attacker captures a message, they cannot replay it because:
- The nonce has already been used (rejected)
- Even with a new nonce, the original timestamp is too old (rejected)

**Blocked attacks are logged** to the audit trail with reason and nonce.

### 6.5 Per-User Rate Limiting

**File**: `server/index.js`

| Endpoint | Limit | Key |
|----------|-------|-----|
| Auth (login/register) | 5 requests / 15 min | email + IP |
| General API | 100 requests / 15 min | IP |

The key is `email + IP`, so failing on one account doesn't lock other accounts on the same network.

### 6.6 Audit Logging

**File**: `server/models/AuditLog.js`

Every security event is recorded:

| Event | What's Logged |
|-------|-------------|
| `REGISTER` | User ID, email, hash algorithm, salt rounds |
| `LOGIN_SUCCESS` | User ID, email, IP |
| `LOGIN_FAILED` | Email, IP, reason (wrong password / user not found) |
| `MESSAGE_SENT` | Ciphertext preview, IV, auth tag, nonce, algorithm, "plaintextStored: false" |
| `REPLAY_BLOCKED` | Nonce, reason, IP |

Logs auto-expire after 7 days. Viewable in the **Security Dashboard** (🛡️ button).

### 6.7 Secure Headers (Helmet)

| Header | Purpose |
|--------|---------|
| `X-Content-Type-Options: nosniff` | Prevents MIME-type sniffing |
| `X-Frame-Options: SAMEORIGIN` | Prevents clickjacking |
| `Strict-Transport-Security` | Forces HTTPS in production |

### 6.8 CORS

Only allows requests from the configured client URL. Other origins are blocked.

### 6.9 Input Validation

| Field | Rules |
|-------|-------|
| Username | 3-30 chars, alphanumeric + underscores |
| Email | Valid format, normalized |
| Password | 8+ chars, upper, lower, number, special char |
| Message | Non-empty, max 5000 chars |

---

## 7. How to Test Security

### Automated Tests

```bash
cd server
node test-security.js
```

Tests all 8 security features: auth, bcrypt, JWT, AES-256-GCM, replay protection, input validation, unauthorized access, Helmet headers.

### Manual: Check Encrypted Messages in MongoDB

```bash
mongosh
use mini-whatsapp
db.messages.find().pretty()
```

You'll see `ciphertext`, `iv`, `authTag` — never the original text.

### Manual: Check Audit Logs

```bash
db.auditlogs.find().sort({timestamp: -1}).limit(10).pretty()
```

Each `MESSAGE_SENT` entry shows the encryption proof.

### Manual: Test Per-User Rate Limiting

1. Try 6+ wrong logins for `alice@test.com` → locked
2. Login with `bob@test.com` → still works (separate counter)

### In-App: Security Dashboard

Click **🛡️** in the sidebar → view encryption status, user stats, replay protection, and the full activity log with expandable entries showing ciphertext/IV/auth tag per message.

---

## 8. Data Flow Diagrams

### Registration Flow

```
Browser                         Server                          MongoDB
  │                               │                               │
  ├── POST /api/auth/register ──→ │                               │
  │   { username, email, pass }   │                               │
  │                               ├── Validate input              │
  │                               ├── Check if user exists ─────→ │
  │                               │                        ←───── │ (no)
  │                               ├── bcrypt.hash(password, 12)   │
  │                               ├── Save user ────────────────→ │
  │                               ├── Create audit log ─────────→ │
  │                               ├── jwt.sign({ id })            │
  │ ←── { token, user } ──────── │                               │
  │                               │                               │
  ├── Store token in localStorage │                               │
```

### Sending a Message

```
Alice's Browser              Server                          MongoDB
  │                            │                               │
  ├─ POST /api/messages ─────→│                               │
  │  { content, receiverId,   │                               │
  │    nonce, timestamp }     │                               │
  │  + Authorization: JWT     │                               │
  │                            ├─ 1. Verify JWT               │
  │                            ├─ 2. Validate input           │
  │                            ├─ 3. Check timestamp < 30s    │
  │                            ├─ 4. Check nonce unique ─────→│
  │                            ├─ 5. AES-256-GCM encrypt      │
  │                            ├─ 6. Save { ciphertext } ───→ │
  │                            ├─ 7. Create audit log ───────→│
  │                            │    (ciphertext, IV, tag)     │
  │ ←── { message } ──────────│                               │
  │                            │                               │
  ├─ socket.emit('notify') ──→│                               │
  │                            ├─ Relay to Bob's socket       │
  │                      Bob receives instantly               │
```

### Reading Messages

```
Browser                         Server                          MongoDB
  │                               │                               │
  ├── GET /api/messages/:userId →│                               │
  │   + Authorization: Bearer JWT │                               │
  │                               ├── 1. Verify JWT               │
  │                               ├── 2. Fetch messages ─────────→│
  │                               │   (ciphertext, iv, authTag)   │
  │                               │                         ←─────│
  │                               ├── 3. For each message:        │
  │                               │   decrypt(ciphertext, iv, tag)│
  │                               │   → plaintext                 │
  │ ←── { messages: [plaintext] } │                               │
  ├── Display in chat UI          │                               │
```

### Group Message

```
Alice → POST /api/groups/:id/message → Server encrypts → Save to DB
  → socket.emit('notify-message', { isGroup: true })
  → Server broadcasts to Socket.IO room "group:<id>"
  → All group members receive instantly
```

---

## 9. Database Schemas

### User
```javascript
{ username, email, password (bcrypt hash), avatarColor, isOnline, lastSeen }
```

### Message
```javascript
{ sender, receiver, ciphertext, iv, authTag, nonce (unique), messageTimestamp, read, isGroup }
```

### Group
```javascript
{ name, admin, members[], avatarColor }
```

### AuditLog
```javascript
{ event, userId, username, ip, details (Mixed), timestamp }
// Auto-expires after 7 days
```

---

## 10. API Reference

### Auth
| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| POST | `/api/auth/register` | ❌ | Create account |
| POST | `/api/auth/login` | ❌ | Login → JWT |
| GET | `/api/auth/me` | ✅ | Current user info |

### Users
| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| GET | `/api/users` | ✅ | List all users |

### Messages (DM)
| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| GET | `/api/messages/:userId` | ✅ | Get conversation (decrypted) |
| POST | `/api/messages` | ✅ | Send message (encrypted + replay protected) |

### Groups
| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| GET | `/api/groups` | ✅ | List user's groups |
| POST | `/api/groups` | ✅ | Create group |
| GET | `/api/groups/:id/messages` | ✅ | Get group messages |
| POST | `/api/groups/:id/message` | ✅ | Send group message |

### Security
| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| GET | `/api/security/report` | ✅ | Live security audit + audit logs |

### Socket.IO Events
| Event | Direction | Description |
|-------|-----------|-------------|
| `notify-message` | Client→Server | Relay to receiver (DM or group room) |
| `receive-message` | Server→Client | Incoming message |
| `typing` / `stop-typing` | Client→Server | Typing indicators |
| `user-typing` / `user-stop-typing` | Server→Client | Typing notifications |
| `mark-read` | Client→Server | Mark messages read |
| `messages-read` | Server→Client | Read confirmation |
| `online-users` | Server→Client | Online user ID list |
| `join-group` | Client→Server | Join a group room |

---

## 11. Troubleshooting

| Problem | Solution |
|---------|----------|
| **ENCRYPTION_KEY error** | Must be exactly 64 hex chars (0-9, a-f). Generate: `node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"` |
| **MongoDB connection error** | Make sure MongoDB is running. Check `MONGODB_URI` in `server/.env` |
| **Rate limited** | Wait 15 minutes, or restart the server to reset |
| **Messages not real-time** | Check browser console (F12). Ensure both tabs are logged in |
| **Port in use** | `netstat -ano | findstr :5000` then `taskkill /PID <PID> /F` |
| **Messages reset after idle** | Fixed — socket reconnects infinitely + messages re-fetch on tab focus |

---

*Built for educational purposes — demonstrating cybersecurity principles in a real-world application.*
