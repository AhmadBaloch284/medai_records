import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../database/db_helper.dart';
import '../models/access_token.dart';
import '../models/report.dart';
import '../theme/app_theme.dart';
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
  late Duration _remaining;
  Timer? _timer;
  int _ticks = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _remaining = widget.grant.expiresAt.difference(DateTime.now());
    _load();
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final list = await DbHelper.instance.getReports(widget.grant.patientId);
    if (!mounted) return;
    setState(() {
      _reports = list;
      _loading = false;
    });
  }

  Future<void> _tick(Timer t) async {
    _ticks++;
    final left = widget.grant.expiresAt.difference(DateTime.now());
    var revoked = false;
    if (_ticks % 5 == 0) {
      revoked = !(await DbHelper.instance.isTokenActive(widget.grant.tokenId));
    }
    if (!mounted) return;
    if (left.inSeconds <= 0 || revoked) {
      _end(revoked ? 'The patient ended your access.' : 'Access has expired.');
      return;
    }
    setState(() => _remaining = left);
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
                        'Read-only access  •  expires in ${formatRemaining(_remaining)}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ---------- Scrollable content ----------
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
