import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/report.dart';
import '../repositories/report_repository.dart';
import '../theme/app_theme.dart';
import '../utils/network_errors.dart';
import '../utils/report_actions.dart';
import '../widgets/report_tile.dart';

/// "Reports" tab: all of the patient's reports with search and filters.
class ReportsScreen extends StatefulWidget {
  final String userId;
  const ReportsScreen({super.key, required this.userId});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Report> _all = [];
  bool _loading = true;
  String _filter = 'All';
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list =
          await context.read<ReportRepository>().getReports(widget.userId);
      if (!mounted) return;
      setState(() {
        _all = list; // already newest first
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not load reports.'),
          ),
        ),
      );
    }
  }

  List<Report> get _visible {
    final q = _search.text.trim().toLowerCase();
    return _all
        .where((r) =>
            (_filter == 'All' || r.category == _filter) &&
            (q.isEmpty || r.title.toLowerCase().contains(q)))
        .toList();
  }

  Future<void> _delete(Report r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete report?'),
        content: Text('"${r.title}" will be removed from this phone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete',
                style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<ReportRepository>().deleteReport(r);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not delete report.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    return Column(
      children: [
        // ---------- Header ----------
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 56, 20, 22),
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
              const Text('My Reports',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${_all.length} reports, newest first',
                  style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),

        // ---------- Search ----------
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search reports',
              prefixIcon: const Icon(LucideIcons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(LucideIcons.x),
                      onPressed: () => setState(_search.clear),
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),

        // ---------- Category filter ----------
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
                        color:
                            _filter == f ? Colors.white : AppColors.textDark),
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // ---------- List ----------
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.folderOpen,
                                size: 64, color: AppColors.textGrey),
                            const SizedBox(height: 12),
                            Text(
                              _all.isEmpty
                                  ? 'No reports yet.\nTap "Upload Report" to add your first PDF.'
                                  : 'No reports match your search.',
                              textAlign: TextAlign.center,
                              style:
                                  const TextStyle(color: AppColors.textGrey),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: list.length,
                        itemBuilder: (_, i) => ReportTile(
                          report: list[i],
                          onOpen: () => openReport(context, list[i]),
                          onDelete: () => _delete(list[i]),
                        ),
                      ),
                    ),
        ),
      ],
    );
  }
}
