import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import '../widgets/avatar_widget.dart';
import 'chat_screen.dart';

class UsersScreen extends StatefulWidget {
  final List<String> onlineUsers;
  const UsersScreen({super.key, required this.onlineUsers});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<Map<String, dynamic>> _all = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _loading = true;
  final _searchCtrl = TextEditingController();
  Timer? _autoRefresh;

  @override
  void initState() {
    super.initState();
    _load();
    _searchCtrl.addListener(_filter);
    // Refresh user list every 5 seconds so new signups appear without a manual pull-to-refresh
    _autoRefresh = Timer.periodic(const Duration(seconds: 5), (_) => _silentRefresh());
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final users = await AuthService.instance.getUsers();
    if (mounted) {
      setState(() {
        _all = users;
        _filtered = _applyFilter(users);
        _loading = false;
      });
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final users = await AuthService.instance.getUsers();
      if (!mounted) return;
      setState(() {
        _all = users;
        _filtered = _applyFilter(users);
      });
    } catch (_) {/* silent */}
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> src) {
    final q = _searchCtrl.text.toLowerCase();
    if (q.isEmpty) return src;
    return src.where((u) {
      return (u['username']?.toString().toLowerCase().contains(q) ?? false) ||
          (u['email']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();
  }

  void _filter() {
    final q = _searchCtrl.text.toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? _all
          : _all.where((u) {
              return (u['username']?.toString().toLowerCase().contains(q) ??
                      false) ||
                  (u['email']?.toString().toLowerCase().contains(q) ?? false);
            }).toList();
    });
  }

  bool _isOnline(Map<String, dynamic> user) =>
      widget.onlineUsers.contains(user['_id']?.toString());

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppColors.bgSecondary,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: TextField(
            controller: _searchCtrl,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Search people...',
              hintStyle: const TextStyle(color: AppColors.textMuted),
              prefixIcon:
                  const Icon(Icons.search, color: AppColors.textMuted, size: 20),
              filled: true,
              fillColor: AppColors.bgTertiary,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(
                      color: AppColors.accentPrimary))
              : _filtered.isEmpty
                  ? const Center(
                      child: Text('No users found',
                          style: TextStyle(color: AppColors.textMuted)),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: AppColors.accentPrimary,
                      child: ListView.builder(
                        itemCount: _filtered.length,
                        itemBuilder: (_, i) {
                          final user = _filtered[i];
                          final online = _isOnline(user);
                          final name = user['username']?.toString() ?? '?';
                          return Column(
                            children: [
                              ListTile(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      peer: user,
                                      isOnline: online,
                                    ),
                                  ),
                                ),
                                leading: AvatarWidget(
                                  name: name,
                                  colorHex: user['avatarColor']?.toString(),
                                  showStatus: true,
                                  isOnline: online,
                                ),
                                title: Text(
                                  name,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                                subtitle: Text(
                                  online ? 'Online' : 'Offline',
                                  style: TextStyle(
                                    color: online
                                        ? AppColors.online
                                        : AppColors.textMuted,
                                    fontSize: 12.5,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 4),
                              ),
                              const Divider(
                                  height: 1,
                                  color: AppColors.borderColor,
                                  indent: 72),
                            ],
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
