// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);

  testWidgets('فشل الكتم بيقول للمستخدم بدل ما الاستثناء يطير', (tester) async {
    final repo = FakeStatusRepository()..muteError = Exception('offline');
    final live = fakeTextStatus(
      id: 'l1',
      userId: 'a',
      text: 'حالة',
      createdAt: now.subtract(const Duration(hours: 1)),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: <StatusGroup>[
            StatusGroup(
              author: fakeAuthor('a', 'أحمد'),
              items: <StatusItem>[live],
              seenIds: <String>{},
            ),
          ],
          initialGroup: 0,
          repository: repo,
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 30),
          imageDuration: const Duration(seconds: 30),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // الشاشة بقت بتفتح القائمة بـ`AppMenuButton` (خلفية معتمة وراها)،
    // فمفيش `PopupMenuButton` في الشجرة — بنفتحها من التولتيب بتاعها.
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PopupMenuItem<String>), findsWidgets);
    await tester.tap(find.text('كتم حالات صاحب الحالة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('الكتم ماحصلش، جرّب تاني'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
