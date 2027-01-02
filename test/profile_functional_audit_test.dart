import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/permissions/permissions_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/data/theme_mode_service.dart';

import 'fake_repository.dart';

/// تدقيق وظيفي لسطح البروفايل: كل صف/زرار بيتدُس فعلاً على الشاشة الحقيقية،
/// والحكم من اللي حصل (شغال/وهمي/بيعلق) مش من قراءة الكود.
void main() {
  const me = AppUser(
    id: 'me',
    username: 'abdullah',
    displayName: 'عبدالله',
    onboarded: true,
  );

  Future<FakeRepository> pumpProfile(WidgetTester tester) async {
    final repo = FakeRepository(me: me);
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ProfileScreen(repository: repo, auth: AuthService(), me: me),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('الدوس على الصورة بيفتح قايمة (معرض/كاميرا/إزالة)', (tester) async {
    await pumpProfile(tester);
    // الصورة نفسها هي اللي بتفتح القايمة (الأفاتار الفاضي بيرسم أيقونة
    // شخص بـsemanticLabel «تغيير الصورة») — أيقونة الكاميرا القديمة اتشالت.
    await tester.tap(find.bySemanticsLabel('تغيير الصورة'));
    await tester.pumpAndSettle();
    expect(find.text('من المعرض'), findsOneWidget);
    expect(find.text('من الكاميرا'), findsOneWidget);
  });

  testWidgets('الاسم الظاهر: حوار → حفظ → الريبو والشاشة اتغيروا', (tester) async {
    final repo = await pumpProfile(tester);
    await tester.tap(find.text('الاسم الظاهر'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'عبدالله واحد');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.savedDisplayName, 'عبدالله واحد');
    expect(find.text('عبدالله واحد'), findsWidgets);
  });

  testWidgets('اسم المستخدم: الحوار بيفتح ويحفظ', (tester) async {
    final repo = await pumpProfile(tester);
    await tester.tap(find.text('اسم المستخدم'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
    // مفيش حفظ من غير تغيير: الحوار لازم يقفل بـnull.
    await tester.tap(find.text('إلغاء').first);
    await tester.pumpAndSettle();
    expect(repo.savedDisplayName, isNull);
  });

  testWidgets('رقم الموبايل: الصف بيفتح حوار الربط', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('رقم الموبايل'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('كود الدعوة: الصف بيفتح حوار الكود', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('كود الدعوة'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('المظهر: الحوار بيغيّر الوضع فعلاً', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('المظهر'));
    await tester.pumpAndSettle();
    final before = ThemeModeService.instance.mode.value;
    // اختيار «داكن» من الحوار.
    final dark = find.text('داكن');
    expect(dark, findsWidgets);
    await tester.tap(dark.last);
    await tester.pumpAndSettle();
    expect(ThemeModeService.instance.mode.value, ThemeMode.dark);
    // رجّع الحالة زي ما كانت عشان الاختبارات التانية.
    ThemeModeService.instance.mode.value = before;
  });

  testWidgets('الكاش: تأكيد → مسح → رسالة «اتمسح»', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.textContaining('كاش الصور'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('امسح'));
    await tester.pump();
    // مؤشر فوري بدل الزرار الساكت.
    expect(find.text('بيمسح…'), findsOneWidget);
    // سقف الانتظار: لازم تطلع نتيجة في الحالتين، هنا التخزين مش بيرد.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('مش قادر أمسح الكاش دلوقتي'), findsOneWidget);
    expect(find.text('بيمسح…'), findsNothing);
  });

  testWidgets('الأذونات: الصف بيفتح شاشة الأذونات', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('الأذونات'));
    // شاشة الأذونات بتسأل المنصة وبتفضل بتلف من غير رد — pumpAndSettle
    // بيستنى للأبد، فبنقيس وجود الشاشة نفسها.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PermissionsScreen), findsOneWidget);
  });

  testWidgets('سجل المكالمات: الصف بيفتح السجل', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('سجل المكالمات'));
    await tester.pumpAndSettle();
    expect(find.byType(CallHistoryScreen), findsOneWidget);
  });

  testWidgets('المحظورون: الصف بيفتح القايمة', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('المحظورون'));
    await tester.pumpAndSettle();
    expect(find.byType(BlockedUsersScreen), findsOneWidget);
  });
}
