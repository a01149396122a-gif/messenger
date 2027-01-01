import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/offline_error.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

/// انتهاء التوكن مش رفض.
///
/// التوكن بيتجدد لوحده بعد ثواني، فالرسالة اللي وقعت عليه لازم تتعاد بسرعة.
/// لو اتعاملت كرفض من السيرفر كانت هتستنى ساعة (أو تتقفل «فشلت» بعد ٣
/// محاولات) والمستخدم يشوف رسالة فاشلة رغم إن كل حاجة سليمة.
///
/// المسار ده (`isTokenError` في `lib/data/offline_error.dart` +
/// الفرع بتاعه في `lib/data/outbox_flusher.dart`) مكانش متغطي بأي اختبار.
void resetOutbox() {
  Outbox.instance.useStoreForTest(OutboxPrefsStore('token_outbox_test'));
}

OutboxItem item(String id, String text) => OutboxItem(
      clientMsgId: id,
      chatId: 'chat-1',
      text: text,
      createdAt: DateTime.now(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    Outbox.instance.useStoreForTest(null);
  });

  group('تصنيف الخطأ', () {
    test('توكن منتهي أو مش صالح بيتعرف كتوكن', () {
      expect(
        isTokenError(const PostgrestException(
          message: 'JWT expired',
          code: 'PGRST301',
        )),
        isTrue,
      );
      expect(
        isTokenError(const PostgrestException(message: 'invalid JWT')),
        isTrue,
      );
      expect(
        isTokenError(const AuthException('JWT expired')),
        isTrue,
      );
    });

    test('رفض حقيقي مش توكن — عشان مايتعادش كل شوية من غير فايدة', () {
      expect(
        isTokenError(const PostgrestException(
          message: 'permission denied for table messages',
          code: '42501',
        )),
        isFalse,
      );
      expect(
        isTokenError(const PostgrestException(
          message: 'chat is full',
          code: 'P0001',
        )),
        isFalse,
      );
    });

    test('انقطاع الشبكة مش توكن', () {
      expect(isTokenError(const SocketException('connection refused')), isFalse);
    });
  });

  test('رسالة وقعت على توكن منتهي بتفضل في الطابور وتتعاد بسرعة', () async {
    resetOutbox();
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    repo.sendErrors['توكن'] = const PostgrestException(
      message: 'JWT expired',
      code: 'PGRST301',
    );
    await Outbox.instance.enqueue(item('c-token', 'توكن'));

    await OutboxFlusher.flush(repository: repo, uid: 'me');

    final left = await Outbox.instance.all();
    expect(left.length, 1, reason: 'الرسالة لسه مستنية، مش اتبعتت ولا اترمت');
    final stored = left.single;
    expect(stored.failed, isFalse, reason: 'توكن منتهي مش فشل دائم');
    expect(stored.rejections, 0,
        reason: 'لو العدّاد زاد كانت هتتقفل «فشلت» بعد ٣ محاولات');
    expect(stored.attempts, 1);

    final wait = stored.nextAttemptAt!.difference(DateTime.now());
    expect(wait, lessThan(const Duration(minutes: 5)),
        reason: 'التوكن بيتجدد في ثواني — مش استنيا ساعة');
  });

  test('بعد ما التوكن يتجدد الرسالة بتتبعت لوحدها', () async {
    resetOutbox();
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    repo.sendErrors['هتتبعت'] = const PostgrestException(
      message: 'JWT expired',
      code: 'PGRST301',
    );
    await Outbox.instance.enqueue(item('c-again', 'هتتبعت'));

    await OutboxFlusher.flush(repository: repo, uid: 'me');
    expect(await Outbox.instance.count, 1);

    // التوكن اتجدد: نفس الرسالة بقت ماشية.
    await Outbox.instance.makeAllDue();
    await OutboxFlusher.flush(repository: repo, uid: 'me');

    // المحاولة الأولى وقعت على التوكن، والتانية وصلت: الرسالة اتعملت مرة.
    expect(repo.sent.where((m) => m.content == 'هتتبعت').length, 1);
    expect(await Outbox.instance.count, 0,
        reason: 'الرسالة خرجت من الطابور بعد ما اتبعتت');
  });

  // الرفض العابر (مش صلاحيات، مش توكن) لسه بيستنى ساعة وبيتعدّ كرفض.
  // كان التست بيستخدم 42501 — وده بقى **رفض دائم** بقصد (`message_send_rejection`
  // بيحوّله لرسالة «مش مسموح تبعت في المحادثة دي» من أول مرة، لأن إعادة
  // المحاولة مستحيلة النجاح). فالتست بيقيس النوعين كل واحد بحالته.
  test('رفض السيرفر العابر لسه بيستنى ساعة وبيتعدّ كرفض', () async {
    resetOutbox();
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    repo.sendErrors['مرفوض'] = const PostgrestException(
      message: 'internal error',
      code: 'XX000',
    );
    await Outbox.instance.enqueue(item('c-reject', 'مرفوض'));

    await OutboxFlusher.flush(repository: repo, uid: 'me');

    final stored = (await Outbox.instance.all()).single;
    expect(stored.rejections, 1);
    expect(stored.failed, isFalse,
        reason: 'رفض عابر مش نهائي: لسه بيتحاول، مش علامة فشل');
    final wait = stored.nextAttemptAt!.difference(DateTime.now());
    expect(wait, greaterThan(const Duration(minutes: 30)),
        reason: 'الاستنيا الطويلة للرفض الحقيقي، مش للتوكن');
  });

  // 42501 = RLS: مش عضو / محظور / الحساب مش مفعّل. إعادة المحاولة بعد ساعة
  // مستحيلة النجاح، فالعنصر بيتعلم دائم بسبب مفهوم للمستخدم من أول مرة.
  test('رفض الصلاحيات 42501 بيتعلم دائم بسبب مفهوم من أول مرة', () async {
    resetOutbox();
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    repo.sendErrors['مرفوض'] = const PostgrestException(
      message: 'permission denied',
      code: '42501',
    );
    await Outbox.instance.enqueue(item('c-reject', 'مرفوض'));

    await OutboxFlusher.flush(repository: repo, uid: 'me');

    final stored = (await Outbox.instance.all()).single;
    expect(stored.failed, isTrue);
    expect(stored.permanentError, isNotEmpty,
        reason: 'الفشل الدائم لازم يقول للمستخدم السبب');
    expect(stored.nextAttemptAt, isNull, reason: 'مفيش إعادة محاولة');
  });
}
