/**
 * Input Validation Middleware
 * 
 * Uses express-validator to sanitize and validate user inputs.
 * 
 * SECURITY PURPOSE:
 * - Prevents SQL/NoSQL injection by sanitizing inputs
 * - Prevents XSS by escaping special characters
 * - Ensures data integrity with format validation
 * - Rejects malformed requests before they reach business logic
 * 
 * PASSWORD POLICY:
 * - Minimum 8 characters
 * - At least one uppercase letter (A-Z)
 * - At least one lowercase letter (a-z)
 * - At least one digit (0-9)
 * - At least one special character (!@#$%^&* etc.)
 */

const { body, validationResult } = require('express-validator');

/**
 * Process validation results and return errors if any
 * Returns the first specific error message for better UX
 */
const handleValidationErrors = (req, res, next) => {
  const errors = validationResult(req);

  if (!errors.isEmpty()) {
    const errorList = errors.array();
    return res.status(400).json({
      success: false,
      // Return the first specific error message instead of generic "Validation failed"
      message: errorList[0].msg,
      errors: errorList.map((err) => ({
        field: err.path,
        message: err.msg,
      })),
    });
  }

  next();
};

/**
 * Validation rules for user registration
 */
const validateRegister = [
  body('username')
    .trim()
    .isLength({ min: 3, max: 30 })
    .withMessage('Username must be between 3 and 30 characters')
    .matches(/^[a-zA-Z0-9_]+$/)
    .withMessage('Username can only contain letters, numbers, and underscores'),

  body('email')
    .trim()
    .isEmail()
    .withMessage('Please enter a valid email address')
    .normalizeEmail(),

  body('password')
    .isLength({ min: 8 })
    .withMessage('Password must be at least 8 characters')
    .matches(/[A-Z]/)
    .withMessage('Password must contain at least one uppercase letter')
    .matches(/[a-z]/)
    .withMessage('Password must contain at least one lowercase letter')
    .matches(/[0-9]/)
    .withMessage('Password must contain at least one number')
    .matches(/[!@#$%^&*()_+\-=\[\]{};':"\\|,.<>\/?]/)
    .withMessage('Password must contain at least one special character (!@#$%^&*...)'),

  handleValidationErrors,
];

/**
 * Validation rules for user login
 */
const validateLogin = [
  body('email')
    .trim()
    .isEmail()
    .withMessage('Please enter a valid email address')
    .normalizeEmail(),

  body('password')
    .notEmpty()
    .withMessage('Password is required'),

  handleValidationErrors,
];

/**
 * Validation rules for sending an E2EE message.
 * ciphertext / iv / authTag / encryptedKeys are produced client-side.
 * The server never sees plaintext, so we only validate format and limits.
 */
const validateMessage = [
  body('receiverId')
    .notEmpty()
    .withMessage('Receiver ID is required')
    .isUUID()
    .withMessage('Invalid receiver ID format'),

  body('ciphertext')
    .notEmpty()
    .withMessage('ciphertext is required')
    .isString()
    .isLength({ max: 20000 })
    .withMessage('ciphertext too large'),

  body('iv')
    .notEmpty()
    .withMessage('iv is required')
    .isString()
    .isLength({ max: 64 })
    .withMessage('iv too large'),

  body('authTag')
    .notEmpty()
    .withMessage('authTag is required')
    .isString()
    .isLength({ max: 64 })
    .withMessage('authTag too large'),

  body('encryptedKeys')
    .notEmpty()
    .withMessage('encryptedKeys is required')
    .custom((v) => typeof v === 'object' && v !== null && !Array.isArray(v))
    .withMessage('encryptedKeys must be an object'),

  body('nonce')
    .notEmpty()
    .withMessage('Nonce is required for replay protection')
    .isUUID()
    .withMessage('Nonce must be a valid UUID'),

  body('timestamp')
    .notEmpty()
    .withMessage('Timestamp is required for replay protection')
    .isNumeric()
    .withMessage('Timestamp must be a number'),

  handleValidationErrors,
];

module.exports = {
  validateRegister,
  validateLogin,
  validateMessage,
};
