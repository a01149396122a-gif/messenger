// «إضافة عضو» على «الرسائل المحفوظة»: كان بيظهر لصاحب المحفوظات (هو owner)،
// ولو ضاف حد السيرفر كان بيقبله — والعضو الجديد بيشوف كل اللي الشخص حفظه
// لنفسه (`is_chat_member`).
//
// الحماية الحقيقية على السيرفر (`supabase/patch_188_saved_flag.sql`)،
// والاختبار ده بيثبت إن الزرار مش بيظهر أصلًا في الواجهة — وإن المنع جاي
// من علامة `is_saved` مش من العنوان.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary _chat({required bool isSaved, required String title}) => ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: title,
      myRole: ChatRole.owner,
      seq: 4,
      isSaved: isSaved,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'ملاحظة',
      lastMessageAt: DateTime(2026, 12, 30, 9, 0),
    );

Future<void> _open(WidgetTester tester, ChatSummary chat) async {
  tester.view.physicalSize = const Size(720, 1600);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(chats: <ChatSummary>[chat]);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: GroupInfoScreen(repository: repo, chat: chat, me: repo.me),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('محفوظات: زرار «إضافة» مش موجود', (WidgetTester tester) async {
    await _open(tester, _chat(isSaved: true, title: 'ملاحظاتي'));
    expect(find.text('إضافة'), findsNothing,
        reason: 'زرار الإضافة ظاهر على محفوظات — ده تسريب بيانات');
  });

  testWidgets('المنع من العلامة مش من العنوان: جروب اسمه زي المحفوظات',
      (WidgetTester tester) async {
    await _open(tester, _chat(isSaved: false, title: 'ملاحظاتي'));
    expect(find.text('إضافة'), findsOneWidget,
        reason: 'جروب عادي — لازم الزرار يفضل موجود');
  });
}
