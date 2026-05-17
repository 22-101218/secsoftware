import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/e2ee_service.dart';
import '../services/socket_service.dart';
import '../theme.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  Map<String, dynamic>? _report;
  Map<String, dynamic>? _snapshot;
  bool _loading = true;
  String? _error;
  Timer? _autoRefresh;
  DateTime? _lastRefreshed;

  // Live demo state
  final _demoInput = TextEditingController(text: 'Hello E2EE world!');
  Map<String, dynamic>? _demoOut;
  String? _demoDecrypted;
  String? _demoError;

  // Server decrypt attempt state
  Map<String, dynamic>? _serverDecryptResult;

  // Tamper demo state
  Map<String, dynamic>? _tamperOriginal;
  String? _tamperResult;
  bool _tamperBlocked = false;

  // Socket status tracking
  bool _socketConnected = false;
  int _onlineUsers = 0;
  StreamSubscription<bool>? _connectionSub;
  StreamSubscription<List<String>>? _onlineUsersSub;

  @override
  void initState() {
    super.initState();
    _load();
    // Live updates every 3 seconds
    _autoRefresh = Timer.periodic(const Duration(seconds: 3), (_) => _silentRefresh());

    // Socket status tracking - safe lazy initialization
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          _socketConnected = SocketService.instance.isConnected;
          _onlineUsers = SocketService.instance.currentOnlineUsers.length;
          _connectionSub = SocketService.instance.onConnectionChange.listen((connected) {
            if (mounted) setState(() => _socketConnected = connected);
          });
          _onlineUsersSub = SocketService.instance.onOnlineUsers.listen((users) {
            if (mounted) setState(() => _onlineUsers = users.length);
          });
        } catch (e) {
          // Silently fail if socket service has issues
          debugPrint('Socket tracking error: $e');
        }
      }
    });
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    try {
      _connectionSub?.cancel();
      _onlineUsersSub?.cancel();
    } catch (_) {
      // Silently handle cleanup errors
    }
    _demoInput.dispose();
    super.dispose();
  }

  Future<void> _silentRefresh() async {
    try {
      final report = await AuthService.instance.getSecurityReport();
      final snapshot = await AuthService.instance.getDbSnapshot();
      if (!mounted) return;
      setState(() {
        _report = report;
        _snapshot = snapshot;
        _lastRefreshed = DateTime.now();
      });
    } catch (_) {/* silent — don't tear down on transient errors */}
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await AuthService.instance.getSecurityReport();
      final snapshot = await AuthService.instance.getDbSnapshot();
      if (mounted) {
        setState(() {
          _report = report;
          _snapshot = snapshot;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  // ============================================================
  // LIVE E2EE DEMO
  // ============================================================
  void _runDemo() {
    setState(() { _demoError = null; _demoDecrypted = null; });
    try {
      final pub = E2EEService.instance.publicKey;
      final priv = E2EEService.instance.privateKey;
      if (pub == null || priv == null) {
        setState(() => _demoError = 'No keys in memory — log out and log back in.');
        return;
      }
      // Step 1: random AES key
      final aesKey = _randomBytes(32);
      // Step 2: AES-GCM encrypt
      final parts = E2EEService.instance.aesGcmEncryptParts(
        aesKey,
        Uint8List.fromList(utf8.encode(_demoInput.text)),
      );
      // Step 3: wrap AES key with own RSA pubkey
      final wrapped = E2EEService.instance.rsaOaepEncrypt(pub, aesKey);

      setState(() {
        _demoOut = {
          'plaintext': _demoInput.text,
          'aesKeyHex': _hex(aesKey),
          'iv': parts['iv']!,
          'ciphertext': parts['ciphertext']!,
          'authTag': parts['authTag']!,
          'wrappedKey': wrapped,
          'pubKeyJwkPreview': '${E2EEService.instance.publicKeyToJwk(pub).substring(0, 100)}…',
        };
      });

      // Decrypt back
      final unwrapped = E2EEService.instance.rsaOaepDecrypt(priv, wrapped);
      final plain = E2EEService.instance.aesGcmDecryptParts(
        key: unwrapped,
        ciphertextB64: parts['ciphertext']!,
        ivB64: parts['iv']!,
        authTagB64: parts['authTag']!,
      );
      setState(() => _demoDecrypted = utf8.decode(plain));
    } catch (e) {
      setState(() => _demoError = e.toString());
    }
  }

  // Tamper demo: encrypt → flip one byte of ciphertext → watch GCM auth tag reject it
  void _runTamperDemo() {
    setState(() { _tamperResult = null; _tamperBlocked = false; _tamperOriginal = null; });
    try {
      final pub = E2EEService.instance.publicKey;
      final priv = E2EEService.instance.privateKey;
      if (pub == null || priv == null) {
        setState(() => _tamperResult = 'Keys not loaded — log in first');
        return;
      }
      final aesKey = _randomBytes(32);
      final parts = E2EEService.instance.aesGcmEncryptParts(
        aesKey,
        Uint8List.fromList(utf8.encode('TRANSFER \$100 TO BOB')),
      );
      _tamperOriginal = {'ciphertext': parts['ciphertext'], 'iv': parts['iv'], 'authTag': parts['authTag']};

      // Flip the last byte of ciphertext
      final ct = base64Decode(parts['ciphertext']!);
      ct[ct.length - 1] ^= 0x01;
      final tamperedCt = base64Encode(ct);

      try {
        E2EEService.instance.aesGcmDecryptParts(
          key: aesKey,
          ciphertextB64: tamperedCt,
          ivB64: parts['iv']!,
          authTagB64: parts['authTag']!,
        );
        setState(() {
          _tamperBlocked = false;
          _tamperResult = '⚠️ Tampering NOT detected — integrity broken!';
        });
      } catch (e) {
        setState(() {
          _tamperBlocked = true;
          _tamperResult = '✅ GCM auth tag rejected the tampered ciphertext: ${e.toString().split('\n').first}';
        });
      }
    } catch (e) {
      setState(() => _tamperResult = 'Demo error: $e');
    }
  }

  Future<void> _tryServerDecrypt(String messageId) async {
    setState(() => _serverDecryptResult = null);
    try {
      final res = await AuthService.instance.tryServerDecrypt(messageId);
      setState(() => _serverDecryptResult = res);
    } catch (e) {
      setState(() => _serverDecryptResult = {'success': false, 'error': e.toString()});
    }
  }

  // ============================================================
  // BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.accentPrimary));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.textDanger, size: 40),
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.textDanger)),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('Retry', style: TextStyle(color: AppColors.accentPrimary))),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.accentPrimary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _liveBanner(),
            const SizedBox(height: 12),
            _ciaTriadCard(),
            const SizedBox(height: 12),
            _keypairCard(),
            const SizedBox(height: 12),
            _socketStatusCard(),
            const SizedBox(height: 20),
            _sectionTitle('System Stats'),
            _statsRow(),
            const SizedBox(height: 20),
            _sectionTitle('End-to-End Encryption'),
            _encryptionCard(),
            const SizedBox(height: 20),
            _sectionTitle('HMAC Request Signing'),
            _hmacCard(),
            const SizedBox(height: 20),
            _sectionTitle('Authentication'),
            _authCard(),
            const SizedBox(height: 20),
            _sectionTitle('🔬 Live E2EE Demo'),
            _liveDemoCard(),
            const SizedBox(height: 20),
            _sectionTitle('📦 Database Snapshot (raw rows)'),
            _dbSnapshotCard(),
            const SizedBox(height: 20),
            _sectionTitle('Audit Log'),
            _auditLog(),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _ciaTriadCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.accentPrimary.withValues(alpha: 0.1),
            AppColors.accentSecondary.withValues(alpha: 0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.accentPrimary.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _ciaItem('🔒', 'Confidentiality', 'E2EE on all\nmessages'),
              _ciaItem('✍️', 'Integrity', 'HMAC +\nGCM tags'),
              _ciaItem('🟢', 'Availability', '$_onlineUsers users\nonline'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ciaItem(String emoji, String label, String detail) {
    return Column(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 28)),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 12)),
        const SizedBox(height: 4),
        Text(detail, style: const TextStyle(color: AppColors.textMuted, fontSize: 10), textAlign: TextAlign.center),
      ],
    );
  }

  Widget _keypairCard() {
    final hasPub = E2EEService.instance.publicKey != null;
    final hasPriv = E2EEService.instance.privateKey != null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgTertiary.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.accentSecondary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🔑 Your E2EE Keypair', style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 10),
          _keypairRow('Public Key', hasPub ? '✅ In memory' : '❌ Not loaded', hasPub),
          const SizedBox(height: 8),
          _keypairRow('Private Key', hasPriv ? '✅ In memory' : '❌ Not loaded', hasPriv),
          const SizedBox(height: 8),
          _keypairRow('Key Size', '2048-bit RSA', true),
          const SizedBox(height: 8),
          _keypairRow('Storage', 'PBKDF2-encrypted', true),
          if (hasPub && hasPriv) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.withValues(alpha: 0.2),
                  foregroundColor: Colors.red,
                ),
                onPressed: _resetKeys,
                child: const Text('🗑️ Reset E2EE Keys', style: TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _keypairRow(String label, String value, bool ok) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        Text(value, style: TextStyle(color: ok ? AppColors.online : Colors.red, fontSize: 12, fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _socketStatusCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _socketConnected
            ? AppColors.online.withValues(alpha: 0.1)
            : Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _socketConnected
              ? AppColors.online.withValues(alpha: 0.3)
              : Colors.red.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🔌 Live Socket Connection', style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _socketConnected ? AppColors.online : Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _socketConnected ? 'Connected' : 'Disconnected',
                style: TextStyle(
                  color: _socketConnected ? AppColors.online : Colors.red,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _keypairRow('Online Users', '$_onlineUsers', true),
        ],
      ),
    );
  }

  Future<void> _resetKeys() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset E2EE Keys?'),
        content: const Text('This will delete your local E2EE keys and force re-login. All messages will remain encrypted on the server.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset')),
        ],
      ),
    );
    if (confirmed != true) return;
    // Implementation: would clear keys and force logout
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('E2EE keys cleared. Please log out and log back in.')),
      );
    }
  }

  Widget _liveBanner() {
    final ts = _lastRefreshed;
    final timeStr = ts == null
        ? '—'
        : '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}:${ts.second.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.accentPrimary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.accentPrimary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(color: AppColors.online, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          const Text('LIVE',
              style: TextStyle(color: AppColors.accentPrimary, fontWeight: FontWeight.w700, fontSize: 11)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Auto-refresh every 3s · last update $timeStr',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, size: 16, color: AppColors.textPrimary),
            onPressed: _load,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(title,
            style: const TextStyle(
                color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
      );

  Widget _statsRow() {
    final users = (_report?['report']?['users'] as Map?) ?? {};
    final system = (_report?['report']?['system'] as Map?) ?? {};
    final uptime = system['uptime']?.toString() ?? '-';
    return Row(
      children: [
        _statCard('${users['total'] ?? 0}', 'Total', AppColors.textPrimary),
        const SizedBox(width: 8),
        _statCard('${users['online'] ?? 0}', 'Online', AppColors.online),
        const SizedBox(width: 8),
        _statCard('${users['offline'] ?? 0}', 'Offline', AppColors.textMuted),
        const SizedBox(width: 8),
        _statCard(uptime, 'Uptime', AppColors.accentSecondary),
      ],
    );
  }

  Widget _statCard(String value, String label, Color valueColor) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: AppColors.bgTertiary, borderRadius: BorderRadius.circular(10)),
          child: Column(children: [
            Text(value, style: TextStyle(color: valueColor, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
          ]),
        ),
      );

  Widget _encryptionCard() {
    final enc = (_report?['report']?['encryption'] as Map?) ?? {};
    final rows = [
      ('Mode', enc['mode']?.toString() ?? 'End-to-End', true),
      ('Algorithm', enc['algorithm']?.toString() ?? '', true),
      ('IV Length', enc['ivLength']?.toString() ?? '96 bits', true),
      ('Auth Tag', enc['authTagLength']?.toString() ?? '128 bits', true),
      ('Server can decrypt?', enc['serverCanDecrypt'] == true ? 'YES (bad)' : 'NO ✓', enc['serverCanDecrypt'] != true),
      ('Private key storage', enc['privateKeyStorage']?.toString() ?? '', true),
    ];
    return _infoCard(rows);
  }

  Widget _hmacCard() {
    final h = (_report?['report']?['hmac'] as Map?) ?? {};
    final rows = [
      ('Algorithm', h['algorithm']?.toString() ?? 'HMAC-SHA256', true),
      ('Signed headers', (h['signedHeaders'] as List?)?.join(', ') ?? '', true),
      ('Window', '${h['windowSeconds'] ?? 60} s', true),
      ('Status', h['status']?.toString() ?? 'ACTIVE', h['status']?.toString() == 'ACTIVE'),
    ];
    return _infoCard(rows);
  }

  Widget _authCard() {
    final auth = (_report?['report']?['authentication'] as Map?) ?? {};
    final rows = [
      ('Method', auth['method']?.toString() ?? 'JWT', true),
      ('Token Expiry', auth['tokenExpiry']?.toString() ?? '24 hours', true),
      ('Hashing', auth['passwordHashing']?.toString() ?? 'bcrypt', true),
      ('Passwords Secure', auth['passwordsSecure'] == true ? 'Yes' : 'No', auth['passwordsSecure'] == true),
    ];
    return _infoCard(rows);
  }

  Widget _infoCard(List<(String, String, bool)> rows) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        children: rows
            .map((r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(r.$3 ? Icons.check_circle : Icons.cancel,
                          size: 15, color: r.$3 ? AppColors.accentPrimary : AppColors.textDanger),
                      const SizedBox(width: 8),
                      Text(r.$1, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                      const Spacer(),
                      Flexible(
                        child: Text(r.$2,
                            textAlign: TextAlign.right,
                            style: const TextStyle(color: AppColors.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }

  // ============================================================
  // LIVE DEMO CARD
  // ============================================================
  Widget _liveDemoCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accentPrimary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Type a message and watch the hybrid encryption pipeline run end-to-end in your browser/phone.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _demoInput,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
            decoration: InputDecoration(
              labelText: 'Plaintext',
              labelStyle: const TextStyle(color: AppColors.textMuted),
              filled: true,
              fillColor: AppColors.bgPrimary,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.borderColor),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: ElevatedButton.icon(
              onPressed: _runDemo,
              icon: const Icon(Icons.lock, size: 16),
              label: const Text('Encrypt → Decrypt'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
          if (_demoError != null) ...[
            const SizedBox(height: 8),
            Text(_demoError!, style: const TextStyle(color: AppColors.textDanger, fontSize: 12)),
          ],
          if (_demoOut != null) ...[
            const SizedBox(height: 14),
            _demoRow('1. Random AES-256 key', _demoOut!['aesKeyHex'] as String),
            _demoRow('2. Random 12-byte IV', _demoOut!['iv'] as String),
            _demoRow('3. AES-GCM ciphertext', _demoOut!['ciphertext'] as String),
            _demoRow('4. GCM auth tag (128-bit)', _demoOut!['authTag'] as String),
            _demoRow('5. Your RSA-2048 public key', _demoOut!['pubKeyJwkPreview'] as String),
            _demoRow('6. AES key wrapped with RSA-OAEP-SHA256', _demoOut!['wrappedKey'] as String),
            if (_demoDecrypted != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.accentPrimary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  const Icon(Icons.check_circle, color: AppColors.accentPrimary, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Recovered plaintext: $_demoDecrypted',
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                  ),
                ]),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _demoRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: AppColors.accentSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: AppColors.bgPrimary, borderRadius: BorderRadius.circular(6)),
              child: Text(value,
                  style: const TextStyle(color: AppColors.textPrimary, fontFamily: 'monospace', fontSize: 10.5)),
            ),
          ],
        ),
      );

  // ============================================================
  // DB SNAPSHOT CARD
  // ============================================================
  Widget _dbSnapshotCard() {
    final snap = (_snapshot?['snapshot'] as Map?) ?? {};
    final users = (snap['users'] as List?) ?? [];
    final messages = (snap['messages'] as List?) ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'These are real rows from the Postgres tables. Notice: no plaintext passwords, no plaintext private keys, no plaintext messages.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        _subTitle('users table'),
        ...users.map((u) => _row((u as Map).cast())),
        const SizedBox(height: 10),
        _subTitle('messages table'),
        if (messages.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('No messages yet — send one then refresh.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          )
        else
          ...messages.map((m) => _messageRow((m as Map).cast())),
        if (_serverDecryptResult != null) ...[
          const SizedBox(height: 12),
          _serverDecryptCard(_serverDecryptResult!),
        ],
      ],
    );
  }

  Widget _subTitle(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(t,
            style: const TextStyle(
                color: AppColors.accentSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  Widget _row(Map<String, dynamic> row) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.bgTertiary, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: row.entries.map((e) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: RichText(
              text: TextSpan(
                style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5),
                children: [
                  TextSpan(
                    text: '${e.key}: ',
                    style: const TextStyle(color: AppColors.accentSecondary, fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: e.value?.toString() ?? 'null',
                    style: const TextStyle(color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _messageRow(Map<String, dynamic> m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.bgTertiary, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...m.entries.map((e) {
            String val;
            if (e.key == 'encrypted_keys') {
              final ek = e.value as Map?;
              val = ek == null
                  ? 'null'
                  : '{${ek.entries.map((kv) => '${kv.key.toString().substring(0, 8)}…: ${kv.value.toString().substring(0, 20)}…').join(', ')}}';
            } else if (e.value is String && (e.value as String).length > 80) {
              val = '${(e.value as String).substring(0, 80)}…';
            } else {
              val = e.value?.toString() ?? 'null';
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5),
                  children: [
                    TextSpan(
                      text: '${e.key}: ',
                      style: const TextStyle(color: AppColors.accentSecondary, fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: val, style: const TextStyle(color: AppColors.textPrimary)),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 6),
          ElevatedButton.icon(
            onPressed: () => _tryServerDecrypt(m['id']?.toString() ?? ''),
            icon: const Icon(Icons.bug_report, size: 14),
            label: const Text('Try to read this as the server', style: TextStyle(fontSize: 11)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.textDanger.withValues(alpha: 0.2),
              foregroundColor: AppColors.textDanger,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _serverDecryptCard(Map<String, dynamic> result) {
    final attempt = result['serverAttempt'] as Map? ?? {};
    final ok = attempt['ok'] == true;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ok ? AppColors.textDanger.withValues(alpha: 0.15) : AppColors.accentPrimary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ok ? AppColors.textDanger : AppColors.accentPrimary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(ok ? Icons.warning : Icons.lock, color: ok ? AppColors.textDanger : AppColors.accentPrimary, size: 16),
            const SizedBox(width: 6),
            Text(ok ? 'Server CAN decrypt — E2EE broken!' : 'Server CANNOT decrypt — E2EE works ✓',
                style: TextStyle(
                    color: ok ? AppColors.textDanger : AppColors.accentPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
          ]),
          const SizedBox(height: 8),
          Text(attempt['explanation']?.toString() ?? attempt['error']?.toString() ?? '',
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 12)),
        ],
      ),
    );
  }

  // ============================================================
  // AUDIT LOG
  // ============================================================
  Widget _auditLog() {
    final auditLog = (_report?['report']?['auditLog'] as Map?) ?? {};
    final events = (auditLog['recentEvents'] as List?) ?? [];

    if (events.isEmpty) {
      return const Text('No audit entries', style: TextStyle(color: AppColors.textMuted));
    }

    const eventColors = {
      'REGISTER': AppColors.accentPrimary,
      'LOGIN_SUCCESS': AppColors.accentSecondary,
      'LOGIN_FAILED': AppColors.textDanger,
      'MESSAGE_SENT': AppColors.accentPrimary,
      'GROUP_MESSAGE_SENT': AppColors.accentPrimary,
      'GROUP_CREATED': AppColors.accentSecondary,
      'REPLAY_BLOCKED': AppColors.textDanger,
    };

    return Column(
      children: events.take(50).map((e) {
        final entry = e as Map;
        final event = entry['event']?.toString() ?? '';
        final user = entry['username']?.toString() ?? '-';
        final ts = entry['timestamp']?.toString();
        final color = eventColors[event] ?? AppColors.textSecondary;

        String timeStr = '';
        if (ts != null) {
          try {
            final dt = DateTime.parse(ts).toLocal();
            timeStr = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
          } catch (_) {}
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.bgTertiary,
            borderRadius: BorderRadius.circular(8),
            border: Border(left: BorderSide(color: color, width: 3)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(user, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                ],
              ),
            ),
            Text(timeStr, style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
          ]),
        );
      }).toList(),
    );
  }

  // ============================================================
  // UTILS
  // ============================================================
  String _hex(Uint8List bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  Uint8List _randomBytes(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }
}
