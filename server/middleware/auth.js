/**
 * JWT Authentication Middleware
 * 
 * Protects routes by verifying JWT tokens.
 * 
 * HOW IT WORKS:
 * 1. Client sends JWT in the Authorization header: "Bearer <token>"
 * 2. This middleware extracts and verifies the token
 * 3. If valid, the decoded user data is attached to req.user
 * 4. If invalid/missing, a 401 Unauthorized response is sent
 * 
 * SECURITY NOTES:
 * - Tokens are signed with a secret key (HMAC-SHA256 by default)
 * - Expired tokens are automatically rejected
 * - No database lookup needed — JWT is self-contained
 * - The token payload contains only the user ID (minimal data exposure)
 */

const jwt = require('jsonwebtoken');

const auth = (req, res, next) => {
  try {
    // Extract the Authorization header
    const authHeader = req.header('Authorization');

    if (!authHeader) {
      return res.status(401).json({
        success: false,
        message: 'Access denied. No token provided.',
      });
    }

    // Verify it follows the "Bearer <token>" format
    if (!authHeader.startsWith('Bearer ')) {
      return res.status(401).json({
        success: false,
        message: 'Access denied. Invalid token format. Use: Bearer <token>',
      });
    }

    // Extract the token (remove "Bearer " prefix)
    const token = authHeader.substring(7);

    // Verify the token with our secret key
    // jwt.verify() checks:
    // 1. Signature validity (was it signed with our secret?)
    // 2. Expiration (is the token still valid?)
    // 3. Token structure (is it a valid JWT?)
    const decoded = jwt.verify(token, process.env.JWT_SECRET);

    // Attach the decoded user data to the request object
    // This makes req.user.id available in route handlers
    req.user = decoded;

    next();
  } catch (error) {
    if (error.name === 'TokenExpiredError') {
      return res.status(401).json({
        success: false,
        message: 'Token expired. Please log in again.',
      });
    }

    if (error.name === 'JsonWebTokenError') {
      return res.status(401).json({
        success: false,
        message: 'Invalid token. Authentication failed.',
      });
    }

    return res.status(500).json({
      success: false,
      message: 'Authentication error.',
    });
  }
};

module.exports = auth;
