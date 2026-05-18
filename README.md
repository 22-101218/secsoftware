# Redacted

End-to-end encrypted messenger built as the deliverable for a Secure Software Development course. The goal is to demonstrate practical applications of the concepts covered in the syllabus — encryption, authentication, integrity, replay defence, input validation, threat modelling — inside a working real-time chat app with three clients (Node.js server, React web client, Flutter Android client).

The application is intentionally over-instrumented: every implemented security control is exposed in an in-app **Security dashboard** so the controls can be inspected, verified, and demonstrated live (encrypted database rows, signed requests, decoded JWTs, interactive attack simulations, course-topic coverage, STRIDE matrix).

---

## Architecture

| Component         | Stack                                                          | Role                                                                        |
| ----------------- | -------------------------------------------------------------- | --------------------------------------------------------------------------- |
| `server/`         | Node.js, Express, Socket.IO                                    | REST + WebSocket API, authentication, message relay, audit logging          |
| `client/`         | React, Vite, Web Crypto API                                    | Web chat client and Security dashboard                                      |
| `flutter_client/` | Flutter (Dart), `pointycastle`, `crypto`                       | Android chat client (same feature set as the web client)                    |
| Database          | Supabase (managed PostgreSQL)                                  | `users`, `groups`, `group_members`, `messages`, `audit_logs`                |

The server is a thin relay. All cryptographic operations that matter (message encryption, key generation, signing) happen on the clients. The server only ever sees ciphertext, RSA-wrapped envelope keys, and HMAC signatures.

---

## Security features

| Concern                              | Implementation                                                                                                   |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| Confidentiality (E2EE)               | AES-256-GCM body + RSA-OAEP-2048 per-recipient key wrap. Server holds ciphertext + envelopes but no keys.        |
| Integrity (transport)                | GCM authentication tag on each message; HMAC-SHA256 signature over every authenticated API request               |
| Integrity (at rest)                  | Nonce uniqueness via PostgreSQL `UNIQUE` constraint; signed audit log                                            |
| Authenticity                         | JWT (HS256, 24h expiry) plus a per-user 256-bit HMAC secret for body signing                                     |
| Password storage                     | bcrypt with cost factor 12; never persisted in plaintext                                                         |
| Key storage (private RSA)            | Encrypted client-side with a PBKDF2-SHA256 key derived from the user's password (120,000 iterations + 16B salt)  |
| Replay defence                       | UUID v4 nonce + 30-second timestamp window on every message                                                      |
| Brute-force defence                  | `express-rate-limit`: 5 auth attempts / 15 min per email+IP, 100 general API calls / 15 min per IP               |
| Injection defence                    | `express-validator` strict allow-lists + parameterised Supabase queries                                          |
| XSS defence                          | Flutter `Text` widget has no HTML parser; React JSX auto-escapes; Helmet `Content-Security-Policy` on the server |
| Transport headers                    | Helmet: HSTS (1 year + preload), X-Frame-Options DENY, X-Content-Type-Options nosniff, CSP                       |
| Cross-origin                         | CORS allow-list restricted to `CLIENT_URL`                                                                       |
| Audit                                | Append-only `audit_logs` table with timestamp, IP, user, event details (JSONB) for every security-relevant call  |

Out of scope (documented in the in-app Coverage tab): MFA / biometrics, forward secrecy (would need an X25519 ratchet), OS-level sandboxing, fuzzing / SAST / DAST pipelines.

---

## Repository layout

