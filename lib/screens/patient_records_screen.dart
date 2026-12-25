import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/access_token.dart';
import '../models/report.dart';
import '../repositories/report_repository.dart';
import '../repositories/token_repository.dart';
import '../theme/app_theme.dart';
import '../utils/network_errors.dart';
import '../utils/report_actions.dart';
import '../widgets/health_trends_card.dart';
import '../widgets/report_tile.dart';

/// Doctor side: read-only view of one patient's data while the token is valid.
class PatientRecordsScreen extends StatefulWidget {
  final TokenGrant grant;
  const PatientRecordsScreen({super.key, required this.grant});

  @override
  State<PatientRecordsScreen> createState() => _PatientRecordsScreenState();
}

class _PatientRecordsScreenState extends State<PatientRecordsScreen> {
  List<Report> _reports = [];
  bool _loading = true;
  String _filter = 'All';
  late int _remainingSeconds;
  Timer? _timer;
  int _ticks = 0;
  bool _closing = false;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    // Initial countdown comes strictly from SERVER remainingSeconds.
    _remainingSeconds = widget.grant.remainingSeconds;
    _load();
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await context
          .read<ReportRepository>()
          .getReports(widget.grant.patientId);
      if (!mounted) return;
      setState(() {
        _reports = list;
        _loading = false;
        _offline = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _offline = isOfflineError(e);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not load patient reports.'),
          ),
        ),
      );
    }
  }

  Future<void> _tick(Timer t) async {
    _ticks++;
    var nextSeconds = _remainingSeconds - 1;
    var revoked = false;
    var checkFailed = false;

    if (_ticks % 5 == 0) {
      try {
        final status = await context
            .read<TokenRepository>()
            .checkTokenStatus(widget.grant.tokenId);
        if (!status.active) {
          revoked = true;
        } else {
          // Resync countdown with authoritative server clock.
          nextSeconds = status.remainingSeconds;
        }
        _offline = false;
      } catch (e) {
        checkFailed = true;
        if (isOfflineError(e)) _offline = true;
      }
    }
    if (!mounted) return;
    if (revoked || (!checkFailed && nextSeconds <= 0)) {
      _end(revoked ? 'The patient ended your access.' : 'Access has expired.');
      return;
    }
    setState(() => _remainingSeconds = nextSeconds < 0 ? 0 : nextSeconds);
  }

  void _end(String message) {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        child: Text(t,
            style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark)),
      );

  @override
  Widget build(BuildContext context) {
    final list = _filter == 'All'
        ? _reports
        : _reports.where((r) => r.category == _filter).toList();

    return Scaffold(
      body: Column(
        children: [
          // ---------- Header ----------
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 52, 20, 22),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(LucideIcons.arrowLeft,
                          color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(widget.grant.patientName,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.shieldCheck,
                          size: 16, color: Colors.white70),
                      const SizedBox(width: 6),
                      Text(
                        'Read-only access  •  expires in ${formatRemaining(Duration(seconds: _remainingSeconds))}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ---------- Scrollable content ----------
          if (_offline)
            Container(
              width: double.infinity,
              color: Colors.orange.shade100,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: const Text(
                'Offline mode — showing previously loaded data.',
                style: TextStyle(fontSize: 12.5, color: Colors.black87),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                _title('Health Trends'),
                HealthTrendsCard(
                    userId: widget.grant.patientId, editable: false),
                _title('Reports'),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final f in ['All', ...kCategories])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(f),
                            selected: _filter == f,
                            selectedColor: AppColors.primary,
                            labelStyle: TextStyle(
                                color: _filter == f
                                    ? Colors.white
                                    : AppColors.textDark),
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('No reports to show.',
                          style: TextStyle(color: AppColors.textGrey)),
                    ),
                  )
                else
                  for (final r in list)
                    ReportTile(
                      report: r,
                      onOpen: () => openReport(context, r),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
