import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Tiny interface for storing the AES-256 master key securely.
/// Uses Android Keystore / iOS Keychain in production and an in-memory map in
/// unit tests.
abstract class SecureKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyStore implements SecureKeyStore {
  final FlutterSecureStorage _storage;
  const FlutterSecureKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Encrypts locally cached PDF files at rest using **AES-256-GCM**.
///
/// - The 256-bit encryption key lives in `flutter_secure_storage` (Android
///   Keystore / iOS Keychain), never hardcoded in the app or written to disk.
/// - Each file uses a fresh random 12-byte nonce.
/// - File layout: `[12-byte nonce][ciphertext][16-byte GCM auth tag]`.
/// - On logout, all encrypted cache files and temporary decrypted copies are
///   deleted immediately.
class EncryptedFileCache {
  static const String _keyName = 'medicare_pdf_aes_key_v1';
  static const int _nonceLength = 12;
  static const int _macLength = 16;

  final SecureKeyStore _keyStore;
  final Future<Directory> Function() _encryptedDirProvider;
  final Future<Directory> Function() _tempViewDirProvider;
  final AesGcm _algorithm = AesGcm.with256bits();

  EncryptedFileCache({
    SecureKeyStore? keyStore,
    Future<Directory> Function()? encryptedDirProvider,
    Future<Directory> Function()? tempViewDirProvider,
  })  : _keyStore = keyStore ?? const FlutterSecureKeyStore(),
        _encryptedDirProvider = encryptedDirProvider ?? _defaultEncryptedDir,
        _tempViewDirProvider = tempViewDirProvider ?? _defaultTempViewDir;

  static final EncryptedFileCache instance = EncryptedFileCache();

  static Future<Directory> _defaultEncryptedDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'medicare_pdfs_enc'));
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  static Future<Directory> _defaultTempViewDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, 'medicare_view'));
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  static String _safeId(String id) =>
      id.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');

  Future<SecretKey> _getOrCreateKey() async {
    final existing = await _keyStore.read(_keyName);
    if (existing != null && existing.isNotEmpty) {
      return SecretKey(base64Decode(existing));
    }
    final newKey = await _algorithm.newSecretKey();
    final bytes = await newKey.extractBytes();
    await _keyStore.write(_keyName, base64Encode(bytes));
    return SecretKey(bytes);
  }

  Future<File> _encFile(String id) async {
    final dir = await _encryptedDirProvider();
    return File(p.join(dir.path, '${_safeId(id)}.pdf.enc'));
  }

  Future<bool> hasEncryptedFile(String id) async => (await _encFile(id)).existsSync();

  /// Encrypts [plainBytes] with AES-256-GCM and stores `<id>.pdf.enc`.
  Future<void> writeEncryptedBytes(String id, List<int> plainBytes) async {
    final key = await _getOrCreateKey();
    final nonce = _algorithm.newNonce(); // 12 random bytes
    final box = await _algorithm.encrypt(
      plainBytes,
      secretKey: key,
      nonce: nonce,
    );
    final combined = <int>[
      ...box.nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ];
    final file = await _encFile(id);
    await file.writeAsBytes(combined, flush: true);
  }

  /// Reads and authenticates `<id>.pdf.enc`. Throws if missing or tampered.
  Future<List<int>> readDecryptedBytes(String id) async {
    final file = await _encFile(id);
    if (!file.existsSync()) {
      throw FileSystemException('Encrypted cached PDF not found', file.path);
    }
    final raw = await file.readAsBytes();
    if (raw.length < _nonceLength + _macLength) {
      throw const FormatException('Encrypted cache file is corrupted');
    }
    final nonce = raw.sublist(0, _nonceLength);
    final cipherText = raw.sublist(_nonceLength, raw.length - _macLength);
    final mac = Mac(raw.sublist(raw.length - _macLength));

    final key = await _getOrCreateKey();
    final box = SecretBox(cipherText, nonce: nonce, mac: mac);
    return _algorithm.decrypt(box, secretKey: key);
  }

  /// Decrypts `<id>.pdf.enc` into a temporary viewable file right before
  /// handing it to the phone's PDF viewer app.
  Future<String> writeTempViewFile(String id) async {
    final plainBytes = await readDecryptedBytes(id);
    final dir = await _tempViewDirProvider();
    final tempFile = File(p.join(dir.path, '${_safeId(id)}.pdf'));
    await tempFile.writeAsBytes(plainBytes, flush: true);
    return tempFile.path;
  }

  Future<void> deleteFile(String id) async {
    try {
      final enc = await _encFile(id);
      if (enc.existsSync()) await enc.delete();
    } catch (_) {}
    try {
      final dir = await _tempViewDirProvider();
      final temp = File(p.join(dir.path, '${_safeId(id)}.pdf'));
      if (temp.existsSync()) await temp.delete();
    } catch (_) {}
  }

  /// Deletes leftover temporary decrypted PDF files (called on app startup
  /// and after exports).
  Future<void> clearTempViews() async {
    try {
      final dir = await _tempViewDirProvider();
      if (dir.existsSync()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// Deletes ALL encrypted cached PDFs and temporary decrypted files.
  /// Pass [deleteKey] = `true` when deleting the user's account.
  Future<void> clearAll({bool deleteKey = false}) async {
    try {
      final enc = await _encryptedDirProvider();
      if (enc.existsSync()) await enc.delete(recursive: true);
    } catch (_) {}
    await clearTempViews();
    if (deleteKey) {
      try {
        await _keyStore.delete(_keyName);
      } catch (_) {}
    }
  }
}
