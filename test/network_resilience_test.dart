import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/media_stalled.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/offline_error.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:messenger/data/wall_clock.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// اختبارات الشبكة الضعيفة والسيناريوهات القذرة:
/// انقطاع في نص إرسال، ساعة الجهاز غلط، مساحة تخزين خلصت، ورفع وقف في النص.
///
/// كل الاختبارات دي بتشتغل على الطابور والمنطق الحقيقي (مش نسخة منه)،
/// والريبو في الذاكرة.

/// تخزين بيفشل في الكتابة — بيحاكي مساحة تخزين خلصت.
class FullDiskStore implements OutboxStore {
  int writes = 0;

  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String data) async {
    writes++;
    throw const FileSystemException('No space left on device');
  }

  @override
  Future<void> clear() async {}

  @override
  Future<void> quarantine() async {}
}

void resetOutbox([OutboxStore? store]) {
  Outbox.instance.useStoreForTest(store ?? OutboxPrefsStore('outbox_net_test'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    OutboxFlusher.sendTimeout = const Duration(seconds: 30);
  });

  tearDown(() {
    OutboxFlusher.sendTimeout = const Duration(seconds: 30);
    Outbox.instance.useStoreForTest(null);
  });

  group('ساعة الجهاز غلط', () {
    test('تأجيل مستحيل (٣ ساعات) بيتجاهل والمحاولة بتحصل', () {
      final now = DateTime(2026, 12, 21, 15);
      final skewed = OutboxItem(
        clientMsgId: 'c-skew',
        chatId: 'chat-1',
        text: 'ساعة اتغيرت',
        createdAt: now,
        attempts: 3,
        nextAttemptAt: now.add(const Duration(hours: 3)),
      );
      expect(skewed.isDue(now), isTrue);
    });

    test('تأجيل عادي (١٠ دقايق) بيتحترم', () {
      final now = DateTime(2026, 12, 21, 15);
      final waiting = OutboxItem(
        clientMsgId: 'c-wait',
        chatId: 'chat-1',
        text: 'لسه وقته',
        createdAt: now,
        attempts: 6,
        nextAttemptAt: now.add(const Duration(minutes: 10)),
      );
      expect(waiting.isDue(now), isFalse);
      expect(waiting.isDue(now.add(const Duration(minutes: 11))), isTrue);
    });
  });

  test('رجوع الشبكة بيصفّر الباك أوف لكل الرسايل المستنية', () async {
    resetOutbox();
    final now = DateTime.now();
    for (final id in <String>['a', 'b']) {
      await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: id,
        chatId: 'chat-1',
        text: id,
        createdAt: now,
      ));
      await Outbox.instance.postpone(
        id,
        attempts: 5,
        nextAttemptAt: now.add(const Duration(minutes: 10)),
      );
    }

    final cleared = await Outbox.instance.makeAllDue();

    expect(cleared, 2);
    for (final item in await Outbox.instance.all()) {
      expect(item.isDue(DateTime.now()), isTrue);
      expect(item.attempts, 5, reason: 'الباك أوف بيتصفّر مش عدّاد المحاولات');
    }
  });

  test('مساحة التخزين خلصت: الرسالة مش بتتحفظ ومفيش كدب', () async {
    final store = FullDiskStore();
    resetOutbox(store);

    final queued = await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-full',
      chatId: 'chat-1',
      text: 'هتضيع',
      createdAt: DateTime.now(),
    ));

    expect(store.writes, greaterThan(0), reason: 'حاول يحفظ فعلًا');
    expect(queued, isFalse, reason: 'مش هنقول اتحفظت وهي مش محفوظة');
    expect(Outbox.instance.lastWriteError, isNotNull);
    expect(await Outbox.instance.count, 0,
        reason: 'العنصر ما يفضلش في الذاكرة كأنه محفوظ');
  });

  test('إرسال معلّق بيفكّ الطابور بعد المهلة وبيسيب الرسالة مستنية', () async {
    resetOutbox();
    OutboxFlusher.sendTimeout = const Duration(milliseconds: 60);
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    // الشبكة بتقطع في نص الإرسال: الطلب بيفضل معلّق ومش بيرجع خطأ.
    repo.sendGate = Completer<void>();
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-hang',
      chatId: 'chat-1',
      text: 'علق',
      createdAt: DateTime.now(),
    ));

    await OutboxFlusher.flush(repository: repo, uid: 'me')
        .timeout(const Duration(seconds: 2));

    final left = await Outbox.instance.all();
    expect(left.length, 1);
    expect(left.first.attempts, 1);
    expect(left.first.failed, isFalse, reason: 'انقطاع شبكة مش رفض');
    // القفل اتفكّ: محاولة تانية بتشتغل (مع تصفير الباك أوف زي زرار «جرّب تاني»).
    await Outbox.instance.makeDue('chat-1');
    await OutboxFlusher.flush(repository: repo, uid: 'me')
        .timeout(const Duration(seconds: 2));
    expect((await Outbox.instance.all()).first.attempts, 2);
  });

  test('رفض السيرفر في محادثة مش بيمنع رسالة محادثة تانية', () async {
    resetOutbox();
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    repo.sendErrors['مرفوض'] = PostgrestException(
      message: 'permission denied',
      code: '42501',
    );
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-rejected',
      chatId: 'chat-1',
      text: 'مرفوض',
      createdAt: DateTime.now(),
    ));
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-ok',
      chatId: 'chat-2',
      text: 'عادي',
      createdAt: DateTime.now(),
    ));

    await OutboxFlusher.flush(repository: repo, uid: 'me');

    expect(repo.calls, contains('sendMessage:عادي'));
    final left = await Outbox.instance.all();
    expect(left.map((e) => e.clientMsgId), <String>['c-rejected']);
    // 42501 رفض نهائي: بيتعلّم `permanentError` من أول مرة بسبب مفهوم،
    // ومابيعدّش محاولات (`outbox_flusher.dart`: markPermanent) — التست
    // القديم كان بيستنى عدّاد رفض واحد و٣ محاولات قبل التعليم.
    expect(left.first.permanentError, isNotNull,
        reason: 'الرفض النهائي بيتعلّم من أول مرة');
    expect(left.first.rejections, 0);
  });

  test('النص بيتبعت قبل الميديا: رفع كبير مش بيحبس رسالة وراه', () {
    final now = DateTime.now();
    final media = OutboxItem(
      clientMsgId: 'm',
      chatId: 'chat-1',
      text: 'فيديو',
      createdAt: now,
      localPath: '/tmp/video.mp4',
    );
    final text = OutboxItem(
      clientMsgId: 't',
      chatId: 'chat-1',
      text: 'نص',
      createdAt: now,
    );

    final ordered = OutboxFlusher.orderForFlush(<OutboxItem>[media, text]);

    expect(ordered.map((e) => e.clientMsgId), <String>['t', 'm']);
  });

  test('رفع وقف في النص بيتلغي بدل ما يعلّق للأبد', () async {
    final controller = StreamController<List<int>>();
    addTearDown(controller.close);
    final stream = B2MediaStorage.withStallTimeout(
      controller.stream,
      const Duration(milliseconds: 40),
    );

    await expectLater(stream.toList(), throwsA(isA<MediaStalled>()));
  });

  test('الرفع الواقف بيتعامل كإنقطاع شبكة مش كفشل دائم', () {
    expect(isOfflineError(const MediaStalled(45)), isTrue);
  });

  testWidgets('رجوع الشبكة بيفرّغ الطابور على طول من غير ما يستنى الباك أوف',
      (tester) async {
    resetOutbox();
    final reconnects = StreamController<String>.broadcast();
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        reconnections: reconnects.stream,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));

    // رسالة مستنية وباك أوف بعيد (٦ محاولات = ١٠ دقايق).
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-reconnect',
      chatId: 'chat-1',
      text: 'مستنية',
      createdAt: DateTime.now(),
    ));
    await Outbox.instance.postpone(
      'c-reconnect',
      attempts: 6,
      nextAttemptAt: DateTime.now().add(const Duration(minutes: 10)),
    );

    reconnects.add(repo.me.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(repo.calls, contains('sendMessage:مستنية'));
    expect(await Outbox.instance.count, 0);

    await tester.pumpWidget(const SizedBox());
    await reconnects.close();
  });

  wallClockTests();
  linkProbeTests();
}

