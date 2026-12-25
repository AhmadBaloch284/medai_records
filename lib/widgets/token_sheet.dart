import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/access_token.dart';
import '../models/doctor.dart';
import '../repositories/token_repository.dart';
import '../theme/app_theme.dart';
import '../utils/network_errors.dart';

/// Patient side: create / view / revoke a time-limited access token.
class TokenSheet extends StatefulWidget {
  final String patientId;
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
  int _remainingSeconds = 0;
  Timer? _timer;
  bool _busy = false;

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
    try {
      final t = await context
          .read<TokenRepository>()
          .getActiveToken(widget.patientId, _doctor.id);
      if (!mounted) return;
      _setActive(t);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not check active token.'),
          ),
        ),
      );
    }
  }

  void _setActive(AccessToken? t) {
    _timer?.cancel();
    final secs = t == null
        ? 0
        : (t.remainingSeconds ??
            t.expiresAt.difference(DateTime.now()).inSeconds);
    setState(() {
      _active = t;
      _remainingSeconds = secs < 0 ? 0 : secs;
    });
    if (t == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (tm) {
      if (!mounted) {
        tm.cancel();
        return;
      }
      final next = _remainingSeconds - 1;
      if (next <= 0) {
        tm.cancel();
        setState(() {
          _active = null; // token expired
          _remainingSeconds = 0;
        });
      } else {
        setState(() => _remainingSeconds = next);
      }
    });
  }

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final t = await context.read<TokenRepository>().createToken(
            patientId: widget.patientId,
            doctorId: _doctor.id,
            hours: _hours,
          );
      if (!mounted) return;
      _setActive(t);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not create token.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke() async {
    final t = _active;
    if (t == null) return;
    setState(() => _busy = true);
    try {
      await context.read<TokenRepository>().revokeToken(t.id);
      if (!mounted) return;
      _setActive(null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Access revoked')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not revoke token.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
              onPressed: _busy ? null : _generate,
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
                  if (active.token != null) ...[
                    Text(active.token!,
                        style: const TextStyle(
                            fontSize: 32,
                            letterSpacing: 6,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark)),
                    const SizedBox(height: 4),
                    const Text(
                      'Copy it now — for security, only a hash is saved.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                    ),
                  ] else ...[
                    const Icon(LucideIcons.shieldCheck,
                        size: 32, color: AppColors.primary),
                    const SizedBox(height: 6),
                    const Text(
                      'Active token exists\n(hidden because it is stored hashed)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Expires in ${formatRemaining(Duration(seconds: _remainingSeconds))}',
                    style: const TextStyle(color: AppColors.textGrey),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 4,
                    children: [
                      if (active.token != null)
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: active.token!));
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Token copied')));
                          },
                          icon: const Icon(LucideIcons.copy, size: 18),
                          label: const Text('Copy'),
                        )
                      else
                        TextButton.icon(
                          onPressed: _busy ? null : _generate,
                          icon: const Icon(LucideIcons.refreshCw, size: 16),
                          label: const Text('New Code'),
                        ),
                      TextButton.icon(
                        onPressed: _busy ? null : _revoke,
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
