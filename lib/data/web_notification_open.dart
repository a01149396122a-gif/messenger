/// فتح المحادثة من إشعار الويب.
///
/// على الويب مفيش FCM في التطبيق، فالإشعار بيطلع من الـservice worker
/// (web/sw.js). الدوس عليه بيوصل هنا بطريقتين:
///   ١) التطبيق مقفول: الـSW بيفتحه على `?chat=<id>` — بنقراها عند الإقلاع.
///   ٢) التطبيق مفتوح في تاب: الـSW بيركّز على التاب ويبعت رسالة
///      `{type: 'open-chat', chatId}` — بنسمعها ونفتح المحادثة.
export 'web_notification_open_stub.dart'
    if (dart.library.js_interop) 'web_notification_open_web.dart';
