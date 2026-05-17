# Secsoftware - Secure Messaging Platform

A secure real-time messaging web application built to demonstrate core cybersecurity principles: confidentiality, integrity, authentication, and secure communication. This project implements production-grade security practices including AES-256-GCM encryption, JWT authentication, replay attack protection, and comprehensive audit logging.

## Overview

Secsoftware is an educational and demonstration platform that showcases how to build secure, real-time messaging applications. It implements industry-standard cryptographic practices and security patterns suitable for applications handling sensitive communications.

## Features

- **User Authentication**: Registration and login with bcrypt-hashed passwords and JWT tokens
- **End-to-End Encryption**: AES-256-GCM encryption for all stored messages
- **Replay Attack Protection**: UUID nonces and timestamp validation prevent message replay attacks
- **Real-Time Messaging**: Socket.IO for instant message delivery in direct messages and group chats
- **Group Chat**: Create groups, add members, and send encrypted group messages
- **Typing Indicators**: Real-time typing status notifications
- **Online/Offline Status**: Live presence tracking for all connected users
- **Read Receipts**: Double-check marks indicate when messages are read
- **Security Dashboard**: In-application live security audit with activity log
- **Audit Logging**: Complete record of authentication events, messages, and security incidents
- **Per-User Rate Limiting**: Brute-force protection on a per-account basis
- **Secure HTTP Headers**: Helmet.js integration for all HTTP security headers
- **Input Validation**: express-validator sanitization on all inputs
- **Password Strength Meter**: Live strength feedback with requirements checklist
- **Modern UI**: WhatsApp/Discord-inspired interface with dark mode support

## Technology Stack

**Frontend**
- React with Vite
- Socket.IO client for real-time communication
- Axios for HTTP requests
- CSS for styling

**Backend**
- Node.js runtime
- Express.js framework
- Socket.IO for real-time events
- MongoDB with Mongoose ODM

**Security**
- bcrypt for password hashing
- JWT for authentication
- AES-256-GCM for message encryption
- Helmet for HTTP security headers
- CORS for cross-origin protection
- express-rate-limit for rate limiting
- express-validator for input validation

## Project Structure

```
secsoftware/
├── client/                           # React frontend application
│   ├── src/
│   │   ├── components/              # Reusable UI components
│   │   │   ├── ChatArea.jsx        # Message display and input
│   │   │   ├── MessageBubble.jsx   # Individual message rendering
│   │   │   ├── ProtectedRoute.jsx  # Authentication guard component
│   │   │   ├── SecurityDashboard.jsx # Security audit interface
│   │   │   ├── Sidebar.jsx         # User and group listing
│   │   │   └── TypingIndicator.jsx # Typing status component
│   │   ├── context/                # React Context API providers
│   │   │   ├── AuthContext.jsx     # Authentication state management
│   │   │   └── SocketContext.jsx   # Socket.IO connection management
│   │   ├── pages/                  # Page-level components
│   │   │   ├── Chat.jsx            # Main chat interface
│   │   │   ├── Login.jsx           # Login page with validation
│   │   │   └── Register.jsx        # Registration with password strength
│   │   ├── services/
│   │   │   └── api.js              # Axios HTTP client configuration
│   │   ├── App.jsx                 # Root component
│   │   ├── main.jsx                # Entry point
│   │   └── index.css               # Global styles and design system
│   └── package.json
│
├── server/                          # Express backend application
│   ├── config/
│   │   └── db.js                   # MongoDB connection configuration
│   ├── encryption/
│   │   └── crypto.js               # AES-256-GCM encryption utilities
│   ├── middleware/
│   │   ├── auth.js                 # JWT verification middleware
│   │   ├── replayProtection.js    # Nonce and timestamp validation
│   │   └── validate.js             # Input validation rules
│   ├── models/
│   │   ├── AuditLog.js            # Security event audit trail
│   │   ├── Group.js               # Group chat data model
│   │   ├── Message.js             # Encrypted message data model
│   │   └── User.js                # User account data model
│   ├── routes/
│   │   ├── auth.js                # Authentication endpoints
│   │   ├── groups.js              # Group management endpoints
│   │   ├── messages.js            # Message endpoints
│   │   ├── security.js            # Security audit endpoints
│   │   └── users.js               # User listing endpoints
│   ├── sockets/
│   │   └── socketHandler.js       # Socket.IO event handling
│   ├── test-security.js           # Automated security test suite
│   ├── index.js                   # Server entry point
│   ├── .env                       # Environment variables (see .env.example)
│   └── package.json
│
├── .env.example                    # Environment variable template
├── package.json                    # Root package configuration
├── GUIDE.md                        # Comprehensive project guide
├── SECURITY_FIXES.md              # Security improvements and fixes
├── DEPLOYMENT.md                  # Deployment instructions
├── TESTING_GUIDE.md               # Testing procedures
├── FIX_SUMMARY.md                 # Summary of fixes applied
└── README.md                       # This file
```

