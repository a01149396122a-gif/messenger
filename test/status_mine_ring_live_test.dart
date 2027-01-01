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

/// حالة سارية لصاحب الجهاز. `createdAt` جاي «من السيرفر» (وقت حقيقي)،
/// و`expiresAt` بعد ٢٣ ساعة منه.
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

Future<void> _pumpTray(
  WidgetTester tester, {
  required StatusFeed feed,
  required DateTime Function() now,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(StatusTray(
    repository: FakeStatusRepository(feed: feed),
    me: _me,
    now: now,
  )));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فيه حالة سارية ⟹ «حالتي» بتعرض الحلقة وتفتح العارض',
      (WidgetTester tester) async {
    final DateTime real = DateTime.now();
    await _pumpTray(
      tester,
      feed: _feedWithLiveMine(real),
      now: () => real,
    );

    // «حالتي» مش «إضافة حالة»: الخانة بتعكس وجود حالة.
    expect(find.text('حالتي'), findsWidgets);
    expect(find.text('إضافة حالة'), findsNothing);

    await tester.tap(find.bySemanticsLabel('حالتي').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(StatusViewerScreen), findsOneWidget);
    expect(find.byType(StatusComposerScreen), findsNothing);
  });

  testWidgets('ساعة الجهاز مقدّمة ٣ أيام: الحالة السارية لسه بتظهر',
      (WidgetTester tester) async {
    final DateTime real = DateTime.now();
    await _pumpTray(
      tester,
      feed: _feedWithLiveMine(real),
      // جهاز مضبوط على تاريخ متقدّم: قبل الإصلاح كانت الحالة بتتحسب منتهية
      // و«حالتي» ترجع «إضافة حالة» من غير حلقة.
      now: () => real.add(const Duration(days: 3)),
    );

    expect(find.text('حالتي'), findsWidgets);
    expect(find.text('إضافة حالة'), findsNothing);
  });

  testWidgets('مفيش حالة ⟹ «إضافة حالة» من غير حلقة', (WidgetTester tester) async {
    final DateTime real = DateTime.now();
    await _pumpTray(
      tester,
      feed: const StatusFeed.empty(),
      now: () => real,
    );

    expect(find.text('إضافة حالة'), findsWidgets);
    expect(find.text('حالتي'), findsNothing);
  });
}
