import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

/// التعديل لازم يوصل للكاش المحلي، مش للشاشة بس.
///
/// الباج اللي الاختبار ده بيحرسه: تعديل وانت أوفلاين كان بيبان على الشاشة
/// (ومحفوظ في الطابور صح)، لكن الكاش المحلي (`LocalMessageStore`) بيفضل
/// بالنص القديم. المستخدم يقفل الشات ويفتحه تاني → يلاقي النص القديم رجع،
/// ويفتكر إن التعديل ضاع، لحد ما الطابور يتفلش.
///
/// قبل الإصلاح `_editMessage` كان بيحدّث `_bySeq` وبس، و`_flushCacheSave`
/// عند القفل بيرجع على طول لأن مفيش تايمر حفظ متجدول.
class OfflineEditRepo extends FakeRepository {
  OfflineEditRepo({super.chats, super.messages});

  /// كل تعديل بيرمي كإن النت قطع.
  @override
  Future<void> editMessage({
    required String chatId,
    required String messageId,
    required String text,
  }) async {
    calls.add('editMessage:$messageId:$text');
    throw const SocketException('النت قطع');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = null;
  });

  tearDown(() {
    Outbox.instance.useStoreForTest(null);
    LocalMessageStore.currentUser = null;
  });

  testWidgets('تعديل أوفلاين بيتحفظ في الكاش: قفل وفتح الشات بيعرض النص الجديد',
      (tester) async {
    // لازم جوه جسم الاختبار: الطابور بيحتفظ بـ Future للترتيب في الزون
    // اللي اتنادى فيه، ولو اتنادى في setUp العمليات بتستنى للأبد.
    Outbox.instance.useStoreForTest(OutboxPrefsStore('edit_cache_test'));
    LocalMessageStore.currentUser = 'me';
    final repo = OfflineEditRepo(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'me',
            content: 'قبل التعديل',
            // الرسالة لازم تكون جوه نافذة التعديل (١٥ دقيقة)؛ التاريخ
            // الافتراضي في fake_repository ثابت فبقى قديم.
            createdAt: DateTime.now(),
          ),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    // الشات مفتوح شوية: الكاش بيتكتب زي أي استخدام عادي.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(
      (await LocalMessageStore().load('chat-1')).map((m) => m.content),
      <String>['قبل التعديل'],
    );

    await tester.longPress(find.textContaining('قبل التعديل'));
    await tester.pumpAndSettle();
    // «تعديل» بقى في قايمة «⋮» بتاعة شريط الأكشن.
    await tapMessageMenuLabel(tester, 'تعديل');
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'بعد التعديل',
    );
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    // الشاشة بتعرض الجديد، والتعديل اتحفظ في الطابور.
    expect(find.text('بعد التعديل'), findsOneWidget);
    expect(
      (await Outbox.instance.all()).where((e) => e.kind == 'edit').length,
      1,
    );

    // قفل الشات (زي ما المستخدم بيعمل) وبعدين نقرا الكاش.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(
      (await LocalMessageStore().load('chat-1')).map((m) => m.content),
      <String>['بعد التعديل'],
      reason: 'الكاش لازم ياخد التعديل وإلا النص القديم بيرجع بعد إعادة الفتح',
    );
  });
}
