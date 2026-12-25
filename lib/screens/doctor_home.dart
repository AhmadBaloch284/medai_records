import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../repositories/token_repository.dart';
import '../theme/app_theme.dart';
import '../utils/validators.dart';
import 'patient_records_screen.dart';

/// Doctor dashboard: enter a patient's token to view their records.
class DoctorHome extends StatefulWidget {
  final String name;
  final String doctorId;
  final VoidCallback onLogout;

  const DoctorHome({
    super.key,
    required this.name,
    required this.doctorId,
    required this.onLogout,
  });

  @override
  State<DoctorHome> createState() => _DoctorHomeState();
}

class _DoctorHomeState extends State<DoctorHome> {
  final _ctrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _access() async {
    final token = _ctrl.text.trim();
    final err = Validators.token(token);
    if (err != null) {
      _snack(err);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    final result = await context
        .read<TokenRepository>()
        .redeemToken(token: token, doctorId: widget.doctorId);
    if (!mounted) return;
    setState(() => _loading = false);

    final grant = result.grant;
    if (grant == null) {
      _snack(
        result.error ?? 'Invalid or expired token. Ask the patient for a new one.',
      );
      return;
    }
    _ctrl.clear();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PatientRecordsScreen(grant: grant)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.name.toLowerCase().startsWith('dr')
        ? widget.name
        : 'Dr. ${widget.name}';

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 56, 12, 28),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
                colors: [AppColors.primaryDark, AppColors.primary]),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(30),
              bottomRight: Radius.circular(30),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text('Welcome, $title',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold)),
              ),
              IconButton(
                tooltip: 'Logout',
                onPressed: widget.onLogout,
                icon: const Icon(LucideIcons.logOut, color: Colors.white),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Access Patient Records',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text(
                  'Enter the token shared by your patient. Access is '
                  'temporary and ends automatically.',
                  style: TextStyle(color: AppColors.textGrey),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _ctrl,
                  maxLength: 6,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Access Token',
                    counterText: '',
                    prefixIcon: const Icon(LucideIcons.keyRound),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _loading ? null : _access,
                  child: _loading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.5, color: Colors.white),
                        )
                      : const Text('Access Records'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
