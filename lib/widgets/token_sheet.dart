import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../database/db_helper.dart';
import '../models/access_token.dart';
import '../models/doctor.dart';
import '../theme/app_theme.dart';

/// Patient side: create / view / revoke a time-limited access token.
class TokenSheet extends StatefulWidget {
  final int patientId;
  final Doctor initial;
  final List<Doctor> doctors;

  const TokenSheet({
    super.key,
    required this.patientId,
    required this.initial,
    required this.doctors,
  });

  @override
  State<TokenSheet> createState() => _TokenSheetState();
}

class _TokenSheetState extends State<TokenSheet> {
  late Doctor _doctor = widget.initial;
  int _hours = 1;
  AccessToken? _active;
  Duration _remaining = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadActive();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadActive() async {
    final t = await DbHelper.instance
        .getActiveToken(widget.patientId, _doctor.id);
    if (!mounted) return;
    _setActive(t);
  }

  void _setActive(AccessToken? t) {
    _timer?.cancel();
    setState(() {
      _active = t;
      _remaining =
          t == null ? Duration.zero : t.expiresAt.difference(DateTime.now());
    });
    if (t == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (tm) {
      if (!mounted) {
        tm.cancel();
        return;
      }
      final left = t.expiresAt.difference(DateTime.now());
      if (left.inSeconds <= 0) {
        tm.cancel();
        setState(() => _active = null); // token expired
      } else {
        setState(() => _remaining = left);
      }
    });
  }

  Future<void> _generate() async {
    final t = await DbHelper.instance.createToken(
      patientId: widget.patientId,
      doctorId: _doctor.id,
      hours: _hours,
    );
    if (!mounted) return;
    _setActive(t);
  }

  Future<void> _revoke() async {
    final t = _active;
    if (t == null) return;
    await DbHelper.instance.revokeToken(t.id);
    if (!mounted) return;
    _setActive(null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Access revoked')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Share Records Securely',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text(
            'The doctor can view your records only until the token expires.',
            style: TextStyle(color: AppColors.textGrey),
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<Doctor>(
            value: _doctor,
            decoration: InputDecoration(
              labelText: 'Select Doctor',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            items: [
              for (final d in widget.doctors)
                DropdownMenuItem(
                  value: d,
                  child: Text('${d.displayName} (${d.specialty})'),
                ),
            ],
            onChanged: (d) {
              if (d == null) return;
              setState(() => _doctor = d);
              _loadActive();
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text('Access duration:  '),
              for (final h in [1, 2])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$h hour${h > 1 ? "s" : ""}'),
                    selected: _hours == h,
                    selectedColor: AppColors.primaryLight,
                    onSelected: active != null
                        ? null
                        : (_) => setState(() => _hours = h),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (active == null)
            ElevatedButton(
              onPressed: _generate,
              child: const Text('Generate Access Token'),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.primary),
              ),
              child: Column(
                children: [
                  Text('For ${_doctor.displayName}',
                      style: const TextStyle(color: AppColors.textGrey)),
                  const SizedBox(height: 6),
                  Text(active.token,
                      style: const TextStyle(
                          fontSize: 32,
                          letterSpacing: 6,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark)),
                  const SizedBox(height: 6),
                  Text('Expires in ${formatRemaining(_remaining)}',
                      style: const TextStyle(color: AppColors.textGrey)),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: active.token));
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Token copied')));
                        },
                        icon: const Icon(LucideIcons.copy, size: 18),
                        label: const Text('Copy'),
                      ),
                      TextButton.icon(
                        onPressed: _revoke,
                        icon: const Icon(LucideIcons.ban,
                            size: 18, color: AppColors.error),
                        label: const Text('Revoke',
                            style: TextStyle(color: AppColors.error)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