// ===== ساعة الجهاز =====
void wallClockTests() {
  test('قفزة في ساعة الجهاز مش بتقفّز ساعة التطبيق', () {
    var fake = DateTime(2026, 12, 21, 15);
    WallClock.wallSource = () => fake;
    WallClock.resetForTest();

    final before = WallClock.now();
    // المستخدم راح ظبط الساعة ٣ ساعات لقدام.
    fake = fake.add(const Duration(hours: 3));
    final after = WallClock.now();

    expect(after.difference(before).inMinutes, lessThan(2),
        reason: 'قفزة الساعة ما تتحسبش وقت عدّى');
    expect(WallClock.jumped(), isTrue);
    WallClock.wallSource = DateTime.now;
    WallClock.resetForTest();
  });

  test('الساعة العادية بتفضل ماشية عادي', () {
    WallClock.wallSource = DateTime.now;
    WallClock.resetForTest();
    expect(WallClock.jumped(), isFalse);
    final a = WallClock.now();
    final b = WallClock.now();
    expect(b.isBefore(a), isFalse);
  });
}

// ===== فحص الشبكة =====
void linkProbeTests() {
  test('reportLink بيبلّغ التغيير مرة واحدة', () {
    final seen = <bool>[];
    void listener() => seen.add(NetworkStatus.instance.isOnline);
    NetworkStatus.instance.online.addListener(listener);
    NetworkStatus.instance.reportLink(online: false);
    NetworkStatus.instance.reportLink(online: false);
    NetworkStatus.instance.reportLink(online: true);
    NetworkStatus.instance.online.removeListener(listener);
    expect(seen, <bool>[false, true]);
  });
}
