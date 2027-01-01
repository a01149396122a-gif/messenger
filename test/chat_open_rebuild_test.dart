import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حارس: فتح المحادثة ما يعملش إعادات بناء كتير.
///
/// كل `setState` في شاشة المحادثة بيعيد بناء القايمة كلها، يعني رسم كل
/// الفقاعات الظاهرة من أول وجديد. تحميلات الفتح (النجمة، ردود الفعل،
/// المثبتة، الرايات، الحظر) كانت كل واحدة بتعمل setState لوحدها، فالفتح
/// كان بيدفع تمن الفقاعات ٤ مرات. الحارس ده بيمنع رجوعها.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'u1';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  testWidgets('فتح شات بكاش دافي: إعادات بناء قليلة', (WidgetTester tester) async {
    // كاش محلي جاهز: الفتح المفروض يعرضه على طول.
    //
    // بنكتب النص في prefs مباشرة بدل `store.save`: الحفظ بيحوّل لـisolate
    // فوق ٤٠ رسالة، والـisolate الحقيقي ما بيخلصش جوه ساعة الاختبار.
    final List<ChatMessage> cached = <ChatMessage>[
      for (int i = 1; i <= 60; i++)
        message(id: 'm$i', chatId: 'chat-1', seq: i, content: 'رسالة $i'),
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{
      'msgs_v2_u1_chat-1': jsonEncode(<Map<String, dynamic>>[
        for (final ChatMessage m in cached) m.toLocalJson(),
      ]),
      'rev_v1_u1_chat-1': 1000,
    });

    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': cached},
    );

    ChatScreen.debugBuildCount = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // ١) هيكل، ٢) الرسايل من الكاش، ٣) أول صفحة من «الشبكة» أو تجميع
    // التحميلات. أي رقم أكبر من كده معناه إن setState رجعت تتفرّق.
    expect(
      ChatScreen.debugBuildCount,
      lessThanOrEqualTo(4),
      reason: 'الشاشة اتبنت ${ChatScreen.debugBuildCount} مرة أثناء الفتح — '
          'كل بناء بيرسم الفقاعات الظاهرة من أول وجديد',
    );
  });
}
