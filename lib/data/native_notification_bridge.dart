import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, immutable, kIsWeb, visibleForTesting;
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
    this.messageId,
    this.payloadJson,
    this.createdAtMs = 0,
  });

  /// رد مكتوب من الإشعار.
  static const String reply = 'reply';

  /// «تحديد كمقروء» من الإشعار.
  static const String markRead = 'mark_read';

  /// «كتم» المحادثة من الإشعار.
  static const String muteChat = 'mute_chat';
  static const String openChat = 'open_chat';

  /// معرّف الفعل في طابور Kotlin — بيه بيتأكّد الاستلام.
  final String actionId;

  /// [reply] أو [markRead] أو [muteChat].
  final String type;

  final String chatId;

  /// نص الرد (فاضي لأي فعل تاني).
  final String text;

  /// الرسالة اللي الفعل اتعمل عليها (لو الفعل مرتبط برسالة).
  final String? messageId;

  /// حمولة إضافية جاية من Kotlin (JSON خام) — بتتفك في مكان التنفيذ.
  final String? payloadJson;

  /// وقت تسجيل الفعل (ملي ثانية). بيفرق بين دوسة جديدة ودوسة قديمة عالقة.
  final int createdAtMs;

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
    final messageId = raw['messageId'];
    final payloadJson = raw['payloadJson'];
    final createdAtMs = raw['createdAtMs'];
    return NativePendingAction(
      actionId: actionId,
      type: type,
      chatId: chatId,
      text: text is String ? text : '',
      messageId: messageId is String && messageId.isNotEmpty ? messageId : null,
      payloadJson: payloadJson is String && payloadJson.isNotEmpty ? payloadJson : null,
      createdAtMs: createdAtMs is num ? createdAtMs.toInt() : 0,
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
  static const String _onPendingAction = 'onPendingActionsAvailable';

  static final NativeNotificationBridge instance = NativeNotificationBridge();

  final MethodChannel _channel;

  void Function()? _onAction;
  bool _listening = false;

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// بيربط معالج الأفعال الجديدة اللي بتوصل والمحرك شغال.
  ///
  /// الأفعال اللي اتسجّلت والتطبيق مقفول بتتقرأ بـ[peekPendingActions] عند
  /// الإقلاع؛ ده مسار تاني أسرع لما المستخدم يرد والتطبيق في الخلفية.
  void listen(void Function() onAction) {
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
    _onAction?.call();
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
    final Map<String, Object?> status = await showMessageWithStatus(
      chatId: chatId,
      messageId: messageId,
      senderName: senderName,
      body: body,
      chatTitle: chatTitle,
      channelId: channelId,
      isGroup: isGroup,
      playSound: playSound,
      vibrate: vibrate,
      timestamp: timestamp,
      avatarBytes: avatarBytes,
    );
    return _displayedStatuses.contains(status['status']);
  }

  /// نفس النداء بس بيرجّع الحالة زي ما Kotlin بيبعتها.
  ///
  /// الحالة هي اللي بتحدد هل ينفع نرجع للمكتبة: `failed_no_display` معناها
  /// مضمون إن `NotificationManager.notify` ماتناداش، وأي حاجة تانية معناها
  /// إن الإشعار ممكن يكون ظهر — والرجوع ساعتها بيعمل إشعارين.
  Future<Map<String, Object?>> showMessageWithStatus({
    required String chatId,
    required String messageId,
    required String senderName,
    required String body,
    String? chatTitle,
    String? channelId,
    String? ownerId,
    bool isGroup = false,
    bool playSound = true,
    bool vibrate = true,
    DateTime? timestamp,
    Uint8List? avatarBytes,
  }) async {
    if (!_supported) return const <String, Object?>{'status': 'unsupported'};
    if (chatId.isEmpty || messageId.isEmpty) {
      return const <String, Object?>{'status': 'invalid_args'};
    }
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'showMessageNotification',
        <String, Object?>{
          'chatId': chatId,
          'messageId': messageId,
          'senderName': senderName,
          'chatTitle': chatTitle ?? senderName,
          'body': body,
          if (channelId != null) 'channelId': channelId,
          if (ownerId != null) 'ownerId': ownerId,
          'isGroup': isGroup,
          'playSound': playSound,
          'vibrate': vibrate,
          'timestampMs':
              (timestamp ?? DateTime.now()).millisecondsSinceEpoch,
          if (avatarBytes != null) 'avatarBytes': avatarBytes,
        },
      );
      return normalizeStatus(raw);
    } on MissingPluginException {
      // القناة نفسها مش مسجّلة في المحرك ده (زي محرك الإشعارات في الخلفية لو
      // البلجن ماتسجلش فيه): النداء ماتوصلش لـKotlin خالص، يعني `notify`
      // ماتناداش — فالرجوع للمكتبة آمن ومفيهوش تكرار.
      return const <String, Object?>{
        'status': 'failed_no_display',
        'reason': 'bridge_missing',
      };
    } on PlatformException catch (e) {
      // `NO_CONTEXT` بيرجع من أول سطر في `onMethodCall` قبل أي عرض. أي كود
      // تاني (BRIDGE_FAILED) ممكن يكون حصل بعد `notify`، فمش آمن نرجّع.
      if (e.code == 'NO_CONTEXT') {
        return const <String, Object?>{
          'status': 'failed_no_display',
          'reason': 'bridge_no_context',
        };
      }
      return <String, Object?>{'status': 'failed_ambiguous', 'reason': e.code};
    } catch (e) {
      // النداء نفسه رمى: ممكن يكون الكود اتنفّذ في Kotlin والرد ضاع.
      return <String, Object?>{'status': 'failed_ambiguous', 'reason': '$e'};
    }
  }

  /// الحالات اللي معناها «فيه إشعار ظاهر» (أو هيتعرض، ومش محتاج بديل).
  static const Set<Object?> _displayedStatuses = <Object?>{
    'posted',
    'suppressed_duplicate',
    'suppressed_muted',
  };

  /// توحيد شكل الرد: النسخ القديمة كانت بترجّع `bool`، والجديدة بترجّع خريطة.
  @visibleForTesting
  static Map<String, Object?> normalizeStatus(Object? raw) {
    if (raw is Map) {
      return raw.map<String, Object?>(
        (Object? key, Object? value) => MapEntry<String, Object?>('$key', value),
      );
    }
    if (raw is bool) {
      return <String, Object?>{
        'status': raw ? 'posted' : 'failed_no_display',
      };
    }
    return const <String, Object?>{
      'status': 'failed_ambiguous',
      'reason': 'unexpected_reply',
    };
  }

  /// راية الباك-إند الحيّة (من SharedPreferences الأصلية في Kotlin).
  Future<String> getNotificationBackend() async {
    if (!_supported) return 'legacy';
    try {
      final String? backend =
          await _channel.invokeMethod<String>('getNotificationBackend');
      return backend == 'native' ? 'native' : 'legacy';
    } catch (_) {
      // القناة مش متاحة: نفشل مقفولين على المسار القديم (مفيش إشعارين).
      return 'legacy';
    }
  }

  /// هل حد كتب راية الباك-إند قبل كده؟ (اختيار مستخدم أو رجوع تلقائي)
  ///
  /// التحويل الأولي للمسار الأصلي بيحصل لما ترجّع `false` بس. أي فشل في
  /// القراءة بيرجّع `true`: مش عارفين يعني مانغيّرش حاجة، ونفضل على اللي
  /// متخزّن بدل ما نحوّل جهاز بايظ.
  Future<bool> hasBackendChoice() async {
    if (!_supported) return true;
    try {
      final bool? chosen =
          await _channel.invokeMethod<bool>('hasNotificationBackendChoice');
      return chosen ?? false;
    } catch (_) {
      return true;
    }
  }

  /// بتغيّر الراية. بيرجّع false لو Kotlin ماقدرش يكتب القيمة.
  Future<bool> setNotificationBackend(String backend) async {
    if (!_supported) return false;
    try {
      final bool? changed = await _channel.invokeMethod<bool>(
        'setNotificationBackend',
        <String, Object?>{'backend': backend},
      );
      return changed ?? false;
    } catch (_) {
      return false;
    }
  }

  /// هل قناة إشعارات الرسايل مكتومة من إعدادات النظام؟
  ///
  /// `areNotificationsEnabled` بتحكي عن إذن **التطبيق** بس. المستخدم ممكن
  /// يكتم قناة «الرسايل» لوحدها من شاشة النظام، وساعتها كل إشعار بيتسكّت
  /// والشاشة لسه بتقول «مفعّل». `null` = مش عارفين (جسر مش متاح، أو
  /// أندرويد أقل من 8، أو مفيش قنوات لسه).
  Future<bool?> messageChannelMuted() async {
    if (!_supported) return null;
    try {
      final Map<String, Object?>? state = await _channel
          .invokeMapMethod<String, Object?>('messageChannelState')
          .timeout(const Duration(seconds: 3)); // design-lint: ok (مهلة قراءة)
      final muted = state?['muted'];
      return muted is bool ? muted : null;
    } catch (_) {
      return null;
    }
  }

  /// بيحجز مفتاح الإشعار في سجل Kotlin (SQLite) قبل العرض.
  ///
  /// `status`: `acquired` (ومعاها `claimToken`) أو `already_posted` أو
  /// `in_flight`.
  Future<Map<String, Object?>> claimNotification({
    required String dedupeKey,
    required String chatId,
    String? messageId,
    required String backend,
  }) async {
    if (!_supported) return const <String, Object?>{'status': 'unsupported'};
    try {
      final Object? raw = await _channel.invokeMethod<Object?>(
        'claimNotification',
        <String, Object?>{
          'dedupeKey': dedupeKey,
          'chatId': chatId,
          'messageId': messageId,
          'backend': backend,
        },
      );
      return normalizeStatus(raw);
    } catch (e) {
      return <String, Object?>{'status': 'unavailable', 'reason': '$e'};
    }
  }

  Future<void> markNotificationPosted({
    required String dedupeKey,
    required String claimToken,
  }) async {
    if (!_supported || claimToken.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('markNotificationPosted', <String, Object?>{
        'dedupeKey': dedupeKey,
        'claimToken': claimToken,
      });
    } catch (_) {
      // الحجز هينتهي بالـlease، والفحص على الدرج بيمنع التكرار بعدها
    }
  }

  Future<void> releaseNotificationClaim({
    required String dedupeKey,
    required String claimToken,
  }) async {
    if (!_supported || claimToken.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('releaseNotificationClaim', <String, Object?>{
        'dedupeKey': dedupeKey,
        'claimToken': claimToken,
      });
    } catch (_) {
      // نفس الكلام: الـlease بينتهي لوحده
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

  /// بيمسح كارت المحادثة كله من الدرج (اتقرأت أو الحساب خرج).
  ///
  /// كارت المسار الأصلي ليه tag/id مختلف عن كارت المكتبة، فمسح واحد من
  /// الاتنين مش بيمسح التاني — والاتنين لازم يتنادوا وقت المسح.
  Future<void> cancelChatNotification(String chatId) async {
    if (!_supported || chatId.isEmpty) return;
    try {
      await _channel.invokeMethod<void>(
        'cancelChatNotification',
        <String, Object?>{'chatId': chatId},
      );
    } catch (_) {
      // الكارت ممكن يكون اتشال خلاص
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
