import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/reply_snapshot.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

/// بيبني شاشة الشات الحقيقية على ريبو في الذاكرة.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

/// بيفتح الشات وبيخلّص أول تحميل لردود الفعل (فيه تأخير ٣٠٠ms مقصود
/// عشان الرسايل اللي بتوصل ورا بعض ما تعملش استعلام لكل واحدة).
Future<void> openChat(WidgetTester tester, FakeRepository repo, ChatSummary chat) async {
  await tester.pumpWidget(chatApp(repo, chat));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

ChatMessage at({
  required String id,
  required int seq,
  String chatId = 'chat-1',
  String senderId = 'friend',
  String content = 'رسالة',
  String? replyTo,
  Map<String, dynamic>? metadata,
}) =>
    ChatMessage(
      id: id,
      chatId: chatId,
      seq: seq,
      senderId: senderId,
      content: content,
      createdAt: DateTime(2026, 12, 20, 10, 30),
      replyTo: replyTo,
      metadata: metadata,
    );

/// نص [Text] سواء كان عادي (`data`) أو غني (`Text.rich`): فقاعة الرد بقت
/// بتقسّم النص لـspans حسب لغة النص، فالنص مش في `data` ومقاس الخط مش في
/// `style` — الاتنين في الـspan.
String? textOf(Text w) => w.data ?? w.textSpan?.toPlainText();

/// مقاس خط [Text] من `style` أو من الـspan لو كان غني.
double? fontSizeOf(Text w) => w.style?.fontSize ?? w.textSpan?.style?.fontSize;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('ردود الفعل', () {
    testWidgets('الدوس المطول بيفتح شريط الإيموجي فوق قائمة الرسالة',
        (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [at(id: 'm1', seq: 1, content: 'أهلاً')],
        },
      );
      await openChat(tester, repo, directChat());

      await tester.longPress(find.text('أهلاً'));
      await tester.pumpAndSettle();

      expect(find.text('❤️'), findsOneWidget);
      expect(find.text('🙏'), findsOneWidget);
      // شريط الأكشن بقى فوق الشاشة (زي واتساب)، وكبسولة التفاعل عايمة
      // فوق الرسالة نفسها: تحت الشريط وفوق الرسالة.
      final double barBottom =
          tester.getBottomLeft(messageMenuLabel('انسخ النص')).dy;
      final double pillTop = tester.getTopLeft(find.text('❤️')).dy;
      final double bubbleTop = tester.getTopLeft(find.text('أهلاً')).dy;
      expect(pillTop, greaterThan(barBottom),
          reason: 'الكبسولة تحت شريط الأكشن مش جواه');
      expect(pillTop, lessThan(bubbleTop),
          reason: 'الكبسولة فوق الرسالة اللي اتداس عليها');
    });

    testWidgets('اختيار إيموجي بيضيف التفاعل ويظهر بالعدد تحت الرسالة',
        (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [at(id: 'm1', seq: 1, content: 'أهلاً')],
        },
      );
      await openChat(tester, repo, directChat());

      await tester.longPress(find.text('أهلاً'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('❤️'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('toggleReaction:m1:❤️'));
      expect(find.text('❤️'), findsOneWidget);
    });

    testWidgets('الدوس المطول على شريط التفاعل بيشيل تفاعلي', (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [at(id: 'm1', seq: 1, content: 'أهلاً')],
        },
      );
      repo.reactions['m1'] = const ReactionSummary(
        counts: <String, int>{'❤️': 1},
        mine: '❤️',
        reactors: <String, List<String>>{
          '❤️': <String>['me'],
        },
      );
      await openChat(tester, repo, directChat());

      // السلوك زي واتساب: الدوس بيفتح «مين عمل التفاعل»، والتبديل السريع
      // بقى على الدوس المطول.
      await tester.longPress(find.text('❤️'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('toggleReaction:m1:❤️'));
      expect(find.text('❤️'), findsNothing);
    });

    testWidgets('الدوس على التفاعل بيوضح مين عمله', (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [at(id: 'm1', seq: 1, content: 'أهلاً')],
        },
      );
      repo.reactions['m1'] = const ReactionSummary(
        counts: <String, int>{'👍': 2},
        reactors: <String, List<String>>{
          '👍': <String>['friend', 'me'],
        },
      );
      await openChat(tester, repo, directChat());

      await tester.tap(find.text('👍 ٢'));
      await tester.pumpAndSettle();

      // 'سارة' في عنوان الشات وفي شيت اللي عملوا التفاعل.
      expect(find.text('سارة'), findsNWidgets(2));
      expect(find.textContaining('انت'), findsOneWidget);
      // الدوس ما بيعملش تفاعل جديد — بيفتح القايمة بس.
      expect(repo.calls.where((c) => c.startsWith('toggleReaction')), isEmpty);
    });
  });

  group('الرد المقتبس', () {
    testWidgets('الاقتباس بيعرض اسم المرسل والنص', (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [
            at(id: 'm1', seq: 1, content: 'السطر الأول\nالسطر التاني'),
            at(id: 'm2', seq: 2, senderId: 'me', content: 'تمام', replyTo: 'm1'),
          ],
        },
      );
      await openChat(tester, repo, directChat());

      // اسم المرسل جوه الاقتباس نفسه (خط 11 عريض)، مش عنوان الشات.
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && textOf(w) == 'سارة' && fontSizeOf(w) == 13,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              textOf(w) == 'السطر الأول\nالسطر التاني' &&
              fontSizeOf(w) == 13,
        ),
        findsOneWidget,
      );
    });

    testWidgets('رد على رسالة مش محمّلة بيعرض اللمحة المحفوظة', (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [
            at(
              id: 'm2',
              seq: 2,
              senderId: 'me',
              content: 'تمام',
              replyTo: 'gone-1',
              metadata: <String, dynamic>{
                replySnapshotKey: const <String, dynamic>{
                  'id': 'gone-1',
                  'sender_id': 'friend',
                  'sender_name': 'سارة',
                  'preview': 'رسالة قديمة من زمان',
                },
              },
            ),
          ],
        },
      );
      await openChat(tester, repo, directChat());

      expect(
        find.byWidgetPredicate(
          (w) => w is Text && textOf(w) == 'سارة' && fontSizeOf(w) == 13,
        ),
        findsOneWidget,
      );
      expect(find.text('رسالة قديمة من زمان'), findsOneWidget);
      expect(find.text('رسالة مش موجودة'), findsNothing);
    });

    testWidgets('من غير أصل ولا لمحة بيقول رسالة مش موجودة', (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [
            at(id: 'm2', seq: 2, senderId: 'me', content: 'تمام', replyTo: 'gone-1'),
          ],
        },
      );
      await openChat(tester, repo, directChat());

      expect(find.text('رسالة مش موجودة'), findsOneWidget);
    });

    testWidgets('الرد من القائمة بيبعت replyTo ولمحة من الأصل', (tester) async {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [
            at(id: 'm1', seq: 1, content: 'أهلاً بيك'),
          ],
        },
      );
      await openChat(tester, repo, directChat());

      await tester.longPress(find.text('أهلاً بيك'));
      await tester.pumpAndSettle();
      await tapMessageMenuLabel(tester, 'رد على الرسالة');

      // شريط الرد فوق خانة الكتابة.
      // واتساب ما بيعرضش «رد على …» كنص ظاهر: الكارت فيه خط جانبي واسم
      // ونص. الوصف اللي قارئ الشاشة بيقوله هو الـSemantics label.
      expect(
        find.byWidgetPredicate((Widget w) =>
            w is Semantics && w.properties.label == 'رد على سارة'),
        findsOneWidget,
        reason: 'شريط الرد مالوش وصف للقارئ الصوتي',
      );

      await tester.enterText(find.byType(TextField).first, 'ردي');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      expect(repo.sent, hasLength(1));
      final sent = repo.sent.single;
      expect(sent.replyTo, 'm1');
      final snap = ReplySnapshot.fromMetadata(sent.metadata);
      expect(snap, isNotNull);
      expect(snap!.messageId, 'm1');
      expect(snap.senderName, 'سارة');
      expect(snap.preview, 'أهلاً بيك');
    });
  });

  group('ReplySnapshot', () {
    test('بيرجع ويقرا من الـ metadata', () {
      final original = at(id: 'm9', seq: 9, content: 'كلام');
      final snap = ReplySnapshot.of(original, 'سارة');
      final back = ReplySnapshot.fromMetadata(<String, dynamic>{
        replySnapshotKey: snap.toJson(),
      });
      expect(back, isNotNull);
      expect(back!.messageId, 'm9');
      expect(back.senderId, 'friend');
      expect(back.senderName, 'سارة');
      expect(back.preview, 'كلام');
    });

    test('النص الطويل بيتقص ومش بيتقطع في نص سطر جديد', () {
      final long = at(id: 'm1', seq: 1, content: 'ا' * 400);
      final preview = ReplySnapshot.previewOf(long);
      expect(preview.length, ReplySnapshot.maxPreview + 1);
      expect(preview.endsWith('…'), isTrue);

      final twoLines = at(id: 'm2', seq: 2, content: 'أول\nتاني');
      expect(ReplySnapshot.previewOf(twoLines), 'أول\nتاني');
    });

    test('الرسالة المحذوفة والملف والملصق ليهم وصف', () {
      expect(
        ReplySnapshot.previewOf(ChatMessage(
          id: 'x',
          chatId: 'chat-1',
          seq: 1,
          senderId: 'friend',
          content: 'اتشالت',
          createdAt: DateTime(2026, 12, 20),
          deletedAt: DateTime(2026, 12, 20),
        )),
        // النص المعتمد في التطبيق هو `kDeletedMessageText` — كان التست
        // متوقع نص قديم ('رسالة محذوفة') والكود صح.
        kDeletedMessageText,
      );
      expect(
        ReplySnapshot.previewOf(ChatMessage(
          id: 'y',
          chatId: 'chat-1',
          seq: 2,
          senderId: 'friend',
          content: 'ملف',
          type: 'file',
          createdAt: DateTime(2026, 12, 20),
          metadata: <String, dynamic>{'name': 'تقرير.pdf'},
        )),
        'تقرير.pdf',
      );
      expect(
        ReplySnapshot.previewOf(ChatMessage(
          id: 'z',
          chatId: 'chat-1',
          seq: 3,
          senderId: 'friend',
          content: '',
          type: 'sticker',
          createdAt: DateTime(2026, 12, 20),
        )),
        'ملصق',
      );
    });

    test('لمحة ناقصة بترجع null', () {
      expect(ReplySnapshot.fromMetadata(null), isNull);
      expect(ReplySnapshot.fromMetadata(<String, dynamic>{}), isNull);
      expect(
        ReplySnapshot.fromMetadata(<String, dynamic>{
          replySnapshotKey: <String, dynamic>{'sender_name': 'سارة'},
        }),
        isNull,
      );
    });
  });
}
