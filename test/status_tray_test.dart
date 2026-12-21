import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/status/status_ring.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final now = DateTime(2026, 12, 20, 18);
  const me = AppUser(id: 'me', username: 'me', displayName: 'أنا', onboarded: true);

  StatusFeed feed() => StatusFeed(
        items: <StatusItem>[
          fakeTextStatus(id: 'm1', userId: 'me', text: 'حالتي', createdAt: now.subtract(const Duration(hours: 3))),
          fakeTextStatus(id: 'b1', userId: 'b', createdAt: now.subtract(const Duration(hours: 2))),
          fakeTextStatus(id: 'b2', userId: 'b', createdAt: now.subtract(const Duration(hours: 1))),
          fakeTextStatus(id: 'c1', userId: 'c', createdAt: now.subtract(const Duration(hours: 4))),
        ],
        authors: <String, StatusAuthor>{
          'me': fakeAuthor('me', 'أنا'),
          'b': fakeAuthor('b', 'باسم'),
          'c': fakeAuthor('c', 'كريم'),
        },
        mySeenIds: <String>{'c1'},
      );

  Future<void> pumpTray(WidgetTester tester, FakeStatusRepository repository) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatusTray(
            repository: repository,
            me: me,
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('بيعرض حالتي وحالات اللي عندي', (tester) async {
    final repository = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repository);

    // «حالتي» بتظهر في اسم العنصر وفي مصغّر الحالة جوه الدايرة.
    expect(find.text('حالتي'), findsWidgets);
    expect(find.text('باسم'), findsOneWidget);
    expect(find.text('كريم'), findsOneWidget);
    expect(repository.loadCalls, greaterThanOrEqualTo(1));
    // التنظيف على السيرفر (pg_cron) — العميل مابينضفش.
    expect(repository.cleanupCalls, 0);
  });

  testWidgets('الحلقة مليانة للي عنده غير مقروء، ورفيعة للمتشاف', (tester) async {
    final repository = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repository);

    final rings = tester.widgetList<StatusRing>(find.byType(StatusRing)).toList();
    // عنصر «حالتي» بيرسم مصغّر مش StatusRing، فأول حلقة = باسم (غير مقروء)
    // والتانية = كريم (متشاف).
    expect(rings[0].style, StatusRingStyle.unseen);
    expect(rings[1].style, StatusRingStyle.seen);
  });

  testWidgets('الضغط على حالة بيفتح العارض على نفس الشخص', (tester) async {
    final repository = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repository);

    await tester.tap(find.byType(StatusRing).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(StatusViewerScreen), findsOneWidget);
    // أول حالة عند باسم هي اللي بتتعرض
    expect(find.text('حالة'), findsWidgets);
  });

  testWidgets('الحلقة بتعرض أيقونة شخص لما مفيش صورة (مفيش حروف)',
      (tester) async {
    final repository = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repository);

    final rings = tester.widgetList<StatusRing>(find.byType(StatusRing)).toList();
    expect(rings[0].avatarUrl, isNull);
    expect(find.byIcon(Icons.person), findsWidgets);
    expect(find.text('ب'), findsNothing);
  });

  testWidgets('من غير حالات: بيظهر «حالتي» بس والزرار بيودّي للنشر', (tester) async {
    final repository = FakeStatusRepository();
    await pumpTray(tester, repository);

    expect(find.text('إضافة حالة'), findsOneWidget);
    expect(find.byType(StatusRing), findsOneWidget);

    await tester.tap(find.text('إضافة حالة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('حالة جديدة'), findsOneWidget);
  });

  testWidgets('بعد النشر: الضغط على «حالتي» بيفتح العارض مش المنشئ', (tester) async {
    final repository = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repository);

    // آخر «حالتي» = اسم العنصر تحت الحلقة (فيه واحدة كمان جوه المصغّر).
    await tester.tap(find.text('حالتي').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(StatusViewerScreen), findsOneWidget);
    expect(find.text('حالة جديدة'), findsNothing);
  });

  testWidgets('دوس مرتين بسرعة بيفتح منشئ واحد بس', (tester) async {
    final repository = FakeStatusRepository();
    await pumpTray(tester, repository);

    await tester.tap(find.text('إضافة حالة'));
    await tester.pump();
    // قبل ما الأنيميشن يخلص: دوسة تانية على نفس المكان.
    await tester.tapAt(tester.getCenter(find.byType(Scaffold).first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(StatusComposerScreen), findsOneWidget);
  });
}
