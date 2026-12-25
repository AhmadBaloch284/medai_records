import 'dart:math';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/access_token.dart';
import '../models/doctor.dart';
import '../models/reading.dart';
import '../models/report.dart';
import '../utils/password_hasher.dart';

/// Local SQLite database for the whole app.
/// Tables: users, reports, access_tokens.
class DbHelper {
  DbHelper._();
  static final DbHelper instance = DbHelper._();
  static Database? _db;

  Future<Database> get database async => _db ??= await _open();

  Future<Database> _open() async {
    final path = join(await getDatabasesPath(), 'medai.db');
    return openDatabase(
      path,
      version: 2,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _createReadings(Database db) async {
    await db.execute('''
      CREATE TABLE readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        value REAL NOT NULL,
        value2 REAL,
        recorded_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id)
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _createReadings(db);
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password TEXT NOT NULL,
        role TEXT NOT NULL,
        age INTEGER,
        specialty TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE reports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        file_path TEXT,
        uploaded_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE access_tokens (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER NOT NULL,
        doctor_id INTEGER NOT NULL,
        token TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        revoked INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (patient_id) REFERENCES users (id),
        FOREIGN KEY (doctor_id) REFERENCES users (id)
      )
    ''');

    await _createReadings(db);

    // Sample doctors so patients always have suggestions
    // (all use the password: doctor123)
    final doctors = [
      ['Dr. Ayesha Khan', 'ayesha@medai.com', 'Cardiologist'],
      ['Dr. Bilal Ahmed', 'bilal@medai.com', 'General Physician'],
      ['Dr. Sara Malik', 'sara@medai.com', 'Endocrinologist'],
      ['Dr. Usman Raza', 'usman@medai.com', 'Cardiologist'],
    ];
    for (final d in doctors) {
      await db.insert('users', {
        'name': d[0],
        'email': d[1],
        'password': await hash('doctor123'),
        'role': 'Doctor',
        'specialty': d[2],
      });
    }
  }

  /// Passwords are stored as salted PBKDF2-HMAC-SHA256 hashes (legacy SQLite
  /// fallback only; Supabase Auth handles passwords on the server).
  static Future<String> hash(String password) => hashPassword(password);

  // ----------------------------- Users -----------------------------

  Future<Map<String, Object?>?> getUserByEmail(String email) async {
    final db = await database;
    final rows = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> insertUser({
    required String name,
    required String email,
    required String password,
    required String role,
    int? age,
    String? specialty,
  }) async {
    final db = await database;
    return db.insert('users', {
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'password': await hash(password),
      'role': role,
      'age': age,
      'specialty': specialty,
    });
  }

  // ---------------------------- Reports ----------------------------

  Future<int> insertReport({
    required int userId,
    required String title,
    required String category,
    required String filePath,
  }) async {
    final db = await database;
    return db.insert('reports', {
      'user_id': userId,
      'title': title,
      'category': category,
      'file_path': filePath,
      'uploaded_at': DateTime.now().toIso8601String(),
    });
  }

  /// All reports of one patient, newest first.
  Future<List<Report>> getReports(int userId) async {
    final db = await database;
    final rows = await db.query(
      'reports',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'uploaded_at DESC',
    );
    return rows.map(Report.fromMap).toList();
  }

  Future<void> deleteReport(int id) async {
    final db = await database;
    await db.delete('reports', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------------------- Doctors ----------------------------

  Future<List<Doctor>> getDoctors() async {
    final db = await database;
    final rows = await db.query(
      'users',
      where: 'role = ?',
      whereArgs: ['Doctor'],
      orderBy: 'name ASC',
    );
    return rows.map(Doctor.fromMap).toList();
  }

  // ------------------------- Access tokens -------------------------

  /// Creates a new token for one doctor. Any older active token for the same
  /// patient/doctor pair is revoked first.
  Future<AccessToken> createToken({
    required int patientId,
    required int doctorId,
    required int hours,
  }) async {
    final db = await database;
    await db.update(
      'access_tokens',
      {'revoked': 1},
      where: 'patient_id = ? AND doctor_id = ? AND revoked = 0',
      whereArgs: [patientId, doctorId],
    );

    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final now = DateTime.now().toIso8601String();
    String token;
    do {
      token = List.generate(6, (_) => chars[rnd.nextInt(chars.length)]).join();
    } while ((await db.query(
      'access_tokens',
      where: 'token = ? AND revoked = 0 AND expires_at > ?',
      whereArgs: [token, now],
      limit: 1,
    ))
        .isNotEmpty);

    final expires = DateTime.now().add(Duration(hours: hours));
    final id = await db.insert('access_tokens', {
      'patient_id': patientId,
      'doctor_id': doctorId,
      'token': token,
      'expires_at': expires.toIso8601String(),
      'revoked': 0,
    });
    return AccessToken(
      id: id.toString(),
      token: token,
      patientId: patientId.toString(),
      doctorId: doctorId.toString(),
      expiresAt: expires,
      remainingSeconds: expires.difference(DateTime.now()).inSeconds,
    );
  }

  Future<AccessToken?> getActiveToken(int patientId, int doctorId) async {
    final db = await database;
    final rows = await db.query(
      'access_tokens',
      where: 'patient_id = ? AND doctor_id = ? AND revoked = 0 '
          'AND expires_at > ?',
      whereArgs: [patientId, doctorId, DateTime.now().toIso8601String()],
      orderBy: 'expires_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : AccessToken.fromMap(rows.first);
  }

  Future<void> revokeToken(int id) async {
    final db = await database;
    await db.update('access_tokens', {'revoked': 1},
        where: 'id = ?', whereArgs: [id]);
  }

  /// A doctor enters a token. It only works for the doctor it was issued to,
  /// and only until it expires or the patient revokes it.
  Future<TokenGrant?> redeemToken({
    required String token,
    required int doctorId,
  }) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT t.id AS token_id, t.patient_id, t.expires_at, u.name '
      'FROM access_tokens t JOIN users u ON u.id = t.patient_id '
      'WHERE t.token = ? AND t.doctor_id = ? AND t.revoked = 0 '
      'AND t.expires_at > ? LIMIT 1',
      [
        token.trim().toUpperCase(),
        doctorId,
        DateTime.now().toIso8601String(),
      ],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    final expires = DateTime.parse(r['expires_at'] as String);
    return TokenGrant(
      tokenId: r['token_id'].toString(),
      patientId: r['patient_id'].toString(),
      patientName: r['name'] as String,
      expiresAt: expires,
      remainingSeconds: expires.difference(DateTime.now()).inSeconds.clamp(0, 86400),
    );
  }

  Future<bool> isTokenActive(int tokenId) async {
    final db = await database;
    final rows = await db.query(
      'access_tokens',
      where: 'id = ? AND revoked = 0 AND expires_at > ?',
      whereArgs: [tokenId, DateTime.now().toIso8601String()],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  // ----------------------------- Readings -----------------------------

  Future<int> insertReading({
    required int userId,
    required String type,
    required double value,
    double? value2,
    required DateTime date,
  }) async {
    final db = await database;
    return db.insert('readings', {
      'user_id': userId,
      'type': type,
      'value': value,
      'value2': value2,
      'recorded_at': date.toIso8601String(),
    });
  }

  /// Readings of one type, oldest first (ready for charting).
  Future<List<Reading>> getReadings(int userId, String type) async {
    final db = await database;
    final rows = await db.query(
      'readings',
      where: 'user_id = ? AND type = ?',
      whereArgs: [userId, type],
      orderBy: 'recorded_at ASC',
    );
    return rows.map(Reading.fromMap).toList();
  }

  Future<void> deleteReading(int id) async {
    final db = await database;
    await db.delete('readings', where: 'id = ?', whereArgs: [id]);
  }

  /// Demo helper: six monthly readings ending today.
  Future<void> insertSampleReadings(int userId, String type) async {
    final values = {
      'Heart': [78.0, 76.0, 80.0, 74.0, 72.0, 71.0],
      'Blood Pressure': [138.0, 135.0, 142.0, 130.0, 128.0, 126.0],
      'Sugar': [165.0, 158.0, 170.0, 150.0, 142.0, 138.0],
    }[type]!;
    final diastolic = [90.0, 88.0, 92.0, 85.0, 84.0, 82.0];
    final now = DateTime.now();
    for (var i = 0; i < values.length; i++) {
      await insertReading(
        userId: userId,
        type: type,
        value: values[i],
        value2: type == 'Blood Pressure' ? diastolic[i] : null,
        date: now.subtract(Duration(days: (values.length - 1 - i) * 30)),
      );
    }
  }

  // ----------------------------- Profile -----------------------------

  Future<Map<String, Object?>?> getUserById(int id) async {
    final db = await database;
    final rows =
        await db.query('users', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> updateProfile({
    required int id,
    required String name,
    int? age,
    String? specialty,
  }) async {
    final db = await database;
    await db.update(
      'users',
      {
        'name': name.trim(),
        if (age != null) 'age': age,
        if (specialty != null) 'specialty': specialty,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Returns false if the current password is wrong.
  Future<bool> changePassword({
    required int id,
    required String current,
    required String newPassword,
  }) async {
    final user = await getUserById(id);
    if (user == null) return false;
    final stored = user['password'] as String?;
    if (stored == null || !await verifyPassword(current, stored)) return false;
    final db = await database;
    await db.update('users', {'password': await hash(newPassword)},
        where: 'id = ?', whereArgs: [id]);
    return true;
  }
}
