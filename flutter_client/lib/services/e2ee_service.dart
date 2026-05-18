/// End-to-End Encryption service.
///
/// Implements the hybrid scheme described in the project plan:
///   - RSA-OAEP-2048 (SHA-256) for asymmetric key wrap
///   - AES-256-GCM for the per-message symmetric encryption
///   - PBKDF2-HMAC-SHA256 (120 000 iterations) to derive a KEK from the
///     user's password, which encrypts the RSA private key at rest server-side
///
/// Keys travel as JWK JSON strings so the React (Web Crypto) client and the
/// Flutter client interoperate.
///
/// All operations run synchronously on the calling isolate — fine for a 2048-bit
/// keypair generated once per registration. Move to a compute() isolate later
/// if registration UX feels slow.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:shared_preferences/shared_preferences.dart';

class E2EEService {
  E2EEService._();
  static final E2EEService instance = E2EEService._();

  static const _kPrivKeyKey = 'e2ee_priv_jwk';
  static const _kPubKeyKey = 'e2ee_pub_jwk';

  /// In-memory keypair for the current session.
  RSAPrivateKey? _privateKey;
  RSAPublicKey? _publicKey;

  RSAPrivateKey? get privateKey => _privateKey;
  RSAPublicKey? get publicKey => _publicKey;
  bool get hasKeys => _privateKey != null && _publicKey != null;

