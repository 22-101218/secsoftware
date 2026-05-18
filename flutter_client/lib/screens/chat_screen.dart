import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/socket_service.dart';
import '../theme.dart';
import '../widgets/avatar_widget.dart';
import '../widgets/message_bubble.dart';
import '../widgets/typing_indicator.dart';

class ChatScreen extends StatefulWidget {
  final Map<String, dynamic> peer;
  final bool isOnline;
  const ChatScreen({super.key, required this.peer, this.isOnline = false});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _peerTyping = false;
  bool _iTyping = false;
  bool _peerOnline = false;
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<String>? _typingSub, _stopTypingSub, _readSub;
  StreamSubscription<List<String>>? _onlineSub;
  Timer? _pollTimer;
  Timer? _typingTimer;

  String get _myId => AuthService.instance.user?['_id']?.toString() ?? '';
  String get _peerId => widget.peer['_id']?.toString() ?? '';
  String get _peerName => widget.peer['username']?.toString() ?? '?';

  @override
  void initState() {
    super.initState();
    _peerOnline = _peerOnline;
    _load();
    _listenSockets();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  Future<void> _refresh() async {
    try {
      final msgs = await AuthService.instance.getMessages(_peerId);
      if (!mounted) return;
      // Merge by _id so optimistic / locally-added messages aren't wiped
      // when a transient poll returns fewer rows than expected.
      final byId = <String, Map<String, dynamic>>{};
      for (final m in _messages) {
        final id = m['_id']?.toString();
        if (id != null) byId[id] = m;
      }
      for (final m in msgs) {
        final id = m['_id']?.toString();
        if (id != null) byId[id] = m; // server copy wins for real rows
      }
      // Drop optimistic placeholders whose real version arrived
      final realIds = msgs.map((m) => m['_id']?.toString()).whereType<String>().toSet();
      byId.removeWhere((k, v) => k.startsWith('opt_') && _hasRealCounterpart(v, realIds, msgs));
      final merged = byId.values.toList()
        ..sort((a, b) => (a['createdAt']?.toString() ?? '').compareTo(b['createdAt']?.toString() ?? ''));
      setState(() => _messages = merged);
    } catch (_) {/* silent — don't wipe chat on transient errors */}
  }

  bool _hasRealCounterpart(Map<String, dynamic> opt, Set<String> realIds, List<Map<String, dynamic>> server) {
    // Heuristic: an optimistic msg has a real counterpart if any server msg
    // has the same sender + content + createdAt within a few seconds.
    final optContent = opt['content']?.toString();
    final optTs = DateTime.tryParse(opt['createdAt']?.toString() ?? '');
    if (optContent == null || optTs == null) return false;
    for (final r in server) {
      if (r['content']?.toString() == optContent) {
        final rTs = DateTime.tryParse(r['createdAt']?.toString() ?? '');
        if (rTs != null && rTs.difference(optTs).inSeconds.abs() < 10) return true;
      }
    }
    return false;
  }

  Future<void> _load() async {
    final msgs = await AuthService.instance.getMessages(_peerId);
    if (!mounted) return;
    setState(() {
      _messages = msgs;
      _loading = false;
    });
    _scrollToBottom();
    SocketService.instance.markRead(_peerId);
  }

  void _listenSockets() {
    _msgSub = SocketService.instance.onMessage.listen((raw) {
      final s = raw['sender'];
      final senderId = s is Map ? s['_id']?.toString() : s?.toString();
      final receiverId = raw['receiver']?.toString();
      final isForThisChat =
          (senderId == _peerId && (receiverId == _myId || receiverId == null)) ||
          (senderId == _myId && receiverId == _peerId);
      if (isForThisChat && mounted) {
        // Decrypt the E2EE envelope before showing
        final msg = raw['ciphertext'] != null
            ? AuthService.instance.decryptIncoming(raw)
            : raw;
        setState(() => _messages.add(msg));
        _scrollToBottom();
        if (senderId == _peerId) SocketService.instance.markRead(_peerId);
      }
    });

    _typingSub = SocketService.instance.onTyping.listen((id) {
      // Only show indicator if it's the PEER typing — never our own user id
      if (id == _peerId && id != _myId && mounted) {
        setState(() => _peerTyping = true);
      }
    });

    _stopTypingSub = SocketService.instance.onStopTyping.listen((id) {
      if (id == _peerId && id != _myId && mounted) {
        setState(() => _peerTyping = false);
      }
    });

    _readSub = SocketService.instance.onRead.listen((byId) {
      if (byId == _peerId && mounted) {
        setState(() {
          for (final msg in _messages) {
            final s = msg['sender'];
            final sid = s is Map ? s['_id']?.toString() : s?.toString();
            if (sid == _myId) msg['read'] = true;
          }
        });
      }
    });

    _onlineSub = SocketService.instance.onOnlineUsers.listen((ids) {
      if (mounted) setState(() => _peerOnline = ids.contains(_peerId));
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onTypingChanged(String _) {
    if (!_iTyping) {
      setState(() => _iTyping = true);
      SocketService.instance.startTyping(_peerId);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _iTyping = false);
      SocketService.instance.stopTyping(_peerId);
    });
  }

  Future<void> _send() async {
    final content = _inputCtrl.text.trim();
    if (content.isEmpty) return;
    _inputCtrl.clear();
    _typingTimer?.cancel();
    if (_iTyping) {
      setState(() => _iTyping = false);
      SocketService.instance.stopTyping(_peerId);
    }

    final optimistic = {
      '_id': 'opt_${DateTime.now().millisecondsSinceEpoch}',
      'sender': {'_id': _myId},
      'receiver': _peerId,
      'content': content,
      'read': false,
      'createdAt': DateTime.now().toIso8601String(),
    };
    setState(() => _messages.add(optimistic));
    _scrollToBottom();

    try {
      final result = await AuthService.instance.sendMessage(_peerId, content);
      // Relay the ENCRYPTED envelope via socket — no plaintext crosses the wire.
      final msg = result['message'] as Map<String, dynamic>?;
      if (msg != null) {
        SocketService.instance.sendMessage({
          'receiver': _peerId,
          'sender': _myId,
          'isGroup': false,
          'ciphertext': msg['ciphertext'],
          'iv': msg['iv'],
          'authTag': msg['authTag'],
          'encryptedKeys': msg['encryptedKeys'],
          '_id': msg['_id'],
          'createdAt': msg['createdAt'],
        });
      }
    } catch (_) {}
  }

  bool _isMine(Map<String, dynamic> msg) {
    try {
      final s = msg['sender'];
      final sid = s is Map ? s['_id']?.toString() : s?.toString();
      return sid == _myId;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _typingSub?.cancel();
    _stopTypingSub?.cancel();
    _readSub?.cancel();
    _onlineSub?.cancel();
    _pollTimer?.cancel();
    _typingTimer?.cancel();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(
        backgroundColor: AppColors.bgSecondary,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            AvatarWidget(
              name: _peerName,
              colorHex: widget.peer['avatarColor']?.toString(),
              radius: 18,
              showStatus: true,
              isOnline: _peerOnline,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _peerName,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _peerTyping
                      ? 'typing...'
                      : _peerOnline
                          ? 'Online'
                          : 'Offline',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: _peerTyping
                        ? AppColors.accentSecondary
                        : _peerOnline
                            ? AppColors.online
                            : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.accentPrimary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: AppColors.accentPrimary.withValues(alpha: 0.2)),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock, size: 11, color: AppColors.accentPrimary),
                SizedBox(width: 4),
                Text(
                  'E2EE',
                  style: TextStyle(
                    color: AppColors.accentPrimary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                        color: AppColors.accentPrimary))
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    itemCount: _messages.length + (_peerTyping ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (_peerTyping && i == _messages.length) {
                        return const TypingIndicator();
                      }
                      return MessageBubble(
                        message: _messages[i],
                        isMine: _isMine(_messages[i]),
                      );
                    },
                  ),
          ),
          _inputBar(),
        ],
      ),
    );
  }

  Widget _inputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: AppColors.bgSecondary,
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inputCtrl,
                onChanged: _onTypingChanged,
                maxLines: null,
                maxLength: 5000,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Type a message...',
                  hintStyle: const TextStyle(color: AppColors.textMuted),
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.bgTertiary,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _send,
              child: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.accentPrimary, AppColors.accentSecondary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
