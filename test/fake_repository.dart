import 'dart:async';

import 'package:messenger/data/linked_devices_failure.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/data/message_delivery.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/avatar_update.dart';
import 'package:messenger/domain/models/business_profile.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:messenger/domain/models/linked_device.dart';
import 'package:messenger/data/saved_chat.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/domain/models/poll.dart';
import 'package:messenger/domain/models/profile_card.dart';

/// ريبو في الذاكرة للاختبارات: بيسجّل كل نداء، وبيرجّع بيانات ثابتة
/// من غير أي شبكة. الهدف إن الاختبار يشغّل الشاشات الحقيقية، مش نسخة
/// منها.
class FakeRepository implements ChatRepository {

  FakeRepository({
    List<ChatSummary>? chats,
    Map<String, List<ChatMessage>>? messages,
    this.me = const AppUser(
      id: 'me',
      username: 'abdullah',
      displayName: 'عبدالله',
      onboarded: true,
    ),
    Map<String, List<ChatMessage>>? serverMessages,
  })  : _chats = chats ?? <ChatSummary>[],
        _messages = messages ?? <String, List<ChatMessage>>{},
        _serverMessages = serverMessages;

  final AppUser me;
  final List<ChatSummary> _chats;
  final Map<String, List<ChatMessage>> _messages;

  /// «السيرفر»: رسايل أكتر من اللي اتحمّل. لو null، الريبو بيتعامل مع
  /// [_messages] كأنها السيرفر كله (السلوك القديم).
  final Map<String, List<ChatMessage>>? _serverMessages;

  List<ChatMessage> _serverFor(String chatId) {
    final source = _serverMessages?[chatId] ?? _messages[chatId] ?? const <ChatMessage>[];
    return <ChatMessage>[...source]..sort((a, b) => a.seq.compareTo(b.seq));
  }

  /// كل نداء اتسجل — الاختبار بيتأكد إن الزرار عمل حاجة فعلًا.
  final List<String> calls = <String>[];

  /// لو اتحط، القراءات الثانوية (الأعلام، النجمة، التفاعلات، المحظورين،
  /// المثبت، آخر ظهور) بتستنى لحد ما يتقفل. الاختبار بيثبت بيه إن أول فريم
  /// مابيستناهاش.
  Completer<void>? secondaryGate;

  Future<void> _gate() async {
    final Completer<void>? g = secondaryGate;
    if (g != null) await g.future;
  }

  final Set<String> starred = <String>{};
  /// أسماء محجوزة في الاختبارات.
  final Set<String> takenUsernames = <String>{};
  final Set<String> cleared = <String>{};
  final Set<String> left = <String>{};
  final Map<String, String> renamed = <String, String>{};
  final List<ChatMessage> sent = <ChatMessage>[];
  /// حالة «رقمي مربوط» اللي بترجّعها myPhoneLinked().
  bool phoneLinked = false;
  int _seq = 100;

  /// لو اتحط، فتح المحادثة بيرمي بيه (حالة «فشل التحميل» في اللقطات).
  Object? loadChatError;

  /// لو اتحط، `_load` بياخد القايمة والرايات من هنا بدل النداءين.
  BootSnapshot? bootSnapshotResult;

  /// لو اتحط، `bootSnapshot` بيستنى لحد ما يتقفل: الاختبار بيثبت بيه إن
  /// الشاشة مابتبعتش قراءات تانية قبل ما اللقطة توصل.
  Completer<void>? bootGate;

  /// لو اتحط، `bootSnapshot` بيرمي الخطأ ده بدل ما يرجّع نتيجة:
  /// الاختبار بيثبت بيه سلوك الشاشة عند مهلة أو فشل شبكة بالظبط،
  /// من غير ما يستنى مؤقتات حقيقية.
  Object? bootSnapshotError;

  @override
  Future<BootSnapshot?> bootSnapshot() async {
    calls.add('bootSnapshot');
    final Object? err = bootSnapshotError;
    if (err != null) throw err;
    final Completer<void>? g = bootGate;
    if (g != null) await g.future;
    return bootSnapshotResult;
  }

  @override
  Future<ChatMeta?> loadChatMeta(String chatId) async {
    calls.add('loadChatMeta:$chatId');
    for (final chat in _chats) {
      if (chat.id == chatId) {
        return ChatMeta(
          sendPermission: chat.sendPermission,
          disappearingSeconds: chat.disappearingSeconds,
        );
      }
    }
    return null;
  }

  @override
  /// محادثات موجودة على السيرفر ومش في القايمة المحمّلة (صفحة تانية).
  final Map<String, ChatSummary> extraChats = <String, ChatSummary>{};

  @override
  Future<ChatSummary?> loadChat(String chatId) async {
    calls.add('loadChat:$chatId');
    final err = loadChatError;
    if (err != null) throw err;
    for (final chat in _chats) {
      if (chat.id == chatId) return chat;
    }
    return extraChats[chatId];
  }

  /// خطأ بيتقذف من `loadChats` (٤٠٣ صلاحيات مثلًا).
  Object? loadChatsError;

