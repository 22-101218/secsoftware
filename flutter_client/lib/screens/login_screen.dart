import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onSuccess;
  const LoginScreen({super.key, required this.onSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  bool _submitting = false;
  bool _registerMode = false;
  bool _obscurePass = true;
  String? _error;
  int _strength = 0;

  static const _rules = [
    (r'.{8,}', '8+ characters'),
    (r'[A-Z]', 'Uppercase letter'),
    (r'[a-z]', 'Lowercase letter'),
    (r'[0-9]', 'Number'),
    (r'[^A-Za-z0-9]', 'Special character'),
  ];

  void _onPasswordChanged(String val) {
    setState(() {
      _strength = _rules.where((r) => RegExp(r.$1).hasMatch(val)).length;
    });
  }

  Color get _strengthColor {
    if (_strength <= 1) return AppColors.textDanger;
    if (_strength == 2) return const Color(0xFFf97316);
    if (_strength == 3) return const Color(0xFFeab308);
    if (_strength == 4) return const Color(0xFF84cc16);
    return AppColors.accentPrimary;
  }

  String get _strengthLabel {
    const labels = ['Very Weak', 'Weak', 'Fair', 'Good', 'Strong'];
    return _strength == 0 ? '' : labels[_strength - 1];
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_registerMode) {
        await AuthService.instance.register(
          _usernameCtrl.text.trim(),
          _emailCtrl.text.trim(),
          _passCtrl.text,
        );
      } else {
        await AuthService.instance.login(
          _emailCtrl.text.trim(),
          _passCtrl.text,
        );
      }
      widget.onSuccess();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: AppColors.bgSecondary,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 30,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: AppColors.accentPrimary.withValues(alpha: 0.08),
                    blurRadius: 60,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Logo icon
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.accentPrimary, AppColors.accentSecondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.accentPrimary.withValues(alpha: 0.3),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.lock_outline, color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 16),
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [AppColors.accentPrimary, AppColors.accentSecondary],
                    ).createShader(bounds),
                    child: Text(
                      _registerMode ? 'Create Account' : 'Welcome Back',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _registerMode ? 'Join SecureChat today' : 'Sign in to continue',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                  ),
                  const SizedBox(height: 32),

                  // Username (register only)
                  if (_registerMode) ...[
                    _field('Username', _usernameCtrl, Icons.person_outline),
                    const SizedBox(height: 16),
                  ],

                  _field('Email', _emailCtrl, Icons.email_outlined,
                      type: TextInputType.emailAddress),
                  const SizedBox(height: 16),
                  _passwordField(),

                  // Password strength (register only)
                  if (_registerMode && _passCtrl.text.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _strengthMeter(),
                  ],

                  // Error box
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: AppColors.textDanger.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.textDanger.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: AppColors.textDanger, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                  color: AppColors.textDanger, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // Submit button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.accentPrimary, AppColors.accentSecondary],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: TextButton(
                        onPressed: _submitting ? null : _submit,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                _registerMode ? 'Create Account' : 'Sign In',
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w600),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: () => setState(() {
                      _registerMode = !_registerMode;
                      _error = null;
                      _strength = 0;
                    }),
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 14),
                        children: [
                          TextSpan(
                            text: _registerMode
                                ? 'Already have an account? '
                                : 'New here? ',
                          ),
                          TextSpan(
                            text: _registerMode ? 'Sign In' : 'Create an account',
                            style: const TextStyle(
                              color: AppColors.accentPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, IconData icon,
      {TextInputType type = TextInputType.text}) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      autocorrect: false,
      style: const TextStyle(color: AppColors.textPrimary),
      decoration: _inputDeco(label, icon),
    );
  }

  Widget _passwordField() {
    return TextField(
      controller: _passCtrl,
      obscureText: _obscurePass,
      onChanged: _onPasswordChanged,
      style: const TextStyle(color: AppColors.textPrimary),
      decoration: _inputDeco('Password', Icons.lock_outline).copyWith(
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: AppColors.textMuted,
            size: 20,
          ),
          onPressed: () => setState(() => _obscurePass = !_obscurePass),
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String label, IconData icon) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide(color: AppColors.borderColor),
    );
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
      prefixIcon: Icon(icon, color: AppColors.textMuted, size: 20),
      filled: true,
      fillColor: AppColors.bgPrimary,
      border: border,
      enabledBorder: border,
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: AppColors.accentPrimary, width: 1.5),
      ),
    );
  }

  Widget _strengthMeter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: _strength / 5,
                  backgroundColor: AppColors.bgPrimary,
                  valueColor: AlwaysStoppedAnimation(_strengthColor),
                  minHeight: 5,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _strengthLabel,
              style: TextStyle(
                  color: _strengthColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ..._rules.map((rule) {
          final passed = RegExp(rule.$1).hasMatch(_passCtrl.text);
          return Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: [
                Icon(
                  passed ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 13,
                  color: passed ? AppColors.accentPrimary : AppColors.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  rule.$2,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: passed ? AppColors.accentPrimary : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
