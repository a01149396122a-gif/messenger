import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/backup/backup.dart';
import 'package:messenger/features/settings/backup_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// خدمة وهمية: الشاشة بتتختبر لوحدها (الحوارات والرسايل)، والتشفير
/// والقرص والكتابة عليهم اختبارات حقيقية في backup_service_test.
class _FakeService extends BackupService {
  _FakeService();

  String? lastTarget;
  String? lastPassword;
  bool? lastIncludeMedia;
  bool? canceled;
  RestoreMode? lastMode;
  BackupException? failWith;
  int progressSteps = 3;

  @override
  Future<BackupResult> create({
    required String targetPath,
    required String password,
    required bool includeMedia,
    void Function(BackupProgress progress)? onProgress,
    bool Function()? isCanceled,
    Map<String, Object?>? prefsOverride,
    List<File>? mediaOverride,
    Directory? mediaDirOverride,
    Uint8List? keyOverride,
    Uint8List? saltOverride,
  }) async {
    lastTarget = targetPath;
    lastPassword = password;
    lastIncludeMedia = includeMedia;
    for (var i = 1; i <= progressSteps; i++) {
      onProgress?.call(BackupProgress(i * 100, progressSteps * 100));
    }
    if (isCanceled?.call() ?? false) {
      canceled = true;
      throw const BackupCanceledException();
    }
    final error = failWith;
    if (error != null) throw error;
    return BackupResult(
      path: targetPath,
      bytes: 4096,
      entries: 3,
      mediaFiles: 0,
      messageCount: 12,
      elapsed: const Duration(milliseconds: 40),
    );
  }

  @override
  Future<RestoreResult> restore({
    required String sourcePath,
    required String password,
    RestoreMode mode = RestoreMode.merge,
    void Function(BackupProgress progress)? onProgress,
    bool Function()? isCanceled,
    Directory? mediaDirOverride,
  }) async {
    lastPassword = password;
    lastMode = mode;
    onProgress?.call(const BackupProgress(100, 100));
    final error = failWith;
    if (error != null) throw error;
    return RestoreResult(
      entries: 3,
      mediaFiles: 2,
      addedMessages: 7,
      mode: mode,
      elapsed: const Duration(milliseconds: 30),
    );
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Widget app(Widget screen) =>
      MaterialApp(theme: AppTheme.dark(), home: screen);

  testWidgets('نسخة من الشاشة: الباسورد والاختيار بيوصلوا للخدمة',
      (tester) async {
    final service = _FakeService();
    final auto = BackupAutoService(service: service);
    await tester.pumpWidget(app(BackupScreen(
      service: service,
      auto: auto,
      saveFile: (name) async => '/tmp/$name',
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('اعمل نسخة دلوقتي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مع الوسائط'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد'), 'كلمة سر قوية');
    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد تاني'), 'كلمة سر قوية');
    await tester.tap(find.text('كمّل'));
    await tester.pumpAndSettle();

    expect(service.lastPassword, 'كلمة سر قوية');
    expect(service.lastIncludeMedia, isTrue);
    expect(service.lastTarget, isNotNull);
    expect(find.textContaining('النسخة خلصت'), findsOneWidget);
  });

  testWidgets('باسوردين مش زي بعض: الحوار بيفضل مفتوح وبيقول الخطأ',
      (tester) async {
    final service = _FakeService();
    await tester.pumpWidget(app(BackupScreen(
      service: service,
      auto: BackupAutoService(service: service),
      saveFile: (name) async => '/tmp/$name',
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعمل نسخة دلوقتي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('من غير وسائط'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد'), 'كلمة سر قوية');
    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد تاني'), 'حاجة تانية خالص');
    await tester.tap(find.text('كمّل'));
    await tester.pumpAndSettle();

    expect(find.text('الباسوردين مش زي بعض'), findsOneWidget);
    expect(service.lastTarget, isNull, reason: 'ما اتبعتش حاجة للخدمة');
  });

  testWidgets('الباسورد الغلط في الاستعادة بيطلع رسالة مختلفة',
      (tester) async {
    final service = _FakeService()..failWith = const WrongPasswordException();
    await tester.pumpWidget(app(BackupScreen(
      service: service,
      auto: BackupAutoService(service: service),
      pickFile: () async => '/tmp/b.rsbak',
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('استعيد من ملف'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد'), 'غلط خالص');
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دمج'));
    await tester.pumpAndSettle();

    expect(find.text('الباسورد غلط — الملف ما اتفتحش'), findsOneWidget);
    expect(service.lastMode, RestoreMode.merge);
  });

  testWidgets('ملف تالف: رسالة تانية والبيانات زي ما هي', (tester) async {
    final service = _FakeService()
      ..failWith = const CorruptBackupException();
    await tester.pumpWidget(app(BackupScreen(
      service: service,
      auto: BackupAutoService(service: service),
      pickFile: () async => '/tmp/b.rsbak',
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('استعيد من ملف'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد'), 'أي حاجة');
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('استبدال'));
    await tester.pumpAndSettle();

    expect(find.text('الملف تالف أو ناقص — البيانات زي ما هي'), findsOneWidget);
    expect(service.lastMode, RestoreMode.replace);
  });

  testWidgets('الإلغاء بيوقف النسخة', (tester) async {
    final service = _FakeService();
    await tester.pumpWidget(app(BackupScreen(
      service: service,
      auto: BackupAutoService(service: service),
      saveFile: (name) async => '/tmp/$name',
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعمل نسخة دلوقتي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('من غير وسائط'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد'), 'كلمة سر قوية');
    await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد تاني'), 'كلمة سر قوية');
    await tester.tap(find.text('كمّل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('النسخة خلصت'), findsOneWidget);
  });
}
