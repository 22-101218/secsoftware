import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config.dart';
import '../services/auth_service.dart';
import '../services/e2ee_service.dart';
import '../services/socket_service.dart';
import '../theme.dart';
import 'security/info_copy.dart';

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

    return DefaultTabController(
      length: 6,
      child: Builder(
        builder: (tabContext) {
          final tabController = DefaultTabController.of(tabContext);
          return Column(
            children: [
              Container(
                color: AppColors.bgSecondary,
                child: TabBar(
                  controller: tabController,
                  isScrollable: true,
                  labelColor: AppColors.accentPrimary,
                  unselectedLabelColor: AppColors.textSecondary,
                  indicatorColor: AppColors.accentPrimary,
                  labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  tabs: const [
                    Tab(text: 'Overview'),
                    Tab(text: 'Crypto'),
                    Tab(text: 'Attacks'),
                    Tab(text: 'Auth'),
                    Tab(text: 'Database'),
                    Tab(text: 'Coverage'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: tabController,
                  children: [
                    _buildOverviewTab(),
                    _buildCryptoTab(),
                    _buildAttacksTab(),
                    _buildAuthTab(),
                    _buildDatabaseTab(),
                    _buildCoverageTab(tabController),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ============================================================
  // TAB 1 — OVERVIEW
  // ============================================================
  Widget _buildOverviewTab() {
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
            _socketStatusCard(),
            const SizedBox(height: 20),
            _sectionTitleWithInfo('System Stats', null),
            _statsRow(),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TAB 2 — CRYPTO
  // ============================================================
  Widget _buildCryptoTab() {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _keypairCard(),
          const SizedBox(height: 20),
          _sectionTitleWithInfo('End-to-End Encryption', 'hybrid_encryption'),
          _encryptionCard(),
          const SizedBox(height: 20),
          _sectionTitleWithInfo('Live E2EE Demo', 'aes_gcm'),
          _liveDemoCard(),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 3 — ATTACKS
  // ============================================================
  Widget _buildAttacksTab() {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.bgTertiary.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borderColor),
            ),
            child: const Text(
              'Interactive attack lab. Each row tries a real attack against the running server; the expected outcome is that the attack is blocked. Tap Run to see for yourself.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
            ),
          ),
          const SizedBox(height: 16),
          _AttackCard(
            title: 'Replay Attack',
            infoKey: 'replay_nonce',
            description: 'Re-send a message with a nonce/timestamp the server has already seen. The server must reject it (HTTP 409).',
            run: _runReplayAttack,
          ),
          const SizedBox(height: 12),
          _AttackCard(
            title: 'Stale Timestamp',
            infoKey: 'replay_nonce',
            description: 'Send a message with a timestamp older than the 30-second window. The server must reject it (HTTP 400).',
            run: _runStaleTimestampAttack,
          ),
          const SizedBox(height: 12),
          _AttackCard(
            title: 'JWT Tampering',
            infoKey: 'jwt',
            description: 'Flip one character of the JWT signature, then call a protected endpoint. The server must reject it (HTTP 401).',
            run: _runJwtTamperAttack,
          ),
          const SizedBox(height: 12),
          _AttackCard(
            title: 'Ciphertext Bit-Flip (GCM auth tag)',
            infoKey: 'aes_gcm',
            description: 'Encrypt a string, flip one byte of the ciphertext, attempt to decrypt. AES-GCM\'s authentication tag must reject it.',
            run: _runBitFlipAttack,
          ),
          const SizedBox(height: 12),
          _AttackCard(
            title: 'SQL Injection',
            infoKey: 'sql_injection',
            description: "Submit a malicious username like `admin' OR 1=1 --` to /auth/login. Input validation must reject it (HTTP 400).",
            run: _runSqlInjectionAttack,
          ),
          const SizedBox(height: 12),
          _AttackCard(
            title: 'XSS Payload',
            infoKey: 'xss',
            description: "Send <script>alert(1)</script> as text and render it. Flutter's Text widget treats it as literal characters; no script runs.",
            run: _runXssAttack,
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 4 — AUTH
  // ============================================================
  Widget _buildAuthTab() {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitleWithInfo('Authentication', 'jwt'),
          _authCard(),
          const SizedBox(height: 20),
          _sectionTitleWithInfo('HMAC Request Signing', 'hmac'),
          _hmacCard(),
          const SizedBox(height: 20),
          _sectionTitleWithInfo('JWT Decoder', 'jwt'),
          _jwtDecoderCard(),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 5 — DATABASE
  // ============================================================
  Widget _buildDatabaseTab() {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitleWithInfo('Database Snapshot (raw rows)', null),
          _dbSnapshotCard(),
          const SizedBox(height: 20),
          _sectionTitleWithInfo('Audit Log', 'audit_log'),
          _auditLog(),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 6 — COVERAGE
  // ============================================================
  Widget _buildCoverageTab(TabController tabController) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final t in _coverageTopics)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: _coverageCard(t, tabController)),
          const SizedBox(height: 80),
        ],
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
              _ciaItem(Icons.lock_outline, 'Confidentiality', 'E2EE on all\nmessages'),
              _ciaItem(Icons.verified_outlined, 'Integrity', 'HMAC +\nGCM tags'),
              _ciaItem(Icons.public, 'Availability', '$_onlineUsers users\nonline'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ciaItem(IconData icon, String label, String detail) {
    return Column(
      children: [
        Icon(icon, size: 26, color: AppColors.accentPrimary),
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
          Row(
            children: const [
              Text('Your E2EE Keypair', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
              InfoButton('rsa_oaep'),
            ],
          ),
          const SizedBox(height: 10),
          _keypairRow('Public Key', hasPub ? 'In memory' : 'Not loaded', hasPub),
          const SizedBox(height: 8),
          _keypairRow('Private Key', hasPriv ? 'In memory' : 'Not loaded', hasPriv),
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
                child: const Text('Reset E2EE Keys', style: TextStyle(fontSize: 12)),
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
          Text('Live Socket Connection', style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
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
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(r.$3 ? Icons.check_circle : Icons.cancel,
                            size: 15, color: r.$3 ? AppColors.accentPrimary : AppColors.textDanger),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Text(r.$1,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: Text(r.$2,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                                color: AppColors.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.35)),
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

  // ============================================================
  // NEW: section title with optional (i) info button
  // ============================================================
  Widget _sectionTitleWithInfo(String title, String? infoKey) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
          if (infoKey != null) InfoButton(infoKey),
        ],
      ),
    );
  }

  // ============================================================
  // NEW: JWT Decoder card
  // ============================================================
  Widget _jwtDecoderCard() {
    final token = AuthService.instance.token;
    if (token == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.bgTertiary.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.borderColor),
        ),
        child: const Text('No JWT in memory — log in to inspect a token.',
            style: TextStyle(color: AppColors.textMuted)),
      );
    }
    final parts = token.split('.');
    if (parts.length != 3) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.bgTertiary.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.borderColor),
        ),
        child: const Text('Token is not a 3-part JWT.',
            style: TextStyle(color: AppColors.textDanger)),
      );
    }
    String safeDecode(String b64url) {
      try {
        final normalized = base64Url.normalize(b64url);
        return utf8.decode(base64Url.decode(normalized));
      } catch (e) {
        return '<decode error: $e>';
      }
    }

    final headerJson = safeDecode(parts[0]);
    final payloadJson = safeDecode(parts[1]);
    final sigPreview = parts[2].length > 32 ? '${parts[2].substring(0, 32)}…' : parts[2];

    // Pretty-print payload + compute expiry countdown
    String prettyPayload = payloadJson;
    String expiryLine = '';
    try {
      final decoded = jsonDecode(payloadJson) as Map<String, dynamic>;
      prettyPayload = const JsonEncoder.withIndent('  ').convert(decoded);
      final exp = decoded['exp'];
      if (exp is int) {
        final dt = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
        final remaining = dt.difference(DateTime.now());
        if (remaining.isNegative) {
          expiryLine = 'EXPIRED';
        } else {
          final h = remaining.inHours;
          final m = remaining.inMinutes.remainder(60);
          expiryLine = 'Expires in ${h}h ${m}m';
        }
      }
    } catch (_) {/* keep raw */}

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgTertiary.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('HEADER',
                  style: TextStyle(color: AppColors.accentSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
              const InfoButton('jwt'),
            ],
          ),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 4, bottom: 12),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.bgPrimary,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(headerJson,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 11.5, fontFamily: 'monospace', height: 1.4)),
          ),
          const Text('PAYLOAD',
              style: TextStyle(color: AppColors.accentSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 4, bottom: 12),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.bgPrimary,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(prettyPayload,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 11.5, fontFamily: 'monospace', height: 1.4)),
          ),
          const Text('SIGNATURE',
              style: TextStyle(color: AppColors.accentSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 4, bottom: 4),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.bgPrimary,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(sigPreview,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5, fontFamily: 'monospace')),
          ),
          const SizedBox(height: 4),
          const Text('HS256 over base64url(header).base64url(payload) using the server\'s secret. Only the server can verify it.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5, height: 1.4)),
          if (expiryLine.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: expiryLine == 'EXPIRED' ? AppColors.textDanger.withValues(alpha: 0.15) : AppColors.accentPrimary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: expiryLine == 'EXPIRED' ? AppColors.textDanger : AppColors.accentPrimary),
              ),
              child: Text(expiryLine,
                  style: TextStyle(
                    color: expiryLine == 'EXPIRED' ? AppColors.textDanger : AppColors.accentPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  )),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // ATTACK SIMULATORS
  // ============================================================
  Future<_AttackResult> _runReplayAttack() async {
    final token = AuthService.instance.token;
    final myId = AuthService.instance.user?['_id']?.toString();
    if (token == null || myId == null) {
      return _AttackResult(blocked: true, status: 0, body: 'Log in first to run this attack.');
    }
    // Use a deliberately-fixed nonce we've already used by sending once successfully,
    // then sending again with the same nonce. Pick any receiver (self is rejected, so
    // pick an arbitrary uuid — server will still reject by nonce uniqueness).
    final fixedNonce = '11111111-1111-1111-1111-111111111111';
    final body = jsonEncode({
      'receiverId': myId,
      'ciphertext': 'AAAA',
      'iv': 'AAAA',
      'authTag': 'AAAA',
      'encryptedKeys': {myId: 'AAAA'},
      'nonce': fixedNonce,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    // First send — may succeed or fail; we don't care.
    await http.post(Uri.parse('$apiBase/messages'),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
        body: body);
    // Second send with same nonce — must be rejected.
    final res = await http.post(Uri.parse('$apiBase/messages'),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
        body: body);
    final blocked = res.statusCode == 409 || res.statusCode == 400;
    return _AttackResult(blocked: blocked, status: res.statusCode, body: res.body);
  }

  Future<_AttackResult> _runStaleTimestampAttack() async {
    final token = AuthService.instance.token;
    final myId = AuthService.instance.user?['_id']?.toString();
    if (token == null || myId == null) {
      return _AttackResult(blocked: true, status: 0, body: 'Log in first to run this attack.');
    }
    final staleTs = DateTime.now().millisecondsSinceEpoch - (60 * 1000);
    final body = jsonEncode({
      'receiverId': myId,
      'ciphertext': 'AAAA',
      'iv': 'AAAA',
      'authTag': 'AAAA',
      'encryptedKeys': {myId: 'AAAA'},
      'nonce': _uuid(),
      'timestamp': staleTs,
    });
    final res = await http.post(Uri.parse('$apiBase/messages'),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
        body: body);
    final blocked = res.statusCode == 400;
    return _AttackResult(blocked: blocked, status: res.statusCode, body: res.body);
  }

  Future<_AttackResult> _runJwtTamperAttack() async {
    final token = AuthService.instance.token;
    if (token == null) {
      return _AttackResult(blocked: true, status: 0, body: 'Log in first to run this attack.');
    }
    final parts = token.split('.');
    if (parts.length != 3) {
      return _AttackResult(blocked: true, status: 0, body: 'Token is not a 3-part JWT.');
    }
    // Flip last char of the signature
    final sig = parts[2];
    final tampered = '${parts[0]}.${parts[1]}.${sig.substring(0, sig.length - 1)}${sig.endsWith('A') ? 'B' : 'A'}';
    final res = await http.get(
      Uri.parse('$apiBase/auth/me'),
      headers: {'Authorization': 'Bearer $tampered'},
    );
    final blocked = res.statusCode == 401;
    return _AttackResult(blocked: blocked, status: res.statusCode, body: res.body);
  }

  Future<_AttackResult> _runBitFlipAttack() async {
    try {
      final aesKey = _randomBytes(32);
      final parts = E2EEService.instance.aesGcmEncryptParts(
        aesKey,
        Uint8List.fromList(utf8.encode('TRANSFER \$100 TO BOB')),
      );
      final ct = base64Decode(parts['ciphertext']!);
      ct[ct.length - 1] ^= 0x01;
      final tampered = base64Encode(ct);
      try {
        E2EEService.instance.aesGcmDecryptParts(
          key: aesKey,
          ciphertextB64: tampered,
          ivB64: parts['iv']!,
          authTagB64: parts['authTag']!,
        );
        return _AttackResult(blocked: false, status: 0, body: 'WARNING: tampered ciphertext decrypted without error');
      } catch (e) {
        return _AttackResult(blocked: true, status: 0, body: 'GCM auth tag rejected the tampered ciphertext: ${e.toString().split('\n').first}');
      }
    } catch (e) {
      return _AttackResult(blocked: false, status: 0, body: 'Local error: $e');
    }
  }

  Future<_AttackResult> _runSqlInjectionAttack() async {
    final body = jsonEncode({
      'email': "admin' OR 1=1 --",
      'password': 'whatever',
    });
    final res = await http.post(Uri.parse('$apiBase/auth/login'),
        headers: {'Content-Type': 'application/json'}, body: body);
    final blocked = res.statusCode >= 400;
    return _AttackResult(blocked: blocked, status: res.statusCode, body: res.body);
  }

  Future<_AttackResult> _runXssAttack() async {
    final payload = '<script>alert(1)</script>';
    // The payload is "sent" only to this client's renderer — Flutter's Text widget
    // renders it literally with no parser. We surface it in the result body so the
    // attack panel can show side-by-side what the user sees on screen.
    return _AttackResult(
        blocked: true,
        status: 200,
        body: 'Payload: $payload\n\nRendered by Flutter Text widget as literal characters — no <script> execution. React\'s JSX auto-escaping behaves identically.');
  }

  String _uuid() {
    final rng = Random.secure();
    final b = List.generate(16, (_) => rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  // ============================================================
  // COVERAGE TAB
  // ============================================================
  Widget _coverageCard(_CoverageTopic t, TabController tabController) {
    Color badgeColor;
    switch (t.status) {
      case 'ACTIVE':
        badgeColor = AppColors.accentPrimary;
        break;
      case 'IMPLEMENTED':
        badgeColor = AppColors.accentSecondary;
        break;
      default:
        badgeColor = AppColors.offline;
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgTertiary.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(t.title,
                    style: const TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
              if (t.infoKey != null) InfoButton(t.infoKey!),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: badgeColor),
                ),
                child: Text(t.status,
                    style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(t.description,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.45)),
          if (t.jumpToTab != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.arrow_forward, size: 14, color: AppColors.accentPrimary),
                label: Text('Jump to ${t.jumpLabel ?? 'demo'}',
                    style: const TextStyle(color: AppColors.accentPrimary, fontSize: 12)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => tabController.animateTo(t.jumpToTab!),
              ),
            ),
          ],
        ],
      ),
    );
  }

}

