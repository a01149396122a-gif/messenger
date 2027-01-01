import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);

  StatusGroup groupOf(List<StatusItem> items) => StatusGroup(
        author: fakeAuthor('a', 'أحمد'),
        items: items,
        seenIds: <String>{},
      );

  Future<void> open(
    WidgetTester tester,
    List<StatusGroup> groups,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StatusViewerScreen(
                        groups: groups,
                        initialGroup: 0,
                        repository: FakeStatusRepository(),
                        meId: 'me',
                        now: () => now,
                        textDuration: const Duration(seconds: 5),
                        imageDuration: const Duration(seconds: 5),
                      ),
                    ),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('الحالة المنتهية بتتخطى والعارض بيفتح على الشغالة', (tester) async {
    final expired = fakeTextStatus(
      id: 'e1',
      userId: 'a',
      text: 'منتهية',
      createdAt: now.subtract(const Duration(hours: 30)),
    );
    final live = fakeTextStatus(
      id: 'l1',
      userId: 'a',
      text: 'شغالة',
      createdAt: now.subtract(const Duration(hours: 1)),
    );

    await open(tester, <StatusGroup>[groupOf(<StatusItem>[expired, live])]);

    expect(find.text('شغالة'), findsOneWidget);
    expect(find.text('منتهية'), findsNothing);
  });

  testWidgets('لو كل الحالات منتهية العارض بيقفل', (tester) async {
    final expired = fakeTextStatus(
      id: 'e1',
      userId: 'a',
      text: 'منتهية',
      createdAt: now.subtract(const Duration(hours: 30)),
    );

    await open(tester, <StatusGroup>[groupOf(<StatusItem>[expired])]);
    await tester.pumpAndSettle();

    expect(find.byType(StatusViewerScreen), findsNothing);
  });
}
