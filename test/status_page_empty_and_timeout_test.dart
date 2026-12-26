import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

/// قراءة ما بترجعش أبدًا: بتحاكي طلب شبكة معلّق.
class _HangingRepo extends FakeStatusRepository {
  @override
  Future<StatusFeed> loadFeed() => Completer<StatusFeed>().future;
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

  testWidgets('تبويب التحديثات وهو فاضي بيقول «مفيش تحديثات»',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(StatusPage(
      repository: FakeStatusRepository(),
      me: _me,
    )));
    await tester.pumpAndSettle();

    expect(find.textContaining('مفيش تحديثات من جهات اتصالك'), findsOneWidget,
        reason: 'شاشة فاضية من غير رسالة مش مفهومة');
  });

  testWidgets('قراءة معلّقة بتتحوّل لخطأ بزرار «جرّب تاني» مش سبينر أبدي',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(StatusPage(
      repository: _HangingRepo(),
      me: _me,
      loadTimeout: const Duration(milliseconds: 50),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أجيب الحالات'), findsOneWidget,
        reason: 'المستخدم لازم يشوف فشل واضح بدل شاشة فاضية');
    expect(find.text('جرّب تاني'), findsWidgets);
  });
}
