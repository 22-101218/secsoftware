/**
 * `protect` = auth (JWT) + hmacVerify (HMAC-SHA256 signed request body).
 *
 * Use this on every authenticated route. The login / register / health
 * endpoints still use plain `auth` (or no middleware) because the client
 * does not yet possess the hmac_secret when calling them.
 */

const auth = require('./auth');
const hmacVerify = require('./hmacVerify');

module.exports = function protect(req, res, next) {
  auth(req, res, (err) => {
    if (err) return next(err);
    if (res.headersSent) return;
    hmacVerify(req, res, next);
  });
};
