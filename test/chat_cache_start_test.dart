import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// من أين تبدأ المزامنة لما الكاش مش متطابق.
///
/// `rev_v1_` و`msgs_v2_` بيتكتبوا في وقتين مختلفين، فممكن الـrevision يفضل
/// موجود والرسايل تتمسح أو يفشل تحميلها. ساعتها لو المزامنة بدأت من
/// revision موجب، `watchMessages` بتفترض إن كل اللي قبله متخزّن، بتدخل فرع
/// «التعديلات بس»، وعمرها ما بتحمّل الصفحة الأولى — الشات يفضل فاضي للأبد.
Widget _chatApp(FakeRepository repo) => MaterialApp(
      theme: AppTheme.dark(),
      // سقف الشات لازم يغطي الرسايل المحفوظة في التست (seq 5): الكاش
      // بيفلتر أي رسالة فوق سقف الشات كأنها من حالة أحدث.
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat(seq: 5)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'u1';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  testWidgets('revision محفوظ والكاش فاضي: المزامنة تبدأ من صفر', (tester) async {
    // الـrevision على القرص، ومفيش رسايل محفوظة (اتمسحت أو فشل تحميلها).
    SharedPreferences.setMockInitialValues(<String, Object>{
      'rev_v1_u1_chat-1': 900,
    });
    final store = LocalMessageStore();
    expect(await store.load('chat-1'), isEmpty);
    expect(await store.loadRevision('chat-1'), 900);

    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1)]},
    );
    await tester.pumpWidget(_chatApp(repo));
    await tester.pumpAndSettle();

    expect(repo.lastWatchAfterRevision, 0);
    expect(repo.lastWatchAfterSeq, 0);
  });

  testWidgets('الكاش موجود: المزامنة تبدأ من الـrevision المحفوظ', (tester) async {
    LocalMessageStore.currentUser = 'u1';
    final store = LocalMessageStore();
    await store.save('chat-1', <ChatMessage>[
      ChatMessage(
        id: 'm1',
        chatId: 'chat-1',
        seq: 5,
        senderId: 'u2',
        content: 'قديمة',
        createdAt: DateTime(2026, 12, 20, 10),
        revision: 42,
      ),
    ]);
    await store.saveRevision('chat-1', 42);

    // الرسالة المحفوظة seq = 5، فسقف الشات لازم يبقى 5 كمان: السقف الأقل
    // بيفلترها كأنها من حالة أحدث، والكاش يطلع فاضي — وده مش اللي بنقيسه.
    final repo = FakeRepository(
      chats: [directChat(seq: 5)],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(_chatApp(repo));
    await tester.pumpAndSettle();

    expect(repo.lastWatchAfterRevision, 42);
    expect(repo.lastWatchAfterSeq, 5);
  });
}
