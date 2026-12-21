import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/doctor.dart';
import '../models/report.dart';
import '../theme/app_theme.dart';
import '../widgets/doctor_card.dart';

/// "Doctors" tab: recommended doctors (matched to the patient's reports),
/// plus a searchable list of all doctors.
class DoctorsScreen extends StatefulWidget {
  final List<Doctor> doctors;
  final List<Report> reports;
  final void Function(Doctor) onShare;

  const DoctorsScreen({
    super.key,
    required this.doctors,
    required this.reports,
    required this.onShare,
  });

  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  String _specialty = 'All';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Set<String> get _myCategories =>
      widget.reports.map((r) => r.category).toSet();

  List<String> _match(Doctor d) =>
      d.categories.where(_myCategories.contains).toList();

  List<String> get _specialties =>
      {for (final d in widget.doctors) d.specialty}.toList()..sort();

  List<Doctor> get _filtered {
    final q = _search.text.trim().toLowerCase();
    return widget.doctors
        .where((d) =>
            (_specialty == 'All' || d.specialty == _specialty) &&
            (q.isEmpty ||
                d.displayName.toLowerCase().contains(q) ||
                d.specialty.toLowerCase().contains(q)))
        .toList();
  }

  List<Doctor> get _recommended {
    final list = widget.doctors.where((d) => _match(d).isNotEmpty).toList();
    list.sort((a, b) => _match(b).length.compareTo(_match(a).length));
    return list;
  }

  void _showProfile(Doctor d) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.primary.withOpacity(0.12),
                  child: const Icon(LucideIcons.user,
                      size: 30, color: AppColors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.displayName,
                          style: const TextStyle(
                              fontSize: 19, fontWeight: FontWeight.bold)),
                      Text(d.specialty,
                          style:
                              const TextStyle(color: AppColors.textGrey)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Icon(LucideIcons.mail,
                    size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(d.email),
              ],
            ),
            const SizedBox(height: 14),
            const Text('Treats',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            d.categories.isEmpty
                ? const Text('General consultations',
                    style: TextStyle(color: AppColors.textGrey))
                : Wrap(
                    spacing: 8,
                    children: [
                      for (final c in d.categories)
                        Chip(
                          avatar: Icon(kCatIcons[c],
                              size: 16, color: kCatColors[c]),
                          label: Text(c),
                        ),
                    ],
                  ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onShare(d);
              },
              child: const Text('Share Records'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Text(t,
            style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark)),
      );

  Widget _card(Doctor d) => DoctorCard(
        doctor: d,
        matches: _match(d),
        onProfile: () => _showProfile(d),
        onShare: () => widget.onShare(d),
      );

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final showRecommended =
        _search.text.isEmpty && _specialty == 'All' && _recommended.isNotEmpty;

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
              const Text('Doctors',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${widget.doctors.length} doctors available',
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
              hintText: 'Search by name or specialty',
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

        // ---------- Specialty filter ----------
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final s in ['All', ..._specialties])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s),
                    selected: _specialty == s,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                        color: _specialty == s
                            ? Colors.white
                            : AppColors.textDark),
                    onSelected: (_) => setState(() => _specialty = s),
                  ),
                ),
            ],
          ),
        ),

        // ---------- Lists ----------
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (showRecommended) ...[
                _title('Recommended for you'),
                for (final d in _recommended) _card(d),
              ],
              _title(showRecommended ? 'All doctors' : 'Doctors'),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text('No doctors match your search.',
                        style: TextStyle(color: AppColors.textGrey)),
                  ),
                )
              else
                for (final d in filtered) _card(d),
            ],
          ),
        ),
      ],
    );
  }
}
