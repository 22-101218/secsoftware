import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/socket_service.dart';
import '../theme.dart';
import '../widgets/avatar_widget.dart';
import '../widgets/message_bubble.dart';
import '../widgets/typing_indicator.dart';

class GroupChatScreen extends StatefulWidget {
  final Map<String, dynamic> group;
  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _typingUsers = false;
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<String>? _typingSub, _stopTypingSub;
  Timer? _pollTimer;
  Timer? _typingTimer;

  String get _myId => AuthService.instance.user?['_id']?.toString() ?? '';
  String get _groupId => widget.group['_id']?.toString() ?? '';
  String get _groupName => widget.group['name']?.toString() ?? 'Group';

  @override
  void initState() {
    super.initState();
    SocketService.instance.joinGroup(_groupId);
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
    _msgSub = SocketService.instance.onMessage.listen((raw) {
      try {
        final receiverId = raw['receiver']?.toString();
        if (receiverId != _groupId || !mounted) return;
        final msg = raw['ciphertext'] != null
            ? AuthService.instance.decryptIncoming(raw)
            : raw;
        setState(() => _messages.add(msg));
        _scrollToBottom();
      } catch (e) {
        // ignore: avoid_print
        print('[group_chat] incoming msg error: $e');
      }
    });

    // Listen for group typing indicators
    _typingSub = SocketService.instance.onTyping.listen((id) {
      if (mounted) setState(() => _typingUsers = true);
    });
    _stopTypingSub = SocketService.instance.onStopTyping.listen((id) {
      if (mounted) setState(() => _typingUsers = false);
    });
  }

  Future<void> _refresh() async {
    try {
      final msgs = await AuthService.instance.getGroupMessages(_groupId);
      if (!mounted) return;
      // Merge by _id so a transient poll never wipes the screen
      final byId = <String, Map<String, dynamic>>{};
      for (final m in _messages) {
        final id = m['_id']?.toString();
        if (id != null) byId[id] = m;
      }
      for (final m in msgs) {
        final id = m['_id']?.toString();
        if (id != null) byId[id] = m;
      }
      // Drop optimistic placeholders whose real counterpart arrived
      final realServerIds = msgs.map((m) => m['_id']?.toString()).whereType<String>().toSet();
      byId.removeWhere((k, v) {
        if (!k.startsWith('opt_')) return false;
        final content = v['content']?.toString();
        return content != null &&
            msgs.any((m) => m['content']?.toString() == content && realServerIds.contains(m['_id']?.toString()));
      });
      final merged = byId.values.toList()
        ..sort((a, b) => (a['createdAt']?.toString() ?? '').compareTo(b['createdAt']?.toString() ?? ''));
      setState(() => _messages = merged);
    } catch (_) {/* silent */}
  }

  Future<void> _load() async {
    List<Map<String, dynamic>> msgs = const [];
    try {
      msgs = await AuthService.instance.getGroupMessages(_groupId);
    } catch (e) {
      // ignore: avoid_print
      print('[group_chat] _load error: $e');
    }
    if (!mounted) return;
    setState(() {
      _messages = msgs;
      _loading = false;
    });
    _scrollToBottom();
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

  void _onTyping() {
    SocketService.instance.startTyping('', groupId: _groupId);
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      SocketService.instance.stopTyping('', groupId: _groupId);
    });
  }

  Future<void> _send() async {
    final content = _inputCtrl.text.trim();
    if (content.isEmpty) return;
    _inputCtrl.clear();

    // Cancel any pending typing timeout
    _typingTimer?.cancel();
    _typingTimer = null;

    // Emit stop-typing immediately
    SocketService.instance.stopTyping('', groupId: _groupId);

    final optimistic = {
      '_id': 'opt_${DateTime.now().millisecondsSinceEpoch}',
      'sender': {'_id': _myId},
      'receiver': _groupId,
      'content': content,
      'isGroup': true,
      'read': false,
      'createdAt': DateTime.now().toIso8601String(),
    };
    setState(() => _messages.add(optimistic));
    _scrollToBottom();

    try {
      final result = await AuthService.instance.sendGroupMessage(_groupId, content);
      // Relay encrypted envelope through socket — server cannot read it
      final msg = result['message'] as Map<String, dynamic>?;
      if (msg != null) {
        SocketService.instance.sendMessage({
          'receiver': _groupId,
          'sender': _myId,
          'isGroup': true,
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
    _pollTimer?.cancel();
    _typingTimer?.cancel();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final memberCount = (widget.group['members'] as List?)?.length ?? 0;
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
              name: _groupName,
              colorHex: widget.group['avatarColor']?.toString(),
              radius: 18,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _groupName,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$memberCount members',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ],
        ),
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
                    itemCount: _messages.length + (_typingUsers ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == _messages.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: TypingIndicator(),
                        );
                      }
                      // Defensive: a malformed entry must never crash the whole chat
                      try {
                        return MessageBubble(
                          message: _messages[i],
                          isMine: _isMine(_messages[i]),
                          isGroup: true,
                        );
                      } catch (_) {
                        return const SizedBox.shrink();
                      }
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
                maxLines: null,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Message $_groupName...',
                  hintStyle: const TextStyle(color: AppColors.textMuted),
                  filled: true,
                  fillColor: AppColors.bgTertiary,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => _onTyping(),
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
                child:
                    const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
