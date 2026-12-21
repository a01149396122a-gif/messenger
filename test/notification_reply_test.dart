import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/mute_store.dart';
import 'package:messenger/data/notification_payload.dart';
import 'package:messenger/data/notification_presenter.dart';
import 'package:messenger/data/reply_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حارس الرد من الإشعار.
///
/// المشاكل اللي الاختبارات دي بتمنعها:
/// - الرد يروح لمحادثة غلط (الحمولة بتفك غلط).
/// - نفس الرد يتبعت مرتين (حارس التكرار + client_msg_id ثابت).
/// - المحادثة المكتومة ترنّ من مسار البوش (كاش الكتم).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('حمولة الإشعار', () {
    test('الترميز والفك بيرجّعوا نفس المحادثة والرسالة', () {
      final payload = NotificationPayload(
        chatId: 'chat-1',
        messageId: 'msg-9',
        seq: 42,
        title: 'أحمد',
      );
      final decoded = NotificationPayload.decode(payload.encode());
      expect(decoded, isNotNull);
      expect(decoded!.chatId, 'chat-1');
      expect(decoded.messageId, 'msg-9');
      expect(decoded.seq, 42);
      expect(decoded.title, 'أحمد');
    });

    test('إشعار قديم (chatId خام) لسه بيفتح المحادثة الصح', () {
      final decoded = NotificationPayload.decode('7d1c0f4e-chat');
      expect(decoded?.chatId, '7d1c0f4e-chat');
      expect(decoded?.messageId, isNull);
    });

    test('فاضي أو JSON بايظ ما يوقعش', () {
      expect(NotificationPayload.decode(null), isNull);
      expect(NotificationPayload.decode('  '), isNull);
      expect(NotificationPayload.decode('{not json')?.chatId, '{not json');
    });
  });

  group('حارس التكرار', () {
    test('نفس المحادثة ونفس النص = نفس client_msg_id', () {
      final a = ReplyGuard.fingerprint(chatId: 'c1', text: 'أهلاً', anchor: 'm1');
      final b = ReplyGuard.fingerprint(chatId: 'c1', text: 'أهلاً', anchor: 'm1');
      expect(ReplyGuard.clientMsgIdFor(a), ReplyGuard.clientMsgIdFor(b));
    });

    test('محادثة مختلفة أو نص مختلف = معرّف مختلف', () {
      final a = ReplyGuard.fingerprint(chatId: 'c1', text: 'أهلاً', anchor: 'm1');
      final b = ReplyGuard.fingerprint(chatId: 'c2', text: 'أهلاً', anchor: 'm1');
      final c = ReplyGuard.fingerprint(chatId: 'c1', text: 'سلام', anchor: 'm1');
      expect(ReplyGuard.clientMsgIdFor(a), isNot(ReplyGuard.clientMsgIdFor(b)));
      expect(ReplyGuard.clientMsgIdFor(a), isNot(ReplyGuard.clientMsgIdFor(c)));
    });

    test('المعرّف uuid سليم الشكل (السيرفر عموده uuid)', () {
      final id = ReplyGuard.clientMsgIdFor(
        ReplyGuard.fingerprint(chatId: 'c1', text: 'x', anchor: 'm1'),
      );
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(id),
        isTrue,
        reason: id,
      );
    });

    test('الدوسة التانية في نفس المدة بتترفض، وبعد المدة بتعدي', () async {
      final fp = ReplyGuard.fingerprint(chatId: 'c1', text: 'مرة', anchor: 'm1');
      final start = DateTime(2026, 12, 21, 10);
      expect(await ReplyGuard.claim(fp, now: start), isTrue);
      expect(
        await ReplyGuard.claim(fp, now: start.add(const Duration(minutes: 1))),
        isFalse,
      );
      expect(
        await ReplyGuard.claim(fp, now: start.add(const Duration(minutes: 11))),
        isTrue,
      );
    });

    test('release بيفك الحجز عشان المحاولة التانية تشتغل', () async {
      final fp = ReplyGuard.fingerprint(chatId: 'c1', text: 'فشل', anchor: 'm1');
      expect(await ReplyGuard.claim(fp), isTrue);
      await ReplyGuard.release(fp);
      expect(await ReplyGuard.claim(fp), isTrue);
    });
  });

  group('كاش الكتم', () {
    test('الكتم بيتحفظ وبينتهي في وقته', () async {
      final until = DateTime.now().add(const Duration(hours: 8));
      await MuteStore.mute('chat-1', until);
      expect(await MuteStore.isMuted('chat-1'), isTrue);
      expect(await MuteStore.isMuted('chat-2'), isFalse);
      expect(
        await MuteStore.isMuted(
          'chat-1',
          now: until.add(const Duration(minutes: 1)),
        ),
        isFalse,
      );
    });

    test('replaceAll بيمسح القديم ويحتفظ باللي لسه شغال', () async {
      await MuteStore.mute('old', DateTime.now().add(const Duration(hours: 1)));
      await MuteStore.replaceAll(<String, DateTime>{
        'new': DateTime.now().add(const Duration(hours: 2)),
        'expired': DateTime.now().subtract(const Duration(minutes: 1)),
      });
      expect(await MuteStore.isMuted('old'), isFalse);
      expect(await MuteStore.isMuted('new'), isTrue);
      expect(await MuteStore.isMuted('expired'), isFalse);
    });

    test('إلغاء الكتم بيرجّع المحادثة تسمع تاني', () async {
      await MuteStore.mute('chat-1', DateTime.now().add(const Duration(hours: 1)));
      await MuteStore.unmute('chat-1');
      expect(await MuteStore.isMuted('chat-1'), isFalse);
    });
  });

  group('id الإشعار', () {
    test('ثابت لنفس المحادثة ومختلف بين المحادثات', () {
      expect(
        NotificationPresenter.idForChat('chat-1'),
        NotificationPresenter.idForChat('chat-1'),
      );
      expect(
        NotificationPresenter.idForChat('chat-1'),
        isNot(NotificationPresenter.idForChat('chat-2')),
      );
      // صفر محجوز للسلوك القديم
      expect(NotificationPresenter.idForChat(''), isNot(0));
    });
  });
}
