import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/socket_service.dart';
import '../theme.dart';
import '../widgets/avatar_widget.dart';
import 'group_chat_screen.dart';

class GroupsScreen extends StatefulWidget {
  final List<String> onlineUsers;
  const GroupsScreen({super.key, required this.onlineUsers});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<Map<String, dynamic>> _groups = [];
  bool _loading = true;
  Timer? _autoRefresh;

  @override
  void initState() {
    super.initState();
    _load();
    _autoRefresh = Timer.periodic(const Duration(seconds: 5), (_) => _silentRefresh());
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final groups = await AuthService.instance.getGroups();
    if (mounted) {
      setState(() {
        _groups = groups;
        _loading = false;
      });
    }
  }

  Future<void> _silentRefresh() async {
    try {
      final groups = await AuthService.instance.getGroups();
      if (!mounted) return;
      setState(() => _groups = groups);
    } catch (_) {/* silent */}
  }

  Future<void> _showCreateDialog() async {
    final nameCtrl = TextEditingController();
    List<Map<String, dynamic>> allUsers = [];
    final Set<String> selected = {};
    bool loadingUsers = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) {
          if (loadingUsers) {
            AuthService.instance.getUsers().then((users) {
              setSt(() {
                allUsers = users;
                loadingUsers = false;
              });
            });
          }
          return AlertDialog(
            backgroundColor: AppColors.bgSecondary,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text(
              'New Group',
              style: TextStyle(
                  color: AppColors.textPrimary, fontWeight: FontWeight.w700),
            ),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Group name',
                      labelStyle: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 13),
                      filled: true,
                      fillColor: AppColors.bgPrimary,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: AppColors.borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: AppColors.borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: AppColors.accentPrimary),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'ADD MEMBERS',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (loadingUsers)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(
                            color: AppColors.accentPrimary),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 200),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: allUsers.length,
                        itemBuilder: (_, i) {
                          final u = allUsers[i];
                          final id = u['_id']?.toString() ?? '';
                          return CheckboxListTile(
                            value: selected.contains(id),
                            onChanged: (v) => setSt(() =>
                                v! ? selected.add(id) : selected.remove(id)),
                            title: Text(
                              u['username']?.toString() ?? '',
                              style: const TextStyle(
                                  color: AppColors.textPrimary, fontSize: 14),
                            ),
                            activeColor: AppColors.accentPrimary,
                            checkColor: Colors.white,
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
              ElevatedButton(
                onPressed: selected.isEmpty
                    ? null
                    : () async {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) return;
                        Navigator.pop(ctx);
                        await AuthService.instance
                            .createGroup(name, selected.toList());
                        _load();
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentPrimary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      AppColors.accentPrimary.withValues(alpha: 0.4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Create'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateDialog,
        backgroundColor: AppColors.accentPrimary,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _loading
          ? const Center(
              child:
                  CircularProgressIndicator(color: AppColors.accentPrimary))
          : _groups.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.group_add_outlined,
                          color: AppColors.textMuted, size: 52),
                      const SizedBox(height: 12),
                      const Text('No groups yet',
                          style: TextStyle(color: AppColors.textMuted)),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _showCreateDialog,
                        child: const Text('Create one',
                            style:
                                TextStyle(color: AppColors.accentPrimary)),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.accentPrimary,
                  child: ListView.builder(
                    itemCount: _groups.length,
                    itemBuilder: (_, i) {
                      final group = _groups[i];
                      final name = group['name']?.toString() ?? 'Group';
                      final members =
                          (group['members'] as List?)?.length ?? 0;
                      return Column(
                        children: [
                          ListTile(
                            onTap: () {
                              SocketService.instance.joinGroup(
                                  group['_id']?.toString() ?? '');
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      GroupChatScreen(group: group),
                                ),
                              ).then((_) => _load());
                            },
                            leading: AvatarWidget(
                              name: name,
                              colorHex: group['avatarColor']?.toString(),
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
                              '$members members',
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 12.5),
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
    );
  }
}
