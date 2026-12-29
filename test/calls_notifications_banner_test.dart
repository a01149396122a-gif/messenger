// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بانر «الإشعارات متوقفة. تشغيل» فوق سجل المكالمات.
///
/// إذن الإشعارات بيتحقن، فالتست مش بيسأل النظام ولا بيفتح إعدادات: بيانات
/// محلية صناعية بس، مفيش شبكة ومفيش قناة منصة.

class _FakeCallRepository extends CallRepository {
  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      <CallSession>[
        CallSession(
          id: '1',
          chatId: 'chat-p1',
          callerId: 'p1',
          calleeId: 'me',
          status: CallStatus.missed,
          startedAt: DateTime(2026, 12, 28, 19, 52),
        ),
      ];

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      const <String, String>{'p1': 'سارة'};
}

Future<void> _pump(
  WidgetTester tester, {
  Future<bool?> Function()? notificationsAllowed,
  Future<void> Function()? enableNotifications,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: CallHistoryScreen(
      repository: _FakeCallRepository(),
      notificationsAllowed: notificationsAllowed,
      enableNotifications: enableNotifications,
    ),
  ));
  await tester.pumpAndSettle();
}

Finder get _banner => find.byKey(const Key('notifications-off-banner'));

void main() {
  testWidgets('الإذن مقفول: البانر بيظهر فوق القايمة بالنص وزرار تشغيل',
      (WidgetTester tester) async {
    await _pump(tester, notificationsAllowed: () async => false);

    expect(_banner, findsOneWidget);
    expect(find.text('الإشعارات متوقفة.'), findsOneWidget);
    expect(find.byKey(const Key('notifications-off-enable')), findsOneWidget);
    expect(find.text('تشغيل'), findsOneWidget);
    // فوق القايمة: أعلى من أول صف مكالمة.
    expect(tester.getRect(_banner).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('سارة')).top));
  });

  testWidgets('الإذن مفتوح: مفيش بانر', (WidgetTester tester) async {
    await _pump(tester, notificationsAllowed: () async => true);
    expect(_banner, findsNothing);
  });

  testWidgets('المنصة مش بتقول الحالة: مفيش بانر كدّاب',
      (WidgetTester tester) async {
    await _pump(tester, notificationsAllowed: () async => null);
    expect(_banner, findsNothing);
  });

  testWidgets('القفل بيخفي البانر في الجلسة دي وبس',
      (WidgetTester tester) async {
    await _pump(tester, notificationsAllowed: () async => false);
    expect(_banner, findsOneWidget);

    await tester.tap(find.byKey(const Key('notifications-off-dismiss')));
    await tester.pumpAndSettle();

    expect(_banner, findsNothing);
    // القايمة نفسها ما اتغيرتش.
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('«تشغيل» بينادي مسار الإذن، والبانر بيروح لما الإذن يتفتح',
      (WidgetTester tester) async {
    bool allowed = false;
    int asked = 0;
    await _pump(
      tester,
      notificationsAllowed: () async => allowed,
      enableNotifications: () async {
        asked++;
        allowed = true;
      },
    );
    expect(_banner, findsOneWidget);

    await tester.tap(find.byKey(const Key('notifications-off-enable')));
    await tester.pumpAndSettle();

    expect(asked, 1, reason: 'الزرار بيسلّم لمسار الإذن');
    expect(_banner, findsNothing, reason: 'الإذن بقى مفتوح فالتحذير مابقاش صح');
  });

  testWidgets('«تشغيل» من غير ما الإذن يتفتح: البانر بيفضل',
      (WidgetTester tester) async {
    await _pump(
      tester,
      notificationsAllowed: () async => false,
      enableNotifications: () async {
        // المستخدم رفض الحوار: الإذن لسه مقفول.
      },
    );

    await tester.tap(find.byKey(const Key('notifications-off-enable')));
    await tester.pumpAndSettle();

    expect(_banner, findsOneWidget);
  });
}
