import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notification_payload.dart';

/// عرض إشعارات الرسايل — في مكان واحد.
///
/// ليه ملف مستقل؟ نفس الإشعار بيطلع من مسارين: الريل تايم جوه التطبيق،
/// والبوش والتطبيق مقفول (محرك Flutter تاني). لو كل مسار كتب الإشعار
/// بنفسه، الشكل والأكشنز هيفرقوا مع الوقت. هنا الشكل واحد، ومعاه أكشنين:
/// الرد من غير ما التطبيق يتفتح، والكتم.
class NotificationPresenter {
  NotificationPresenter._();

  static final NotificationPresenter instance = NotificationPresenter._();

  static const String channelId = 'messages_channel';
  static const String channelName = 'الرسائل';
  static const String channelDescription = 'إشعارات الرسايل الجديدة';

  /// معرّفات الأكشنز — نفس القيم في [NotificationActions].
  static const String replyActionId = 'reply';
  static const String muteActionId = 'mute';

  /// أقصى طول لمعاينة الرسالة في الإشعار.
  static const int previewLimit = 90;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  bool _ready = false;

  /// بيتنادى لما المستخدم يدوس على الإشعار نفسه (مش على أكشن) — بيفتح المحادثة.
  void Function(String chatId)? onOpenChat;

  /// id ثابت لكل محادثة.
  ///
  /// ليه مش صفر لكلهم زي الأول؟ أكشن الرد بيتبني بـ PendingIntent رقمه
  /// متقاس من id الإشعار. لما كل الإشعارات تبقى صفر، أندرويد بيعتبر
  /// الأكشن بتاعهم نفس الـ PendingIntent ويحدّث الـ extras — يعني الرد
  /// ممكن يروح لمحادثة تانية. رقم مختلف لكل محادثة بيمنع ده من أصله.
  static int idForChat(String chatId) {
    var hash = 0x811c9dc5; // FNV-1a
    for (final unit in chatId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  static String tagForChat(String chatId) => 'chat_$chatId';

  static const List<AndroidNotificationAction> _actions = <AndroidNotificationAction>[
    AndroidNotificationAction(
      replyActionId,
      'رد',
      showsUserInterface: false,
      // مش بنشيل الإشعار على طول: بنحدّثه بعد الإرسال عشان يشوف اللي اتبعت.
      cancelNotification: false,
      allowGeneratedReplies: true,
      semanticAction: SemanticAction.reply,
      inputs: <AndroidNotificationActionInput>[
        AndroidNotificationActionInput(label: 'اكتب الرد'),
      ],
    ),
    AndroidNotificationAction(
      muteActionId,
      'كتم',
      showsUserInterface: false,
      cancelNotification: true,
      semanticAction: SemanticAction.mute,
    ),
  ];

  Future<void> init({DidReceiveBackgroundNotificationResponseCallback? onBackgroundAction}) async {
    if (_ready) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final payload = NotificationPayload.decode(response.payload);
          if (payload != null) onOpenChat?.call(payload.chatId);
        },
        onDidReceiveBackgroundNotificationResponse: onBackgroundAction,
      );
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.high,
        ),
      );
      _ready = true;
    } catch (_) {
      // من غير إشعارات التطبيق بيكمل شغله عادي
      _ready = false;
    }
  }

  bool get available => _ready;

  /// هل الإشعارات مفعّلة من إعدادات النظام؟
  Future<bool> notificationsEnabled() async {
    try {
      await init();
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// إذن الإشعارات (أندرويد 13+).
  Future<void> requestPermission() async {
    try {
      await init();
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (_) {
      // لو رفض، التطبيق شغال عادي — بس مفيش إشعارات
    }
  }

  /// معاينة الرسالة: لو المستخدم قافل المعاينة من الإعدادات بنقول "رسالة
  /// جديدة" عشان الإشعار ما يفضحش المحتوى لو حد شايف الشاشة.
  String preview(String text, {required bool showPreview}) {
    if (!showPreview) return 'رسالة جديدة';
    final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return 'رسالة جديدة';
    if (flat.length <= previewLimit) return flat;
    return '${flat.substring(0, previewLimit)}…';
  }

  /// بيعرض إشعار رسالة جديدة بأكشنز الرد والكتم. بيرجع false لو العرض فشل.
  Future<bool> showMessage({
    required String chatId,
    required String title,
    required String body,
    required bool sound,
    required bool vibrate,
    String? messageId,
    int? seq,
    bool withActions = true,
  }) {
    return _show(
      chatId: chatId,
      title: title,
      body: body,
      sound: sound,
      vibrate: vibrate,
      messageId: messageId,
      seq: seq,
      withActions: withActions,
    );
  }

  /// بعد ما الرد يتبعت: نفس إشعار المحادثة بيتحدّث ويوري اللي اتبعت.
  /// من غير صوت — ده تأكيد إن الرد راح، مش إشعار جديد.
  Future<bool> showSent({
    required String chatId,
    required String title,
    required String text,
  }) {
    return _show(
      chatId: chatId,
      title: title,
      body: 'أنت: $text',
      sound: false,
      vibrate: false,
      withActions: true,
    );
  }

  /// الرد فشل: بنقول للمستخدم إنه ما اتبعتش وليه، والرسالة محفوظة في
  /// الطابور وهتتبعت لما التطبيق يفتح.
  Future<bool> showReplyFailed({
    required String chatId,
    required String title,
    required String text,
  }) {
    return _show(
      chatId: chatId,
      title: title,
      body: 'الرد ما اتبعتش — محفوظ وهيروح أول ما النت يرجع',
      sound: false,
      vibrate: false,
      withActions: true,
    );
  }

  Future<bool> _show({
    required String chatId,
    required String title,
    required String body,
    required bool sound,
    required bool vibrate,
    String? messageId,
    int? seq,
    required bool withActions,
  }) async {
    await init();
    if (!_ready) return false;
    final channel = sound && vibrate
        ? channelId
        : '${channelId}_${sound ? 1 : 0}${vibrate ? 1 : 0}';
    final payload = NotificationPayload(
      chatId: chatId,
      messageId: messageId,
      seq: seq,
      title: title,
    ).encode();
    try {
      // لو الجهاز لسه بياخد إشعار FCM بالشكل القديم (notification object،
      // id = 0 ونفس الـ tag)، بنشيله قبل ما نعرض إشعارنا — وإلا الرسالة
      // الواحدة تطلع إشعارين.
      try {
        await _plugin.cancel(id: 0, tag: tagForChat(chatId));
      } catch (_) {
        // مفيش إشعار قديم — تمام
      }
      await _plugin.show(
        id: idForChat(chatId),
        title: title,
        body: body,
        payload: payload,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            sound && vibrate
                ? channelName
                : '$channelName (${sound ? "صوت" : "صامت"}، ${vibrate ? "اهتزاز" : "بدون اهتزاز"})',
            channelDescription: channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            tag: tagForChat(chatId),
            playSound: sound,
            enableVibration: vibrate,
            // النص الممتد لازم يبقى نص الرسالة نفسه؛ الفاضي كان بيخلي
            // الإشعار في الوضع الممتد يبان فاضي.
            styleInformation: BigTextStyleInformation(body),
            actions: withActions ? _actions : null,
          ),
        ),
      );
      return true;
    } catch (error) {
      if (kDebugMode) debugPrint('notification show failed: $error');
      return false;
    }
  }

  /// شيل إشعار محادثة (بعد الكتم مثلًا).
  Future<void> cancel(String chatId) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(id: idForChat(chatId), tag: tagForChat(chatId));
    } catch (_) {
      // مش حرج
    }
  }
}
