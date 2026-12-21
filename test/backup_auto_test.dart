import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/backup/backup_auto.dart';
import 'package:messenger/data/backup/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late BackupAutoService auto;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dir = await Directory.systemTemp.createTemp('rsl_auto_test_');
    auto = BackupAutoService(
      service: BackupService(iterations: 10000),
      dirProvider: () async => dir,
    );
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('مقفولة افتراضيًا: مفيش نسخة تلقائية', () async {
    expect(await auto.isEnabled(), isFalse);
    expect(await auto.maybeRun(includeMedia: false), isNull);
  });

  test('مفعّلة: بتاخد نسخة مرة واحدة في اليوم', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'draft_v1_u1_c1': 'مسودة',
    });
    await auto.enable('كلمة السر');
    final first = await auto.maybeRun(includeMedia: false);
    expect(first, isNotNull);
    expect(File(first!).existsSync(), isTrue);
    expect(await auto.lastBackupAt(), isNotNull);
    expect(await auto.lastBackupBytes(), greaterThan(0));

    final second = await auto.maybeRun(includeMedia: false);
    expect(second, isNull, reason: 'لسه ما عدّاش ٢٤ ساعة');
  });

  test('النسخة التلقائية بتتفتح بباسورد المستخدم', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'msgs_v2_u1_c1': jsonEncode(<Map<String, dynamic>>[
        <String, dynamic>{'id': 'm1', 'seq': 1, 'content': 'أهلاً'},
      ]),
    });
    await auto.enable('باسورد المستخدم');
    final file = await auto.maybeRun(includeMedia: false);
    expect(file, isNotNull);

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final service = BackupService(iterations: 10000);
    final result = await service.restore(
      sourcePath: file!,
      password: 'باسورد المستخدم',
      mediaDirOverride: Directory('${dir.path}/media'),
    );
    expect(result.addedMessages, 1);
  });

  test('النسخة اليدوية بتتسجل كآخر نسخة', () async {
    expect(await auto.lastBackupAt(), isNull);
    await auto.recordManualBackup(12345);
    expect(await auto.lastBackupAt(), isNotNull);
    expect(await auto.lastBackupBytes(), 12345);
  });

  test('التنظيف مايمسحش النسخة اليدوية', () async {
    for (var i = 0; i < 5; i++) {
      await File('${dir.path}/backup_2026-12-2${i}T00-00-00.000Z.rsbak')
          .writeAsString('x');
    }
    final manual = File('${dir.path}/rasael-backup-2026-12-01T00-00-00.rsbak');
    await manual.writeAsString('x');
    final kept = await auto.prune();
    expect(kept.length, 3);
    expect(await manual.exists(), isTrue);
  });

  test('الوسائط مقفولة افتراضيًا في اليومية', () async {
    expect(await auto.includesMedia(), isFalse);
    await auto.setIncludesMedia(true);
    expect(await auto.includesMedia(), isTrue);
  });

  test('بنسيب آخر ٣ نسخ بس', () async {
    for (var i = 0; i < 5; i++) {
      await File('${dir.path}/backup_2026-12-2${i}T00-00-00.000Z.rsbak')
          .writeAsString('x');
    }
    final kept = await auto.prune();
    expect(kept.length, 3);
    expect(kept.first.path, contains('2026-12-22'));
    expect(kept.last.path, contains('2026-12-24'));
  });

  test('القفل بيمسح المفتاح فمافيش نسخة تلقائية', () async {
    await auto.enable('pass');
    await auto.disable();
    expect(await auto.isEnabled(), isFalse);
    expect(await auto.maybeRun(includeMedia: false), isNull);
  });
}
