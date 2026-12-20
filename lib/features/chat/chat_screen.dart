import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/chat_wallpaper_store.dart';
import '../../data/draft_store.dart';
import '../../data/media_cache.dart';
import '../../data/models/chat_wallpaper.dart';
import '../../data/media_service.dart';
import '../../data/typing_service.dart';
import '../../data/outbox.dart';
import '../../data/outbox_flusher.dart';
import '../../data/perf_log.dart';
import '../../data/sticker_store.dart';
import '../../data/voice_service.dart';
import '../../data/notification_service.dart';
import '../../data/permission_service.dart';
import '../../data/local_message_store.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../data/models/message.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../permissions/permission_prompt.dart';
import 'cached_media_image.dart';
import 'chat_wallpaper_layer.dart';
import 'chat_wallpaper_sheet.dart';
import 'sticker_picker_sheet.dart';
import 'voice_waveform.dart';
import 'chat_photo_avatar.dart';
import 'search_messages_sheet.dart';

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

  /// لينكات موقّعة للمرفقات — المفتاح هو id الرسالة مش المسار.
  ///
  /// اللينك الموقّع بيموت بعد ساعة. لو خزّناه بالمفتاح الغلط، الصورة
  /// بتفضل "مكسورة" لحد ما الشات يتقفل ويتفتح. فبنخزّن وقت الانتهاء
  /// مع اللينك، وبنجدده قبل ما يموت.
  final Map<String, _SignedMedia> _signedUrls = <String, _SignedMedia>{};

  bool _sendingMedia = false;

  /// أعلى رقم قرأه الطرف التاني — علامة القراءة (✓✓ سماوي) بتتحدد بيه.
  int _readCeiling = 0;
  Timer? _tickTimer;

  /// مؤشر الكتابة: آخر إشارة وصلت من كل عضو + تنضيف القديم.
  final TypingService _typing = TypingService();
  final Map<String, DateTime> _typers = <String, DateTime>{};
  StreamSubscription<TypingEvent>? _typingSub;
  StreamSubscription<int>? _receiptSub;
  Timer? _typingSweep;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  /// إشارة الكتابة بتتبعت كل 3 ثواني بالكتير، ومبتختفيش قبل 5 ثواني،
  /// عشان ما نغرقش القناة بإشارة مع كل حرف.
  static const Duration _typingThrottle = Duration(seconds: 3);
  static const Duration _typingLifetime = Duration(seconds: 5);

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
  StreamSubscription<String>? _reactionSub;
  Timer? _reactionRefresh;

  /// الإمبوجيهات المتاحة للرد السريع.
  static const List<String> _reactionEmojis = <String>['❤️', '👍', '😂', '😮', '😢', '🙏'];
  bool _photoChanged = false;

  /// رسايل المحادثة دي المستنية النت.
  int _outboxCount = 0;
  String? _playingVoiceUrl;

  /// هل احنا في آخر المحادثة؟ (القائمة معكوسة: 0 = الأحدث)
  bool _atBottom = true;

  /// أقصى عدد رسائل بنحتفظ بيها في الذاكرة للشات المفتوح.
  static const int _maxHeld = 300;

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
    // علامة القراءة بتتأخر عن الرسالة (الطرف التاني بيفتح الشات بعدها)،
    // فبنعيد السؤال كل شوية بسيط بدل ما نستنى حدث مش موجود.
    _tickTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(_refreshReadCeiling());
    });
    _typingSub = _typing.watch(widget.chat.id).listen((event) {
      if (!mounted) return;
      setState(() => _typers[event.userId] = event.at);
    });
    _receiptSub = _typing.receipts.listen((seq) {
      // في الجروب الإشارة دي بتيجي من عضو واحد، والقاعدة إن العلامة
      // بتتحول بس لما أقل رقم بين الباقيين يعدّي الرسالة — فبنسيبها
      // للسؤال الدوري اللي بيحسب الأقل.
      if (widget.chat.isGroup) return;
      if (!mounted || seq <= _readCeiling) return;
      setState(() => _readCeiling = seq);
    });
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

  @override
  void dispose() {
    _draftTimer?.cancel();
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
    _typingSweep?.cancel();
    _recTimer?.cancel();
    unawaited(VoiceService.instance.cancel());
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
  @override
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

  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _listen();
      unawaited(_flushOutbox());
      // مش بنعتمد على FCM لوحده: بنسحب أي رسالة بعد آخر seq عندنا.
      unawaited(_syncAfterResume());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      unawaited(_flushRead());
      _stopListening();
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
    }
    // القائمة معكوسة: آخر الشاشة = أقدم الرسايل
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _loadOlder();
    }
  }

  Future<void> _boot() async {
    final bootStarted = DateTime.now();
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
        unawaited(_store.save(widget.chat.id, _visible()));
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
        _scheduleRead();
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
  }

  // شبكة الأمان: لو قناة الـ realtime ماتت (نت فصل ورجع، السيرفر قطع الاتصال)
  // مفيش إشارة بتيجي، فبنسأل الداتابيز كل 30 ثانية لو فيه جديد.
  void _startCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_catchUp()),
    );
  }

  void _stopCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = null;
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
    final lost = pending.where((e) => e.lostFile).toList();
    if (lost.isEmpty) return;
    setState(() {
      for (final item in lost) {
        final id = 'lost-${item.clientMsgId}';
        if (_outgoing.any((m) => m.id == id)) continue;
        _outgoing.add(ChatMessage(
          id: id,
          chatId: widget.chat.id,
          seq: _localSeq(),
          senderId: widget.me.id,
          content: 'الملف ده ضاع من الجهاز قبل ما يتبعت. ابعته تاني.',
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
    setState(() => _outboxCount = pending.length);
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
  Future<void> _loadReactions() async {
    final ids = _visible().map((m) => m.id).toList();
    if (ids.isEmpty) return;
    try {
      final map = await widget.repository.loadReactions(
        chatId: widget.chat.id,
        messageIds: ids,
      );
      if (!mounted) return;
      setState(() => _reactions = map);
    } catch (_) {
      // الترحيل لسه ما اتطبقش — الشات شغال من غير ردود
    }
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
        : newest.isFile
            ? (newest.attachmentName ?? 'ملف')
            : newest.isVoice
                ? 'رسالة صوتية'
                : newest.content;
    return Material(
      color: Tokens.surface2,
      child: InkWell(
        onTap: () => _jumpToSeq(seq: newest.seq, messageId: newest.id),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: Tokens.s16,
            vertical: Tokens.s8,
          ),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Tokens.borderSubtle),
            ),
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.push_pin_outlined, size: 16, color: Tokens.accentCyan),
              const SizedBox(width: Tokens.s8),
              Expanded(
                child: Text(
                  label.isEmpty ? 'رسالة مثبتة' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tokens.caption.copyWith(color: Tokens.textUnreadPreview),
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

  List<ChatMessage> _visible() {
    final list = _bySeq.values.where((m) => !m.isDeleted).toList()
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

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;

    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }

    final replyTo = _replyingTo?.id;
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
      clientMsgId: clientId,
      localStatus: MessageStatus.sending,
    );
    setState(() {
      _outgoing.insert(0, optimistic);
      _input.clear();
      _replyingTo = null;
    });
    _lastSavedDraft = '';
    unawaited(_drafts.clear(widget.chat.id));
    if (_scroll.hasClients) _scroll.jumpTo(0);

    try {
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: text,
        clientMsgId: clientId,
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
        await Outbox.instance.enqueue(OutboxItem(
          clientMsgId: clientId,
          chatId: widget.chat.id,
          text: text,
          createdAt: optimistic.createdAt,
          replyTo: replyTo,
        ));
        if (!mounted) return;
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
      await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: 'edit-${message.id}-${DateTime.now().millisecondsSinceEpoch}',
        chatId: widget.chat.id,
        text: result,
        createdAt: DateTime.now(),
        kind: 'edit',
        messageId: message.id,
      ));
      if (!mounted) return;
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
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Tokens.s16,
                  vertical: Tokens.s8,
                ),
                child: Wrap(
                  spacing: Tokens.s8,
                  children: _reactionEmojis.map((emoji) {
                    final mine = _reactions[message.id]?.mine == emoji;
                    return InkWell(
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _react(message, emoji);
                      },
                      borderRadius: BorderRadius.circular(Tokens.rPill),
                      child: Container(
                        padding: const EdgeInsets.all(Tokens.s6),
                        decoration: BoxDecoration(
                          color: mine ? Tokens.accentCyanSoft : Colors.transparent,
                          borderRadius: BorderRadius.circular(Tokens.rPill),
                        ),
                        child: Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    );
                  }).toList(),
                ),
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

  String _clock(DateTime at) {
    final local = at.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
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

  Future<String?> _urlFor(ChatMessage message) async {
    final path = message.attachmentPath;
    if (path == null) return null;

    final cached = _signedUrls[message.id];
    final now = DateTime.now();
    if (cached != null && cached.url != null && cached.expiresAt.isAfter(now)) {
      return cached.url;
    }

    final url = await MediaService.instance.signedUrl(path);
    _signedUrls[message.id] = _SignedMedia(
      url: url,
      expiresAt: now.add(const Duration(minutes: 55)),
    );
    return url;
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

  Widget _replyQuote(ChatMessage message) {
    final original = _byId(message.replyTo ?? '');
    String text;
    if (original == null) {
      text = 'رسالة مش موجودة';
    } else if (original.isDeleted) {
      text = 'رسالة محذوفة';
    } else if (original.isImage) {
      text = 'صورة';
    } else if (original.isFile) {
      text = original.attachmentName ?? 'ملف';
    } else {
      text = original.content;
    }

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
      child: Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(6),
          border: const Border(right: BorderSide(color: AppTheme.seed, width: 3)),
        ),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
        ),
      ),
    );
  }

  /// مرفق اتشال من التخزين: بديل هادي بدل صورة مكسورة أو حلقة تحميل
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
    return ClipRRect(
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
          child: CachedMediaImage(
        path: path,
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
    final file = await MediaCache.instance.get(path);
    if (!mounted || file == null) return;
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
              child: Center(child: Image.file(file)),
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
          const Icon(Icons.insert_drive_file_outlined, size: 26, color: AppTheme.seed),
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
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMain,
                  ),
                ),
                Text(
                  _humanSize(message.attachmentSize),
                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
              ],
            ),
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
    } else if (target.isFile) {
      text = target.attachmentName ?? 'ملف';
    } else {
      text = target.content;
    }
    return Container(
      width: double.infinity,
      color: AppTheme.canvas,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        children: [
          const Icon(Icons.reply_outlined, size: 18, color: AppTheme.seed),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'رد على ${widget.chat.nameOf(target.senderId)}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.seed),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _replyingTo = null),
            icon: const Icon(Icons.close, size: 18),
            color: AppTheme.textMuted,
          ),
        ],
      ),
    );
  }

  void _showAttachSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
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
    );
  }

  Future<void> _pickAndSend({required bool image}) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    // إذن الصور بيتطلب لحظة الإرسال، ومش بيظهر أصلاً على أندرويد 13+
    // لأن منتقي الصور بتاع النظام مش محتاج إذن.
    if (image) {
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
          ? await MediaService.instance.pickImage()
          : await MediaService.instance.pickFile();
    } on UnsupportedMediaType {
      _toast('النوع ده مش مدعوم. المسموح: صور، PDF، Word، Excel، نص، وصوت.');
      return;
    } catch (_) {
      _toast('مش قادر أفتح الملفات');
      return;
    }
    if (media == null) return;
    await _sendMedia(media);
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
    await Outbox.instance.enqueue(OutboxItem(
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

  Future<void> _sendMedia(PickedMedia media) async {
    if (_sendingMedia) return;
    final replyTo = _replyingTo?.id;
    setState(() => _sendingMedia = true);
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
      );
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: media.isImage ? 'صورة' : media.name,
        clientMsgId: newClientMessageId(),
        type: media.isImage ? 'image' : 'file',
        metadata: media.toMetadata(path),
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
      if (_isOfflineError(e)) {
        await _queueMedia(
          file: media.file,
          name: media.name,
          mime: media.mime,
          size: media.size,
          isImage: media.isImage,
          text: media.isImage ? 'صورة' : media.name,
          type: media.isImage ? 'image' : 'file',
          replyTo: replyTo,
        );
      } else {
        _toast('مش قادر أرفع الملف — ${AuthService.arabicError(e)}');
      }
    } finally {
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  bool _sameDay(DateTime a, DateTime b) {
    final x = a.toLocal();
    final y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  Widget _daySeparator(DateTime at) {
    final local = at.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    final String label;
    if (diff == 0) {
      label = 'اليوم';
    } else if (diff == 1) {
      label = 'أمس';
    } else {
      label = '${local.day}/${local.month}/${local.year}';
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: Tokens.s8),
      padding: const EdgeInsets.symmetric(horizontal: Tokens.s12, vertical: Tokens.s4),
      decoration: BoxDecoration(
        color: Tokens.surface2,
        borderRadius: BorderRadius.circular(Tokens.rPill),
        border: Border.all(color: Tokens.borderSubtle),
      ),
      child: Text(label, style: Tokens.caption),
    );
  }

  /// علامة الحالة لرسايلي: ساعة (بتتبعت)، شرطة (وصلت)، علامتين (اتقرت)،
  /// أو علامة خطأ تدوس عليها تحاول تاني.
  Widget _tick(ChatMessage message) {
    switch (message.localStatus) {
      case MessageStatus.sending:
        return const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Icon(Icons.schedule_rounded, size: 13, color: Tokens.tickSent),
        );
      case MessageStatus.failed:
        return const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Icon(
            Icons.error_outline_rounded,
            size: 14,
            color: Color(0xFFFF6B6B),
          ),
        );
      case MessageStatus.sent:
      case null:
        final read = message.seq <= _readCeiling;
        return Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Icon(
            read ? Icons.done_all_rounded : Icons.done_rounded,
            size: 14,
            color: read ? Tokens.tickRead : Tokens.tickSent,
          ),
        );
    }
  }

  /// نص الرسالة، ومعاه "اقرأ المزيد" لو طويلة.
  ///
  /// الرسالة الطويلة كانت بتاخد الشاشة كلها في فقاعة واحدة، وده بيخلي
  /// المحادثة صعبة تتابع.
  Widget _messageText(ChatMessage message) {
    final text = message.content;
    const style = TextStyle(fontSize: 15, height: 1.45, color: AppTheme.textMain);
    final long = text.length > 700 || '\n'.allMatches(text).length > 10;
    final expanded = _expandedMessages.contains(message.id);
    if (!long || expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(text, style: style),
          if (long)
            GestureDetector(
              onTap: () => setState(() => _expandedMessages.remove(message.id)),
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'اقرأ أقل',
                  style: Tokens.caption.copyWith(color: Tokens.accentCyan),
                ),
              ),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          text,
          style: style,
          maxLines: 10,
          overflow: TextOverflow.ellipsis,
        ),
        GestureDetector(
          onTap: () => setState(() => _expandedMessages.add(message.id)),
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'اقرأ المزيد',
              style: Tokens.caption.copyWith(color: Tokens.accentCyan),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bubble(ChatMessage message) {
    final mine = message.senderId == widget.me.id;
    final showName = widget.chat.isGroup && !mine;

    // سحب لليمين على الرسالة = رد عليها، زي واتساب.
    double dragDx = 0;
    return Align(
      // direction-aware: في العربي بيتقلب لوحده
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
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
        onLongPress:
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
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          decoration: BoxDecoration(
            color: mine ? Tokens.accentCyanSurface : Tokens.surface2,
            border: Border.all(
              color: _highlightedMessageId == message.id
                  ? Tokens.accentCyan
                  : (mine ? Tokens.accentCyanBorder : Tokens.borderSubtle),
              width: _highlightedMessageId == message.id ? 2 : 1,
            ),
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(Tokens.rBubble),
              topEnd: const Radius.circular(Tokens.rBubble),
              bottomStart: Radius.circular(mine ? Tokens.rBubble : Tokens.rBubbleTail),
              bottomEnd: Radius.circular(mine ? Tokens.rBubbleTail : Tokens.rBubble),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showName)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    widget.chat.nameOf(message.senderId),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.seed,
                    ),
                  ),
                ),
              if (message.replyTo != null) _replyQuote(message),
              if (message.isSticker) _stickerBubble(message),
              if (message.isImage) _imageBubble(message),
              if (message.isFile) _fileBubble(message),
              if (message.isVoice) _voiceBubble(message),
              if (!message.isImage &&
                  !message.isFile &&
                  !message.isVoice &&
                  !message.isSticker)
                _messageText(message),
              if ((_reactions[message.id]?.counts.isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: Tokens.s4),
                  child: Wrap(
                    spacing: Tokens.s4,
                    children: _reactions[message.id]!.counts.entries.map((e) {
                      final mine = _reactions[message.id]?.mine == e.key;
                      return GestureDetector(
                        onTap: () => _react(message, e.key),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Tokens.s6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: mine ? Tokens.accentCyanSoft : Tokens.surface3,
                            borderRadius: BorderRadius.circular(Tokens.rPill),
                            border: Border.all(
                              color: mine ? Tokens.accentCyanBorder : Tokens.borderSubtle,
                            ),
                          ),
                          child: Text(
                            '${e.key} ${e.value}',
                            style: Tokens.caption.copyWith(
                              color: mine ? Tokens.accentCyan : Tokens.textUnreadPreview,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.editedAt != null)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Text(
                        'معدّلة',
                        style: TextStyle(fontSize: 10, color: AppTheme.textMuted),
                      ),
                    ),
                  Text(
                    _clock(message.createdAt),
                    style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                  ),
                  if (mine) _tick(message),
                ],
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
      // سقف دقيقتين — أطول من كده مش رسالة، وده بيحمي التخزين
      if (_recSeconds >= 120) unawaited(_finishRecording());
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
      }
    } catch (e) {
      if (!mounted) return;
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
    // الفويس بيتشغّل من الملف المحلي: أول مرة بيتنزّل، وبعدها فوري بدون نت.
    final file = await MediaCache.instance.get(path);
    if (file == null || !mounted) return;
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

  String _durationLabel(int seconds) {
    final m = seconds ~/ 60;
    final sec = seconds % 60;
    return '$m:${sec.toString().padLeft(2, '0')}';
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
                  ? _durationLabel(VoiceService.instance.position.inSeconds)
                  : _durationLabel(message.voiceSeconds),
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
    return Container(
      color: Tokens.canvas,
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
                  color: Tokens.surface2,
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
                      'بنسجل ${_durationLabel(_recSeconds)}',
                      style: Tokens.label.copyWith(color: Tokens.textPrimary),
                    ),
                    const Spacer(),
                    Text(
                      'دقيقتين بالكتير',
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

  Widget _outboxBar() {
    if (_outboxCount <= 0) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(
        right: Tokens.s20,
        left: Tokens.s20,
        bottom: Tokens.s4,
      ),
      child: Row(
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
    );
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
        style: Tokens.caption.copyWith(color: Tokens.accentCyan),
      ),
    );
  }

  Widget _composer() {
    if (!widget.chat.canWrite) {
      return Container(
        width: double.infinity,
        color: AppTheme.canvas,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: const SafeArea(
          top: false,
          child: Text(
            'انت قارئ في المجموعة دي — تقدر تقرأ بس.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
        ),
      );
    }

    if (_recording) return _recordingBar();

    return Container(
      color: Tokens.canvas,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              onPressed: _sendingMedia ? null : _showAttachSheet,
              icon: _sendingMedia
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_circle_outline, size: 26),
              color: AppTheme.seed,
            ),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Tokens.surface2,
                  borderRadius: BorderRadius.circular(Tokens.rComposer),
                  border: Border.all(color: Tokens.borderSubtle),
                ),
                padding: const EdgeInsets.symmetric(horizontal: Tokens.s16),
                child: TextField(
                  controller: _input,
                  onChanged: (_) {
                    _signalTyping();
                    _saveDraftSoon();
                  },
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  style: Tokens.body,
                  decoration: InputDecoration(
                    hintText: 'اكتب رسالة...',
                    hintStyle: Tokens.body.copyWith(color: Tokens.textSecondary),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: Tokens.s12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              height: 48,
              width: 40,
              child: IconButton(
                tooltip: 'رسالة صوتية',
                onPressed: _sendingVoice ? null : _startRecording,
                icon: const Icon(Icons.mic_none_rounded, size: 24),
                color: Tokens.accentCyan,
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              height: 48,
              width: 48,
              child: ElevatedButton(
                onPressed: _send,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                  minimumSize: const Size(48, 48),
                ),
                // مفيش قفل عام على الإرسال: كل رسالة ليها client_msg_id
                // وحالتها، فإرسال تاني مش لازم يستنى الأول.
                child: const Icon(Icons.send_rounded, size: 22),
              ),
            ),
          ],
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
    final title = _titleOverride ?? widget.chat.titleFor(widget.me.id);
    final selecting = _selection.isNotEmpty;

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
      appBar: AppBar(
        // وضع التحديد: العدد بدل العنوان، والأفعال بدل القائمة.
        leading: selecting
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(_selection.clear),
              )
            : (widget.chat.isGroup
            ? Padding(
                padding: const EdgeInsets.all(8),
                child: ChatPhotoAvatar(
                  path: _photoChanged ? _photoOverride : widget.chat.photoUrl,
                  radius: 18,
                  fallback: const Icon(Icons.groups, color: Tokens.accentCyan, size: 20),
                ),
              )
            : null),
        title: selecting
            ? Text('${_selection.length} محدد')
            : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            if (widget.chat.isGroup)
              Text(
                '${widget.chat.members.length} أعضاء',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
          ],
        ),
        actions: [
          if (selecting) ...<Widget>[
            IconButton(
              tooltip: 'نسخ',
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: _copySelection,
            ),
            IconButton(
              tooltip: 'حفظ',
              icon: const Icon(Icons.star_border),
              onPressed: _starSelection,
            ),
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline),
              onPressed: _deleteSelection,
            ),
          ],
          if (!selecting && widget.chat.isGroup)
            IconButton(
              tooltip: 'الأعضاء',
              icon: const Icon(Icons.group_outlined),
              onPressed: _showMembers,
            ),
          IconButton(
            tooltip: 'دوّر في الشات',
            icon: const Icon(Icons.search),
            onPressed: _openSearch,
          ),
          PopupMenuButton<String>(
            icon: Icon(
              _flags.muted ? Icons.notifications_off_outlined : Icons.more_vert,
              color: _flags.muted ? Tokens.accentCyan : null,
            ),
            onSelected: _chatMenu,
            itemBuilder: (_) => [
              if (!_flags.muted) ...[
                const PopupMenuItem<String>(value: 'mute8', child: Text('اكتم 8 ساعات')),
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
                value: 'clear',
                child: Text('امسح المحادثة عندي'),
              ),
            ],
          ),
        ],
      ),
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
            child: reversed.isEmpty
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
                    padding: const EdgeInsets.symmetric(vertical: Tokens.s10),
                    itemCount: reversed.length,
                    itemBuilder: (_, index) {
                      final message = reversed[index];
                      final older =
                          index + 1 < reversed.length ? reversed[index + 1] : null;
                      final showDay = older == null ||
                          !_sameDay(older.createdAt, message.createdAt);
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showDay) _daySeparator(message.createdAt),
                          _bubble(message),
                          // القايمة معكوسة: الفاصل بيتحط **تحت** آخر رسالة
                          // مقروءة، يعني فوق أول رسالة جديدة.
                          if (_firstUnreadSeq != null &&
                              message.seq < _firstUnreadSeq! &&
                              (older == null || older.seq < _firstUnreadSeq!))
                            _unreadDivider(),
                        ],
                      );
                    },
                      ),
                    ],
                  ),
          ),
          if (_replyingTo != null) _replyBar(),
          _outboxBar(),
          _typingBar(),
          _composer(),
        ],
      ),
    );
  }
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
class _SignedMedia {
  const _SignedMedia({required this.url, required this.expiresAt});

