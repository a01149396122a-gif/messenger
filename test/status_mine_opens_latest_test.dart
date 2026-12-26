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

/// حالتين لنفس الشخص: قديمة (من يومين) وجديدة. الترتيب جوه المجموعة من
/// الأقدم للأحدث، فالعارض لازم يفتح على الجديدة.
StatusFeed _feedWithTwoOfMine() {
  final DateTime now = DateTime.now();
  return StatusFeed(
    items: <StatusItem>[
      StatusItem(
        id: 'old',
        userId: _me.id,
        kind: 'text',
        text: 'حالة قديمة من ٢٥٣',
        createdAt: now.subtract(const Duration(hours: 20)),
        expiresAt: now.add(const Duration(hours: 4)),
      ),
      StatusItem(
        id: 'new',
        userId: _me.id,
        kind: 'text',
        text: 'الحالة اللي لسه نشرتها',
        createdAt: now.subtract(const Duration(minutes: 2)),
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

  testWidgets('«حالتي» بتفتح العارض على أحدث حالة مش الأقدم', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = FakeStatusRepository(feed: _feedWithTwoOfMine());
    await tester.pumpWidget(_app(StatusPage(repository: repo, me: _me)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حالتي').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // ignore: avoid_print
    print('viewer=${find.byType(StatusViewerScreen).evaluate().length} '
        'texts=${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).where((t) => t != null).toList()}');
    expect(find.text('الحالة اللي لسه نشرتها'), findsWidgets,
        reason: 'العارض لازم يبدأ من أحدث حالة');
    expect(find.text('حالة قديمة من ٢٥٣'), findsNothing,
        reason: 'الحالة القديمة مش أول حاجة تتعرض');
  });
}
