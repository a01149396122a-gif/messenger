import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/attachments/attachment_limits.dart';
import '../../core/attachments/attachment_size_formatter.dart';
import 'attachments/screens/attachment_preview_screen.dart';
import 'attachments/widgets/attachment_error_dialog.dart';
import 'attachments/widgets/upload_progress_bubble.dart';
import '../../data/app_time.dart';
import '../../data/auth_service.dart';
import '../calls/call_button.dart';
import '../../data/chat_repository.dart';
import '../../data/chat_wallpaper_store.dart';
import '../../data/draft_store.dart';
import '../../data/media_cache.dart';
import '../../data/models/chat_wallpaper.dart';
import '../../data/media_service.dart';
import '../../data/media_uploader.dart';
import '../../data/media_storage.dart';
import '../../data/presence_status.dart';
import '../../data/typing_service.dart';
import '../../data/upload_session_store.dart';
import '../../data/outbox.dart';
import '../../data/outbox_flusher.dart';
import '../../data/perf_log.dart';
import '../../data/sticker_store.dart';
import '../../data/sync_limits.dart';
import '../../data/video_media.dart';
import '../../data/video_service.dart';
import '../../data/voice_service.dart';
import '../../data/notification_service.dart';
import '../../data/permission_service.dart';
import '../../data/local_message_store.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../data/models/message.dart';
import '../../data/models/reply_snapshot.dart';
import '../../theme/app_theme.dart';
import '../../theme/chat_colors.dart';
import '../../theme/design_tokens.dart';
import '../permissions/permission_prompt.dart';
import 'cached_media_image.dart';
import 'chat_wallpaper_layer.dart';
import 'chat_wallpaper_sheet.dart';
import 'sticker_picker_sheet.dart';
import 'video_bubble.dart';
import 'voice_waveform.dart';
import 'chat_photo_avatar.dart';
import 'search_messages_sheet.dart';
import 'link_preview_card.dart';

