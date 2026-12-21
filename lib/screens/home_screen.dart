import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../database/db_helper.dart';
import '../models/doctor.dart';
import '../models/report.dart';
import '../theme/app_theme.dart';
import '../utils/report_actions.dart';
import '../widgets/token_sheet.dart';
import '../widgets/health_trends_card.dart';
import '../widgets/report_tile.dart';
import 'doctor_home.dart';
import 'profile_screen.dart';
import 'doctors_screen.dart';
import 'reports_screen.dart';

// ======================= Models & mock data =======================

const _categories = ['Heart', 'Blood Pressure', 'Sugar'];

const _catIcons = {
  'Heart': LucideIcons.heart,
  'Blood Pressure': LucideIcons.gauge,
  'Sugar': LucideIcons.droplet,
};

const _catColors = {
  'Heart': Color(0xFFE11D48),
  'Blood Pressure': Color(0xFF2563EB),
  'Sugar': Color(0xFFF59E0B),
};



void _confirmLogout(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Logout'),
      content: const Text('Are you sure you want to log out?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.pushNamedAndRemoveUntil(
                context, '/login', (route) => false);
          },
          child: const Text('Logout',
              style: TextStyle(color: AppColors.error)),
        ),
      ],
    ),
  );
}



// ============================ Home screen ============================

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _filter = 'All';
  int _uploadCount = 0;
  int _tab = 0;
  String? _nameOverride;
  String? _ageOverride;
  int? _userId;
  String _role = 'Patient';
  bool _argsLoaded = false;
  int _reportVersion = 0;

  List<Report> _reports = [];
  List<Doctor> _doctors = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_argsLoaded) return;
    _argsLoaded = true;
    final args = (ModalRoute.of(context)?.settings.arguments as Map?) ?? {};
    _userId = args['id'] as int?;
    _role = (args['role'] ?? 'Patient') as String;
    _loadReports();
  }

  Future<void> _loadReports() async {
    if (_userId == null) return;
    final list = await DbHelper.instance.getReports(_userId!);
    final docs = await DbHelper.instance.getDoctors();
    if (!mounted) return;
    setState(() {
      _doctors = docs;
      _reports = list;
      _reportVersion++;
    });
  }

  int _count(String cat) => _reports.where((r) => r.category == cat).length;

  List<Report> get _visibleReports {
    final list = _filter == 'All'
        ? [..._reports]
        : _reports.where((r) => r.category == _filter).toList();
    list.sort((a, b) => b.date.compareTo(a.date)); // newest first
    return list;
  }

  // Simulated AI: guesses the category from the file name (keyword rules)
  String _classify(String fileName) {
    final n = fileName.toLowerCase();
    if (RegExp(r'heart|ecg|ekg|cardi|lipid|echo|cholesterol').hasMatch(n)) {
      return 'Heart';
    }
    if (RegExp(r'\bbp\b|pressure|hypertension|blood_p').hasMatch(n)) {
      return 'Blood Pressure';
    }
    if (RegExp(r'sugar|glucose|hba1c|diabet|insulin').hasMatch(n)) {
      return 'Sugar';
    }
    // Unknown name: fall back to cycling through the categories
    return _categories[_uploadCount % _categories.length];
  }

  Future<void> _uploadReport() async {
    if (_userId == null) return;

    // 1. Choose a PDF from the phone
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.isEmpty || !mounted) return; // cancelled

    final picked = files.first;
    final srcPath = picked.path;
    if (srcPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read the selected file')),
      );
      return;
    }

    // 2. Progress dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: AppColors.primary),
            SizedBox(width: 20),
            Expanded(child: Text('AI is reading and classifying your PDF...')),
          ],
        ),
      ),
    );

    String cat;
    try {
      // 3. Copy the PDF into the app's private storage
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'reports'));
      await dir.create(recursive: true);
      final saved = await File(srcPath).copy(p.join(
          dir.path, '${DateTime.now().millisecondsSinceEpoch}_${picked.name}'));

      // 4. Simulated AI classification + save to the database
      cat = _classify(picked.name);
      await Future.delayed(const Duration(seconds: 2));
      await DbHelper.instance.insertReport(
        userId: _userId!,
        title: picked.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), ''),
        category: cat,
        filePath: saved.path,
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Upload failed. Please try again.')),
      );
      return;
    }

    if (!mounted) return;
    Navigator.pop(context);
    _uploadCount++;
    await _loadReports();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primary,
        content: Text('"${picked.name}" classified as "$cat" by AI'),
      ),
    );
  }

  void _openTokenSheet([Doctor? doctor]) {
    if (_doctors.isEmpty) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TokenSheet(
        patientId: _userId ?? 0,
        initial: doctor ?? _doctors.first,
        doctors: _doctors,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final args = (ModalRoute.of(context)?.settings.arguments as Map?) ?? {};
    final name = _nameOverride ?? ((args['name'] ?? 'User') as String);
    final age = _ageOverride ?? ((args['age'] ?? '') as String);
    final isDoctor = _role == 'Doctor';

    Widget body;
    if (_tab == 3) {
      body = ProfileScreen(
        userId: _userId ?? 0,
        onLogout: () => _confirmLogout(context),
        onUpdated: (n, a) => setState(() {
          _nameOverride = n;
          _ageOverride = a;
        }),
      );
    } else if (isDoctor) {
      body = DoctorHome(
        name: name,
        doctorId: _userId ?? 0,
        onLogout: () => _confirmLogout(context),
      );
    } else if (_tab == 1) {
      body = ReportsScreen(
          key: ValueKey(_reportVersion), userId: _userId ?? 0);
    } else if (_tab == 2) {
      body = DoctorsScreen(
        key: ValueKey(_reportVersion),
        doctors: _doctors,
        reports: _reports,
        onShare: _openTokenSheet,
      );
    } else {
      body = _patientBody(name, age);
    }

    return Scaffold(
      body: body,
      floatingActionButton: (isDoctor || _tab > 1)
          ? null
          : FloatingActionButton.extended(
              onPressed: _uploadReport,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(LucideIcons.fileUp),
              label: const Text('Upload Report'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: isDoctor ? (_tab == 3 ? 1 : 0) : _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = isDoctor ? (i == 0 ? 0 : 3) : i);
          if (_tab == 0) _loadReports();
        },
        destinations: isDoctor
            ? const [
                NavigationDestination(icon: Icon(LucideIcons.house), label: 'Home'),
                NavigationDestination(icon: Icon(LucideIcons.user), label: 'Profile'),
              ]
            : const [
                NavigationDestination(icon: Icon(LucideIcons.house), label: 'Home'),
                NavigationDestination(icon: Icon(LucideIcons.folder), label: 'Reports'),
                NavigationDestination(icon: Icon(LucideIcons.stethoscope), label: 'Doctors'),
                NavigationDestination(icon: Icon(LucideIcons.user), label: 'Profile'),
              ],
      ),
    );
  }

  Widget _patientBody(String name, String age) {

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        // ---------- Header ----------
        Container(
          padding: const EdgeInsets.fromLTRB(20, 56, 20, 28),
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
          child: Row(
            children: [
              const CircleAvatar(
                radius: 26,
                backgroundColor: Colors.white,
                child: Icon(LucideIcons.user, size: 30, color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Hello, $name',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(
                      age.isEmpty ? 'Patient' : 'Patient  •  Age $age',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {},
                icon: const Icon(LucideIcons.bell, color: Colors.white),
              ),
              IconButton(
                tooltip: 'Logout',
                onPressed: () => _confirmLogout(context),
                icon: const Icon(LucideIcons.logOut, color: Colors.white),
              ),
            ],
          ),
        ),

        // ---------- Category cards ----------
        _sectionTitle('Report Categories'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final c in _categories)
                Expanded(child: _categoryCard(c)),
            ],
          ),
        ),

        // ---------- Share access ----------
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: InkWell(
            onTap: () => _openTokenSheet(),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primaryLight),
              ),
              child: const Row(
                children: [
                  Icon(LucideIcons.timer, color: AppColors.primary, size: 30),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Share Records with a Doctor',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        SizedBox(height: 2),
                        Text('Generate a secure 1 or 2 hour access token',
                            style: TextStyle(
                                color: AppColors.textGrey, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Icon(LucideIcons.chevronRight, color: AppColors.textGrey),
                ],
              ),
            ),
          ),
        ),

        // ---------- Health trends (real readings) ----------
        _sectionTitle('Health Trends (AI Analysis)'),
        HealthTrendsCard(userId: _userId ?? 0, editable: true),

        // ---------- Recent reports ----------
        _sectionTitle('Reports (Newest First)'),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final f in ['All', ..._categories])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f),
                    selected: _filter == f,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                        color: _filter == f ? Colors.white : AppColors.textDark),
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (_visibleReports.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'No reports yet. Tap "Upload Report" to add your first PDF.',
              style: TextStyle(color: AppColors.textGrey),
            ),
          ),
        for (final r in _visibleReports.take(5))
          ReportTile(report: r, onOpen: () => openReport(context, r)),

        // ---------- Suggested doctors ----------
        _sectionTitle('Suggested Doctors'),
        SizedBox(
          height: 170,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final d in suggestDoctors(_doctors, _reports).take(4))
                _doctorCard(d)
            ],
          ),
        ),
        const SizedBox(height: 90),
      ],
    );
  }

  // ---------- Small widgets ----------

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      );

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
        child: Text(t,
            style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark)),
      );

  Widget _categoryCard(String c) {
    final color = _catColors[c]!;
    return GestureDetector(
      onTap: () => setState(() => _filter = c),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: _filter == c ? color : Colors.transparent, width: 2),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          children: [
            CircleAvatar(
              backgroundColor: color.withOpacity(0.12),
              child: Icon(_catIcons[c], color: color),
            ),
            const SizedBox(height: 8),
            Text(c,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('${_count(c)} reports',
                style:
                    const TextStyle(fontSize: 11, color: AppColors.textGrey)),
          ],
        ),
      ),
    );
  }

  Widget _doctorCard(Doctor d) {
    final mine = _reports.map((r) => r.category).toSet();
    final match = d.categories.where(mine.contains).toList();
    final color =
        match.isNotEmpty ? _catColors[match.first]! : AppColors.primary;
    return Container(
      width: 180,
      margin: const EdgeInsets.only(right: 12, bottom: 6),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: AppColors.primary.withOpacity(0.12),
            child: const Icon(LucideIcons.user, color: AppColors.primary),
          ),
          const SizedBox(height: 8),
          Text(d.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(d.specialty,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 11.5, color: AppColors.textGrey)),
          const SizedBox(height: 4),
          Text(match.isEmpty ? 'Available' : 'For: ${match.join(', ')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: color)),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 32,
            child: OutlinedButton(
              onPressed: () => _openTokenSheet(d),
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                side: const BorderSide(color: AppColors.primary),
              ),
              child: const Text('Share Access',
                  style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }
}
