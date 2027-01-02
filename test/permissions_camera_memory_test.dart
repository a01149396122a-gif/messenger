import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/status_media.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// مسار الكاميرا والملفات الكبيرة: رسائل واضحة بدل زرار ميّت أو كراش.
void main() {
  test('إذن الكاميرا المرفوض استثناء معروف مش null', () {
    // قبل كده كان بيرجع null = نفس نتيجة «المستخدم قفل من غير ما يصوّر»،
    // فالواجهة مكانتش بتقول أي حاجة.
    expect(const CameraPermissionDenied(), isA<Exception>());
  });

  testWidgets('ملف أكبر من الحد: رسالة عربية واضحة ومن غير نشر',
      (tester) async {
    final repository = FakeStatusRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusComposerScreen(
          repository: repository,
          // المنتقي بيرمي الحد قبل ما يقرا أي بايت — نفس اللي بيحصل في
          // _defaultPicker لما الملف يعدّي ١٥٠ ميجا.
          pickMedia: ({bool video = false}) async =>
              throw const StatusMediaTooLarge(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('الصورة أكبر من ١٥٠ ميجا'), findsOneWidget);
    expect(repository.publishedImages, isEmpty);
  });

  testWidgets('فيديو أكبر من الحد: الرسالة تقول «الفيديو» مش «الملف»',
      (tester) async {
    final repository = FakeStatusRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusComposerScreen(
          repository: repository,
          pickMedia: ({bool video = false}) async =>
              throw const StatusMediaTooLarge(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('إضافة فيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('الفيديو أكبر من ١٥٠ ميجا'), findsOneWidget,
        reason: 'النوع لازم ييجي من الزرار اللي اتضغط، مش من تخمين الحد');
    expect(repository.publishedImages, isEmpty);
  });

}