/// شاشة محادثة واحدة.
///
/// العرض هنا مكتوب عندنا (مش مكتبة جاهزة) عشان الشكل يبقى بتاعنا بالكامل،
/// ويبقى RTL مظبوط من غير مفاجآت. البيانات كلها من الريبو.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.repository,
    required this.me,
    required this.chat,
    this.initialMessageId,
  });

  final ChatRepository repository;
  final AppUser me;
  final ChatSummary chat;

  /// رسالة معيّنة نفتح الشات عليها (نتيجة بحث أو إشعار قديم).
  final String? initialMessageId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final LocalMessageStore _store = LocalMessageStore();
  final Map<int, ChatMessage> _bySeq = <int, ChatMessage>{};

  /// رسايل لسه ما اتأكدتش من السيرفر — بتتعرض فوق الكل فورًا.
  ///
  /// الـ seq المحلي عالي عمدًا (2^40) عشان ما يتعارضش مع seq الحقيقي،
  /// والترتيب على الشاشة بيفضل بالـ seq.
  final List<ChatMessage> _outgoing = <ChatMessage>[];
  int _localSeqCounter = 1 << 40;

  int _localSeq() => ++_localSeqCounter;

  void _markOutgoing(String clientMsgId, MessageStatus status) {
    for (var i = 0; i < _outgoing.length; i++) {
      if (_outgoing[i].clientMsgId == clientMsgId) {
        _outgoing[i] = _outgoing[i].copyWith(localStatus: status);
        return;
      }
    }
  }
  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();

  StreamSubscription<List<ChatMessage>>? _sub;
  Timer? _catchUpTimer;

  /// فحص صحة القناة كل 5 دقايق: السوكيت ممكن يموت من غير ما يبلّغ (نص
  /// مفتوح)، وساعتها العميل فاكر إنه subscribed ومفيش رسايل بتوصل. في
  /// الحالة السليمة الفحص ده مبيعملش أي نداء شبكة.
  Timer? _healthTimer;
  Timer? _readTimer;
  bool _loadingOlder = false;
  bool _hasMore = true;
  /// آخر revision محفوظ للمحادثة — بيتقرأ من الكاش وبيتبعت للمزامنة.
  int _cachedRevision = 0;

  /// حارس تفريغ الطابور: التفريغ بيتنادى من أكتر من مكان (فتح، رجوع
  /// للتطبيق، بعد الإرسال) وكان ممكن يشتغل مرتين على نفس العناصر.
  bool _flushing = false;
  String? _error;

  /// الرسالة المردود عليها دلوقتي (لو فيه رد مفتوح).
  ChatMessage? _replyingTo;

  /// مفاتيح الفقاعات — بنستخدمها عشان نقفز للرسالة الأصلية.
  final Map<String, GlobalKey> _bubbleKeys = <String, GlobalKey>{};

  /// الرسالة اللي رحنا لها دلوقتي — بتتلوّن لحظة عشان المستخدم يشوفها.
  String? _highlightedMessageId;

  /// أول رسالة ما اتقرتش وأنا بفتح الشات — الفاصل بين المقروء والجديد.
  /// بيتحدد مرة واحدة عند الفتح ويثبت، عشان ما يتحركش تحت إيد المستخدم
  /// وهو بيقرأ.
  int? _firstUnreadSeq;

  /// رسايل وصلت وأنا مش في آخر القايمة — العدد اللي على زرار النزول.
  int _missedWhileAway = 0;

  /// أعلى seq شفناه — للعدّاد بس.
  int _maxSeenSeq = 0;

  /// هل أنا حاظر الطرف التاني في محادثة فردية.
  bool _otherBlocked = false;

  /// اللي أنا حاظرهم — بنستخدمه عشان ما نعرضش "بيكتب" من حد حاظره.
  final Set<String> _blockedIds = <String>{};

  /// الرسايل المثبتة في المحادثة (الأحدث تثبيتًا الأول).
  List<ChatMessage> _pinned = <ChatMessage>[];

  final StickerStore _stickers = StickerStore();

  /// وضع التحديد: ids الرسايل المختارة. الضغط المطول بيدخل عليه،
  /// والدوس بيضيف/يشيل، والشريط العلوي بيبقى العدد والأفعال.
  final Set<String> _selection = <String>{};

  /// الرسايل الطويلة اللي المستخدم فتحها بـ"اقرأ المزيد".
  final Set<String> _expandedMessages = <String>{};

  /// مسودة الرسالة: بتتحفظ أثناء الكتابة وبتترجع لما الشات يتفتح تاني.
  final DraftStore _drafts = DraftStore();
  Timer? _draftTimer;
  String _lastSavedDraft = '';

  /// حفظ الكاش على القرص مجمّع.
  ///
  /// قبل كده كل دفعة رسايل كانت بتكتب لحد 300 رسالة في SharedPreferences،
  /// والبلجن بيعيد كتابة ملف الإعدادات كله كل مرة. في محادثة نشطة ده كان
  /// كتابة كاملة مع كل رسالة واصلة.
  Timer? _cacheSaveTimer;
  static const Duration _cacheSaveDebounce = Duration(seconds: 2);

  /// لينكات موقّعة للمرفقات — المفتاح هو id الرسالة مش المسار.
  ///
  /// اللينك الموقّع بيموت بعد ساعة. لو خزّناه بالمفتاح الغلط، الصورة
  /// بتفضل "مكسورة" لحد ما الشات يتقفل ويتفتح. فبنخزّن وقت الانتهاء
  /// مع اللينك، وبنجدده قبل ما يموت.

  bool _sendingMedia = false;

  /// أعلى رقم قرأه الطرف التاني — علامة القراءة (✓✓ سماوي) بتتحدد بيه.
  int _readCeiling = 0;
  Timer? _tickTimer;

  /// مؤشر الكتابة: آخر إشارة وصلت من كل عضو + تنضيف القديم.
  /// فوكس ثابت لمربع الكتابة: من غيره كان بيضيع لما شريط الرد يظهر
  /// (الحقل بيتعاد بناؤه في مكان جديد).
  final FocusNode _composerFocus = FocusNode();

  late final TypingService _typing =
      TypingService(repository: widget.repository, myUserId: widget.me.id);
  final Map<String, DateTime> _typers = <String, DateTime>{};
  StreamSubscription<TypingEvent>? _typingSub;
  StreamSubscription<int>? _receiptSub;
  Timer? _typingSweep;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  /// آخر ظهور للطرف التاني في المحادثة الفردية (profiles.last_seen_at).
  /// في الجروب مش بنسأل: العنوان بيقول عدد الأعضاء.
  DateTime? _otherLastSeen;
  Timer? _presenceTimer;

  /// في الجروب: لما عضو يقرأ بنسأل السيرفر عن أقل رقم على طول، بدل ما
  /// نستنى الدورة الجاية (20 ثانية).
  Timer? _receiptRefresh;

  /// الملف اللي بيترفع دلوقتي. الفقاعة بتظهر فورًا عند تأكيد الإرسال
  /// والنسبة بتتحرك مع الرفع الحقيقي، بدل ما الشاشة تقف من غير أي إشارة.
  _PendingUpload? _pendingUpload;
  DateTime _lastUploadPaint = DateTime.fromMillisecondsSinceEpoch(0);

  /// علم إلغاء الرفع الجاري: زر الإلغاء في الفقاعة بيقلبه، والرفع بيقف
  /// عند أول قطعة تالية.
  UploadCancelToken? _uploadCancel;

  /// جلسة الرفع المحفوظة على الجهاز (لو التطبيق اتقفل في نص رفع).
  final UploadSessionStore _uploadSessions = UploadSessionStore();

  /// إشارة الكتابة بتتبعت كل 3 ثواني بالكتير، ومبتختفيش قبل 4 ثواني،
  /// عشان ما نغرقش القناة بإشارة مع كل حرف.
  static const Duration _typingThrottle = Duration(seconds: 3);
  static const Duration _typingLifetime = Duration(seconds: 6);

  /// تسجيل رسالة صوتية: الحالة والمؤقت اللي بيعرض الثواني.
  bool _recording = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  bool _sendingVoice = false;

  /// كتم/تثبيت المحادثة دي.
  ChatFlags _flags = const ChatFlags();

  /// خلفية المحادثة (اختيار شخصي) — بتتحمّل محليًا أول حاجة.
  late final ChatWallpaperStore _wallpapers =
      ChatWallpaperStore(repository: widget.repository);
  ChatWallpaper _wallpaper = const ChatWallpaper.inherit();

  /// اسم المجموعة بعد التعديل — عشان العنوان يتغير من غير ما نرجع للقائمة.
  String? _titleOverride;

  /// مسار صورة المجموعة بعد التعديل، أو null لو مفيش.
  String? _photoOverride;

  /// الرسايل المحفوظة (ids) — بنحمّلها مرة وبنحدّثها محليًا.
  Set<String> _starred = <String>{};

  /// ردود الفعل: message_id → (إمبوجي → عدد + إمبوجي بتاعي).
  Map<String, ReactionSummary> _reactions = <String, ReactionSummary>{};

  /// الرسايل اللي سألنا عن ردود فعلها خلاص — عشان ما نكرّرش نفس
  /// الاستعلام مع كل رسالة جديدة بتوصل.
  final Set<String> _reactionsLoaded = <String>{};
  StreamSubscription<String>? _reactionSub;
  Timer? _reactionRefresh;

  /// الإمبوجيهات المتاحة للرد السريع.
  static const List<String> _reactionEmojis = <String>['❤️', '👍', '😂', '😮', '😢', '🙏'];
  bool _photoChanged = false;

  /// رسايل المحادثة دي المستنية النت.
  int _outboxCount = 0;

  /// رسايل السيرفر رفضها نهائيًا: بتظهر في شريط فوق مربع الكتابة بزر
  /// "حاول تاني" بدل ما تفضل تعيد بصمت.
  int _outboxFailed = 0;
  String? _playingVoiceUrl;

  /// شغل الفيديو الجاري (ضغط) — التسمية والنسبة اللي بتتعرض فوق الكومبوزر.
  String? _videoJobLabel;
  double? _videoJobProgress;

  /// هل احنا في آخر المحادثة؟ (القائمة معكوسة: 0 = الأحدث)
  bool _atBottom = true;

  /// أقصى عدد رسائل بنحتفظ بيها في الذاكرة للشات المفتوح.
  static const int _maxHeld = kMaxHeldMessages;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    // المحادثة المفتوحة مش بنبعت إشعارات عنها
    NotificationService.instance.setActiveChat(widget.chat.id);
    if (widget.chat.unreadCount > 0 && widget.chat.myLastReadSeq > 0) {
      _firstUnreadSeq = widget.chat.myLastReadSeq + 1;
    }
    unawaited(_restoreDraft());
    unawaited(_loadBlocked());
    unawaited(_loadPinned());
    _boot();
    unawaited(_loadFlags());
    unawaited(_loadWallpaper());
    unawaited(_loadStarred());
    _reactionSub = widget.repository.watchReactionChanges(widget.chat.id).listen((_) {
      _reactionRefresh?.cancel();
      _reactionRefresh = Timer(const Duration(milliseconds: 400), () {
        unawaited(_loadReactions());
      });
    });
    unawaited(_flushOutbox());
    unawaited(_resumePendingUpload());
    // علامة القراءة بتتأخر عن الرسالة (الطرف التاني بيفتح الشات بعدها)،
    // فبنعيد السؤال كل شوية بسيط بدل ما نستنى حدث مش موجود.
    // 60 ثانية: علامة القراءة في الفردي بتوصل لحظيًا من حدث القراءة،
    // والسؤال ده شبكة أمان للجروب ولو الحدث ضاع.
    _tickTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(_refreshReadCeiling());
    });
    _typingSub = _typing.watch(widget.chat.id).listen((event) {
      if (!mounted) return;
      setState(() => _typers[event.userId] = event.at);
    });
    _receiptSub = _typing.receipts.listen((seq) {
      // في الجروب الإشارة دي بتيجي من عضو واحد، والقاعدة إن العلامة
      // بتتحول بس لما أقل رقم بين الباقيين يعدّي الرسالة — فبنطلب من
      // السيرفر يحسب الأقل على طول (سؤال واحد صغير) بدل ما نستنى الدورة.
      if (widget.chat.isGroup) {
        _receiptRefresh?.cancel();
        _receiptRefresh = Timer(const Duration(seconds: 1), () {
          unawaited(_refreshReadCeiling());
        });
        return;
      }
      if (!mounted || seq <= _readCeiling) return;
      setState(() => _readCeiling = seq);
    });
    // آخر ظهور مش بيوصل كحدث، فبنعيد السؤال كل 30 ثانية طول ما الشات
    // مفتوح. سؤال عمود واحد من صف واحد — أرخص من قناة حضور.
    if (!widget.chat.isGroup) {
      unawaited(_refreshPresence());
      _presenceTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        unawaited(_refreshPresence());
      });
    }
    _typingSweep = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_typers.isEmpty || !mounted) return;
      final cutoff = DateTime.now().subtract(_typingLifetime);
      final stale = _typers.entries
          .where((e) => e.value.isBefore(cutoff))
          .map((e) => e.key)
          .toList();
      if (stale.isEmpty) return;
      setState(() {
        for (final uid in stale) {
          _typers.remove(uid);
        }
      });
    });
  }

  /// الحفظ بيتم بعد ثانيتين من آخر تغيير، أو فورًا لما الشات يتقفل
  /// أو التطبيق يروح للخلفية.
  void _scheduleCacheSave() {
    _cacheSaveTimer?.cancel();
    _cacheSaveTimer = Timer(_cacheSaveDebounce, () {
      _cacheSaveTimer = null;
      unawaited(_store.save(widget.chat.id, _visible()));
    });
  }

  Future<void> _flushCacheSave() async {
    final timer = _cacheSaveTimer;
    if (timer == null) return;
    timer.cancel();
    _cacheSaveTimer = null;
    await _store.save(widget.chat.id, _visible());
  }

  /// تبديل المحادثة على نفس الشاشة (بيحصل على الويب): مسودة المحادثة
  /// القديمة بتتحفظ، والحقل بيتفضّى، ومسودة الجديدة بتتحمّل — بدل ما النص
  /// يتسرّب بين المحادثات.
  @override
  void didUpdateWidget(ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chat.id == widget.chat.id) return;
    final previous = _input.text;
    if (previous.trim() != _lastSavedDraft.trim()) {
      unawaited(_drafts.save(oldWidget.chat.id, previous));
    }
    _draftTimer?.cancel();
    _lastSavedDraft = '';
    _input.value = TextEditingValue.empty;
    setState(() {
      _replyingTo = null;
      _bySeq.clear();
      _hiddenIds.clear();
      _typers.clear();
      _firstUnreadSeq = null;
    });
    NotificationService.instance.setActiveChat(widget.chat.id);
    unawaited(_restoreDraft());
    _boot();
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    unawaited(_flushCacheSave());
    // بنحفظ المسودة فورًا عند الخروج بدل ما نستنى المؤقت.
    final draft = _input.text;
    if (draft.trim() != _lastSavedDraft.trim()) {
      unawaited(_drafts.save(widget.chat.id, draft));
    }
    NotificationService.instance.setActiveChat(null);
    WidgetsBinding.instance.removeObserver(this);
    _catchUpTimer?.cancel();
    _readTimer?.cancel();
    _tickTimer?.cancel();
    _composerFocus.dispose();
    _typingSweep?.cancel();
    _healthTimer?.cancel();
    _presenceTimer?.cancel();
    _receiptRefresh?.cancel();
    _recTimer?.cancel();
    unawaited(VoiceService.instance.cancel());
    // قفل الشات = مشغل الفيديو يقف ويتشال من الذاكرة.
    VideoPlayback.instance.stopAll();
    unawaited(_typingSub?.cancel());
    unawaited(_receiptSub?.cancel());
    unawaited(_reactionSub?.cancel());
    _reactionRefresh?.cancel();
    unawaited(_typing.dispose());
    _sub?.cancel();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  // قناة الـ realtime بتتقفل واحنا في الخلفية، وبتتفتح تاني لما نرجع
  // (وبتجيب أي رسايل فاتت مع الفتح).
  /// رجوع للتطبيق: بنسحب أي رسالة بعد آخر seq عندنا. FCM مش مصدر
  /// وحيد — إشعار ممكن يضيع أو يتأخر، والرسالة نفسها لازم توصل.
  Future<void> _syncAfterResume() async {
    try {
      final newer = await widget.repository.loadNewer(
        chatId: widget.chat.id,
        afterSeq: _latestSeq,
        limit: 100,
      );
      if (!mounted || newer.isEmpty) return;
      setState(() {
        for (final m in newer) {
          _bySeq[m.seq] = m;
        }
      });
    } catch (_) {
      // مش حرج: الإشارة الحية أو الفتح الجاي هيجيبها
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _listen();
      unawaited(_refreshPresence());
      unawaited(_flushOutbox());
      // مش بنعتمد على FCM لوحده: بنسحب أي رسالة بعد آخر seq عندنا.
      unawaited(_syncAfterResume());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      unawaited(_flushRead());
      unawaited(_flushCacheSave());
      _stopListening();
      // الفيديو مش بيتشغل واحنا في الخلفية: الصوت بيكمل والجهاز مش شايف
      // حاجة، والمستخدم فاكر إن الفيديو وقف.
      VideoPlayback.instance.stopAll();
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final atBottom = _scroll.position.pixels <= 40;
    if (atBottom != _atBottom && mounted) {
      setState(() {
        _atBottom = atBottom;
        if (atBottom) _missedWhileAway = 0;
      });
      // نزل لتحت = شاف الرسايل = تتسجل مقروءة.
      if (atBottom) _scheduleRead();
    }
    // القائمة معكوسة: آخر الشاشة = أقدم الرسايل
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _loadOlder();
    }
  }

  Future<void> _boot() async {
    final bootStarted = DateTime.now();
    // اللي خبّاه المستخدم لنفسه بيتشال من العرض (الفلترة على العميل).
    unawaited(widget.repository.hiddenMessageIds(widget.chat.id).then((ids) {
      if (!mounted || ids.isEmpty) return;
      setState(() => _hiddenIds.addAll(ids));
    }));
    unawaited(_refreshReadCeiling());
    // 1) الكاش المحلي الأول عشان الشاشة تفتح فورًا
    _cachedRevision = await _store.loadRevision(widget.chat.id);
    final cached = await _store.load(widget.chat.id);
    if (!mounted) return;
    if (cached.isNotEmpty) {
      setState(() {
        for (final m in cached) {
          _bySeq[m.seq] = m;
        }
      });
    }

    // مفيش _catchUp هنا: watchMessages بقى بياخد afterSeq من الكاش
    // وبيكمّل من آخر رسالة عنده، فمفيش فجوة أصلًا.
    _listen();
    // اللي ظاهر على الشاشة بيتسجل مقروء أول ما يترسم — مش لما توصل
    // رسالة جديدة بس. من غير كده شات فيه رسايل غير مقروءة كان بيفضل
    // غير مقروء لحد ما الطرف التاني يبعت تاني.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_atBottom) return;
      _scheduleRead();
    });
    unawaited(_loadReactions());
    unawaited(PerfLog.record(
      'chat_open',
      DateTime.now().difference(bootStarted).inMilliseconds,
    ));
    final target = widget.initialMessageId;
    if (target != null) unawaited(_jumpToSeq(messageId: target));
  }

  void _listen() {
    if (_sub != null) return;
    // التحديثات الحية للمحادثة دي بس (broadcast)، وبنبدأ من آخر seq عندنا
    // في الكاش بدل "آخر 30" — عشان ما تبقاش فجوة بين الكاش والداتابيز
    final cachedMax =
        _bySeq.isEmpty ? 0 : _bySeq.keys.reduce((a, b) => a > b ? a : b);
    _sub = widget.repository
        .watchMessages(
          widget.chat.id,
          afterSeq: cachedMax,
          afterRevision: _cachedRevision,
        )
        .listen(
      (incoming) {
        if (!mounted) return;
        setState(() {
          // عدّاد "وصل جديد وأنا مش تحت": بنعدّ اللي فوق آخر seq شفناه،
          // عشان إعادة نفس الرسالة (تحديث) ما تتعدش مرتين.
          if (!_atBottom) {
            for (final m in incoming) {
              if (m.senderId != widget.me.id && m.seq > _maxSeenSeq) {
                _missedWhileAway++;
              }
            }
          }
          for (final m in incoming) {
            _bySeq[m.seq] = m;
            if (m.seq > _maxSeenSeq) _maxSeenSeq = m.seq;
          }
          // الرسالة رجعت من السيرفر: نشيل نسختها المؤقتة
          final acked = incoming
              .map((m) => m.clientMsgId)
              .whereType<String>()
              .toSet();
          if (acked.isNotEmpty) {
            _outgoing.removeWhere((m) => acked.contains(m.clientMsgId));
          }
          _trimHeld();
          _error = null;
        });
        _scheduleCacheSave();
        _loadReactionsSoon();
        // بنحفظ أعلى revision وصلناه: من غيره كل فتح للشات بيعيد تنزيل
        // تاريخ المحادثة من revision = 0 (باندويدث مجاني بيتحرق).
        var maxRev = _cachedRevision;
        for (final m in incoming) {
          if (m.revision > maxRev) maxRev = m.revision;
        }
        if (maxRev > _cachedRevision) {
          _cachedRevision = maxRev;
          unawaited(_store.saveRevision(widget.chat.id, maxRev));
        }
        // بنعلّم مقروء بس لو الرسايل ظاهرة على الشاشة فعلاً.
        if (_atBottom) _scheduleRead();
      },
      onError: (Object e) {
        if (!mounted) return;
        if (e is ChatAccessRevoked) {
          _handleRemoved();
          return;
        }
        setState(() => _error = AuthService.arabicError(e));
      },
    );
    _startCatchUp();
    _startChannelHealthCheck();
  }

  /// شبكة الأمان الأخيرة: كل 5 دقايق نتأكد إن القناة subscribed فعلًا
  /// وإن السوكيت متصل. لو لأ: بنعيد الاشتراك، والاشتراك الجديد بيسحب
  /// اللي فات، وبننادي التعافي كمان احتياطي.
  void _startChannelHealthCheck() {
    _healthTimer?.cancel();
    _healthTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      unawaited(_checkChannelHealth());
    });
  }

  Future<void> _checkChannelHealth() async {
    final id = widget.chat.id;
    if (widget.repository.isChatChannelSubscribed(id) &&
        widget.repository.isRealtimeConnected) {
      return;
    }
    final ok = await widget.repository.ensureChatChannelSubscribed(id);
    if (!mounted) return;
    if (!ok) {
      // إعادة الاشتراك فشلت (نت واقف مثلًا). سؤال التعافي الدوري شغال
      // أصلًا في الحالة دي، فمش محتاجين نعمل حاجة.
      return;
    }
    await _catchUp();
  }

  // شبكة الأمان: لو قناة الـ realtime ماتت (نت فصل ورجع، السيرفر قطع الاتصال)
  // مفيش إشارة بتيجي، فبنسأل الداتابيز لو فيه جديد — **بس** والقناة مش
  // subscribed. القناة الشغالة بتبعت كل جديد فورًا، والسؤال الدوري معاها
  // كان بيضيف استعلام فاضي كل 30 ثانية لكل شات مفتوح.
  void _startCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (widget.repository.isChatChannelSubscribed(widget.chat.id)) return;
        unawaited(_catchUp());
      },
    );
  }

  void _stopCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = null;
    _healthTimer?.cancel();
    _healthTimer = null;
  }

  /// بتجيب أي رسالة أحدث من آخر seq عندنا، لحد 5 صفحات في المرة.
  Future<void> _catchUp() async {
    if (_bySeq.isEmpty) return;
    for (var page = 0; page < 5; page++) {
      final newest = _bySeq.keys.reduce((a, b) => a > b ? a : b);
      List<ChatMessage> rows;
      try {
        rows = await widget.repository.loadNewer(
          chatId: widget.chat.id,
          afterSeq: newest,
        );
      } catch (_) {
        return; // نت أو صلاحيات — نحاول في الدورة الجاية
      }
      if (!mounted || rows.isEmpty) return;
      setState(() {
        for (final m in rows) {
          _bySeq[m.seq] = m;
        }
        _trimHeld();
        _error = null;
      });
      if (rows.length < 50) return;
    }
  }

  /// أحدث seq في الشات.
  int get _latestSeq => _bySeq.isEmpty ? 0 : _bySeq.keys.reduce((a, b) => a > b ? a : b);

  /// بنبلّغ السيرفر إننا قرأنا لحد آخر رسالة. مجمّعة (debounce) عشان
  /// ما نعملش تحديث لكل رسالة بتوصل.
  void _scheduleRead() {
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(_flushRead());
    });
  }

  Future<void> _flushRead() async {
    _readTimer?.cancel();
    _readTimer = null;
    final seq = _latestSeq;
    if (seq <= 0 || seq <= _lastReadSent) return;
    _lastReadSent = seq;
    try {
      await widget.repository.markRead(chatId: widget.chat.id, seq: seq);
    } catch (_) {
      // نت أو صلاحيات — نحاول تاني في المرة الجاية
      _lastReadSent = 0;
    }
  }

  int _lastReadSent = 0;

  /// بنبعت إشارة "بيكتب" مش أكتر من مرة كل 3 ثواني.
  void _signalTyping() {
    if (!widget.chat.canWrite) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) < _typingThrottle) return;
    _lastTypingSent = now;
    unawaited(_typing.send());
  }

  /// اللي بيكتب دلوقتي — أسماء جاهزة للعرض.
  List<String> get _typingNames {
    final cutoff = DateTime.now().subtract(_typingLifetime);
    return _typers.entries
        .where((e) => e.value.isAfter(cutoff) && !_blockedIds.contains(e.key))
        .map((e) {
          final name = widget.chat.nameOf(e.key);
          return name.isEmpty ? 'حد' : name;
        })
        .toList();
  }

  /// بيحاول يبعت أي رسالة مستنية في المحادثة دي.
  ///
  /// بنقف عند أول فشل بدل ما نلف على الباقي: لو النت لسه قاطع، كل
  /// محاولة هتاخد وقت من غير فايدة.
  Future<void> _flushOutbox() async {
    if (_flushing) return;
    _flushing = true;
    try {
      await _flushOutboxInner();
    } finally {
      _flushing = false;
    }
  }

  /// بتحوّل عناصر الطابور اللي ملفها ضاع لرسايل فاشلة ظاهرة.
  ///
  /// العنصر بيفضل في الطابور لحد ما المستخدم يشيله بنفسه، لأن السقوط
  /// الصامت معناه إنه فاكر إن الصورة اتبعتت وهي ضاعت.
  Future<void> _showLostFiles() async {
    final pending = await Outbox.instance.forChat(widget.chat.id);
    if (!mounted) return;
    // حالتين بيوقفوا الطابور للأبد: الملف ضاع من الجهاز، أو الملف أكبر من
    // الحد المسموح. الاتنين لازم يبانوا للمستخدم برسالة، مش يسيبوه فاكر
    // إن الرسالة اتبعتت.
    final lost = pending
        .where((e) => e.lostFile || e.tooLarge || e.permanentError != null)
        .toList();
    if (lost.isEmpty) return;
    setState(() {
      for (final item in lost) {
        final id = 'lost-${item.clientMsgId}';
        if (_outgoing.any((m) => m.id == id)) continue;
        final videoTooLarge =
            MediaService.limitFor(mime: item.metadata?['mime'] as String?) ==
                MediaService.maxVideoBytes;
        _outgoing.add(ChatMessage(
          id: id,
          chatId: widget.chat.id,
          seq: _localSeq(),
          senderId: widget.me.id,
          content: item.permanentError ??
              (item.tooLarge
                  ? (videoTooLarge
                      ? 'الفيديو أكبر من الحد (50 ميجا) — مش هينفع يتبعت.'
                      : 'الملف أكبر من الحد (10 ميجا) — مش هينفع يتبعت.')
                  : 'الملف ده ضاع من الجهاز قبل ما يتبعت. ابعته تاني.'),
          createdAt: item.createdAt,
          clientMsgId: item.clientMsgId,
          localStatus: MessageStatus.failed,
        ));
      }
    });
  }

  Future<void> _flushOutboxInner() async {
    final pending = await Outbox.instance.forChat(widget.chat.id);
    if (!mounted) return;
    setState(() {
      _outboxCount = pending.where((e) => !e.failed).length;
      _outboxFailed = pending.where((e) => e.failed).length;
    });
    await _showLostFiles();
    if (pending.isEmpty) return;

    await OutboxFlusher.flush(
      repository: widget.repository,
      uid: widget.me.id,
      chatId: widget.chat.id,
    );
    // اللي اتبعت بقى رسالة عادية: بنجيب أحدث نسخة من السيرفر.
    try {
      final refreshed = await widget.repository.loadNewer(
        chatId: widget.chat.id,
        afterSeq: _latestSeq,
        limit: 50,
      );
      if (mounted && refreshed.isNotEmpty) {
        setState(() {
          for (final m in refreshed) {
            _bySeq[m.seq] = m;
          }
        });
      }
    } catch (_) {
      // مش حرج: الإشارة الحية هتجيبها
    }
    final remaining = await Outbox.instance.forChat(widget.chat.id);
    if (!mounted) return;
    final acked = _bySeq.values.map((m) => m.clientMsgId).whereType<String>().toSet();
    setState(() {
      _outboxCount = remaining.length;
      // اللي اتبعت فعلاً ووصل السيرفر: نشيل نسخته المؤقتة
      _outgoing.removeWhere((m) => acked.contains(m.clientMsgId));
    });
  }

  /// بحث في رسايل المحادثة. النتيجة اللي تدوس عليها بتفتح مكانها في الشات،
  /// ولو مش محمّلة بنضيفها للذاكرة عشان تتعرض في مكانها الصح.
  Future<void> _openSearch() async {
    final picked = await showModalBottomSheet<ChatMessage>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SearchMessagesSheet(
        repository: widget.repository,
        chatId: widget.chat.id,
      ),
    );
    if (picked == null || !mounted) return;

    setState(() => _bySeq[picked.seq] = picked);
    _scrollToBubble(picked.id);
  }

  /// بيفتح النافذة حوالين رسالة مش محمّلة، وبعدين بيروح لها.
  ///
  /// من غيرها: نتيجة بحث أو إشعار أو رد على رسالة قديمة كان بيقول
  /// "اسحب لفوق" — وده مش حل.
  Future<void> _jumpToSeq({int? seq, String? messageId}) async {
    if (seq != null && _bySeq.containsKey(seq)) {
      _scrollToBubble(_bySeq[seq]!.id);
      return;
    }
    if (seq == null && messageId != null) {
      for (final m in _bySeq.values) {
        if (m.id == messageId) {
          _scrollToBubble(m.id);
          return;
        }
      }
    }
    try {
      final window = await widget.repository.loadAround(
        chatId: widget.chat.id,
        seq: seq,
        messageId: messageId,
      );
      if (!mounted) return;
      if (window.isEmpty) {
        _toast('الرسالة مش موجودة — يمكن اتحذفت');
        return;
      }
      setState(() {
        for (final m in window) {
          _bySeq[m.seq] = m;
        }
        _hasMore = true;
      });
      final target = (seq != null ? _bySeq[seq] : null) ??
          window.firstWhere(
        (m) => messageId == null || m.id == messageId,
        orElse: () => window.first,
      );
      _scrollToBubble(target.id);
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// سكرول لرسالة معروضة. الفقاعة ممكن تكون لسه ما اتبنتش، فبنحاول
  /// تاني بعد فريم بدل ما نقول "مش موجودة".
  void _scrollToBubble(String messageId, {int attempt = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _bubbleKeys[messageId]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: Tokens.medium, alignment: 0.35);
        setState(() => _highlightedMessageId = messageId);
        Future<void>.delayed(const Duration(milliseconds: 1400), () {
          if (mounted && _highlightedMessageId == messageId) {
            setState(() => _highlightedMessageId = null);
          }
        });
      } else if (attempt < 3) {
        _scrollToBubble(messageId, attempt: attempt + 1);
      }
    });
  }

  /// ردود الفعل للرسايل المعروضة دلوقتي.
  ///
  /// [onlyMissing] بيستخدم لما توصل رسالة جديدة: بنسأل عن الرسايل الجديدة
  /// بس وبنضيف النتيجة على اللي عندنا، بدل ما نعيد سؤال الشاشة كلها مع كل
  /// رسالة.
  Future<void> _loadReactions({bool onlyMissing = false}) async {
    final ids = _visible()
        .map((m) => m.id)
        .where((id) => !onlyMissing || !_reactionsLoaded.contains(id))
        .toList();
    if (ids.isEmpty) return;
    try {
      final map = await widget.repository.loadReactions(
        chatId: widget.chat.id,
        messageIds: ids,
      );
      if (!mounted) return;
      setState(() {
        _reactions = onlyMissing
            ? <String, ReactionSummary>{..._reactions, ...map}
            : map;
        _reactionsLoaded.addAll(ids);
      });
    } catch (_) {
      // الترحيل لسه ما اتطبقش — الشات شغال من غير ردود
    }
  }

  /// ردود الفعل للرسايل اللي لسه ما سألناش عنها.
  ///
  /// أول فتح للمحادثة بيجيب الرسايل بعد [_boot]، فلازم نعيد السؤال لما
  /// تظهر رسايل جديدة — وإلا الشيبس مش بتظهر غير لما تبعت رسالة.
  void _loadReactionsSoon() {
    if (_visible().every((m) => _reactionsLoaded.contains(m.id))) return;
    _reactionRefresh?.cancel();
    _reactionRefresh = Timer(const Duration(milliseconds: 300), () {
      final missing = _visible().any((m) => !_reactionsLoaded.contains(m.id));
      if (missing) unawaited(_loadReactions(onlyMissing: true));
    });
  }

  Future<void> _react(ChatMessage message, String emoji) async {
    try {
      await widget.repository.toggleReaction(messageId: message.id, emoji: emoji);
      await _loadReactions();
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _loadStarred() async {
    try {
      final starred = await widget.repository.myStarredMessages();
      if (!mounted) return;
      setState(() => _starred = starred.map((m) => m.id).toSet());
    } catch (_) {
      // الترحيل لسه ما اتطبقش — النجمة مش هتظهر، والباقي شغال
    }
  }

  Future<void> _toggleStar(ChatMessage message) async {
    final on = _starred.contains(message.id);
    try {
      if (on) {
        await widget.repository.unstarMessage(message.id);
      } else {
        await widget.repository.starMessage(message.id);
      }
      if (!mounted) return;
      setState(() {
        if (on) {
          _starred.remove(message.id);
        } else {
          _starred.add(message.id);
        }
      });
      _toast(on ? 'اتشالت من المحفوظات' : 'اتحفظت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// مسح المحادثة عندي: بنمسح من عندي بس، وبنعلّم آخر رقم كمقروء عشان
  /// شارة غير المقروء تختفي (الرقم في السيرفر مش بيتغير بالمسح).
  Future<void> _clearChat() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تمسح المحادثة؟'),
        content: const Text('الرسايل هتختفي من عندك انت بس. الطرف التاني هيفضل شايفها.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('امسح'),
          ),
        ],
      ),
    );
    if (sure != true) return;

    try {
      final seq = _latestSeq > 0 ? _latestSeq : widget.chat.seq;
      await widget.repository.clearChat(widget.chat.id);
      if (seq > 0) {
        try {
          await widget.repository.markRead(chatId: widget.chat.id, seq: seq);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(_bySeq.clear);
      _toast('اتمسحت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _loadFlags() async {
    try {
      final flags = await widget.repository.loadChatFlags();
      if (!mounted) return;
      final mine = flags[widget.chat.id] ?? const ChatFlags();
      setState(() => _flags = mine);
      // الخلفية بتيجي مع نفس النداء — لو الجهاز لسه معندهوش حاجة، ناخدها.
      if (mine.wallpaper != null) {
        await _wallpapers.syncFromServer(<String, ChatWallpaper>{
          widget.chat.id: ChatWallpaper.fromJson(mine.wallpaper),
        });
        if (mounted) await _loadWallpaper();
      }
    } catch (_) {
      // الترحيل لسه ما اتطبقش — القائمة بتفضل شغالة من غيره
    }
  }

  /// تغيير اسم المجموعة — للأدمن والمالك بس (القاعدة في الداتابيز).
  Future<void> _renameGroup() async {
    final current = _titleOverride ?? widget.chat.titleFor(widget.me.id);
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اسم المجموعة'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'الاسم'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || name == current) return;

    try {
      await widget.repository.renameChat(chatId: widget.chat.id, title: name);
      if (!mounted) return;
      setState(() => _titleOverride = name);
      _toast('اتغير');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// خروج من المجموعة. المالك الوحيد مش يقدر يخرج — الداتابيز بترفض
  /// وبنقول السبب من غير ما نحاول.
  Future<void> _leaveGroup() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تخرج من المجموعة؟'),
        content: const Text('هتخرج ومش هيوصلك رسايل منها تاني. تقدر ترجع لو حد ضافك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('اخرج'),
          ),
        ],
      ),
    );
    if (sure != true) return;

    try {
      await widget.repository.leaveChat(widget.chat.id);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// صورة المجموعة: بتترفع على نفس الباكت ونفس المسار
  /// chat-media/<chat_id>/<uid>/<file> اللي الصور بتترفع عليه،
  /// والمسار بس هو اللي بيتحفظ على المحادثة.
  Future<void> _changeGroupPhoto() async {
    final permission = await askForPermission(context, AppPermission.photos);
    if (!mounted) return;
    if (permission == PermissionOutcome.denied ||
        permission == PermissionOutcome.blocked) {
      _toast('محتاج إذن الصور عشان تختار صورة للمجموعة');
      return;
    }
    final picked = await MediaService.instance.pickImage();
    if (picked == null || !mounted) return;
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: picked,
      );
      await widget.repository.setChatPhoto(chatId: widget.chat.id, path: path);
      if (!mounted) return;
      setState(() {
        _photoOverride = path;
        _photoChanged = true;
      });
      _toast('اتغيرت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _chatMenu(String action) async {
    try {
      switch (action) {
        case 'mute8':
          await widget.repository.setChatMute(
            widget.chat.id,
            DateTime.now().add(const Duration(hours: 8)),
          );
        case 'mute7':
          await widget.repository.setChatMute(
            widget.chat.id,
            DateTime.now().add(const Duration(days: 7)),
          );
        case 'unmute':
          await widget.repository.setChatMute(widget.chat.id, null);
        case 'pin':
          await widget.repository.setChatPin(widget.chat.id, !_flags.pinned);
        case 'rename':
          await _renameGroup();
          return;
        case 'leave':
          await _leaveGroup();
          return;
        case 'photo':
          await _changeGroupPhoto();
          return;
        case 'wallpaper':
          await _openWallpaperSheet();
          return;
        case 'block':
          await _toggleBlock();
          return;
        case 'archive':
          await widget.repository.setChatArchived(widget.chat.id, true);
          if (!mounted) return;
          _toast('اتأرشف');
          Navigator.of(context).maybePop();
          return;
        case 'clear':
          await _clearChat();
          return;
      }
      await _loadFlags();
      if (mounted) _toast('تم');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _loadPinned() async {
    try {
      final pinned = await widget.repository.pinnedMessages(widget.chat.id);
      if (!mounted) return;
      setState(() => _pinned = pinned);
    } catch (_) {
      // patch_033 لسه ما اتطبقش: الشات شغال من غير مثبت
    }
  }

  /// مين يقدر يثبت: أي عضو في الفردية، وأدمن/مالك في المجموعة.
  bool get _canPin => !widget.chat.isGroup || widget.chat.isAdmin;

  /// نسخ الرسايل النصية المختارة.
  Future<void> _copySelection() async {
    final texts = _visible()
        .where((m) => _selection.contains(m.id) && m.content.trim().isNotEmpty)
        .map((m) => m.content)
        .toList();
    if (texts.isEmpty) {
      _toast('مفيش نص في المختار');
      return;
    }
    await Clipboard.setData(ClipboardData(text: texts.join('\n')));
    if (mounted) {
      setState(() => _selection.clear());
      _toast('اتنسخ');
    }
  }

  Future<void> _starSelection() async {
    final ids = List<String>.from(_selection);
    var failed = 0;
    for (final id in ids) {
      try {
        await widget.repository.starMessage(id);
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    setState(() => _selection.clear());
    _toast(failed == 0 ? 'اتحفظوا' : 'اتحفظ $ids.length - $failed فشلوا');
  }

  /// حذف جماعي عندي أنا بس — نداء واحد للسيرفر.
  Future<void> _deleteSelection() async {
    final ids = List<String>.from(_selection);
    if (ids.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('حذف ${ids.length} رسالة؟'),
        content: const Text(
          'هتتشال من عندك انت بس. الطرف التاني هيفضل شايفها.',
          style: Tokens.body,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.repository.deleteMyMessages(ids);
      if (!mounted) return;
      setState(() {
        _hiddenIds.addAll(ids);
        for (final m in _visible()) {
          if (ids.contains(m.id)) _bySeq.remove(m.seq);
        }
        _selection.clear();
      });
      _toast('اتشالوا');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _togglePin(ChatMessage message) async {
    final already = _pinned.any((m) => m.id == message.id);
    try {
      if (already) {
        await widget.repository.unpinMessage(
          chatId: widget.chat.id,
          messageId: message.id,
        );
      } else {
        await widget.repository.pinMessage(
          chatId: widget.chat.id,
          messageId: message.id,
        );
      }
      await _loadPinned();
      if (mounted) _toast(already ? 'اتشال التثبيت' : 'اتثبتت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// شريط المثبت فوق الرسايل: العدد وأحدث رسالة، والدوس بيروح لها.
  Widget _pinnedBar() {
    if (_pinned.isEmpty) return const SizedBox.shrink();
    final newest = _pinned.first;
    final label = newest.isImage
        ? 'صورة'
        : newest.isVideo
            ? 'فيديو'
            : newest.isFile
                ? (newest.attachmentName ?? 'ملف')
                : newest.isVoice
                    ? 'رسالة صوتية'
                    : newest.content;
    final c = AppChatColors.of(context);
    return Material(
      color: c.inputBarBg,
      child: InkWell(
        onTap: () => _jumpToSeq(seq: newest.seq, messageId: newest.id),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: Tokens.s16,
            vertical: Tokens.s8,
          ),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.barDivider)),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.push_pin_outlined, size: 16, color: c.inputIcon),
              const SizedBox(width: Tokens.s8),
              Expanded(
                child: Text(
                  label.isEmpty ? 'رسالة مثبتة' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: c.incomingText),
                ),
              ),
              if (_pinned.length > 1)
                Text(
                  '${_pinned.length} مثبتة',
                  style: Tokens.caption.copyWith(color: Tokens.textSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadBlocked() async {
    try {
      final ids = await widget.repository.myBlockedIds();
      if (!mounted) return;
      setState(() {
        _blockedIds
          ..clear()
          ..addAll(ids);
        final other = _otherMemberId;
        _otherBlocked = other != null && _blockedIds.contains(other);
      });
    } catch (_) {
      // الجدول مش موجود أو النت واقف: الشات شغال عادي
    }
  }

  String? get _otherMemberId {
    if (widget.chat.isGroup) return null;
    for (final id in widget.chat.memberIds) {
      if (id != widget.me.id) return id;
    }
    return null;
  }

  Future<void> _toggleBlock() async {
    final other = _otherMemberId;
    if (other == null) return;
    final blocking = !_otherBlocked;
    final name = widget.chat.nameOf(other);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(blocking ? 'حظر $name؟' : 'إلغاء حظر $name؟'),
        content: Text(
          blocking
              ? 'مش هيقدر يبعتلك رسايل، والمحادثة دي هتختفي من القايمة. تقدر ترجع في أي وقت من الإعدادات.'
              : 'هتقدر تتكلموا تاني والمحادثة هترجع للقايمة.',
          style: Tokens.body,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(blocking ? 'احظر' : 'إلغاء الحظر'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      if (blocking) {
        await widget.repository.blockUser(other);
        if (!mounted) return;
        setState(() {
          _blockedIds.add(other);
          _otherBlocked = true;
        });
        _toast('اتحظر — المحادثة هتختفي من القايمة');
        Navigator.of(context).maybePop();
      } else {
        await widget.repository.unblockUser(other);
        if (!mounted) return;
        setState(() {
          _blockedIds.remove(other);
          _otherBlocked = false;
        });
        _toast('اتفك الحظر');
      }
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _restoreDraft() async {
    // شريط الرد حالة لحظية: مش بيتحفظ ومش بيرجع بعد إعادة التحميل.
    if (_replyingTo != null && mounted) setState(() => _replyingTo = null);
    final draft = await _drafts.load(widget.chat.id);
    if (!mounted || draft.isEmpty || _input.text.isNotEmpty) return;
    _lastSavedDraft = draft;
    _input.text = draft;
    _input.selection = TextSelection.collapsed(offset: draft.length);
  }

  /// بنحفظ المسودة بعد ما المستخدم يسكت شوية، مش مع كل حرف.
  void _saveDraftSoon() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 500), () {
      final text = _input.text;
      if (text == _lastSavedDraft) return;
      _lastSavedDraft = text;
      unawaited(_drafts.save(widget.chat.id, text));
    });
  }

  Future<void> _loadWallpaper() async {
    final wallpaper = await _wallpapers.get(widget.chat.id);
    if (!mounted) return;
    if (wallpaper.kind != _wallpaper.kind ||
        wallpaper.colorA != _wallpaper.colorA ||
        wallpaper.sha256 != _wallpaper.sha256 ||
        wallpaper.dim != _wallpaper.dim) {
      setState(() => _wallpaper = wallpaper);
    }
  }

  Future<void> _openWallpaperSheet() async {
    final result = await showModalBottomSheet<ChatWallpaper>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ChatWallpaperSheet(
        initial: _wallpaper,
        store: _wallpapers,
      ),
    );
    if (result == null) return;
    setState(() => _wallpaper = result);
    await _wallpapers.set(widget.chat.id, result);
  }

  Future<void> _refreshReadCeiling() async {
    try {
      final value = await widget.repository.fetchReadCeiling(widget.chat.id);
      if (mounted && value != _readCeiling) {
        setState(() => _readCeiling = value);
      }
    } catch (_) {
      // نت أو صلاحيات — نحاول في الدورة الجاية
    }
  }

  Future<void> _stopListening() async {
    _stopCatchUp();
    final current = _sub;
    _sub = null;
    await current?.cancel();
  }

  /// بنحتفظ بأحدث [_maxHeld] رسالة بس، عشان جلسة طويلة ما تكلّفش ذاكرة.
  void _trimHeld() {
    if (_bySeq.length <= _maxHeld) return;
    final keys = _bySeq.keys.toList()..sort();
    final drop = keys.length - _maxHeld;
    for (var i = 0; i < drop; i++) {
      _bySeq.remove(keys[i]);
    }
  }

  void _handleRemoved() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتشلت من المجموعة دي.')),
    );
    Navigator.of(context).maybePop();
  }

  /// رسايل خبّاها المستخدم لنفسه (message_hides) — بتتشال من القايمة.
  final Set<String> _hiddenIds = <String>{};

  List<ChatMessage> _visible() {
    final list = _bySeq.values
        .where((m) => !m.isDeleted && !_hiddenIds.contains(m.id))
        .toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return list;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || !_hasMore || _bySeq.isEmpty) return;
    _loadingOlder = true;
    try {
      final oldestSeq = _bySeq.keys.reduce((a, b) => a < b ? a : b);
      final older = await widget.repository.loadOlder(
        chatId: widget.chat.id,
        beforeSeq: oldestSeq,
      );
      if (!mounted) return;
      setState(() {
        if (older.isEmpty) _hasMore = false;
        for (final m in older) {
          _bySeq[m.seq] = m;
        }
        _trimHeld();
      });
    } catch (_) {
      // نتجاهل: هيحاول تاني لما يوصل لفوق
    } finally {
      _loadingOlder = false;
    }
  }

  /// لمحة الأصل اللي بتتحفظ مع الرد نفسه.
  ///
  /// الاقتباس بيرسم من الأصل لو موجود عند القارئ. لو الأصل خرج من
  /// الرسايل المحمّلة (رد على رسالة قديمة) اللمحة دي هي اللي بتتعرض.
  Map<String, dynamic>? _replyMetadata(String? replyTo) {
    final target = _replyingTo;
    if (replyTo == null || target == null || target.id != replyTo) return null;
    final snapshot = ReplySnapshot.of(
      target,
      widget.chat.nameOf(target.senderId),
    );
    return <String, dynamic>{replySnapshotKey: snapshot.toJson()};
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;

    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }

    final replyTo = _replyingTo?.id;
    final replyMeta = _replyMetadata(replyTo);
    final clientId = newClientMessageId();

    // 1) تظهر على الشاشة في نفس اللحظة، من غير ما نستنى السيرفر.
    final optimistic = ChatMessage(
      id: 'local-$clientId',
      chatId: widget.chat.id,
      seq: _localSeq(),
      senderId: widget.me.id,
      content: text,
      createdAt: DateTime.now(),
      replyTo: replyTo,
      metadata: replyMeta,
      clientMsgId: clientId,
      localStatus: MessageStatus.sending,
    );
    setState(() {
      _outgoing.insert(0, optimistic);
      // تفريغ الحقل + عصر جديد: شجرة الوصول كانت بتفضل شايلة النص القديم
      // بعد الإرسال.
      _input.value = TextEditingValue.empty;
      _replyingTo = null;
    });
    _composerFocus.requestFocus();
    _lastSavedDraft = '';
    unawaited(_drafts.clear(widget.chat.id));
    if (_scroll.hasClients) _scroll.jumpTo(0);

    try {
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: text,
        clientMsgId: clientId,
        metadata: replyMeta,
        replyTo: replyTo,
      );
      if (!mounted) return;
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        if (sent != null) _bySeq[sent.seq] = sent;
      });
      if (sent != null) {
        unawaited(PerfLog.record(
          'send_ack',
          DateTime.now().difference(optimistic.createdAt).inMilliseconds,
        ));
        unawaited(_refreshReadCeiling());
        unawaited(_loadReactions());
      }
    } catch (e) {
      if (!mounted) return;
      if (_isOfflineError(e)) {
        // مفيش نت: بتدخل الطابور وبتتبعت لوحدها. الحالة بتفضل "بتتبعت"
        // مش "فشلت" — الفشل معناه إن حد لازم يتصرف، وهنا مفيش.
        final queued = await Outbox.instance.enqueue(OutboxItem(
          clientMsgId: clientId,
          chatId: widget.chat.id,
          text: text,
          createdAt: optimistic.createdAt,
          replyTo: replyTo,
        ));
        if (!mounted) return;
        if (!queued) {
          // الطابور مليان: منقولش "هتتبعت" وهي مش محفوظة أصلًا.
          setState(() => _markOutgoing(clientId, MessageStatus.failed));
          _toast('الطابور مليان — امسح شوية رسايل مستنية وجرّب تاني');
          return;
        }
        setState(() => _outboxCount = _outboxCount + 1);
        _toast('مفيش نت — الرسالة هتتبعت لوحدها لما يرجع');
        return;
      }
      // خطأ حقيقي (صلاحيات، محادثة اتشالت): الرسالة بتفضل ظاهرة بزر
      // إعادة محاولة بدل ما تختفي.
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(AuthService.arabicError(e));
    }
  }

  /// إعادة محاولة رسالة فشلت — بنفس الـ client_msg_id عشان ما تتكررش.
  Future<void> _retryOutgoing(ChatMessage message) async {
    final clientId = message.clientMsgId;
    if (clientId == null) return;
    if (message.id.startsWith('lost-')) {
      // مفيش ملف نبعته: الدوس معناه "شيلها من قدامي".
      unawaited(Outbox.instance.remove(clientId).catchError((Object _) {}));
      setState(() => _outgoing.removeWhere((m) => m.id == message.id));
      return;
    }
    setState(() => _markOutgoing(clientId, MessageStatus.sending));
    // الطابور على القرص ممكن يكون مش متاح — ده مش سبب يمنع إعادة
    // المحاولة، فبنشيله في الخلفية من غير ما نستناه.
    unawaited(Outbox.instance.remove(clientId).catchError((Object _) {}));

    try {
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: message.content,
        clientMsgId: clientId,
        type: message.type,
        metadata: message.metadata,
        replyTo: message.replyTo,
      );
      if (!mounted) return;
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        if (sent != null) _bySeq[sent.seq] = sent;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(AuthService.arabicError(e));
    }
  }

  /// هل الخطأ معناه "مفيش نت" (يستحق الطابور)، ولا خلل حقيقي لازم يظهر؟
  ///
  /// قبل كده أي استثناء مش من Postgrest كان بيتحول لـ"مفيش نت" ويدخل
  /// الطابور — يعني خطأ في الكود (TypeError مثلًا) كان بيتبلع ويتبعت تاني
  /// للأبد، وساعة ما الداتابيز ترفض مؤقتًا (timeout, deadlock) كان بيفضل
  /// عالق في الواجهة بدل ما يتحفظ.
  bool _isOfflineError(Object e) {
    if (e is SocketException || e is TimeoutException || e is HttpException) {
      return true;
    }
    if (e is PostgrestException) {
      const transient = <String>{
        '08000', '08003', '08006', // اتصال
        '40001', '40P01', // deadlock / serialization
        '57014', // استعلام اتلغى
        '53300', '57P01', // الموارد / السيرفر قفل
      };
      return transient.contains(e.code);
    }
    final text = e.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('clientexception') ||
        text.contains('failed host lookup') ||
        text.contains('connection closed') ||
        text.contains('connection refused') ||
        text.contains('timed out');
  }

  Future<void> _editMessage(ChatMessage message) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _EditMessageDialog(initialText: message.content),
    );

    if (result == null || result.isEmpty || result == message.content) return;
    try {
      await widget.repository.editMessage(
        chatId: widget.chat.id,
        messageId: message.id,
        text: result,
      );
      // نحدّث الشاشة فورًا بدل ما نستنى إشارة الـ realtime
      if (mounted) {
        setState(() {
          _bySeq[message.seq] = message.copyWith(
            content: result,
            editedAt: DateTime.now(),
          );
        });
      }
    } on PostgrestException catch (e) {
      // أخطاء الداتابيز بتتقال زي ما هي — أشهرها إن الرسالة اتحذفت
      // وانت مش واصل، والتعديل ساعتها مستحيل ينجح.
      _toast(AuthService.arabicError(e));
    } catch (_) {
      // النت قطع: التعديل بيتحفظ في الطابور وبيتحاول تاني بدل ما يضيع
      final queued = await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: 'edit-${message.id}-${DateTime.now().millisecondsSinceEpoch}',
        chatId: widget.chat.id,
        text: result,
        createdAt: DateTime.now(),
        kind: 'edit',
        messageId: message.id,
      ));
      if (!mounted) return;
      if (!queued) {
        _toast('الطابور مليان — التعديل ما اتحفظش، جرّب تاني');
        return;
      }
      setState(() {
        _bySeq[message.seq] = message.copyWith(
          content: result,
          editedAt: DateTime.now(),
        );
        _outboxCount = _outboxCount + 1;
      });
      _toast('مفيش نت — التعديل هيتحفظ ويتبعت لما يرجع');
    }
  }

  /// تحويل رسالة نصية لمحادثة تانية.
  ///
  /// النص بس هو اللي بيتحول. الصور والصوت مش بتتحول لأن الملف متخزن
  /// في مسار تابع للمحادثة الأصلية، ونقل ملكية ملف لمحادثة تانية قرار
  /// تاني مش حابب أعمله من غير ما نتكلم فيه.
  Future<void> _forwardMessage(ChatMessage message) async {
    List<ChatSummary> chats;
    try {
      chats = await widget.repository.loadChats();
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
      return;
    }
    chats = chats.where((c) => c.id != widget.chat.id).toList();
    if (!mounted) return;
    if (chats.isEmpty) {
      _toast('مفيش محادثة تانية تحوّلها');
      return;
    }

    final target = await showDialog<ChatSummary>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حوّلها لمين؟'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: chats.length,
            itemBuilder: (_, index) {
              final chat = chats[index];
              return ListTile(
                title: Text(chat.titleFor(widget.me.id), style: Tokens.body),
                subtitle: Text(
                  chat.lastMessageText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tokens.caption,
                ),
                onTap: () => Navigator.of(dialogContext).pop(chat),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
    if (target == null) return;

    try {
      await widget.repository.sendMessage(
        chatId: target.id,
        senderId: widget.me.id,
        text: message.content,
      );
      if (mounted) _toast('اتحوّلت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _deleteMessage(ChatMessage message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الرسالة؟'),
        content: const Text('هتتشال من عند الكل.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repository.deleteMessage(
        chatId: widget.chat.id,
        messageId: message.id,
      );
      if (!mounted) return;
      setState(() => _bySeq.remove(message.seq));
    } catch (e) {
      _toast(AuthService.arabicError(e));
    }
  }

  /// شريط الإيموجي السريع — أول حاجة في قائمة الدوس المطول.
  ///
  /// التفاعل هو أكتر حاجة بتتعمل على رسالة، فمكانه فوق: دوسة مطولة +
  /// دوسة واحدة، من غير سحب القائمة ولا تدوير.
  Widget _quickReactionBar(ChatMessage message, BuildContext sheetContext) {
    final mine = _reactions[message.id]?.mine;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Tokens.s8,
        vertical: Tokens.s6,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Tokens.borderSubtle)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: _reactionEmojis.map((emoji) {
          final selected = mine == emoji;
          return InkWell(
            onTap: () {
              Navigator.of(sheetContext).pop();
              unawaited(_react(message, emoji));
            },
            customBorder: const CircleBorder(),
            child: Container(
              padding: const EdgeInsets.all(Tokens.s8),
              decoration: BoxDecoration(
                color: selected ? Tokens.accentCyanSoft : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Text(emoji, style: const TextStyle(fontSize: 24)),
            ),
          );
        }).toList(),
      ),
    );
  }

  /// مين عمل التفاعل — بيتفتح بالدوس المطول على شريط التفاعل تحت
  /// الفقاعة. الدوس العادي بيسيب/يحط تفاعلي زي ما هو.
  void _showReactors(ChatMessage message, String emoji) {
    final summary = _reactions[message.id];
    if (summary == null || summary.counts.isEmpty) return;

    final ordered = summary.counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: Tokens.s8),
              for (final entry in ordered)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Tokens.s16,
                    vertical: Tokens.s8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(entry.key, style: const TextStyle(fontSize: 20)),
                          const SizedBox(width: Tokens.s8),
                          Text('${entry.value}', style: Tokens.label),
                          if (summary.mine == entry.key) ...[
                            const SizedBox(width: Tokens.s6),
                            const Text('(انت)', style: Tokens.caption),
                          ],
                        ],
                      ),
                      const SizedBox(height: Tokens.s4),
                      for (final uid in summary.reactorsFor(entry.key))
                        Padding(
                          padding: const EdgeInsets.only(top: Tokens.s2),
                          child: Text(
                            uid == widget.me.id ? 'انت' : widget.chat.nameOf(uid),
                            style: Tokens.body,
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: Tokens.s8),
            ],
          ),
        ),
      ),
    );
  }

  void _openMessageMenu(ChatMessage message) {
    final mine = message.senderId == widget.me.id;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        // القائمة بقت أطول بعد ردود الفعل — لازم تتسحب، وإلا بتفيض
        // على الشاشات الصغيرة أو لما حجم الخط يكبر.
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!message.isDeleted) _quickReactionBar(message, sheetContext),
            ListTile(
              leading: const Icon(Icons.checklist_rounded),
              title: const Text('تحديد رسايل'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                setState(() {
                  _selection.clear();
                  _selection.add(message.id);
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.reply_outlined),
              title: const Text('رد على الرسالة'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                setState(() => _replyingTo = message);
              },
            ),
            if (!message.isDeleted && _canPin)
              ListTile(
                leading: Icon(
                  _pinned.any((m) => m.id == message.id)
                      ? Icons.push_pin
                      : Icons.push_pin_outlined,
                ),
                title: Text(
                  _pinned.any((m) => m.id == message.id)
                      ? 'شيل التثبيت'
                      : 'ثبّت الرسالة',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_togglePin(message));
                },
              ),
            if (!message.isDeleted && message.content.trim().isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_all_outlined),
                title: const Text('انسخ النص'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await Clipboard.setData(ClipboardData(text: message.content));
                  _toast('اتنسخ');
                },
              ),
            if (!message.isDeleted)
              ListTile(
                leading: Icon(
                  _starred.contains(message.id) ? Icons.star : Icons.star_border,
                ),
                title: Text(
                  _starred.contains(message.id) ? 'شيلها من المحفوظات' : 'احفظ الرسالة',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _toggleStar(message);
                },
              ),
            if (!message.isDeleted && message.content.trim().isNotEmpty)
              ListTile(
                leading: const Icon(Icons.forward_outlined),
                title: const Text('حوّلها لمحادثة تانية'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _forwardMessage(message);
                },
              ),
            if (mine)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('تعديل'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _editMessage(message);
                },
              ),
            if (mine || widget.chat.isAdmin)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: const Text('حذف'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _deleteMessage(message);
              },
            ),
          ],
        ),
        ),
      ),
    );
  }

  Future<void> _memberAction(
    String action,
    ChatMemberInfo member, {
    required List<ChatMemberInfo> members,
    required VoidCallback refresh,
  }) async {
    if (action == 'remove') {
      final sure = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('تشيل ${member.displayName.isEmpty ? member.username : member.displayName}؟'),
          content: const Text('هيخرج من المجموعة ومش هيشوف الرسايل الجديدة.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('لا'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('شيله'),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }

    try {
      if (action == 'remove') {
        await widget.repository.removeMember(chatId: widget.chat.id, uid: member.userId);
        members.removeWhere((m) => m.userId == member.userId);
      } else {
        final role = roleFromString(action);
        await widget.repository.setMemberRole(
          chatId: widget.chat.id,
          uid: member.userId,
          role: role,
        );
        final index = members.indexWhere((m) => m.userId == member.userId);
        if (index >= 0) {
          members[index] = ChatMemberInfo(
            userId: member.userId,
            role: role,
            username: member.username,
            displayName: member.displayName,
            lastReadSeq: member.lastReadSeq,
          );
        }
      }
      refresh();
      _toast('تم');
    } catch (e) {
      _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _addMember(List<ChatMemberInfo> members, VoidCallback refresh) async {
    final controller = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('أضف عضو'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixText: '@'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim().toLowerCase()),
            child: const Text('ضيف'),
          ),
        ],
      ),
    );
    if (username == null || username.isEmpty) return;

    try {
      final user = await widget.repository.findByUsername(username);
      if (user == null) {
        _toast('مفيش حد بالاسم ده');
        return;
      }
      if (members.any((m) => m.userId == user.id)) {
        _toast('العضو ده موجود بالفعل');
        return;
      }
      await widget.repository.addMember(chatId: widget.chat.id, uid: user.id);
      members.add(ChatMemberInfo(
        userId: user.id,
        role: ChatRole.member,
        username: user.username,
        displayName: user.displayName,
      ));
      refresh();
      _toast('اتضاف');
    } catch (e) {
      _toast(AuthService.arabicError(e));
    }
  }

  void _showMembers() {
    final members = List<ChatMemberInfo>.from(widget.chat.members);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final refresh = () => setSheetState(() {});
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Tokens.s20,
                      Tokens.s16,
                      Tokens.s20,
                      Tokens.s8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'الأعضاء (${members.length})',
                            style: Tokens.screenTitle,
                          ),
                        ),
                        if (widget.chat.isAdmin)
                          TextButton.icon(
                            onPressed: () => _addMember(members, refresh),
                            icon: const Icon(Icons.person_add_alt_1, size: 18),
                            label: const Text('أضف'),
                          ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: members.length,
                      itemBuilder: (_, index) {
                        final m = members[index];
                        // المالك مش بيتشال ولا بيتنزّل — القاعدة في الداتابيز
                        // بترفض، فمنعرضهاش من الأصل.
                        final canManage = widget.chat.isAdmin &&
                            m.userId != widget.me.id &&
                            m.role != ChatRole.owner;
                        final isMe = m.userId == widget.me.id;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Tokens.accentCyanSoft,
                            child: Text(
                              m.displayName.isEmpty ? '?' : m.displayName.substring(0, 1),
                              style: const TextStyle(color: Tokens.accentCyan),
                            ),
                          ),
                          title: Text(
                            m.displayName.isEmpty ? m.username : m.displayName,
                            style: Tokens.bodyStrong,
                          ),
                          subtitle: Text(
                            '@${m.username} · ${roleToArabic(m.role)}${isMe ? ' · انت' : ''}',
                            style: Tokens.caption,
                          ),
                          trailing: canManage
                              ? PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert, color: Tokens.textSecondary),
                                  onSelected: (value) => _memberAction(
                                    value,
                                    m,
                                    members: members,
                                    refresh: refresh,
                                  ),
                                  itemBuilder: (_) => [
                                    if (m.role != ChatRole.admin)
                                      const PopupMenuItem<String>(
                                        value: 'admin',
                                        child: Text('خليه أدمن'),
                                      ),
                                    if (m.role != ChatRole.member)
                                      const PopupMenuItem<String>(
                                        value: 'member',
                                        child: Text('خليه عضو'),
                                      ),
                                    if (m.role != ChatRole.reader)
                                      const PopupMenuItem<String>(
                                        value: 'reader',
                                        child: Text('خليه قارئ (يقرأ بس)'),
                                      ),
                                    const PopupMenuItem<String>(
                                      value: 'remove',
                                      child: Text('شيله من المجموعة'),
                                    ),
                                  ],
                                )
                              : null,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: Tokens.s8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _humanSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes بايت';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} ك.ب';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }

  ChatMessage? _byId(String id) {
    for (final m in _bySeq.values) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// لينك قراءة **جديد** كل مرة: صلاحيته 15 دقيقة بس، وأي لينك متخزّن
  /// بيرجع 403 بعدها (والمتصفح بيقولها Failed to fetch). فمفيش كاش هنا.
  Future<String?> _urlFor(ChatMessage message) async {
    final path = message.attachmentPath;
    if (path == null) return null;
    return MediaService.instance.signedUrl(path);
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _toast('مش قادر أفتح الملف');
      }
    } catch (_) {
      _toast('مش قادر أفتح الملف');
    }
  }

  /// كارت الاقتباس: عمود أخضر مستقيم بعرض 3.5 بكامل الارتفاع على اليمين،
  /// مقصوص بـ ClipRRect عشان مايلفّش حول الزوايا، والاسم فوق والنص سطر
  /// واحد بيتقصّر بـ «…».
  Widget _replyQuote(ChatMessage message) {
    final c = AppChatColors.of(context);
    final mine = message.senderId == widget.me.id;
    final original = _byId(message.replyTo ?? '');
    // الأصل مش محمّل (رد على رسالة قديمة) — بنستخدم اللمحة اللي اتحفظت
    // مع الرد وقت الإرسال.
    final snapshot = original == null
        ? ReplySnapshot.fromMetadata(message.metadata)
        : null;

    final String name;
    final String text;
    if (original != null) {
      name = widget.chat.nameOf(original.senderId);
      text = ReplySnapshot.previewOf(original);
    } else if (snapshot != null) {
      name = snapshot.senderName.isEmpty ? 'رسالة' : snapshot.senderName;
      text = snapshot.preview.isEmpty ? 'رسالة' : snapshot.preview;
    } else {
      name = 'رسالة';
      text = 'رسالة مش موجودة';
    }

    // قيد العرض: الكارت بيتقاس على المحتوى، وبحد أقصى 75% من الشاشة
    // (وبسقف 520dp على الشاشات الكبيرة).
    final quoteMaxWidth = (MediaQuery.sizeOf(context).width * 0.75)
        .clamp(120.0, 520.0)
        .toDouble();

    return GestureDetector(
      onTap: () {
        final ctx = _bubbleKeys[message.replyTo]?.currentContext;
        if (ctx == null) {
          unawaited(_jumpToSeq(messageId: message.replyTo));
          return;
        }
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 250),
          alignment: 0.3,
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: quoteMaxWidth),
          child: IntrinsicWidth(
            child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ColoredBox(
            color: mine ? c.quoteOutBg : c.quoteInBg,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // أول عنصر في RTL = أقصى اليمين، فالشريط ثابت هناك
                  // وبيمتد بكامل ارتفاع الكارت.
                  SizedBox(
                    width: 3,
                    child: ColoredBox(
                      color: mine ? c.quoteOutBar : c.quoteInBar,
                    ),
                  ),
                  // Flexible مش Expanded: الكارت بيتقاس على المحتوى بدل ما
                  // ياخد عرض الفقاعة كله.
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: ChatTypography.quoteSenderSize,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: mine ? c.quoteOutSender : c.quoteInSender,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: ChatTypography.quoteBodySize,
                              height: 1.3,
                              color: mine ? c.quoteOutBody : c.quoteInBody,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
            ),
          ),
        ),
      ),
    );
  }

  /// مرفق اتشال من التخزين  /// مرفق اتشال من التخزين: بديل هادي بدل صورة مكسورة أو حلقة تحميل
  /// بتلف للأبد.
  Widget _expiredMedia(String label, IconData icon) {
    return Container(
      width: 220,
      padding: const EdgeInsets.symmetric(
        horizontal: Tokens.s12,
        vertical: Tokens.s12,
      ),
      decoration: BoxDecoration(
        color: Tokens.surface3,
        borderRadius: BorderRadius.circular(Tokens.rCard),
        border: Border.all(color: Tokens.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 18, color: Tokens.textSecondary),
          const SizedBox(width: Tokens.s8),
          Flexible(
            child: Text(
              label,
              style: Tokens.caption.copyWith(color: Tokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _imageBubble(ChatMessage message) {
    if (message.mediaExpired) {
      return _expiredMedia(
        'الصورة دي اتشالت لتوفير المساحة — الرسالة لسه موجودة',
        Icons.image_not_supported_outlined,
      );
    }
    final path = message.attachmentPath;
    if (path == null) {
      return const SizedBox(
        height: 80,
        width: 220,
        child: Center(child: Icon(Icons.broken_image_outlined)),
      );
    }
    return Semantics(
      // (a11y) الصورة لازم يكون ليها اسم في شجرة الوصول.
      image: true,
      // التسمية: نوع المحتوى + وقت الرسالة (a11y).
      label: '${message.content.trim().isEmpty ? 'صورة' : message.content.trim()}، '
          '${AppTime.clock(message.createdAt)}',
      child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CachedMediaImage(
        path: path,
        width: 220,
        fit: BoxFit.cover,
        onTap: () => unawaited(_showImage(path)),
        placeholder: const SizedBox(
          height: 150,
          width: 220,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        errorWidget: const SizedBox(
          height: 80,
          width: 220,
          child: Center(child: Icon(Icons.broken_image_outlined)),
        ),
      ),
      ),
    );
  }

  /// ملصق: من غير فقاعة زي واتساب، وحجم ثابت.
  ///
  /// الملف بيتنزّل من مساره (مش من لينك محفوظ)، فملصق من باكت مش مثبت
  /// عند المستقبل لسه بيظهر — السياسة على bucket stickers بتسمح لأي
  /// مستخدم مسجل بالقراءة.
  Widget _stickerBubble(ChatMessage message) {
    if (message.mediaExpired) {
      return _expiredMedia('الملصق ده اتشال', Icons.emoji_emotions_outlined);
    }
    final path = message.attachmentPath;
    if (path == null || path.isEmpty) {
      return _expiredMedia('ملصق مش متاح', Icons.emoji_emotions_outlined);
    }
    // مقاس ثابت + RepaintBoundary: السكرول مش بيعيد رسم الملصق،
    // وفك الترميز بحجم العرض مش بحجم الصورة الأصلي.
    final width = (message.metadata?['width'] as num?)?.toDouble();
    final height = (message.metadata?['height'] as num?)?.toDouble();
    final boxWidth = width != null && width > 0 ? width.clamp(96.0, 160.0) : 132.0;
    final boxHeight = height != null && height > 0 ? height.clamp(96.0, 160.0) : 132.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Tokens.s4),
      child: RepaintBoundary(
        child: SizedBox(
          width: boxWidth,
          height: boxHeight,
          child: path.startsWith('assets/')
              ? Image.asset(
                  path,
                  width: boxWidth,
                  height: boxHeight,
                  fit: BoxFit.contain,
                )
              : CachedMediaImage(
        path: path,
        bucket: MediaCache.stickerBucket,
        width: boxWidth,
        height: boxHeight,
        fit: BoxFit.contain,
        placeholder: const SizedBox(
          height: 132,
          width: 132,
          child: Center(
            child: SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        errorWidget: _expiredMedia('ملصق مش متاح', Icons.emoji_emotions_outlined),
          ),
        ),
      ),
    );
  }

  /// عرض الصورة بالحجم الكامل جوه التطبيق — من الملف المحلي، مش لينك.
  Future<void> _showImage(String path) async {
    // على الويب مفيش ملف على القرص: بنعرض من لينك موقّع.
    final String? url = kIsWeb ? await MediaService.instance.signedUrl(path) : null;
    final file = kIsWeb ? null : await MediaCache.instance.get(path);
    if (!mounted) return;
    if (kIsWeb && (url == null || url.isEmpty)) return;
    if (!kIsWeb && file == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: kIsWeb ? Image.network(url!) : Image.file(file!),
              ),
            ),
            Positioned(
              top: 4,
              left: 4,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fileBubble(ChatMessage message) {
    if (message.mediaExpired) {
      return _expiredMedia(
        'الملف ده اتشال لتوفير المساحة',
        Icons.insert_drive_file_outlined,
      );
    }
    return InkWell(
      onTap: () async {
        final url = await _urlFor(message);
        if (url != null) await _openUrl(url);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.insert_drive_file_outlined,
            size: 26,
            color: message.senderId == widget.me.id
                ? AppChatColors.of(context).quoteOutBar
                : AppChatColors.of(context).quoteInBar,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message.attachmentName ?? 'ملف',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: message.senderId == widget.me.id
                        ? AppChatColors.of(context).outgoingText
                        : AppChatColors.of(context).incomingText,
                  ),
                ),
                Text(
                  _humanSize(message.attachmentSize),
                  style: TextStyle(
                    fontSize: 11,
                    color: message.senderId == widget.me.id
                        ? AppChatColors.of(context).outgoingTime
                        : AppChatColors.of(context).incomingTime,
                  ),
                ),
              ],
            ),
          ),
          // زر تحميل صريح جنب اسم الملف (بدل ما الدوس على الفقاعة يكون
          // هو الطريقة الوحيدة).
          IconButton(
            tooltip: 'تحميل',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            icon: Icon(
              Icons.download_rounded,
              size: 20,
              color: message.senderId == widget.me.id
                  ? AppChatColors.of(context).outgoingTime
                  : AppChatColors.of(context).incomingTime,
            ),
            onPressed: () async {
              final url = await _urlFor(message);
              if (url == null) {
                _toast('مش قادر أجهّز الملف للتحميل — جرّب تاني.');
                return;
              }
              await _openUrl(url);
            },
          ),
        ],
      ),
    );
  }

  Widget _replyBar() {
    final target = _replyingTo;
    if (target == null) return const SizedBox.shrink();
    String text;
    if (target.isImage) {
      text = 'صورة';
    } else if (target.isVideo) {
      text = 'فيديو';
    } else if (target.isFile) {
      text = target.attachmentName ?? 'ملف';
    } else {
      text = target.content;
    }
    final c = AppChatColors.of(context);
    return Container(
      width: double.infinity,
      color: c.inputBarBg,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        children: [
          Icon(Icons.reply_outlined, size: 18, color: c.inputIcon),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'رد على ${widget.chat.nameOf(target.senderId)}',
                  style: TextStyle(fontSize: 11, color: c.inputIcon),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: c.secondaryText),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _replyingTo = null),
            icon: const Icon(Icons.close, size: 18),
            color: c.secondaryText,
          ),
        ],
      ),
    );
  }

  void _showAttachSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        // قابل للسكرول: على 320 الصف الخامس كان بيتقطع تحت.
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('صورة من المعرض'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickAndSend(image: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const Text('فيديو من المعرض'),
              subtitle: const Text('أقصى 50 ميجا'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_pickAndSendVideo(camera: false));
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('تصوير فيديو'),
              subtitle: const Text('أقصى 50 ميجا'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_pickAndSendVideo(camera: true));
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('ملف'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickAndSend(image: false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.emoji_emotions_outlined),
              title: const Text('ملصق'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_openStickerPicker());
              },
            ),
          ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndSend({required bool image, bool camera = false}) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    // إذن الصور بيتطلب لحظة الإرسال، ومش بيظهر أصلاً على أندرويد 13+
    // لأن منتقي الصور بتاع النظام مش محتاج إذن.
    if (image && !kIsWeb && !camera) {
      final permission = await askForPermission(context, AppPermission.photos);
      if (!mounted) return;
      if (permission == PermissionOutcome.denied ||
          permission == PermissionOutcome.blocked) {
        _toast('محتاج إذن الصور عشان تختار صورة وتبعتها');
        return;
      }
    }
    PickedMedia? media;
    try {
      media = image
          ? await MediaService.instance.pickImage(camera: camera)
          : await MediaService.instance.pickFile();
    } on UnsupportedMediaType catch (e) {
      await _showAttachmentError(
        kind: AttachmentErrorKind.unsupported,
        fileName: e.name,
        extension: e.extension,
        retry: () => _pickAndSend(image: image, camera: camera),
      );
      return;
    } on MediaTooLarge catch (e) {
      await _showAttachmentError(
        kind: AttachmentErrorKind.oversize,
        fileName: e.name,
        fileSize: AttachmentSizeFormatter.format(e.size),
        retry: () => _pickAndSend(image: image, camera: camera),
      );
      return;
    } catch (_) {
      _toast('مش قادر أفتح الملفات');
      return;
    }
    if (media == null) return;
    // معاينة قبل الإرسال: المستخدم يشوف الملف وحجمه (وبانر الباقة لو
    // كبير على الموبايل) ويكتب تعليق. قفل المعاينة = مفيش إرسال.
    final caption = await _previewBeforeSend(media);
    if (caption == null) return;
    await _sendMedia(media, caption: caption);
  }

  /// بيفتح شاشة المعاينة ويرجّع التعليق (فاضي = من غير تعليق)، أو null لو
  /// المستخدم قفلها.
  Future<String?> _previewBeforeSend(PickedMedia media) async {
    // شبكة أمان: أي مسار اختيار بيعدّي من غير فحص المنتقي لازم يتوقف هنا
    // برسالة عربية واضحة بدل ما يتبعت ويتجاهل.
    if (media.size > AttachmentLimits.maxBytes) {
      await _showAttachmentError(
        kind: AttachmentErrorKind.oversize,
        fileName: media.name,
        fileSize: AttachmentSizeFormatter.format(media.size),
        retry: () {},
      );
      return null;
    }
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => AttachmentPreviewScreen(
          name: media.name,
          bytes: media.size,
          mime: media.mime,
          imageBytes: media.isImage ? media.bytes : null,
        ),
      ),
    );
  }

  /// ديالوج الخطأ (فوق الحد / نوع مش مدعوم)، و«اختار ملف تاني» بيفتح نفس
  /// الـ Picker بعد 150ms (انتهاء حركة إغلاق الديالوج).
  Future<void> _showAttachmentError({
    required AttachmentErrorKind kind,
    required String fileName,
    String? fileSize,
    String? extension,
    required VoidCallback retry,
  }) async {
    final action = await showAttachmentErrorDialog(
      context,
      kind: kind,
      fileName: fileName,
      fileSize: fileSize,
      extension: extension,
    );
    if (!mounted) return;
    if (action != AttachmentErrorAction.pickAnother) return;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    retry();
  }

  /// اختيار فيديو من المعرض أو تصويره، ومساره كله: مصغرة، رفع، إرسال.
  ///
  /// حد الـ50 ميجا بيتقال **قبل** أي رفع (في القائمة وفي أول ما يتختار
  /// الملف). الفيديو اللي أكبر من كده مش بيتحول لرسالة فاشلة: بيتبعت
  /// كمرفق عادي، بيتعلّم `playable: false`، فبيتعرض كملف من غير مشغل.
  Future<void> _pickAndSendVideo({required bool camera}) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    if (_sendingMedia) return;

    // التصوير بيمشي على كاميرا النظام. المعرض محتاج إذن الصور زي الصور.
    if (!camera && !kIsWeb) {
      final permission = await askForPermission(context, AppPermission.photos);
      if (!mounted) return;
      if (permission == PermissionOutcome.denied ||
          permission == PermissionOutcome.blocked) {
        _toast('محتاج إذن الصور عشان تختار فيديو وتبعته');
        return;
      }
    }

    PickedMedia? media;
    try {
      media = await MediaService.instance.pickVideo(camera: camera);
    } on UnsupportedMediaType {
      _toast('صيغة الفيديو دي مش مدعومة. المسموح: mp4 وmov.');
      return;
    } on MediaTooLarge {
      _toast('الفيديو أكبر من 50 ميجا — مش هينفع يتبعت. اختار فيديو أصغر.');
      return;
    } catch (_) {
      _toast('مش قادر أفتح الفيديو');
      return;
    }
    if (media == null || !mounted) return;

    // فيديو موبايل دقيقة واحدة بيبقى ٨٠–١50 ميجا، فرفضه لأنه أكبر من الحد
    // معناه رفض أغلب فيديوهات المستخدم. بنضغطه على الجهاز أول (720p وبعدين
    // 480p)، والمصغرة بتتولد من الأصل مش من المضغوط.
    final original = media.localFile;
    // على الويب مفيش ملف على القرص: مفيش ضغط ولا مصغرة، بنرفع البايتات
    // زي ما هي وبنسيب السيرفر يرفض لو أكبر من الحد.
    if (media.localFile == null) {
      await _sendVideo(media);
      return;
    }
    File? compressed;
    if (media.size > VideoMedia.maxBytes) {
      final result = await _compressVideo(media);
      if (!mounted) return;
      if (result == null) {
        _toast('مش قادر أضغط الفيديو ده — جرّب فيديو أصغر.');
        return;
      }
      if (!result.fits) {
        await VideoService.instance.discard(result.file);
        if (!mounted) return;
        _toast(_tooLongMessage(result));
        return;
      }
      compressed = result.file;
      final ext = compressed.path.split('.').last.toLowerCase();
      final safeExt = VideoMedia.mimeFor('a.$ext') == null ? 'mp4' : ext;
      media = PickedMedia(
        file: compressed,
        name: 'فيديو_${DateTime.now().millisecondsSinceEpoch}.$safeExt',
        mime: VideoMedia.mimeFor('a.$safeExt') ?? 'video/mp4',
        size: result.size,
        isVideo: true,
      );
    }

    await _sendVideo(media, original: original, compressed: compressed);
  }

  /// ضغط الفيديو مع شريط تقدم واضح.
  Future<CompressedVideo?> _compressVideo(PickedMedia media) async {
    if (!mounted) return null;
    setState(() {
      _videoJobLabel = 'بنجهّز الفيديو…';
      _videoJobProgress = 0;
    });
    try {
      return await VideoService.instance.compressToFit(
        video: media.file,
        maxBytes: VideoMedia.maxBytes,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _videoJobProgress = progress);
        },
      );
    } finally {
      if (mounted) {
        setState(() {
          _videoJobLabel = null;
          _videoJobProgress = null;
        });
      }
    }
  }

  /// رسالة «الفيديو طويل جدًا»: الحجم الحالي، والحد، والمدة اللي تنفع.
  String _tooLongMessage(CompressedVideo result) {
    final allowed = VideoMedia.allowedDuration(
      original: result.duration,
      compressedBytes: result.size,
      maxBytes: VideoMedia.maxBytes,
    );
    final size = _humanSize(result.size);
    final limit = _humanSize(VideoMedia.maxBytes);
    if (allowed == null) {
      return 'الفيديو طويل جدًا: بعد الضغط لسه $size والحد $limit. جرّب فيديو أقصر.';
    }
    return 'الفيديو طويل جدًا: بعد الضغط لسه $size والحد $limit. '
        'أقصى مدة تنفع حوالي ${allowed.inMinutes} دقيقة — قصّ الفيديو وجرّب تاني.';
  }

  /// بيبعت فيديو: مصغرة أولاً (لو ممكن)، وبعدين الفيديو، وبعدين الرسالة.
  ///
  /// نوع الرسالة 'file' (أنواع الرسايل المسموحة مفيهاش 'video')، والفرق
  /// في الـ mime: أي فيديو مسجّل كـ video/* بيتعرض بمشغل جوه الشات.
  Future<void> _sendVideo(
    PickedMedia media, {
    File? original,
    File? compressed,
  }) async {
    if (_sendingMedia) return;
    final replyTo = _replyingTo?.id;
    setState(() => _sendingMedia = true);
    // المصغرة اختيارية: من الفيديو الأصلي (جودة أعلى)، والضغط بيأثر على
    // المرفوع بس. لو مفيش ملف محلي (ويب) أو فشلت، الفيديو بيتبعت عادي.
    File? thumb;
    final thumbSource = original ?? media.localFile;
    if (thumbSource != null) {
      try {
        thumb = await VideoService.instance.thumbnailFor(thumbSource);
      } catch (_) {
        thumb = null;
      }
    }
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
      );
      // المصغرة مش حرجة: لو فشلت، الفيديو بيتبعت وبيتعرض ببديل بسيط.
      final thumbPath = await _uploadThumb(thumb);
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: VideoMedia.displayName(media.name),
        clientMsgId: newClientMessageId(),
        type: 'file',
        metadata: <String, dynamic>{
          ...media.toMetadata(path),
          if (thumbPath != null) 'thumb': thumbPath,
          ...?_replyMetadata(replyTo),
        },
        replyTo: replyTo,
      );
      if (!mounted) return;
      if (sent != null) {
        setState(() {
          _bySeq[sent.seq] = sent;
          _replyingTo = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      // فشل دائم: نفس الملف هيفشل بنفس الشكل كل مرة.
      if (MediaService.isPermanentUploadError(e)) {
        // فشل دائم: نفس الملف هيفشل بنفس الشكل، فمفيش معنى نكمّل جلسة
        // محفوظة هتفضل ترجع تفشل مع كل فتح للمحادثة.
        await _uploadSessions.clear(widget.chat.id);
        _toast(uploadFailureText(e, media: media));
        return;
      }
      if (_isOfflineError(e)) {
        // الطابور بيحفظ ملف على الجهاز — مفيش ده على الويب.
        if (media.localFile == null) {
          _toast('النت قطع والملف مش محفوظ — جرّب ترفعه تاني.');
          return;
        }
        await _queueVideo(media: media, thumb: thumb, replyTo: replyTo);
      } else {
        _toast(uploadFailureText(e, media: media));
      }
    } finally {
      // المؤقتات (المصغرة وناتج الضغط) خلص دورها في كل الحالات: الطابور
      // بياخد نسخة دائمة من الملف قبل ما نوصل هنا.
      await VideoService.instance.discard(thumb);
      await VideoService.instance.discard(compressed);
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  /// بيرفع الصورة المصغرة ويرجّع مسارها، أو null لو مش قادر.
  Future<String?> _uploadThumb(File? thumb) async {
    if (thumb == null) return null;
    try {
      final size = await thumb.length();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      return await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: PickedMedia(
          file: thumb,
          name: 'مصغرة_$stamp.jpg',
          mime: 'image/jpeg',
          size: size,
          isImage: true,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// فيديو مشي في الطابور: الفيديو والمصغرة بيتحفظوا على الجهاز، والمسار
  /// المحلي للمصغرة بيمشي في الـ metadata لحد ما تترفع مع الفيديو.
  Future<void> _queueVideo({
    required PickedMedia media,
    required File? thumb,
    String? replyTo,
  }) async {
    String? thumbLocal;
    if (thumb != null) {
      try {
        final dir = Directory(
          '${(await getApplicationSupportDirectory()).path}/outbox_media/${widget.me.id}',
        );
        if (!await dir.exists()) await dir.create(recursive: true);
        final target = File(
          '${dir.path}/thumb_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        await thumb.copy(target.path);
        thumbLocal = target.path;
      } catch (_) {
        thumbLocal = null;
      }
    }
    await _queueMedia(
      file: media.file,
      name: media.name,
      mime: media.mime,
      size: media.size,
      isImage: false,
      text: VideoMedia.displayName(media.name),
      type: 'file',
      replyTo: replyTo,
      extra: <String, dynamic>{
        ...?_replyMetadata(replyTo),
        if (thumbLocal != null) 'thumb_local': thumbLocal,
      },
    );
    await VideoService.instance.discard(thumb);
  }

  /// بيمسح الملف المؤقت بعد ما الرسالة تتبعت فعلاً.
  ///
  /// الملفات اللي بنعملها بنفسنا في مجلد الكاش: `cmp_*` (ناتج ضغط
  /// الصورة) و`voice_*` (التسجيل). قبل كده كانت بتفضل بعد الإرسال
  /// وبتتراكم لحد ما النظام ينضف الكاش لوحده.
  ///
  /// بنمسح بعد النجاح بس: لو الرسالة دخلت الطابور، الملف لسه محتاجينه.
  Future<void> _discardTempAfterSend(File? file) async {
    if (file == null) return;
    final name = file.uri.pathSegments.isEmpty
        ? file.path.split('/').last
        : file.uri.pathSegments.last;
    if (!name.startsWith('cmp_') && !name.startsWith('voice_')) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // مش حرج: الكاش بيتنضف لوحده
    }
  }

  /// بتحط ملف في الطابور بمكان دائم، عشان ما يضيعش لو التطبيق اتقفل.
  Future<void> _queueMedia({
    required File file,
    required String name,
    required String mime,
    required int size,
    required bool isImage,
    required String text,
    required String type,
    String? replyTo,
    Map<String, dynamic>? extra,
  }) async {
    final clientId = newClientMessageId();
    String? stashed;
    try {
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/outbox_media/${widget.me.id}',
      );
      if (!await dir.exists()) await dir.create(recursive: true);
      final safe = name.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
      final target = File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$safe');
      await file.copy(target.path);
      stashed = target.path;
    } catch (_) {
      if (mounted) _toast('مش قادر أحفظ الملف — جرّب تاني');
      return;
    }
    final queued = await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: clientId,
      chatId: widget.chat.id,
      text: text,
      createdAt: DateTime.now(),
      type: type,
      replyTo: replyTo,
      metadata: <String, dynamic>{
        'name': name,
        'mime': mime,
        'size': size,
        ...?extra,
      },
      localPath: stashed,
    ));
    if (!mounted) return;
    if (!queued) {
      // الطابور مليان: بنمسح النسخة اللي حفظناها عشان ما تفضلش ميديا
      // يتيمة على الجهاز من غير رسالة.
      try {
        await File(stashed).delete();
      } catch (_) {}
      _toast('الطابور مليان — امسح شوية رسايل مستنية وجرّب تاني');
      return;
    }
    setState(() {
      _outboxCount = _outboxCount + 1;
      _replyingTo = null;
    });
    _toast('مفيش نت — الملف هيتبعت لوحده لما يرجع');
  }

  /// بيبعت ملصق: رسالة نوعها sticker، والمسار والباكت في الـ metadata.
  Future<void> _sendSticker(StickerItem sticker, String packId) async {
    final clientId = newClientMessageId();
    final optimistic = ChatMessage(
      id: 'local-$clientId',
      chatId: widget.chat.id,
      seq: _localSeq(),
      senderId: widget.me.id,
      content: '',
      type: 'sticker',
      createdAt: DateTime.now(),
      metadata: <String, dynamic>{'path': sticker.path, 'pack_id': packId},
      clientMsgId: clientId,
      localStatus: MessageStatus.sending,
    );
    setState(() => _outgoing.insert(0, optimistic));
    try {
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: '',
        clientMsgId: clientId,
        type: 'sticker',
        metadata: <String, dynamic>{'path': sticker.path, 'pack_id': packId},
        replyTo: _replyingTo?.id,
      );
      if (!mounted) return;
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        if (sent != null) _bySeq[sent.seq] = sent;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _openStickerPicker() async {
    final picked = await showModalBottomSheet<StickerItem>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StickerPickerSheet(store: _stickers),
    );
    if (picked == null || !mounted) return;
    // الباكت بنجيبه من المسار: stickers/<uid>/<pack>/<file>
    final parts = picked.path.split('/');
    final packId = parts.length > 2 ? parts[1] : '';
    await _sendSticker(picked, packId);
  }

  /// لو فيه رفع ما خلصش (التطبيق اتقفل في النص أو النت قطع)، بنكمّله لما
  /// المستخدم يرجع للمحادثة. الملف نفسه لسه على الجهاز، فالرفع بيبدأ من
  /// الأول من غير ما نطلب منه يختار الملف تاني.
  Future<void> _resumePendingUpload() async {
    if (!widget.chat.canWrite) {
      await _uploadSessions.clear(widget.chat.id);
      return;
    }
    final session = await _uploadSessions.pending(widget.chat.id);
    if (session == null || !mounted) return;
    final file = File(session.path);
    await _sendMedia(
      PickedMedia(
        file: file,
        name: session.name,
        mime: session.mime,
        size: session.size,
        isImage: session.isImage,
      ),
      caption: session.caption,
    );
  }

  Future<void> _sendMedia(PickedMedia media, {String caption = ''}) async {
    if (_sendingMedia) return;
    final replyTo = _replyingTo?.id;
    // الفقاعة بتظهر فورًا والنسبة بتيجي من الرفع نفسه، والرسم بيتحدّث
    // كل 150ms أو مع كل 1% — أيهما أسبق — عشان الملف الكبير ما يعملش
    // مئات setState في الثانية.
    _lastUploadPaint = DateTime.fromMillisecondsSinceEpoch(0);
    final cancel = UploadCancelToken();
    _uploadCancel = cancel;
    setState(() {
      _sendingMedia = true;
      _pendingUpload =
          _PendingUpload(name: media.name, total: media.size, sent: 0);
    });
    // الجلسة بتتحفظ قبل أول بايت: لو التطبيق اتقفل في النص، الملف وبياناته
    // لسه معروفين وللمستخدم يقدر يكمّل من غير ما يختار الملف تاني.
    final localFile = media.localFile;
    if (localFile != null) {
      unawaited(_uploadSessions.save(UploadSession(
        chatId: widget.chat.id,
        uid: widget.me.id,
        path: localFile.path,
        name: media.name,
        mime: media.mime,
        size: media.size,
        isImage: media.isImage,
        caption: caption,
        savedAt: DateTime.now(),
      )));
    }
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        cancel: cancel,
        onProgress: (sent, total) {
          if (!mounted) return;
          final current = _pendingUpload;
          if (current == null || current.total != total) return;
          final now = DateTime.now();
          final percentJump =
              (sent * 100 ~/ total) != (current.sent * 100 ~/ total);
          final timeDue =
              now.difference(_lastUploadPaint) > const Duration(milliseconds: 150);
          if (!percentJump && !timeDue) return;
          _lastUploadPaint = now;
          setState(() {
            _pendingUpload =
                _PendingUpload(name: current.name, total: total, sent: sent);
          });
        },
      );
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: caption.trim().isNotEmpty
            ? caption.trim()
            : (media.isImage ? 'صورة' : media.name),
        clientMsgId: newClientMessageId(),
        type: media.isImage ? 'image' : 'file',
        metadata: <String, dynamic>{
          ...media.toMetadata(path),
          ...?_replyMetadata(replyTo),
        },
        replyTo: replyTo,
      );
      if (!mounted) return;
      if (sent != null) {
        setState(() {
          _bySeq[sent.seq] = sent;
          _replyingTo = null;
        });
        await _discardTempAfterSend(media.localFile);
      }
      unawaited(_uploadSessions.clear(widget.chat.id));
    } catch (e) {
      if (!mounted) return;
      if (e is UploadCancelled) {
        // إلغاء المستخدم: مفيش رسالة خطأ ومفيش طابور. الجلسة بتتشال كمان
        // عشان ما يترجعش يكمّل حاجة لغاها.
        await _uploadSessions.clear(widget.chat.id);
        return;
      }
      // فشل دائم: نفس الملف هيفشل بنفس الشكل كل مرة، فمش بيدخل الطابور.
      if (MediaService.isPermanentUploadError(e)) {
        _toast(uploadFailureText(e, media: media));
        return;
      }
      if (_isOfflineError(e)) {
        if (media.localFile == null) {
          _toast('النت قطع والملف مش محفوظ — جرّب تختار الملف تاني.');
          return;
        }
        // الطابور بقى ماسك الملف، فجلسة الاستكمال بتتشال عشان ما يتعملش
        // رفع تاني لنفس الملف مع كل فتح للمحادثة.
        await _uploadSessions.clear(widget.chat.id);
        await _queueMedia(
          file: media.file,
          name: media.name,
          mime: media.mime,
          size: media.size,
          isImage: media.isImage,
          text: media.isImage ? 'صورة' : media.name,
          type: media.isImage ? 'image' : 'file',
          replyTo: replyTo,
          extra: _replyMetadata(replyTo),
        );
      } else {
        _toast(uploadFailureText(e, media: media));
      }
    } finally {
      if (mounted) {
        setState(() {
          _sendingMedia = false;
          _pendingUpload = null;
        });
      }
      _uploadCancel = null;
    }
  }

  bool _sameDay(DateTime a, DateTime b) {
    final x = a.toLocal();
    final y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  Widget _daySeparator(DateTime at) {
    final c = AppChatColors.of(context);
    // التسمية والحساب من AppTime: نفس القواعد في كل شاشة.
    final label = AppTime.daySeparator(at);
    return Container(
      margin: const EdgeInsets.only(top: 14, bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: c.dateChipBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: ChatTypography.dateSize,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: c.dateChipText,
        ),
      ),
    );
  }

  /// علامة الحالة لرسايلي  /// علامة الحالة لرسايلي: ساعة (بتتبعت)، شرطة (وصلت)، علامتين (اتقرت)،
  /// أو علامة خطأ تدوس عليها تحاول تاني.
  Widget _tick(ChatMessage message) {
    final c = AppChatColors.of(context);
    switch (message.localStatus) {
      case MessageStatus.sending:
        return Icon(Icons.schedule_rounded, size: 13, color: c.outgoingTime);
      case MessageStatus.failed:
        return const Icon(
          Icons.error_outline_rounded,
          size: 15,
          color: Color(0xFFFF6B6B),
        );
      case MessageStatus.sent:
      case null:
        // وصل السيرفر (بقى ليه seq) = ✓✓ بلون «وصل»، واتقرأ = ✓✓ سماوي.
        final read = message.seq <= _readCeiling;
        return Icon(
          Icons.done_all_rounded,
          size: 15,
          color: read ? c.statusRead : c.statusDelivered,
        );
    }
  }

  /// الطرف التاني في محادثة فردية  /// الطرف التاني في محادثة فردية (null في الجروب أو لو الحساب اتحذف).
  String? get _otherUid {
    if (widget.chat.isGroup) return null;
    for (final m in widget.chat.members) {
      if (m.userId != widget.me.id) return m.userId;
    }
    return null;
  }

  /// حالة الطرف التاني الجاهزة للعرض في العنوان.
  PresenceStatus get _otherPresence => presenceStatusOf(_otherLastSeen);

  /// بيسأل السيرفر عن آخر ظهور للطرف التاني.
  Future<void> _refreshPresence() async {
    final uid = _otherUid;
    if (uid == null || uid.isEmpty) return;
    try {
      final at = await widget.repository.lastSeenOf(uid);
      if (mounted && at != _otherLastSeen) {
        setState(() => _otherLastSeen = at);
      }
    } catch (_) {
      // نت أو صلاحيات — بنسيب آخر قيمة معروفة زي ما هي
    }
  }

  /// بروفايل الطرف التاني في محادثة فردية: الاسم و@اليوزر وآخر ظهور.
  Future<void> _openContactProfile() async {
    final uid = _otherUid;
    if (uid == null) return;
    // بنجيب آخر ظهور لحظة الفتح بدل ما نعرض قيمة ممكن يكون بقالها 30 ثانية.
    await _refreshPresence();
    if (!mounted) return;
    final member = widget.chat.memberById(uid);
    final name = widget.chat.nameOf(uid);
    final presence = _otherPresence;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Tokens.surface2,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Tokens.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircleAvatar(
                radius: 34,
                backgroundColor: Tokens.surface3,
                child: Text(
                  name.isEmpty ? '?' : name.substring(0, 1),
                  style: Tokens.displayName.copyWith(color: Tokens.accentCyan),
                ),
              ),
              const SizedBox(height: Tokens.s12),
              Text(name, style: Tokens.displayName),
              if (member != null && member.username.isNotEmpty) ...<Widget>[
                const SizedBox(height: Tokens.s4),
                Text('@${member.username}', style: Tokens.caption),
              ],
              if (presence.known) ...<Widget>[
                const SizedBox(height: Tokens.s8),
                Text(
                  presence.label,
                  style: Tokens.caption.copyWith(
                    color: presence.online
                        ? Tokens.accentCyan
                        : Tokens.textMutedReadable,
                  ),
                ),
              ],
              const SizedBox(height: Tokens.s16),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: const Text('تمام'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// نص الرسالة، ومعاه "اقرأ المزيد" لو طويلة.
  ///
  /// الرسالة الطويلة كانت بتاخد الشاشة كلها في فقاعة واحدة، وده بيخلي
  /// المحادثة صعبة تتابع.
  /// لون اسم المرسل في الجروبات: ثابت لكل عضو، مش بيتغير مع إعادة البناء.
  Color _senderColor(AppChatColors c, String uid) {
    final palette = c.groupSenderColors;
    if (palette.isEmpty) return c.secondaryText;
    final sum = uid.codeUnits.fold<int>(0, (a, b) => a + b);
    return palette[sum % palette.length];
  }

  /// الوقت والصح جوه الفقاعة: بيتلزقوا في آخر سطر لو فيه مكان، وإلا
  /// بينزلوا سطر جديد في نفس الناحية (نهاية النص = الشمال في RTL).
  Widget _meta(ChatMessage message, {required bool mine}) {
    final c = AppChatColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (message.editedAt != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Text(
              'معدّلة',
              style: TextStyle(
                fontSize: 10,
                color: mine ? c.outgoingTime : c.incomingTime,
              ),
            ),
          ),
        // الترتيب داخل الصف لاتجاه LTR عشان «✓✓ 10:26» تتقرأ صح مهما
        // كان اتجاه الفقاعة.
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (mine) ...<Widget>[
                _tick(message),
                const SizedBox(width: 4),
              ],
              Text(
                AppTime.clock(message.createdAt),
                style: TextStyle(
                  fontSize: ChatTypography.timeSize,
                  fontWeight: FontWeight.w500,
                  height: 1.15,
                  letterSpacing: 0.1,
                  fontFeatures: const <FontFeature>[ChatTypography.tabular],
                  color: mine ? c.outgoingTime : c.incomingTime,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _messageText(ChatMessage message, {required bool mine}) {
    final c = AppChatColors.of(context);
    final text = message.content;
    final style = TextStyle(
      fontSize: ChatTypography.messageSize,
      height: ChatTypography.messageHeight,
      color: mine ? c.outgoingText : c.incomingText,
    );
    final long = text.length > 700 || '\n'.allMatches(text).length > 10;
    final expanded = _expandedMessages.contains(message.id);
    // النص والوقت في Wrap واحد: الرسالة القصيرة بياخد وقتها جنبها على نفس
    // السطر، والطويلة بينزل وقتها سطر لوحده في ناحية النهاية (الشمال).
    // الوقت بقى مثبّت في آخر الفقاعة، فالنص مش محتاج Wrap معاه.
    final body = Text(
      text,
      style: style,
      maxLines: long && !expanded ? 10 : null,
      overflow: long && !expanded ? TextOverflow.ellipsis : null,
    );
    if (!long) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        body,
        GestureDetector(
          onTap: () => setState(() {
            if (expanded) {
              _expandedMessages.remove(message.id);
            } else {
              _expandedMessages.add(message.id);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              expanded ? 'اقرأ أقل' : 'اقرأ المزيد',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: mine ? c.quoteOutBar : c.quoteInBar,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// سطر رسالة نظام: شيب هادي في النص، النص جاهز للعرض زي ما هو.
  Widget _systemLine(ChatMessage message) {
    final c = AppChatColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: c.dateChipBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            message.content,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: c.dateChipText,
            ),
          ),
        ),
      ),
    );
  }

  /// الفقاعة: مفيش حدود خالص — الفصل بيحصل باللون والظل الخفيف، والزاوية
  /// اللي عليها «الذيل» (4) هي العليا من ناحية المرسل، والباقي 16.
  Widget _bubble(
    ChatMessage message, {
    bool firstInGroup = true,
    double gapBefore = 8,
  }) {
    final c = AppChatColors.of(context);
    final mine = message.senderId == widget.me.id;
    final showName = widget.chat.isGroup && !mine;
    // رسايل النظام («مكالمة صوتية فائتة» وأمثالها): سطر في نص المحادثة،
    // مفيش فقاعة ولا اسم مرسل ولا علامات ولا قائمة (رد/تفاعل/تحويل).
    if (message.type == 'system') return _systemLine(message);
    final hasReactions = _reactions[message.id]?.counts.isNotEmpty ?? false;
    final highlighted = _highlightedMessageId == message.id;
    final isMedia = message.isImage ||
        message.isFile ||
        message.isVoice ||
        message.isSticker;

    // سحب لليمين على الرسالة = رد عليها، زي واتساب.
    double dragDx = 0;
    return Align(
      // direction-aware: في العربي بيتقلب لوحده
      alignment:
          mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onHorizontalDragStart: (_) => dragDx = 0,
        onHorizontalDragUpdate: (details) => dragDx += details.delta.dx,
        onHorizontalDragEnd: (_) {
          if (dragDx.abs() < 56 || message.isLocal) return;
          HapticFeedback.selectionClick();
          setState(() => _replyingTo = message);
        },
        // الضغط المطول بيفتح القائمة زي الأول (رد/تفاعل/نسخ سريع)،
        // والتحديد المتعدد من أول عنصر فيها — عشان ما نخسّرش الأفعال
        // السريعة اللي بتتعمل كل يوم.
        onLongPress: message.isLocal ? null : () => _openMessageMenu(message),
        // على الويب/الديسكتوب: كليك يمين يفتح نفس القائمة، والضغط
        // المطول بيفضل للموبايل.
        onSecondaryTap:
            message.isLocal ? null : () => _openMessageMenu(message),
        onTap: message.localStatus == MessageStatus.failed
            ? () => _retryOutgoing(message)
            : _selection.isEmpty
                ? null
                : () => setState(() {
                      if (!_selection.remove(message.id)) {
                        _selection.add(message.id);
                      }
                    }),
        child: Container(
          key: _bubbleKeys.putIfAbsent(message.id, () => GlobalKey()),
          margin: EdgeInsetsDirectional.only(
            start: 12,
            end: 12,
            top: gapBefore,
          ),
          padding: const EdgeInsets.fromLTRB(12, 7, 12, 4),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          decoration: BoxDecoration(
            color: mine ? c.outgoingBubble : c.incomingBubble,
            // ركن بداية الدور (اللي فوق عند المرسل) مربّع، والباقي 12.
            borderRadius: BorderRadiusDirectional.only(
              topStart: Radius.circular(mine ? 12 : 0),
              topEnd: Radius.circular(mine ? 0 : 12),
              bottomStart: const Radius.circular(12),
              bottomEnd: const Radius.circular(12),
            ),
            // التحديد بعد البحث: حلقة لونية بدل حد بيغيّر مقاس الفقاعة.
            boxShadow: highlighted
                ? <BoxShadow>[
                    BoxShadow(color: c.statusRead, spreadRadius: 2),
                  ]
                : c.bubbleShadow,
          ),
          child: Stack(
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 15),
                child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (showName)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    widget.chat.nameOf(message.senderId),
                    style: TextStyle(
                      fontSize: ChatTypography.senderSize,
                      fontWeight: FontWeight.w600,
                      color: _senderColor(c, message.senderId),
                    ),
                  ),
                ),
              if (message.replyTo != null) _replyQuote(message),
              if (message.isSticker) _stickerBubble(message),
              if (message.isImage) _imageBubble(message),
              // الفيديو بياخد الفقاعة قبل الملف: نوعه 'file' بس الـ mime
              // بيقول إنه فيديو، وليه مشغل بدل أيقونة مرفق.
              if (message.isVideo) VideoBubble(message: message),
              if (message.isFile && !message.isVideo) _fileBubble(message),
              if (message.isVoice) _voiceBubble(message),
              if (!isMedia) ...<Widget>[
                _messageText(message, mine: mine),
                // كارت معاينة اللينك تحت النص (لينك واحد بس، ومفيش حاجة لو
                // مفيش معاينة).
                MessageLinkPreview(text: message.content),
              ],
              if (hasReactions)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 4,
                    children: _reactions[message.id]!.counts.entries.map((e) {
                      final selected = _reactions[message.id]?.mine == e.key;
                      return GestureDetector(
                        // الضغط بيفتح قائمة المتفاعلين، والضغط المطول
                        // بيقلب تفاعلي أنا (زي ما كان الضغط بيعمل).
                        onTap: () => _showReactors(message, e.key),
                        onLongPress: () => _react(message, e.key),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: selected ? c.reactionSelectedBg : c.reactionBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected
                                  ? c.reactionSelectedBorder
                                  : c.reactionBorder,
                            ),
                          ),
                          child: Text(
                            '${e.key} ${e.value}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              color: selected
                                  ? c.reactionSelectedText
                                  : c.reactionText,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
            ],
                ),
              ),
              // الوقت والعلامات مثبّتين في آخر الفقاعة (4 من تحت، 8 من
              // ناحية النهاية) — مش بيتحركوا مع طول النص.
              PositionedDirectional(
                bottom: 0,
                end: 0,
                child: _meta(message, mine: mine),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startRecording() async {
    // إذن الميكروفون بيتطلب لحظة التسجيل، ومعاه شرح قصير أول مرة.
    final permission = await askForPermission(
      context,
      AppPermission.microphone,
    );
    if (!mounted) return;
    if (permission == PermissionOutcome.denied ||
        permission == PermissionOutcome.blocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('محتاج إذن الميكروفون عشان تسجل'),
          action: permission == PermissionOutcome.blocked
              ? SnackBarAction(
                  label: 'الإعدادات',
                  onPressed: () => PermissionService.instance.openSettings(),
                )
              : null,
        ),
      );
      return;
    }
    final started = await VoiceService.instance.start();
    if (!mounted) return;
    if (!started) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('محتاج إذن الميكروفون عشان تسجل')),
      );
      return;
    }
    setState(() {
      _recording = true;
      _recSeconds = 0;
    });
    _recTimer?.cancel();
    _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _recSeconds++);
      // سقف ١٠ دقايق: أطول تسجيل ≈ 4.8 ميجا، تحت حد الباكت بمساحة،
      // والتسجيل بيتوقف لوحده وبيروح للطابور زي أي رسالة.
      if (_recSeconds >= VoiceService.maxRecording.inSeconds) {
        _toast('التسجيل طويل — وقفناه عند ١٠ دقايق');
        unawaited(_finishRecording());
      }
    });
  }

  Future<void> _cancelRecording() async {
    _recTimer?.cancel();
    _recTimer = null;
    await VoiceService.instance.cancel();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recSeconds = 0;
    });
  }

  Future<void> _finishRecording() async {
    _recTimer?.cancel();
    _recTimer = null;
    final clip = await VoiceService.instance.stop();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recSeconds = 0;
    });
    if (clip == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('التسجيل قصير أوي — جرب تاني')),
      );
      return;
    }
    await _sendVoice(clip);
  }

  Future<void> _sendVoice(RecordedVoice clip) async {
    if (_sendingVoice) return;
    setState(() => _sendingVoice = true);
    try {
      final media = PickedMedia(
        file: clip.file,
        name: clip.name,
        mime: 'audio/mp4',
        size: clip.size,
      );
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
      );
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: '',
        type: 'voice',
        metadata: {
          ...media.toMetadata(path),
          'duration': clip.duration.inSeconds,
        },
        replyTo: _replyingTo?.id,
      );
      if (sent != null && mounted) {
        setState(() {
          _bySeq[sent.seq] = sent;
          _replyingTo = null;
        });
        unawaited(_refreshReadCeiling());
        await _discardTempAfterSend(clip.file);
      }
    } catch (e) {
      if (!mounted) return;
      if (MediaService.isPermanentUploadError(e)) {
        _toast(MediaService.permanentUploadMessage(e));
        return;
      }
      if (_isOfflineError(e)) {
        await _queueMedia(
          file: clip.file,
          name: clip.name,
          mime: 'audio/mp4',
          size: clip.size,
          isImage: false,
          text: '',
          type: 'voice',
          replyTo: _replyingTo?.id,
          extra: <String, dynamic>{'duration': clip.duration.inSeconds},
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingVoice = false);
    }
  }

  /// زر التشغيل في فقاعة الرسالة الصوتية.
  Future<void> _toggleVoice(ChatMessage message) async {
    final path = message.attachmentPath;
    if (path == null) return;

    // على الويب مفيش ملف على القرص: بنشغّل اللينك الموقّع مباشرة في عنصر
    // الصوت بتاع المتصفح (just_audio web) — مفيش fetch ولا bytes في إيدنا،
    // فلو B2 مرجّعش CORS صح الصوت بيفشل عند المتصفح نفسه.
    if (kIsWeb) {
      final signed = await MediaService.instance.signedUrl(path);
      if (!mounted) return;
      if (signed == null || signed.isEmpty) {
        // لينك القراءة فشل (صلاحية/شبكة): نقولها صريح بدل ما الزرار يبان
        // إنه مش شغال.
        _toast('مش قادر أشغّل الرسالة الصوتية دلوقتي — جرّب تاني.');
        return;
      }
      if (_playingVoiceUrl == signed && VoiceService.instance.isPlaying) {
        await VoiceService.instance.stopPlayback();
        if (mounted) setState(() => _playingVoiceUrl = null);
        return;
      }
      setState(() => _playingVoiceUrl = signed);
      await VoiceService.instance.play(signed);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
      if (!VoiceService.instance.isPlaying && _playingVoiceUrl == signed) {
        setState(() => _playingVoiceUrl = null);
      }
      return;
    }

    // على الموبايل: من الملف المحلي — أول مرة بيتنزّل، وبعدها فوري بدون نت.
    final file = await MediaCache.instance.get(path);
    if (!mounted) return;
    if (file == null) {
      _toast('مش قادر أنزّل الرسالة الصوتية — اتأكد من النت وجرّب تاني.');
      return;
    }
    final url = file.path;
    if (_playingVoiceUrl == url && VoiceService.instance.isPlaying) {
      await VoiceService.instance.stopPlayback();
      if (mounted) setState(() => _playingVoiceUrl = null);
      return;
    }
    setState(() => _playingVoiceUrl = url);
    await VoiceService.instance.playFile(url);
    // لما الأغنية تخلص، الزر يرجع لحالته
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    if (!VoiceService.instance.isPlaying && _playingVoiceUrl == url) {
      setState(() => _playingVoiceUrl = null);
    }
  }

  Widget _voiceBubble(ChatMessage message) {
    if (message.mediaExpired) {
      return _expiredMedia(
        'الرسالة الصوتية دي اتشالت لتوفير المساحة',
        Icons.volume_off_outlined,
      );
    }
    final path = message.attachmentPath;
    final playing = _playingVoiceUrl != null &&
        path != null &&
        _playingVoiceUrl!.contains(path.split('/').last);
    final total = message.voiceSeconds > 0
        ? Duration(seconds: message.voiceSeconds)
        : (VoiceService.instance.duration ?? Duration.zero);

    return InkWell(
      onTap: () => _toggleVoice(message),
      borderRadius: BorderRadius.circular(Tokens.rPill),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Tokens.s2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 34,
              width: 34,
              decoration: const BoxDecoration(
                color: Tokens.accentCyanSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                size: 22,
                color: Tokens.accentCyan,
              ),
            ),
            const SizedBox(width: Tokens.s10),
            if (playing && _playingVoiceUrl != null)
              StreamBuilder<Duration>(
                stream: VoiceService.instance.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  return VoiceWaveform(
                    path: _playingVoiceUrl!,
                    position: position,
                    total: total,
                    onSeek: (target) =>
                        VoiceService.instance.seekTo(target),
                  );
                },
              )
            else
              const Icon(
                Icons.graphic_eq_rounded,
                size: 18,
                color: Tokens.textSecondary,
              ),
            const SizedBox(width: Tokens.s6),
            Text(
              playing
                  ? AppTime.mediaDuration(VoiceService.instance.position.inSeconds)
                  : AppTime.mediaDuration(message.voiceSeconds),
              style: Tokens.caption.copyWith(color: Tokens.textUnreadPreview),
            ),
            if (playing) ...<Widget>[
              const SizedBox(width: Tokens.s8),
              GestureDetector(
                onTap: () async {
                  final current = VoiceService.instance.speed;
                  final index = VoiceService.speeds.indexOf(current);
                  final next = VoiceService
                      .speeds[(index + 1) % VoiceService.speeds.length];
                  await VoiceService.instance.setSpeed(next);
                  if (mounted) setState(() {});
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Tokens.s6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Tokens.surface3,
                    borderRadius: BorderRadius.circular(Tokens.rPill),
                  ),
                  child: Text(
                    '${VoiceService.instance.speed == 1.0 ? "1" : VoiceService.instance.speed.toStringAsFixed(1)}x',
                    style: Tokens.caption.copyWith(color: Tokens.accentCyan),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }


  Widget _recordingBar() {
    final c = AppChatColors.of(context);
    return Container(
      color: c.inputBarBg,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            IconButton(
              tooltip: 'إلغاء',
              onPressed: _cancelRecording,
              icon: const Icon(Icons.close_rounded),
              color: Tokens.accentCrimson,
            ),
            Expanded(
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: Tokens.s16),
                decoration: BoxDecoration(
                  color: c.inputFieldBg,
                  borderRadius: BorderRadius.circular(Tokens.rComposer),
                  border: Border.all(color: Tokens.accentCrimsonGlow),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.fiber_manual_record,
                      size: 12,
                      color: Tokens.accentCrimson,
                    ),
                    const SizedBox(width: Tokens.s8),
                    Text(
                      'بنسجل ${AppTime.mediaDuration(_recSeconds)}',
                      style: Tokens.label.copyWith(color: Tokens.textPrimary),
                    ),
                    const Spacer(),
                    // النص من نفس السقف اللي المؤقّت بيستخدمه، مش رقم
                    // مكتوب بالإيد بيتنسى لما السقف يتغيّر.
                    Text(
                      '${VoiceService.maxRecording.inMinutes} دقايق بالكتير',
                      style: Tokens.caption,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: Tokens.s8),
            SizedBox(
              height: 48,
              width: 48,
              child: ElevatedButton(
                onPressed: _sendingVoice ? null : _finishRecording,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                  minimumSize: const Size(48, 48),
                ),
                child: _sendingVoice
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Tokens.canvas,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 22),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شريط تجهيز الفيديو: «بنجهّز الفيديو… ٤٠٪».
  ///
  /// الضغط بياخد وقت على فيديو كبير، والمستخدم لازم يعرف إن فيه شغل جاري
  /// مش إن التطبيق اتعلّق. النسبة بتتحرك مع تقدم البلاجن.
  Widget _videoJobBar() {
    final label = _videoJobLabel;
    if (label == null) return const SizedBox.shrink();
    final progress = (_videoJobProgress ?? 0).clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(
        right: Tokens.s20,
        left: Tokens.s20,
        bottom: Tokens.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.movie_filter_outlined, size: 14, color: Tokens.accentCyan),
              const SizedBox(width: Tokens.s6),
              Expanded(
                child: Text(
                  '$label $percent٪',
                  style: Tokens.caption.copyWith(color: Tokens.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: Tokens.s4),
          ClipRRect(
            borderRadius: BorderRadius.circular(Tokens.rPill),
            child: LinearProgressIndicator(
              value: progress <= 0 ? null : progress,
              minHeight: 3,
              backgroundColor: Tokens.surface3,
              valueColor: const AlwaysStoppedAnimation<Color>(Tokens.accentCyan),
            ),
          ),
        ],
      ),
    );
  }

  Widget _outboxBar() {
    if (_outboxCount <= 0 && _outboxFailed <= 0) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(
        right: Tokens.s20,
        left: Tokens.s20,
        bottom: Tokens.s4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (_outboxFailed > 0)
            Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 14,
                  color: Tokens.accentCrimson,
                ),
                const SizedBox(width: Tokens.s6),
                Expanded(
                  child: Text(
                    _outboxFailed == 1
                        ? 'رسالة السيرفر رفضها'
                        : '$_outboxFailed رسايل السيرفر رفضها',
                    style: Tokens.caption.copyWith(color: Tokens.accentCrimson),
                  ),
                ),
                TextButton(
                  onPressed: _retryFailedOutbox,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: Tokens.s8),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('حاول تاني', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          if (_outboxCount > 0)
            Row(
              children: [
                const Icon(Icons.cloud_off, size: 14, color: Tokens.warning),
                const SizedBox(width: Tokens.s6),
                Expanded(
                  child: Text(
                    _outboxCount == 1
                        ? 'رسالة مستنية النت'
                        : '$_outboxCount رسايل مستنية النت',
                    style: Tokens.caption.copyWith(color: Tokens.warning),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// بيرجّع الرسايل المرفوضة لمحاولة جديدة، وبعدها بيفرّغ الطابور.
  Future<void> _retryFailedOutbox() async {
    final count = await Outbox.instance.retryFailed(widget.chat.id);
    if (!mounted) return;
    if (count == 0) {
      _toast('مفيش رسايل مرفوضة');
      return;
    }
    await _flushOutbox();
  }

  /// فاصل "رسايل جديدة" — زي واتساب.
  Widget _unreadDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Tokens.s8),
      child: Row(
        children: <Widget>[
          const Expanded(child: Divider(color: Tokens.accentCyanBorder, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.s10),
            child: Text(
              'رسايل جديدة',
              style: Tokens.caption.copyWith(color: Tokens.accentCyan),
            ),
          ),
          const Expanded(child: Divider(color: Tokens.accentCyanBorder, height: 1)),
        ],
      ),
    );
  }

  Widget _typingBar() {
    final c = AppChatColors.of(context);
    final names = _typingNames;
    if (names.isEmpty) return const SizedBox.shrink();
    final text = names.length == 1
        ? '${names.first} بيكتب...'
        : '${names.length} بيكتبوا...';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(
        right: Tokens.s20,
        left: Tokens.s20,
        bottom: Tokens.s4,
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: c.online),
      ),
    );
  }

  Widget _composerIcon(
    AppChatColors c,
    IconData icon,
    String tooltip,
    VoidCallback? onTap,
  ) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 34, height: 46),
      icon: Icon(icon, size: 22, color: c.inputIcon),
    );
  }

  /// الزر الدائري الواحد: مايك والحقل فاضي، ويتحول سهم إرسال في 150ms أول
  /// ما يكتب حرف.
  Widget _composerAction(AppChatColors c) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _input,
      builder: (context, value, _) {
        final hasText = value.text.trim().isNotEmpty;
        return SizedBox(
          width: 46,
          height: 46,
          child: Material(
            color: c.sendBtnBg,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: hasText ? _send : (_sendingVoice ? null : _startRecording),
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: ScaleTransition(scale: anim, child: child),
                  ),
                  child: hasText
                      ? Icon(
                          Icons.send_rounded,
                          key: const ValueKey<String>('send'),
                          size: 22,
                          color: c.sendBtnIcon,
                        )
                      : Icon(
                          Icons.mic_rounded,
                          key: const ValueKey<String>('mic'),
                          size: 24,
                          color: c.sendBtnIcon,
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// شريط الكتابة: حقل كبسولة فيه الإيموجي يمين والمرفقات شمال، وزر دائري
  /// واحد برّه على الشمال، والشريط بيحترم مساحة الأمان تحت.
  Widget _composer() {
    final c = AppChatColors.of(context);
    if (!widget.chat.canWrite) {
      return Container(
        width: double.infinity,
        color: c.inputBarBg,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: SafeArea(
          top: false,
          child: Text(
            'انت قارئ في المجموعة دي — تقدر تقرأ بس.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: c.secondaryText),
          ),
        ),
      );
    }

    if (_recording) return _recordingBar();

    return Container(
      color: c.inputBarBg,
      // 8 من تحت + مساحة الأمان (SafeArea تحت بياخد viewPadding.bottom).
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                decoration: BoxDecoration(
                  color: c.inputFieldBg,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: c.inputFieldBorder),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    // أول عنصر في RTL = يمين الحقل.
                    _composerIcon(
                      c,
                      Icons.emoji_emotions_outlined,
                      'ملصقات وإيموجي',
                      _openStickerPicker,
                    ),
                    Expanded(
                      child: TextField(
                        focusNode: _composerFocus,
                        controller: _input,
                        onChanged: (_) {
                          _signalTyping();
                          _saveDraftSoon();
                        },
                        minLines: 1,
                        maxLines: 4,
                        textAlign: TextAlign.right,
                        textInputAction: TextInputAction.newline,
                        style: TextStyle(
                          fontSize: ChatTypography.messageSize,
                          height: 1.3,
                          color: c.incomingText,
                        ),
                        decoration: InputDecoration(
                          hintText: 'اكتب رسالة...',
                          hintStyle: TextStyle(
                            fontSize: ChatTypography.messageSize,
                            height: 1.3,
                            color: c.secondaryText,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                    _composerIcon(
                      c,
                      Icons.camera_alt_outlined,
                      'كاميرا',
                      _sendingMedia
                          ? null
                          : () => unawaited(_pickAndSend(image: true, camera: true)),
                    ),
                    _composerIcon(
                      c,
                      Icons.attach_file_rounded,
                      'مرفقات',
                      _sendingMedia ? null : _showAttachSheet,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            _composerAction(c),
          ],
        ),
      ),
    );
  }

  /// مكالمة صوتية مع الطرف التاني في المحادثة.
  void _startVoiceCall() {
    final uid = _otherUid;
    if (uid == null) return;
    unawaited(VoiceCall.launch(
      context,
      chatId: widget.chat.id,
      peerId: uid,
      peerName: widget.chat.titleFor(widget.me.id),
    ));
  }

  Widget _headerAction(
    AppChatColors c,
    IconData icon,
    String tooltip,
    VoidCallback onTap,
  ) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      // 40 على العروض الضيقة (320) عشان اسم المحادثة ياخد مساحته الأول.
      constraints: BoxConstraints.tightFor(
        width: MediaQuery.sizeOf(context).width < 360 ? 40 : 48,
        height: 48,
      ),
      icon: Icon(icon, size: 22, color: c.topBarIcon),
    );
  }

  /// سهم الرجوع: `arrow_back` بتتعكس لوحدها في RTL فبتشاور لليمين.
  Widget _backButton(AppChatColors c) {
    return IconButton(
      tooltip: 'رجوع',
      onPressed: () => Navigator.of(context).maybePop(),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 28, height: 40),
      icon: Icon(Icons.arrow_back_rounded, size: 24, color: c.topBarIcon),
    );
  }

  Widget _headerAvatar(AppChatColors c, {required bool online}) {
    // صورة المجموعة من الشات، وصورة الفردي من بروفايل الطرف التاني.
    final path = _photoChanged
        ? _photoOverride
        : (widget.chat.isGroup
            ? widget.chat.photoUrl
            : widget.chat.avatarUrlOf(_otherUid ?? ''));
    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          ChatPhotoAvatar(
            path: path,
            radius: 18,
            name: widget.chat.isGroup
                ? widget.chat.titleFor(widget.me.id)
                : widget.chat.nameOf(_otherUid ?? ''),
            fallback: Icon(
              widget.chat.isGroup ? Icons.groups : Icons.person,
              size: 22,
            ),
          ),
          if (online)
            PositionedDirectional(
              bottom: 0,
              start: 0,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.online,
                  border: Border.all(
                    color: const Color(0xFF121B22),
                    width: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _moreButton(AppChatColors c) {
    return PopupMenuButton<String>(
      tooltip: 'خيارات المحادثة',
      padding: EdgeInsets.zero,
      onSelected: _chatMenu,
      icon: Icon(
        _flags.muted ? Icons.notifications_off_outlined : Icons.more_vert,
        size: 22,
        color: _flags.muted ? c.online : c.topBarIcon,
      ),
      itemBuilder: (_) => [
        if (!_flags.muted) ...[
          const PopupMenuItem<String>(
            value: 'mute8',
            child: Text('اكتم 8 ساعات'),
          ),
          const PopupMenuItem<String>(value: 'mute7', child: Text('اكتم أسبوع')),
        ] else
          const PopupMenuItem<String>(value: 'unmute', child: Text('شيل الكتم')),
        PopupMenuItem<String>(
          value: 'pin',
          child: Text(_flags.pinned ? 'شيل التثبيت' : 'ثبّت المحادثة'),
        ),
        const PopupMenuItem<String>(
          value: 'wallpaper',
          child: Text('خلفية المحادثة'),
        ),
        if (!widget.chat.isGroup)
          PopupMenuItem<String>(
            value: 'block',
            child: Text(_otherBlocked ? 'إلغاء الحظر' : 'حظر'),
          ),
        if (widget.chat.isGroup && widget.chat.isAdmin)
          const PopupMenuItem<String>(
            value: 'rename',
            child: Text('اسم المجموعة'),
          ),
        if (widget.chat.isGroup && widget.chat.isAdmin)
          const PopupMenuItem<String>(
            value: 'photo',
            child: Text('صورة المجموعة'),
          ),
        if (widget.chat.isGroup && widget.chat.myRole != ChatRole.owner)
          const PopupMenuItem<String>(
            value: 'leave',
            child: Text('اخرج من المجموعة'),
          ),
        const PopupMenuItem<String>(
          value: 'archive',
          child: Text('أرشفة المحادثة'),
        ),
        const PopupMenuItem<String>(
          value: 'clear',
          child: Text('امسح المحادثة عندي'),
        ),
      ],
    );
  }

  List<Widget> _conversationHeader(AppChatColors c, String title) {
    final presence = _otherPresence;
    final online = !widget.chat.isGroup && presence.online;
    final subtitle = widget.chat.isGroup
        ? '${widget.chat.members.length} أعضاء'
        : (presence.known ? presence.label : '');
    return <Widget>[
      _backButton(c),
      const SizedBox(width: 8),
      _headerAvatar(c, online: online),
      const SizedBox(width: 10),
      Expanded(
        // مساحة محفوظة للاسم: مهما ضاق العرض الاسم بيفضل ظاهر بسطر
        // واحد مع «…» بدل ما يختفي خالص.
        child: GestureDetector(
          // في الفردي: دوس على الاسم يفتح بروفايل الطرف التاني.
          onTap: widget.chat.isGroup ? null : _openContactProfile,
          behavior: HitTestBehavior.opaque,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: ChatTypography.titleSize,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: c.incomingText,
                ),
              ),
              if (subtitle.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: ChatTypography.statusSize,
                    height: 1.2,
                    color: online ? c.online : c.secondaryText,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      // مكالمة صوتية — للمحادثات الفردية بس، والزرار 48×48.
      // (مكالمات الفيديو لسه مش في التطبيق، فمفيش أيقونة ليها.)
      if (!widget.chat.isGroup)
        _headerAction(c, Icons.call, 'مكالمة صوتية', _startVoiceCall),
      // على العروض الضيقة (320 مع تكبير خط) زر البحث بياخد مساحة الاسم
      // كله، فبيتشال ويبقى البحث من قائمة المحادثة.
      if (MediaQuery.sizeOf(context).width >= 360)
        _headerAction(c, Icons.search, 'دوّر في الشات', _openSearch),
      _moreButton(c),
    ];
  }

  List<Widget> _selectionHeader(AppChatColors c) {
    return <Widget>[
      IconButton(
        tooltip: 'إلغاء التحديد',
        onPressed: () => setState(_selection.clear),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 40),
        icon: Icon(Icons.close, size: 24, color: c.topBarIcon),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          '${_selection.length} محدد',
          style: TextStyle(
            fontSize: ChatTypography.titleSize,
            fontWeight: FontWeight.w600,
            color: c.incomingText,
          ),
        ),
      ),
      _headerAction(c, Icons.copy_all_outlined, 'نسخ', _copySelection),
      _headerAction(c, Icons.star_border, 'حفظ', _starSelection),
      _headerAction(c, Icons.delete_outline, 'حذف', _deleteSelection),
      if (widget.chat.isGroup)
        _headerAction(c, Icons.group_outlined, 'الأعضاء', _showMembers),
    ];
  }

  /// هيدر المحادثة: مش AppBar — الترتيب والحشو والخط الفاصل محدّدين
  /// بالظبط، وفي RTL أول عنصر في الـ Row بيبقى أقصى اليمين.
  PreferredSizeWidget _header(BuildContext context) {
    final c = AppChatColors.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final title = _titleOverride ?? widget.chat.titleFor(widget.me.id);

    return PreferredSize(
      preferredSize: Size.fromHeight(61 + top),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        ),
        child: ColoredBox(
          color: c.topBarBg,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.only(top: top),
                child: SizedBox(
                  height: 60,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: _selection.isNotEmpty
                          ? _selectionHeader(c)
                          : _conversationHeader(c, title),
                    ),
                  ),
                ),
              ),
              // خط فاصل 1px بين الهيدر والمحادثة.
              Container(height: 1, color: c.barDivider),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = _visible();
    // الرسايل المؤقتة فوق الكل ومثبتة مكانها: ترتيبها بوقتها المحلي،
    // مش بالـ seq المزيف. من غير كده رسالة مستنية كانت بتقفز فوق رسالة
    // وصلت في نفس اللحظة، والمستخدم يشوف ترتيب مش حقيقي.
    final pending = List<ChatMessage>.from(_outgoing)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final reversed = <ChatMessage>[...pending, ...messages.reversed];
    // علم للفاصل: مرة واحدة في البناء الواحد.
    var unreadDividerShown = false;
    return Scaffold(
      floatingActionButton: _atBottom
          ? null
          : FloatingActionButton.small(
              onPressed: () {
                setState(() => _missedWhileAway = 0);
                if (_scroll.hasClients) {
                  _scroll.animateTo(
                    0,
                    duration: Tokens.medium,
                    curve: Curves.easeOut,
                  );
                }
              },
              backgroundColor: Tokens.surface3,
              foregroundColor: Tokens.accentCyan,
              child: _missedWhileAway > 0
                  ? Badge.count(
                      count: _missedWhileAway,
                      backgroundColor: Tokens.accentCyan,
                      textColor: Colors.black,
                      child: const Icon(Icons.arrow_downward_rounded, size: 20),
                    )
                  : const Icon(Icons.arrow_downward_rounded, size: 20),
            ),
      appBar: _header(context),
      body: Column(
        children: [
          if (_error != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFFFE0E0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: Color(0xFF8B0000)),
              ),
            ),
          _pinnedBar(),
          Expanded(
            child: reversed.isEmpty && _pendingUpload == null
                ? Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      ChatWallpaperLayer(
                        wallpaper: _wallpaper,
                        store: _wallpapers,
                      ),
                      const Center(
                        child: Text(
                          'مفيش رسايل لسه — ابدأ الكلام',
                          style: TextStyle(color: AppTheme.textMuted),
                        ),
                      ),
                    ],
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // الخلفية جوه الـ Stack مع القايمة، مش حوّالها: تغيير
                      // الخلفية بيعيد رسم طبقتها لوحدها، والقايمة مبتتبنيش
                      // تاني مع كل حرف في مربع الكتابة.
                      ChatWallpaperLayer(
                        wallpaper: _wallpaper,
                        store: _wallpapers,
                      ),
                      ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    // القايمة معكوسة: أول رسالة بتلزق تحت عند شريط
                    // الكتابة، والمساحة الزايدة بتبقى فوق مش تحت.
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    itemCount:
                        reversed.length + (_pendingUpload == null ? 0 : 1),
                    itemBuilder: (_, index) {
                      final pending = _pendingUpload;
                      if (pending != null && index == 0) {
                        // القايمة معكوسة: الفهرس صفر هو آخر حاجة تحت، يعني
                        // مكان الفقاعة الجديدة بالظبط.
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: UploadProgressBubble(
                            name: pending.name,
                            uploadedBytes: pending.sent,
                            totalBytes: pending.total,
                            timeLabel: AppTime.clock(DateTime.now()),
                            onCancel: () {
                              _uploadCancel?.cancel();
                              setState(() {
                                _pendingUpload = null;
                                _sendingMedia = false;
                              });
                            },
                          ),
                        );
                      }
                      final msgIndex = pending == null ? index : index - 1;
                      final message = reversed[msgIndex];
                      // الفاصل بيتحط مرة واحدة: أول رسالة غير مقروءة
                      // (القايمة معكوسة، فده أول واحدة بتتقابل).
                      final showUnreadDivider = !unreadDividerShown &&
                          _firstUnreadSeq != null &&
                          message.seq < _firstUnreadSeq!;
                      if (showUnreadDivider) unreadDividerShown = true;
                      final older = msgIndex + 1 < reversed.length
                          ? reversed[msgIndex + 1]
                          : null;
                      final showDay = older == null ||
                          !_sameDay(older.createdAt, message.createdAt);
                      final sameSender =
                          older != null && older.senderId == message.senderId;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showDay) _daySeparator(message.createdAt),
                          _bubble(
                            message,
                            firstInGroup: showDay || !sameSender,
                            gapBefore: showDay
                                ? 0
                                : (sameSender ? 3 : 8),
                          ),
                          if (showUnreadDivider) _unreadDivider(),
                        ],
                      );
                    },
                      ),
                    ],
                  ),
          ),
          if (_replyingTo != null) _replyBar(),
          _videoJobBar(),
          _outboxBar(),
          _typingBar(),
          _composer(),
        ],
      ),
    );
  }
}


