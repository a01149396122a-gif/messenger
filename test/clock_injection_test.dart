import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:messenger/data/media_storage.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:messenger/data/wall_clock.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';
import 'support/test_clock.dart';

/// المواضع اللي الوقت فيها بيغيّر السلوك — متغطية بساعة بتتحقن.
///
/// كل موقع هنا كان بيقرا `DateTime.now()` حقيقي، و`tester.pump` بيحرّك ساعة
/// الاختبار الوهمية بس، فالمهلة كانت مستحيلة التغطية: «اللينك مات»،
/// «المكالمة بترن من غير رد»، «الرسالة اتأجلت بعد حد السرعة». دلوقتي كل
/// اختبار بيمشي الوقت بنفسه بمدة قصيرة.
/// لازم تتنادى جوه جسم الاختبار: الطابور بيحتفظ بـ Future للترتيب.
void resetOutbox() {
  Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_test'));
}

Future<void> pumpFrames(WidgetTester tester, [int frames = 30]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NetworkStatus.instance.debugSetOnline(true);
    // كاش اللينكات الموقّعة static: مدخل اتكتب بساعة تست بيفضل شايلها
    // للعملية كلها، فتست تاني بيلاقي ساعة مش ساعته. بنمسح قبل وبعد.
    CachedMediaImage.debugClearWebUrls();
  });

  tearDown(() {
    NetworkStatus.instance.debugSetOnline(true);
    Outbox.instance.useStoreForTest(null);
    OutboxFlusher.clock = const SystemClock();
    // كاش اللينكات الموقّعة static: مدخل اتكتب بساعة تست بيفضل شايلها
    // للعملية كلها، فتست تاني بيلاقي ساعة مش ساعته.
    CachedMediaImage.debugClearWebUrls();
  });

  group('لينك الميديا الموقّع', () {
    test('بيعدّي من «شغال» لـ«مات» على الساعة المحقونة', () {
      final clock = TestClock();
      final url = MediaUrl.signed(
        url: 'https://example.test/chat/object',
        provider: 'b2',
        clock: clock,
        // نفس مدة لينك B2 في التطبيق: القفزة كبيرة، فالنتيجة مش متوقفة على
        // سرعة الجهاز ولا على فارق مللي بين البداية والتأكيد.
        lifetime: const Duration(minutes: 15),
      );

      expect(url.expired, isFalse);
      clock.advance(const Duration(minutes: 14));
      expect(url.expired, isFalse, reason: 'لسه في نص المدة');
      clock.advance(const Duration(minutes: 2));
      expect(url.expired, isTrue, reason: 'بعد ١٦ دقيقة = اللينك مات');
    });

    test('وقت الانتهاء بيتحسب من الساعة مش من وقت الجهاز', () {
      final clock = TestClock(DateTime(2026, 12, 28, 0, 0));
      final url = MediaUrl.signed(
        url: 'u',
        provider: 'supabase',
        clock: clock,
        lifetime: const Duration(minutes: 15),
      );

      expect(url.expiresAt, DateTime(2026, 12, 28, 0, 15));
    });
  });

  group('طابور الإرسال: التأجيل على الساعة المحقونة', () {
    Future<OutboxItem> flushAndRead(
      FakeRepository repo,
      String text,
      String clientId,
      TestClock clock,
    ) async {
      resetOutbox();
      OutboxFlusher.clock = clock;
      await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: clientId,
        chatId: 'chat-1',
        text: text,
        createdAt: clock.now(),
      ));
      await OutboxFlusher.flush(repository: repo, uid: 'me');
      return (await Outbox.instance.forChat('chat-1')).single;
    }

    test('حد السرعة بيأجّل الرسالة للمدة اللي السيرفر طلبها', () async {
      final clock = TestClock();
      final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
      repo.sendErrors['حد سرعة'] = const PostgrestException(
        message: 'rate limited',
        code: '53400',
        details: <String, dynamic>{'retry_after_seconds': 5},
      );

      final item = await flushAndRead(repo, 'حد سرعة', 'c-rate', clock);

      expect(item.attempts, 0, reason: 'حد السرعة مش فشل');
      expect(
        item.nextAttemptAt,
        clock.now().add(const Duration(seconds: 5)),
        reason: 'التأجيل بيتحسب على الساعة المحقونة، مش على وقت حقيقي',
      );
    });

    test('فشل الشبكة بيمشي بالتراجع الأسي من نفس الساعة', () async {
      final clock = TestClock();
      final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
      repo.sendErrors['شبكة'] = Exception('ClientException: Failed to fetch');

      final item = await flushAndRead(repo, 'شبكة', 'c-backoff', clock);

      expect(item.attempts, 1);
      expect(
        item.nextAttemptAt,
        clock.now().add(OutboxFlusher.backoffFor(1)),
      );
    });

    test('رفض السيرفر بيأجّل ساعة كاملة من نفس الساعة', () async {
      final clock = TestClock();
      final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
      // رفض **عابر** (مش صلاحيات): 42501 بقى فشل دائم بقصد
      // (`message_send_rejection.dart:27`)، وسلوكه اتغطّى في
      // `token_expiry_retry_test`. هنا بنقيس مسار «استنيا ساعة» نفسه.
      repo.sendErrors['مرفوضة'] = const PostgrestException(
        message: 'internal error',
        code: 'XX000',
      );

      final item = await flushAndRead(repo, 'مرفوضة', 'c-reject', clock);

      expect(item.rejections, 1);
      expect(
        item.nextAttemptAt,
        clock.now().add(const Duration(hours: 1)),
      );
    });
  });

  group('شاشة المحادثة: التأجيل بعد حد السرعة', () {
    testWidgets('الرسالة بتتأجل على ساعة الشاشة المحقونة', (tester) async {
      resetOutbox();
      final clock = TestClock();
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
      );
      repo.sendErrors['استنى شوية'] = const PostgrestException(
        message: 'rate limited',
        code: '53400',
        details: <String, dynamic>{'retry_after_seconds': 1},
      );

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(
          repository: repo,
          me: repo.me,
          chat: directChat(),
          clock: clock,
        ),
      ));
      await pumpFrames(tester);

      await tester.enterText(find.byType(TextField).first, 'استنى شوية');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
      await pumpFrames(tester);

      final item = (await Outbox.instance.forChat('chat-1')).single;
      expect(
        item.nextAttemptAt,
        clock.now().add(const Duration(seconds: 1)),
        reason: 'الفقاعة واقفة في الطابور بوقت محسوب من ساعة الشاشة',
      );
    });
  });

  group('قفل قائمة الرسالة (٥٠٠ مللي)', () {
    test('Cooldown بيمنع التكرار جوه النافذة ويفتح بعدها', () {
      final clock = TestClock(DateTime(2026, 12, 28, 1, 0));
      final gate = Cooldown(
        clock: clock,
        window: const Duration(milliseconds: 500),
      );

      expect(gate.tooSoon(), isFalse, reason: 'أول ضغطة بتفتح');
      expect(gate.tooSoon(), isTrue, reason: 'التانية جوه النافذة بتتبلع');
      clock.advance(const Duration(milliseconds: 499));
      expect(gate.tooSoon(), isTrue);
      clock.advance(const Duration(milliseconds: 2));
      expect(gate.tooSoon(), isFalse, reason: 'بعد النافذة بتفتح تاني');
    });

    testWidgets('الشاشة بتستخدم الساعة المحقونة في القفل', (tester) async {
      final clock = TestClock();
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(
              id: 'm1',
              chatId: 'chat-1',
              seq: 1,
              content: 'كلام سارة',
            ),
          ],
        },
      );

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(
          repository: repo,
          me: repo.me,
          chat: directChat(),
          clock: clock,
        ),
      ));
      await tester.pumpAndSettle();

      NavigatorState navigator() =>
          tester.state<NavigatorState>(find.byType(Navigator).first);

      Future<void> openMenu() async {
        await tester.longPress(find.textContaining('كلام سارة'));
        await tester.pumpAndSettle();
      }

      await openMenu();
      expect(navigator().canPop(), isTrue, reason: 'أول ضغطة بتفتح القائمة');

      // نقفل القائمة: أي ضغطة بره الكارت بتقفلها.
      await tester.tapAt(const Offset(790, 590));
      await tester.pumpAndSettle();
      expect(navigator().canPop(), isFalse);

      // نفس اللحظة (الساعة واقفة): القائمة ما تفتحش تاني.
      await openMenu();
      expect(
        navigator().canPop(),
        isFalse,
        reason: 'الضغطة التانية جوه ٥٠٠ مللي بتتبلع',
      );

      // بعد ما الـ٥٠٠ مللي تعدّي على الساعة المحقونة: تفتح.
      clock.advance(const Duration(milliseconds: 600));
      await openMenu();
      expect(navigator().canPop(), isTrue);
    });
  });

  group('مهل المكالمة', () {
    test('مؤقت المهلة بينفّذ بعد مدة قصيرة محقونة', () async {
      var fired = false;
      final timer = callDeadline(
        const Duration(milliseconds: 30),
        () => true,
        () => fired = true,
      );
      addTearDown(timer.cancel);

      await Future<void>.delayed(const Duration(milliseconds: 90));

      expect(fired, isTrue);
    });

    test('الحارس بيمنع الإنهاء لو الحالة اتغيّرت قبل المهلة', () async {
      var stillWaiting = true;
      var fired = false;
      final timer = callDeadline(
        const Duration(milliseconds: 30),
        () => stillWaiting,
        () => fired = true,
      );
      addTearDown(timer.cancel);

      // المستخدم رد (أو قفل) قبل ما المهلة تخلص.
      stillWaiting = false;
      await Future<void>.delayed(const Duration(milliseconds: 90));

      expect(fired, isFalse, reason: 'مكالمة اتقبلت ما تتقفلش كـ«فائتة»');
    });

    test('صف الرنين القديم مايتعرضش بعد المهلة المحقونة', () {
      final start = DateTime(2026, 12, 28, 1, 0);
      const short = Duration(milliseconds: 30);

      expect(
        ringRowStale(start, start.add(const Duration(milliseconds: 10)),
            limit: short),
        isFalse,
        reason: 'لسه جوه النافذة: المكالمة تتعرض',
      );
      expect(
        ringRowStale(start, start.add(const Duration(milliseconds: 40)),
            limit: short),
        isTrue,
        reason: 'فاتت النافذة: صف معلّق مش مكالمة',
      );
      // الافتراضي في التطبيق لسه ٦٠ ثانية.
      expect(
        ringRowStale(start, start.add(const Duration(seconds: 59))),
        isFalse,
      );
      expect(
        ringRowStale(start, start.add(const Duration(seconds: 61))),
        isTrue,
      );
    });

    test('القناة الواقعة بترجع للقراءة البطيئة بعد المهلة المحقونة', () {
      final down = DateTime(2026, 12, 28, 1, 0);
      const short = Duration(milliseconds: 30);

      expect(channelDownLong(null, down), isFalse, reason: 'القناة واصلة');
      expect(
        channelDownLong(down, down.add(const Duration(milliseconds: 10)),
            burst: short),
        isFalse,
        reason: 'لسه في نافذة الـburst: قراءة كل ٤ ثواني',
      );
      expect(
        channelDownLong(down, down.add(const Duration(milliseconds: 40)),
            burst: short),
        isTrue,
        reason: 'فاتت النافذة: قراءة أبطأ',
      );
      // الافتراضي في التطبيق لسه ٩٠ ثانية.
      expect(
        channelDownLong(down, down.add(const Duration(seconds: 89))),
        isFalse,
      );
      expect(
        channelDownLong(down, down.add(const Duration(seconds: 90))),
        isTrue,
      );
    });

    test('نافذة القراءة السريعة بعد إعادة الاتصال', () {
      final start = DateTime(2026, 12, 28, 1, 0);
      final until = start.add(const Duration(milliseconds: 30));

      expect(fastPollActive(until, start), isTrue);
      expect(
        fastPollActive(until, start.add(const Duration(milliseconds: 20))),
        isTrue,
      );
      expect(
        fastPollActive(until, start.add(const Duration(milliseconds: 31))),
        isFalse,
        reason: 'بعد النافذة بنرجع للقراءة البطيئة',
      );
      expect(fastPollActive(null, start), isFalse);
    });

    test('المهل الافتراضية زي الثوابت وبتتقصّر للاختبار', () {
      final call = CallService.instance;
      expect(call.ringWait, CallService.ringTimeout);
      expect(call.connectWait, CallService.connectTimeout);

      final clock = TestClock(DateTime(2026, 12, 28, 1, 0));
      call.useTimingsForTest(
        clock: clock,
        ring: const Duration(milliseconds: 30),
        connect: const Duration(milliseconds: 40),
      );
      expect(call.ringWait, const Duration(milliseconds: 30));
      expect(call.connectWait, const Duration(milliseconds: 40));
      // الساعة المحقونة هي اللي الخدمة بتقرا منها، وبتتحرك معاها.
      expect(call.clock.now(), DateTime(2026, 12, 28, 1, 0));
      clock.advance(const Duration(seconds: 5));
      expect(call.clock.now(), DateTime(2026, 12, 28, 1, 0, 5));

      call.useTimingsForTest(
        clock: const SystemClock(),
        ring: CallService.ringTimeout,
        connect: CallService.connectTimeout,
      );
    });
  });
}
