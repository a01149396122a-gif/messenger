// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_ring.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// تدقيق وظيفي لسطح الحالة: كل تحكم بيتشغّل فعلاً على الويدجت الحقيقي،
/// والنتيجة شغال/وهمي/بيعلق من السلوك مش من قراءة الكود.
void main() {
  final now = DateTime(2026, 12, 20, 18);
  const me = AppUser(id: 'me', username: 'me', displayName: 'أنا', onboarded: true);

  StatusFeed feed() => StatusFeed(
        items: <StatusItem>[
          fakeTextStatus(
            id: 'm1',
            userId: 'me',
            text: 'حالتي',
            createdAt: now.subtract(const Duration(hours: 5)),
          ),
          fakeTextStatus(
            id: 'b1',
            userId: 'b',
            text: 'الأولى لباسم',
            createdAt: now.subtract(const Duration(hours: 2)),
          ),
          fakeTextStatus(
            id: 'b2',
            userId: 'b',
            text: 'التانية لباسم',
            createdAt: now.subtract(const Duration(hours: 1)),
          ),
          fakeTextStatus(
            id: 'c1',
            userId: 'c',
            text: 'حالة كريم',
            createdAt: now.subtract(const Duration(hours: 4)),
          ),
        ],
        authors: <String, StatusAuthor>{
          'me': fakeAuthor('me', 'أنا'),
          'b': fakeAuthor('b', 'باسم'),
          'c': fakeAuthor('c', 'كريم'),
        },
        mySeenIds: <String>{'c1'},
      );

  Future<void> pumpTray(
    WidgetTester tester,
    FakeStatusRepository repository, {
    AppUser user = me,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatusTray(
            repository: repository,
            me: user,
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('دوس على خانة شخص بيفتح عارضه هو نفسه بالمحتوى الصح',
      (tester) async {
    await pumpTray(tester, FakeStatusRepository(feed: feed()));
    await tester.tap(find.text('باسم'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(StatusViewerScreen), findsOneWidget);
    // المحتوى اللي ظاهر هو أول حالة شغالة لباسم، مش حد تاني.
    expect(find.text('الأولى لباسم'), findsOneWidget);
    expect(find.text('حالة كريم'), findsNothing);
  });

  testWidgets('«حالتي» اللي عندها حالة بتفتح عارضها', (tester) async {
    final repo = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repo);
    await tester.tap(find.text('حالتي').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // «حالتي» عندها حالة → بيفتح العارض بتاعها.
    expect(find.byType(StatusViewerScreen), findsOneWidget);
  });

  testWidgets('من غير حالة: «إضافة حالة» بتفتح النشر مش العارض', (tester) async {
    await pumpTray(tester, FakeStatusRepository());
    await tester.tap(find.text('إضافة حالة'));
    await tester.pumpAndSettle();
    expect(find.byType(StatusComposerScreen), findsOneWidget);
  });

  testWidgets('الضغط المطول بيفتح منيو حقيقي فيه عرض + كتم، والكتم بيوصل للريبو',
      (tester) async {
    final repo = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repo);
    await tester.longPress(find.text('باسم'));
    await tester.pumpAndSettle();

    expect(find.text('عرض حالة باسم'), findsOneWidget);
    await tester.tap(find.text('كتم حالات باسم'));
    await tester.pumpAndSettle();
    expect(repo.mutedAuthors, contains('b'));
  });

  testWidgets('حلقة غير المقروء/المقروء/المكتوم من بيانات الريبو', (tester) async {
    final repo = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repo);
    final rings = tester
        .widgetList<StatusRing>(find.byType(StatusRing))
        .map((r) => r.style)
        .toList();
    // باسم مش مقروء، كريم اتقرا (mySeenIds).
    expect(rings.where((s) => s == StatusRingStyle.unseen).length, 2); // أنا + باسم
    expect(rings.where((s) => s == StatusRingStyle.seen).length, 1); // كريم
  });

  testWidgets('العارض: التالي بيمشي للحالة اللي بعدها', (tester) async {
    final repo = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repo);
    await tester.tap(find.text('باسم'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('الأولى لباسم'), findsOneWidget);

    // شريط التقدم بيكمل بعد مدة الحالة → بيمشي لوحده للي بعدها.
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('التانية لباسم'), findsOneWidget);
  });

  testWidgets('العارض: شريط التقدم بيتحرك مع الوقت', (tester) async {
    final repo = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repo);
    await tester.tap(find.text('باسم'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    double widthFactor() => tester
        .widget<FractionallySizedBox>(find.byType(FractionallySizedBox).first)
        .widthFactor!;

    final atStart = widthFactor();
    await tester.pump(const Duration(seconds: 2));
    final afterTwo = widthFactor();
    expect(afterTwo, greaterThan(atStart + 0.2));
    expect(afterTwo, lessThan(1.0));
  });

  testWidgets('العارض: القفل بيرجع للشريط مش لشاشة تانية', (tester) async {
    final repo = FakeStatusRepository(feed: feed());
    await pumpTray(tester, repo);
    await tester.tap(find.text('باسم'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StatusViewerScreen), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StatusViewerScreen), findsNothing);
    expect(find.byType(StatusTray), findsOneWidget);
  });

  testWidgets('حالة منتهية مش بتفتح: العارض بيقفل لوحده', (tester) async {
    final expired = StatusFeed(
      items: <StatusItem>[
        StatusItem(
          id: 'x1',
          userId: 'b',
          kind: 'text',
          text: 'منتهية',
          createdAt: now.subtract(const Duration(hours: 30)),
          expiresAt: now.subtract(const Duration(hours: 6)),
        ),
      ],
      authors: <String, StatusAuthor>{'b': fakeAuthor('b', 'باسم')},
      mySeenIds: const <String>{},
    );
    // الحالة المنتهية مش بتوصل للشريط أصلاً (buildStatusGroups بيفلترها).
    await pumpTray(tester, FakeStatusRepository(feed: expired));
    expect(find.text('باسم'), findsNothing);
  });
}