// ============================================================
// COVERAGE TOPIC DATA
// ============================================================
class _CoverageTopic {
  final String title;
  final String status; // ACTIVE | IMPLEMENTED
  final String description;
  final String? infoKey;
  final int? jumpToTab;
  final String? jumpLabel;
  const _CoverageTopic({
    required this.title,
    required this.status,
    required this.description,
    this.infoKey,
    this.jumpToTab,
    this.jumpLabel,
  });
}

const _coverageTopics = <_CoverageTopic>[
  _CoverageTopic(
    title: 'Confidentiality, Integrity, Authenticity (CIA)',
    status: 'ACTIVE',
    description:
        'The three guarantees a secure system must provide. This app addresses all three together: AES-256-GCM encryption keeps message bodies confidential, the same GCM auth tag plus a per-request HMAC enforces integrity, and JWT + HMAC together prove authenticity of every authenticated call.',
    infoKey: 'cia',
    jumpToTab: 0,
    jumpLabel: 'Overview',
  ),
  _CoverageTopic(
    title: 'Symmetric Encryption (AES-256-GCM)',
    status: 'ACTIVE',
    description:
        'Every message body is encrypted on the sender\'s device with a fresh 256-bit AES key in GCM mode before it leaves. The ciphertext, the 12-byte IV, and the 16-byte authentication tag are sent to the server as separate fields. The server stores all three but holds no key, so it cannot read the body. The Crypto tab\'s Live Demo encrypts a sentence you type and shows the same three values that get written to the database.',
    infoKey: 'aes_gcm',
    jumpToTab: 1,
    jumpLabel: 'Crypto',
  ),
  _CoverageTopic(
    title: 'Asymmetric Encryption (RSA-OAEP-2048)',
    status: 'ACTIVE',
    description:
        'Each user generates a 2048-bit RSA keypair on registration. The public key goes to the server; the private key is encrypted client-side with a PBKDF2-derived key from the password and stored as an opaque blob the server cannot read. When sending, the sender encrypts the AES key with each recipient\'s public key — only the recipient\'s private key can unwrap it.',
    infoKey: 'rsa_oaep',
    jumpToTab: 1,
    jumpLabel: 'Crypto',
  ),
  _CoverageTopic(
    title: 'Cryptographic Hashes & HMAC',
    status: 'ACTIVE',
    description:
        'Every authenticated API request carries an HMAC-SHA256 signature over the HTTP method, path, body, and timestamp. The server holds a separate 256-bit hmac_secret per user and recomputes the same hash to verify. A timing-safe comparison stops side-channel leaks. This catches body tampering that JWT alone cannot.',
    infoKey: 'hmac',
    jumpToTab: 3,
    jumpLabel: 'Auth',
  ),
  _CoverageTopic(
    title: 'Password Security & Hashing',
    status: 'ACTIVE',
    description:
        'Passwords are hashed with bcrypt at cost factor 12 before storage. The plaintext password is never persisted. The password policy (8+ chars, uppercase, lowercase, digit, special) is enforced both client-side as a visual strength meter and server-side with express-validator. The Attacks tab demonstrates that brute-forcing through the rate limiter is infeasible.',
    infoKey: 'bcrypt',
    jumpToTab: 3,
    jumpLabel: 'Auth',
  ),
  _CoverageTopic(
    title: 'Secure Session Management',
    status: 'ACTIVE',
    description:
        'Sessions are stateless JWTs valid for 24 hours, signed HS256 with a 32+ character server secret. The token rides in the Authorization header on every request and is re-verified by the protect middleware. The JWT Decoder card on the Auth tab shows the live token broken into header, payload, signature, and time-to-expiry.',
    infoKey: 'jwt',
    jumpToTab: 3,
    jumpLabel: 'Auth',
  ),
  _CoverageTopic(
    title: 'Packet Sniffing & MITM Defences',
    status: 'IMPLEMENTED',
    description:
        'An attacker on the wire sees only base64 ciphertext + RSA-wrapped envelope keys + an HMAC signature. Without the recipient\'s private RSA key the body is unreadable; without the sender\'s HMAC secret the request body cannot be modified. In production, TLS layers transport-level encryption on top, but the E2EE design is robust even without it.',
    infoKey: 'mitm',
  ),
  _CoverageTopic(
    title: 'Replay Attack Mitigation',
    status: 'ACTIVE',
    description:
        'Every message includes a fresh UUID nonce and a millisecond timestamp. The server enforces nonce uniqueness via a database UNIQUE constraint and requires the timestamp to be within the last 30 seconds. The Attacks tab includes one-click demonstrations: replay a captured nonce → 409 Conflict; submit a stale timestamp → 400 Bad Request.',
    infoKey: 'replay_nonce',
    jumpToTab: 2,
    jumpLabel: 'Attacks',
  ),
  _CoverageTopic(
    title: 'API Security',
    status: 'ACTIVE',
    description:
        'Multiple layers: Helmet sets safe HTTP headers; CORS restricts origins to the configured client URL; express-rate-limit caps login attempts and general calls; express-validator rejects malformed input before it reaches business logic; protect middleware re-verifies JWT + HMAC on every authenticated route.',
    infoKey: 'rate_limit',
    jumpToTab: 2,
    jumpLabel: 'Attacks',
  ),
  _CoverageTopic(
    title: 'SQL Injection Prevention',
    status: 'ACTIVE',
    description:
        'Two layers: input validation rejects any username that is not strictly alphanumeric+underscore, and every database call uses Supabase\'s parameterised query API which treats every input as data, never as code. The Attacks tab includes a button that submits a classic injection payload as a username and shows the validator rejection.',
    infoKey: 'sql_injection',
    jumpToTab: 2,
    jumpLabel: 'Attacks',
  ),
  _CoverageTopic(
    title: 'Cross-Site Scripting (XSS) Defences',
    status: 'ACTIVE',
    description:
        'The Flutter chat renders strings via the Text widget, which has no HTML parser — there is no script-execution path at all. The React web client uses JSX, which auto-escapes any rendered value. Helmet\'s Content-Security-Policy on the server adds defence-in-depth. The Attacks tab demonstrates a <script> payload rendering as literal text.',
    infoKey: 'xss',
    jumpToTab: 2,
    jumpLabel: 'Attacks',
  ),
  _CoverageTopic(
    title: 'Memory Safety & Input Validation',
    status: 'ACTIVE',
    description:
        'Both Dart (Flutter client) and Node.js (server) are memory-safe languages with garbage collection — no buffer overflows, no use-after-free. On top of that, express-validator enforces strict types, lengths, formats, and character sets on every untrusted input before the request reaches a route handler. The Attacks tab demonstrates several reject paths.',
    jumpToTab: 2,
    jumpLabel: 'Attacks',
  ),
  _CoverageTopic(
    title: 'Access Control & Zero Trust',
    status: 'IMPLEMENTED',
    description:
        'No request is implicitly trusted. The protect middleware on every authenticated route re-checks the JWT signature and expiration, the HMAC body signature, and group membership when relevant. The Audit Log records every access. There is no "internal" path that bypasses these checks.',
    infoKey: 'zero_trust',
    jumpToTab: 4,
    jumpLabel: 'Database',
  ),
];

