import 'package:flutter/material.dart';
import '../../theme.dart';

const Map<String, String> kInfo = {
  'cia':
      "Confidentiality, Integrity, and Authenticity form the CIA triad — the three guarantees a secure system must provide. Confidentiality means only the intended reader sees the data. Integrity means no one altered the data in transit. Authenticity means you can prove who sent it. This app addresses all three: E2EE for confidentiality, GCM auth tags and HMAC for integrity, and JWT + HMAC for authenticity.",

  'aes_gcm':
      "AES-256-GCM is a symmetric encryption algorithm. The same secret 256-bit key encrypts and decrypts. GCM (Galois/Counter Mode) bundles encryption with an integrity check called an authentication tag — if even one bit of the ciphertext is changed, decryption fails. Each message gets a fresh random 12-byte IV (initialization vector) so the same plaintext never produces the same ciphertext twice.",

  'rsa_oaep':
      "RSA-OAEP is an asymmetric encryption scheme — it has two keys, public and private. Anyone with your public key can encrypt a message; only your private key can decrypt it. Here we use 2048-bit RSA to wrap (encrypt) the per-message AES key for each recipient. This combo of symmetric+asymmetric is called hybrid encryption: AES is fast for the body, RSA solves the key-exchange problem.",

  'hybrid_encryption':
      "Hybrid encryption mixes symmetric and asymmetric crypto to get the best of both. Symmetric (AES) is fast but needs both sides to share a secret. Asymmetric (RSA) avoids that but is slow. The trick: generate a fresh AES key for each message, encrypt the body with AES, then RSA-encrypt just that small AES key for each recipient. The server stores one ciphertext + one tiny encrypted-key envelope per user — and never gets to see plaintext.",

  'hmac':
      "HMAC (Hash-based Message Authentication Code) proves a message wasn't tampered with AND came from someone who knows a shared secret. We sign every API request with HMAC-SHA256 over the HTTP method, path, body, and timestamp. The server recomputes the same hash with its copy of the secret and compares using a timing-safe equality check. Any change to the body or headers invalidates the signature.",

  'jwt':
      "JWT (JSON Web Token) is a self-contained authentication token. It has three base64-encoded parts separated by dots: a header (which algorithm), a payload (your user id and expiration), and a signature. The server signs the first two parts with a secret only it knows; clients can read the payload but cannot forge a valid signature. Tokens here expire after 24 hours.",

  'bcrypt':
      "bcrypt is a deliberately slow password-hashing function. The cost factor (we use 12) doubles the work per increment, so 12 rounds takes ~250ms — fine for a user logging in once, painful for an attacker trying millions of guesses. bcrypt also auto-generates a per-password salt to defeat rainbow tables. We never store the plaintext password; only the bcrypt hash goes in the database.",

  'pbkdf2':
      "PBKDF2 (Password-Based Key Derivation Function 2) turns a low-entropy password into a high-entropy encryption key by hashing it many times with a salt. We run 120,000 iterations of HMAC-SHA256 to derive a 256-bit key from your login password. That derived key encrypts your RSA private key for storage on the server — so even if the database is stolen, the attacker needs your password to unlock your key.",

  'replay_nonce':
      "A replay attack records a valid message and re-sends it later. To stop this, every message carries a unique random UUID called a nonce plus a timestamp. The server requires the nonce to be unseen (database UNIQUE constraint) and the timestamp to be within the last 30 seconds. An attacker can copy a message off the wire, but the server will reject the duplicate nonce or stale timestamp.",

  'mitm':
      "A Man-In-The-Middle attack is when an attacker sits between you and the server and reads or modifies traffic. Defences in this app: TLS (in production) hides traffic from the network; end-to-end encryption means even a compromised server cannot read messages; HMAC means the attacker cannot modify a request without breaking the signature.",

  'sql_injection':
      "SQL injection happens when user input gets concatenated into a SQL query, letting an attacker change the query's meaning — e.g. typing `' OR 1=1 --` as a username could log them in as anyone. We prevent it two ways: (1) express-validator strips/rejects any username that isn't strictly alphanumeric+underscore, and (2) all database calls go through Supabase's parameterised query API, which treats every input as data, never as code.",

  'xss':
      "Cross-Site Scripting (XSS) is when an attacker tricks your browser into running their JavaScript by getting it embedded in a page. The Flutter chat is immune because Flutter's `Text` widget renders strings literally — there is no HTML parser. The React web client is mostly immune because React auto-escapes anything you put in JSX. Helmet's Content-Security-Policy on the server adds defence-in-depth against any leftover vectors.",

  'rate_limit':
      "Rate limiting caps how many requests a single user or IP can make in a time window. We use express-rate-limit: 5 login/register attempts per 15 minutes per email+IP, and 100 general API calls per 15 minutes per IP. This slows brute-force password guessing to a crawl and protects against denial-of-service. (Dev mode currently relaxes these; the Attacks tab can toggle them back.)",

  'cors':
      "CORS (Cross-Origin Resource Sharing) tells browsers which other domains may call your API. Without it, any malicious website your user visits could silently send authenticated requests to our API using their cookies. Our server allows only the configured CLIENT_URL origin. Non-browser clients (the Flutter app) aren't affected by CORS — it's purely a browser security feature.",

  'helmet':
      "Helmet is an Express middleware that sets safe HTTP response headers. It adds Strict-Transport-Security (force HTTPS), X-Frame-Options: DENY (block clickjacking), X-Content-Type-Options: nosniff (prevent MIME sniffing), and a Content-Security-Policy. Each header closes a specific attack vector in browsers.",

  'zero_trust':
      "Zero Trust means 'never trust, always verify' — every single request authenticates and authorises, even from inside the network. Our server applies the `protect` middleware on every API route, re-checking JWT + HMAC + group membership on every call. There is no concept of a trusted session that bypasses checks.",

  'audit_log':
      "An audit log is an append-only record of security-relevant events: registrations, logins (success and failure), messages sent, replay attempts blocked, group changes. It's stored in a separate table with timestamps, IPs, and the event details as structured JSON. Audit logs are essential for incident response — after a breach you reconstruct what happened from them.",

};

