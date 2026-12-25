import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:medai_records/utils/encrypted_file_cache.dart';

class _InMemoryKeyStore implements SecureKeyStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);

  bool get isEmpty => _data.isEmpty;
}

void main() {
  late Directory encDir;
  late Directory tempDir;
  late _InMemoryKeyStore keyStore;
  late EncryptedFileCache cache;

  setUp(() async {
    encDir = await Directory.systemTemp.createTemp('medicare_enc_test_');
    tempDir = await Directory.systemTemp.createTemp('medicare_view_test_');
    keyStore = _InMemoryKeyStore();
    cache = EncryptedFileCache(
      keyStore: keyStore,
      encryptedDirProvider: () async => encDir,
      tempViewDirProvider: () async => tempDir,
    );
  });

  tearDown(() async {
    if (encDir.existsSync()) await encDir.delete(recursive: true);
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  test('encrypts bytes at rest and decrypts back identically', () async {
    final original = utf8.encode('%PDF-1.4 secret medical report content');
    await cache.writeEncryptedBytes('report-1', original);

    // Confirm raw file on disk does NOT contain plaintext.
    final encFile = File('${encDir.path}${Platform.pathSeparator}report-1.pdf.enc');
    expect(encFile.existsSync(), isTrue);
    final raw = await encFile.readAsBytes();
    expect(utf8.decode(raw, allowMalformed: true), isNot(contains('secret medical')));

    // Confirm decryption matches original bytes.
    final decrypted = await cache.readDecryptedBytes('report-1');
    expect(decrypted, original);

    // Confirm temp view file works.
    final viewPath = await cache.writeTempViewFile('report-1');
    expect(await File(viewPath).readAsBytes(), original);
  });

  test('uses a random nonce so identical PDFs produce different ciphertext',
      () async {
    final payload = utf8.encode('same report bytes');
    await cache.writeEncryptedBytes('a', payload);
    await cache.writeEncryptedBytes('b', payload);

    final rawA = await File('${encDir.path}${Platform.pathSeparator}a.pdf.enc')
        .readAsBytes();
    final rawB = await File('${encDir.path}${Platform.pathSeparator}b.pdf.enc')
        .readAsBytes();
    expect(rawA, isNot(rawB));
  });

  test('detects tampering via GCM authentication tag', () async {
    final payload = utf8.encode('untampered report');
    await cache.writeEncryptedBytes('tamper-test', payload);

    final encFile =
        File('${encDir.path}${Platform.pathSeparator}tamper-test.pdf.enc');
    final bytes = await encFile.readAsBytes();
    // Flip a single bit in the ciphertext.
    bytes[bytes.length ~/ 2] ^= 0x01;
    await encFile.writeAsBytes(bytes, flush: true);

    expect(
      () => cache.readDecryptedBytes('tamper-test'),
      throwsA(anything),
    );
  });

  test('clearAll deletes encrypted files, temp views, and optionally the key',
      () async {
    await cache.writeEncryptedBytes('r1', utf8.encode('pdf data'));
    await cache.writeTempViewFile('r1');
    expect(keyStore.isEmpty, isFalse);

    await cache.clearAll(deleteKey: false);
    expect(await cache.hasEncryptedFile('r1'), isFalse);
    expect(tempDir.existsSync(), isFalse);
    expect(keyStore.isEmpty, isFalse);

    await cache.clearAll(deleteKey: true);
    expect(keyStore.isEmpty, isTrue);
  });
}
