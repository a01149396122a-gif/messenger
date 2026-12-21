import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'user_realtime.dart';
import 'chat_repository.dart';
import 'keep_alive_service.dart';
import 'models/chat_summary.dart';
import 'models/message.dart';
import 'mute_store.dart';
import 'notification_presenter.dart';
import 'notification_reply.dart';
import 'notified_log.dart';
import 'app_settings.dart';
import 'supabase_bootstrap.dart';
import 'supabase_chat_repository.dart';

/// إشعارات الرسايل الجديدة جوه التطبيق (من غير Firebase).
///
/// الفكرة:
/// 1) بنشترك في قناة الـ realtime بتاعة كل محادثة المستخدم عضو فيها.
/// 2) لما إشارة رسالة جديدة توصل، بنقرأ الرسالة نفسها (RLS بتتحقق).
/// 3) لو مش رسالة أنا كاتبها، ومش المحادثة المفتوحة على الشاشة، بنطلع
///    إشعار محلي فيه اسم المرسل وأول الرسالة، ومعاه أكشنز الرد والكتم.
/// 4) خدمة أمامية بتخلي التطبيق عايش في الخلفية عشان القنوات ما تقفلش.
///
/// العرض نفسه في [NotificationPresenter] — نفس الإشعار بيطلع من مسار
/// البوش كمان والتطبيق مقفول، والاتنين لازم يبقوا نفس الشكل بالظبط.
class NotificationService with WidgetsBindingObserver {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final NotificationPresenter _presenter = NotificationPresenter.instance;

  final Map<String, ChatSummary> _chats = <String, ChatSummary>{};

  /// قناة المستخدم الواحدة — جاهزة لبث السيرفر على `user:<uid>`.
  StreamSubscription<Map<String, dynamic>>? _messageSub;

  /// بيتنادى لما المستخدم يدوس على إشعار — بنوصّله لنفس مسار الدوس على
  /// إشعار FCM (يفتح المحادثة).
  void Function(String chatId)? onOpenChat;

  bool _observing = false;
  String? _uid;
  String? _activeChatId;
  ChatRepository? _repository;

  /// المحادثات المفتوحة على الشاشة دلوقتي — مش بنبعت إشعار عنها.
  void setActiveChat(String? chatId) {
    _activeChatId = chatId;
  }

  /// المحادثات المكتومة — بنسكت عنها تمامًا.
  Set<String> _mutedChats = <String>{};

  /// بيتنادى من قايمة المحادثات بعد ما تقرا الحالة من السيرفر.
  /// بيتحفظ على الجهاز كمان عشان مسار البوش (محرك تاني) يعرف يسكت.
  Future<void> setMutedChats(Map<String, DateTime> muted) async {
    _mutedChats = muted.keys.toSet();
    await MuteStore.replaceAll(muted);
  }

  Future<void> init() async {
    if (_presenter.available) return;
    await _presenter.init(onBackgroundAction: notificationActionHandler);
    _presenter.onOpenChat = (chatId) => onOpenChat?.call(chatId);
  }

  /// هل البلجن جاهز على الجهاز ده؟ في الاختبارات (من غير منصة) بيكون false،
  /// فبنستخدمها عشان ما نطلبش إذن ولا نعرض حوارات في بيئة مش حقيقية.
  bool get available => _presenter.available;

  /// هل الإشعارات مفعّلة من إعدادات النظام؟
  Future<bool> notificationsEnabled() async {
    try {
      await init();
      return await _presenter.notificationsEnabled();
    } catch (_) {
      return false;
    }
  }

  /// إذن الإشعارات (أندرويد 13+) — بيتطلب **بعد** تسجيل الدخول ومعاه
  /// شرح بالعربي، مش قبل أول إطار.
  Future<void> requestPermission() async {
    try {
      await init();
      await _presenter.requestPermission();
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
    // الكتم المحفوظ من آخر مرة — قبل ما قايمة المحادثات تحمّل تاني.
    _mutedChats = (await MuteStore.load()).keys.toSet();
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

    if (_uid != uid) return;
    _chats
      ..clear()
      ..addEntries(chats.map((chat) => MapEntry(chat.id, chat)));
  }

  // ================= إشعار الرسالة =================

  Future<void> _onSignal(String chatId, Map<String, dynamic> payload) async {
    if (chatId == _activeChatId) return;
    // الكتم ممكن يكون اتعمل من الإشعار (محرك تاني) والقايمة المحلية هنا
    // لسه قديمة، فبنسأل الكاش المحفوظ كمان.
    if (_mutedChats.contains(chatId)) return;
    if (await MuteStore.isMuted(chatId)) return;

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
        messageId: messageId,
        seq: seq,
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
      messageId: messageId,
      seq: seq,
    );
  }

