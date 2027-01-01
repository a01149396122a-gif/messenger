import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حالات سطح البروفايل: تحميل / فشل / نص طويل / 320 / مقياس 1.3.
class _SlowRepo extends FakeRepository {
  _SlowRepo({required this.pending}) : super();
  final Future<bool> pending;

  @override
  Future<bool> myPhoneLinked() => pending;
}

class _FailingRepo extends FakeRepository {
  @override
  Future<bool> myPhoneLinked() async => throw StateError('offline');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const me = AppUser(
    id: 'me',
    username: 'abdullah',
    displayName: 'عبدالله',
    onboarded: true,
  );

  const longMe = AppUser(
    id: 'me',
    username: 'abdullah_waheed_elmasry_2026',
    displayName: 'عبدالله محمد أحمد واحد الديب المصري الكبير',
    onboarded: true,
  );

  Future<void> pump(
    WidgetTester tester, {
    FakeRepository? repository,
    AppUser user = me,
    Size size = const Size(412, 1400),
    double scale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ProfileScreen(
          repository: repository ?? FakeRepository(me: user),
          auth: AuthService(),
          me: user,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('تحميل: صف الرقم بيقول «بيتأكد…» مش «اربطه»', (tester) async {
    final pending = Completer<bool>();
    await pump(tester, repository: _SlowRepo(pending: pending.future));
    expect(find.text('بيتأكد…'), findsOneWidget);
    expect(find.text('اربطه عشان تلاقي أصحابك'), findsNothing);
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('مربوط'), findsOneWidget);
  });

  testWidgets('فشل: الريبو بيرمي → نص واضح ومفيش استثناء سايب', (tester) async {
    await pump(tester, repository: _FailingRepo());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('مش قادر أتأكد دلوقتي'), findsOneWidget);
  });

  testWidgets('اسم طويل على 320 بمقياس 1.3: مفيش overflow', (tester) async {
    await pump(
      tester,
      user: longMe,
      size: const Size(320, 900),
      scale: 1.3,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(longMe.displayName), findsWidgets);
  });

  testWidgets('اسم مستخدم طويل: سطر واحد و«…» بدل الكسر في نص الكلمة',
      (tester) async {
    await pump(tester, user: longMe, size: const Size(320, 900), scale: 1.3);
    await tester.pumpAndSettle();
    final texts = tester
        .widgetList<Text>(find.textContaining('abdullah_waheed'))
        .toList();
    expect(texts, isNotEmpty);
    for (final text in texts) {
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
    }
  });
}
