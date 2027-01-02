import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        debugPrint,
        defaultTargetPlatform,
        kIsWeb,
        visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notification_privacy/notification_privacy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'avatar_store.dart';
import 'background_delivery_reporter.dart';
import 'delivery_marker.dart';
import 'media_cache.dart';
import 'message_limits.dart';
import 'user_realtime.dart';
import 'chat_repository.dart';
import 'keep_alive_service.dart';
import '../domain/models/chat_summary.dart';
import '../domain/models/message.dart';
import 'notification_counts.dart';
import 'notified_log.dart';
import 'native_notification_bridge.dart';
import 'notifications/applied_action_store.dart';
import 'notifications/legacy_fl_notification_presenter.dart';
import 'notifications/native_notification_presenter.dart';
import 'notifications/notification_identity.dart';
import 'notifications/notification_presenter.dart';
import 'notifications/notification_presenter_selector.dart';
import 'outbox.dart';
import 'peer_name_cache.dart';
import 'push_health_ledger.dart';
import 'app_lock_service.dart';
import 'app_settings.dart';
import 'profile_cache.dart';
import '../design/numerals.dart';
import '../features/chat/mention_text.dart';
import 'tab_title.dart';
import '../core/settings/app_settings_store.dart';
import '../core/settings/notification_alerts.dart';
import 'web_notifications_stub.dart'
    if (dart.library.js_interop) 'web_notifications.dart' as web_notify;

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
  static const String _channelName = 'الرسايل';
  static const String _channelDescription = 'إشعارات الرسايل الجديدة';
  static const int _previewLimit = 90;
  /// مجموعة إشعارات المحادثات + ملخّصها، عشان المحادثات تتجمّع مع بعض.
  static const String _groupKey = 'messages';
  /// معرّف إشعار المحادثة. ثابت مع الـtag: إشعار واحد لكل محادثة،
  /// والجديد بيستبدل القديم بدل ما يتكدس.
  static const int _chatNotificationId = 0;
  /// معرّف الملخّص (إشعار واحد بيجمع المحادثات).
  static const int _summaryNotificationId = 1;
  static const String _summaryTag = 'msg_summary';
  /// بادئة tag إشعار المحادثة — نفس اللي السيرفر بيبعته في مسار FCM القديم.
  static const String _chatTagPrefix = 'chat_';

  static String _chatTag(String chatId) => '$_chatTagPrefix$chatId';
  /// المحادثة المفتوحة وقت ما التطبيق راح للخلفية (بنرجّعها عند الرجوع).
  String? _pausedActiveChat;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  /// الجسر الأصلي: طابور الردود اللي المستخدم عملها من الإشعار، ومسح
  /// إشعار رسالة اتشالت، وطلب تبديل الأيقونة. عرض الإشعار نفسه لسه على
  /// البلجن فوق — الجسر مش بديل ليه في النسخة دي.
  final NativeNotificationBridge _nativeBridge = NativeNotificationBridge.instance;

  /// الأفعال اللي اتنفّذت خلاص من الإشعار (قبل التأكيد في الطابور).
  final AppliedActionStore _appliedActions = PrefsAppliedActionStore();

  /// اختيار الباك-إند مرة واحدة لكل عرض + ضمانة «إشعار واحد».
  ///
  /// lazy لأن المسار القديم بيرجّع لـ`_showLegacyMessage` وهي method على
  /// نفس الكلاس؛ الحلقة مقصودة ومحدودة (المسار القديم مابيندهش على
  /// الـselector تاني).
  late final NotificationPresenterSelector _presenter =
      NotificationPresenterSelector(
    native: NativeNotificationPresenter(_nativeBridge),
    legacy: LegacyFlNotificationPresenter(
      ledgerBridge: _nativeBridge,
      plugin: _plugin,
      showMessageImpl: _showLegacyMessage,
      showDigestImpl: _showLegacyDigest,
      cancelChatImpl: _cancelLegacyChat,
      revokeMessageImpl: _cancelLegacyChat,
    ),
    bridge: _nativeBridge,
  );
  /// للمختبارات: بديل لمسار العرض الحقيقي، عشان نتأكد إن قرار «مقفول»
  /// بيمنع العرض فعلًا — مش إنه بيتحفظ وبس.
  @visibleForTesting
  Future<PresentOutcome> Function(MessageNotificationPayload payload)?
      debugPresentOverride;

  Future<PresentOutcome> _present(
    MessageNotificationPayload payload, {
    bool countFailures = true,
  }) {
    final override = debugPresentOverride;
    if (override != null) return override(payload);
    return _presenter.presentMessage(payload, countFailures: countFailures);
  }

  final Map<String, ChatSummary> _chats = <String, ChatSummary>{};
  /// قناة المستخدم الواحدة — جاهزة لبث السيرفر على `user:<uid>`.
  StreamSubscription<Map<String, dynamic>>? _messageSub;

  /// بيتنادى لما المستخدم يدوس على إشعار محلي — بنوصّله لنفس مسار
  /// الدوس على إشعار FCM (يفتح المحادثة).
  ///
  /// المحادثة اللي جاية من إشعار فتح التطبيق نفسه (التطبيق كان مقفول) بتوصل
  /// قبل ما حد يظبّط الـhandler (الإقلاع بيعمل init قبل ما يوصّل المسار)،
  /// فبتتخزّن هنا وتتسلّم أول ما الـhandler يتظبّط.
  String? _launchChatId;
  void Function(String chatId)? _openChatHandler;

  void Function(String chatId)? get onOpenChat => _openChatHandler;

  set onOpenChat(void Function(String chatId)? handler) {
    _openChatHandler = handler;
    _flushLaunchChat();
  }

  void _flushLaunchChat() {
    final pending = _launchChatId;
    final handler = _openChatHandler;
    if (pending == null || handler == null) return;
    _launchChatId = null;
    handler(pending);
  }

  bool _pluginReady = false;

  /// الويب: إذن إشعارات المتصفح ممنوح؟ (مفيش بلجن، الإشعار من الـAPI نفسه)
  bool _webReady = false;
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
      // فتح المحادثة = اتقرأت: إشعارها بيتشال من الدرج وعدّادها بيتصفّر.
      // من غير كده الرسالة تتقرا والإشعار يفضل في الدرج بيقول «رسالة
      // جديدة» والرقم اللي عليه بيفضل متجمّع.
      unawaited(clearForChat(chatId));
      unawaited(_refreshTabTitle());
    }
  }

  /// المحادثة المفتوحة دلوقتي (null = مفيش). للقراءة بس.
  String? get activeChatId => _activeChatId;

  /// الشاشة اتقفلت: بنلغي المحادثة النشطة بس لو هي لسه هي. شاشة تانية
  /// مفتوحة فوقها مش المفروض تتلغي لما اللي تحتها يتقفل.
  void releaseActiveChat(String chatId) {
    if (_activeChatId != chatId) return;
    _activeChatId = null;
    _pausedActiveChat = null;
  }

  /// إشعار المحادثة بيتشال من الدرج (اتقرأت أو الحساب خرج).
  Future<void> clearForChat(String chatId) async {
    if (chatId.isEmpty) return;
    await NotificationCounts.instance.clearFor(chatId);
    // المسح من المسارين: كارت المكتبة وكارت الجسر ليهم tag/id مختلفين.
    await _cancelChatCards(chatId);
    await _syncSummary();
  }

  Future<void> _cancel({required int id, required String tag}) async {
    if (!_pluginReady) return;
    try {
      await _plugin.cancel(id: id, tag: tag);
    } catch (_) {
      // الإشعار ممكن يكون اتشال خلاص — مفيش حاجة نعملها
    }
  }

  Future<void> _cancelAll() async {
    if (!_pluginReady) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {
      // نفس الكلام: الإشعارات مش حرجة
    }
  }

  /// هل شانل الرسايل نفسه مقفول من إعدادات النظام؟ `null` = مش مقاس.
  ///
  /// إذن الإشعارات حاجة والشانل حاجة تانية: أندرويد بيسمح للتطبيق يعرض
  /// إشعارات، والمستخدم بيقفل الشانل لوحده من شاشة النظام. قبل كده كنا
  /// بنقول «الإذن ممنوح» والتطبيق بيبعت إشعارات مش ظاهرة خالص.
  Future<bool?> messagesChannelBlocked() async {
    if (kIsWeb) return null;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final channels = await android?.getNotificationChannels();
      if (channels == null || channels.isEmpty) return null;
      final ours = channels
          .where((AndroidNotificationChannel c) => c.id.startsWith(_channelId))
          .toList();
      if (ours.isEmpty) return null;
      return ours.every(
        (AndroidNotificationChannel c) => c.importance == Importance.none,
      );
    } catch (error) {
      debugPrint('[push-health] channels: $error');
      return null;
    }
  }

  // ================= جسر الإشعارات الأصلي =================

  Future<void>? _drainingNativeActions;
  Future<void>? _stopping;
  bool _nativeDrainRequested = false;
  Future<bool> Function(String)? _nativeChatOpener;

  void attachNativeChatOpener(Future<bool> Function(String) opener) {
    _nativeChatOpener = opener;
    retryNativeActions();
  }

  void detachNativeChatOpener(Future<bool> Function(String) opener) {
    if (_nativeChatOpener == opener) _nativeChatOpener = null;
  }

  void retryNativeActions() => unawaited(_drainNativeActions());

  Future<void> _drainNativeActions() async {
    if (_uid == null || _repository == null || _nativeChatOpener == null) return;
    _nativeDrainRequested = true;
    if (_drainingNativeActions != null) return;
    _drainingNativeActions = _runNativeDrain(_uid!, _repository!);
    try {
      await _drainingNativeActions;
    } finally {
      _drainingNativeActions = null;
      if (_nativeDrainRequested) retryNativeActions();
    }
  }

  Future<void> _runNativeDrain(String uid, ChatRepository repository) async {
    do {
      _nativeDrainRequested = false;
      try {
        final actions = await _nativeBridge.peekPendingActions();
        for (final action in actions) {
          if (_uid != uid || _repository != repository) return;
          await _handleNativeAction(action, uid, repository);
        }
      } catch (_) {
        // Retry from the durable queue on the next lifecycle or native hint.
      }
    } while (_nativeDrainRequested && _uid == uid);
  }

  Future<void> _discardNativeActions() async {
    await _drainingNativeActions;
    try {
      for (final action in await _nativeBridge.peekPendingActions()) {
        await _nativeBridge.ackPendingAction(action.actionId);
      }
    } catch (_) {
      // No native bridge on this platform.
    }
  }

  Future<void> _handleNativeAction(
    NativePendingAction action,
    String uid,
    ChatRepository repository,
  ) async {
    try {
      final owner = jsonDecode(action.payloadJson ?? '{}');
      if (owner is! Map || owner['ownerId'] != uid) {
        await _nativeBridge.ackPendingAction(action.actionId);
        return;
      }
      if (!await _appliedActions.hasApplied(action.actionId)) {
        if (_uid != uid) return;
        switch (action.type) {
          case NativePendingAction.reply:
            final text = action.text.trim();
            if (text.isEmpty) return;
            // نفس الحد اللي شريط الكتابة بيطبقه (`kMaxMessageChars`):
            // السيرفر بيرفض الأطول بقيد check (23514) والخطأ بيوصل
            // «حصل خطأ غير متوقع». الرد اللي من الإشعار مكانش بيفحص
            // خالص، فبنرفضه هنا قبل الطابور ونعلّمه كمُنفَّذ عشان
            // مايتكررش كل مرة (النيتف نفسه بيرفضه ويقول السبب).
            if (text.length > kMaxMessageChars) {
              debugPrint(
                '[native-actions] dropped reply longer than '
                '$kMaxMessageChars chars',
              );
              await _appliedActions.markApplied(action.actionId);
              await _nativeBridge.ackPendingAction(action.actionId);
              unawaited(PushHealthLedger.instance.recordReply(ok: false));
              return;
            }
            final queued = await Outbox.instance.enqueue(
              OutboxItem(
                clientMsgId: action.actionId,
                chatId: action.chatId,
                text: text,
                createdAt: DateTime.fromMillisecondsSinceEpoch(action.createdAtMs),
              ),
              expectedUserId: uid,
            );
            // الرد السريع ده هو الطبقة الخامسة: تسجيل النتيجة هنا هو
            // الدليل الوحيد إن الإجراء شغال فعلًا من الإشعار.
            unawaited(PushHealthLedger.instance.recordReply(ok: queued));
            if (!queued) return;
          case NativePendingAction.markRead:
            final chat = await repository.loadChat(action.chatId);
            if (_uid != uid || _repository != repository || chat == null) return;
            if (chat.seq > 0) {
              await repository.markRead(chatId: chat.id, seq: chat.seq);
            }
            await clearForChat(action.chatId);
          case NativePendingAction.muteChat:
            await repository.setChatMute(action.chatId, DateTime.utc(9999, 12, 31));
            if (_uid != uid || _repository != repository) return;
            await _ensureMutedLoaded();
            final muted = <String>{..._mutedChats, action.chatId};
            final prefs = await SharedPreferences.getInstance();
            if (!await prefs.setStringList(_mutedKey, muted.toList())) return;
            _mutedChats = muted;
          case NativePendingAction.openChat:
            final age = DateTime.now().millisecondsSinceEpoch - action.createdAtMs;
            if (age <= const Duration(minutes: 5).inMilliseconds) {
              final opener = _nativeChatOpener;
              // مفيش شاشة مسجّلة لسه (بداية الإقلاع): مش «فشل» — إحنا أصلاً
              // ما حاولناش، فالسجل ما يتكتبش والطبقة تفضل «مش مقاس».
              if (opener == null) return;
              // «وصلت» = الشاشة فتحت المحادثة فعلًا. لو القفل مقفول أو
              // المحادثة مش موجودة، الفتح ما حصلش وبنقول كده.
              final reached = await opener(action.chatId);
              unawaited(PushHealthLedger.instance.recordOpen(reached: reached));
              if (!reached) return;
            }
          default:
            return;
        }
        await _appliedActions.markApplied(action.actionId);
      }
      await _nativeBridge.ackPendingAction(action.actionId);
    } catch (_) {
      // Keep the row when execution, persistence, or ack fails.
    }
  }

  /// مسح رسالة من كارت إشعار المحادثة (اتشالت أو اتحذفت للجميع).
  ///
  /// لسه مفيش مستدعي: الحذف للجميع عايش في شاشة المحادثة، والطبقة دي
  /// بتستقبل الأمر بس. الإشعار لوحده بيتصلّح أول رسالة جديدة.
  Future<void> revokeMessage({required String chatId, required String messageId}) {
    return _nativeBridge.revokeMessageNotification(
      chatId: chatId,
      messageId: messageId,
    );
  }

  /// طلب تبديل أيقونة التطبيق. التنفيذ الفعلي في `MainActivity.onStop()`.
  ///
  /// لسه مفيش مستدعي: اختيار الأيقونة في الإعدادات، والشاشة مش جزء من
  /// الشغل ده. بيرجّع false لو الاسم مش مسموح أو الجهاز مش أندرويد.
  Future<bool> scheduleLauncherIcon(String alias) {
    return _nativeBridge.scheduleLauncherIcon(alias);
  }

  /// المحادثات المكتومة — بنسكت عنها تمامًا.
  ///
  /// محفوظة على الجهاز كمان: الإشعار اللي بيوصل والتطبيق مقتول بيتولّد في
  /// isolate تاني (معالج FCM)، ومفيش فيه قايمة محادثات ولا رايات، فكان
  /// بياخد أي إشعار جاي — حتى لمحادثة مكتومة. القايمة هنا بتتقرأ من التخزين
  /// في الـisolate ده قبل أي عرض.
  Set<String> _mutedChats = <String>{};
  bool _mutedLoaded = false;

  static const String _mutedKey = 'muted_chats_v1';

  /// المستخدم الحالي محفوظ كمان: في isolate الخلفية مفيش `start()`، ومن غير
  /// الـuid مش بنعرف اسم المستخدم بتاعنا، يعني مفيش طريقة نعرف إن الرسالة
  /// فيها منشن لينا (والمنشن هو الوحيد اللي بيعدّي الكتم).
  static const String _uidKey = 'notif_uid_v1';

  void setMutedChats(Set<String> chatIds) {
    _mutedChats = chatIds;
    _mutedLoaded = true;
    unawaited(_saveMutedChats(chatIds));
  }

  /// كتم/إلغاء كتم محادثة واحدة من غير ما نستبدل القايمة كلها.
  ///
  /// الكتم من جوه المحادثة (قائمة ⋮) ومن «معلومات المحادثة» كان بيتحفظ على
  /// السيرفر بس والقايمة دي مكانت بتتلمس خالص: الإشعارات تكمل للمحادثة
  /// المكتومة، والملف اللي الـisolate الخلفي بيقراه يفضل فاضي (مقيس على
  /// ٣٦٣: `flutter.muted_chats_v1` فضل `[]` بعد الكتم من جوه الشات).
  Future<void> setChatMuted(String chatId, bool muted) async {
    if (chatId.isEmpty) return;
    await _ensureMutedLoaded();
    if (muted == _mutedChats.contains(chatId)) return;
    final Set<String> next = <String>{..._mutedChats};
    if (muted) {
      next.add(chatId);
    } else {
      next.remove(chatId);
    }
    _mutedChats = next;
    await _saveMutedChats(next);
  }

  Future<void> _saveMutedChats(Set<String> chatIds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_mutedKey, chatIds.toList(growable: false));
    } catch (_) {
      // القايمة في الذاكرة لسه شغالة للجلسة دي
    }
  }

  /// بيقرا الكتم من التخزين مرة واحدة لكل isolate.
  Future<void> _ensureMutedLoaded() async {
    if (_mutedLoaded) return;
    _mutedLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _mutedChats = (prefs.getStringList(_mutedKey) ?? const <String>[]).toSet();
    } catch (_) {
      _mutedChats = <String>{};
    }
  }

  Future<void> _saveUid(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_uidKey, uid);
    } catch (_) {
      // من غيرها المنشن في الخلفية بيرجع لسلوك «اعرض» (أمان)
    }
  }

  /// خروج من الحساب: المستخدم والكتم اللي على الجهاز بيتشالوا، وإلا الحساب
  /// التاني بيورثهم (إشعارات محادثة مكتمومة من حساب مش بتاعه).
  Future<void> _clearStoredIdentity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_uidKey);
      await prefs.remove(_mutedKey);
    } catch (_) {
      // لو فشل، أول start للحساب الجديد بيكتب فوقهم
    }
  }

  /// بيقرا المستخدم الحالي من التخزين لو الإيزوليت لسه ما يعرفهوش.
  Future<void> _ensureUid() async {
    if (_uid != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_uidKey);
      if (stored != null && stored.isNotEmpty) _uid = stored;
    } catch (_) {
      // مفيش حاجة نعملها — _mentioned بيرجّع «مش عارفين»
    }
  }

  /// للمختبارات: محاكاة isolate جديد (الذاكرة فاضية، التخزين هو المصدر).
  @visibleForTesting
  void debugResetIsolateState() {
    _mutedChats = <String>{};
    _mutedLoaded = false;
    _uid = null;
  }

  /// للمختبارات: تثبيت المستخدم الحالي من غير start (اللي محتاج Firebase).
  @visibleForTesting
  void debugSetUser(String? uid) {
    _uid = uid;
  }

  Future<void> init() async {
    if (_pluginReady) return;
    if (kIsWeb) {
      await _initWeb();
      return;
    }
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_notify'),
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
      await _readLaunchNotification();
    } catch (_) {
      // من غير إشعارات التطبيق بيكمل شغله عادي
    }
  }

  /// الإشعار اللي فتح التطبيق: التطبيق كان مقفول خالص والمستخدم داس على
  /// إشعار، والنظام فتح التطبيق بيه.
  ///
  /// ليه دي مطلوبة؟ `onDidReceiveNotificationResponse` بتتنادى للإشعارات
  /// اللي بتتداس والتطبيق شغال أو في الخلفية بس. الإشعار اللي **بيفتح**
  /// التطبيق مبيوصلش من المسار ده خالص — flutter_local_notifications
  /// بتحفظه وبتديه في `getNotificationAppLaunchDetails` مرة واحدة عند
  /// الإقلاع. من غيرها الدوس على إشعار والتطبيق مقفول كان بيفتح قايمة
  /// المحادثات مش المحادثة نفسها.
  Future<void> _readLaunchNotification() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details == null || details.didNotificationLaunchApp != true) return;
      final payload = details.notificationResponse?.payload;
      if (payload == null || payload.isEmpty) return;
      _launchChatId = payload;
      _flushLaunchChat();
    } catch (_) {
      // مفيش تفاصيل إقلاع (منصة مش بتدعمها): مفيش حاجة نعملها
    }
  }

  /// للمختبارات: قراءة «الإشعار اللي فتح التطبيق» من غير init كامل
  /// (init بيتنادى مرة واحدة في عمر الـisolate).
  @visibleForTesting
  Future<void> debugReadLaunchNotification() => _readLaunchNotification();

  /// للمختبارات: نفس مسار «إشعار فتح التطبيق» من غير بلجن.
  @visibleForTesting
  void debugLaunchFrom(String chatId) {
    _launchChatId = chatId;
    _flushLaunchChat();
  }

  /// الويب: إشعار المتصفح مش محتاج بلجن، بس محتاج إذن من المستخدم.
  /// بنطلب مرة كل فتحة لو الإذن لسه ما اتقررش (المتصفح نفسه مش بيعرض
  /// الحوار تاني بعد الرفض).
  Future<void> _initWeb() async {
    try {
      if (!web_notify.supported) return;
      var state = web_notify.permission;
      if (state == 'default') {
        state = await web_notify.requestPermission();
      }
      _webReady = state == 'granted';
      _refreshTabTitle();
    } catch (_) {
      // من غير إشعارات الويب التطبيق بيكمل شغله عادي
    }
  }

  /// عدّاد غير المقروء في عنوان التبويب. على غير الويب مفيش تبويب.
  Future<void> _refreshTabTitle() async {
    if (!kIsWeb) return;
    try {
      final counts = await NotificationCounts.instance.snapshot();
      final total =
          counts.values.fold<int>(0, (int sum, int count) => sum + count);
      web_notify.setTitle(tabTitleFor(total));
    } catch (_) {
      // العدّاد رفاهية: فشله مش بيمنع الإشعار.
    }
  }


  /// أندرويد ١٣+ مش بيعرض إشعار إلا لما الإذن يتطلب من المستخدم.
  ///
  /// التطبيق كان بيعلن `POST_NOTIFICATIONS` في المانيفست وبيقرا حالته في
  /// شاشة الإعدادات، بس **عمره ما طلبه** — فالنظام كان بيرمي كل الإشعارات
  /// في صمت، والمستخدم ما كانش يعرف إن فيه رسايل غير لما يفتح التطبيق.
  /// `requestNotificationsPermission` بترجع false بعد الرفض من غير ما
  /// تعرض حوار تاني، فمنادتها كتير مش مصدر إزعاج.
  Future<bool> _requestAndroidPermission() async {
    if (kIsWeb) return true;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return true;
      final bool? granted = await android.requestNotificationsPermission();
      return granted ?? true;
    } catch (_) {
      // بلجن مش جاهز: مش بنمنع الإشعار، بنسيبه يجرب مساره.
      return true;
    }
  }

  /// شاشة الإعدادات بتناديها وهي بتفتح: دي أول لحظة المستخدم بيسأل عن
  /// الإشعارات، ودي أنسب وقت لحوار الإذن.
  Future<bool> ensurePermission() async {
    await init();
    // **الويب كمان.** `_initWeb` بيطلب الإذن وقت الإقلاع لو الحالة
    // `default`، لكن لو الإقلاع حصل قبل ما المستخدم يفتح حاجة تستدعي
    // الإشعارات (أو الحالة اتغيّرت من تاب تاني)، الحوار عمره ما بيظهر —
    // والفحص سجّل **صفر نداءات** لـ`Notification.requestPermission()` على
    // شاشة الإشعارات. شاشة الإعدادات هي أنسب لحظة نسأل فيها.
    // بعد الرفض المتصفح بيرفض الحوار تاني بنفسه، فمفيش إزعاج.
    if (kIsWeb) {
      try {
        if (web_notify.supported && web_notify.permission == 'default') {
          final String state = await web_notify.requestPermission();
          _webReady = state == 'granted';
          _refreshTabTitle();
          return _webReady;
        }
        return web_notify.permission == 'granted';
      } catch (_) {
        return false;
      }
    }
    return _requestAndroidPermission();
  }

  /// هل البلجن جاهز على الجهاز ده؟ في الاختبارات (من غير منصة) بيكون false،
  /// فبنستخدمها عشان ما نطلبش إذن ولا نعرض حوارات في بيئة مش حقيقية.
  bool get available => _pluginReady || _webReady;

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

  /// بيتنادى بعد ما المستخدم يسجّل دخوله ويبقى عنده بروفايل.
  Future<void> start({required String uid, required ChatRepository repository}) async {
    await _stopping;
    _repository = repository;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }

    _uid = uid;
    unawaited(_saveUid(uid));
    // الكتم محفوظ على الجهاز — بنقراه قبل أول إشارة عشان محادثة مكتومة
    // ما تنبّهش في أول ثانية من فتح التطبيق قبل ما رايات القايمة توصل.
    unawaited(_ensureMutedLoaded());
    _messageSub ??= UserRealtime.instance.messages.listen((payload) {
      final chatId = payload['chat_id'];
      if (chatId is String && chatId.isNotEmpty) {
        unawaited(_onSignal(chatId, payload));
      }
    });
    await init();
    // الخدمة الأمامية: بتخلي العملية عايشة والتطبيق في الخلفية، فقناة الـrealtime
    // (اللي `_onSignal` بيستقبل منها) تفضل مشتركة والإشعار يطلع في ثانية.
    //
    // ليه هنا: `start` بيتنادى والتطبيق في المقدمة (بعد الدخول)، وأندرويد 12+
    // بيرفض بدء خدمة أمامية من الخلفية — فالبدء من المقدمة هو الطريق الوحيد
    // المسموح. بعد كده الخدمة تفضل شغالة لوحدها، والرجوع للمقدمة بيتأكد إنها
    // لسه شغالة (شوف `didChangeAppLifecycleState`).
    //
    // قبل الإصلاح: `KeepAliveService.start()` مكانش بيتنادى من أي مكان،
    // و`resumed` كانت بتنادي `stop()` — يعني العملية كانت بتتقفل بقتل أندرويد
    // ليها، ومفيش realtime في الخلفية، والرسالة مكانت بتوصل غير لما التطبيق يتفتح.
    unawaited(KeepAliveService.start());
    // أول تشغيل بعد التحديث: العرض يتحوّل للجسر الأصلي مرة واحدة (المسار
    // اللي بيشتغل والتطبيق مقفول، والقنوات الستة بتاعته هي اللي بتظهر في
    // إعدادات النظام). لو حد كتب الراية قبل كده — اختيار أو رجوع تلقائي —
    // الدالة دي مابتلمسش حاجة.
    await _presenter.adoptNativeOnce();
    // رد/تأكيد/كتم اللي المستخدم عمله من الإشعار والتطبيق مقفول (أو في
    // الخلفية): بيتقرا من الطابور على الجهاز ويتنفّذ ويتأكّد.
    _nativeBridge.listen(retryNativeActions);
    unawaited(_drainNativeActions());
    // مفيش قراءة قايمة هنا خلاص.
    //
    // كان فيه `_refreshChats()` بعد أول إطار: قراءة `chat_list` كاملة
    // بترجّع **نفس الصفوف** اللي `boot_snapshot` بيرجّعها في نفس اللحظة،
    // يعني رحلة شبكة كاملة زيادة في الإقلاع على الفاضي (وعلى شبكة بطيئة
    // رحلة = ٢–٢.٥ ثانية). القايمة بقت هي اللي تدفع صفوفها هنا من
    // `applyChats` أول ما توصل، واللي محتاج القراءة (الرجوع من الخلفية)
    // بيناديها بنفسه في `didChangeAppLifecycleState`.
  }

  Future<void> stop() => _stopping = _stop();

  Future<void> _stop() async {
    _uid = null;
    _repository = null;
    _activeChatId = null;
    // الشات اللي كان مفتوح قبل ما التطبيق يروح للخلفية لازم يتنسى كمان:
    // من غير التصفير ده، حساب تاني على نفس الجهاز بيرجع للمقدمة فيلاقي
    // شات الحساب الأول هو «النشط» — إشعاراته بتتسكّت وقراءاته تروح لغيره.
    _pausedActiveChat = null;
    _chats.clear();
    // أفعال الإشعارات اللي لسه في الطابور بتاعة الحساب اللي خارج: تتأكّد
    // وتترمي بدل ما تتنفّذ بعدين بحساب تاني على نفس الجهاز (رد حساب حد
    // يتبعت من حساب حد تاني).
    _nativeBridge.stopListening();
    await _discardNativeActions();
    // الكتم والمستخدم بتوع الحساب اللي خرج ما يفضلوش للحساب اللي بعده.
    _mutedChats = <String>{};
    _mutedLoaded = true;
    await _clearStoredIdentity();
    await NotifiedLog.instance.clear();
    // إشعارات الحساب اللي خرج لازم تختفي: من غير كده الحساب التاني على نفس
    // الجهاز بيشوف إشعارات مش بتاعته، والدوس عليها بيدوّر على محادثة هو مش
    // عضو فيها فمفيش حاجة بتفتح.
    await _cancelAll();
    await NotificationCounts.instance.clear();
    _alertTimes.clear();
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
      // وأندرويد 14+ بيرفض أي خدمة من غير نوع معلن. عشان كده البدء بيحصل
      // في المقدمة (`start` + الفرع اللي تحت)، والخدمة بعد كده بتفضل شغالة
      // وهي اللي بتحمي العملية من القتل — وقناة الـrealtime معاها.
      //
      // التطبيق في الخلفية = المستخدم مش قاعد قدام المحادثة، حتى لو كانت
      // آخر شاشة مفتوحة. من غير السطرين دول أي رسالة في المحادثة دي
      // كانت بتتسكت وهي في الخلفية.
      _pausedActiveChat = _activeChatId;
      _activeChatId = null;
    } else if (state == AppLifecycleState.resumed) {
      _activeChatId = _pausedActiveChat;
      _pausedActiveChat = null;
      // رجعنا للمقدمة: لو الخدمة وقعت (قتلها النظام، أو أول تشغيل بعد تحديث،
      // أو فشل بدء سابق) بنعيد تشغيلها هنا — إحنا في المقدمة، فالبدء مسموح.
      // قبل كده السطر ده كان `stop()`، فكل رجوع للتطبيق كان بيقفل الحماية
      // الوحيدة اللي بتخلي الرسالة توصل وهو في الخلفية.
      unawaited(KeepAliveService.start());
      if (_uid != null) {
        unawaited(_refreshChats());
        // المستخدم رجع للتطبيق: فيه رد/كتم اتكتب من الإشعار وهو برّه.
        unawaited(_drainNativeActions());
      }
    }
  }

  // ================= الاشتراك في المحادثات =================

  /// صفوف القايمة جاية من الشاشة نفسها (لقطة الإقلاع، أو أي تحميل بعدها).
  ///
  /// الخدمة مش بتقراها بنفسها في الإقلاع: `boot_snapshot` بيرجّع نفس
  /// الصفوف، وقراءة تانية في نفس اللحظة رحلة شبكة كاملة على الفاضي.
  void applyChats(Iterable<ChatSummary> chats) {
    if (_uid == null) return;
    _adoptChats(chats);
  }

  void _adoptChats(Iterable<ChatSummary> chats) {
    final rows = chats.toList(growable: false);
    _chats
      ..clear()
      ..addEntries(rows.map((chat) => MapEntry(chat.id, chat)));

    // الرسايل اللي وصلت والتطبيق مقفول: قناة المستخدم مبتبعتش إشارة لجهاز
    // قافل، فمفيش حدث يقول «وصلت». أول ما القايمة تتحمّل (بداية التشغيل أو
    // الرجوع من الخلفية) الجهاز بيعرف آخر رقم في كل محادثة فيها غير مقروء،
    // وده بالظبط اللي بيتبلّغ عنه كتسليم.
    for (final chat in rows) {
      if (chat.unreadCount > 0 && chat.seq > 0) {
        unawaited(DeliveryMarker.instance.markNow(chat.id, chat.seq));
      }
    }
  }

  /// القراءة الكاملة — بقت للرجوع من الخلفية بس (بداية التشغيل بتاخد
  /// القايمة من الشاشة عن طريق [applyChats]).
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
    _adoptChats(chats);
  }

  // ================= إشعار الرسالة =================

  Future<void> _onSignal(String chatId, Map<String, dynamic> payload) async {
    if (suppressForActiveChat(
      isActiveChat: chatId == _activeChatId,
      locked: AppLockService.instance.isLocked,
    )) {
      return;
    }
    // الكتم مش سكوت أعمى: المنشن بيعدّيه (نفس اللي السيرفر بيعمله في
    // patch_111). القرار محتاج نص الرسالة، فبيتحسب تحت بعد ما نعرفه.
    final muted = _mutedChats.contains(chatId);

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
    if (!await claimForUser(uid, keys)) return;

    // المعاينة بقت جاية مع الإشارة نفسها (patch_039): مفيش قراءة خالص في
    // الحالة العادية. لو المفتاح مش موجود (سيرفر لسه قديم) بنقرا الصف زي
    // الأول، ونرجّع الحجز لو القراءة فشلت عشان مسار FCM يقدر يعرض.
    // السقف بيتحسب قبل العرض، وبنفس رقم السيرفر — سواء التطبيق فاتح أو لأ.
    final silent = _silenceForCap(chatId);
    final preview = data['preview'];
    if (preview is String && preview.trim().isNotEmpty) {
      await _showSignalNotification(
        chatId: chatId,
        uid: uid,
        senderId: senderId,
        keys: keys,
        text: preview,
        silent: silent,
        muted: muted,
        messageId: (messageId == null || messageId.isEmpty) ? 'seq:$seq' : messageId,
        // patch_206: الإشارة بقت بتحمل هوية المرسل. قبل كده الاسم كان
        // بييجي من قايمة المحادثات بس، ومحادثة جديدة أو قايمة لسه ما
        // اتحمّلتش = إشعار باسم التطبيق بدل اسم اللي بعت.
        senderName: _signalText(data['sender_name']),
        chatTitle: _signalText(data['chat_title']),
        isGroup: flagIsTrue(data['is_group']),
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
      text: messagePreview(content: message.content, type: message.type),
      silent: silent,
      muted: muted,
      messageId: message.id,
      senderName: _signalText(data['sender_name']),
      chatTitle: _signalText(data['chat_title']),
      isGroup: flagIsTrue(data['is_group']),
    );
  }

  /// بيحجز مفاتيح الإشعار للرسالة دي، وبيرجّع `false` لو الحساب اللي بدأ
  /// الطلب مش هو الحساب الحالي.
  ///
  /// الفحص بعد الحجز مش قبله بس: `claimAny` بتقرا من القرص (وممكن تتنادى
  /// من isolate تاني)، والمستخدم ممكن يكون خرج أو دخل حساب تاني في النص.
  /// من غير الفحص التاني، إشعار رسالة حساب قديم كان بيطلع على الجهاز بعد
  /// الخروج. ولو الحساب اتغير، المفاتيح بترجع عشان مسار FCM (أو الحساب
  /// الجديد) يقدر يعرض.
  @visibleForTesting
  Future<bool> claimForUser(String uid, List<String> keys) async {
    if (_uid != uid) return false;
    if (!await NotifiedLog.instance.claimAny(keys)) return false;
    if (_uid != uid) {
      await NotifiedLog.instance.releaseAll(keys);
      return false;
    }
    return true;
  }

  /// للاختبارات: الحساب الحالي من غير تشغيل الخدمة (اللي بيحتاج بلجنات).
  @visibleForTesting
  void debugSetUid(String? uid) => _uid = uid;

  /// آخر صور مرسلين اتنزّلت للإشعار.
  ///
  /// نفس المرسل بيبعت رسايل كتير؛ من غير الكاش كنا هننزّل صورته مع كل
  /// إشعار. الحد صغير عن قصد (٢٤) عشان الذاكرة تفضل محسوبة.
  static final Map<String, Uint8List> _notifAvatars = <String, Uint8List>{};

  /// صورة المرسل اللي بتتحط على كارت الإشعار.
  ///
  /// قبل كده `avatarBytes` كان بيتبعت `null` دايمًا، فالكارت كان بيقع على
  /// أيقونة التطبيق بدل صورة اللي بعت. الصورة هنا **تحسين** مش شرط: أي
  /// فشل (مسار مش معروف، مفيش نت، ملف بايظ) بيرجّع null والكارت بيتعرض
  /// عادي بالأيقونة.
  ///
  /// المصدر هو نفس مصدر الواجهة: [AvatarStore] بيحل مسار الصورة،
  /// و[MediaCache] بيقراها من الكاش المحلي (بينزّلها مرة واحدة بس).
  @visibleForTesting
  static Future<Uint8List?> senderAvatarBytes(String? senderId) async {
    if (senderId == null || senderId.isEmpty) return null;
    final Uint8List? cached = _notifAvatars[senderId];
    if (cached != null) return cached;
    try {
      final String? path = await AvatarStore.instance.resolveUser(senderId);
      if (path == null || path.isEmpty) return null;
      final Uint8List? bytes = await MediaCache.instance
          .bytesFor(path)
          .timeout(const Duration(seconds: 3)); // design-lint: ok (مهلة شبكة)
      if (bytes == null) return null;
      if (_notifAvatars.length >= 24) {
        _notifAvatars.remove(_notifAvatars.keys.first);
      }
      _notifAvatars[senderId] = bytes;
      return bytes;
    } catch (_) {
      // الصورة مش شرط لعرض الإشعار — نفشل بهدوء.
      return null;
    }
  }

  /// بيعرض إشعار الرسالة من نص جاهز، ويرجّع الحجز لو العرض نفسه فشل.
  ///
  /// [senderName] و[chatTitle] و[isGroup] جايين من حمولة الإشارة نفسها
  /// (patch_206). القايمة المحلية هي المصدر الأول (أحدث)، والحمولة هي
  /// الاحتياطي اللي بيمنع العنوان يطلع باسم التطبيق لمحادثة لسه ما اتحمّلتش.
  Future<void> _showSignalNotification({
    required String chatId,
    required String uid,
    required String? senderId,
    required List<String> keys,
    required String text,
    bool silent = false,
    bool muted = false,
    String? messageId,
    String senderName = '',
    String chatTitle = '',
    bool isGroup = false,
  }) async {
    // محادثة مكتومة: الرسالة العادية مالهاش إشعار، والمنشن بس هو اللي بيعدّي.
    if (muted && !((await _mentioned(text)) ?? false)) return;
    final chat = _chats[chatId];
    // كاش الأسماء على الجهاز: المصدر الثالث، ومن غير شبكة. بيغطي الحالة
    // اللي القايمة والحمولة الاتنين فيها ناقصين (سيرفر قديم لسه ما بيبعتش
    // sender_name، والاسم اتشاف قبل كده في مكالمة أو رسالة).
    await PeerNameCache.instance.load();
    final String resolvedSender = firstNonEmpty(<String?>[
      senderId == null ? null : chat?.nameOf(senderId),
      senderName,
      senderId == null ? null : PeerNameCache.instance.nameFor(senderId),
    ]) ??
        '';
    final String resolvedChat = firstNonEmpty(<String?>[
      chat?.titleFor(uid),
      chatTitle,
    ]) ??
        '';
    final bool group = chat?.isGroup ?? isGroup;
    // الاسم اللي اتعرف هنا بيتحفظ، فالإشعار الجاي من نفس الشخص بيبقى معاه
    // اسم حتى لو الحمولة جت ناقصة.
    if (senderId != null && resolvedSender.isNotEmpty) {
      unawaited(PeerNameCache.instance.remember(<String, String>{
        senderId: resolvedSender,
      }));
    }
    final title = notificationTitle(
      senderName: resolvedSender,
      chatTitle: resolvedChat,
      isGroup: group,
    );

    final shown = await _show(
      chatId: chatId,
      title: title,
      body: _preview(text),
      silent: silent,
      messageId: messageId,
      senderId: senderId,
      senderName: resolvedSender,
      chatTitle: resolvedChat,
      isGroup: group,
    );
    // لو العرض نفسه فشل، بنرجّع المفاتيح عشان مسار تاني يقدر يعرض.
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  /// قيمة نصية من حمولة الإشارة، بعد trim. الفاضي بيرجع فاضي مش `null`،
  /// عشان [firstNonEmpty] تقدر تختار اللي بعده.
  static String _signalText(Object? value) {
    if (value is String) return value.trim();
    if (value is num) return '$value';
    return '';
  }

  /// نص الإشعار لما الرسالة مش نص: صورة وفيديو وصوت وملصق وملف.
  ///
  /// ليه؟ الإشارة في الريل تايم بتبعت أول ١٦٠ حرف من المحتوى، والوسائط
  /// محتواها فاضي — فالإشعار كان بيقول «رسالة جديدة» بدل «صورة»، مع إن
  /// السيرفر في مسار البوش بيقولها صح. الاتنين بقوا بيقولوا نفس الحاجة.
  @visibleForTesting
  static String messagePreview({required String content, String? type}) {
    final flat = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isNotEmpty) return flat;
    switch (type) {
      case 'image':
        return 'صورة';
      case 'video':
        return 'فيديو';
      case 'voice':
        return 'رسالة صوتية';
      case 'sticker':
        return 'ملصق';
      case 'file':
        return 'ملف';
      default:
        return 'رسالة جديدة';
    }
  }

  /// نص الإشعار اللي بيتعرض فعلاً.
  ///
  /// القاعدة: النص بيبان بس لو المعاينة مفعّلة **والتطبيق مفتوح**. غير كده
  /// الإشعار بيقول «رسالة جديدة» والاسم بس في العنوان. دالة صريحة عشان
  /// الاختبارات تتحقق من السلوك من غير بلجن إشعارات.
  /// النص اللي شاشة قفل الموبايل بتعرضه لما الجسم فيه نص حقيقي.
  static const String safeBody = 'رسالة جديدة';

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
    // الإشعارات الديناميكية مقفولة: مفيش كتم ذكي للشات المفتوح — كل رسالة
    // بتعمل إشعار عادي زي أي تطبيق بسيط.
    if (!AppSettingsStore.instance.dynamicNotifications.value) return false;
    return isActiveChat && !locked;
  }

  /// عنوان الإشعار: اسم المرسل، ومعه اسم الجروب لو دي جروب.
  ///
  /// جوّه التطبيق اسم الجروب معانا؛ في مسار البوش (التطبيق مقفول) مش معانا
  /// قايمة محادثات، فالاسم لازم ييجي في الحمولة — وإلا إشعار الجروب يبقى اسم
  /// المرسل بس ومش عارف ده أنهي جروب.
  @visibleForTesting
  static String notificationTitle({
    String senderName = '',
    String chatTitle = '',
    bool isGroup = false,
  }) {
    // القاعدة نفسها في `notification_identity.dart`: دارت خالص بيتختبر من
    // غير بلجنات، ومشترك بين المسار ده وبين أي مسار تاني بيبني عنوان.
    return buildNotificationTitle(
      senderName: senderName,
      chatTitle: chatTitle,
      isGroup: isGroup,
    );
  }

  /// معاينة فورية لشكل إشعار نوع معيّن — من غير عدّاد ولا سجل.
  ///
  /// بتستخدم نفس المسار الحقيقي (الجسر، وإلا المكتبة) بنفس شكل التنبيه
  /// المختار، عشان اللي المستخدم يشوفه في المعاينة هو اللي هيوصله فعلًا.
  Future<bool> previewAlert(NotificationKind kind) async {
    await init();
    // الزر التجريبي هو أصدق اختبار: لو الإذن مش متطلب، الإشعار بيترمي في
    // صمت والمستخدم بيقول «ماظهرش». بنطلبه هنا قبل ما نعرض.
    await _requestAndroidPermission();
    final NotificationAlert alert = NotificationAlertStore.instance.valueOf(kind);
    // النوع مقفول: مفيش إشعار يتعرض، فالمعاينة مش هتورّي حاجة.
    if (!alert.delivers) return false;
    final String title = switch (kind) {
      NotificationKind.message => 'نور حسن',
      NotificationKind.group => 'فريق الشغل · نور',
      NotificationKind.call => 'مكالمة صوتية من نور',
      NotificationKind.status => 'حالة جديدة من نور',
    };
    final String body = switch (kind) {
      NotificationKind.message => 'دي معاينة لشكل إشعار الرسايل',
      NotificationKind.group => 'دي معاينة لشكل إشعار المجموعات',
      NotificationKind.call => 'دي معاينة لشكل إشعار المكالمات',
      NotificationKind.status => 'دي معاينة لشكل إشعار الحالات',
    };
    final bool sound = alert.playsSound && AppSettings.instance.notificationSound.value;
    final bool vibrate = alert.vibrates && AppSettings.instance.notificationVibrate.value;
    final String chatId = 'preview-${kind.name}';
    final String messageId =
        'preview-${kind.name}-${DateTime.now().microsecondsSinceEpoch}';

    final PresentOutcome outcome = await _present(
      MessageNotificationPayload(
        chatId: chatId,
        messageId: messageId,
        senderName: title,
        chatTitle: title,
        body: body,
        isGroup: kind == NotificationKind.group,
        playSound: sound,
        vibrate: vibrate,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        channelId: alert.androidChannel,
      ),
      // معاينة فاشلة مش دليل إن المسار الأصلي بايظ — ماتحسبش في الرجوع.
      countFailures: false,
    );
    return outcome.isSettled;
  }

  /// للمختبارات: نفس مسار العرض الحقيقي من غير حساب ولا شبكة.
  @visibleForTesting
  Future<bool> debugShow({
    required String chatId,
    String title = 'مرسل',
    String body = 'نص الرسالة',
    bool silent = false,
    bool isGroup = false,
  }) {
    return _show(
      chatId: chatId,
      title: title,
      body: body,
      silent: silent,
      isGroup: isGroup,
    );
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
    if (sound && vibrate) return '$_channelName (بصوت واهتزاز)';
    if (!sound && !vibrate) return '$_channelName (صامت)';
    if (sound) return '$_channelName (بصوت، بدون اهتزاز)';
    return '$_channelName (صامت، باهتزاز)';
  }

  /// إشعار الويب: العدّاد في عنوان التبويب دايمًا (حتى لو الإذن مرفوض،
  /// فالمستخدم عنده مؤشر)، وإشعار نظام لما الإذن ممنوح.
  Future<bool> _showOnWeb({
    required String chatId,
    required String title,
    required String body,
  }) async {
    await NotificationCounts.instance.bump(chatId);
    await _refreshTabTitle();
    if (!_webReady) return false;
    final options = AppSettings.instance;
    final visible = visibleBody(
      body,
      previewEnabled: options.notificationPreview.value,
      locked: AppLockService.instance.isLocked,
    );
    return web_notify.show(
      title: title,
      body: visible,
      tag: 'chat_$chatId',
      onClick: () {
        if (chatId.isNotEmpty) onOpenChat?.call(chatId);
      },
    );
  }

  Future<bool> _show({
    required String chatId,
    required String title,
    required String body,
    bool silent = false,
    String? messageId,
    String? senderName,
    String? chatTitle,
    bool isGroup = false,
    /// مُعرّف اللي بعت — منه بنجيب صورته لكارت الإشعار (NOTIF-AVATAR-001).
    String? senderId,
  }) async {
    // شكل التنبيه لنوع الإشعار (رسالة/مجموعة) بيتحسب هنا مرة واحدة، قبل أي
    // مسار. «مقفول» معناه مفيش إشعار خالص: لا عرض، ولا عدّاد، ولا صوت —
    // وده اللي بيخلّي المستخدم يقفل نوع لوحده من غير ما يقفل الإشعارات كلها.
    final NotificationAlert alert = NotificationAlertStore.instance
        .valueOf(isGroup ? NotificationKind.group : NotificationKind.message);
    if (!alert.delivers) return false;
    // الويب: مفيش flutter_local_notifications، فالإشعار بيطلع من
    // Notification API بتاع المتصفح، والعدّاد من عنوان التبويب.
    if (kIsWeb) return _showOnWeb(chatId: chatId, title: title, body: body);
    // مفيش بوابة `_pluginReady` هنا عن قصد: المسار الأصلي مش محتاج
    // flutter_local_notifications خالص، والبوابة كانت بتوقف عرض الإشعار
    // والتطبيق مقفول لو المكتبة ماقدرتش تتهيّأ في الـisolate الخلفي.
    // المسار القديم بيتحقق من الجاهزية بنفسه في `_showLegacyMessage`.
    final options = AppSettings.instance;
    // silent: الرسالة عدّت سقف الإشعارات في الدقيقة — بتتحدّث في نفس الإشعار
    // من غير صوت ولا اهتزاز، والعداد بيزيد. مفيش رسالة بتضيع.
    // شكل التنبيه بيحكم قبل إعدادات النغمة والاهتزاز العامة: «صامت» و«باهت»
    // بيمنعوا الاتنين، و«صوت واهتزاز» بيسيب القرار لإعدادات الجهاز.
    final sound = silent
        ? false
        : (alert.playsSound && options.notificationSound.value);
    final vibrate = silent
        ? false
        : (alert.vibrates && options.notificationVibrate.value);
    // نص الرسالة بيبان بس لو المستخدم فعّل المعاينة **والتطبيق مش مقفول**.
    final visible = visibleBody(
      body,
      previewEnabled: options.notificationPreview.value,
      locked: AppLockService.instance.isLocked,
    );
    // العدّاد من التخزين مش من الذاكرة: الإشعار بيفضل في الدرج بعد ما
    // العملية تتقفل، فلازم الرقم يفضل صح بعد الفتح كمان.
    final unread = await NotificationCounts.instance.bump(chatId);

    // عرض واحد، وباك-إند واحد: الـselector بيقرا الراية مرة واحدة وبيختار
    // المسار. الرجوع للمكتبة بيحصل بس لو الأصلي قال إنه ماعرضش حاجة.
    final PresentOutcome outcome = await _present(
      MessageNotificationPayload(
        chatId: chatId,
        messageId: (messageId != null && messageId.isNotEmpty)
            ? messageId
            : 'rt-$chatId-${DateTime.now().microsecondsSinceEpoch}',
        senderName: (senderName != null && senderName.isNotEmpty)
            ? senderName
            : title,
        chatTitle: (chatTitle != null && chatTitle.isNotEmpty) ? chatTitle : title,
        body: visible,
        isGroup: isGroup,
        playSound: sound,
        vibrate: vibrate,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        channelId: alert.androidChannel,
        ownerId: _uid,
        unreadCount: unread,
        silent: silent,
        // صورة اللي بعت على الكارت — بترجع null بهدوء لو مش متاحة.
        avatarBytes: await senderAvatarBytes(senderId),
      ),
    );
    // «مكتوم على مستوى النظام» و«اتعرض قبل كده» مش فشل: مفيش حاجة نعملها،
    // والعدّاد لازم يفضل زي ما هو (الإشعار موجود أصلًا أو المستخدم كاتم).
    if (outcome.kind == PresentOutcomeKind.posted ||
        outcome.kind == PresentOutcomeKind.failedAmbiguous) {
      return true;
    }

    // العرض فشل من غير ما يتعرض: بنرجّع العدّاد زي ما كان، وإلا الرقم بيكبر
    // من غير إشعار.
    await NotificationCounts.instance.undoBump(chatId);
    return outcome.isSettled;
  }

  /// عرض رسالة على المسار القديم (flutter_local_notifications).
  ///
  /// الكود ده هو نفسه اللي كان في `_show` بالحرف: نفس الـtag ونفس المعرّف
  /// ونفس مجموعة الإشعارات، عشان مفيش تغيير في الشكل لما الراية تفضل
  /// `legacy`.
  Future<bool> _showLegacyMessage(MessageNotificationPayload payload) async {
    if (!_pluginReady) return false;
    final String title = notificationTitle(
      senderName: payload.senderName,
      chatTitle: payload.chatTitle,
      isGroup: payload.isGroup,
    );
    final String channel = payload.channelId ??
        _channelIdFor(sound: payload.playSound, vibrate: payload.vibrate);
      await LegacyFlNotificationPresenter.display(
        _plugin,
        // id ثابت + tag لكل محادثة: إشعارين لنفس المحادثة بيستبدلوا بعض
        // بدل ما يتكدسوا، وبنفس الـ tag اللي FCM بيبعته (chat_<id>) عشان
        // المسارين يكتبوا فوق بعض مش جنب بعض.
        id: _chatNotificationId,
        // العنوان دايمًا اسم المرسل (أو اسم الجروب · المرسل): اسم واحد
        // مش محتوى، وهو اللي بيخلي المستخدم يعرف مين كلّم من غير ما يفتح.
        title: title,
        body: payload.body,
        payload: payload.chatId,
        details: NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            _channelTitle(sound: payload.playSound, vibrate: payload.vibrate),
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            tag: _chatTag(payload.chatId),
            // التجميع: كل المحادثات في مجموعة واحدة وملخّص واحد
            groupKey: _groupKey,
            groupAlertBehavior: GroupAlertBehavior.children,
            // رقم غير المقروء على الأيقونة
            number: payload.unreadCount,
            playSound: payload.playSound,
            enableVibration: payload.vibrate,
            // إشعار متحدّث (silent) مايعملش رنّة تانية
            onlyAlertOnce: payload.silent,
            styleInformation: BigTextStyleInformation(payload.body),
          ),
        ),
      );
    try {
      // شاشة قفل الموبايل: لازم نسخة عامة **دايمًا**.
      //
      // أندرويد بيبني لكل إشعار نسختين: كاملة، وعامة لشاشة القفل. لو مفيش
      // نسخة عامة، الشاشة المقفولة بتعرض «محتويات مخفية» — يعني المستخدم مش
      // شايف حتى اسم اللي كلّمه. وده كان بيحصل في الإعداد الافتراضي (المعاينة
      // مقفولة): الجسم أصلًا «رسالة جديدة»، فالشرط القديم كان بيمنع النسخة
      // العامة، والنتيجة عكس المطلوب بالظبط.
      unawaited(NotificationPrivacy.addPublicVersion(
        tag: _chatTag(payload.chatId),
        id: _chatNotificationId,
        title: title,
        body: payload.body,
      ));
      // الملخّص: مصدر عدّ واحد. بنسجّل الرسالة عند الجسر (اللي بيحسب
      // الملخّص من سجله هو)، وبنسيب ملخّص الدارت بس لو الجسر مش متاح
      // (منصة تانية) — وإلا كان هيبقى عندنا ملخّصين لنفس الحاجة.
      final bool recorded = await _nativeBridge.recordMessageForSummary(
        chatId: payload.chatId,
        messageId: payload.messageId,
        senderName: payload.senderName,
        chatTitle: payload.chatTitle,
        isGroup: payload.isGroup,
        body: payload.body,
        timestamp: DateTime.fromMillisecondsSinceEpoch(payload.timestampMs),
      );
      if (!recorded) {
        await _syncSummary(sound: payload.playSound, vibrate: payload.vibrate);
      }
    } catch (_) {
      // The card was already posted; summary work must not release its claim.
    }
    return true;
  }

  /// ملخّص المحادثات على المسار القديم (إشعار واحد بيجمعهم).
  Future<bool> _showLegacyDigest(DigestSummaryPayload payload) async {
    if (!_pluginReady) return false;
    try {
      await LegacyFlNotificationPresenter.display(
        _plugin,
        id: _summaryNotificationId,
        title: payload.title,
        body: payload.body,
        payload: '',
        details: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelIdFor(sound: payload.playSound, vibrate: payload.vibrate),
            _channelTitle(sound: payload.playSound, vibrate: payload.vibrate),
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            tag: _summaryTag,
            groupKey: _groupKey,
            setAsGroupSummary: true,
            groupAlertBehavior: GroupAlertBehavior.children,
            number: payload.messages,
            // الملخّص مالوش صاحب، فبدل صورة المرسل بياخد الشعار الملوّن
            // كامل الألوان. الإشعار الواحد بيفضل بصورته/حروفه الأولى.
            largeIcon: const DrawableResourceAndroidBitmap('ic_notif_large'),
            playSound: false,
            enableVibration: false,
            onlyAlertOnce: true,
          ),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// مسح كارت المحادثة من المسار القديم.
  Future<void> _cancelLegacyChat(String chatId) =>
      _cancel(id: _chatNotificationId, tag: _chatTag(chatId));

  /// مسح كارت المحادثة من **المسارين**.
  ///
  /// الكارتين ليهم tag/id مختلفين، وواحد ممكن يفضل من قبل تبديل الراية أو
  /// من عرض قديم. المسح في الاتنين رخيص ومضمون، وبيسد باب إشعار بيفضل في
  /// الدرج بعد ما المحادثة تتقرا.
  Future<void> _cancelChatCards(String chatId) async {
    await _cancelLegacyChat(chatId);
    await _nativeBridge.cancelChatNotification(chatId);
  }

  /// سقف الرنّات في الدقيقة للمحادثة الواحدة — نفس رقم السيرفر بالحرف
  /// (ALERT_CAP_PER_CHAT_PER_MINUTE). من غيره السقف كان بيشتغل بس لما
  /// التطبيق مقفول: مسار الريل تايم كان بيرنّ على كل رسالة، فجروب مشغول
  /// والتطبيق مفتوح كان بيزنّ من غير سقف.
  static const int alertCapPerChatPerMinute = 3;

  /// أوقات الرنّات لكل محادثة (آخر دقيقة بس).
  final Map<String, List<DateTime>> _alertTimes = <String, List<DateTime>>{};

  /// هل الرسالة دي تعدّي السقف؟ (يعني تتحدّث صامتة من غير رنّة)
  @visibleForTesting
  static bool overAlertCap(List<DateTime> times, DateTime now) {
    var recent = 0;
    for (final at in times) {
      if (now.difference(at).inSeconds < 60) recent++;
    }
    return recent >= alertCapPerChatPerMinute;
  }

  /// بيسجّل الرنّة ويرجّع هل لازم نسكتها.
  bool _silenceForCap(String chatId) {
    final now = DateTime.now();
    final times = _alertTimes.putIfAbsent(chatId, () => <DateTime>[]);
    final silent = overAlertCap(times, now);
    times.add(now);
    if (times.length > 20) {
      times.removeWhere((at) => now.difference(at).inSeconds >= 60);
    }
    return silent;
  }

  /// صيغة الجمع بالعربي: واحد، اتنين، ٣–١٠، و١١ وأكتر. «3 محادثة» و«5 رسالة»
  /// مش عربي — والمستخدم المصري بيلاحظ الحاجة دي في أول إشعار.
  @visibleForTesting
  static String arabicPlural(
    int count, {
    required String one,
    required String two,
    required String few,
    required String many,
  }) {
    if (count == 1) return one;
    if (count == 2) return two;
    if (count >= 3 && count <= 10) return '${Ar.number(count)} $few';
    return '${Ar.number(count)} $many';
  }

  /// جملة الملخّص: «محادثتين · رسالتين جديدتين» بدل «2 محادثة · 2 رسالة جديدة».
  @visibleForTesting
  static String summaryText({required int chats, required int messages}) {
    final chatsText = arabicPlural(
      chats,
      one: 'محادثة واحدة',
      two: 'محادثتين',
      few: 'محادثات',
      many: 'محادثة',
    );
    final messagesText = arabicPlural(
      messages,
      one: 'رسالة جديدة',
      two: 'رسالتين جديدتين',
      few: 'رسايل جديدة',
      many: 'رسالة جديدة',
    );
    return '$chatsText · $messagesText';
  }

  /// الملخّص: بيتحسب من الإشعارات اللي فعلاً في الدرج، مش من عدّاد في الذاكرة.
  ///
  /// من غير كده الملخّص بيفضل في الدرج بأرقامه القديمة بعد ما المستخدم يقرا
  /// المحادثات أو يمسح إشعارات بالإيد (كان بيظهر بس لما يبقوا محادثتين، ومفيش
  /// أي مسار بيلغيه).
  /// ملخّص المحادثات — **مسار بديل بس**.
  ///
  /// لما الجسر الأصلي بيعرض، الملخّص بيجي منه (`updateSummaryNotification`
  /// في Kotlin: بيحسب من سجل المحادثات المحفوظ و`setGroupSummary(true)`)،
  /// وبنرجع قبل ما نوصل هنا. الدالة دي بتشتغل بس لما الجسر يفشل ونرجع
  /// لـflutter_local_notifications.
  Future<void> _syncSummary({bool sound = true, bool vibrate = true}) async {
    if (!_pluginReady) return;
    final counts = await _liveCounts();
    final chats = counts.length;
    final total = counts.values.fold<int>(0, (sum, value) => sum + value);
    if (chats < 2) {
      // محادثة واحدة أو مفيش: الملخّص ملوش لازمة، ولو كان ظاهر بيتشال.
      await _cancel(id: _summaryNotificationId, tag: _summaryTag);
      return;
    }
    // الملخّص بيمر بنفس الاختيار: على المسار الأصلي الجسر بيعمل الملخّص
    // من سجله هو، والدارت مابيعرضش ملخّص تاني (وإلا بقى عندنا ملخّصين على
    // قناتين مختلفتين).
    await _presenter.presentDigest(
      DigestSummaryPayload(
        title: 'Kokly',
        body: summaryText(chats: chats, messages: total),
        chats: chats,
        messages: total,
        playSound: sound,
        vibrate: vibrate,
      ),
    );
  }

  /// أرقام الدرج دلوقتي: من التخزين، بعد ما نشيل أي محادثة إشعارها بقى مش
  /// موجود (المستخدم مسحه بالإيد). أندرويد بس هو اللي بيرجّع الإشعارات
  /// الشغالة؛ براه بنستخدم التخزين زي ما هو.
  Future<Map<String, int>> _liveCounts() async {
    final stored = await NotificationCounts.instance.snapshot();
    if (!_pluginReady || defaultTargetPlatform != TargetPlatform.android) {
      return stored;
    }
    try {
      final active = await _plugin.getActiveNotifications();
      final present = <String>{};
      for (final item in active) {
        final tag = item.tag;
        if (tag == null || !tag.startsWith(_chatTagPrefix)) continue;
        present.add(tag.substring(_chatTagPrefix.length));
      }
      await NotificationCounts.instance.retainOnly(present);
      return await NotificationCounts.instance.snapshot();
    } catch (_) {
      return stored;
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
    String chatTitle = '',
    bool isGroup = false,
    String? senderId,
    String? clientMsgId,
  }) async {
    if (suppressForActiveChat(
      isActiveChat: chatId == _activeChatId,
      locked: AppLockService.instance.isLocked,
    )) {
      return;
    }
    final muted = _mutedChats.contains(chatId);
    final uid = _uid;
    if (uid == null) return;
    // رسالة أنا بعتها: مفيش إشعار — لا من جهاز تاني على نفس الحساب، ولا
    // من رسالة لسه في الطابور. الفحص قبل التأخير عشان ما نستناش ثانية
    // على إشعار هنرميه.
    if (_isOwnPush(senderId: senderId, clientMsgId: clientMsgId, uid: uid)) {
      return;
    }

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
    if (!await claimForUser(uid, keys)) return;

    // محادثة مكتومة: المنشن بس هو اللي بيعدّي الكتم (نفس مسار الريل تايم
    // والسيرفر). من غير السطر ده كان المسار ده بيسكت المنشن لوحده.
    if (muted && !((await _mentioned(body)) ?? false)) return;

    // اسم الجروب من القايمة اللي معانا (أحدث)، وإلا من الحمولة — من غير
    // كده إشعار الجروب بيبقى اسم المرسل بس ومش عارف ده أنهي جروب.
    final chat = _chats[chatId];
    final title = notificationTitle(
      senderName: senderName,
      chatTitle: chat?.titleFor(uid) ?? chatTitle,
      isGroup: chat?.isGroup ?? isGroup,
    );
    final shown = await _show(
      chatId: chatId,
      title: title,
      body: body.isEmpty ? 'رسالة جديدة' : body,
      silent: silent,
      messageId: (messageId == null || messageId.isEmpty) && seq != null
          ? 'seq:$seq' : messageId,
      senderName: senderName,
      chatTitle: chat?.titleFor(uid) ?? chatTitle,
      isGroup: chat?.isGroup ?? isGroup,
    );
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  /// هل الإشعار ده بتاع رسالة أنا بعتها؟
  ///
  /// اتنين فحصين مستقلين: المرسل هو نفس المستخدم (أي جهاز على نفس الحساب)،
  /// أو الرسالة لسه في طابور الإرسال بتاعي (`client_msg_id`).
  static bool _isOwnPush({
    String? senderId,
    String? clientMsgId,
    String? uid,
  }) {
    bool pending = false;
    final String clientId = (clientMsgId ?? '').trim();
    if (clientId.isNotEmpty) {
      try {
        pending = Outbox.instance.hasPending(clientId);
      } catch (_) {
        pending = false;
      }
    }
    return shouldSkipSelfPush(
      senderId: senderId,
      currentUserId: uid,
      clientMsgId: clientId,
      ownClientMsgIds: pending ? <String>{clientId} : const <String>{},
    );
  }

  /// هل الرسالة دي فيها منشن لاسم المستخدم بتاعي؟
  ///
  /// الاسم من الكاش المحلي (شغال أوفلاين)، والقواعد نفسها اللي في
  /// mention_text عشان الشاشة والإشعار يتفقوا على إيه اللي منشن.
  ///
  /// `null` = مش عارفين (مفيش مستخدم أو اسمه مش متخزّن). اللي بيقرر
  /// بعدها بيختار اتجاه الأمان اللي يناسبه.
  Future<bool?> _mentioned(String body) async {
    if (body.isEmpty || !body.contains('@')) return false;
    final uid = _uid;
    if (uid == null) return null;
    try {
      final me = await ProfileCache.instance.load(uid);
      final username = me?.username ?? '';
      if (username.isEmpty) return null;
      return mentionsUser(body, username);
    } catch (_) {
      return null;
    }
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
    // وشكل التنبيه لكل نوع (صوت / صامت / باهت) كمان: من غير التحميل ده
    // الإشعارات اللي بتيجي والتطبيق مقتول كانت بتطلع بصوت واهتزاز دايمًا،
    // حتى لو المستخدم اختار «صامت» — لأن الـstore بيرجع الافتراضي loud.
    await NotificationAlertStore.instance.load();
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
    // الاسم: الحمولة الأول، وبعدها كاش الأسماء على الجهاز (الـisolate
    // الخلفي مالوش جلسة ولا قايمة محادثات، فلو الحمولة جت من سيرفر قديم
    // من غير `sender_name` كان العنوان بيطلع باسم التطبيق).
    await PeerNameCache.instance.load();
    final String senderFromPayload = _signalText(data['sender_name']);
    final String senderId = _signalText(data['sender_id']);
    final String sender = firstNonEmpty(<String?>[
          senderFromPayload,
          senderId.isEmpty ? null : PeerNameCache.instance.nameFor(senderId),
        ]) ??
        '';
    if (senderId.isNotEmpty && sender.isNotEmpty) {
      unawaited(PeerNameCache.instance.remember(<String, String>{senderId: sender}));
    }
    final body = '${data['body'] ?? ''}';
    // الـisolate الخلفي مفيش فيه قايمة محادثات ولا مستخدم، فبنقرا الكتم
    // والمستخدم من التخزين. من غير كده المحادثة المكتومة كانت بتنبه عادي
    // (أي دفع يوصل للجهاز بيتعرض).
    await _ensureMutedLoaded();
    await _ensureUid();
    // رسالة أنا بعتها (من الجهاز ده أو من جهاز تاني على نفس الحساب):
    // مفيش إشعار. السيرفر بيستثني المرسل أصلًا (patch_084 و`neq user_id`
    // في دالة push)، والفحص ده مستقل عنه: النسخة المنشورة من الدالة ممكن
    // تكون قديمة، والحمولة ممكن توصل من مسار تالت.
    if (_isOwnPush(
      senderId: _signalText(data['sender_id']),
      clientMsgId: _signalText(data['client_msg_id']),
      uid: _uid,
    )) {
      return;
    }
    // المنشن بيعدّي الكتم: السيرفر بيبعت للمذكور حتى لو كاتم (patch_111).
    // ولو مش عارفين اسم المستخدم بنسمح — إشعار زيادة أهون من إشعار ضايع.
    if (_mutedChats.contains(chatId) && !((await _mentioned(body)) ?? true)) {
      return;
    }
    if (!await NotifiedLog.instance.claimAny(keys)) return;
    final shown = await _show(
      chatId: chatId,
      title: notificationTitle(
        senderName: sender,
        chatTitle: '${data['chat_title'] ?? ''}',
        isGroup: flagIsTrue(data['is_group']),
      ),
      body: body.isEmpty ? 'رسالة جديدة' : body,
      silent: '${data['silent'] ?? ''}' == '1',
      messageId: messageId.isEmpty && seq != null ? 'seq:$seq' : messageId,
      senderName: sender,
      chatTitle: '${data['chat_title'] ?? ''}',
      isGroup: flagIsTrue(data['is_group']),
    );
    if (!shown) {
      await NotifiedLog.instance.releaseAll(keys);
      return;
    }
    // الجهاز استلم فعلًا: الإشعار اتبنى من الحمولة نفسها. قبل كده كنا
    // بنعرض الإشعار ونسكت، والسيرفر يفضل فاكر إن الرسالة ما وصلتش —
    // والمُرسل يشوف ✓ واحدة. البلاغ هنا best-effort ومش بيأثر على العرض.
    unawaited(BackgroundDeliveryReporter.instance.report(chatId, seq));
  }
}
