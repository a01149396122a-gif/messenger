import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// قياسات الأداء اللي اتعملت في الجولة دي، مثبّتة كاختبار عشان ترجع
/// تنكسر لو حد رجّع الحساب التقيل أو الـsetState الغلط.
///
/// السيناريو: ١٠٠٠ رسالة في الشات.
///
/// | السيناريو                          | قبل (5bc172bb) | بعد |
/// |------------------------------------|----------------|-----|
/// | ٢٠ إيصال: نداءات build()           | ٢٠             | ٢٠  |
/// | ٢٠ إيصال: حسابات القايمة/الخريطة   | ٢٠             | ١   |
/// | ١٠٠ نسبة تنزيل: نداءات build()     | ١٠٠            | ٠   |
///
/// «حسابات القايمة» = [_ChatScreenState._computeDisplay] (نسخة [_visible] +
/// قلبها + لفة الألبومات + خريطة الصفوف بمفتاح نصي لكل صف).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpChat(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i < 1000; i++)
            message(
              id: 'm$i',
              chatId: 'chat-1',
              seq: i,
              senderId: i.isEven ? 'me' : 'friend',
              content: 'رسالة رقم $i',
            ),
          // رسالة صوتية في الآخر: هي الوحيدة اللي بتعرض مربع التنزيل
          // اليدوي (الصور بتعدّي على مسار تاني).
          ChatMessage(
            id: 'v1000',
            chatId: 'chat-1',
            seq: 1000,
            senderId: 'friend',
            content: '',
            type: 'voice',
            createdAt: DateTime(2026, 12, 20, 10, 30),
            metadata: const <String, dynamic>{
              'path': 'voice/a.m4a',
              'size': 1000,
              'duration': 5,
            },
          ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
  }

  State<ChatScreen> stateOf(WidgetTester tester) =>
      tester.state<State<ChatScreen>>(find.byType(ChatScreen));

  testWidgets('٢٠ إيصال مابيعملوش حساب القايمة غير مرة', (tester) async {
    await pumpChat(tester);
    final State<ChatScreen> state = stateOf(tester);
    final int builds0 = ChatScreen.debugBuildCount;
    final int displays0 = ChatScreen.debugDisplayBuilds;

    for (var i = 1; i <= 20; i++) {
      // ignore: avoid_dynamic_calls
      (state as dynamic).debugApplyReceipt(900 + i);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    final int builds = ChatScreen.debugBuildCount - builds0;
    final int displays = ChatScreen.debugDisplayBuilds - displays0;
    // الإيصال بيعيد بناء **التك نفسه** (شوف `read_ceiling_rebuild_test`)،
    // مش الشات كله. الصفر هنا هو المطلوب: أي رقم أكبر = رجوع الـsetState
    // اللي كان بيعيد رسم القايمة والهيدر والكومبوزر مع كل إيصال.
    expect(builds, 0,
        reason: 'الإيصالات لسه بتعيد بناء الشات كله');
    // مفتاح الحساب فيه ثانية واحدة من الساعة (عشان اللي وقته بيخلص)،
    // فدفعة إيصالات ممكن تقع على ثانيتين → سقف ٣ بدل ١.
    expect(displays, lessThanOrEqualTo(3),
        reason: 'حساب القايمة/الخريطة اتعمل $displays مرة بدل مرة واحدة');
  });

  testWidgets('نسب التنزيل مابتتعملش setState على الشات', (tester) async {
    await pumpChat(tester);
    final State<ChatScreen> state = stateOf(tester);
    // ignore: avoid_dynamic_calls
    (state as dynamic).debugStartManualDownload('v1000');
    await tester.pump();
    final int builds0 = ChatScreen.debugBuildCount;

    for (var i = 1; i <= 100; i++) {
      // ignore: avoid_dynamic_calls
      (state as dynamic).debugPumpDownloadProgress('v1000', i / 100);
      await tester.pump();
    }

    expect(ChatScreen.debugBuildCount - builds0, 0,
        reason: 'كل نسبة تنزيل لسه بتعيد بناء الشات كله');
  });
}
