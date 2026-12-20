import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_repository.dart';
import 'keep_alive_service.dart';
import 'models/chat_summary.dart';
import 'models/message.dart';
import 'notified_log.dart';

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

  static const String _channelId = 'messages_channel';
  static const String _channelName = 'الرسائل';
  static const String _channelDescription = 'إشعارات الرسايل الجديدة';
  static const String _batteryAskedKey = 'notif_battery_prompted_v1';
  static const int _previewLimit = 90;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final Map<String, ChatSummary> _chats = <String, ChatSummary>{};
  /// قناة المستخدم الواحدة — جاهزة لبث السيرفر على `user:<uid>`.
  RealtimeChannel? _userChannel;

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
        await android.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.high,
          ),
        );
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

    final sameUser = _uid == uid && _userChannel != null;
    _uid = uid;

    await init();
    if (!sameUser) {
      await _unsubscribeAll();
    }
    await _refreshChats();
  }

  Future<void> stop() async {
    _uid = null;
    _repository = null;
    _activeChatId = null;
    _chats.clear();
    unawaited(NotifiedLog.instance.clear());
    await _unsubscribeAll();
    await KeepAliveService.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      // مبنبدأش خدمة أمامية من حالة paused: أندرويد 12+ بيرفض البدء
      // وهو في الخلفية (ForegroundServiceStartNotAllowedException)،
      // وأندرويد 14+ بيرفض أي خدمة من غير نوع معلن. الإشعارات في
      // الخلفية مسؤولية FCM، والخدمة دي بقت للاستخدام اليدوي بس.
    } else if (state == AppLifecycleState.resumed) {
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

    _chats
      ..clear()
      ..addEntries(chats.map((chat) => MapEntry(chat.id, chat)));

    // مفيش قناة لكل محادثة خلاص: السيرفر بقى بيبعت على `user:<uid>`،
    // فقناة واحدة لكل مستخدم كفاية. ده كان أهم سبب لسقف الـ100 قناة
    // الصامت في Supabase.
    _ensureUserChannel();
  }

  /// قناة واحدة لكل المستخدم. السيرفر لسه بيبعت على قنوات المحادثات،
  /// فالقناة دي مش بديل عنها دلوقتي — بس لما يبدأ يبعت على `user:<uid>`
  /// (الخطوة التانية) الإشعارات هتشتغل من غير ما نلمس العميل تاني.
  void _ensureUserChannel() {
    final uid = _uid;
    if (uid == null || _userChannel != null) return;
    try {
      final channel = Supabase.instance.client.channel(
        'user:$uid',
        opts: const RealtimeChannelConfig(private: true),
      );
      channel.onBroadcast(
        event: 'message_changed',
        callback: (payload) {
          final chatId = payload['chat_id'];
          if (chatId is String && chatId.isNotEmpty) {
            unawaited(_onSignal(chatId, payload));
          }
        },
      ).subscribe();
      _userChannel = channel;
    } catch (_) {
      // القناة دي تحسين، مش شرط للشغل
    }
  }

  Future<void> _unsubscribeAll() async {
    final userChannel = _userChannel;
    _userChannel = null;
    if (userChannel != null) await _removeChannel(userChannel);
  }

  Future<void> _removeChannel(RealtimeChannel channel) async {
    try {
      await Supabase.instance.client.removeChannel(channel);
    } catch (_) {
      // القناة اتقفلت خلاص
    }
  }

  // ================= إشعار الرسالة =================

  Future<void> _onSignal(String chatId, Map<String, dynamic> payload) async {
    if (chatId == _activeChatId) return;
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

    ChatMessage message;
    try {
      final row = await Supabase.instance.client
          .from('messages')
          .select()
          .eq('chat_id', chatId)
          .eq('seq', seq)
          .maybeSingle();
      if (row == null) return;
      message = ChatMessage.fromMap(row);
    } catch (_) {
      return;
    }

    if (message.senderId == uid) return;
    if (message.isDeleted) return;
    // مفيش مقارنة بساعة الجهاز: كانت بتلغي كل الإشعارات لو ساعة الموبايل
    // متقدمة، وبتسمح بإشعارات قديمة لو متأخرة. الإشارة نفسها live
    // (حدث INSERT وقت وصولها)، وده كفاية. أي تعويض بعد إعادة اتصال
    // مش بيرمي حدث INSERT جديد أصلًا.

    // مفاتيح مشتركة مع مسار FCM: اللي بياخدهم الأول هو اللي بيعرض.
    final keys = <String>[
      NotifiedLog.keyFor(chatId: chatId, seq: seq),
      if (message.id.isNotEmpty) NotifiedLog.keyForMessage(message.id),
    ];
    if (!await NotifiedLog.instance.claimAny(keys)) return;

    final chat = _chats[chatId];
    final sender = chat?.nameOf(message.senderId) ?? 'رسالة جديدة';
    final title = (chat != null && chat.isGroup) ? '${chat.titleFor(uid)} · $sender' : sender;

    final shown = await _show(
      chatId: chatId,
      title: title,
      body: _preview(message.content),
    );
    // لو العرض نفسه فشل، بنرجّع المفاتيح عشان مسار تاني يقدر يعرض.
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  String _preview(String text) {
    final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return 'رسالة جديدة';
    if (flat.length <= _previewLimit) return flat;
    return '${flat.substring(0, _previewLimit)}…';
  }

  Future<bool> _show({
    required String chatId,
    required String title,
    required String body,
  }) async {
    if (!_pluginReady) return false;
    try {
      await _plugin.show(
        // id ثابت + tag لكل محادثة: إشعارين لنفس المحادثة بيستبدلوا بعض
        // بدل ما يتكدسوا، وبنفس الـ tag اللي FCM بيبعته (chat_<id>) عشان
        // المسارين يكتبوا فوق بعض مش جنب بعض.
        id: 0,
        title: title,
        body: body,
        payload: chatId,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            tag: 'chat_$chatId',
            styleInformation: const BigTextStyleInformation(''),
          ),
        ),
      );
      return true;
    } catch (_) {
      // الإشعار مش حرج
      return false;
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
  }) async {
    if (chatId == _activeChatId) return;
    if (_mutedChats.contains(chatId)) return;
    final uid = _uid;
    if (uid == null) return;

    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (chatId == _activeChatId) return;

    final keys = <String>[
      if (messageId != null && messageId.isNotEmpty)
        NotifiedLog.keyForMessage(messageId),
      if (seq != null) NotifiedLog.keyFor(chatId: chatId, seq: seq),
    ];
    if (!await NotifiedLog.instance.claimAny(keys)) return;

    final title = _chats[chatId]?.titleFor(uid) ?? 'رسالة جديدة';
    final shown = await _show(chatId: chatId, title: title, body: 'رسالة جديدة');
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  // ================= استثناء البطارية =================

  /// بيسأل مرة واحدة بس: هل يسمح للنظام إنه يوقف التطبيق في الخلفية؟
  /// لو رفض، بنكمل عادي — بس الإشعارات ممكن تتأخر.
  Future<void> maybeAskBatteryExemption(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_batteryAskedKey) == true) return;
      if (!Platform.isAndroid) return;
      if (await FlutterForegroundTask.isIgnoringBatteryOptimizations) return;
      if (!context.mounted) return;
      await prefs.setBool(_batteryAskedKey, true);
      if (!context.mounted) return;

      final allow = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('عشان الرسايل توصلك'),
          content: const Text(
            'أندرويد بيوقف التطبيقات في الخلفية، وساعتها الرسايل بتتأخر. '
            'لو سمحت له يستثني التطبيق من توفير البطارية، الإشعارات هتوصل في وقتها.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('مش دلوقتي'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('سماح'),
            ),
          ],
        ),
      );

      if (allow == true) {
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    } catch (_) {
      // أي فشل هنا مش مهم — التطبيق شغال
    }
  }
}
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_repository.dart';
import 'keep_alive_service.dart';
import 'models/chat_summary.dart';
import 'models/message.dart';
import 'notified_log.dart';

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

  static const String _channelId = 'messages_channel';
  static const String _channelName = 'الرسائل';
  static const String _channelDescription = 'إشعارات الرسايل الجديدة';
  static const String _batteryAskedKey = 'notif_battery_prompted_v1';
  static const int _previewLimit = 90;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final Map<String, ChatSummary> _chats = <String, ChatSummary>{};
  /// قناة المستخدم الواحدة — جاهزة لبث السيرفر على `user:<uid>`.
  RealtimeChannel? _userChannel;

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
        await android.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.high,
          ),
        );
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

    final sameUser = _uid == uid && _userChannel != null;
    _uid = uid;

    await init();
    if (!sameUser) {
      await _unsubscribeAll();
    }
    await _refreshChats();
  }

  Future<void> stop() async {
    _uid = null;
    _repository = null;
    _activeChatId = null;
    _chats.clear();
    unawaited(NotifiedLog.instance.clear());
    await _unsubscribeAll();
    await KeepAliveService.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      // مبنبدأش خدمة أمامية من حالة paused: أندرويد 12+ بيرفض البدء
      // وهو في الخلفية (ForegroundServiceStartNotAllowedException)،
      // وأندرويد 14+ بيرفض أي خدمة من غير نوع معلن. الإشعارات في
      // الخلفية مسؤولية FCM، والخدمة دي بقت للاستخدام اليدوي بس.
    } else if (state == AppLifecycleState.resumed) {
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

    _chats
      ..clear()
      ..addEntries(chats.map((chat) => MapEntry(chat.id, chat)));

    // مفيش قناة لكل محادثة خلاص: السيرفر بقى بيبعت على `user:<uid>`،
    // فقناة واحدة لكل مستخدم كفاية. ده كان أهم سبب لسقف الـ100 قناة
    // الصامت في Supabase.
    _ensureUserChannel();
  }

  /// قناة واحدة لكل المستخدم. السيرفر لسه بيبعت على قنوات المحادثات،
  /// فالقناة دي مش بديل عنها دلوقتي — بس لما يبدأ يبعت على `user:<uid>`
  /// (الخطوة التانية) الإشعارات هتشتغل من غير ما نلمس العميل تاني.
  void _ensureUserChannel() {
    final uid = _uid;
    if (uid == null || _userChannel != null) return;
    try {
      final channel = Supabase.instance.client.channel(
        'user:$uid',
        opts: const RealtimeChannelConfig(private: true),
      );
      channel.onBroadcast(
        event: 'message_changed',
        callback: (payload) {
          final chatId = payload['chat_id'];
          if (chatId is String && chatId.isNotEmpty) {
            unawaited(_onSignal(chatId, payload));
          }
        },
      ).subscribe();
      _userChannel = channel;
    } catch (_) {
      // القناة دي تحسين، مش شرط للشغل
    }
  }

  Future<void> _unsubscribeAll() async {
    final userChannel = _userChannel;
    _userChannel = null;
    if (userChannel != null) await _removeChannel(userChannel);
  }

  Future<void> _removeChannel(RealtimeChannel channel) async {
    try {
      await Supabase.instance.client.removeChannel(channel);
    } catch (_) {
      // القناة اتقفلت خلاص
    }
  }

  // ================= إشعار الرسالة =================

  Future<void> _onSignal(String chatId, Map<String, dynamic> payload) async {
    if (chatId == _activeChatId) return;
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

    ChatMessage message;
    try {
      final row = await Supabase.instance.client
          .from('messages')
          .select()
          .eq('chat_id', chatId)
          .eq('seq', seq)
          .maybeSingle();
      if (row == null) return;
      message = ChatMessage.fromMap(row);
    } catch (_) {
      return;
    }

    if (message.senderId == uid) return;
    if (message.isDeleted) return;
    // مفيش مقارنة بساعة الجهاز: كانت بتلغي كل الإشعارات لو ساعة الموبايل
    // متقدمة، وبتسمح بإشعارات قديمة لو متأخرة. الإشارة نفسها live
    // (حدث INSERT وقت وصولها)، وده كفاية. أي تعويض بعد إعادة اتصال
    // مش بيرمي حدث INSERT جديد أصلًا.

    // مفتاح مشترك مع مسار FCM: اللي بياخده الأول هو اللي بيعرض.
    final key = NotifiedLog.keyFor(chatId: chatId, seq: seq);
    if (!await NotifiedLog.instance.claim(key)) return;

    final chat = _chats[chatId];
    final sender = chat?.nameOf(message.senderId) ?? 'رسالة جديدة';
    final title = (chat != null && chat.isGroup) ? '${chat.titleFor(uid)} · $sender' : sender;

    final shown = await _show(
      chatId: chatId,
      title: title,
      body: _preview(message.content),
    );
    // لو العرض نفسه فشل، بنرجّع المفتاح عشان مسار تاني يقدر يعرض.
    if (!shown) await NotifiedLog.instance.release(key);
  }

  String _preview(String text) {
    final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return 'رسالة جديدة';
    if (flat.length <= _previewLimit) return flat;
    return '${flat.substring(0, _previewLimit)}…';
  }

  Future<bool> _show({
    required String chatId,
    required String title,
    required String body,
  }) async {
    if (!_pluginReady) return false;
    try {
      await _plugin.show(
        // id ثابت + tag لكل محادثة: إشعارين لنفس المحادثة بيستبدلوا بعض
        // بدل ما يتكدسوا، وبنفس الـ tag اللي FCM بيبعته (chat_<id>) عشان
        // المسارين يكتبوا فوق بعض مش جنب بعض.
        id: 0,
        title: title,
        body: body,
        payload: chatId,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            tag: 'chat_$chatId',
            styleInformation: const BigTextStyleInformation(''),
          ),
        ),
      );
      return true;
    } catch (_) {
      // الإشعار مش حرج
      return false;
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
    required int seq,
  }) async {
    if (chatId == _activeChatId) return;
    if (_mutedChats.contains(chatId)) return;
    final uid = _uid;
    if (uid == null) return;

    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (chatId == _activeChatId) return;

    final key = NotifiedLog.keyFor(chatId: chatId, seq: seq);
    if (!await NotifiedLog.instance.claim(key)) return;

    final title = _chats[chatId]?.titleFor(uid) ?? 'رسالة جديدة';
    final shown = await _show(chatId: chatId, title: title, body: 'رسالة جديدة');
    if (!shown) await NotifiedLog.instance.release(key);
  }

  // ================= استثناء البطارية =================

  /// بيسأل مرة واحدة بس: هل يسمح للنظام إنه يوقف التطبيق في الخلفية؟
  /// لو رفض، بنكمل عادي — بس الإشعارات ممكن تتأخر.
  Future<void> maybeAskBatteryExemption(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_batteryAskedKey) == true) return;
      if (!Platform.isAndroid) return;
      if (await FlutterForegroundTask.isIgnoringBatteryOptimizations) return;
      if (!context.mounted) return;
      await prefs.setBool(_batteryAskedKey, true);
      if (!context.mounted) return;

      final allow = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('عشان الرسايل توصلك'),
          content: const Text(
            'أندرويد بيوقف التطبيقات في الخلفية، وساعتها الرسايل بتتأخر. '
            'لو سمحت له يستثني التطبيق من توفير البطارية، الإشعارات هتوصل في وقتها.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('مش دلوقتي'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('سماح'),
            ),
          ],
        ),
      );

      if (allow == true) {
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    } catch (_) {
      // أي فشل هنا مش مهم — التطبيق شغال
    }
  }
}
