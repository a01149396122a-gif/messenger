import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// فقاعة «بتتبعت» (ساعة) ما ينفعش تعيش بعد ما الرسالة تبقى محسومة.
///
/// العيب اللي الاختبار ده بيقفله: حالة الفقاعة المؤقتة كانت مملوكة لمسار
/// الإرسال بس — رد النداء، أو echo حيّ، أو مراجعة الطابور. لو التلاتة
/// ضاعوا (الطلب علّق بعد ما السيرفر حفظ الرسالة، أو الإشارة ما وصلتش، أو
/// العنصر اختفى من الطابور) الفقاعة كانت تفضل ساعة لساعات، والمستخدم فاكر
/// إن رسالته في السكة أو إنها وصلت وهي ما وصلتش.
Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    );

OutboxItem _item(String clientMsgId, {String text = 'رسالة مستنية'}) =>
    OutboxItem(
      clientMsgId: clientMsgId,
      chatId: 'chat-1',
      text: text,
      createdAt: DateTime.now(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NetworkStatus.instance.debugSetOnline(true);
  });

  tearDown(() {
    NetworkStatus.instance.debugSetOnline(true);
    Outbox.instance.useStoreForTest(null);
  });

  testWidgets('رسالة وصلت السيرفر ورد الإرسال ضاع: الساعة بتتحول لعلامة',
      (tester) async {
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_reconcile_ok'));
    final repo = FakeRepository(chats: [directChat()], messages: <String, List<ChatMessage>>{});
    // النداء بيسجّل الصف على «السيرفر» وبعدين يستنى للأبد: ده بالظبط اللي
    // بيحصل لما الطلب يوصل وتضيع الإجابة (سوكت ميت، التطبيق اتقفل).
    final hang = Completer<void>();
    repo.sendGateAfterServer = hang;

    await Outbox.instance.enqueue(_item('c-confirmed', text: 'كلام وصل'));

    await tester.pumpWidget(_app(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // لسه بتتبعت: الساعة ظاهرة والرسالة على الشاشة مرة واحدة.
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.text('كلام وصل'), findsOneWidget);

    // المراجعة الدورية (كل 15 ثانية) بتسأل السيرفر عن اللي لسه معلّق.
    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    // الصف موجود على السيرفر ⟹ الرسالة اتأكدت: الساعة اختفت، ومفيش نسخة
    // مكررة، والرسالة بتكاتها العادية.
    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    expect(find.text('كلام وصل'), findsOneWidget);
    expect(find.byType(TickMark), findsOneWidget);

    hang.complete();
    await tester.pump();
  });

  testWidgets('رسالة ضاعت من الطابور وما وصلتش: بتتعلم فاشلة مش ساعة للأبد',
      (tester) async {
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_reconcile_lost'));
    final repo = FakeRepository(chats: [directChat()], messages: <String, List<ChatMessage>>{});
    // محاولة الإرسال بتفشل (شبكة): العنصر بيفضل في الطابور.
    repo.sendError = Exception('network down');

    await Outbox.instance.enqueue(_item('c-lost', text: 'كلام ضايع'));

    await tester.pumpWidget(_app(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);

    // العنصر اختفى من الطابور (قرص فشل، محتوى بايظ اتنقل جانبًا، أو مسار
    // تاني شاله) والسيرفر ما عندوش صف: مفيش حاجة هتبعتها تاني.
    await Outbox.instance.remove('c-lost');
    // تلات مراجعات مش واحدة (OUTBOX-003): الرد «مفيش صف» بيتطلب ٣ مرات قبل
    // الحكم بالفشل، لأن النداء ممكن يكون في السكة والسيرفر لسه ما حفظش
    // الصف — الحكم من أول مرة كان بيعمل علامة فشل على رسالة بتوصل بعد
    // لحظة، والمستخدم يبعتها تاني فتتكرر. خطأ الشبكة مش بيتحسب خالص.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 16));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
    }

    // الساعة الكدّابة اختفت وبقت علامة فشل بزر «حاول تاني».
    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  });

  testWidgets('رسالة ليها صف على السيرفر (seq=1) ولسه في الطابور: بتقرأ مستلمة',
      (tester) async {
    // الحالة اللي الوكيل التاني شافها: الصف موجود في الداتا والفقاعة لسه
    // بساعة، لأن عنصر الطابور فضل موجود بعد الـreload.
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_reconcile_row'));
    final row = ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'me',
      content: 'وصلت فعلًا',
      createdAt: DateTime.now(),
      clientMsgId: 'c-row',
    );
    final repo = FakeRepository(
      chats: [directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[row],
      },
    );
    // الإرسال بيفشل (شبكة): العنصر بيفضل في الطابور، والصف على السيرفر
    // موجود برضه. الساعة هنا كدّابة.
    repo.sendError = Exception('network down');

    await Outbox.instance.enqueue(_item('c-row', text: 'وصلت فعلًا'));

    await tester.pumpWidget(_app(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    expect(find.text('وصلت فعلًا'), findsOneWidget);
    expect(find.byType(TickMark), findsOneWidget);
  });
}