/// نص الرفض اللي المستخدم بيشوفه لخطأ رفع الملف.
///
/// النصوص الجاهزة بتيجي من [MediaService.permanentUploadMessage]، وبنزيد
/// عليها الحالات اللي طبقة التخزين مابتفصّلهاش (الحساب مش مفعّل، والملف
/// اللي مالمسش السيرفر)، وبيفرّق بين حد الفيديو وحد الصور/الملفات.
String uploadFailureText(Object error, {PickedMedia? media}) {
  if (error is MediaStorageFull || error is MediaUploadRejected) {
    return MediaService.permanentUploadMessage(error);
  }
  if (MediaService.isTooLargeError(error)) {
    // السقف بقى واحد (50 ميجا) لكل المسارات: صور، ملفات، فيديو.
    final isVideo = media?.isVideo ?? false;
    return isVideo
        ? 'الفيديو أكبر من 50 ميجا — مش هينفع يتبعت. اختار فيديو أصغر.'
        : 'الملف أكبر من 50 ميجا — مش هينفع يتبعت. اختار ملف أصغر.';
  }
  final raw = mediaErrorRaw(error).toLowerCase();
  if (raw.contains('invite_required')) return 'حسابك لسه مش مفعّل.';
  if (raw.contains('not_found') || raw.contains('404')) {
    return 'الملف مش وصل للسيرفر، جرّب تاني.';
  }
  return 'الرفع فشل، جرّب تاني.';
}

