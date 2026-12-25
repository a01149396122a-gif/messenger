import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «معلومات المحادثة»: ضبط مدة اختفاء الرسائل من مكانه زي واتساب،
/// والحفظ بيوصل للريبو فعلًا.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

Future<FakeRepository> _pump(WidgetTester tester, {int seconds = 0}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final FakeRepository repo = FakeRepository(
    me: _me,
    // الشاشة بتقرا المدة الحقيقية من السيرفر عند الفتح، فالريبو الوهمي
    // لازم يحمل نفس القيمة اللي الشاشة جات بيها — في التطبيق الشات ده
    // أصلًا هو نفس الصف اللي جاي من `chat_list`.
    chats: <ChatSummary>[directChat(disappearingSeconds: seconds)],
    messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
  );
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
    home: ChatInfoScreen(
      repository: repo,
      chat: directChat(disappearingSeconds: seconds),
      me: _me,
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('بيوري المدة الحالية', (WidgetTester tester) async {
    await _pump(tester, seconds: 604800);
    expect(find.text('معلومات المحادثة'), findsOneWidget);
    expect(find.text('الرسائل تختفي بعد ٧ أيام'), findsOneWidget);
  });

  testWidgets('اختيار ٢٤ ساعة بيوصل للريبو والصفحة بتتحدّث',
      (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    expect(find.text('مقفولة'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chat_info_disappearing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('disappearing_86400')));
    await tester.pumpAndSettle();
    expect(repo.calls.contains('setChatDisappearing:chat-1:86400'), isTrue,
        reason: 'المدة لازم توصل للسيرفر');
    expect(find.text('الرسائل تختفي بعد ٢٤ ساعة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرجوع لنفس القيمة ما بيندش السيرفر', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester, seconds: 86400);
    await tester.tap(find.byKey(const Key('chat_info_disappearing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('disappearing_86400')));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('setChatDisappearing')),
        isEmpty);
  });
}