## Getting Started

### Prerequisites

- Node.js v18 or higher
- MongoDB (local installation or MongoDB Atlas connection)
- npm or yarn package manager

### Installation

1. Clone the repository:
```bash
git clone https://github.com/yourusername/secsoftware.git
cd secsoftware
```

2. Install all dependencies:
```bash
npm install
npm run install:all
```

3. Configure environment variables:
```bash
# Copy the example environment file
cp .env.example server/.env

# For production, generate new cryptographic secrets:
node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"   # JWT_SECRET
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"   # ENCRYPTION_KEY
```

4. Ensure MongoDB is running:
```bash
# For local MongoDB
mongod

# Or configure MongoDB Atlas in server/.env
```

### Running the Application

Start both backend and frontend with:
```bash
npm run dev
```

This command will concurrently start:
- Backend server on http://localhost:5000
- Frontend on http://localhost:5173

### Testing the Application

1. Open http://localhost:5173 in your browser
2. Create an account (password requirements: 8+ characters, uppercase, lowercase, number, symbol)
3. Open a private/incognito window and create a second account
4. Select the other user and send messages (encrypted in real-time)
5. Click the security shield icon in the sidebar to view the Security Dashboard and audit log

### Running Security Tests

Execute the automated security test suite:
```bash
cd server
node test-security.js
```

## Security Architecture

### Message Encryption (AES-256-GCM)

Messages are encrypted using AES-256-GCM (Galois/Counter Mode) before storage:

```
Plaintext Message
       |
       v
Generate random 96-bit IV
       |
       v
AES-256-GCM Encryption with random IV
       |
       v
Generated 128-bit Authentication Tag (detects tampering)
       |
       v
Store { ciphertext, iv, authTag } in database
```

No plaintext messages are ever stored in the database.

### Authentication Flow

```
Registration:
  User password -> bcrypt.hash(12 rounds) -> Stored hash

Login:
  User password -> bcrypt.compare() -> Verified -> Issue JWT (24h expiry)

API Access:
  Authorization: Bearer <JWT> -> jwt.verify() -> Extract user ID
```

### Replay Attack Protection

Each message includes protection against replay attacks:

```
Message Creation:
  - UUID v4 nonce (unique identifier)
  - Current timestamp
  - Both included in encrypted message

Message Verification:
  - Timestamp must be within 30 seconds of server time
  - Nonce must not exist in replay cache
  - Reject messages that fail either check
```

### Rate Limiting

Protects against brute-force attacks:

- **Authentication endpoints**: 5 requests per 15 minutes per email and IP combination
- **API endpoints**: 100 requests per 15 minutes per IP address
- **Per-user separation**: Different user accounts have independent rate limits

### Input Validation

All user inputs are validated and sanitized:

- Email format validation
- Password requirements enforcement
- Message length limits
- Group name validation
- SQL injection prevention

### Audit Logging

All security-relevant events are logged:

- Registration and login attempts (successful and failed)
- Messages sent (with encryption proof: ciphertext, IV, auth tag)
- Replay attack blocking (with detailed reason and nonce)
- User authentication state changes
- API access and errors

Each audit log entry includes:
- Event type and timestamp
- User ID and email (when applicable)
- Client IP address
- Event-specific details
- Raw cryptographic proof (for messages)

## Cybersecurity Concepts Demonstrated