  final String? url;
  final DateTime expiresAt;
}


/// صورة مرفق بمفتاح ثابت هو id الرسالة.
///
/// اللينك الموقّع بيتغير كل ساعة، ولو خلّينا المفتاح هو اللينك، كل
/// تجديد معناه تنزيل تاني لنفس الصورة. المفتاح هنا الرسالة، فالتحميل
/// بيحصل مرة واحدة، واللينك الجديد بيستخدم لو الكاش اتفضى.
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
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/chat_wallpaper_store.dart';
import '../../data/draft_store.dart';
import '../../data/media_cache.dart';
import '../../data/models/chat_wallpaper.dart';
import '../../data/media_service.dart';
import '../../data/typing_service.dart';
import '../../data/outbox.dart';
import '../../data/outbox_flusher.dart';
import '../../data/perf_log.dart';
import '../../data/sticker_store.dart';
import '../../data/voice_service.dart';
import '../../data/notification_service.dart';
import '../../data/local_message_store.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../data/models/message.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import 'cached_media_image.dart';
import 'chat_wallpaper_layer.dart';
import 'chat_wallpaper_sheet.dart';
import 'sticker_picker_sheet.dart';
import 'voice_waveform.dart';
import 'chat_photo_avatar.dart';
import 'search_messages_sheet.dart';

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

  /// لينكات موقّعة للمرفقات — المفتاح هو id الرسالة مش المسار.
  ///
  /// اللينك الموقّع بيموت بعد ساعة. لو خزّناه بالمفتاح الغلط، الصورة
  /// بتفضل "مكسورة" لحد ما الشات يتقفل ويتفتح. فبنخزّن وقت الانتهاء
  /// مع اللينك، وبنجدده قبل ما يموت.
  final Map<String, _SignedMedia> _signedUrls = <String, _SignedMedia>{};

  bool _sendingMedia = false;

  /// أعلى رقم قرأه الطرف التاني — علامة القراءة (✓✓ سماوي) بتتحدد بيه.
  int _readCeiling = 0;
  Timer? _tickTimer;

  /// مؤشر الكتابة: آخر إشارة وصلت من كل عضو + تنضيف القديم.
  final TypingService _typing = TypingService();
  final Map<String, DateTime> _typers = <String, DateTime>{};
  StreamSubscription<TypingEvent>? _typingSub;
  StreamSubscription<int>? _receiptSub;
  Timer? _typingSweep;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  /// إشارة الكتابة بتتبعت كل 3 ثواني بالكتير، ومبتختفيش قبل 5 ثواني،
  /// عشان ما نغرقش القناة بإشارة مع كل حرف.
  static const Duration _typingThrottle = Duration(seconds: 3);
  static const Duration _typingLifetime = Duration(seconds: 5);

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
  StreamSubscription<String>? _reactionSub;
  Timer? _reactionRefresh;

  /// الإمبوجيهات المتاحة للرد السريع.
  static const List<String> _reactionEmojis = <String>['❤️', '👍', '😂', '😮', '😢', '🙏'];
  bool _photoChanged = false;

  /// رسايل المحادثة دي المستنية النت.
  int _outboxCount = 0;
  String? _playingVoiceUrl;

  /// هل احنا في آخر المحادثة؟ (القائمة معكوسة: 0 = الأحدث)
  bool _atBottom = true;

  /// أقصى عدد رسائل بنحتفظ بيها في الذاكرة للشات المفتوح.
  static const int _maxHeld = 300;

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
    // علامة القراءة بتتأخر عن الرسالة (الطرف التاني بيفتح الشات بعدها)،
    // فبنعيد السؤال كل شوية بسيط بدل ما نستنى حدث مش موجود.
    _tickTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(_refreshReadCeiling());
    });
    _typingSub = _typing.watch(widget.chat.id).listen((event) {
      if (!mounted) return;
      setState(() => _typers[event.userId] = event.at);
    });
    _receiptSub = _typing.receipts.listen((seq) {
      // في الجروب الإشارة دي بتيجي من عضو واحد، والقاعدة إن العلامة
      // بتتحول بس لما أقل رقم بين الباقيين يعدّي الرسالة — فبنسيبها
      // للسؤال الدوري اللي بيحسب الأقل.
      if (widget.chat.isGroup) return;
      if (!mounted || seq <= _readCeiling) return;
      setState(() => _readCeiling = seq);
    });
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

  @override
  void dispose() {
    _draftTimer?.cancel();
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
    _typingSweep?.cancel();
    _recTimer?.cancel();
    unawaited(VoiceService.instance.cancel());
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
  @override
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

  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _listen();
      unawaited(_flushOutbox());
      // مش بنعتمد على FCM لوحده: بنسحب أي رسالة بعد آخر seq عندنا.
      unawaited(_syncAfterResume());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      unawaited(_flushRead());
      _stopListening();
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
    }
    // القائمة معكوسة: آخر الشاشة = أقدم الرسايل
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _loadOlder();
    }
  }

  Future<void> _boot() async {
    final bootStarted = DateTime.now();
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
        unawaited(_store.save(widget.chat.id, _visible()));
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
        _scheduleRead();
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
  }

  // شبكة الأمان: لو قناة الـ realtime ماتت (نت فصل ورجع، السيرفر قطع الاتصال)
  // مفيش إشارة بتيجي، فبنسأل الداتابيز كل 30 ثانية لو فيه جديد.
  void _startCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_catchUp()),
    );
  }

  void _stopCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = null;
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
    final lost = pending.where((e) => e.lostFile).toList();
    if (lost.isEmpty) return;
    setState(() {
      for (final item in lost) {
        final id = 'lost-${item.clientMsgId}';
        if (_outgoing.any((m) => m.id == id)) continue;
        _outgoing.add(ChatMessage(
          id: id,
          chatId: widget.chat.id,
          seq: _localSeq(),
          senderId: widget.me.id,
          content: 'الملف ده ضاع من الجهاز قبل ما يتبعت. ابعته تاني.',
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
    setState(() => _outboxCount = pending.length);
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
  Future<void> _loadReactions() async {
    final ids = _visible().map((m) => m.id).toList();
    if (ids.isEmpty) return;
    try {
      final map = await widget.repository.loadReactions(
        chatId: widget.chat.id,
        messageIds: ids,
      );
      if (!mounted) return;
      setState(() => _reactions = map);
    } catch (_) {
      // الترحيل لسه ما اتطبقش — الشات شغال من غير ردود
    }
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
        : newest.isFile
            ? (newest.attachmentName ?? 'ملف')
            : newest.isVoice
                ? 'رسالة صوتية'
                : newest.content;
    return Material(
      color: Tokens.surface2,
      child: InkWell(
        onTap: () => _jumpToSeq(seq: newest.seq, messageId: newest.id),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: Tokens.s16,
            vertical: Tokens.s8,
          ),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Tokens.borderSubtle),
            ),
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.push_pin_outlined, size: 16, color: Tokens.accentCyan),
              const SizedBox(width: Tokens.s8),
              Expanded(
                child: Text(
                  label.isEmpty ? 'رسالة مثبتة' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tokens.caption.copyWith(color: Tokens.textUnreadPreview),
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

  List<ChatMessage> _visible() {
    final list = _bySeq.values.where((m) => !m.isDeleted).toList()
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

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;

    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }

    final replyTo = _replyingTo?.id;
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
      clientMsgId: clientId,
      localStatus: MessageStatus.sending,
    );
    setState(() {
      _outgoing.insert(0, optimistic);
      _input.clear();
      _replyingTo = null;
    });
    _lastSavedDraft = '';
    unawaited(_drafts.clear(widget.chat.id));
    if (_scroll.hasClients) _scroll.jumpTo(0);

    try {
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: text,
        clientMsgId: clientId,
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
        await Outbox.instance.enqueue(OutboxItem(
          clientMsgId: clientId,
          chatId: widget.chat.id,
          text: text,
          createdAt: optimistic.createdAt,
          replyTo: replyTo,
        ));
        if (!mounted) return;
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
      await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: 'edit-${message.id}-${DateTime.now().millisecondsSinceEpoch}',
        chatId: widget.chat.id,
        text: result,
        createdAt: DateTime.now(),
        kind: 'edit',
        messageId: message.id,
      ));
      if (!mounted) return;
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
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Tokens.s16,
                  vertical: Tokens.s8,
                ),
                child: Wrap(
                  spacing: Tokens.s8,
                  children: _reactionEmojis.map((emoji) {
                    final mine = _reactions[message.id]?.mine == emoji;
                    return InkWell(
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _react(message, emoji);
                      },
                      borderRadius: BorderRadius.circular(Tokens.rPill),
                      child: Container(
                        padding: const EdgeInsets.all(Tokens.s6),
                        decoration: BoxDecoration(
                          color: mine ? Tokens.accentCyanSoft : Colors.transparent,
                          borderRadius: BorderRadius.circular(Tokens.rPill),
                        ),
                        child: Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    );
                  }).toList(),
                ),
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

  String _clock(DateTime at) {
    final local = at.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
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

  Future<String?> _urlFor(ChatMessage message) async {
    final path = message.attachmentPath;
    if (path == null) return null;

    final cached = _signedUrls[message.id];
    final now = DateTime.now();
    if (cached != null && cached.url != null && cached.expiresAt.isAfter(now)) {
      return cached.url;
    }

    final url = await MediaService.instance.signedUrl(path);
    _signedUrls[message.id] = _SignedMedia(
      url: url,
      expiresAt: now.add(const Duration(minutes: 55)),
    );
    return url;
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

  Widget _replyQuote(ChatMessage message) {
    final original = _byId(message.replyTo ?? '');
    String text;
    if (original == null) {
      text = 'رسالة مش موجودة';
    } else if (original.isDeleted) {
      text = 'رسالة محذوفة';
    } else if (original.isImage) {
      text = 'صورة';
    } else if (original.isFile) {
      text = original.attachmentName ?? 'ملف';
    } else {
      text = original.content;
    }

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
      child: Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(6),
          border: const Border(right: BorderSide(color: AppTheme.seed, width: 3)),
        ),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
        ),
      ),
    );
  }

  /// مرفق اتشال من التخزين: بديل هادي بدل صورة مكسورة أو حلقة تحميل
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
    return ClipRRect(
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
          child: CachedMediaImage(
        path: path,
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
    final file = await MediaCache.instance.get(path);
    if (!mounted || file == null) return;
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
              child: Center(child: Image.file(file)),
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
          const Icon(Icons.insert_drive_file_outlined, size: 26, color: AppTheme.seed),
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
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMain,
                  ),
                ),
                Text(
                  _humanSize(message.attachmentSize),
                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
              ],
            ),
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
    } else if (target.isFile) {
      text = target.attachmentName ?? 'ملف';
    } else {
      text = target.content;
    }
    return Container(
      width: double.infinity,
      color: AppTheme.canvas,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        children: [
          const Icon(Icons.reply_outlined, size: 18, color: AppTheme.seed),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'رد على ${widget.chat.nameOf(target.senderId)}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.seed),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _replyingTo = null),
            icon: const Icon(Icons.close, size: 18),
            color: AppTheme.textMuted,
          ),
        ],
      ),
    );
  }

  void _showAttachSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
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
    );
  }

  Future<void> _pickAndSend({required bool image}) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    PickedMedia? media;
    try {
      media = image
          ? await MediaService.instance.pickImage()
          : await MediaService.instance.pickFile();
    } on UnsupportedMediaType {
      _toast('النوع ده مش مدعوم. المسموح: صور، PDF، Word، Excel، نص، وصوت.');
      return;
    } catch (_) {
      _toast('مش قادر أفتح الملفات');
      return;
    }
    if (media == null) return;
    await _sendMedia(media);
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
    await Outbox.instance.enqueue(OutboxItem(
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

  Future<void> _sendMedia(PickedMedia media) async {
    if (_sendingMedia) return;
    final replyTo = _replyingTo?.id;
    setState(() => _sendingMedia = true);
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
      );
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: media.isImage ? 'صورة' : media.name,
        clientMsgId: newClientMessageId(),
        type: media.isImage ? 'image' : 'file',
        metadata: media.toMetadata(path),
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
      if (_isOfflineError(e)) {
        await _queueMedia(
          file: media.file,
          name: media.name,
          mime: media.mime,
          size: media.size,
          isImage: media.isImage,
          text: media.isImage ? 'صورة' : media.name,
          type: media.isImage ? 'image' : 'file',
          replyTo: replyTo,
        );
      } else {
        _toast('مش قادر أرفع الملف — ${AuthService.arabicError(e)}');
      }
    } finally {
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  bool _sameDay(DateTime a, DateTime b) {
    final x = a.toLocal();
    final y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  Widget _daySeparator(DateTime at) {
    final local = at.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    final String label;
    if (diff == 0) {
      label = 'اليوم';
    } else if (diff == 1) {
      label = 'أمس';
    } else {
      label = '${local.day}/${local.month}/${local.year}';
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: Tokens.s8),
      padding: const EdgeInsets.symmetric(horizontal: Tokens.s12, vertical: Tokens.s4),
      decoration: BoxDecoration(
        color: Tokens.surface2,
        borderRadius: BorderRadius.circular(Tokens.rPill),
        border: Border.all(color: Tokens.borderSubtle),
      ),
      child: Text(label, style: Tokens.caption),
    );
  }

  /// علامة الحالة لرسايلي: ساعة (بتتبعت)، شرطة (وصلت)، علامتين (اتقرت)،
  /// أو علامة خطأ تدوس عليها تحاول تاني.
  Widget _tick(ChatMessage message) {
    switch (message.localStatus) {
      case MessageStatus.sending:
        return const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Icon(Icons.schedule_rounded, size: 13, color: Tokens.tickSent),
        );
      case MessageStatus.failed:
        return const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Icon(
            Icons.error_outline_rounded,
            size: 14,
            color: Color(0xFFFF6B6B),
          ),
        );
      case MessageStatus.sent:
      case null:
        final read = message.seq <= _readCeiling;
        return Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Icon(
            read ? Icons.done_all_rounded : Icons.done_rounded,
            size: 14,
            color: read ? Tokens.tickRead : Tokens.tickSent,
          ),
        );
    }
  }

  /// نص الرسالة، ومعاه "اقرأ المزيد" لو طويلة.
  ///
  /// الرسالة الطويلة كانت بتاخد الشاشة كلها في فقاعة واحدة، وده بيخلي
  /// المحادثة صعبة تتابع.
  Widget _messageText(ChatMessage message) {
    final text = message.content;
    const style = TextStyle(fontSize: 15, height: 1.45, color: AppTheme.textMain);
    final long = text.length > 700 || '\n'.allMatches(text).length > 10;
    final expanded = _expandedMessages.contains(message.id);
    if (!long || expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(text, style: style),
          if (long)
            GestureDetector(
              onTap: () => setState(() => _expandedMessages.remove(message.id)),
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'اقرأ أقل',
                  style: Tokens.caption.copyWith(color: Tokens.accentCyan),
                ),
              ),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          text,
          style: style,
          maxLines: 10,
          overflow: TextOverflow.ellipsis,
        ),
        GestureDetector(
          onTap: () => setState(() => _expandedMessages.add(message.id)),
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'اقرأ المزيد',
              style: Tokens.caption.copyWith(color: Tokens.accentCyan),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bubble(ChatMessage message) {
    final mine = message.senderId == widget.me.id;
    final showName = widget.chat.isGroup && !mine;

    // سحب لليمين على الرسالة = رد عليها، زي واتساب.
    double dragDx = 0;
    return Align(
      // direction-aware: في العربي بيتقلب لوحده
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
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
        onLongPress:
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
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          decoration: BoxDecoration(
            color: mine ? Tokens.accentCyanSurface : Tokens.surface2,
            border: Border.all(
              color: _highlightedMessageId == message.id
                  ? Tokens.accentCyan
                  : (mine ? Tokens.accentCyanBorder : Tokens.borderSubtle),
              width: _highlightedMessageId == message.id ? 2 : 1,
            ),
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(Tokens.rBubble),
              topEnd: const Radius.circular(Tokens.rBubble),
              bottomStart: Radius.circular(mine ? Tokens.rBubble : Tokens.rBubbleTail),
              bottomEnd: Radius.circular(mine ? Tokens.rBubbleTail : Tokens.rBubble),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showName)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    widget.chat.nameOf(message.senderId),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.seed,
                    ),
                  ),
                ),
              if (message.replyTo != null) _replyQuote(message),
              if (message.isSticker) _stickerBubble(message),
              if (message.isImage) _imageBubble(message),
              if (message.isFile) _fileBubble(message),
              if (message.isVoice) _voiceBubble(message),
              if (!message.isImage &&
                  !message.isFile &&
                  !message.isVoice &&
                  !message.isSticker)
                _messageText(message),
              if ((_reactions[message.id]?.counts.isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: Tokens.s4),
                  child: Wrap(
                    spacing: Tokens.s4,
                    children: _reactions[message.id]!.counts.entries.map((e) {
                      final mine = _reactions[message.id]?.mine == e.key;
                      return GestureDetector(
                        onTap: () => _react(message, e.key),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Tokens.s6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: mine ? Tokens.accentCyanSoft : Tokens.surface3,
                            borderRadius: BorderRadius.circular(Tokens.rPill),
                            border: Border.all(
                              color: mine ? Tokens.accentCyanBorder : Tokens.borderSubtle,
                            ),
                          ),
                          child: Text(
                            '${e.key} ${e.value}',
                            style: Tokens.caption.copyWith(
                              color: mine ? Tokens.accentCyan : Tokens.textUnreadPreview,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.editedAt != null)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Text(
                        'معدّلة',
                        style: TextStyle(fontSize: 10, color: AppTheme.textMuted),
                      ),
                    ),
                  Text(
                    _clock(message.createdAt),
                    style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                  ),
                  if (mine) _tick(message),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startRecording() async {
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
      // سقف دقيقتين — أطول من كده مش رسالة، وده بيحمي التخزين
      if (_recSeconds >= 120) unawaited(_finishRecording());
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
      }
    } catch (e) {
      if (!mounted) return;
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
    // الفويس بيتشغّل من الملف المحلي: أول مرة بيتنزّل، وبعدها فوري بدون نت.
    final file = await MediaCache.instance.get(path);
    if (file == null || !mounted) return;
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

  String _durationLabel(int seconds) {
    final m = seconds ~/ 60;
    final sec = seconds % 60;
    return '$m:${sec.toString().padLeft(2, '0')}';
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
                  ? _durationLabel(VoiceService.instance.position.inSeconds)
                  : _durationLabel(message.voiceSeconds),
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
    return Container(
      color: Tokens.canvas,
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
                  color: Tokens.surface2,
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
                      'بنسجل ${_durationLabel(_recSeconds)}',
                      style: Tokens.label.copyWith(color: Tokens.textPrimary),
                    ),
                    const Spacer(),
                    Text(
                      'دقيقتين بالكتير',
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

  Widget _outboxBar() {
    if (_outboxCount <= 0) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(
        right: Tokens.s20,
        left: Tokens.s20,
        bottom: Tokens.s4,
      ),
      child: Row(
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
    );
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
        style: Tokens.caption.copyWith(color: Tokens.accentCyan),
      ),
    );
  }

  Widget _composer() {
    if (!widget.chat.canWrite) {
      return Container(
        width: double.infinity,
        color: AppTheme.canvas,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: const SafeArea(
          top: false,
          child: Text(
            'انت قارئ في المجموعة دي — تقدر تقرأ بس.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
        ),
      );
    }

    if (_recording) return _recordingBar();

    return Container(
      color: Tokens.canvas,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              onPressed: _sendingMedia ? null : _showAttachSheet,
              icon: _sendingMedia
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_circle_outline, size: 26),
              color: AppTheme.seed,
            ),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Tokens.surface2,
                  borderRadius: BorderRadius.circular(Tokens.rComposer),
                  border: Border.all(color: Tokens.borderSubtle),
                ),
                padding: const EdgeInsets.symmetric(horizontal: Tokens.s16),
                child: TextField(
                  controller: _input,
                  onChanged: (_) {
                    _signalTyping();
                    _saveDraftSoon();
                  },
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  style: Tokens.body,
                  decoration: InputDecoration(
                    hintText: 'اكتب رسالة...',
                    hintStyle: Tokens.body.copyWith(color: Tokens.textSecondary),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: Tokens.s12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              height: 48,
              width: 40,
              child: IconButton(
                tooltip: 'رسالة صوتية',
                onPressed: _sendingVoice ? null : _startRecording,
                icon: const Icon(Icons.mic_none_rounded, size: 24),
                color: Tokens.accentCyan,
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              height: 48,
              width: 48,
              child: ElevatedButton(
                onPressed: _send,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                  minimumSize: const Size(48, 48),
                ),
                // مفيش قفل عام على الإرسال: كل رسالة ليها client_msg_id
                // وحالتها، فإرسال تاني مش لازم يستنى الأول.
                child: const Icon(Icons.send_rounded, size: 22),
              ),
            ),
          ],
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
    final title = _titleOverride ?? widget.chat.titleFor(widget.me.id);
    final selecting = _selection.isNotEmpty;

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
      appBar: AppBar(
        // وضع التحديد: العدد بدل العنوان، والأفعال بدل القائمة.
        leading: selecting
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(_selection.clear),
              )
            : (widget.chat.isGroup
            ? Padding(
                padding: const EdgeInsets.all(8),
                child: ChatPhotoAvatar(
                  path: _photoChanged ? _photoOverride : widget.chat.photoUrl,
                  radius: 18,
                  fallback: const Icon(Icons.groups, color: Tokens.accentCyan, size: 20),
                ),
              )
            : null),
        title: selecting
            ? Text('${_selection.length} محدد')
            : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            if (widget.chat.isGroup)
              Text(
                '${widget.chat.members.length} أعضاء',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
          ],
        ),
        actions: [
          if (selecting) ...<Widget>[
            IconButton(
              tooltip: 'نسخ',
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: _copySelection,
            ),
            IconButton(
              tooltip: 'حفظ',
              icon: const Icon(Icons.star_border),
              onPressed: _starSelection,
            ),
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline),
              onPressed: _deleteSelection,
            ),
          ],
          if (!selecting && widget.chat.isGroup)
            IconButton(
              tooltip: 'الأعضاء',
              icon: const Icon(Icons.group_outlined),
              onPressed: _showMembers,
            ),
          IconButton(
            tooltip: 'دوّر في الشات',
            icon: const Icon(Icons.search),
            onPressed: _openSearch,
          ),
          PopupMenuButton<String>(
            icon: Icon(
              _flags.muted ? Icons.notifications_off_outlined : Icons.more_vert,
              color: _flags.muted ? Tokens.accentCyan : null,
            ),
            onSelected: _chatMenu,
            itemBuilder: (_) => [
              if (!_flags.muted) ...[
                const PopupMenuItem<String>(value: 'mute8', child: Text('اكتم 8 ساعات')),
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
                value: 'clear',
                child: Text('امسح المحادثة عندي'),
              ),
            ],
          ),
        ],
      ),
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
            child: reversed.isEmpty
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
                    padding: const EdgeInsets.symmetric(vertical: Tokens.s10),
                    itemCount: reversed.length,
                    itemBuilder: (_, index) {
                      final message = reversed[index];
                      final older =
                          index + 1 < reversed.length ? reversed[index + 1] : null;
                      final showDay = older == null ||
                          !_sameDay(older.createdAt, message.createdAt);
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showDay) _daySeparator(message.createdAt),
                          _bubble(message),
                          // القايمة معكوسة: الفاصل بيتحط **تحت** آخر رسالة
                          // مقروءة، يعني فوق أول رسالة جديدة.
                          if (_firstUnreadSeq != null &&
                              message.seq < _firstUnreadSeq! &&
                              (older == null || older.seq < _firstUnreadSeq!))
                            _unreadDivider(),
                        ],
                      );
                    },
                      ),
                    ],
                  ),
          ),
          if (_replyingTo != null) _replyBar(),
          _outboxBar(),
          _typingBar(),
          _composer(),
        ],
      ),
    );
  }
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
class _SignedMedia {
  const _SignedMedia({required this.url, required this.expiresAt});

  final String? url;
  final DateTime expiresAt;
}


/// صورة مرفق بمفتاح ثابت هو id الرسالة.
///
/// اللينك الموقّع بيتغير كل ساعة، ولو خلّينا المفتاح هو اللينك، كل
/// تجديد معناه تنزيل تاني لنفس الصورة. المفتاح هنا الرسالة، فالتحميل
/// بيحصل مرة واحدة، واللينك الجديد بيستخدم لو الكاش اتفضى.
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
