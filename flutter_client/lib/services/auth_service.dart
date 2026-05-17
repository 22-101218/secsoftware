import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';
import 'e2ee_service.dart';
import 'hmac_service.dart';

const String _base = apiBase;

class AuthService {
  static final AuthService instance = AuthService._();
  AuthService._();

  String? token;
  String? hmacSecret;
  Map<String, dynamic>? user;

  // Cache of recipient public keys (JWK JSON string), keyed by userId
  final Map<String, String> _publicKeyCache = {};

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString('token');
    hmacSecret = prefs.getString('hmacSecret');
    final raw = prefs.getString('user');
    if (raw != null) user = jsonDecode(raw) as Map<String, dynamic>;
    // Restore persisted E2EE keypair into memory so messages decrypt
    // immediately on cold start without needing a fresh login.
    await E2EEService.instance.loadPersistedKeys();
  }

  String? get _myId => user?['_id']?.toString();

  // ------------------------------------------------------------
  // HTTP helpers with HMAC signing
  // ------------------------------------------------------------

  Map<String, String> _signedHeaders(String method, String path, [String? body]) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    if (hmacSecret != null) {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final sig = HmacService.sign(
        secretHex: hmacSecret!,
        method: method,
        path: path,
        body: body,
        timestampMs: ts,
      );
      headers['X-Timestamp'] = '$ts';
      headers['X-Signature'] = sig;
    }
    return headers;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final bodyStr = jsonEncode(body);
    final res = await http.post(
      Uri.parse('$_base$path'),
      headers: _signedHeaders('POST', '/api$path', bodyStr),
      body: bodyStr,
    );
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    // Strip query string for signing — server signs path only
    final pathNoQuery = path.split('?').first;
    final res = await http.get(
      Uri.parse('$_base$path'),
      headers: _signedHeaders('GET', '/api$pathNoQuery'),
    );
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<void> _delete(String path) async {
    final pathNoQuery = path.split('?').first;
    await http.delete(
      Uri.parse('$_base$path'),
      headers: _signedHeaders('DELETE', '/api$pathNoQuery'),
    );
  }

  // ------------------------------------------------------------
  // Session persistence
  // ------------------------------------------------------------

  Future<void> _saveSession(Map<String, dynamic> data) async {
    token = data['token'] as String;
    hmacSecret = data['hmacSecret'] as String?;
    user = data['user'] as Map<String, dynamic>;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token!);
    if (hmacSecret != null) await prefs.setString('hmacSecret', hmacSecret!);
    await prefs.setString('user', jsonEncode(user));
  }

  // ------------------------------------------------------------
  // REGISTER — generates keypair, encrypts private key under PBKDF2(password)
  // ------------------------------------------------------------
  Future<void> register(String username, String email, String password) async {
    // 1. Generate RSA-2048 keypair locally
    final pair = E2EEService.instance.generateKeyPair();
    final pubJwk = E2EEService.instance.publicKeyToJwk(pair.publicKey);

    // 2. Generate 16-byte salt, derive KEK, encrypt private key
    final salt = _randomBytes(16);
    final encryptedPrivBlob = E2EEService.instance.encryptPrivateKeyForServer(
      password: password,
      salt: salt,
      privateKey: pair.privateKey,
    );
    final saltB64 = base64Encode(salt);

    final body = {
      'username': username,
      'email': email,
      'password': password,
      'publicKey': pubJwk,
      'encryptedPrivateKey': encryptedPrivBlob,
      'keySalt': saltB64,
    };
    // Register has no HMAC headers (no secret yet)
    final res = await http.post(
      Uri.parse('$_base/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;

    if (data['success'] == true) {
      await _saveSession(data);
      // Load keypair into memory + persist to secure storage
      E2EEService.instance.setKeyPair(pair.publicKey, pair.privateKey);
      await E2EEService.instance.persistKeys();
    } else {
      throw data['message']?.toString() ?? 'Registration failed';
    }
  }

  // ------------------------------------------------------------
  // LOGIN — fetches encrypted private key, decrypts it locally
  // ------------------------------------------------------------
  Future<void> login(String email, String password) async {
    final res = await http.post(
      Uri.parse('$_base/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (data['success'] != true) {
      throw data['message']?.toString() ?? 'Login failed';
    }
    await _saveSession(data);

    final u = data['user'] as Map<String, dynamic>;
    final encryptedPriv = u['encryptedPrivateKey'] as String?;
    final keySaltB64 = u['keySalt'] as String?;
    final pubJwk = u['publicKey'] as String?;
    if (encryptedPriv == null || keySaltB64 == null || pubJwk == null) {
      throw 'This account has no E2EE keys. Please re-register (or wipe DB & start fresh).';
    }
    final salt = base64Decode(keySaltB64);
    final priv = E2EEService.instance.decryptPrivateKeyFromServer(
      password: password,
      salt: salt,
      blobB64: encryptedPriv,
    );
    final pub = E2EEService.instance.publicKeyFromJwk(pubJwk);
    E2EEService.instance.setKeyPair(pub, priv);
    await E2EEService.instance.persistKeys();
  }

  Future<void> logout() async {
    token = null;
    hmacSecret = null;
    user = null;
    await E2EEService.instance.clearKeys();
    _publicKeyCache.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('hmacSecret');
    await prefs.remove('user');
  }

  // ------------------------------------------------------------
  // USERS / KEYS
  // ------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getUsers() async {
    final data = await _get('/users?limit=100');
    if (data['success'] == true) {
      return List<Map<String, dynamic>>.from(data['users'] as List);
    }
    return [];
  }

  Future<String?> getPublicKey(String userId) async {
    if (_publicKeyCache.containsKey(userId)) return _publicKeyCache[userId];
    final data = await _get('/keys/$userId');
    if (data['success'] == true) {
      final pk = data['key']['publicKey'] as String?;
      if (pk != null) _publicKeyCache[userId] = pk;
      return pk;
    }
    return null;
  }

  // ------------------------------------------------------------
  // MESSAGES — encrypt client-side before sending
  // ------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getMessages(String userId) async {
    final data = await _get('/messages/$userId?limit=50');
    if (data['success'] == true) {
      final raw = List<Map<String, dynamic>>.from(data['messages'] as List);
      return raw.map(_decryptRow).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> sendMessage(String receiverId, String content) async {
    if (_myId == null) throw 'Not logged in';

    // Build per-recipient envelope: receiver + sender (so I can read my own sent messages)
    final recPub = await getPublicKey(receiverId);
    if (recPub == null) throw 'Recipient has no public key';
    final selfPub = (user!['publicKey'] as String?) ?? await getPublicKey(_myId!);
    if (selfPub == null) throw 'Missing own public key';

    final envelope = E2EEService.instance.encryptMessage(
      plaintext: content,
      recipientPublicKeys: {receiverId: recPub, _myId!: selfPub},
    );

    final result = await _post('/messages', {
      'receiverId': receiverId,
      'ciphertext': envelope['ciphertext'],
      'iv': envelope['iv'],
      'authTag': envelope['authTag'],
      'encryptedKeys': envelope['encryptedKeys'],
      'nonce': _uuid(),
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    return result;
  }

  /// Decrypts a row coming back from the server (REST or socket).
  /// Adds a `content` (plaintext) field for the UI; leaves the raw fields untouched.
  Map<String, dynamic> decryptIncoming(Map<String, dynamic> m) => _decryptRow(m);

  Map<String, dynamic> _decryptRow(Map<String, dynamic> m) {
    try {
      final plain = E2EEService.instance.decryptMessage(
        myUserId: _myId ?? '',
        ciphertext: m['ciphertext'] as String,
        iv: m['iv'] as String,
        authTag: m['authTag'] as String,
        encryptedKeys: Map<String, dynamic>.from(m['encryptedKeys'] as Map),
      );
      return {...m, 'content': plain};
    } catch (e) {
      return {...m, 'content': '[Decryption failed: ${e.toString().split('\n').first}]', 'decryptionFailed': true};
    }
  }

  // ------------------------------------------------------------
  // GROUPS
  // ------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getGroups() async {
    final data = await _get('/groups?limit=50');
    if (data['success'] == true) {
      return List<Map<String, dynamic>>.from(data['groups'] as List);
    }
    return [];
  }

  Future<void> createGroup(String name, List<String> memberIds) async {
    await _post('/groups', {'name': name, 'memberIds': memberIds});
  }

  Future<List<Map<String, dynamic>>> getGroupMembers(String groupId) async {
    final data = await _get('/groups/$groupId/members');
    if (data['success'] == true) {
      final members = List<Map<String, dynamic>>.from(data['members'] as List);
      // Pre-warm the public key cache while we're here
      for (final m in members) {
        if (m['publicKey'] != null) _publicKeyCache[m['_id'].toString()] = m['publicKey'].toString();
      }
      return members;
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getGroupMessages(String groupId) async {
    final data = await _get('/groups/$groupId/messages?limit=50');
    if (data['success'] == true) {
      final raw = List<Map<String, dynamic>>.from(data['messages'] as List);
      return raw.map(_decryptRow).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> sendGroupMessage(String groupId, String content) async {
    if (_myId == null) throw 'Not logged in';
    final members = await getGroupMembers(groupId);
    final pubMap = <String, String>{};
    for (final m in members) {
      final pk = m['publicKey']?.toString();
      if (pk != null && pk.isNotEmpty) pubMap[m['_id'].toString()] = pk;
    }
    if (pubMap.isEmpty) throw 'No group member has a public key';

    final envelope = E2EEService.instance.encryptMessage(
      plaintext: content,
      recipientPublicKeys: pubMap,
    );

    return _post('/groups/$groupId/message', {
      'ciphertext': envelope['ciphertext'],
      'iv': envelope['iv'],
      'authTag': envelope['authTag'],
      'encryptedKeys': envelope['encryptedKeys'],
    });
  }

  Future<void> removeMember(String groupId, String memberId) async {
    await _delete('/groups/$groupId/members/$memberId');
  }

  // ------------------------------------------------------------
  // SECURITY
  // ------------------------------------------------------------

  Future<Map<String, dynamic>> getSecurityReport() async => _get('/security/report');

  Future<Map<String, dynamic>> getDbSnapshot() async => _get('/security/db-snapshot');

  Future<Map<String, dynamic>> tryServerDecrypt(String messageId) async {
    return _post('/security/try-server-decrypt', {'messageId': messageId});
  }

  // ------------------------------------------------------------
  // UTILS
  // ------------------------------------------------------------

  Uint8List _randomBytes(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }

  String _uuid() {
    final rng = Random.secure();
    final b = List.generate(16, (_) => rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}
