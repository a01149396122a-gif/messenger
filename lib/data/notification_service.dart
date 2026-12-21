import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notification_privacy/notification_privacy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'delivery_marker.dart';
import 'user_realtime.dart';
import 'chat_repository.dart';
import 'keep_alive_service.dart';
import 'models/chat_summary.dart';
import 'models/message.dart';
import 'notified_log.dart';
import 'app_lock_service.dart';
import 'app_settings.dart';

/// إشعارات الرسايل الجديدة جوه التطبيق (من غير Firebase).
///
/// الفكرة:
/// 1) بنشترك في قناة الـ realtime بتاعة كل محادثة المستخدم عضو فيها.
/// 2) لما إشارة رسالة جديدة توصل، بنقرأ الرسالة نفسها (RLS بتتحقق).
/// 3) لو مش رسالة أنا كاتبها، ومش المحادثة المفتوحة على الشاشة، بنطلع
///    إشعار محلي فيه اسم المرسل وأول الرسالة.
/// 4) خدمة أمامية بتخلي التطبيق عايش في الخلفية عشان القنوات ما تقفلش.
class NotificationService with WidgetsBindingObserver {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  // v2: الشانل القديم (messages_channel) اتعمل من غير اهتزاز، وإعدادات
  // الشانل في أندرويد مبتتغيّرش بعد الإنشاء — فبنجيب شانل جديد بالاهتزاز.
  static const String _channelId = 'messages_channel_v2';
  static const String _channelName = 'الرسائل';
  static const String _channelDescription = 'إشعارات الرسايل الجديدة';
  static const int _previewLimit = 90;
  /// مجموعة إشعارات المحادثات + ملخّصها، عشان المحادثات تتجمّع مع بعض.
  static const String _groupKey = 'messages';
  /// عدّاد غير المقروء لكل محادثة — بيتحط على الإشعار كرقم (بادج).
  final Map<String, int> _unread = <String, int>{};
  /// المحادثة المفتوحة وقت ما التطبيق راح للخلفية (بنرجّعها عند الرجوع).
  String? _pausedActiveChat;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final Map<String, ChatSummary> _chats = <String, ChatSummary>{};
  /// قناة المستخدم الواحدة — جاهزة لبث السيرفر على `user:<uid>`.
  StreamSubscription<Map<String, dynamic>>? _messageSub;

  /// بيتنادى لما المستخدم يدوس على إشعار محلي — بنوصّله لنفس مسار
  /// الدوس على إشعار FCM (يفتح المحادثة).
  void Function(String chatId)? onOpenChat;

  bool _pluginReady = false;
  bool _observing = false;
  String? _uid;
  String? _activeChatId;
  ChatRepository? _repository;

  /// المحادثة المفتوحة على الشاشة دلوقتي — مش بنبعت إشعار عنها.
  void setActiveChat(String? chatId) {
    _activeChatId = chatId;
    if (chatId == null) {
      _pausedActiveChat = null;
    } else {
      // فتح المحادثة = اتقرأت: البادج بتاعها بيتصفّر
      _unread.remove(chatId);
    }
  }

  /// المحادثات المكتومة — بنسكت عنها تمامًا.
  Set<String> _mutedChats = <String>{};

  void setMutedChats(Set<String> chatIds) {
    _mutedChats = chatIds;
  }

