import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/backup/backup_crypto.dart';
import 'package:messenger/data/backup/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late BackupService service;

  // ١٠ آلاف دورة في الاختبار: نفس الكود، بس الاختبار يخلص في ثانية.
  BackupService build() => BackupService(iterations: 10000);

  String messages(List<int> seqs) => jsonEncode(<Map<String, dynamic>>[
        for (final seq in seqs)
          <String, dynamic>{
            'id': 'm$seq',
            'chat_id': 'c1',
            'seq': seq,
            'content': 'رسالة رقم $seq',
          },
      ]);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dir = await Directory.systemTemp.createTemp('rsl_backup_test_');
    service = build();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('نسخة كاملة بترجع الرسايل على جهاز تاني', () async {
    final target = File('${dir.path}/backup.rsbak');
    final created = await service.create(
      targetPath: target.path,
      password: 'كلمة سر قوية',
      includeMedia: false,
      prefsOverride: <String, Object?>{
        'msgs_v2_u1_c1': messages(<int>[1, 2, 3]),
        'draft_v1_u1_c1': 'مسودة',
        'chat_text_scale_v1': 1.15,
        'notif_sound_v1': false,
      },
    );
    expect(await target.exists(), isTrue);
    expect(created.entries, 4);
    expect(created.messageCount, 3);

    // جهاز تاني: مفيش أي بيانات محلية.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final restored = await service.restore(
      sourcePath: target.path,
      password: 'كلمة سر قوية',
      mediaDirOverride: Directory('${dir.path}/media2'),
    );
    expect(restored.entries, 4);

    final prefs = await SharedPreferences.getInstance();
    final list = jsonDecode(prefs.getString('msgs_v2_u1_c1')!) as List;
    expect(list.length, 3);
    expect(prefs.getString('draft_v1_u1_c1'), 'مسودة');
    expect(prefs.getDouble('chat_text_scale_v1'), 1.15);
    expect(prefs.getBool('notif_sound_v1'), isFalse);
  });

  test('الباسورد الغلط رسالة مختلفة عن الملف التالف، والبيانات ما بتتلمسش', () async {
    final target = File('${dir.path}/backup.rsbak');
    await service.create(
      targetPath: target.path,
      password: 'صح',
      includeMedia: false,
      prefsOverride: <String, Object?>{'draft_v1_u1_c1': 'مسودة'},
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'draft_v1_u1_c1': 'اللي على الجهاز',
    });

    await expectLater(
      service.restore(
        sourcePath: target.path,
        password: 'غلط',
        mediaDirOverride: Directory('${dir.path}/media2'),
      ),
      throwsA(isA<WrongPasswordException>()),
    );

    // الملف اتعدّل بايت واحد في النص.
    final bytes = await target.readAsBytes();
    bytes[bytes.length ~/ 2] ^= 0xff;
    await target.writeAsBytes(bytes);
    await expectLater(
      service.restore(
        sourcePath: target.path,
        password: 'صح',
        mediaDirOverride: Directory('${dir.path}/media2'),
      ),
      throwsA(isA<CorruptBackupException>()),
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('draft_v1_u1_c1'), 'اللي على الجهاز');
  });

  test('ملف مقطوع بيتقال عليه تالف', () async {
    final target = File('${dir.path}/backup.rsbak');
    await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: false,
      prefsOverride: <String, Object?>{
        'msgs_v2_u1_c1': messages(List<int>.generate(400, (i) => i + 1)),
      },
    );
    final bytes = await target.readAsBytes();
    await target.writeAsBytes(bytes.sublist(0, bytes.length - 100));
    await expectLater(
      service.restore(
        sourcePath: target.path,
        password: 'pass',
        mediaDirOverride: Directory('${dir.path}/media2'),
      ),
      throwsA(isA<CorruptBackupException>()),
    );
  });

  test('الاستعادة بترفض حقن جلسة أو إعدادات قفل من ملف متلاعب بيه', () async {
    final target = File('${dir.path}/backup.rsbak');
    await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: false,
      prefsOverride: <String, Object?>{
        'sb-abcdef-auth-token': '{"access_token":"مسروق"}',
        'app_lock_hash_v1': 'هاش',
        'draft_v1_u1_c1': 'مسودة',
      },
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await service.restore(
      sourcePath: target.path,
      password: 'pass',
      mediaDirOverride: Directory('${dir.path}/media2'),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('sb-abcdef-auth-token'), isNull);
    expect(prefs.getString('app_lock_hash_v1'), isNull);
    expect(prefs.getString('draft_v1_u1_c1'), 'مسودة');
  });

  test('الدمج بيضيف الناقص ويسيب الأحدث اللي على الجهاز', () async {
    final target = File('${dir.path}/backup.rsbak');
    await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: false,
      prefsOverride: <String, Object?>{
        'msgs_v2_u1_c1': messages(<int>[1, 2]),
      },
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'msgs_v2_u1_c1': messages(<int>[1, 2, 3]),
      'rev_v1_u1_c1': 42,
    });
    final result = await service.restore(
      sourcePath: target.path,
      password: 'pass',
      mediaDirOverride: Directory('${dir.path}/media2'),
    );
    final prefs = await SharedPreferences.getInstance();
    final list = jsonDecode(prefs.getString('msgs_v2_u1_c1')!) as List;
    expect(list.length, 3, reason: 'الرسالة ٣ اللي على الجهاز ما بتتمسحش');
    expect(result.addedMessages, 0);
    expect(prefs.getInt('rev_v1_u1_c1'), 42);
  });

  test('الاستبدال بيمسح المحلي ويحط اللي في الملف', () async {
    final target = File('${dir.path}/backup.rsbak');
    await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: false,
      prefsOverride: <String, Object?>{
        'msgs_v2_u1_c1': messages(<int>[1, 2]),
      },
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'msgs_v2_u1_c1': messages(<int>[1, 2, 3]),
      'draft_v1_u1_c1': 'مسودة الجهاز',
    });
    await service.restore(
      sourcePath: target.path,
      password: 'pass',
      mode: RestoreMode.replace,
      mediaDirOverride: Directory('${dir.path}/media2'),
    );
    final prefs = await SharedPreferences.getInstance();
    final list = jsonDecode(prefs.getString('msgs_v2_u1_c1')!) as List;
    expect(list.length, 2);
    expect(prefs.getString('draft_v1_u1_c1'), isNull);
  });

  test('التقدم بيزيد لحد ١٠٠٪', () async {
    final target = File('${dir.path}/backup.rsbak');
    final progress = <double>[];
    await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: false,
      onProgress: (p) => progress.add(p.fraction),
      prefsOverride: <String, Object?>{
        'msgs_v2_u1_c1': messages(List<int>.generate(3000, (i) => i + 1)),
      },
    );
    expect(progress, isNotEmpty);
    expect(progress.last, 1.0);
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
  });

  test('الإلغاء مابيسيبش ملف نص-نص', () async {
    final target = File('${dir.path}/backup.rsbak');
    await expectLater(
      service.create(
        targetPath: target.path,
        password: 'pass',
        includeMedia: false,
        isCanceled: () => true,
        prefsOverride: <String, Object?>{
          'msgs_v2_u1_c1': messages(List<int>.generate(5000, (i) => i + 1)),
        },
      ),
      throwsA(isA<BackupCanceledException>()),
    );
    expect(await target.exists(), isFalse);
    expect(await File('${target.path}.part').exists(), isFalse);
  });

  test('الميديا بتدخل النسخة وبترجع على جهاز تاني', () async {
    final media1 = Directory('${dir.path}/media1')..createSync();
    final media2 = Directory('${dir.path}/media2');
    await File('${media1.path}/a1b2').writeAsBytes(List<int>.filled(2048, 7));
    await File('${media1.path}/c3d4').writeAsBytes(List<int>.filled(1024, 9));

    final target = File('${dir.path}/backup.rsbak');
    final created = await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: true,
      mediaDirOverride: media1,
      prefsOverride: <String, Object?>{'draft_v1_u1_c1': 'x'},
    );
    expect(created.mediaFiles, 2);

    final restored = await service.restore(
      sourcePath: target.path,
      password: 'pass',
      mediaDirOverride: media2,
    );
    expect(restored.mediaFiles, 2);
    expect(await File('${media2.path}/a1b2').length(), 2048);
    expect(await File('${media2.path}/c3d4').length(), 1024);
  });

  test('ملف ميديا كبير بيتنقل صح (بيتقرا في قطع)', () async {
    final media1 = Directory('${dir.path}/media1')..createSync();
    final media2 = Directory('${dir.path}/media2');
    final big = List<int>.generate(3 * 1024 * 1024, (i) => i % 251);
    await File('${media1.path}/big').writeAsBytes(big);

    final target = File('${dir.path}/backup.rsbak');
    await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: true,
      mediaDirOverride: media1,
      prefsOverride: <String, Object?>{'draft_v1_u1_c1': 'x'},
    );
    await service.restore(
      sourcePath: target.path,
      password: 'pass',
      mediaDirOverride: media2,
    );
    final back = await File('${media2.path}/big').readAsBytes();
    expect(back.length, big.length);
    expect(back.sublist(0, 1000), equals(big.sublist(0, 1000)));
    expect(back.sublist(big.length - 1000), equals(big.sublist(big.length - 1000)));
  });

  test('الإلغاء في نص الميديا مابيسيبش ملف', () async {
    final media1 = Directory('${dir.path}/media1')..createSync();
    await File('${media1.path}/big').writeAsBytes(
      List<int>.generate(2 * 1024 * 1024, (i) => i % 200),
    );
    final target = File('${dir.path}/backup.rsbak');
    var calls = 0;
    await expectLater(
      service.create(
        targetPath: target.path,
        password: 'pass',
        includeMedia: true,
        mediaDirOverride: media1,
        prefsOverride: <String, Object?>{'draft_v1_u1_c1': 'x'},
        isCanceled: () => ++calls > 2,
      ),
      throwsA(isA<BackupCanceledException>()),
    );
    expect(await target.exists(), isFalse);
    expect(await File('${target.path}.part').exists(), isFalse);
  });

  test('resolveTarget بيرجّع المكان المطلوب لو قابل للكتابة', () async {
    final wanted = '${dir.path}/sub/out.rsbak';
    final resolved = await service.resolveTarget(wanted, 'out.rsbak');
    expect(resolved, wanted);
  });

  test('نص الرسايل مش موجود في الملف المشفّر', () async {
    final target = File('${dir.path}/backup.rsbak');
    const secret = 'الرسالة السرية اللي محدش يشوفها';
    await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: false,
      prefsOverride: <String, Object?>{
        'msgs_v2_u1_c1': jsonEncode(<Map<String, dynamic>>[
          <String, dynamic>{'id': 'm1', 'seq': 1, 'content': secret},
        ]),
      },
    );
    final bytes = await target.readAsBytes();
    expect(String.fromCharCodes(bytes).contains(secret), isFalse);
    expect(String.fromCharCodes(bytes).contains('msgs_v2_'), isFalse);
  });

  test('ألف رسالة: الحجم والزمن', () async {
    final target = File('${dir.path}/backup.rsbak');
    final big = jsonEncode(<Map<String, dynamic>>[
      for (var i = 1; i <= 1000; i++)
        <String, dynamic>{
          'id': 'm$i',
          'chat_id': 'c1',
          'seq': i,
          'sender_id': 'u1',
          'content': 'رسالة تجريبية رقم $i فيها كلام عادي زي الشات',
          'created_at': '2026-12-21T10:00:00.000Z',
        },
    ]);
    final created = await service.create(
      targetPath: target.path,
      password: 'pass',
      includeMedia: false,
      prefsOverride: <String, Object?>{'msgs_v2_u1_c1': big},
    );
    // ignore: avoid_print
    print('BACKUP_1000 bytes=${created.bytes} ms=${created.elapsed.inMilliseconds}');

    final watch = Stopwatch()..start();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final restored = await service.restore(
      sourcePath: target.path,
      password: 'pass',
      mediaDirOverride: Directory('${dir.path}/media2'),
    );
    watch.stop();
    // ignore: avoid_print
    print('RESTORE_1000 ms=${watch.elapsedMilliseconds} msgs=${restored.addedMessages}');
    expect(restored.addedMessages, 1000);
  });
}
