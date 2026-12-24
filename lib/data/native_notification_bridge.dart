import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, immutable, kIsWeb;
import 'package:flutter/services.dart';

/// فعل واحد عمله المستخدم من إشعار النظام والتطبيق مقفول (أو في الخلفية).
///
/// الأوامر دي بتتخزّن على الجهاز في Kotlin (طابور at-least-once) لحد ما
/// الـDart يستلمها ويأكّدها — من غير كده الرد اللي بيتكتب من شاشة القفل
/// بيضيع لما التطبيق يكون مقفول.
@immutable
class NativePendingAction {
  const NativePendingAction({
    required this.actionId,
    required this.type,
    required this.chatId,
    this.text = '',
  });

  /// رد مكتوب من الإشعار.
  static const String reply = 'reply';

  /// «تحديد كمقروء» من الإشعار.
  static const String markRead = 'mark_read';

  /// «كتم» المحادثة من الإشعار.
  static const String muteChat = 'mute_chat';

  /// معرّف الفعل في طابور Kotlin — بيه بيتأكّد الاستلام.
  final String actionId;

  /// [reply] أو [markRead] أو [muteChat].
  final String type;

  final String chatId;

  /// نص الرد (فاضي لأي فعل تاني).
  final String text;

  bool get isReply => type == reply;

  /// من حمولة قناة الطريقة. بيرجّع null لو الحمولة ناقصة أو مش معروفة —
  /// فعل مش مفهوم مايتنفّذش ومايتأكّدش، ويفضل في الطابور بدل ما يضيع سكوت.
  static NativePendingAction? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final actionId = raw['actionId'];
    final type = raw['type'];
    final chatId = raw['chatId'];
    if (actionId is! String || actionId.isEmpty) return null;
    if (type is! String || type.isEmpty) return null;
    if (chatId is! String || chatId.isEmpty) return null;
    final text = raw['text'];
    return NativePendingAction(
      actionId: actionId,
      type: type,
      chatId: chatId,
      text: text is String ? text : '',
    );
  }
}

/// الطرف الـDart من جسر الإشعارات الأصلي (`RasayelNotificationBridge.kt`).
///
/// المسؤوليات: عرض كارت المحادثة ([showMessage])، قراءة طابور الأفعال
/// وتأكيدها، مسح إشعار رسالة اتشالت، وطلب تبديل أيقونة التطبيق.
///
/// العرض بقى على الجسر الأصلي (`RasayelNotificationBridge.kt`): كارت
/// `MessagingStyle` بسجل آخر رسائل المحادثة ورد مباشر من شاشة القفل.
///
/// كل نداء بيتحوّل لـ«مفيش» على غير أندرويد وفي الاختبارات (مفيش قناة
/// أصلية هناك)، فالمستدعي مش محتاج يتحقق من المنصة.
class NativeNotificationBridge {
  NativeNotificationBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'rasayel/native_bridge';

  /// اسم النداء اللي Kotlin بينده عليه لما فعل جديد يتسجّل والمحرك صاحي.
  static const String _onPendingAction = 'onNativePendingAction';

  static final NativeNotificationBridge instance = NativeNotificationBridge();

  final MethodChannel _channel;

  void Function(NativePendingAction action)? _onAction;
  bool _listening = false;

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// بيربط معالج الأفعال الجديدة اللي بتوصل والمحرك شغال.
  ///
  /// الأفعال اللي اتسجّلت والتطبيق مقفول بتتقرأ بـ[peekPendingActions] عند
  /// الإقلاع؛ ده مسار تاني أسرع لما المستخدم يرد والتطبيق في الخلفية.
  void listen(void Function(NativePendingAction action) onAction) {
    _onAction = onAction;
    if (_listening || !_supported) return;
    _listening = true;
    _channel.setMethodCallHandler(_handleCall);
  }

