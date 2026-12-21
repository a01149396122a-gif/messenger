import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'app_settings.dart';
import 'mute_store.dart';
import 'notification_payload.dart';
import 'notification_presenter.dart';
import 'outbox.dart';
import 'reply_guard.dart';
import 'supabase_bootstrap.dart';
import 'supabase_chat_repository.dart';

/// الرد والكتم من الإشعار — من غير ما التطبيق يتفتح.
///
/// أندرويد بينادي [notificationActionHandler] من BroadcastReceiver، والبلجن
/// بيشغّل محرك Flutter لوحده للنداء ده. يعني الكود هنا بيشتغل والتطبيق في
/// الخلفية أو مقفول خالص، ومفيش شاشة ولا `NotificationService` بتاع الواجهة
/// معانا. عشان كده كل حاجة محتاجة (الجلسة، المحادثة، إعدادات الإشعار)
/// بتتقرا من التخزين المحلي أو من السيرفر، مش من ذاكرة الواجهة.
@pragma('vm:entry-point')
Future<void> notificationActionHandler(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await NotificationActions.handle(response);
  } catch (_) {
    // الرد مش حرج للتطبيق — بس ما يوقعش المحرك
  }
}

class NotificationActions {
  NotificationActions._();

  /// مدة الكتم من الإشعار — نفس "٨ ساعات" اللي في قايمة المحادثة.
  static const Duration muteDuration = Duration(hours: 8);

  static Future<void> handle(NotificationResponse response) async {
    final payload = NotificationPayload.decode(response.payload);
    if (payload == null) return;
    switch (response.actionId) {
      case NotificationPresenter.replyActionId:
        await _reply(payload, response.input ?? '');
      case NotificationPresenter.muteActionId:
        await _mute(payload);
    }
  }

  // ================= الرد =================

  static Future<void> _reply(NotificationPayload payload, String input) async {
    final text = input.trim();
    // نص فاضي = المستخدم قفل لوحة الرد من غير ما يكتب؛ مفيش حاجة تتبعت
    // والإشعار يفضل زي ما هو.
    if (text.isEmpty) return;

    final title = payload.title ?? 'رسالة جديدة';
    final client = await ensureSupabaseClient();
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      // مش قادرين نعرف مين صاحب الجهاز — بنسيب الإشعار ونطلب فتح التطبيق.
      await NotificationPresenter.instance.showMessage(
        chatId: payload.chatId,
        title: title,
        body: 'افتح التطبيق عشان ترد',
        sound: false,
        vibrate: false,
      );
      return;
    }

    final fingerprint = ReplyGuard.fingerprint(
      chatId: payload.chatId,
      text: text,
      anchor: payload.messageId ?? payload.seq?.toString(),
    );
    if (!await ReplyGuard.claim(fingerprint)) {
      // نفس الرد اتبعت من شوية (دوسة مكررة أو النظام أعاد الـ broadcast).
      // مش بنبعت تاني ومش بنلمس الشبكة.
      await NotificationPresenter.instance.showSent(
        chatId: payload.chatId,
        title: title,
        text: text,
      );
      return;
    }

    final clientMsgId = ReplyGuard.clientMsgIdFor(fingerprint);
    final repository = SupabaseChatRepository(client: client);
    try {
      final sent = await repository.sendMessage(
        chatId: payload.chatId,
        senderId: user.id,
        text: text,
        clientMsgId: clientMsgId,
      );
      if (sent == null) throw StateError('send returned null');
      await NotificationPresenter.instance.showSent(
        chatId: payload.chatId,
        title: title,
        text: text,
      );
    } catch (_) {
      // الإرسال فشل: بنفك الحجز ونحفظ الرد في طابور الإرسال بنفس
      // client_msg_id. لو كان وصل السيرفر فعلاً، إعادة الإرسال بنفس
      // المعرّف مش بتخزّن رسالة تانية.
      await ReplyGuard.release(fingerprint);
      await _enqueue(user.id, payload.chatId, text, clientMsgId);
      await NotificationPresenter.instance.showReplyFailed(
        chatId: payload.chatId,
        title: title,
        text: text,
      );
    }
  }

  static Future<void> _enqueue(
    String uid,
    String chatId,
    String text,
    String clientMsgId,
  ) async {
    try {
      await Outbox.instance.useUser(uid);
      await Outbox.instance.enqueue(
        OutboxItem(
          clientMsgId: clientMsgId,
          chatId: chatId,
          text: text,
          createdAt: DateTime.now(),
        ),
      );
    } catch (_) {
      // الطابور نفسه فشل — الإشعار قال للمستخدم إن الرد ما اتبعتش
    }
  }

  // ================= الكتم =================

  static Future<void> _mute(NotificationPayload payload) async {
    final until = DateTime.now().add(muteDuration);
    // المحلي الأول: الكتم لازم يشتغل حتى لو النت واقع.
    await MuteStore.mute(payload.chatId, until);
    final client = await ensureSupabaseClient();
    final user = client?.auth.currentUser;
    if (client != null && user != null) {
      try {
        await SupabaseChatRepository(client: client)
            .setChatMute(payload.chatId, until);
      } catch (_) {
        // السيرفر مش متاح — الكتم المحلي شغال، والواجهة هتزامنه لما تفتح
      }
    }
    await NotificationPresenter.instance.cancel(payload.chatId);
  }

  /// إعدادات الإشعار (نغمة/اهتزاز/معاينة) — نفس اللي الواجهة بتستخدمه.
  static Future<AppSettings> settings() async {
    final settings = AppSettings.instance;
    await settings.load();
    return settings;
  }
}
