import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/app_user.dart';
import '../repositories/auth_repository.dart';
import '../repositories/reading_repository.dart';
import '../repositories/report_repository.dart';
import '../theme/app_theme.dart';
import '../utils/ai_settings.dart';
import '../utils/data_export.dart';
import '../utils/network_errors.dart';
import '../utils/validators.dart';

const _specialties = [
  'Cardiologist',
  'Endocrinologist',
  'General Physician',
  'Neurologist',
];

/// Profile tab: view/edit details, change password, logout.
class ProfileScreen extends StatefulWidget {
  final String userId;
  final VoidCallback onLogout;
  final void Function(String name, String age) onUpdated;

  const ProfileScreen({
    super.key,
    required this.userId,
    required this.onLogout,
    required this.onUpdated,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  AppUser? _user;
  bool _exporting = false;
  bool _deleting = false;
  bool _useOnlineAi = AiSettings.defaultOnlineEnabled;

  @override
  void initState() {
    super.initState();
    _load();
    _loadAiSetting();
  }

  Future<void> _loadAiSetting() async {
    final enabled = await AiSettings.isOnlineClassificationEnabled();
    if (!mounted) return;
    setState(() => _useOnlineAi = enabled);
  }

  Future<void> _toggleOnlineAi(bool value) async {
    setState(() => _useOnlineAi = value);
    await AiSettings.setOnlineClassificationEnabled(value);
  }

  Future<void> _load() async {
    try {
      final u = await context.read<AuthRepository>().getUserById(widget.userId);
      if (!mounted) return;
      setState(() => _user = u);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not load profile.'),
          ),
        ),
      );
    }
  }

  Future<void> _exportData() async {
    final u = _user;
    if (u == null || _exporting) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final count = await exportUserDataZip(
        user: u,
        reportRepo: context.read<ReportRepository>(),
        readingRepo: context.read<ReadingRepository>(),
      );
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppColors.primary,
          content: Text('Exported backup with $count PDF report(s).'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Export failed. Please try again.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account and data?'),
        content: const Text(
          'This permanently deletes your profile, all uploaded PDF reports, '
          'all health readings, and all access tokens from the cloud. '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete Forever',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _deleting = true);
    final auth = context.read<AuthRepository>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await auth.deleteAccount();
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Account and data deleted.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              fallback: 'Could not delete account. Please try again.',
            ),
          ),
        ),
      );
    }
  }

  bool get _isDoctor => _user?.isDoctor ?? false;

  Future<void> _edit() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _EditProfileSheet(user: _user!),
    );
    if (saved == true) {
      await _load();
      widget.onUpdated(
        _user!.name,
        (_user!.age ?? '').toString(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated')),
      );
    }
  }

  Future<void> _changePassword() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _PasswordSheet(userId: widget.userId),
    );
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password changed')),
      );
    }
  }

  Widget _infoRow(IconData icon, String label, String value) => ListTile(
        leading: Icon(icon, color: AppColors.primary),
        title: Text(label,
            style: const TextStyle(fontSize: 12, color: AppColors.textGrey)),
        subtitle: Text(value,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark)),
      );

  @override
  Widget build(BuildContext context) {
    final u = _user;
    if (u == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final name = u.name;
    final role = u.role;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        // ---------- Header ----------
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 60, 20, 28),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primaryDark, AppColors.primary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(30),
              bottomRight: Radius.circular(30),
            ),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: Colors.white,
                child: Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 12),
              Text(name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(role,
                    style: const TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),

        // ---------- Details ----------
        const SizedBox(height: 16),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              _infoRow(LucideIcons.mail, 'Email', u.email),
              const Divider(height: 1),
              if (_isDoctor)
                _infoRow(LucideIcons.stethoscope, 'Specialty',
                    u.specialty ?? 'Not set')
              else
                _infoRow(LucideIcons.cake, 'Age',
                    u.age == null ? 'Not set' : '${u.age} years'),
            ],
          ),
        ),

        // ---------- Actions ----------
        const SizedBox(height: 16),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              ListTile(
                leading:
                    const Icon(LucideIcons.pencil, color: AppColors.primary),
                title: const Text('Edit profile'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: _edit,
              ),
              const Divider(height: 1),
              ListTile(
                leading:
                    const Icon(LucideIcons.keyRound, color: AppColors.primary),
                title: const Text('Change password'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: _changePassword,
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary:
                    const Icon(LucideIcons.sparkles, color: AppColors.primary),
                title: const Text('Use AI classification (online)'),
                subtitle: const Text(
                  'Uses Gemini via Supabase; falls back offline when off or without internet.',
                  style: TextStyle(fontSize: 12),
                ),
                value: _useOnlineAi,
                activeThumbColor: AppColors.primary,
                onChanged: _toggleOnlineAi,
              ),
              const Divider(height: 1),
              ListTile(
                leading:
                    const Icon(LucideIcons.download, color: AppColors.primary),
                title: Text(_exporting ? 'Exporting data...' : 'Export my data (ZIP)'),
                subtitle: const Text('Backup PDFs + readings JSON',
                    style: TextStyle(fontSize: 12)),
                trailing: _exporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.chevronRight, size: 18),
                onTap: _exporting ? null : _exportData,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(LucideIcons.logOut, color: AppColors.error),
                title: const Text('Logout',
                    style: TextStyle(color: AppColors.error)),
                onTap: widget.onLogout,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(LucideIcons.trash2, color: AppColors.error),
                title: Text(
                  _deleting ? 'Deleting account...' : 'Delete my account and data',
                  style: const TextStyle(color: AppColors.error),
                ),
                onTap: _deleting ? null : _deleteAccount,
              ),
            ],
          ),
        ),

        // ---------- About ----------
        const SizedBox(height: 16),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('About MedAI Records',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 6),
              Text(
                'AI-assisted medical records management. Reports and readings '
                'are stored securely in the cloud (Supabase), and doctors can '
                'only view them with a server-verified, time-limited token.\n\n'
                'Version 1.0.0',
                style: TextStyle(color: AppColors.textGrey, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// ============================ Edit profile ============================

class _EditProfileSheet extends StatefulWidget {
  final AppUser user;
  const _EditProfileSheet({required this.user});

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.name);
  late final _age =
      TextEditingController(text: (widget.user.age ?? '').toString());
  late String? _specialty = widget.user.specialty;
  bool _saving = false;

  bool get _isDoctor => widget.user.isDoctor;

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await context.read<AuthRepository>().updateProfile(
          id: widget.user.id,
          name: _name.text,
          age: _isDoctor ? null : int.tryParse(_age.text.trim()),
          specialty: _isDoctor ? _specialty : null,
        );
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit profile',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: _dec('Full name'),
              validator: Validators.name,
            ),
            const SizedBox(height: 14),
            if (_isDoctor)
              DropdownButtonFormField<String>(
                value: _specialties.contains(_specialty) ? _specialty : null,
                decoration: _dec('Specialty'),
                items: [
                  for (final s in _specialties)
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (v) => setState(() => _specialty = v),
                validator: Validators.specialty,
              )
            else
              TextFormField(
                controller: _age,
                keyboardType: TextInputType.number,
                decoration: _dec('Age'),
                validator: Validators.age,
              ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================ Change password ============================

class _PasswordSheet extends StatefulWidget {
  final String userId;
  const _PasswordSheet({required this.userId});

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _hide = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await context.read<AuthRepository>().changePassword(
          id: widget.userId,
          currentPassword: _current.text,
          newPassword: _new.text,
        );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = 'Current password is incorrect.';
      });
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        suffixIcon: IconButton(
          icon: Icon(_hide ? LucideIcons.eyeOff : LucideIcons.eye),
          onPressed: () => setState(() => _hide = !_hide),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Change password',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _current,
              obscureText: _hide,
              decoration: _dec('Current password'),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Enter your current password' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _new,
              obscureText: _hide,
              decoration: _dec('New password'),
              validator: Validators.password,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: _hide,
              decoration: _dec('Confirm new password'),
              validator: (v) => Validators.confirmPassword(v, _new.text),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: AppColors.error)),
            ],
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: const Text('Update password'),
            ),
          ],
        ),
      ),
    );
  }
}