  Future<void> clearKeys() async {
    _privateKey = null;
    _publicKey = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPrivKeyKey);
    await prefs.remove(_kPubKeyKey);
  }

  /// Persists the keypair so it survives hot-restart and cold-start.
  /// NOTE: SharedPreferences is NOT encrypted at rest — for production
  /// switch to flutter_secure_storage (Android Keystore-backed).
  Future<void> persistKeys() async {
    if (_privateKey == null || _publicKey == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPrivKeyKey, privateKeyToJwk(_privateKey!));
    await prefs.setString(_kPubKeyKey, publicKeyToJwk(_publicKey!));
  }

  /// Loads the persisted keypair into memory. Call on app start.
  Future<bool> loadPersistedKeys() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final priv = prefs.getString(_kPrivKeyKey);
      final pub = prefs.getString(_kPubKeyKey);
      if (priv == null || pub == null) return false;
      _privateKey = privateKeyFromJwk(priv);
      _publicKey = publicKeyFromJwk(pub);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // KEY GENERATION & SERIALIZATION
  // ============================================================

  /// Generates an RSA-2048 keypair using Fortuna CSPRNG.
  AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey> generateKeyPair() {
    final rng = _secureRandom();
    final params = RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64);
    final paramsWithRng = ParametersWithRandom(params, rng);
    final gen = RSAKeyGenerator()..init(paramsWithRng);
    final pair = gen.generateKeyPair();
    return AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>(
      pair.publicKey as RSAPublicKey,
      pair.privateKey as RSAPrivateKey,
    );
  }

  /// Stores a freshly generated keypair as the current session keys.
  void setKeyPair(RSAPublicKey pub, RSAPrivateKey priv) {
    _publicKey = pub;
    _privateKey = priv;
  }

  /// Encodes an RSA public key as a JWK JSON string.
  String publicKeyToJwk(RSAPublicKey key) {
    return jsonEncode({
      'kty': 'RSA',
      'alg': 'RSA-OAEP-256',
      'use': 'enc',
      'n': _base64UrlBigInt(key.modulus!),
      'e': _base64UrlBigInt(key.publicExponent!),
    });
  }

  /// Encodes an RSA private key as a JWK JSON string (includes CRT parameters).
  String privateKeyToJwk(RSAPrivateKey key) {
    final n = key.modulus!;
    final d = key.privateExponent!;
    final p = key.p!;
    final q = key.q!;
    // Public exponent: standard RSA value 65537 — also derivable from d, p, q
    final e = BigInt.from(65537);
    final dp = d % (p - BigInt.one);
    final dq = d % (q - BigInt.one);
    final qi = q.modInverse(p);
    return jsonEncode({
      'kty': 'RSA',
      'alg': 'RSA-OAEP-256',
      'use': 'enc',
      'n': _base64UrlBigInt(n),
      'e': _base64UrlBigInt(e),
      'd': _base64UrlBigInt(d),
      'p': _base64UrlBigInt(p),
      'q': _base64UrlBigInt(q),
      'dp': _base64UrlBigInt(dp),
      'dq': _base64UrlBigInt(dq),
      'qi': _base64UrlBigInt(qi),
    });
  }

  RSAPublicKey publicKeyFromJwk(String jwkJson) {
    final jwk = jsonDecode(jwkJson) as Map<String, dynamic>;
    final n = _bigIntFromBase64Url(jwk['n'] as String);
    final e = _bigIntFromBase64Url(jwk['e'] as String);
    return RSAPublicKey(n, e);
  }

  RSAPrivateKey privateKeyFromJwk(String jwkJson) {
    final jwk = jsonDecode(jwkJson) as Map<String, dynamic>;
    final n = _bigIntFromBase64Url(jwk['n'] as String);
    final d = _bigIntFromBase64Url(jwk['d'] as String);
    final p = _bigIntFromBase64Url(jwk['p'] as String);
    final q = _bigIntFromBase64Url(jwk['q'] as String);
    return RSAPrivateKey(n, d, p, q);
  }

  // ============================================================
  // PBKDF2 (password → KEK)
  // ============================================================

  /// Derives a 32-byte key-encryption key from a password + salt.
  Uint8List derivePBKDF2(String password, Uint8List salt, {int iterations = 120000}) {
    final params = Pbkdf2Parameters(salt, iterations, 32);
    final pbkdf2 = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))..init(params);
    return pbkdf2.process(Uint8List.fromList(utf8.encode(password)));
  }

  // ============================================================
  // AES-256-GCM
  // ============================================================

  /// Returns base64(iv || ciphertext || tag). 12-byte IV, 16-byte tag.
  String aesGcmEncryptToBlob(Uint8List key, Uint8List plaintext) {
    final iv = _randomBytes(12);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
    final out = cipher.process(plaintext);
    final blob = Uint8List(iv.length + out.length)
      ..setRange(0, iv.length, iv)
      ..setRange(iv.length, iv.length + out.length, out);
    return base64Encode(blob);
  }

  Uint8List aesGcmDecryptFromBlob(Uint8List key, String b64Blob) {
    final blob = base64Decode(b64Blob);
    final iv = blob.sublist(0, 12);
    final body = blob.sublist(12);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
    return cipher.process(body);
  }

  /// Returns {ciphertext, iv, authTag} all base64, with separate iv and tag.
  /// (Used for messages so the wire format matches React's Web Crypto output.)
  Map<String, String> aesGcmEncryptParts(Uint8List key, Uint8List plaintext) {
    final iv = _randomBytes(12);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
    final combined = cipher.process(plaintext);
    // GCMBlockCipher.process returns ciphertext || tag (last 16 bytes)
    final tag = combined.sublist(combined.length - 16);
    final ciphertext = combined.sublist(0, combined.length - 16);
    return {
      'ciphertext': base64Encode(ciphertext),
      'iv': base64Encode(iv),
      'authTag': base64Encode(tag),
    };
  }

  Uint8List aesGcmDecryptParts({
    required Uint8List key,
    required String ciphertextB64,
    required String ivB64,
    required String authTagB64,
  }) {
    final iv = base64Decode(ivB64);
    final ciphertext = base64Decode(ciphertextB64);
    final tag = base64Decode(authTagB64);
    final combined = Uint8List(ciphertext.length + tag.length)
      ..setRange(0, ciphertext.length, ciphertext)
      ..setRange(ciphertext.length, ciphertext.length + tag.length, tag);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
    return cipher.process(combined);
  }

  // ============================================================
  // RSA-OAEP-SHA256
  // ============================================================

  String rsaOaepEncrypt(RSAPublicKey publicKey, Uint8List data) {
    final encryptor = OAEPEncoding.withSHA256(RSAEngine())
      ..init(true, PublicKeyParameter<RSAPublicKey>(publicKey));
    final out = encryptor.process(data);
    return base64Encode(out);
  }

  Uint8List rsaOaepDecrypt(RSAPrivateKey privateKey, String b64) {
    final decryptor = OAEPEncoding.withSHA256(RSAEngine())
      ..init(false, PrivateKeyParameter<RSAPrivateKey>(privateKey));
    return decryptor.process(base64Decode(b64));
  }

  // ============================================================
  // HIGH-LEVEL: encrypt/decrypt a chat message
  // ============================================================

  /// Encrypts `plaintext` for every recipient.
  /// `recipientPublicKeys` maps userId → JWK JSON.
  /// Returns the JSON payload to POST to the server.
  Map<String, dynamic> encryptMessage({
    required String plaintext,
    required Map<String, String> recipientPublicKeys,
  }) {
    final aesKey = _randomBytes(32);
    final parts = aesGcmEncryptParts(aesKey, Uint8List.fromList(utf8.encode(plaintext)));
    final encryptedKeys = <String, String>{};
    recipientPublicKeys.forEach((userId, jwk) {
      final pub = publicKeyFromJwk(jwk);
      encryptedKeys[userId] = rsaOaepEncrypt(pub, aesKey);
    });
    return {
      'ciphertext': parts['ciphertext'],
      'iv': parts['iv'],
      'authTag': parts['authTag'],
      'encryptedKeys': encryptedKeys,
    };
  }

  /// Decrypts a message using the in-memory private key.
  /// `myUserId` is needed to find our entry in encryptedKeys.
  String decryptMessage({
    required String myUserId,
    required String ciphertext,
    required String iv,
    required String authTag,
    required Map<String, dynamic> encryptedKeys,
  }) {
    if (_privateKey == null) throw StateError('No private key loaded — call loadPrivateKey first');
    final myWrapped = encryptedKeys[myUserId];
    if (myWrapped == null) throw StateError('No envelope entry for current user');
    final aesKey = rsaOaepDecrypt(_privateKey!, myWrapped.toString());
    final plain = aesGcmDecryptParts(
      key: aesKey,
      ciphertextB64: ciphertext,
      ivB64: iv,
      authTagB64: authTag,
    );
    return utf8.decode(plain);
  }

  // ============================================================
  // PRIVATE KEY PROTECTION (at rest, server-side)
  // ============================================================

  /// Encrypts the private key under PBKDF2(password, salt). Returns base64.
  String encryptPrivateKeyForServer({
    required String password,
    required Uint8List salt,
    required RSAPrivateKey privateKey,
  }) {
    final kek = derivePBKDF2(password, salt);
    final priJwk = privateKeyToJwk(privateKey);
    return aesGcmEncryptToBlob(kek, Uint8List.fromList(utf8.encode(priJwk)));
  }

  /// Reverses [encryptPrivateKeyForServer]. Loads the result into memory.
  RSAPrivateKey decryptPrivateKeyFromServer({
    required String password,
    required Uint8List salt,
    required String blobB64,
  }) {
    final kek = derivePBKDF2(password, salt);
    final priJwkBytes = aesGcmDecryptFromBlob(kek, blobB64);
    final pri = privateKeyFromJwk(utf8.decode(priJwkBytes));
    return pri;
  }

  // ============================================================
  // HELPERS
  // ============================================================

  SecureRandom _secureRandom() {
    final rng = FortunaRandom();
    final sysRand = Random.secure();
    final seed = Uint8List.fromList(List<int>.generate(32, (_) => sysRand.nextInt(256)));
    rng.seed(KeyParameter(seed));
    return rng;
  }

  Uint8List _randomBytes(int n) {
    final rand = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => rand.nextInt(256)));
  }

  String _base64UrlBigInt(BigInt n) {
    // Convert BigInt → unsigned big-endian bytes → base64url no padding (JWK spec)
    var hex = n.toRadixString(16);
    if (hex.length.isOdd) hex = '0$hex';
    final bytes = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      bytes.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  BigInt _bigIntFromBase64Url(String s) {
    final padded = s + '=' * ((4 - s.length % 4) % 4);
    final bytes = base64Url.decode(padded);
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b);
    }
    return result;
  }
}