  /// للمختبارات: فك المعالج من القناة.
  void stopListening() {
    _onAction = null;
    if (!_listening) return;
    _listening = false;
    _channel.setMethodCallHandler(null);
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method != _onPendingAction) return;
    final action = NativePendingAction.fromMap(call.arguments);
    if (action != null) _onAction?.call(action);
  }

  /// بيعرض/بيحدّث كارت إشعار المحادثة على الجسر الأصلي.
  ///
  /// نفس النداء لنفس المحادثة بيحدّث الكارت بدل ما يعمل واحد جديد (الجسر
  /// بيحتفظ بسجل الرسائل لكل محادثة). بيرجّع `false` لو المنصة مش أندرويد
  /// أو النداء فشل، عشان المستدعي يعرف يستخدم المسار البديل.
  Future<bool> showMessage({
    required String chatId,
    required String messageId,
    required String senderName,
    required String body,
    String? chatTitle,
    String? channelId,
    bool isGroup = false,
    bool playSound = true,
    bool vibrate = true,
    DateTime? timestamp,
    Uint8List? avatarBytes,
  }) async {
    if (!_supported) return false;
    if (chatId.isEmpty || messageId.isEmpty) return false;
    try {
      final bool? ok = await _channel.invokeMethod<bool>(
        'showMessageNotification',
        <String, Object?>{
          'chatId': chatId,
          'messageId': messageId,
          'senderName': senderName,
          'chatTitle': chatTitle ?? senderName,
          'body': body,
          if (channelId != null) 'channelId': channelId,
          'isGroup': isGroup,
          'playSound': playSound,
          'vibrate': vibrate,
          'timestampMs':
              (timestamp ?? DateTime.now()).millisecondsSinceEpoch,
          if (avatarBytes != null) 'avatarBytes': avatarBytes,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// بتسجّل الرسالة في سجل المحادثة عند الجسر عشان **ملخّصه** يعدّها،
  /// من غير ما تعرض كارت. بتتنادى لما نعرض من المكتبة (المسار البديل):
  /// كده الملخّص بيفضل من مصدر عدّ واحد.
  Future<bool> recordMessageForSummary({
    required String chatId,
    required String messageId,
    required String senderName,
    required String body,
    String? chatTitle,
    String? channelId,
    bool isGroup = false,
    DateTime? timestamp,
  }) async {
    if (!_supported) return false;
    if (chatId.isEmpty || messageId.isEmpty) return false;
    try {
      final bool? ok = await _channel.invokeMethod<bool>(
        'recordMessageForSummary',
        <String, Object?>{
          'chatId': chatId,
          'messageId': messageId,
          'senderName': senderName,
          'body': body,
          'chatTitle': chatTitle ?? senderName,
          if (channelId != null) 'channelId': channelId,
          'isGroup': isGroup,
          'timestampMs':
              (timestamp ?? DateTime.now()).millisecondsSinceEpoch,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// الأفعال المستنية في طابور Kotlin (الأقدم الأول).
  Future<List<NativePendingAction>> peekPendingActions() async {
    if (!_supported) return const <NativePendingAction>[];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('peekPendingActions');
      if (raw == null) return const <NativePendingAction>[];
      return raw
          .map(NativePendingAction.fromMap)
          .whereType<NativePendingAction>()
          .toList(growable: false);
    } catch (_) {
      // مفيش جسر على الجهاز ده (أو القناة اتقفلت): مفيش أفعال مستنية.
      return const <NativePendingAction>[];
    }
  }

  /// «استلمت الفعل» — بيتنادى بعد ما الفعل يتنفّذ فعلاً.
  ///
  /// التأكيد بعد التنفيذ مش قبله: لو التطبيق اتقفل في النص، الفعل بيفضل في
  /// الطابور ويتنفّذ تاني بدل ما يضيع. التكرار هنا مقبول (الطابور
  /// at-least-once)، ومحتواه مفتاح إرسال واحد للرد.
  Future<void> ackPendingAction(String actionId) async {
    if (!_supported || actionId.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('ackPendingAction', <String, Object?>{
        'actionId': actionId,
      });
    } catch (_) {
      // الفعل هيتقرا تاني في الفتحة الجاية — مش خسارة
    }
  }

  /// مسح رسالة من كارت إشعار المحادثة (اتشالت أو اتحذفت للجميع).
  Future<void> revokeMessageNotification({
    required String chatId,
    required String messageId,
  }) async {
    if (!_supported || chatId.isEmpty || messageId.isEmpty) return;
    try {
      await _channel.invokeMethod<void>(
        'revokeMessageNotification',
        <String, Object?>{'chatId': chatId, 'messageId': messageId},
      );
    } catch (_) {
      // الإشعار هيتصلّح لوحده أول رسالة جديدة
    }
  }

  /// بيطلب تبديل أيقونة التطبيق.
  ///
  /// الطلب بيتخزّن، والتنفيذ الفعلي بيحصل في `MainActivity.onStop()` —
  /// تعطيل الـactivity اللي بيستقبل الـintent والتطبيق شغال بيقفله.
  /// بيرجّع false لو الاسم مش في قائمة Kotlin المسموحة.
  Future<bool> scheduleLauncherIcon(String alias) async {
    if (!_supported || alias.isEmpty) return false;
    try {
      final accepted = await _channel.invokeMethod<bool>(
        'scheduleLauncherIcon',
        <String, Object?>{'alias': alias},
      );
      return accepted ?? false;
    } catch (_) {
      return false;
    }
  }
}