  @override
  /// حالة «اتوصلت» مش موجودة في الفيك: بيرجّع الصفوف زي ما هي (العلامة
  /// تفضل ✓). تستات الرمادي بتحقن القيمة في `ChatSummary` مباشرة.
  @override
  Future<List<ChatSummary>> fillDeliveredSeqs(List<ChatSummary> chats) async =>
      chats;

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) async {
    calls.add('loadChats:$offset');
    final Object? err = loadChatsError;
    if (err != null) throw err;
    if (offset >= _chats.length) return <ChatSummary>[];
    final end = (offset + limit) > _chats.length ? _chats.length : offset + limit;
    return _chats.sublist(offset, end);
  }

  @override
  Future<void> setChatWallpaper({
    required String chatId,
    Map<String, dynamic>? wallpaper,
  }) async {
    wallpapers[chatId] = wallpaper;
  }

  final Map<String, Map<String, dynamic>?> wallpapers = <String, Map<String, dynamic>?>{};

  /// أعلام المحادثات زي ما السيرفر بيرجّعها. الكتم/التثبيت/الأرشفة
  /// بيكتبوا هنا، فالشاشة اللي بتقرأ الأعلام بعد الفعل بتشوف الجديد —
  /// زي السيرفر بالظبط. (قبل كده كانت بترجّع خريطة فاضية دايمًا، فأي
  /// اختبار للكتم ماكانش بيشوف الأثر.)
  final Map<String, ChatFlags> chatFlags = <String, ChatFlags>{};

  @override
  Future<Map<String, ChatFlags>> loadChatFlags() async {
    calls.add('loadChatFlags');
    await _gate();
    return Map<String, ChatFlags>.from(chatFlags);
  }

  /// الاختبار بيتحكم فيها لو حب يمتحن مسار التعافي.
  bool channelSubscribed = true;
  bool realtimeConnected = true;

  @override
  bool get isRealtimeConnected => realtimeConnected;

  @override
  Future<bool> ensureChatChannelSubscribed(String chatId) async {
    calls.add('ensureChatChannel:$chatId');
    channelSubscribed = true;
    return true;
  }

  /// إشارات «بيكتب» و«قرأ» اللي الاختبار بيبعت بيها أحداث.
  final StreamController<Map<String, dynamic>> typingController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> receiptController =
      StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> typingSignals(String chatId) =>
      typingController.stream;

  @override
  Stream<Map<String, dynamic>> readReceiptSignals(String chatId) =>
      receiptController.stream;

  /// إشارات التسليم — الاختبار بيحط فيها أرقام وبيشوف العلامة.
  final StreamController<Map<String, dynamic>> deliveryController =
      StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> deliveryReceiptSignals(String chatId) =>
      deliveryController.stream;
  /// إعدادات الرسائل المختفية اللي الاختبار بيغيّرها.
  final Map<String, int> disappearing = <String, int>{};
  final StreamController<Map<String, dynamic>> disappearingController =
      StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> disappearingSignals(String chatId) =>
      disappearingController.stream;

  @override
  Future<void> setChatDisappearing(String chatId, int seconds) async {
    calls.add('setChatDisappearing:$chatId:$seconds');
    disappearing[chatId] = seconds;
  }

  @override
  /// لو اتحط، `reportContent` بترمي — لاختبار الفشل والبلاغ المكرر.
  Object? reportFailure;

  Future<void> reportContent({
    required String kind,
    required String targetId,
    required String chatId,
    required String reason,
  }) async {
    calls.add('reportContent:$kind:$targetId:$chatId:$reason');
    final Object? failure = reportFailure;
    if (failure != null) throw failure;
  }

  @override
  Future<void> sendTypingSignal(String chatId) async {
    calls.add('sendTypingSignal:$chatId');
  }

  @override
  bool isChatChannelSubscribed(String chatId) => channelSubscribed;

  @override
  /// لو اتحط، بث الرسايل بيرمي بيه (حالة فشل التحميل في اللقطات).
  Object? watchMessagesError;

  @override
  Stream<List<ChatMessage>> watchMessages(
    String chatId, {
    int limit = 30,
    int afterSeq = 0,
    int afterRevision = 0,
  }) {
    calls.add('watchMessages');
    final err = watchMessagesError;
    if (err != null) return Stream<List<ChatMessage>>.error(err);
    lastWatchAfterSeq = afterSeq;
    lastWatchAfterRevision = afterRevision;
    // الاختبار اللي محتاج يبعت رسالة جديدة واللستة مفتوحة بيحط controller
    // هنا، ويضيف عليه اللي هو عايزه في أي وقت.
    final live = watchController;
    if (live != null) return live.stream;
    final list = _messages[chatId] ?? <ChatMessage>[];
    if (!emitOnWatch) return const Stream<List<ChatMessage>>.empty();
    return Stream<List<ChatMessage>>.value(list);
  }

  @override
  /// لو اتحط، جلب الصفحة الأولى بيرمي بيه (حالة فشل التحميل).
  Object? refreshRecentError;

  @override
  Future<List<ChatMessage>> refreshRecent({required String chatId, int count = 50}) async {
    calls.add('refreshRecent');
    final err = refreshRecentError;
    if (err != null) throw err;
    return _messages[chatId] ?? <ChatMessage>[];
  }

  /// الحسابات التجارية في الاختبارات (patch_172).
  final Map<String, BusinessProfile> businessProfiles =
      <String, BusinessProfile>{};

  @override
  Future<BusinessProfile?> businessProfile(String uid) async {
    calls.add('businessProfile:$uid');
    return businessProfiles[uid];
  }

  @override
  Future<void> saveBusinessProfile(BusinessProfile profile) async {
    calls.add('saveBusinessProfile');
    businessProfiles[profile.userId] = profile;
  }

  @override
  Future<List<ChatMessage>> systemMessages({
    required String chatId,
    int limit = 200,
  }) async {
    calls.add('systemMessages');
    final all = _serverFor(chatId)
        .where((ChatMessage m) => m.type == 'system')
        .toList(growable: false)
        .reversed
        .take(limit)
        .toList(growable: false);
    return all;
  }

  @override
  Future<List<ChatMessage>> loadAround({
    required String chatId,
    int? seq,
    String? messageId,
    int before = 25,
    int after = 15,
  }) async {
    final all = (_messages[chatId] ?? <ChatMessage>[])
        .where((m) => m.chatId == chatId)
        .toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    var anchor = seq;
    if (anchor == null && messageId != null) {
      for (final m in all) {
        if (m.id == messageId) anchor = m.seq;
      }
    }
    final at = anchor;
    if (at == null) return <ChatMessage>[];
    return all
        .where((m) => m.seq <= at + after && m.seq >= at - before)
        .toList();
  }

  /// عناصر المعرض في الاختبارات: نفس ترشيح السيرفر بالظبط (النوع + الـmime
  /// للفيديو)، وبنفس ترتيبه (seq تنازلي) وبنفس الترقيم.
  @override
  Future<GalleryPage> loadGallery({
    required String chatId,
    required GalleryKind kind,
    int offset = 0,
    int limit = 60,
    int? beforeSeq,
    int? afterSeq,
    GallerySort sort = GallerySort.newest,
  }) async {
    if (beforeSeq != null) {
      calls.add('loadGallery:${kind.name}:seq:$beforeSeq');
    } else {
      calls.add('loadGallery:${kind.name}:$offset');
    }
    final all = <ChatMessage>[
      for (final message in _messages[chatId] ?? const <ChatMessage>[])
        if (!message.isDeleted && _inGallery(kind, message)) message,
    ]..sort(switch (sort) {
        GallerySort.newest => (a, b) => b.seq.compareTo(a.seq),
        GallerySort.oldest => (a, b) => a.seq.compareTo(b.seq),
        GallerySort.largest => (a, b) =>
            b.attachmentSize.compareTo(a.attachmentSize),
      });
    if (afterSeq != null) {
      final newer = all.where((m) => m.seq > afterSeq).toList();
      return GalleryPage(
        items: newer.take(limit).toList(growable: false),
        total: all.length,
      );
    }
    if (beforeSeq != null) {
      final older = all.where((m) => m.seq < beforeSeq).toList();
      return GalleryPage(
        items: older.take(limit).toList(growable: false),
        total: all.length,
      );
    }
    return GalleryPage(
      items: all.skip(offset).take(limit).toList(growable: false),
      total: all.length,
    );
  }

  bool _inGallery(GalleryKind kind, ChatMessage message) {
    switch (kind) {
      case GalleryKind.image:
        return message.type == 'image';
      case GalleryKind.voice:
        return message.type == 'voice';
      case GalleryKind.video:
        return message.type == 'file' &&
            (message.attachmentMime ?? '').startsWith('video/');
      case GalleryKind.file:
        return message.type == 'file' &&
            !(message.attachmentMime ?? '').startsWith('video/');
      case GalleryKind.link:
        return message.type == 'text' && message.content.contains('http');
      case GalleryKind.sticker:
        return message.type == 'sticker';
    }
  }

  @override
  Future<List<ChatMessage>> loadOlder({
    required String chatId,
    required int beforeSeq,
    int limit = 50,
  }) async {
    calls.add('loadOlder');
    final older = _serverFor(chatId).where((m) => m.seq < beforeSeq).toList();
    if (older.isEmpty) return <ChatMessage>[];
    final start = older.length > limit ? older.length - limit : 0;
    return older.sublist(start);
  }

  @override
  Future<List<ChatMessage>> loadNewer({
    required String chatId,
    required int afterSeq,
    int limit = 50,
  }) async {
    calls.add('loadNewer:$afterSeq');
    final newer = _serverFor(chatId).where((m) => m.seq > afterSeq).toList();
    if (newer.isEmpty) return <ChatMessage>[];
    return newer.length > limit ? newer.sublist(0, limit) : newer;
  }

  /// لو مش null: الإرسال بيستنى الـ completer — لاختبار الإرسال المتفائل.
  Completer<void>? sendGate;

  /// الإرسال بيحفظ الصف على «السيرفر» الأول وبعدين بيستنى الـ completer.
  ///
  /// ده اللي بيحصل في الحقيقة لما الطلب يوصل ويستقر في الداتابيز والرد
  /// نفسه يضيع (سوكت ميت، مهلة، التطبيق اتقفل): الرسالة موجودة، والتطبيق
  /// لسه فاكرها «بتتبعت».
  Completer<void>? sendGateAfterServer;

  /// الصفوف اللي `fetchMessage` بيرجّعها (بتحاكي الداتابيز).
  final Map<String, ChatMessage> storedMessages = <String, ChatMessage>{};

  /// الرسالة اللي وصلت السيرفر، مفهرسة بالـ client_msg_id.
  final Map<String, ChatMessage> byClientMsgId = <String, ChatMessage>{};

  @override
  Future<ChatMessage?> fetchMessage({
    required String chatId,
    required String messageId,
  }) async {
    calls.add('fetchMessage:$messageId');
    return storedMessages[messageId];
  }

  @override
  Future<ChatMessage?> fetchByClientMsgId({
    required String chatId,
    required String clientMsgId,
  }) async {
    calls.add('fetchByClientMsgId:$clientMsgId');
    return byClientMsgId[clientMsgId];
  }

  /// لو مش null: الإرسال بيرمي الخطأ ده مرة واحدة وبعدين يتشال.
  Object? sendError;

  /// خطأ مخصص لنص معيّن (بيتشال بعد أول استخدام) — عشان اختبار إن رفض
  /// رسالة واحدة مش بيوقف باقي الطابور.
  final Map<String, Object> sendErrors = <String, Object>{};

  @override
  Future<ChatMessage?> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
    String? clientMsgId,
    String type = 'text',
    Map<String, dynamic>? metadata,
    String? replyTo,
  }) async {
    calls.add('sendMessage:$text');
    final perText = sendErrors.remove(text);
    if (perText != null) throw perText;
    final gate = sendGate;
    if (gate != null) await gate.future;
    final error = sendError;
    if (error != null) {
      sendError = null;
      throw error;
    }
    // السيرفر عنده فهرس فريد على client_msg_id: إعادة الإرسال بنفس الـid
    // بترجع الصف اللي موجود بدل ما تعمل نسخة تانية.
    if (clientMsgId != null) {
      final existing = byClientMsgId[clientMsgId];
      if (existing != null) return existing;
    }
    final message = ChatMessage(
      id: 'm${_seq + 1}',
      chatId: chatId,
      seq: ++_seq,
      senderId: senderId,
      content: text,
      type: type,
      createdAt: DateTime.now(),
      metadata: metadata,
      replyTo: replyTo,
      clientMsgId: clientMsgId,
    );
    sent.add(message);
    (_messages[chatId] ??= <ChatMessage>[]).add(message);
    if (clientMsgId != null) byClientMsgId[clientMsgId] = message;
    final afterServer = sendGateAfterServer;
    if (afterServer != null) await afterServer.future;
    return message;
  }

  /// خطأ مرة واحدة على editMessage — لمحاكاة النت اللي قطع وقت الحفظ.
  Object? editError;

  @override
  Future<void> editMessage({
    required String chatId,
    required String messageId,
    required String text,
  }) async {
    calls.add('editMessage:$messageId:$text');
    final error = editError;
    if (error != null) {
      editError = null;
      throw error;
    }
  }

  /// ساعة الريبو الوهمي: الاختبارات بتقدر تقدّمها أو تأخّرها عشان تختبر
  /// قرارات «السيرفر» من غير ما تلمس ساعة الجهاز الحقيقية.
  DateTime? serverNowOverride;
  int serverClockSyncs = 0;

  @override
  DateTime get now => serverNowOverride ?? DateTime.now();

  @override
  Future<void> syncServerClock() async {
    serverClockSyncs++;
  }

  @override
  Future<void> deleteMessage({required String chatId, required String messageId}) async {
    calls.add('deleteMessage:$messageId');
  }

  @override
  /// نتيجة `mark_chat_read` (patch_155): `-1` = الدالة مش موجودة على
  /// القاعدة، فالكود بيرجع لـ[markRead] — نفس السلوك قبل الترحيل.
  int markChatReadResult = -1;
  final List<String> markChatReadCalls = <String>[];

  @override
  Future<int> markChatRead(String chatId) async {
    markChatReadCalls.add(chatId);
    return markChatReadResult;
  }

  /// الواجهة بتقول إن `null` = المسار مش مدعوم، والـfake مش بيحاكيه —
  /// لكن `implements` مش بيورّث الجسم الافتراضي، فمن غير الدالة دي كل
  /// `_flushRead` بيرمي `NoSuchMethodError` و`markRead` عمره ما بيتنادى:
  /// كل تست بيحرس علامة القراءة كان بيعدي على مسار مكسور.
  @override
  Future<({int applied, int seq})?> markReadWithCeiling({
    required String chatId,
    required int seq,
  }) async =>
      null;

  @override
  Future<int> markRead({required String chatId, required int seq}) async {
    calls.add('markRead:$seq');
    final error = markReadError;
    if (error != null) {
      markReadError = null;
      throw error;
    }
    return seq;
  }

  /// خطأ مرة واحدة على markRead — لمحاكاة نت قطع في اللحظة الغلط.
  Object? markReadError;

  /// أعلى رقم قرأه الطرف التاني — الاختبار بيحطه عشان يشوف لون العلامة.
  int readCeiling = 0;

  /// false = القناة الحية ما بتبعتش حاجة (زي شات مفتوح من غير رسالة جديدة).
  bool emitOnWatch = true;

  /// آخر `afterSeq`/`afterRevision` اتبعتوا لـ`watchMessages` — الاختبارات
  /// بتقرأهم عشان تتأكد إن المزامنة بدأت من نقطة صح.
  int? lastWatchAfterSeq;
  int? lastWatchAfterRevision;

  /// قناة حية يدوية: لو موجودة، `watchMessages` بيرجّعها بدل اللستة
  /// الثابتة، فالاختبار يقدر يدفع رسايل جديدة وقت ما يحب.
  StreamController<List<ChatMessage>>? watchController;

  @override
  Future<int> fetchReadCeiling(String chatId) async => readCeiling;

  /// `cleared_seq` بتاعي في المحاكي (بيتغيّر في التستات).
  int clearedSeq = 0;

  @override
  Future<int> fetchClearedSeq(String chatId) async {
    calls.add('fetchClearedSeq');
    return clearedSeq;
  }

  /// `chats.seq` على «السيرفر» (صفر = مفيش رقم، الشات هي المصدر).
  int serverChatSeq = 0;

  @override
  Future<int> fetchChatSeq(String chatId) async {
    calls.add('fetchChatSeq');
    return serverChatSeq;
  }

  /// آخر رقم وصل جهاز الطرف التاني.
  int deliveredCeiling = 0;

  @override
  Future<int> markDelivered({required String chatId, required int seq}) async {
    calls.add('markDelivered:$seq');
    if (seq > deliveredCeiling) deliveredCeiling = seq;
    return seq;
  }

  @override
  Future<ReceiptCeilings> fetchCeilings(String chatId) async =>
      ReceiptCeilings(delivered: deliveredCeiling, read: readCeiling);

  @override
  Future<List<ChatMessage>> searchMessages({
    required String chatId,
    required String query,
    int limit = 50,
  }) async {
    calls.add('searchMessages:$query');
    final list = _messages[chatId] ?? <ChatMessage>[];
    return list.where((m) => m.content.contains(query)).toList();
  }

  @override
  Future<void> starMessage(String messageId) async {
    calls.add('starMessage:$messageId');
    starred.add(messageId);
  }

  @override
  Future<void> unstarMessage(String messageId) async {
    calls.add('unstarMessage:$messageId');
    starred.remove(messageId);
  }

  final Map<String, ReactionSummary> reactions = <String, ReactionSummary>{};

  /// معرّفات الرسايل اللي اتسأل عنها في كل نداء `loadReactions` — بالترتيب.
  /// الاختبار بيقراها عشان يتأكد إن نفس الرسالة ما اتسألتش مرتين في فتح واحد.
  final List<List<String>> reactionIdSets = <List<String>>[];

  @override
  Future<Map<String, ReactionSummary>> loadReactions({
    required String chatId,
    required List<String> messageIds,
  }) async {
    calls.add('loadReactions');
    reactionIdSets.add(List<String>.from(messageIds));
    await _gate();
    return Map<String, ReactionSummary>.from(reactions);
  }

  @override
  Future<String?> toggleReaction({required String messageId, required String emoji}) async {
    calls.add('toggleReaction:$messageId:$emoji');
    final current = reactions[messageId];
    final counts = Map<String, int>.from(current?.counts ?? <String, int>{});
    final reactors = <String, List<String>>{
      for (final entry in (current?.reactors ?? const <String, List<String>>{}).entries)
        entry.key: List<String>.from(entry.value),
    };

    void drop(String who) {
      final left = (counts[who] ?? 1) - 1;
      if (left <= 0) {
        counts.remove(who);
      } else {
        counts[who] = left;
      }
      reactors[who]?.remove('me');
      if (reactors[who]?.isEmpty ?? false) reactors.remove(who);
    }

    if (current?.mine == emoji) {
      drop(emoji);
      reactions[messageId] =
          ReactionSummary(counts: counts, mine: null, reactors: reactors);
      return null;
    }
    final previous = current?.mine;
    if (previous != null) drop(previous);
    counts[emoji] = (counts[emoji] ?? 0) + 1;
    reactors.putIfAbsent(emoji, () => <String>[]).add('me');
    reactions[messageId] =
        ReactionSummary(counts: counts, mine: emoji, reactors: reactors);
    return emoji;
  }

  @override
  Stream<String> watchReactionChanges(String chatId) => const Stream<String>.empty();

  // ---------- استطلاع الرأي (patch_172) ----------

  /// استطلاعات في الذاكرة: message_id → استطلاع.
  final Map<String, Poll> polls = <String, Poll>{};

  /// كل تصويت اتحصل: «poll_id|option_id» — الاختبار بيتأكد إن الزرار بعت.
  final List<String> pollVotes = <String>[];

  /// لو اتحط، createPoll بيرمي بيه (حالة فشل الإرسال في الاختبارات).
  Object? createPollError;

  @override
  Future<Map<String, Poll>> loadPolls({
    required String chatId,
    required List<String> messageIds,
  }) async {
    await _gate();
    return <String, Poll>{
      for (final String id in messageIds)
        if (polls[id] != null) id: polls[id]!,
    };
  }

  @override
  Future<CreatedPoll?> createPoll({
    required String chatId,
    required String question,
    required List<String> options,
    bool allowMultiple = false,
    bool hideVoters = false,
    DateTime? closesAt,
    String? replyTo,
    String? clientMsgId,
  }) async {
    final Object? failure = createPollError;
    if (failure != null) throw failure;
    calls.add('createPoll:$chatId');
    final int seq = ++_seq;
    final String messageId = 'poll-msg-$seq';
    final String pollId = 'poll-$seq';
    final ChatMessage message = ChatMessage(
      id: messageId,
      chatId: chatId,
      seq: seq,
      senderId: me.id,
      content: question,
      type: 'poll',
      createdAt: DateTime.now(),
      replyTo: replyTo,
      clientMsgId: clientMsgId,
      metadata: <String, dynamic>{'poll_id': pollId},
    );
    final Poll poll = Poll(
      id: pollId,
      messageId: messageId,
      chatId: chatId,
      question: question,
      allowMultiple: allowMultiple,
      hideVoters: hideVoters,
      closesAt: closesAt,
      createdBy: me.id,
      options: <PollOption>[
        for (int i = 0; i < options.length; i++)
          PollOption(
            id: '$pollId-opt-$i',
            text: options[i],
            position: i,
            votes: 0,
          ),
      ],
    );
    polls[messageId] = poll;
    _messages.putIfAbsent(chatId, () => <ChatMessage>[]).add(message);
    return CreatedPoll(message: message, poll: poll);
  }

  /// مصدر الحقيقة للتصويت في الذاكرة: option_id → مين صوّت له.
  ///
  /// التصويت بيتحسب من الخرايط دي مش من الشكل اللي الواجهة بعتته، عشان
  /// إعادة النداء بنفس الاختيارات ما تزوّدش الأرقام مرتين (زي السيرفر).
  final Map<String, Set<String>> _optionVoters = <String, Set<String>>{};

  @override
  Future<Poll?> votePoll({
    required String pollId,
    required List<String> optionIds,
  }) async {
    calls.add('votePoll:$pollId');
    MapEntry<String, Poll>? entry;
    for (final MapEntry<String, Poll> candidate in polls.entries) {
      if (candidate.value.id == pollId) {
        entry = candidate;
        break;
      }
    }
    if (entry == null) return null;
    final Poll current = entry.value;

    for (final PollOption option in current.options) {
      final Set<String> voters = _optionVoters.putIfAbsent(
        option.id,
        () => <String>{},
      );
      if (!optionIds.contains(option.id) && voters.remove(me.id)) {
        pollVotes.add('$pollId|${option.id}|remove');
      }
    }
    for (final String optionId in optionIds) {
      final Set<String> voters = _optionVoters.putIfAbsent(
        optionId,
        () => <String>{},
      );
      if (voters.add(me.id)) {
        pollVotes.add('$pollId|$optionId|add');
      }
    }

    // إجمالي المصوّتين = اتحاد المصوّتين على كل الخيارات (مش مجموع الأصوات).
    final Set<String> allVoters = <String>{};
    for (final PollOption option in current.options) {
      allVoters.addAll(_optionVoters[option.id] ?? const <String>{});
    }

    final Poll updated = Poll(
      id: current.id,
      messageId: current.messageId,
      chatId: current.chatId,
      question: current.question,
      allowMultiple: current.allowMultiple,
      hideVoters: current.hideVoters,
      totalVoters: allVoters.length,
      myOptionIds: optionIds,
      closesAt: current.closesAt,
      closed: current.closed,
      createdBy: current.createdBy,
      options: <PollOption>[
        for (final PollOption option in current.options)
          option.copyWith(
            votes: (_optionVoters[option.id] ?? const <String>{}).length,
          ),
      ],
    );
    polls[entry.key] = updated;
    return updated;
  }

  @override
  Stream<String> watchPollChanges(String chatId) => const Stream<String>.empty();

  @override
  Stream<String> watchPinnedChanges(String chatId) => const Stream<String>.empty();

  @override
  Future<List<ChatMessage>> myStarredMessages() async {
    calls.add('myStarredMessages');
    await _gate();
    final all = _messages.values.expand((e) => e);
    return all.where((m) => starred.contains(m.id)).toList();
  }

  @override
  Future<List<ChatMessage>> chatMediaMessages({
    required String chatId,
    int limit = 200,
  }) async {
    calls.add('chatMediaMessages:$chatId');
    final all = _messages[chatId] ?? <ChatMessage>[];
    final media = all.where((m) => m.type != 'text').toList()
      ..sort((a, b) => b.seq.compareTo(a.seq));
    return media.take(limit).toList();
  }

  @override
  Future<void> clearChat(String chatId) async {
    calls.add('clearChat:$chatId');
    cleared.add(chatId);
  }

  final Set<String> blocked = <String>{};

  @override
  Future<void> blockUser(String uid) async {
    blocked.add(uid);
    calls.add('blockUser:$uid');
  }

  @override
  Future<void> unblockUser(String uid) async {
    blocked.remove(uid);
    calls.add('unblockUser:$uid');
  }

  @override
  Future<List<String>> myBlockedIds() async {
    calls.add('myBlockedIds');
    return blocked.toList();
  }

  @override
  Future<List<AppUser>> blockedUsers() async {
    calls.add('blockedUsers');
    await _gate();
    return <AppUser>[
      for (final id in blocked)
        AppUser(
          id: id,
          username: id == me.id ? me.username : id,
          displayName: id == me.id ? me.displayName : 'صاحب',
          onboarded: true,
        ),
    ];
  }

  @override
  Future<int> myBlockedCount() async => blocked.length;

  @override
  Future<void> leaveChat(String chatId, {String? heir}) async {
    calls.add('leaveChat:$chatId${heir == null ? '' : ':heir=$heir'}');
    left.add(chatId);
  }

  @override
  Future<void> renameChat({required String chatId, required String title}) async {
    calls.add('renameChat:$chatId:$title');
    renamed[chatId] = title;
  }

  @override
  Future<void> setChatMute(String chatId, DateTime? until) async {
    calls.add('setChatMute:$chatId');
    final ChatFlags cur = chatFlags[chatId] ?? const ChatFlags();
    chatFlags[chatId] = ChatFlags(
      mutedUntil: until,
      pinnedAt: cur.pinnedAt,
      wallpaper: cur.wallpaper,
      archivedAt: cur.archivedAt,
    );
  }

  /// مين يقدر يبعت في المجموعة (patch_137). بيسجّل النداء وبيحدّث
  /// المحادثة في القايمة، زي السيرفر.
  /// حذف المجموعة (patch_145). false = السيرفر لسه ما اتراقّاش.
  bool canDeleteChat = true;
  Exception Function()? deleteChatFailure;

  @override
  Future<bool> chatCanDelete(String chatId) async {
    calls.add('chatCanDelete:$chatId');
    return canDeleteChat;
  }

  @override
  Future<void> deleteChat(String chatId) async {
    calls.add('deleteChat:$chatId');
    final Exception Function()? fail = deleteChatFailure;
    if (fail != null) throw fail();
    deletedChats.add(chatId);
  }

  /// المحادثات اللي اتحذفت في التيست.
  final Set<String> deletedChats = <String>{};

  /// تسليم الملكية (patch_144). false = السيرفر لسه ما اتراقّاش.
  bool canTransferOwnership = true;
  Exception Function()? transferFailure;

  @override
  Future<bool> chatCanTransferOwnership(String chatId) async {
    calls.add('chatCanTransferOwnership:$chatId');
    return canTransferOwnership;
  }

  @override
  Future<void> transferChatOwnership({
    required String chatId,
    required String uid,
  }) async {
    calls.add('transferChatOwnership:$chatId:$uid');
    final Exception Function()? fail = transferFailure;
    if (fail != null) throw fail();
  }

  /// مين يقدر يضيف أعضاء (patch_143).
  final Map<String, String> addPermission = <String, String>{};
  Exception Function()? addPermissionFailure;

  @override
  Future<void> setChatAddPermission(String chatId, String mode) async {
    calls.add('setChatAddPermission:$chatId:$mode');
    final Exception Function()? fail = addPermissionFailure;
    if (fail != null) throw fail();
    addPermission[chatId] = mode;
  }

  /// رابط الدعوة (patch_142). false = السيرفر لسه ما اتراقّاش (البند
  /// بيختفي)، والخرايط بتحاكي الأكواد الحيّة.
  bool chatInviteAvailable = true;
  final Map<String, String> inviteCodes = <String, String>{};
  final Map<String, String> inviteChats = <String, String>{};
  Exception Function()? inviteFailure;

  @override
  Future<ChatInviteState> chatInviteState(String chatId) async {
    calls.add('chatInviteState:$chatId');
    if (!chatInviteAvailable) return ChatInviteState.unavailable;
    return ChatInviteState(available: true, code: inviteCodes[chatId]);
  }

  @override
  Future<String> createChatInvite(String chatId) async {
    calls.add('createChatInvite:$chatId');
    final Exception Function()? fail = inviteFailure;
    if (fail != null) throw fail();
    final String code = inviteCodes[chatId] ?? 'code-$chatId';
    inviteCodes[chatId] = code;
    inviteChats[code] = chatId;
    return code;
  }

  @override
  Future<void> revokeChatInvite(String chatId) async {
    calls.add('revokeChatInvite:$chatId');
    final Exception Function()? fail = inviteFailure;
    if (fail != null) throw fail();
    final String? code = inviteCodes.remove(chatId);
    if (code != null) inviteChats.remove(code);
  }

  @override
  Future<String> joinChatByInvite(String code) async {
    calls.add('joinChatByInvite:$code');
    final Exception Function()? fail = inviteFailure;
    if (fail != null) throw fail();
    final String? chatId = inviteChats[code];
    if (chatId == null) {
      throw PostgrestException(message: 'invite not found', code: 'P0001');
    }
    return chatId;
  }

  @override
  Future<void> setChatSendPermission(String chatId, String mode) async {
    calls.add('setChatSendPermission:$chatId:$mode');
    final Exception Function()? fail = sendPermissionFailure;
    if (fail != null) throw fail();
    sendPermission[chatId] = mode;
  }

  /// قيمة `send_permission` اللي الريبو الوهمي بيرجّعها لكل محادثة.
  final Map<String, String> sendPermission = <String, String>{};

  /// لو اتحط، نداء الحفظ بيرمي الاستثناء ده (محاكاة السيرفر القديم).
  Exception Function()? sendPermissionFailure;

  @override
  Future<void> setChatPin(String chatId, bool pinned) async {
    calls.add('setChatPin:$chatId:$pinned');
  }

  @override
  Future<void> deleteChatForMe(String chatId) async {
    calls.add('deleteChatForMe:$chatId');
  }

  @override
  Future<void> setChatArchived(String chatId, bool archived) async {
    calls.add('setChatArchived:$chatId:$archived');
  }

  /// وصف المجموعة في الفيك — الاختبار بيحطه ويقراه.
  final Map<String, String> descriptions = <String, String>{};

  @override
  Future<String?> chatDescription(String chatId) async {
    calls.add('chatDescription:$chatId');
    return descriptions[chatId];
  }

  @override
  Future<void> setChatDescription({
    required String chatId,
    required String description,
  }) async {
    calls.add('setChatDescription:$chatId');
    if (description.trim().isEmpty) {
      descriptions.remove(chatId);
    } else {
      descriptions[chatId] = description.trim();
    }
  }


  @override
  Future<void> setChatPhoto({required String chatId, String? path}) async {
    calls.add('setChatPhoto:$chatId');
  }

  @override
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    calls.add('searchAllMessages:$query');
    final q = query.trim().toLowerCase();
    if (q.length < 2) return <MessageSearchHit>[];
    final out = <MessageSearchHit>[];
    for (final entry in _messages.entries) {
      for (final m in entry.value) {
        if (m.content.toLowerCase().contains(q)) {
          out.add(MessageSearchHit(
            messageId: m.id,
            chatId: m.chatId,
            chatTitle: '',
            senderId: m.senderId,
            senderName: '',
            snippet: m.content,
            createdAt: m.createdAt,
          ));
        }
      }
    }
    return out.take(limit).toList();
  }

  final Map<String, List<String>> pinned = <String, List<String>>{};

  @override
  Future<List<ChatMessage>> pinnedMessages(String chatId) async {
    await _gate();
    final ids = pinned[chatId] ?? <String>[];
    return <ChatMessage>[
      for (final id in ids)
        ...?_messages[chatId]?.where((m) => m.id == id),
    ];
  }

  @override
  Future<void> pinMessage({required String chatId, required String messageId}) async {
    calls.add('pinMessage:$messageId');
    (pinned[chatId] ??= <String>[]).insert(0, messageId);
  }

  @override
  Future<void> unpinMessage({required String chatId, required String messageId}) async {
    calls.add('unpinMessage:$messageId');
    pinned[chatId]?.remove(messageId);
  }

  @override
  Future<int> deleteMyMessages(List<String> messageIds) async {
    calls.add('deleteMyMessages:${messageIds.length}');
    var removed = 0;
    for (final entry in _messages.entries) {
      final before = entry.value.length;
      entry.value.removeWhere((m) => messageIds.contains(m.id));
      removed += before - entry.value.length;
    }
    return removed;
  }

  @override
  Future<MessagePreview?> messagePreview(String messageId) async {
    for (final entry in _messages.entries) {
      for (final m in entry.value) {
        if (m.id == messageId) {
          return MessagePreview(
            chatId: m.chatId,
            senderName: 'مرسل',
            preview: m.content,
          );
        }
      }
    }
    return null;
  }

  /// السيرفر بيرجّع من غير خطأ بس الحالة ما بتتغيّرش (عضو اتشال من جهاز
  /// تاني، أو الدور مبقاش من صلاحيتك). الشاشة بقت بتتحقق بعد النداء،
  /// فالـfake لازم يسلّك زي السيرفر: يغيّر الحالة فعلًا. الاختبار بيقلبها
  /// false عشان يشوف مسار «ما نفّذش» بدل «تم».
  bool memberChangesApply = true;

  void _patchMembers(
    String chatId,
    List<ChatMemberInfo> Function(List<ChatMemberInfo>) update,
  ) {
    final int i = _chats.indexWhere((ChatSummary c) => c.id == chatId);
    if (i < 0) return;
    _chats[i] = _chats[i].copyWith(members: update(_chats[i].members));
  }

  @override
  Future<void> setMemberRole({
    required String chatId,
    required String uid,
    required ChatRole role,
  }) async {
    calls.add('setMemberRole:$uid:${role.name}');
    if (!memberChangesApply) return;
    _patchMembers(
      chatId,
      (List<ChatMemberInfo> members) => members
          .map((ChatMemberInfo m) => m.userId == uid
              ? ChatMemberInfo(
                  userId: m.userId,
                  role: role,
                  username: m.username,
                  displayName: m.displayName,
                  avatarUrl: m.avatarUrl,
                  lastReadSeq: m.lastReadSeq,
                )
              : m)
          .toList(growable: false),
    );
  }

  /// بوابة اختيارية: لو اتحطت، removeMember بيستنى لحد ما تتقفل. الاختبار
  /// بيستخدمها عشان يمسك العملية وهي في الطريق.
  Completer<void>? removeGate;

  @override
  Future<void> removeMember({required String chatId, required String uid}) async {
    calls.add('removeMember:$uid');
    final gate = removeGate;
    if (gate != null) await gate.future;
    if (!memberChangesApply) return;
    _patchMembers(
      chatId,
      (List<ChatMemberInfo> members) =>
          members.where((ChatMemberInfo m) => m.userId != uid).toList(growable: false),
    );
  }

  @override
  Future<void> addMember({required String chatId, required String uid}) async {
    calls.add('addMember:$uid');
  }

  @override
  Future<AppUser?> findByUsername(String username) async {
    calls.add('findByUsername:$username');
    return const AppUser(id: 'friend', username: 'sara', displayName: 'سارة', onboarded: true);
  }

  @override
  Future<String> createDirectChat(String otherUid) async {
    calls.add('createDirectChat:$otherUid');
    return 'chat-new';
  }

  @override
  Future<String> createGroupChat(String title, List<String> memberUids) async {
    calls.add('createGroupChat:$title');
    // أعضاء ما اتحطوش في [_chats] بيسقطوا زي السيرفر (can_add_to_group).
    final String id = 'group-new';
    extraChats[id] = (ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.owner,
      seq: 0,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
            userId: me.id,
            role: ChatRole.owner,
            username: me.username,
            displayName: me.displayName),
        for (final String uid in memberUids)
          if (uid != me.id && !rejectedMemberIds.contains(uid))
            ChatMemberInfo(
                userId: uid,
                role: ChatRole.member,
                username: uid,
                displayName: uid),
      ],
    ));
    return id;
  }

  /// أعضاء السيرفر بيرفض يضيفهم (إعدادات خصوصية) — للاختبارات.
  final Set<String> rejectedMemberIds = <String>{};

  @override
  Future<String> createSavedChat() async {
    calls.add('createSavedChat');
    return 'saved-new';
  }

  @override
  Future<AppUser?> getProfile(String uid) async => me;

  @override
  Future<void> touchLastSeen() async {}

  /// آخر ظهور لكل مستخدم — الاختبار بيحطه قبل ما يفتح الشاشة.
  final Map<String, DateTime?> lastSeen = <String, DateTime?>{};

  @override
  Future<DateTime?> lastSeenOf(String chatId, String uid) async {
    calls.add('lastSeenOf:$uid');
    await _gate();
    return lastSeen[uid];
  }

  /// قنوات الحضور المزيّفة: chatId → القناة.
  final Map<String, FakePresence> presences = <String, FakePresence>{};

  @override
  ChatPresence watchPresence(String chatId) => presenceOf(chatId);

  /// قناة الحضور لمحادثة معيّنة (بتتعمل أول مرة). الاختبار بيستخدمها
  /// عشان يقول مين متصل: `repo.presenceOf('c1').emit(['friend'])`.
  FakePresence presenceOf(String chatId) =>
      presences.putIfAbsent(chatId, () => FakePresence(chatId));

  /// صور البروفايل في الريبو الوهمي: uid → مسار.
  final Map<String, String?> avatars = <String, String?>{};

  /// التغييرات اللحظية اللي الاختبار بيبعتّها.
  final StreamController<AvatarUpdate> avatarUpdates =
      StreamController<AvatarUpdate>.broadcast();

  void emitAvatar(AvatarUpdate update) => avatarUpdates.add(update);

  @override
  Future<String?> publicAvatarPath(String uid) async {
    calls.add('publicAvatarPath:$uid');
    return avatars[uid];
  }

  @override
  Future<void> updateAvatarPath(String? path) async {
    calls.add('updateAvatarPath:$path');
    avatars[me.id] = path;
  }

  @override
  Stream<AvatarUpdate> watchAvatarUpdates() => avatarUpdates.stream;

  Future<bool?> usernameAvailable(String username) async {
    calls.add('usernameAvailable:$username');
    return !takenUsernames.contains(username);
  }

  Future<String> renameUsername(String username) async {
    calls.add('renameUsername:$username');
    return username;
  }

  @override
  Future<void> updateDisplayName(String uid, String displayName) async {
    calls.add('updateDisplayName:$displayName');
    savedDisplayName = displayName;
  }

  // ---------- الخصوصية والإعدادات ----------

  /// الإعدادات المحفوظة "على السيرفر" في الاختبار.
  PrivacySettings privacy = PrivacySettings.defaults;

  /// النبذة والصور: زي profile_photos.
  final privacyContacts = <AppUser>[];
  String? savedDisplayName;
  final Map<String, String?> abouts = <String, String?>{};

  @override
  Future<PrivacySettings> loadPrivacySettings({bool forceRefresh = false}) async {
    calls.add('loadPrivacySettings');
    if (forceRefresh) calls.add('loadPrivacySettings:force');
    return privacy;
  }

  @override
  /// الحقول اللي اتبعتت في آخر حفظ للخصوصية (للتدقيق).
  final Set<String> savedPrivacyFields = <String>{};

  Future<void> savePrivacySettings(PrivacySettings settings, {Set<String>? only}) async {
    calls.add('savePrivacySettings');
    final values = settings.toMap();
    savedPrivacyFields
      ..clear()
      ..addAll(only ?? values.keys);
    if (only != null) values.removeWhere((key, _) => !only.contains(key));
    privacy = PrivacySettings.fromMap({...privacy.toMap(), ...values});
  }

  @override
  Future<void> setMyAbout(String? about) async {
    calls.add('setMyAbout:${about ?? ''}');
    abouts[me.id] = (about == null || about.trim().isEmpty) ? null : about.trim();
  }

  @override
  /// بطاقة بروفايل مخصّصة لـuid. الافتراضي تحت بيرجّع 'friend' لأي حد مش
  /// أنا — يعني يوزرنيم مش مطابق لعضو المحادثة. التست اللي بيسأل عن
  /// اليوزرنيم الحقيقي بيحطها هنا.
  final Map<String, ProfileCard> profileCards = <String, ProfileCard>{};

  @override
  Future<ProfileCard?> profileCard(String uid) async {
    calls.add('profileCard:$uid');
    final ProfileCard? override = profileCards[uid];
    if (override != null) return override;
    return ProfileCard(
      id: uid,
      username: uid == me.id ? me.username : 'friend',
      displayName: uid == me.id ? (savedDisplayName ?? me.displayName) : 'صاحب',
      about: abouts[uid],
    );
  }

  @override
  Future<List<AppUser>> loadPrivacyContacts() async => List.of(privacyContacts);

  /// لو اتحط، إضافة جهة اتصال بترمي بيه.
  Object? addContactError;

  @override
  Future<void> addPrivacyContact(String username) async {
    final err = addContactError;
    if (err != null) throw err;
    calls.add('addPrivacyContact:$username');
    privacyContacts.add(AppUser(id: username, username: username, displayName: 'سارة'));
  }

  @override
  Future<void> removePrivacyContact(String uid) async {
    calls.add('removePrivacyContact:$uid');
    privacyContacts.removeWhere((contact) => contact.id == uid);
  }

  /// العضوية زي ما السيرفر شايفها. الاختبار بيقلّبها لـfalse بعد الخروج.
  bool member = true;

  @override
  Future<bool> isMember(String chatId) async => member;

  @override
  Future<bool> isUsernameFree(String username) async => true;

  /// آخر تغيير لاسم المستخدم في الاختبار. `null` = يقدر يغيّره دلوقتي.
  DateTime? usernameChangedAtValue;

  @override
  Future<DateTime?> usernameChangedAt() async {
    calls.add('usernameChangedAt');
    return usernameChangedAtValue;
  }

  @override
  Future<void> changeUsername(String username) async {
    calls.add('changeUsername:$username');
  }

  @override
  Future<void> claimUsername({required String username, required String displayName}) async {
    calls.add('claimUsername:$username');
  }

  @override
  Future<bool> redeemInvite(String code) async {
    calls.add('redeemInvite:$code');
    return true;
  }

  @override
  Future<String> createInvite({int maxUses = 1, int expiresInDays = 14}) async {
    calls.add('createInvite');
    return 'ABCD2345';
  }

  @override
  Future<void> setMyPhoneHash(String hash) async {
    calls.add('setMyPhoneHash');
    phoneLinked = true;
  }

  @override
  Future<void> clearMyPhoneHash() async {
    calls.add('clearMyPhoneHash');
    phoneLinked = false;
  }

  @override
  Future<bool> myPhoneLinked() async {
    calls.add('myPhoneLinked');
    return phoneLinked;
  }

  @override
  Future<List<ContactMatch>> matchContacts(List<String> hashes) async {
    calls.add('matchContacts');
    return const <ContactMatch>[];
  }

  @override
  Future<void> saveDeviceToken({
    required String userId,
    required String token,
    bool supportsInlineReply = false,
    String? deviceId,
    String? deviceName,
    String? alertMode,
  }) async {
    calls.add('saveDeviceToken');
    // وضع التنبيه اللي التطبيق بعته مع التوكن (patch_215).
    lastSavedAlertMode = alertMode;
  }

  /// آخر وضع تنبيه اتسجل مع التوكن — للاختبارات.
  String? lastSavedAlertMode;

  /// أجهزة الحساب في التست — بيتحكم فيها من بره.
  List<LinkedDevice> devices = <LinkedDevice>[];

  /// لو اتحط، `listDevices()` بترمي بدل ما ترجّع قايمة — لاختبار حالة الفشل.
  LinkedDevicesUnavailable? devicesFailure;

  @override
  Future<List<LinkedDevice>> listDevices() async {
    calls.add('listDevices');
    final LinkedDevicesUnavailable? failure = devicesFailure;
    if (failure != null) throw failure;
    return devices;
  }

  @override
  Future<void> revokeDevice(String deviceId) async {
    calls.add('revokeDevice:$deviceId');
    devices = devices
        .where((LinkedDevice d) => d.deviceId != deviceId)
        .toList(growable: false);
  }

  @override
  Future<void> unregisterDeviceToken({required String token}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// قناة حضور مزيّفة للاختبارات: مفيش شبكة ومفيش قنوات حقيقية.
///
/// [emit] هي اللي بتحرّك الحالة، فالشاشة تتاختبر على أحداث حقيقية الشكل.
class FakePresence implements ChatPresence {
  FakePresence(this.chatId);

  /// إعلان حضورنا — بيتقفل لما الطرف التاني مايشوفش حضورنا.
  bool announce = true;

  @override
  void setAnnounce(bool value) => announce = value;

  final String chatId;

  final Set<String> _online = <String>{};
  final StreamController<Set<String>> _controller =
      StreamController<Set<String>>.broadcast();

  int openCalls = 0;
  int closeCalls = 0;

  @override
  Stream<Set<String>> get online => _controller.stream;

  @override
  Set<String> get onlineUserIds => Set<String>.unmodifiable(_online);

  @override
  bool isOnline(String uid) => _online.contains(uid);

  @override
  Future<void> open() async => openCalls++;

  @override
  Future<void> close() async => closeCalls++;

  /// للاختبار: بتحط المتصلين دلوقتي وتبعت الحدث للمستمعين.
  void emit(Iterable<String> ids) {
    _online
      ..clear()
      ..addAll(ids);
    if (!_controller.isClosed) {
      _controller.add(Set<String>.unmodifiable(_online));
    }
  }

  /// للاختبار: قفل الـ stream (بعد dispose الشاشة مثلًا).
  Future<void> dispose() async {
    if (!_controller.isClosed) await _controller.close();
  }
}

/// محادثة مباشرة جاهزة للاختبار.
ChatSummary directChat({
  String id = 'chat-1',
  int disappearingSeconds = 0,
  DateTime? lastMessageAt,
  // سقف الـseq اللي الشات بيعرفه: الكاش بيفلتر أي رسالة فوقه (رسالة من
  // حالة أحدث)، فأي تست بيحط رسايل محفوظة لازم يرفع السقف لنفس الـseq.
  int seq = 3,
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: seq,
      disappearingSeconds: disappearingSeconds,
      members: const [
        ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'abdullah', displayName: 'عبدالله'),
        ChatMemberInfo(userId: 'friend', role: ChatRole.member, username: 'sara', displayName: 'سارة'),
      ],
      lastMessageText: 'آخر رسالة',
      // وقت ثابت لما الاختبار يحدده: اللقطات المرجعية بتقارن البكسلات،
      // ووقت «الآن» كان بيتغيّر كل دقيقة فاللقطة بتفشل دايمًا.
      lastMessageAt: lastMessageAt ?? DateTime.now(),
    );

/// مجموعة جاهزة للاختبار.
ChatSummary groupChat({String id = 'group-1'}) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.owner,
      seq: 2,
      members: const [
        ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'abdullah', displayName: 'عبدالله'),
        ChatMemberInfo(userId: 'friend', role: ChatRole.member, username: 'sara', displayName: 'سارة'),
      ],
      lastMessageText: 'أهلاً',
      lastMessageAt: DateTime.now(),
    );

/// محادثة «الرسائل المحفوظة» (جروب بعضو واحد: أنا) — موجودة أصلاً عند
/// مستخدم عادي، فالشاشة ما بتحاولش تنشئها من جديد.
ChatSummary savedChatSummary({String id = 'saved-1'}) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: SavedChat.title,
      myRole: ChatRole.owner,
      seq: 1,
      members: const [
        ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'abdullah', displayName: 'عبدالله'),
      ],
      lastMessageText: '',
      lastMessageAt: DateTime.now(),
    );

ChatMessage message({
  required String id,
  required String chatId,
  required int seq,
  String senderId = 'friend',
  String content = 'رسالة',
  String type = 'text',
  DateTime? expiresAt,
  DateTime? createdAt,
  DateTime? deleteEveryoneUntil,
}) =>
    ChatMessage(
      id: id,
      chatId: chatId,
      seq: seq,
      senderId: senderId,
      content: content,
      type: type,
      createdAt: createdAt ?? DateTime(2026, 12, 20, 10, 30),
      expiresAt: expiresAt,
      deleteEveryoneUntil: deleteEveryoneUntil,
    );
