// رسالة بتضرب حد السرعة لازم تحتفظ بسياقها: لقطة الرد لازم تفضل معاها في
// الطابور، وتوصل للسيرفر لما تتبعت بعدين. فرع الـ429 كان بيحفظ الصف من
// غير `metadata`، فالرد كان بيتبعت كرسالة عادية ويلغي الاقتباس.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/reply_snapshot.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

class _MemoryStore implements OutboxStore {
  String? raw;
  @override
  Future<String?> read() async => raw;
  @override
  Future<void> write(String data) async => raw = data;
  @override
  Future<void> clear() async => raw = null;
  @override
  Future<void> quarantine() async => raw = null;
}

/// أول إرسال بيرفض بحد سرعة (٥٣٤٠٠)، وبعده بينجح ويسجّل الميتاداتا اللي
/// وصلته — عشان نتأكد إن السياق مش ضاع في الطريق.
class _RateLimitRepo extends FakeRepository {
  _RateLimitRepo({
    required super.chats,
    required super.messages,
  });

  final List<Map<String, dynamic>?> sentMetadata = <Map<String, dynamic>?>[];
  bool refused = false;

  @override
  Future<ChatMessage?> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
    String? clientMsgId,
    String type = 'text',
    Map<String, dynamic>? metadata,
    String? replyTo,
  }) async {
    calls.add('sendMessage:$text');
    if (!refused) {
      refused = true;
      throw PostgrestException(
        message: 'rate limit exceeded',
        code: '53400',
        details: <String, dynamic>{'retry_after_seconds': 1},
      );
    }
    sentMetadata.add(metadata);
    return ChatMessage(
      id: 'srv-$text',
      chatId: chatId,
      seq: 99,
      senderId: senderId,
      content: text,
      createdAt: DateTime.now(),
      metadata: metadata,
      replyTo: replyTo,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('رد بيضرب ٤٢٩: لقطة الرد بتفضل مع الصف وتوصل للسيرفر',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await Outbox.instance.useUser('me');
    Outbox.instance.useStoreForTest(_MemoryStore());

    final _RateLimitRepo repo = _RateLimitRepo(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأصلية'),
        ],
      },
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
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }

    // رد على الرسالة الأصلية.
    await tester.longPress(find.text('الرسالة الأصلية').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('رد على الرسالة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ردي على الأصل');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).last);
    await tester.pumpAndSettle();

    // الرسالة في الطابور، **ومعاها لقطة الرد**.
    final List<OutboxItem> pending = await Outbox.instance.forChat('chat-1');
    expect(pending, hasLength(1), reason: 'حد السرعة = مستحقة، مش فاشلة');
    final Map<String, dynamic>? meta = pending.single.metadata;
    expect(meta, isNotNull, reason: 'السياق لازم يتحفظ مع الصف');
    final Object? snap = meta![replySnapshotKey];
    expect(snap, isA<Map<String, dynamic>>(),
        reason: 'لقطة الرد لازم تكون في الميتاداتا');
    expect((snap! as Map<String, dynamic>)['id'], 'm1');

    // وبعد ما تتبعت، نفس اللقطة توصل للسيرفر.
    await Outbox.instance.makeAllDue();
    await OutboxFlusher.flush(repository: repo, uid: 'me');
    expect(repo.sentMetadata, hasLength(1));
    expect(repo.sentMetadata.single?[replySnapshotKey], isA<Map<String, dynamic>>(),
        reason: 'الرد يوصل السيرفر وهو لسه رد، مش رسالة عادية');
  });
}
