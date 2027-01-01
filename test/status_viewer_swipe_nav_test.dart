// عطل ٢٥٣: مفيش تنقّل حقيقي في عارض الحالة — السحب الأفقي مكانش بيعمل
// حاجة، واللمس على التلت اليمين/الشمال كان بيفسّر غلط لو العارض فاتح على
// حالة واحدة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 26, 12);

  StatusGroup groupWith(int count) => StatusGroup(
        author: const StatusAuthor(id: 'sara', displayName: 'سارة'),
        items: <StatusItem>[
          for (int i = 0; i < count; i++)
            fakeTextStatus(
              id: 's$i',
              userId: 'sara',
              text: 'حالة ${i + 1}',
              createdAt: now.subtract(Duration(minutes: 30 - i * 5)),
            ),
        ],
        seenIds: const <String>{},
      );

  Future<void> open(WidgetTester tester, StatusGroup group) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StatusViewerScreen(
                    groups: <StatusGroup>[group],
                    initialGroup: 0,
                    repository: FakeStatusRepository()..myId = 'me',
                    meId: 'me',
                    now: () => now,
                    textDuration: const Duration(seconds: 30),
                    imageDuration: const Duration(seconds: 30),
                  ),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('السحب لليسار بينقل للحالة اللي بعدها', (WidgetTester tester) async {
    await open(tester, groupWith(3));
    expect(find.text('حالة 1'), findsOneWidget);

    await tester.fling(find.byType(StatusViewerScreen), const Offset(-300, 0), 1200);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('حالة 2'), findsOneWidget);
    expect(find.byType(StatusViewerScreen), findsOneWidget);
  });

  testWidgets('السحب لليمين بيرجّع للحالة اللي قبلها', (WidgetTester tester) async {
    await open(tester, groupWith(3));

    await tester.fling(find.byType(StatusViewerScreen), const Offset(-300, 0), 1200);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('حالة 2'), findsOneWidget);

    await tester.fling(find.byType(StatusViewerScreen), const Offset(300, 0), 1200);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('حالة 1'), findsOneWidget);
  });
}