| Concept | Implementation |
|---------|---------------|
| Confidentiality | AES-256-GCM encryption with random IVs |
| Integrity | GCM authentication tags detect any message tampering |
| Authentication | bcrypt password hashing with JWT tokens |
| Non-Repudiation | Messages tied to authenticated sender via JWT |
| Replay Protection | UUID nonces with timestamp window validation |
| Defense in Depth | Multiple layers: Helmet, CORS, rate limiting, validation, audit logs |
| Least Privilege | JWT tokens contain minimum required information (user ID only) |
| Secure Storage | bcrypt for passwords, AES-256-GCM for messages, no plaintext storage |
| Audit Trail | Complete event logging with IP, user, timestamp, and cryptographic proof |

## API Documentation

### Authentication Endpoints

- `POST /api/auth/register` - Create new user account
- `POST /api/auth/login` - Authenticate and receive JWT
- `GET /api/auth/me` - Get current user information

### Message Endpoints

- `POST /api/messages` - Send encrypted direct message
- `GET /api/messages/:userId` - Retrieve messages with user
- `PUT /api/messages/:messageId/read` - Mark message as read

### Group Endpoints

- `POST /api/groups` - Create new group
- `GET /api/groups` - List all groups for user
- `POST /api/groups/:groupId/members` - Add member to group
- `POST /api/groups/:groupId/messages` - Send group message

### Security Endpoints

- `GET /api/security/audit-log` - Get audit log for user
- `GET /api/security/report` - Get security report

## Environment Variables

See `.env.example` for complete configuration. Key variables:

```
# Server Configuration
PORT=5000
NODE_ENV=development

# Database
MONGODB_URI=mongodb://localhost:27017/secsoftware

# Security
JWT_SECRET=your-secret-key-here
JWT_EXPIRY=24h
ENCRYPTION_KEY=your-encryption-key-here

# CORS
CORS_ORIGIN=http://localhost:5173
```

## Development

### Code Style

- Use ES6+ features
- Follow consistent naming conventions
- Add comments only for non-obvious logic
- Use async/await for asynchronous operations

### Testing

- Run security tests: `cd server && node test-security.js`
- Check authentication flows
- Verify encryption and decryption
- Test replay protection mechanisms

### Building for Production

Frontend build:
```bash
cd client
npm run build
```

## Deployment

See `DEPLOYMENT.md` for detailed deployment instructions including:

- Production environment configuration
- MongoDB setup for production
- SSL/TLS configuration
- Security headers configuration
- Rate limiting tuning
- Monitoring and logging setup

## Known Limitations

- Single-server deployment (no clustering)
- In-memory rate limiting (use Redis for distributed systems)
- Local Socket.IO transport (use Redis adapter for multiple servers)
- No built-in backup system
- Rate limiting resets on server restart

## Security Considerations

- Change all default secrets for production
- Use strong encryption keys generated with cryptographically secure random
- Enable HTTPS/TLS for all communications
- Configure CORS for specific trusted origins
- Implement database backups
- Monitor audit logs regularly
- Keep dependencies updated
- Use environment variables for all secrets (never commit to repository)

## Contributing

This is an educational project. Contributions are welcome for:

- Bug fixes
- Security improvements
- Documentation enhancements
- Test coverage improvements
- Performance optimizations

Please ensure all changes:
- Maintain security best practices
- Include appropriate tests
- Update documentation
- Have clear commit messages

## License

MIT License - This project is built for educational and demonstration purposes. See LICENSE file for details.

## Resources

- [OWASP Top 10](https://owasp.org/www-project-top-ten/) - Web application security risks
- [AES Specification](https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.197.pdf) - Cryptographic standard
- [JWT Best Practices](https://tools.ietf.org/html/rfc7519) - JSON Web Token specification
- [Node.js Security Best Practices](https://nodejs.org/en/docs/guides/security/) - Node.js security guidelines
- [OWASP Session Management](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html) - Session security

## Support

For issues, questions, or suggestions, please open an issue on the GitHub repository or refer to the comprehensive documentation in GUIDE.md, SECURITY_FIXES.md, and TESTING_GUIDE.md.

---

Built with security principles and best practices for educational purposes.