  Future<void> init() async {
    if (_pluginReady) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final chatId = response.payload;
          if (chatId != null && chatId.isNotEmpty) {
            onOpenChat?.call(chatId);
          }
        },
      );
      final android =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        // أربع شانلات: (صوت+اهتزاز) / (صوت) / (اهتزاز) / (صامت).
        // الشانل هو اللي بيحدد الصوت والاهتزاز في أندرويد ٨+، مش الإشعار.
        for (final sound in const [true, false]) {
          for (final vibrate in const [true, false]) {
            await android.createNotificationChannel(
              AndroidNotificationChannel(
                _channelIdFor(sound: sound, vibrate: vibrate),
                _channelTitle(sound: sound, vibrate: vibrate),
                description: _channelDescription,
                importance: Importance.high,
                playSound: sound,
                enableVibration: vibrate,
                vibrationPattern:
                    vibrate ? Int64List.fromList(const [0, 250, 180, 250]) : null,
                enableLights: true,
                showBadge: true,
              ),
            );
          }
        }
      }
      _pluginReady = true;
    } catch (_) {
      // من غير إشعارات التطبيق بيكمل شغله عادي
    }
  }

  /// هل البلجن جاهز على الجهاز ده؟ في الاختبارات (من غير منصة) بيكون false،
  /// فبنستخدمها عشان ما نطلبش إذن ولا نعرض حوارات في بيئة مش حقيقية.
  bool get available => _pluginReady;

  /// هل الإشعارات مفعّلة من إعدادات النظام؟
  Future<bool> notificationsEnabled() async {
    try {
      await init();
      final android =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// إذن الإشعارات (أندرويد 13+) — بيتطلب **بعد** تسجيل الدخول ومعاه
  /// شرح بالعربي، مش قبل أول إطار. الطلب في main() كان بيطلع على شاشة
  /// فاضية من غير نافذة جاهزة، وبيرجع مرفوض بصمت على بعض الأجهزة.
  Future<void> requestPermission() async {
    try {
      await init();
      final android =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (_) {
      // لو رفض، التطبيق شغال عادي — بس مفيش إشعارات
    }
  }

  /// بيتنادى بعد ما المستخدم يسجّل دخوله ويبقى عنده بروفايل.
  Future<void> start({required String uid, required ChatRepository repository}) async {
    _repository = repository;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }

    _uid = uid;
    _messageSub ??= UserRealtime.instance.messages.listen((payload) {
      final chatId = payload['chat_id'];
      if (chatId is String && chatId.isNotEmpty) {
        unawaited(_onSignal(chatId, payload));
      }
    });
    await init();
    await _refreshChats();
  }

  Future<void> stop() async {
    _uid = null;
    _repository = null;
    _activeChatId = null;
    _chats.clear();
    unawaited(NotifiedLog.instance.clear());
    final messageSub = _messageSub;
    _messageSub = null;
    await messageSub?.cancel();
    await KeepAliveService.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      // مبنبدأش خدمة أمامية من حالة paused: أندرويد 12+ بيرفض البدء
      // وهو في الخلفية (ForegroundServiceStartNotAllowedException)،
      // وأندرويد 14+ بيرفض أي خدمة من غير نوع معلن. الإشعارات في
      // الخلفية مسؤولية FCM، والخدمة دي بقت للاستخدام اليدوي بس.
      //
      // التطبيق في الخلفية = المستخدم مش قاعد قدام المحادثة، حتى لو كانت
      // آخر شاشة مفتوحة. من غير السطرين دول أي رسالة في المحادثة دي
      // كانت بتتسكت وهي في الخلفية.
      _pausedActiveChat = _activeChatId;
      _activeChatId = null;
    } else if (state == AppLifecycleState.resumed) {
      _activeChatId = _pausedActiveChat;
      _pausedActiveChat = null;
      unawaited(KeepAliveService.stop());
      if (_uid != null) {
        unawaited(_refreshChats());
      }
    }
  }

  // ================= الاشتراك في المحادثات =================

  Future<void> _refreshChats() async {
    final repository = _repository;
    final uid = _uid;
    if (repository == null || uid == null) return;

    List<ChatSummary> chats;
    try {
      chats = await repository.loadChats();
    } catch (_) {
      return;
    }

    if (_uid != uid) return;
    _chats
      ..clear()
      ..addEntries(chats.map((chat) => MapEntry(chat.id, chat)));

    // الرسايل اللي وصلت والتطبيق مقفول: قناة المستخدم مبتبعتش إشارة لجهاز
    // قافل، فمفيش حدث يقول «وصلت». أول ما القايمة تتحمّل (بداية التشغيل أو
    // الرجوع من الخلفية) الجهاز بيعرف آخر رقم في كل محادثة فيها غير مقروء،
    // وده بالظبط اللي بيتبلّغ عنه كتسليم.
    for (final chat in chats) {
      if (chat.unreadCount > 0 && chat.seq > 0) {
        unawaited(DeliveryMarker.instance.markNow(chat.id, chat.seq));
      }
    }

  }

  // ================= إشعار الرسالة =================

  Future<void> _onSignal(String chatId, Map<String, dynamic> payload) async {
    if (suppressForActiveChat(
      isActiveChat: chatId == _activeChatId,
      locked: AppLockService.instance.isLocked,
    )) {
      return;
    }
    if (_mutedChats.contains(chatId)) return;

    final inner = payload['payload'];
    final data = inner is Map ? Map<String, dynamic>.from(inner) : payload;
    final seq = (data['seq'] as num?)?.toInt();
    if (seq == null || seq <= 0) return;
    // إشارة التعديل والحذف بتيجي على نفس القناة — مش رسالة جديدة،
    // ومينفعش تطلع إشعار (كان تعديل لرسالة حديثة بيعمل رنّة كاذبة).
    final event = data['event'];
    if (event is String && event != 'INSERT') return;

    final uid = _uid;
    if (uid == null) return;

    final senderId = data['sender_id'] as String?;
    if (senderId != null && senderId == uid) return;

    // الحجز **قبل** أي قراءة: مسار FCM بيسابق المسار ده على نفس المفاتيح،
    // فلو هو كسب يبقى مفيش داعي نقرا الصف أصلاً. (قبل كده كنا بنقرا ثم
    // نحجز، وكانت القراءة بتضيع كل مرة FCM يكسب.)
    final messageId = data['message_id'] as String?;
    final keys = <String>[
      NotifiedLog.keyFor(chatId: chatId, seq: seq),
      if (messageId != null && messageId.isNotEmpty)
        NotifiedLog.keyForMessage(messageId),
    ];
    if (!await NotifiedLog.instance.claimAny(keys)) return;

    // المعاينة بقت جاية مع الإشارة نفسها (patch_039): مفيش قراءة خالص في
    // الحالة العادية. لو المفتاح مش موجود (سيرفر لسه قديم) بنقرا الصف زي
    // الأول، ونرجّع الحجز لو القراءة فشلت عشان مسار FCM يقدر يعرض.
    final preview = data['preview'];
    if (preview is String) {
      await _showSignalNotification(
        chatId: chatId,
        uid: uid,
        senderId: senderId,
        keys: keys,
        text: preview,
      );
      return;
    }

    ChatMessage message;
    try {
      final row = await Supabase.instance.client
          .from('messages')
          .select()
          .eq('chat_id', chatId)
          .eq('seq', seq)
          .maybeSingle();
      if (row == null) {
        await NotifiedLog.instance.releaseAll(keys);
        return;
      }
      message = ChatMessage.fromMap(row);
    } catch (_) {
      await NotifiedLog.instance.releaseAll(keys);
      return;
    }

    if (message.senderId == uid || message.isDeleted) {
      await NotifiedLog.instance.releaseAll(keys);
      return;
    }

    await _showSignalNotification(
      chatId: chatId,
      uid: uid,
      senderId: message.senderId,
      keys: keys,
      text: message.content,
    );
  }

  /// بيعرض إشعار الرسالة من نص جاهز، ويرجّع الحجز لو العرض نفسه فشل.
  Future<void> _showSignalNotification({
    required String chatId,
    required String uid,
    required String? senderId,
    required List<String> keys,
    required String text,
  }) async {
    final chat = _chats[chatId];
    final name = senderId == null ? '' : (chat?.nameOf(senderId) ?? '');
    final sender = name.isEmpty ? 'رسالة جديدة' : name;
    final title = (chat != null && chat.isGroup) ? '${chat.titleFor(uid)} · $sender' : sender;

    final shown = await _show(
      chatId: chatId,
      title: title,
      body: _preview(text),
    );
    // لو العرض نفسه فشل، بنرجّع المفاتيح عشان مسار تاني يقدر يعرض.
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  /// نص الإشعار اللي بيتعرض فعلاً.
  ///
  /// القاعدة: النص بيبان بس لو المعاينة مفعّلة **والتطبيق مفتوح**. غير كده
  /// الإشعار بيقول «رسالة جديدة» والاسم بس في العنوان. دالة صريحة عشان
  /// الاختبارات تتحقق من السلوك من غير بلجن إشعارات.
  /// النص اللي شاشة قفل الموبايل بتعرضه لما الجسم فيه نص حقيقي.
  static const String safeBody = 'رسالة جديدة';

  /// هل الإشعار ده محتاج نسخة عامة؟ (جسمه فيه نص رسالة)
  @visibleForTesting
  static bool needsPublicVersion({
    required bool previewEnabled,
    required bool locked,
  }) {
    return previewEnabled && !locked;
  }

  @visibleForTesting
  static String visibleBody(
    String text, {
    required bool previewEnabled,
    required bool locked,
  }) {
    if (!previewEnabled || locked) return 'رسالة جديدة';
    final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return 'رسالة جديدة';
    return flat;
  }

  /// المحادثة المفتوحة بتسكت الإشعار — بس طول ما المستخدم شايفها.
  /// والتطبيق مقفول هو مش شايف حاجة: الشاشة قدامه شاشة القفل، فالسكوت هنا
  /// معناه إن الرسالة تفضل من غير أي تنبيه لحد ما يفتح التطبيق بنفسه.
  @visibleForTesting
  static bool suppressForActiveChat({
    required bool isActiveChat,
    required bool locked,
  }) {
    return isActiveChat && !locked;
  }

  String _preview(String text) {
    final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return 'رسالة جديدة';
    if (flat.length <= _previewLimit) return flat;
    return '${flat.substring(0, _previewLimit)}…';
  }

  /// معرّف الشانل حسب اختيار المستخدم — كل تركيبة ليها شانل، لأن أندرويد
  /// بيثبّت إعدادات الشانل أول ما يتعمل.
  String _channelIdFor({required bool sound, required bool vibrate}) {
    if (sound && vibrate) return _channelId;
    return '${_channelId}_${sound ? 1 : 0}${vibrate ? 1 : 0}';
  }

  String _channelTitle({required bool sound, required bool vibrate}) {
    if (sound && vibrate) return _channelName;
    return '$_channelName (${sound ? "صوت" : "صامت"}، ${vibrate ? "اهتزاز" : "بدون اهتزاز"})';
  }

  Future<bool> _show({
    required String chatId,
    required String title,
    required String body,
    bool silent = false,
  }) async {
    if (!_pluginReady) return false;
    final options = AppSettings.instance;
    // silent: الرسالة عدّت سقف الإشعارات في الدقيقة — بتتحدّث في نفس الإشعار
    // من غير صوت ولا اهتزاز، والعداد بيزيد. مفيش رسالة بتضيع.
    final sound = silent ? false : options.notificationSound.value;
    final vibrate = silent ? false : options.notificationVibrate.value;
    // نص الرسالة بيبان بس لو المستخدم فعّل المعاينة **والتطبيق مش مقفول**.
    final visible = visibleBody(
      body,
      previewEnabled: options.notificationPreview.value,
      locked: AppLockService.instance.isLocked,
    );
    final channel = _channelIdFor(sound: sound, vibrate: vibrate);
    final displayBody = visible;
    final unread = (_unread[chatId] ?? 0) + 1;
    _unread[chatId] = unread;
    try {
      await _plugin.show(
        // id ثابت + tag لكل محادثة: إشعارين لنفس المحادثة بيستبدلوا بعض
        // بدل ما يتكدسوا، وبنفس الـ tag اللي FCM بيبعته (chat_<id>) عشان
        // المسارين يكتبوا فوق بعض مش جنب بعض.
        id: 0,
        // العنوان دايمًا اسم المرسل (أو اسم الجروب · المرسل): اسم واحد
        // مش محتوى، وهو اللي بيخلي المستخدم يعرف مين كلّم من غير ما يفتح.
        title: title,
        body: displayBody,
        payload: chatId,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            _channelTitle(sound: sound, vibrate: vibrate),
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            tag: 'chat_$chatId',
            // التجميع: كل المحادثات في مجموعة واحدة وملخّص واحد
            groupKey: _groupKey,
            groupAlertBehavior: GroupAlertBehavior.children,
            // رقم غير المقروء على الأيقونة
            number: unread,
            playSound: sound,
            enableVibration: vibrate,
            // إشعار متحدّث (silent) مايعملش رنّة تانية
            onlyAlertOnce: silent,
            styleInformation: BigTextStyleInformation(displayBody),
          ),
        ),
      );
      // شاشة قفل الموبايل: اسم المرسل و«رسالة جديدة» بس، والنص لما
      // الجهاز يتفتح. لو الجسم أصلًا مفيهوش نص، مفيش حاجة نخفيها.
      if (visible != safeBody) {
        unawaited(NotificationPrivacy.addPublicVersion(
          tag: 'chat_$chatId',
          id: 0,
          title: title,
          body: safeBody,
        ));
      }
      await _showSummary(sound: sound, vibrate: vibrate);
      return true;
    } catch (_) {
      // الإشعار مش حرج
      return false;
    }
  }

  /// ملخّص المجموعة: من غيره المحادثات بتفضل إشعارات منفصلة ومفيش تجميع.
  Future<void> _showSummary({required bool sound, required bool vibrate}) async {
    final chats = _unread.values.where((v) => v > 0).length;
    if (chats < 2) return;
    final total = _unread.values.fold<int>(0, (a, b) => a + b);
    try {
      await _plugin.show(
        id: 1,
        title: 'الرسائل',
        body: '$chats محادثة · $total رسالة جديدة',
        payload: '',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelIdFor(sound: sound, vibrate: vibrate),
            _channelTitle(sound: sound, vibrate: vibrate),
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            tag: 'msg_summary',
            groupKey: _groupKey,
            setAsGroupSummary: true,
            groupAlertBehavior: GroupAlertBehavior.children,
            number: total,
            playSound: false,
            enableVibration: false,
            onlyAlertOnce: true,
          ),
        ),
      );
    } catch (_) {
      // الملخّص تحسين، مش شرط
    }
  }

  /// إشعار جاي من FCM والتطبيق شغال (مش مقفول).
  ///
  /// النظام مش بيعرض إشعار FCM والتطبيق في المقدمة، فبنعرضه إحنا — بس بعد
  /// نفس الـ claim المشترك مع مسار الريل تايم. بنستنى ثانية صغيرة الأول
  /// عشان مسار الريل تايم (اللي معاه اسم المرسل والنص) يكسب لو شغال؛
  /// ولو السوكيت واقع، إحنا اللي بنعرض. النتيجة في الحالتين: إشعار واحد.
  Future<void> onPushWhileAlive({
    required String chatId,
    String? messageId,
    int? seq,
    String senderName = '',
    String body = '',
    bool silent = false,
  }) async {
    if (suppressForActiveChat(
      isActiveChat: chatId == _activeChatId,
      locked: AppLockService.instance.isLocked,
    )) {
      return;
    }
    if (_mutedChats.contains(chatId)) return;
    final uid = _uid;
    if (uid == null) return;

    await Future<void>.delayed(const Duration(milliseconds: 1200)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
    if (suppressForActiveChat(
      isActiveChat: chatId == _activeChatId,
      locked: AppLockService.instance.isLocked,
    )) {
      return;
    }

    final keys = <String>[
      if (messageId != null && messageId.isNotEmpty)
        NotifiedLog.keyForMessage(messageId),
      if (seq != null) NotifiedLog.keyFor(chatId: chatId, seq: seq),
    ];
    if (!await NotifiedLog.instance.claimAny(keys)) return;

    final title = senderName.isNotEmpty
        ? senderName
        : (_chats[chatId]?.titleFor(uid) ?? 'رسالة جديدة');
    final shown = await _show(
      chatId: chatId,
      title: title,
      body: body.isEmpty ? 'رسالة جديدة' : body,
      silent: silent,
    );
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  /// إشعار من حمولة FCM (data-only) — التطبيق في الخلفية أو مقفول.
  ///
  /// النص واسم المرسل جايين في الحمولة نفسها، فمفيش أي طلب شبكة هنا:
  /// ده اللي بيمنع التأخير أو الفقدان على نت وحش. ولو التطبيق فاتح نفس
  /// المحادثة والمستخدم مش مقفول، بنسكت (المستخدم شايف الرسالة أصلًا).
  Future<void> showFromPush(Map<String, dynamic> data) async {
    final chatId = '${data['chat_id'] ?? ''}';
    if (chatId.isEmpty) return;

    final messageId = '${data['message_id'] ?? ''}';
    final seq = int.tryParse('${data['seq'] ?? ''}');
    final keys = <String>[
      if (messageId.isNotEmpty) NotifiedLog.keyForMessage(messageId),
      if (seq != null) NotifiedLog.keyFor(chatId: chatId, seq: seq),
    ];

    await init();
    // الـisolate الخلفي بيبدأ بإعدادات افتراضية، فبنقرا إعدادات الجهاز
    // (نغمة/اهتزاز/معاينة) قبل العرض عشان نحترم اختيار المستخدم.
    await AppSettings.instance.load();
    // وحالة القفل كمان: الإشعار بيوصل والتطبيق مقتول، فلازم نعرف إنه مقفول
    // عشان النص يفضل مخفي (load بتقرا من التخزين وتعتبره مقفول).
    await AppLockService.instance.load();
    // بعد ما عرفنا حالة القفل: المحادثة المفتوحة بتسكت الإشعار بس لو
    // المستخدم شايفها فعلاً.
    if (suppressForActiveChat(
      isActiveChat: chatId == _activeChatId,
      locked: AppLockService.instance.isLocked,
    )) {
      return;
    }
    if (_mutedChats.contains(chatId)) return;
    if (!await NotifiedLog.instance.claimAny(keys)) return;

    final sender = '${data['sender_name'] ?? ''}';
    final body = '${data['body'] ?? ''}';
    final shown = await _show(
      chatId: chatId,
      title: sender.isEmpty ? 'رسالة جديدة' : sender,
      body: body.isEmpty ? 'رسالة جديدة' : body,
      silent: '${data['silent'] ?? ''}' == '1',
    );
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }
}
