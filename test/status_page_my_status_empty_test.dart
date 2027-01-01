import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

StatusFeed _feedWithMyStatus() {
  final DateTime now = DateTime.now();
  return StatusFeed(
    items: <StatusItem>[
      StatusItem(
        id: 's1',
        userId: _me.id,
        kind: 'text',
        text: 'حالتي',
        createdAt: now.subtract(const Duration(minutes: 5)),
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

  test('buildStatusGroups بترجّع الحالة الشخصية في mine', () {
    final DateTime now = DateTime.now();
    final StatusFeed feed = _feedWithMyStatus();
    final built = buildStatusGroups(
      items: feed.items,
      authors: feed.authors,
      mySeenIds: feed.mySeenIds,
      meId: _me.id,
      now: now,
    );
    expect(built.mine, isNotNull);
    expect(built.mine!.items.length, 1);
    expect(built.others, isEmpty);
  });

  testWidgets('حالتي موجودة = مفيش رسالة مفيش حالات',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(StatusPage(
      repository: FakeStatusRepository(feed: _feedWithMyStatus()),
      me: _me,
    )));
    await tester.pumpAndSettle();

    expect(find.text('حالتي'), findsWidgets);
    expect(find.textContaining('مفيش حالات'), findsNothing,
        reason: 'عندي حالة — التبويب مش فاضي');
  });

  testWidgets('صف حالتي بيفتح العارض', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(StatusPage(
      repository: FakeStatusRepository(feed: _feedWithMyStatus()),
      me: _me,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حالتي').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'حالتي لازم تفتح العارض لما يكون فيه حالة');
  });
}
