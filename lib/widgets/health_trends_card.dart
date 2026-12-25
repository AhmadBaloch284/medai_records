import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/reading.dart';
import '../models/report.dart';
import '../repositories/reading_repository.dart';
import '../theme/app_theme.dart';
import '../utils/network_errors.dart';
import 'trend_chart.dart';

/// Real health analytics from the patient's saved readings.
/// Patients can add/delete readings; doctors see it read-only.
class HealthTrendsCard extends StatefulWidget {
  final String userId;
  final bool editable;

  const HealthTrendsCard({
    super.key,
    required this.userId,
    required this.editable,
  });

  @override
  State<HealthTrendsCard> createState() => _HealthTrendsCardState();
}

class _HealthTrendsCardState extends State<HealthTrendsCard> {
  String _type = kCategories.first;
  List<Reading> _readings = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await context
          .read<ReadingRepository>()
          .getReadings(widget.userId, _type);
      if (!mounted) return;
      setState(() {
        _readings = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not load readings.'),
          ),
        ),
      );
    }
  }

  Future<void> _add() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddReadingSheet(type: _type, userId: widget.userId),
    );
    if (saved == true) _load();
  }

  Future<void> _addSamples() async {
    try {
      await context
          .read<ReadingRepository>()
          .addSampleReadings(widget.userId, _type);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not add sample readings.'),
          ),
        ),
      );
    }
  }

  Future<void> _delete(Reading r) async {
    try {
      await context.read<ReadingRepository>().deleteReading(r.id!);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not delete reading.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = kReadingInfo[_type]!;
    final color = kCatColors[_type]!;
    final shown =
        _readings.length > 8 ? _readings.sublist(_readings.length - 8) : _readings;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // type selector
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in kCategories)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(kCatIcons[t],
                          size: 16,
                          color: _type == t ? Colors.white : kCatColors[t]),
                      label: Text(t),
                      selected: _type == t,
                      selectedColor: kCatColors[t],
                      labelStyle: TextStyle(
                          color: _type == t ? Colors.white : AppColors.textDark),
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() {
                          _type = t;
                          _loading = true;
                        });
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text('${info.title} (${info.unit})',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),

          if (_loading)
            const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()))
          else if (_readings.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  const Icon(LucideIcons.activity,
                      size: 40, color: AppColors.textGrey),
                  const SizedBox(height: 8),
                  Text(
                    widget.editable
                        ? 'No readings yet. Add your first one to see trends.'
                        : 'The patient has no readings yet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textGrey),
                  ),
                  if (widget.editable)
                    TextButton(
                      onPressed: _addSamples,
                      child: const Text('Add sample data (demo)'),
                    ),
                ],
              ),
            )
          else ...[
            TrendChart(
              values: [for (final r in shown) r.value],
              labels: [for (final r in shown) shortDate(r.date)],
              color: color,
              normalMin: info.normalMin,
              normalMax: info.normalMax,
            ),
            const SizedBox(height: 10),
            Builder(builder: (_) {
              final insight = analyzeReadings(_type, _readings);
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: insight.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.sparkles, size: 18, color: insight.color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('AI Insight: ${insight.message}',
                          style: const TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),
            const Text('Recent readings',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            for (final r in _readings.reversed.take(4))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${r.display} ${info.unit}'),
                subtitle: Text(formatDate(r.date)),
                trailing: widget.editable
                    ? IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(LucideIcons.trash2,
                            size: 18, color: AppColors.error),
                        onPressed: () => _delete(r),
                      )
                    : null,
              ),
          ],

          if (widget.editable) ...[
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _add,
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('Add Reading'),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================ Add reading ============================

class _AddReadingSheet extends StatefulWidget {
  final String type;
  final String userId;
  const _AddReadingSheet({required this.type, required this.userId});

  @override
  State<_AddReadingSheet> createState() => _AddReadingSheetState();
}

class _AddReadingSheetState extends State<_AddReadingSheet> {
  final _formKey = GlobalKey<FormState>();
  final _v1 = TextEditingController();
  final _v2 = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;

  bool get _isBp => widget.type == 'Blood Pressure';

  @override
  void dispose() {
    _v1.dispose();
    _v2.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _date = d);
  }

  String? _range(String? v, double lo, double hi, String name) {
    final n = double.tryParse(v ?? '');
    if (n == null) return 'Enter $name';
    if (n < lo || n > hi) return 'Enter a value between ${lo.toInt()} and ${hi.toInt()}';
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<ReadingRepository>().addReading(
            userId: widget.userId,
            type: widget.type,
            value: double.parse(_v1.text),
            value2: _isBp ? double.parse(_v2.text) : null,
            date: _date,
          );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Could not save reading.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = kReadingInfo[widget.type]!;
    final (lo, hi) = switch (widget.type) {
      'Heart' => (20.0, 250.0),
      'Blood Pressure' => (50.0, 260.0),
      _ => (20.0, 800.0),
    };

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add ${widget.type} reading',
                style:
                    const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _v1,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: _isBp
                    ? 'Systolic (${info.unit})'
                    : '${info.title} (${info.unit})',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              validator: (v) => _range(v, lo, hi, 'a value'),
            ),
            if (_isBp) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _v2,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Diastolic (${info.unit})',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                validator: (v) {
                  final err = _range(v, 30, 160, 'diastolic');
                  if (err != null) return err;
                  final sys = double.tryParse(_v1.text);
                  if (sys != null && double.parse(v!) >= sys) {
                    return 'Must be lower than systolic';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(LucideIcons.calendar, size: 18),
              label: Text('Date: ${formatDate(_date)}'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save Reading'),
            ),
          ],
        ),
      ),
    );
  }
}
