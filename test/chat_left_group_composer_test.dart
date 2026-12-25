import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الخروج من مجموعة **من شاشة المعلومات**: الكومبوزر لازم يتقفل.
///
/// العيب اللي التست ده بيحرسه (اتشاف على ١٩٩): الجروب اختفى من القايمة، بس
/// الكومبوزر فضل شغال (مايك/كاميرا/مرفقات/حقل «مراسلة»)، والإرسال بيرجّع خطأ
/// سيرفر. السبب إن القفل كان معلّق على نتيجة `pop(true)` من شاشة المعلومات
/// بس، وأي مسار تاني (شاشة معلومات متداخلة، خروج من جهاز تاني) كان بيعدّي.
///
/// الإصلاح: بعد الرجوع من المعلومات (وعند أي رسالة نظام) الشات بيسأل
/// `chat_members` نفسها، ولو مش عضو بيقفل الكومبوزر ويكتب السبب.
const ChatMemberInfo _owner = ChatMemberInfo(
  userId: 'owner',
  role: ChatRole.owner,
  username: 'sara',
  displayName: 'سارة',
);

const ChatMemberInfo _me = ChatMemberInfo(
  userId: 'me',
  role: ChatRole.admin,
  username: 'abdullah',
  displayName: 'عبدالله',
);

ChatSummary _group() => const ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: <ChatMemberInfo>[_owner, _me],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الخروج من شاشة المعلومات بيقفل الكومبوزر', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final chat = _group();
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(
        repository: repo,
        me: const AppUser(
          id: 'me',
          username: 'abdullah',
          displayName: 'عبدالله',
          onboarded: true,
        ),
        chat: chat,
      ),
    ));
    await tester.pumpAndSettle();

    // الكومبوزر شغال قبل الخروج.
    expect(find.text('مراسلة'), findsOneWidget);

    // هيدر المحادثة → معلومات المجموعة.
    await tester.tap(find.text('شلة الشغل').first);
    await tester.pumpAndSettle();
    expect(find.text('معلومات المجموعة'), findsOneWidget);

    // تاب الإعدادات → «مغادرة المجموعة».
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    // السيرفر شايف إنك مش عضو من اللحظة دي (زي ما بيحصل بعد `leaveChat`).
    repo.member = false;
    await tester.tap(find.text('مغادرة المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اخرج'));
    await tester.pumpAndSettle();

    // رجعنا للشات: الكومبوزر مقفول وبيقول السبب.
    expect(find.text('مراسلة'), findsNothing,
        reason: 'حقل الكتابة لازم يختفي بعد الخروج');
    expect(find.textContaining('انت مش عضو في المجموعة دي'), findsWidgets,
        reason: 'سطر «انت مش عضو» بدل الكومبوزر');
  });

  testWidgets('فتح شات مجموعة خرجت منها: الكومبوزر مقفول من أول لحظة',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final chat = _group();
    final repo = FakeRepository(chats: <ChatSummary>[chat])..member = false;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(
        repository: repo,
        me: const AppUser(
          id: 'me',
          username: 'abdullah',
          displayName: 'عبدالله',
          onboarded: true,
        ),
        chat: chat,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('مراسلة'), findsNothing);
    expect(find.textContaining('انت مش عضو في المجموعة دي'), findsWidgets);
  });
}