```
secsoftware/
├── server/                         Node.js + Express + Socket.IO API
│   ├── config/supabase.js          Supabase client init
│   ├── encryption/crypto.legacy.js Legacy server-side AES (no longer in the message path)
│   ├── helpers.js                  formatUser / formatMessage / formatGroup / logAudit
│   ├── middleware/
│   │   ├── auth.js                 JWT verification
│   │   ├── hmacVerify.js           HMAC-SHA256 body+timestamp verification (env-toggled)
│   │   ├── protect.js              auth + hmacVerify composite
│   │   ├── replayProtection.js     Nonce uniqueness + 30s timestamp window
│   │   └── validate.js             express-validator schemas for register/login/message
│   ├── routes/
│   │   ├── auth.js                 register, login, /auth/me
│   │   ├── users.js                Lists users (excluding self)
│   │   ├── messages.js             POST/GET DM messages
│   │   ├── groups.js               Group CRUD + group messages
│   │   ├── keys.js                 Public-key lookup for E2EE recipients
│   │   └── security.js             /security/report, /security/db-snapshot
│   ├── sockets/socketHandler.js    Socket.IO connection, online users, typing, read receipts
│   ├── index.js                    Server entry point
│   └── supabase_migration.sql      Schema (run once in Supabase SQL Editor)
│
├── client/                         React + Vite web client
│   ├── src/
│   │   ├── pages/                  Login, Register, Chat
│   │   ├── components/             ChatArea, Sidebar, MessageBubble, TypingIndicator, SecurityDashboard
│   │   ├── components/security/    InfoButton, infoCopy.js, TabAttacks, TabCoverage, JwtDecoder
│   │   ├── services/
│   │   │   ├── api.js              axios instance, interceptors, HMAC signing
│   │   │   └── e2ee.js             Web Crypto API wrapper (RSA-OAEP, AES-GCM, PBKDF2)
│   │   ├── context/                AuthContext, SocketContext
│   │   └── index.css               Theme (dark + pink palette)
│   └── vite.config.js
│
├── flutter_client/                 Flutter Android client
│   ├── lib/
│   │   ├── main.dart               Entry, theme registration
│   │   ├── theme.dart              AppColors (dark + pink palette)
│   │   ├── config.dart             Server host configuration
│   │   ├── services/
│   │   │   ├── auth_service.dart   REST + HMAC-signed wrappers
│   │   │   ├── socket_service.dart Socket.IO with reconnection
│   │   │   ├── e2ee_service.dart   pointycastle wrapper (RSA-OAEP, AES-GCM, PBKDF2)
│   │   │   └── hmac_service.dart   HMAC-SHA256 helper
│   │   ├── screens/
│   │   │   ├── login_screen.dart, home_shell.dart, users_screen.dart,
│   │   │   │   chat_screen.dart, group_chat_screen.dart, groups_screen.dart
│   │   │   ├── security_screen.dart           Tabbed Security dashboard
│   │   │   └── security/info_copy.dart        Educational popup copy + InfoButton widget
│   │   └── widgets/                AvatarWidget, MessageBubble, TypingIndicator
│   └── android/                    Gradle config (compileSdk 35)
│
└── package.json                    Root scripts
```

---

## Prerequisites

- **Node.js 18+** (server uses `node --watch`)
- **Supabase project** — sign up at https://supabase.com and create a project
- **Flutter SDK 3.x** with Android toolchain (for the mobile client)
- **Android Studio JBR (Java 21)** — Gradle is pinned to this in `flutter_client/android/gradle.properties`
- An Android emulator (API 34 image used during development)

---

## First-time setup

### 1. Database

Open the Supabase Dashboard → SQL Editor → New Query. Paste the contents of `server/supabase_migration.sql` and run it. This creates the five tables, indexes, the `updated_at` trigger, and disables Row Level Security (auth is enforced in the Node layer).

### 2. Server

```
cd server
npm install
cp .env.example .env
```

Fill in `.env`:

```
PORT=5000
SUPABASE_URL=https://<your-project>.supabase.co
SUPABASE_KEY=<anon or service role key>
JWT_SECRET=<32+ character random string>
ENCRYPTION_KEY=<64 hex characters; generate with: node -e "console.log(require('crypto').randomBytes(32).toString('hex'))">
CLIENT_URL=http://localhost:5173
# HMAC verification: leave unset during dev. Set to 'true' to enforce.
# HMAC_ENFORCE=true
```

### 3. Web client

```
cd client
npm install
```

The Vite dev server reads `VITE_API_URL` from the environment; the default `http://localhost:5000/api` works for local dev.

### 4. Flutter client

```
cd flutter_client
flutter pub get
```

Open `flutter_client/lib/config.dart` and set `serverHost`:

- Android emulator on the same machine as the server: `10.0.2.2`
- Real Android device on the same WiFi: your computer's LAN IP (run `ipconfig` on Windows or `ifconfig`/`ip a` on macOS/Linux). Open port 5000 in your firewall for the device to reach it.

---

## Running locally

Three processes:

| Terminal | Command                                                                   | What it does                       |
| -------- | ------------------------------------------------------------------------- | ---------------------------------- |
| 1        | `cd server && npm run dev`                                                | Express + Socket.IO on port 5000   |
| 2        | `cd client && npm run dev`                                                | React dev server on port 5173      |
| 3        | `cd flutter_client && flutter run -d <device-id>`                         | Flutter app on the chosen device   |

To run on two emulators simultaneously for chat testing, open two emulators from Android Studio's Device Manager, then run `flutter run -d <id>` in two separate terminals.

---

## The Security dashboard

The clearest way to evaluate this project is the in-app **Security** tab. It has six sub-tabs (Flutter) / four sub-tabs (React parity coming):

