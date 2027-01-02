// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// «حالتي» بتفتح الحالة، مش شاشة نشر فاضية.
///
/// العيب: الخانة بتعرض «حالتي» (يعني هي شايفة حالة)، والدوسة بتعمل قراءة
/// تانية قبل ما تفتح. لو القراءة دي رجعت مفيهاش حالتي — تأخير لحظة بعد
/// النشر، RLS، أو فشل صامت — كان بيفتح شاشة «حالة جديدة» فاضية (٠/٧٠٠)،
/// والمستخدم مش قادر يشوف حالته خالص.
///
/// flutter test test/status_mine_stale_reload_test.dart
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

StatusFeed _feedWithMine() {
  final DateTime now = DateTime.now();
  return StatusFeed(
    items: <StatusItem>[
      StatusItem(
        id: 's1',
        userId: _me.id,
        kind: 'text',
        text: 'حالتي النهاردة',
        createdAt: now.subtract(const Duration(minutes: 3)),
        expiresAt: now.add(const Duration(hours: 23)),
      ),
    ],
    authors: <String, StatusAuthor>{
      _me.id: StatusAuthor(id: _me.id, displayName: _me.displayName),
    },
    mySeenIds: <String>{},
  );
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: home),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('القراءة التانية رجعت من غير حالتي: بيفتح الحالة مش النشر',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final FakeStatusRepository repo =
        FakeStatusRepository(feed: _feedWithMine());
    await tester.pumpWidget(_app(StatusTray(repository: repo, me: _me)));
    await tester.pumpAndSettle();

    // الخانة شايفة الحالة. القراءة اللي هتحصل عند الدوس هترجع فاضية
    // (نفس اللي بيحصل لما السيرفر يتأخر أو الحالة تختفي من القراءة).
    repo.setFeed(const StatusFeed.empty());

    await tester.tap(find.bySemanticsLabel('حالتي').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      find.byType(StatusViewerScreen),
      findsOneWidget,
      reason: 'الدوسة على «حالتي» لازم تفتح الحالة اللي الخانة كانت بتعرضها',
    );
    expect(
      find.byType(StatusComposerScreen),
      findsNothing,
      reason: 'شاشة النشر الفاضية هي العيب نفسه',
    );
  });

  testWidgets('مفيش حالة من الأساس: شاشة النشر هي الصح', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(StatusTray(
      repository: FakeStatusRepository(feed: const StatusFeed.empty()),
      me: _me,
    )));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('إضافة حالة'), findsWidgets);

    await tester.tap(find.bySemanticsLabel('إضافة حالة').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(StatusComposerScreen), findsOneWidget);
    expect(find.byType(StatusViewerScreen), findsNothing);
  });
}
