import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/design/app_icons.dart';
import 'package:messenger/widgets/design/app_chevron.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// بوابة «الشكل بيعمل شغل»: كل عنصر اتغيّر شكله في مراجعة العيوب بيتداس
/// عليه هنا، والاختبار بيتأكد من النتيجة الحقيقية (شاشة اتفتحت، دالة
/// اتنفذت، إجراء اشتغل) — مش إن الأيقونة اترسمت.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget app(Widget screen) => MaterialApp(theme: AppTheme.dark(), home: screen);

  testWidgets('صف الإعدادات بسهم جديد بيفتح نفس الشاشة', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(
        SettingsScreen(repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();

    // السهم الجديد (AppChevron) بدل أيقونة Material، والصف لسه بيفتح.
    expect(find.byType(AppChevron), findsWidgets);
    await tester.tap(find.text('الخصوصية'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacySettingsScreen), findsOneWidget);
  });

  testWidgets('تسجيل الخروج آخر جروب الحساب ولسه بينفّذ الخروج',
      (tester) async {
    final repo = FakeRepository();
    var signedOut = 0;
    await tester.pumpWidget(app(SettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      onSignOut: () async => signedOut++,
    )));
    await tester.pumpAndSettle();

    // مكانه: آخر صف في جروب «التطبيق»، مش جوه «المساعدة ومعلومات التطبيق».
    final logout = find.text('تسجيل الخروج');
    expect(logout, findsOneWidget);
    final logoutY = tester.getCenter(logout).dy;
    final chatsY = tester.getCenter(find.text('المحادثات')).dy;
    expect(logoutY, greaterThan(chatsY));

    // والسهم اتشال منه، لكن الإجراء نفسه زي ما هو.
    await tester.ensureVisible(logout);
    await tester.pumpAndSettle();
    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(signedOut, 1);
  });

  testWidgets('شريط الحالات الفاشل بيسكت ومش بيرسم شريط خطأ',
      (tester) async {
    final repo = FakeStatusRepository()..loadError = Exception('boom');
    await tester.pumpWidget(app(Scaffold(
      body: StatusTray(repository: repo, me: FakeRepository().me),
    )));
    await tester.pumpAndSettle();

    expect(find.text('تعذّر تحميل الحالات'), findsNothing);
    expect(find.text('جرّب تاني'), findsNothing);
    // وفضل إنه حاول يقرا فعلًا — يعني مش معطّل.
    expect(repo.loadCalls, greaterThan(0));
  });


  /// قايمة المحادثات بتفتح حوار إذن الإشعارات في الاختبار (مفيش بلجن).
  /// بنقفله قبل أي ضغطة، وإلا الحاجز بياكل اللمسة والاختبار بيفشل لسبب غلط.
  Future<void> dismissPermissionDialog(WidgetTester tester) async {
    final later = find.text('مش دلوقتي');
    if (later.evaluate().isNotEmpty) {
      await tester.tap(later);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('أيقونات هيدر القايمة: النجمة بتفتح المحفوظات', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(ChatListScreen(repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();
    await dismissPermissionDialog(tester);

    // الأيقونة اتغيّرت لمفتاح AppIcons، لكن الضغط لسه بيفتح نفس الشاشة.
    await tester.tap(find.byTooltip('المحفوظات'));
    await tester.pumpAndSettle();
    expect(find.byType(StarredScreen), findsOneWidget);
  });

  testWidgets('أيقونة البروفايل في الهيدر بتفتح البروفايل', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(ChatListScreen(repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();
    await dismissPermissionDialog(tester);

    await tester.tap(find.byTooltip('بروفايلك'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('صف البروفايل بسهم جديد بيفتح شاشته', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(ProfileScreen(repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();

    expect(find.byType(AppChevron), findsWidgets);
    final blocked = find.text('المحظورون');
    await tester.ensureVisible(blocked);
    await tester.pumpAndSettle();
    await tester.tap(blocked);
    await tester.pumpAndSettle();
    expect(find.byType(BlockedUsersScreen), findsOneWidget);
  });
}
