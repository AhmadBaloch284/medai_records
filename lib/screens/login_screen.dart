import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../database/db_helper.dart';
import '../theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();

  bool _isLogin = true;
  String _role = 'Patient';
  String? _specialty;
  bool _hidePass = true;
  bool _hideConfirm = true;
  bool _remember = false;
  bool _loading = false;

  static const _specialties = [
    'Cardiologist',
    'Endocrinologist',
    'General Physician',
    'Neurologist',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _ageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);

    final email = _emailCtrl.text.trim().toLowerCase();
    final db = DbHelper.instance;

    void fail(String msg) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.error, content: Text(msg)),
      );
    }

    try {
      Map<String, Object?> user;
      if (_isLogin) {
        final saved = await db.getUserByEmail(email);
        if (saved == null) {
          fail('Wrong email or password. Please try again.');
          return;
        }
        if (saved['password'] != DbHelper.hash(_passCtrl.text)) {
          fail('Wrong email or password. Please try again.');
          return;
        }
        if (saved['role'] != _role) {
          fail('This account is registered as a ${saved['role']}. '
              'Please select the correct role.');
          return;
        }
        user = saved;
      } else {
        if (await db.getUserByEmail(email) != null) {
          fail('This email is already registered. Please log in.');
          return;
        }
        final id = await db.insertUser(
          name: _nameCtrl.text,
          email: email,
          password: _passCtrl.text,
          role: _role,
          age: int.tryParse(_ageCtrl.text.trim()),
          specialty: _specialty,
        );
        user = {
          'id': id,
          'name': _nameCtrl.text.trim(),
          'age': int.tryParse(_ageCtrl.text.trim()),
          'role': _role,
        };
      }

      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.primary,
          content: Text(_isLogin
              ? 'Welcome back, ${user['name']}!'
              : 'Account created successfully!'),
        ),
      );
      Navigator.pushReplacementNamed(
        context,
        '/home',
        arguments: {
          'id': user['id'],
          'role': user['role'],
          'name': user['name'],
          'age': (user['age'] ?? '').toString(),
        },
      );
    } catch (e) {
      fail('Something went wrong. Please try again.');
    }
  }

  void _toggleMode() {
    setState(() {
      _isLogin = !_isLogin;
      _formKey.currentState?.reset();
    });
  }

  void _forgotPassword() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Password'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Enter your email',
            prefixIcon: Icon(LucideIcons.mail),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Password reset link sent to your email'),
                ),
              );
            },
            child: const Text('Send Link'),
          ),
        ],
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppColors.primary),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            // ---------- Header ----------
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 70, 24, 36),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primaryDark, AppColors.primary],
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(36),
                  bottomRight: Radius.circular(36),
                ),
              ),
              child: Column(
                children: [
                  const Icon(LucideIcons.shieldPlus,
                      size: 56, color: Colors.white),
                  const SizedBox(height: 12),
                  Text(
                    _isLogin ? 'Welcome Back' : 'Create Account',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isLogin
                        ? 'Log in to access your medical records'
                        : 'Sign up to manage your medical records',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),

            // ---------- Form ----------
            Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('I am a',
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textDark)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                            child: _roleTile('Patient', LucideIcons.user)),
                        const SizedBox(width: 12),
                        Expanded(
                            child: _roleTile(
                                'Doctor', LucideIcons.stethoscope)),
                      ],
                    ),
                    const SizedBox(height: 20),

                    if (!_isLogin) ...[
                      TextFormField(
                        controller: _nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration:
                            _decoration('Full Name', LucideIcons.user),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Please enter your name';
                          }
                          if (v.trim().length < 3) {
                            return 'Name must be at least 3 characters';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    TextFormField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: _decoration('Email', LucideIcons.mail),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Please enter your email';
                        }
                        final ok = RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\.\-]+$')
                            .hasMatch(v.trim());
                        return ok ? null : 'Enter a valid email address';
                      },
                    ),
                    const SizedBox(height: 16),

                    if (!_isLogin && _role == 'Patient') ...[
                      TextFormField(
                        controller: _ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            _decoration('Age', LucideIcons.cake),
                        validator: (v) {
                          final age = int.tryParse(v ?? '');
                          if (age == null) return 'Please enter your age';
                          if (age < 1 || age > 120) {
                            return 'Enter a valid age (1-120)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (!_isLogin && _role == 'Doctor') ...[
                      DropdownButtonFormField<String>(
                        value: _specialty,
                        decoration: _decoration(
                            'Specialty', LucideIcons.stethoscope),
                        items: _specialties
                            .map((s) =>
                                DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setState(() => _specialty = v),
                        validator: (v) =>
                            v == null ? 'Please select your specialty' : null,
                      ),
                      const SizedBox(height: 16),
                    ],

                    TextFormField(
                      controller: _passCtrl,
                      obscureText: _hidePass,
                      decoration: _decoration(
                        'Password',
                        LucideIcons.lock,
                        suffix: IconButton(
                          icon: Icon(_hidePass
                              ? LucideIcons.eyeOff
                              : LucideIcons.eye),
                          onPressed: () =>
                              setState(() => _hidePass = !_hidePass),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Please enter your password';
                        }
                        if (v.length < 6) {
                          return 'Password must be at least 6 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    if (!_isLogin) ...[
                      TextFormField(
                        controller: _confirmCtrl,
                        obscureText: _hideConfirm,
                        decoration: _decoration(
                          'Confirm Password',
                          LucideIcons.lockKeyhole,
                          suffix: IconButton(
                            icon: Icon(_hideConfirm
                                ? LucideIcons.eyeOff
                                : LucideIcons.eye),
                            onPressed: () => setState(
                                () => _hideConfirm = !_hideConfirm),
                          ),
                        ),
                        validator: (v) => v != _passCtrl.text
                            ? 'Passwords do not match'
                            : null,
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_isLogin)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Checkbox(
                                value: _remember,
                                activeColor: AppColors.primary,
                                onChanged: (v) =>
                                    setState(() => _remember = v ?? false),
                              ),
                              const Text('Remember me'),
                            ],
                          ),
                          TextButton(
                            onPressed: _forgotPassword,
                            child: const Text('Forgot Password?'),
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),

                    ElevatedButton(
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.5, color: Colors.white),
                            )
                          : Text(_isLogin ? 'Login' : 'Sign Up'),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(_isLogin
                            ? "Don't have an account?"
                            : 'Already have an account?'),
                        TextButton(
                          onPressed: _toggleMode,
                          child: Text(_isLogin ? 'Sign Up' : 'Login'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roleTile(String role, IconData icon) {
    final selected = _role == role;
    return GestureDetector(
      onTap: () => setState(() => _role = role),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.grey.shade300,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                color: selected ? Colors.white : AppColors.textGrey),
            const SizedBox(height: 4),
            Text(
              role,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppColors.textGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
