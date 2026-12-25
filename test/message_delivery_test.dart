import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/message_delivery.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

import 'fake_repository.dart';

/// العلامات زي واتساب:
///   ساعة   = لسه على الجهاز (مفيش نت أو في الطابور)
///   ✓      = السيرفر حفظها، ومحدش قال إن جهاز حد استلمها
///   ✓✓ رمادي = وصلت جهاز الطرف التاني
///   ✓✓ أزرق  = اتقرت
/// والترتيب ده ما بيترجعش لورا.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('deliveryStateOf', () {
    test('رسالة لسه محلية = ساعة، حتى لو الأرقام عالية', () {
      expect(
        deliveryStateOf(
          localStatus: MessageStatus.sending,
          seq: 1 << 40,
          deliveredCeiling: 999,
          readCeiling: 999,
        ),
        DeliveryState.pending,
      );
    });

    test('رسالة فشلت = علامة خطأ مش ساعة', () {
      expect(
        deliveryStateOf(
          localStatus: MessageStatus.failed,
          seq: 1 << 40,
          deliveredCeiling: 0,
          readCeiling: 0,
        ),
        DeliveryState.failed,
      );
    });

    test('السيرفر حفظها ومحدش استلم = ✓ واحدة', () {
      expect(
        deliveryStateOf(
          localStatus: null,
          seq: 7,
          deliveredCeiling: 6,
          readCeiling: 0,
        ),
        DeliveryState.sent,
      );
    });

    test('وصلت جهاز الطرف التاني = ✓✓ رمادي', () {
      expect(
        deliveryStateOf(
          localStatus: null,
          seq: 7,
          deliveredCeiling: 7,
          readCeiling: 0,
        ),
        DeliveryState.delivered,
      );
    });

    test('اتقرت = ✓✓ أزرق، والسقفين متسقين مهما كان ترتيب وصولهم', () {
      // إشارة القراءة وصلت قبل إشارة التسليم: لازم تتقرأ على إنها قراءة
      // مش رجوع لـ ✓.
      expect(
        deliveryStateOf(
          localStatus: null,
          seq: 7,
          deliveredCeiling: 0,
          readCeiling: 7,
        ),
        DeliveryState.read,
      );
    });

    test('الترتيب تصاعدي دايمًا: مفيش حالة أعلى بتتحول لأقل', () {
      const ranks = [
        DeliveryState.pending,
        DeliveryState.sent,
        DeliveryState.delivered,
        DeliveryState.read,
      ];
      for (var i = 1; i < ranks.length; i++) {
        expect(deliveryRank(ranks[i]), greaterThan(deliveryRank(ranks[i - 1])));
      }
    });
  });

  group('ReceiptCeilings', () {
    test('بيتحرك للأمام بس', () {
      final c = const ReceiptCeilings()
          .advancedBy(delivered: 5)
          .advancedBy(delivered: 3)
          .advancedBy(read: 2);
      expect(c.delivered, 5);
      expect(c.read, 2);
    });

    test('قرأ يعني استلم: التسليم ما يقلش عن القراءة', () {
      final c = const ReceiptCeilings().advancedBy(read: 9);
      expect(c.read, 9);
      expect(c.delivered, 9);
    });

    test('إشارة قراءة قديمة بعد سقف أعلى ما تنزّلش حاجة', () {
      final c = const ReceiptCeilings(delivered: 10, read: 10)
          .advancedBy(read: 4, delivered: 4);
      expect(c, const ReceiptCeilings(delivered: 10, read: 10));
    });
  });

  group('الشاشة بترسم العلامة الصح', () {
    Future<AppChatColors> pumpChat(
      WidgetTester tester,
      FakeRepository repo,
    ) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      ));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(ChatScreen));
      return AppChatColors.of(context);
    }

    FakeRepository repoWith({
      int delivered = 0,
      int read = 0,
    }) {
      final repo = FakeRepository(
        chats: [directChat()],
        messages: {
          'chat-1': [
            message(id: 'm1', chatId: 'chat-1', seq: 1, senderId: 'me', content: 'واحدة'),
            message(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'me', content: 'اتنين'),
            message(id: 'm3', chatId: 'chat-1', seq: 3, senderId: 'me', content: 'تلاتة'),
          ],
        },
      );
      repo.deliveredCeiling = delivered;
      repo.readCeiling = read;
      return repo;
    }

    // العلامة بقت TickMark (CustomPaint) بدل أيقونة ماتيريال: الاختبار
    // بيتابع نفس الحالة الحقيقية (seq + السقوف) من غير ما يهمّه الرسم.
    final Finder _ticks1 =
        find.byWidgetPredicate((Widget w) => w is TickMark && w.count == 1);
    final Finder _ticks2 =
        find.byWidgetPredicate((Widget w) => w is TickMark && w.count == 2);

    testWidgets('مفيش تسليم: ✓ واحدة على كل رسالة', (tester) async {
      final repo = repoWith();
      await pumpChat(tester, repo);
      expect(_ticks1, findsNWidgets(3));
      expect(_ticks2, findsNothing);
      expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    });

    testWidgets('وصلت أول رسالتين: ✓✓ رمادي للاتنين، و✓ للتالتة', (tester) async {
      final repo = repoWith(delivered: 2);
      final c = await pumpChat(tester, repo);
      expect(_ticks2, findsNWidgets(2));
      expect(_ticks1, findsOneWidget);
      final tick = tester.widget<TickMark>(_ticks2.first);
      expect(tick.color, c.statusDelivered);
    });

    testWidgets('اتقرت التلاتة: ✓✓ أزرق', (tester) async {
      final repo = repoWith(delivered: 3, read: 3);
      final c = await pumpChat(tester, repo);
      expect(_ticks2, findsNWidgets(3));
      final tick = tester.widget<TickMark>(_ticks2.first);
      expect(tick.color, c.statusRead);
    });

    testWidgets('إشارة تسليم متأخرة ما بترجّعش الأزرق لرمادي', (tester) async {
      final repo = repoWith(delivered: 3, read: 3);
      final c = await pumpChat(tester, repo);
      // إشارة قديمة/ناقصة توصل بعد كده.
      repo.deliveryController.add(<String, dynamic>{
        'user_id': 'friend',
        'chat_id': 'chat-1',
        'last_delivered_seq': 1,
      });
      await tester.pumpAndSettle();
      final tick = tester.widget<TickMark>(_ticks2.first);
      expect(tick.color, c.statusRead);
    });

    testWidgets('إشارة تسليم حقيقية بتحوّل ✓ لـ ✓✓', (tester) async {
      final repo = repoWith();
      final c = await pumpChat(tester, repo);
      expect(_ticks2, findsNothing);
      repo.deliveryController.add(<String, dynamic>{
        'user_id': 'friend',
        'chat_id': 'chat-1',
        'last_delivered_seq': 2,
      });
      await tester.pumpAndSettle();
      expect(_ticks2, findsNWidgets(2));
      final tick = tester.widget<TickMark>(_ticks2.first);
      expect(tick.color, c.statusDelivered);
    });
  });
}
