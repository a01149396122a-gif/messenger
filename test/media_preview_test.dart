import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_preview_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// شاشة المعاينة قبل الإرسال: صورة/فيديو + تعليق + إرسال.
void main() {
  Future<String?> pump(
    WidgetTester tester, {
    bool isVideo = false,
    int size = 250000,
  }) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    String? result;
    var returned = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await Navigator.of(context).push<String>(
                  MaterialPageRoute<String>(
                    builder: (_) => MediaPreviewScreen(
                      preview: const SizedBox(
                        width: 120,
                        height: 120,
                        child: Icon(Icons.image),
                      ),
                      name: 'صورة_1.jpg',
                      size: size,
                      isVideo: isVideo,
                    ),
                  ),
                );
                returned = true;
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaPreviewScreen), findsOneWidget);
    expect(returned, isFalse);
    return result;
  }

  testWidgets('بتعرض الاسم والحجم وخانة التعليق', (tester) async {
    await pump(tester);
    expect(find.text('صورة_1.jpg'), findsOneWidget);
    expect(find.textContaining('ك.ب'), findsOneWidget);
    expect(find.text('اكتب تعليق…'), findsOneWidget);
    expect(find.byTooltip('إلغاء'), findsOneWidget);
  });

  testWidgets('الإرسال بيرجّع التعليق', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    String? result;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await Navigator.of(context).push<String>(
                  MaterialPageRoute<String>(
                    builder: (_) => const MediaPreviewScreen(
                      preview: Icon(Icons.image),
                      name: 'صورة_1.jpg',
                      size: 250000,
                    ),
                  ),
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  شوف الصورة دي  ');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(MediaPreviewScreen), findsNothing);
    expect(result, 'شوف الصورة دي');
  });

  testWidgets('الإلغاء بيرجّع null', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    String? result = 'لسه';
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await Navigator.of(context).push<String>(
                  MaterialPageRoute<String>(
                    builder: (_) => const MediaPreviewScreen(
                      preview: Icon(Icons.image),
                      name: 'صورة_1.jpg',
                      size: 250000,
                    ),
                  ),
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إلغاء'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('الفيديو بيتكتب عليه فيديو', (tester) async {
    await pump(tester, isVideo: true, size: 3 * 1024 * 1024);
    expect(find.textContaining('فيديو'), findsWidgets);
    expect(find.textContaining('م.ب'), findsOneWidget);
  });

  testWidgets('دوستين في نفس اللحظة = إرسال واحد', (tester) async {
    // الحارس في الشاشة (`_sending`) والزرار بيقفل بعد أول دوسة. التست
    // بيدوس مرتين من غير ما يفصل بينهم فريم — أسوأ حالة ممكنة.
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var sends = 0;
    final Completer<void> never = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: MediaPreviewScreen(
        preview: const SizedBox(
          width: 120,
          height: 120,
          child: Icon(Icons.image),
        ),
        name: 'صورة_1.jpg',
        size: 2048,
        onSend: (String caption, ValueNotifier<double> progress) {
          sends++;
          return never.future;
        },
      ),
    ));
    await tester.pumpAndSettle();

    final send = find.byTooltip('إرسال');
    await tester.tap(send);
    await tester.tap(send, warnIfMissed: false);
    await tester.pump();

    expect(sends, 1);
  });
}