1. **Overview** — CIA triad status, system stats, live socket state, auto-refreshing report.
2. **Crypto** — your E2EE keypair, encryption parameters, an interactive Live Demo that encrypts a string you type and shows every output (AES key, IV, ciphertext, auth tag, RSA-wrapped key, final JSON payload).
3. **Attacks** — six one-click attack simulations against the running server. Each fires a real request and shows the rejection: Replay (409), Stale Timestamp (400), JWT Tampering (401), Ciphertext Bit-Flip (GCM auth tag), SQL Injection (400 input validator), XSS Payload (rendered as literal text).
4. **Auth** — JWT details, HMAC details, password policy, and a **JWT Decoder** that breaks the live token into header / payload / signature with a countdown to `exp`.
5. **Database** — live snapshots of the actual `users`, `messages`, and `audit_logs` rows as stored in PostgreSQL (passwords and HMAC secrets redacted). Proves that no plaintext is persisted server-side.
6. **Coverage** — every topic from the course syllabus rendered as a card with a status badge (ACTIVE / IMPLEMENTED / DOCUMENTED / OUT OF SCOPE), a plain-English paragraph describing how it's realised in this app, and a Jump button to the relevant tab. Ends with a six-row STRIDE threat-model matrix.

Every concept has an `(i)` info button that opens a 2–4 sentence plain-English explanation; the copy lives in one place (`info_copy.dart` / `infoCopy.js`) so it stays consistent across platforms.

---

## How E2EE works (the short version)

1. **Registration**: the client generates an RSA-OAEP-2048 keypair, derives a key-encryption key from the password with PBKDF2-SHA256 (120k iterations + 16B random salt), AES-256-GCM-encrypts the private key with that KEK, and uploads `{public_key, encrypted_private_key, key_salt}` to the server. The server never sees the password or the plaintext private key.
2. **Login**: the server returns the encrypted private key blob and the salt; the client re-derives the KEK from the password and decrypts the private key in memory.
3. **Sending**: the client generates a fresh 256-bit AES key, AES-256-GCM-encrypts the message body, then RSA-OAEP-encrypts that AES key once per recipient (including the sender) to produce an `encrypted_keys` envelope. The request body is `{ciphertext, iv, authTag, encryptedKeys, nonce, timestamp}` and is HMAC-signed before sending.
4. **Receiving**: the client looks up its own user-id in `encrypted_keys`, RSA-decrypts that entry with its in-memory private key to recover the AES key, then AES-GCM-decrypts the body.

The server stores all of these as raw fields and cannot decrypt any of them without one of the recipients' private keys.

---

## Environment variables reference

| Variable          | Required | Default                     | Notes                                                                 |
| ----------------- | -------- | --------------------------- | --------------------------------------------------------------------- |
| `PORT`            | no       | `5000`                      | Server listen port                                                    |
| `SUPABASE_URL`    | yes      | —                           | Project URL from the Supabase dashboard                               |
| `SUPABASE_KEY`    | yes      | —                           | anon or service role key                                              |
| `JWT_SECRET`      | yes      | —                           | 32+ characters; used to sign JWTs                                     |
| `ENCRYPTION_KEY`  | yes      | —                           | 64 hex characters; used only by the legacy server-side AES helper     |
| `CLIENT_URL`      | no       | `http://localhost:5173`     | CORS allow-list                                                       |
| `HMAC_ENFORCE`    | no       | unset                       | Set to `true` to require valid HMAC signatures on protected routes    |
| `NODE_ENV`        | no       | `development`               | Standard Node env                                                     |

---

## Notes on the dev configuration

- The `authLimiter` (5 attempts / 15 min) and `generalLimiter` (100 / 15 min) are **relaxed during dev** so the polling-heavy clients don't trip them. Restore the production values before any public deployment.
- HMAC verification is **disabled** at the server boundary by default (clients still sign every request). Set `HMAC_ENFORCE=true` in production.
- Row-Level Security on every Supabase table is **disabled** intentionally: authorisation is enforced in the Node middleware. If you ever expose the anon key client-side, switch to RLS policies.
- `shared_preferences_android` is pinned to `2.3.x` in `flutter_client/pubspec.yaml` because newer versions require `compileSdk = 36`; the project targets 35.

---

## Course-topic coverage at a glance

Full descriptions, with status badges and links to the live demonstrations, are in the in-app **Security → Coverage** tab. Quick summary:

- **Implemented and demonstrable in-app (ACTIVE)**: CIA triad, AES-256-GCM, RSA-OAEP-2048, HMAC-SHA256, bcrypt password hashing, JWT session management, replay-attack mitigation, API security (rate-limiting + validation), SQL-injection prevention, XSS defence, input validation.
- **Implemented (IMPLEMENTED)**: MITM defences (E2EE + HMAC make captured packets useless), Zero-Trust access control.
- **Discussed only (DOCUMENTED)**: Diffie-Hellman key exchange (RSA-OAEP plays the same key-wrap role here), SSL/TLS deployment notes, STRIDE threat model, fuzzing / SAST / DAST CI integration.
- **Not in this submission (OUT OF SCOPE)**: MFA / biometrics, OS-level isolation / sandboxing.

---

## License

Educational use. No license is granted for commercial use without permission.
