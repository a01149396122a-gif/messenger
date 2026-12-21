import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/backup/backup_crypto.dart';
import 'package:messenger/data/backup/backup_format.dart';

void main() {
  // ١٠ آلاف دورة في الاختبارات: نفس الكود، بس أسرع. الإنتاج ٢١٠ ألف.
  const int testIterations = 10000;
  final salt = Uint8List.fromList(List<int>.generate(16, (i) => i));

  test('نفس الباسورد والملح بيدّوا نفس المفتاح', () {
    final a = BackupCrypto.deriveKey('كلمة سر ١٢٣', salt, iterations: testIterations);
    final b = BackupCrypto.deriveKey('كلمة سر ١٢٣', salt, iterations: testIterations);
    expect(a, equals(b));
    expect(a.length, 32);
  });

  test('ملح مختلف بيدّي مفتاح مختلف', () {
    final other = Uint8List.fromList(List<int>.generate(16, (i) => 255 - i));
    final a = BackupCrypto.deriveKey('pass', salt, iterations: testIterations);
    final b = BackupCrypto.deriveKey('pass', other, iterations: testIterations);
    expect(a, isNot(equals(b)));
  });

  test('عدد دورات ضعيف بيترفض', () {
    expect(
      () => BackupCrypto.deriveKey('pass', salt, iterations: 100),
      throwsA(isA<CorruptBackupException>()),
    );
  });

  test('بصمة المفتاح بتفرّق بين مفتاحين', () {
    final a = BackupCrypto.deriveKey('pass1', salt, iterations: testIterations);
    final b = BackupCrypto.deriveKey('pass2', salt, iterations: testIterations);
    expect(BackupCrypto.keyCheck(a), isNot(equals(BackupCrypto.keyCheck(b))));
  });

  test('هيدر بعدد دورات ضخم بيترفض قبل ما يعلّق الجهاز', () {
    expect(
      () => BackupHeader.fromJson(<String, dynamic>{
        'v': 1,
        'kdf': 'pbkdf2-hmac-sha256',
        'cipher': 'aes-256-gcm',
        'iter': 5000000,
        'salt': 'AAAAAAAAAAAAAAAAAAAAAA==',
        'chunk': 262144,
        'created': '2026-12-21T00:00:00Z',
        'with_media': false,
        'check': 'x',
      }),
      throwsA(isA<CorruptBackupException>()),
    );
  });

  test('التشفير والفك بيرجّعوا نفس البيانات', () {
    final key = BackupCrypto.deriveKey('pass', salt, iterations: testIterations);
    final nonce = BackupCrypto.randomBytes(12);
    final aad = Uint8List.fromList(<int>[1, 2, 3]);
    final plain = Uint8List.fromList(utf8.encode('رسالة سرية جدًا' * 100));
    final ct = BackupCrypto.encryptChunk(
      key: key,
      nonce: nonce,
      aad: aad,
      plaintext: plain,
    );
    expect(ct.length, plain.length + 16, reason: 'GCM بيضيف ١٦ بايت tag');
    final back = BackupCrypto.decryptChunk(
      key: key,
      nonce: nonce,
      aad: aad,
      ciphertext: ct,
    );
    expect(back, equals(plain));
  });

  test('أي بايت يتغيّر في المشفّر بيفشل الفك', () {
    final key = BackupCrypto.deriveKey('pass', salt, iterations: testIterations);
    final nonce = BackupCrypto.randomBytes(12);
    final aad = Uint8List(0);
    final ct = BackupCrypto.encryptChunk(
      key: key,
      nonce: nonce,
      aad: aad,
      plaintext: Uint8List.fromList(utf8.encode('بيانات')),
    );
    final tampered = Uint8List.fromList(ct);
    tampered[0] ^= 0x01;
    expect(
      () => BackupCrypto.decryptChunk(
        key: key,
        nonce: nonce,
        aad: aad,
        ciphertext: tampered,
      ),
      throwsA(isA<CorruptBackupException>()),
    );
  });

  test('nonce مختلف بيفشل الفك', () {
    final key = BackupCrypto.deriveKey('pass', salt, iterations: testIterations);
    final aad = Uint8List(0);
    final ct = BackupCrypto.encryptChunk(
      key: key,
      nonce: BackupCrypto.randomBytes(12),
      aad: aad,
      plaintext: Uint8List.fromList(utf8.encode('بيانات')),
    );
    expect(
      () => BackupCrypto.decryptChunk(
        key: key,
        nonce: BackupCrypto.randomBytes(12),
        aad: aad,
        ciphertext: ct,
      ),
      throwsA(isA<CorruptBackupException>()),
    );
  });
}
