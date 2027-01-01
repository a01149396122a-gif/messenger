import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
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

StatusFeed _feedWithLiveMine(DateTime realNow) => StatusFeed(
      items: <StatusItem>[
        StatusItem(
          id: 'mine-1',
          userId: _me.id,
          kind: 'text',
          text: 'حالتي السارية',
          createdAt: realNow.subtract(const Duration(minutes: 2)),
          expiresAt: realNow.add(const Duration(hours: 23)),
        ),
      ],
      authors: <String, StatusAuthor>{
        _me.id: StatusAuthor(id: _me.id, displayName: _me.displayName),
      },
      mySeenIds: <String>{},
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: home),
    );

Future<void> _pump(
  WidgetTester tester, {
  required DateTime Function() now,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(StatusPage(
    repository: FakeStatusRepository(feed: _feedWithLiveMine(DateTime.now())),
    me: _me,
    now: now,
  )));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('صف «حالتي» في تاب التحديثات بيفتح العارض مش النشر',
      (WidgetTester tester) async {
    final DateTime real = DateTime.now();
    await _pump(tester, now: () => real);

    expect(find.text('اضغط عشان تشوف حالتك'), findsOneWidget,
        reason: 'الصف لازم يعرف إن فيه حالة');
    await tester.tap(find.text('حالتي').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'نفس سلوك شريط الدردشات');
    expect(find.byType(StatusComposerScreen), findsNothing);
  });

  testWidgets('نفس الصف مع ساعة جهاز مقدّمة ٣ أيام لسه بيفتح العارض',
      (WidgetTester tester) async {
    final DateTime real = DateTime.now();
    await _pump(tester, now: () => real.add(const Duration(days: 3)));

    expect(find.text('اضغط عشان تشوف حالتك'), findsOneWidget);
    await tester.tap(find.text('حالتي').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(StatusViewerScreen), findsOneWidget);
    expect(find.byType(StatusComposerScreen), findsNothing);
  });
}