void showInfo(BuildContext ctx, String key) {
  final text = kInfo[key] ?? "No description available for '$key'.";
  showDialog<void>(
    context: ctx,
    builder: (_) => AlertDialog(
      backgroundColor: AppColors.bgSecondary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        _titleFor(key),
        style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Text(
          text,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.45),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          style: TextButton.styleFrom(foregroundColor: AppColors.accentPrimary),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}

String _titleFor(String key) {
  switch (key) {
    case 'cia':
      return 'CIA Triad';
    case 'aes_gcm':
      return 'AES-256-GCM';
    case 'rsa_oaep':
      return 'RSA-OAEP (2048-bit)';
    case 'hybrid_encryption':
      return 'Hybrid Encryption';
    case 'hmac':
      return 'HMAC-SHA256';
    case 'jwt':
      return 'JWT (JSON Web Token)';
    case 'bcrypt':
      return 'bcrypt Password Hashing';
    case 'pbkdf2':
      return 'PBKDF2 Key Derivation';
    case 'replay_nonce':
      return 'Replay Protection';
    case 'mitm':
      return 'Man-In-The-Middle Defence';
    case 'sql_injection':
      return 'SQL Injection Prevention';
    case 'xss':
      return 'Cross-Site Scripting (XSS)';
    case 'rate_limit':
      return 'Rate Limiting';
    case 'cors':
      return 'CORS';
    case 'helmet':
      return 'Security Headers (Helmet)';
    case 'zero_trust':
      return 'Zero Trust';
    case 'audit_log':
      return 'Audit Log';
    default:
      return key;
  }
}

class InfoButton extends StatelessWidget {
  final String infoKey;
  const InfoButton(this.infoKey, {super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.info_outline, size: 16, color: AppColors.textMuted),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      visualDensity: VisualDensity.compact,
      tooltip: 'Learn more',
      onPressed: () => showInfo(context, infoKey),
    );
  }
}