/// نص الخطأ الخام من أي طبقة (ستوريج أو دالة حافة أو غيرها).
String mediaErrorRaw(Object error) {
  if (error is StorageException) {
    return '${error.statusCode ?? ''} ${error.message}';
  }
  if (error is FunctionException) {
    return '${error.status} ${error.details ?? ''}';
  }
  return error.toString();
}

/// حوار تعديل الرسالة. بيملك الـ controller وبيتخلص منه مع نفسه،
/// عشان مفيش controller بيفضل معلّق بعد ما الحوار يتقفل.
class _EditMessageDialog extends StatefulWidget {
  const _EditMessageDialog({required this.initialText});

  final String initialText;

  @override
  State<_EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<_EditMessageDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تعديل الرسالة'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        minLines: 1,
        decoration: const InputDecoration(hintText: 'نص الرسالة'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}


/// لينك موقّع لمرفق + الوقت اللي بعده يبقى مش صالح.



/// صورة مرفق بمفتاح ثابت هو id الرسالة.
///
/// اللينك الموقّع بيتغير كل ساعة، ولو خلّينا المفتاح هو اللينك، كل
/// تجديد معناه تنزيل تاني لنفس الصورة. المفتاح هنا الرسالة، فالتحميل
/// بيحصل مرة واحدة، واللينك الجديد بيستخدم لو الكاش اتفضى.
// مسار تحميل بديل محفوظ للمراجعة، ومش مستخدم في الواجهة دلوقتي
// (الصور بتعدي على CachedMediaImage).
// ignore: unused_element
class _MessageImage extends ImageProvider<_MessageImage> {
  const _MessageImage({required this.messageId, required this.url});

  final String messageId;
  final String url;

  @override
  Future<_MessageImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_MessageImage>(this);

  @override
  ImageStreamCompleter loadImage(_MessageImage key, ImageDecoderCallback decode) {
    // التنزيل الفعلي بيفضل NetworkImage؛ الاختلاف في المفتاح بس.
    final provider = NetworkImage(url);
    return provider.loadImage(provider, decode);
  }

  @override
  bool operator ==(Object other) =>
      other is _MessageImage && other.messageId == messageId;

  @override
  int get hashCode => messageId.hashCode;
}

/// حالة رفع واحد جاري: الاسم والحجم اللي اتبعت من الإجمالي.
class _PendingUpload {
  const _PendingUpload({
    required this.name,
    required this.total,
    required this.sent,
  });

  final String name;
  final int total;
  final int sent;
}