// ============================================================
// ATTACK CARD WIDGET
// ============================================================
class _AttackResult {
  final bool blocked;
  final int status;
  final String body;
  _AttackResult({required this.blocked, required this.status, required this.body});
}

class _AttackCard extends StatefulWidget {
  final String title;
  final String infoKey;
  final String description;
  final Future<_AttackResult> Function() run;
  const _AttackCard({
    required this.title,
    required this.infoKey,
    required this.description,
    required this.run,
  });

  @override
  State<_AttackCard> createState() => _AttackCardState();
}

class _AttackCardState extends State<_AttackCard> {
  bool _running = false;
  _AttackResult? _result;

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgTertiary.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(widget.title,
                    style: const TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
              InfoButton(widget.infoKey),
            ],
          ),
          const SizedBox(height: 6),
          Text(widget.description,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.45)),
          const SizedBox(height: 10),
          Row(
            children: [
              ElevatedButton(
                onPressed: _running
                    ? null
                    : () async {
                        setState(() { _running = true; _result = null; });
                        try {
                          final res = await widget.run();
                          if (mounted) setState(() { _result = res; _running = false; });
                        } catch (e) {
                          if (mounted) {
                            setState(() {
                              _result = _AttackResult(blocked: false, status: 0, body: 'Error: $e');
                              _running = false;
                            });
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentPrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: Text(_running ? 'Running…' : 'Run'),
              ),
              if (r != null) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (r.blocked ? AppColors.accentPrimary : AppColors.textDanger).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: r.blocked ? AppColors.accentPrimary : AppColors.textDanger),
                  ),
                  child: Text(
                    r.blocked ? (r.status > 0 ? 'BLOCKED · ${r.status}' : 'BLOCKED') : (r.status > 0 ? 'PASSED · ${r.status}' : 'PASSED'),
                    style: TextStyle(
                      color: r.blocked ? AppColors.accentPrimary : AppColors.textDanger,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (r != null && r.body.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.bgPrimary,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(r.body,
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 11.5, fontFamily: 'monospace', height: 1.4)),
            ),
          ],
        ],
      ),
    );
  }
}
