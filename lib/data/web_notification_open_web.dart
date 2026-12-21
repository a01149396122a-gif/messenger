import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'notification_open_link.dart';
import 'push_service.dart';

/// بيوصل المحادثة اللي اتفتحت من إشعار الويب لمسار الفتح العادي
/// (نفس مسار إشعار FCM: PushService.openChat).
void listenForNotificationClicks() {
  // ١) إشعار والتطبيق مقفول: المحادثة جاية في اللينك.
  final fromLink = chatIdFromUri(Uri.base);
  if (fromLink != null) PushService.instance.openChat(fromLink);

  // ٢) إشعار والتطبيق مفتوح في تاب: رسالة من الـservice worker.
  try {
    web.window.navigator.serviceWorker.addEventListener(
      'message',
      ((web.Event event) {
        final data = (event as web.MessageEvent).data;
        if (data == null) return;
        final decoded = data.dartify();
        if (decoded is! Map) return;
        if ('${decoded['type'] ?? ''}' != 'open-chat') return;
        final chatId = '${decoded['chatId'] ?? ''}'.trim();
        if (chatId.isEmpty) return;
        PushService.instance.openChat(chatId);
      }).toJS,
    );
  } catch (_) {
    // من غير service worker التطبيق شغال عادي
  }
}
