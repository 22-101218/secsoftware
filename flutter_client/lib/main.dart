import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'services/auth_service.dart';
import 'services/socket_service.dart';
import 'theme.dart';
import 'screens/login_screen.dart';
import 'screens/home_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  await AuthService.instance.load();
  runApp(const SecureChatApp());
}

class SecureChatApp extends StatelessWidget {
  const SecureChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SecureChat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.bgPrimary,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.accentPrimary,
          secondary: AppColors.accentSecondary,
          surface: AppColors.bgSecondary,
        ),
        dividerColor: AppColors.borderColor,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.bgSecondary,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
        ),
        listTileTheme: const ListTileThemeData(
          tileColor: Colors.transparent,
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: AppColors.bgSecondary,
          labelTextStyle: WidgetStatePropertyAll(
            TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ),
      ),
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _authed = false;

  @override
  void initState() {
    super.initState();
    _authed = AuthService.instance.token != null;
  }

  void _onLogin() => setState(() => _authed = true);

  Future<void> _onLogout() async {
    SocketService.instance.disconnect();
    await AuthService.instance.logout();
    setState(() => _authed = false);
  }

  @override
  Widget build(BuildContext context) {
    return _authed
        ? HomeShell(onLogout: _onLogout)
        : LoginScreen(onSuccess: _onLogin);
  }
}