  /// بيعرض إشعار الرسالة من نص جاهز، ويرجّع الحجز لو العرض نفسه فشل.
  Future<void> _showSignalNotification({
    required String chatId,
    required String uid,
    required String? senderId,
    required List<String> keys,
    required String text,
    String? messageId,
    int? seq,
  }) async {
    final chat = _chats[chatId];
    final name = senderId == null ? '' : (chat?.nameOf(senderId) ?? '');
    final sender = name.isEmpty ? 'رسالة جديدة' : name;
    final title = (chat != null && chat.isGroup) ? '${chat.titleFor(uid)} · $sender' : sender;

    final shown = await _show(
      chatId: chatId,
      title: title,
      text: text,
      messageId: messageId,
      seq: seq,
    );
    // لو العرض نفسه فشل، بنرجّع المفاتيح عشان مسار تاني يقدر يعرض.
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  Future<bool> _show({
    required String chatId,
    required String title,
    required String text,
    String? messageId,
    int? seq,
  }) {
    final options = AppSettings.instance;
    final preview = options.notificationPreview.value;
    return _presenter.showMessage(
      chatId: chatId,
      // المعاينة مقفولة من الإعدادات: مفيش اسم مرسل ولا نص، عشان الإشعار
      // ما يفضحش حاجة لو حد شايف الشاشة.
      title: preview ? title : 'رسالة جديدة',
      body: _presenter.preview(text, showPreview: preview),
      sound: options.notificationSound.value,
      vibrate: options.notificationVibrate.value,
      messageId: messageId,
      seq: seq,
    );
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
    if (await MuteStore.isMuted(chatId)) return;
    final uid = _uid;
    if (uid == null) return;

    await Future<void>.delayed(const Duration(milliseconds: 1200)); // design-lint: ok
    if (chatId == _activeChatId) return;

    final keys = <String>[
      if (messageId != null && messageId.isNotEmpty)
        NotifiedLog.keyForMessage(messageId),
      if (seq != null) NotifiedLog.keyFor(chatId: chatId, seq: seq),
    ];
    if (!await NotifiedLog.instance.claimAny(keys)) return;

    final title = _chats[chatId]?.titleFor(uid) ?? 'رسالة جديدة';
    final shown = await _show(
      chatId: chatId,
      title: title,
      text: '',
      messageId: messageId,
      seq: seq,
    );
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }

  /// إشعار رسالة وصلت والتطبيق مقفول (البوش).
  ///
  /// البوش بقى data-only: أندرويد مش بيعرض حاجة لوحده، وإحنا اللي بنعرض —
  /// عشان الإشعار يبقى فيه أكشنز الرد والكتم. الكتم هنا من الكاش المحلي،
  /// لأن قايمة المحادثات مش موجودة في المحرك ده.
  Future<void> showFromPush({
    required String chatId,
    String? messageId,
    int? seq,
  }) async {
    await init();
    if (await MuteStore.isMuted(chatId)) return;

    final client = await ensureSupabaseClient();
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;

    final keys = <String>[
      if (messageId != null && messageId.isNotEmpty)
        NotifiedLog.keyForMessage(messageId),
      if (seq != null) NotifiedLog.keyFor(chatId: chatId, seq: seq),
    ];
    if (!await NotifiedLog.instance.claimAny(keys)) return;

    var title = 'رسالة جديدة';
    var text = '';
    try {
      if (messageId != null && messageId.isNotEmpty) {
        final preview =
            await SupabaseChatRepository(client: client).messagePreview(messageId);
        if (preview != null) {
          if (preview.senderName.trim().isNotEmpty) {
            title = preview.senderName.trim();
          }
          text = preview.preview;
        }
      }
    } catch (_) {
      // من غير المعاينة الإشعار لسه مفيد
    }

    await AppSettings.instance.load();
    final shown = await _show(
      chatId: chatId,
      title: title,
      text: text,
      messageId: messageId,
      seq: seq,
    );
    if (!shown) await NotifiedLog.instance.releaseAll(keys);
  }
}
