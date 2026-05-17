import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/socket_service.dart';
import '../theme.dart';
import 'users_screen.dart';
import 'groups_screen.dart';
import 'security_screen.dart';

class HomeShell extends StatefulWidget {
  final VoidCallback onLogout;
  const HomeShell({super.key, required this.onLogout});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  List<String> _onlineUsers = [];
  StreamSubscription<List<String>>? _onlineSub;

  @override
  void initState() {
    super.initState();
    // Subscribe FIRST so we don't miss the initial broadcast
    _onlineSub = SocketService.instance.onOnlineUsers.listen((ids) {
      if (mounted) setState(() => _onlineUsers = ids);
    });
    // Seed with whatever the socket already knows (handles re-entry into HomeShell)
    _onlineUsers = SocketService.instance.currentOnlineUsers;
    final token = AuthService.instance.token;
    if (token != null) SocketService.instance.connect(token);
  }

  @override
  void dispose() {
    _onlineSub?.cancel();
    super.dispose();
  }

  Future<void> _logout() async {
    SocketService.instance.disconnect();
    await AuthService.instance.logout();
    widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final username = AuthService.instance.user?['username']?.toString() ?? '';

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: AppBar(
        backgroundColor: AppColors.bgSecondary,
        elevation: 0,
        title: ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [AppColors.accentPrimary, AppColors.accentSecondary],
          ).createShader(bounds),
          child: const Text(
            '🔒 SecureChat',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: Colors.white,
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              children: [
                Text(username,
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: _logout,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textDanger,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    side: const BorderSide(color: AppColors.borderColor),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6)),
                  ),
                  child: const Text('Logout',
                      style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          UsersScreen(onlineUsers: _onlineUsers),
          GroupsScreen(onlineUsers: _onlineUsers),
          const SecurityScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.bgSecondary,
        indicatorColor: AppColors.accentPrimary.withValues(alpha: 0.2),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.people_outline, color: AppColors.textMuted),
            selectedIcon: Icon(Icons.people, color: AppColors.accentPrimary),
            label: 'People',
          ),
          NavigationDestination(
            icon: Icon(Icons.group_outlined, color: AppColors.textMuted),
            selectedIcon: Icon(Icons.group, color: AppColors.accentPrimary),
            label: 'Groups',
          ),
          NavigationDestination(
            icon: Icon(Icons.shield_outlined, color: AppColors.textMuted),
            selectedIcon: Icon(Icons.shield, color: AppColors.accentPrimary),
            label: 'Security',
          ),
        ],
      ),
    );
  }
}
