// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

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

  testWidgets('الضغط على حلقة «حالتي» بيفتح العارض مش شاشة النشر',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(StatusTray(
      repository: FakeStatusRepository(feed: _feedWithMine()),
      me: _me,
    )));
    await tester.pumpAndSettle();

    // نص الحلقة نفسها: زر «حالتي» في شجرة الوصول.
    final ring = find.bySemanticsLabel('حالتي').first;
    await tester.tap(ring);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'لمسة حلقة «حالتي» لازم تفتح العارض');
    expect(find.byType(StatusComposerScreen), findsNothing,
        reason: 'زر «+» مكانش المفروض يخطف اللمسة من نص الحلقة');
  });

  testWidgets('زر «+» بيفتح شاشة النشر', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(StatusTray(
      repository: FakeStatusRepository(feed: _feedWithMine()),
      me: _me,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('إضافة حالة').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(StatusComposerScreen), findsOneWidget);
  });
}
