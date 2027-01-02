// ═══════════════════════════════════════════════════════════════════════
// دورة حياة شاشة الشات وإقلاعها — متحرّكة من `chat_screen.dart` **بالحرف**.
//
// الشكل: `part` + `abstract class _ChatBootBase` + `mixin _ChatBoot`.
// الـmixin في مكتبة منفصلة مش بيشوف الـprivate، فالكود لازم يفضل في نفس
// المكتبة. الـbase بيعلن الحقول بإعلاناتها الأصلية والدوال بـsignatures،
// والـmixin بيملك الأجساد زي ما هي.
//
// مفيش منطق جديد هنا. أي إصلاح لاحق = commit لوحده.
// ═══════════════════════════════════════════════════════════════════════
part of 'chat_screen.dart';

/// الحقول والدوال اللي كود الإقلاع بيلمسها.
///
/// الحقول **منقولة بإعلاناتها الأصلية** (نفس الاسم والنوع وقيمة البداية)،
/// والدوال إعلانات مجرّدة بس — أجسادها لسه في `_ChatScreenState`.
///
/// `implements WidgetsBindingObserver, RouteAware` عشان `addObserver(this)`
/// و`routeObserver.subscribe(this)` جوه الـmixin يشوفوا النوع ده صح؛
/// الكلاس الحقيقي لسه بيعمل mixin للاتنين زي ما كان.
abstract class _ChatBootBase extends State<ChatScreen>
    implements WidgetsBindingObserver, RouteAware {

  /// اتشالت صلاحية الوصول للمحادثة (طرد من المجموعة أو حذف المحادثة).
  /// لما تبقى true، الـdispose ما بيحفظش الكاش المحلي تاني: الحفظ كان
  /// بيرجّع رسايل المجموعة اللي اتشال منها المستخدم للقرص بعد ما اتمسحت.
  bool _accessRevoked = false;
  /// هل احنا في آخر المحادثة؟ (القائمة معكوسة: 0 = الأحدث)
  bool _atBottom = true;
  /// الفيديو اللي الشات طلب منه يشتغل تلقائيًا (صامت) لأنه بان في الشاشة.
  String? _autoplayId;
  /// مؤقت التراجع الجماعي: الحذف بيتنفذ بعده لو المستخدم مرجعش.
  Timer? _bulkDeleteTimer;
  /// مرتب بالـseq دايمًا (SplayTreeMap): `_visible()` بتتنادى في `build()`،
  /// وكانت بتعمل `toList()..sort()` على كل الرسايل المحمّلة في كل بناء.
  /// الشات بيتبني مع كل إشارة (رسالة جديدة، كتابة، حضور، رد فعل، علامة
  /// قراءة)، فالترتيب كان بيتكرر عشرات المرات في الثانية على 200 رسالة.
  /// الخريطة المرتّبة بتخلي الترتيب جزء من الإدخال مش شغل في الفريم.
  final SplayTreeMap<int, ChatMessage> _bySeq =
      SplayTreeMap<int, ChatMessage>();
  /// حفظ الكاش على القرص مجمّع.
  ///
  /// قبل كده كل دفعة رسايل كانت بتكتب لحد 300 رسالة في SharedPreferences،
  /// والبلجن بيعيد كتابة ملف الإعدادات كله كل مرة. في محادثة نشطة ده كان
  /// كتابة كاملة مع كل رسالة واصلة.
  Timer? _cacheSaveTimer;
  /// آخر revision محفوظ للمحادثة — بيتقرأ من الكاش وبيتبعت للمزامنة.
  int _cachedRevision = 0;
  Timer? _catchUpTimer;
  final ValueNotifier<ReceiptCeilings> _ceilings =
      ValueNotifier<ReceiptCeilings>(const ReceiptCeilings());
  Timer? _ceilingsDebounce;
  /// آخر `cleared_seq` عرفناه («مسح المحادثة عندي») — أي رسالة تحته ممنوعة
  /// تظهر، سواء جاية من الكاش أو من السيرفر.
  int _clearedSeq = 0;
  /// مؤقّت تجميع إعادات البناء في مرحلة الفتح.
  Timer? _coalesceRebuild;
  /// تركيز حقل الكتابة: الحد بيتحول ذهبي 2 عند التركيز (المواصفة).
  final FocusNode _composerFocus = FocusNode();
  final ValueNotifier<bool> _composerFocused = ValueNotifier<bool>(false);
  /// البيّلة ظاهرة دلوقتي؟ بتظهر مع السكرول وتتلاشى بعد [dayPillHold] من
  /// آخر حركة، عشان ما تفضلش قاعدة فوق الرسايل وهي واقفة.
  final ValueNotifier<bool> _dayPillHeld = ValueNotifier<bool>(false);
  Timer? _dayPillTimer;
  /// الشغل المؤجّل بدأ خلاص.
  bool _deferredStarted = false;
  /// مؤقّت انتظار أول صفحة رسايل قبل ما يبدأ الشغل المؤجّل
  /// (شوف `_maybeStartDeferred`).
  Timer? _deferredWait;
  /// حذف ناعم: الرسالة بتتشال من الشاشة على طول، والنداء للسيرفر بيستنى
  /// مهلة التراجع. لو المستخدم رجعها، مفيش أي حاجة بتوصل للسيرفر.
  final Map<String, Timer> _deleteTimers = <String, Timer>{};
  StreamSubscription<int>? _deliverySub;
  /// إعداد الرسايل المختفية في المحادثة (ثواني). 0 = مقفول.
  late int _disappearingSeconds;
  /// بيتغير لما عضو تاني يغيّر الإعداد (بث على قناة المحادثة).
  StreamSubscription<Map<String, dynamic>>? _disappearingSub;
  /// نسبة تنزيل الميديا اليدوي لكل رسالة.
  ///
  /// Notifier مش حقل في [_manualMedia]: مصدر النسبة بيبلّغ مع كل chunk،
  /// وكل إبلاغ كان بيعمل setState على الشات كله — يعني القايمة كلها
  /// بتتبني آلاف المرات لفيديو واحد. كده الصندوق الصغير هو اللي بيتبني
  /// (نفس علاج [_uploadProgress] في الرفع).
  final Map<String, ValueNotifier<double>> _downloadProgress =
      <String, ValueNotifier<double>>{};
  Timer? _draftTimer;
  /// مسودة الرسالة: بتتحفظ أثناء الكتابة وبتترجع لما الشات يتفتح تاني.
  final DraftStore _drafts = DraftStore();
  /// مؤقت السحب المتواصل: بيتفعّل بس لو دفعة واحدة ضربت السقف وفيه لسه
  /// رسايل مستنية، عشان الفتح ما يتعلّقش على backlog ضخم.
  Timer? _drainTimer;
  String? _error;
  /// مؤقت بيشيل الرسايل اللي عدّى وقتها من الشاشة في لحظتها.
  Timer? _expiryTimer;
  /// ظاهر/مخفي زر «انزل تحت». المسافة محسوبة من أحدث طرف بالقائمة المعكوسة.
  final ValueNotifier<bool> _farFromBottom = ValueNotifier<bool>(false);
  /// اتأكدنا إن أول فريم اترسم.
  bool _firstFramePainted = false;
  /// أول صفحة رسايل وصلت (أو الكاش كان فيه حاجة). قبل كده الشاشة بتبقى
  /// هيكل تحميل، وممنوع تظهر «مفيش رسايل لسه» وهي لسه بتجيب.
  bool _firstPageArrived = false;
  /// أول رسالة ما اتقرتش وأنا بفتح الشات — الفاصل بين المقروء والجديد.
  /// بيتحدد مرة واحدة عند الفتح ويثبت، عشان ما يتحركش تحت إيد المستخدم
  /// وهو بيقرأ.
  int? _firstUnreadSeq;
  /// رسايل وصلت دلوقتي (إرسال أو realtime): بتدخل بحركة، والقديمة لأ.
  /// القيمة = تأخير الحركة (لتدرّج أول دفعة رسايل لما الشات يفتح).
  final Map<String, Duration> _fresh = <String, Duration>{};
  /// فحص صحة القناة كل 5 دقايق: السوكيت ممكن يموت من غير ما يبلّغ (نص
  /// مفتوح)، وساعتها العميل فاكر إنه subscribed ومفيش رسايل بتوصل. في
  /// الحالة السليمة الفحص ده مبيعملش أي نداء شبكة.
  Timer? _healthTimer;
  /// معرّفات الرسايل المخفية عن صاحب الحساب («حذف عندي») في المحادثة دي.
  ///
  /// بتتحمّل من الكاش أول ما الشات يفتح، وبتزيد مع كل إخفاء بينجح. كل
  /// مسار بيحط رسالة في [_bySeq] بيمر على [_put] اللي بيفلترها، و[_visible]
  /// بتفلتر كمان — لأن الإخفاء على السيرفر بيستثني الصف من القراءة، وأي
  /// مسار تاني (بث، نسخة قديمة، RPC) ممكن يرجّعه.
  final Set<String> _hidden = <String>{};
  /// الرسالة اللي رحنا لها دلوقتي — بتتلوّن لحظة عشان المستخدم يشوفها.
  final ValueNotifier<String?> _highlightedMessageId =
      ValueNotifier<String?>(null);
  final TextEditingController _input = TextEditingController();
  String _lastSavedDraft = '';
  /// أحدث seq في الشات.
  int get _latestSeq => _bySeq.isEmpty ? 0 : _bySeq.lastKey()!;
  /// Notifier مش Set عادي: الحضور بيغيّر سطر «متصل الآن» في العنوان بس،
  /// وكان بياخد setState على الشاشة كلها مع كل عضو داخل أو خارج.
  final ValueNotifier<Set<String>> _liveOnline =
      ValueNotifier<Set<String>>(const <String>{});
  /// أعلى seq شفناه — للعدّاد بس.
  int _maxSeenSeq = 0;
  /// استعلام الرسايل طلع (بقى على السلك).
  bool _messagesRequested = false;
  /// رسايل وصلت وأنا مش في آخر القايمة — العدد اللي على زرار النزول.
  int _missedWhileAway = 0;
  /// عدد الصفوف وأحدث seq في آخر بناء — أساس قرار «فيه جديد تحت».
  int _pinnedRowCount = 0;
  int _pinnedNewestSeq = 0;
  /// فيه قفزة للقاع مستنية آخر الفريم (مرة واحدة مهما زادت الصفوف).
  bool _pinJumpScheduled = false;
  /// موضع الفتح اتحسب خلاص (فاصل «رسايل جديدة» أو القاع).
  bool _openedPositioned = false;
  /// مفتاح فاصل «رسايل جديدة» — منه بنقيس مكانه عشان نحطه عند أعلى الشاشة.
  final GlobalKey _unreadDividerKey = GlobalKey();
  StreamSubscription<bool>? _networkSub;
  /// آخر حالة شبكة معروفة من المتصفح (navigator.onLine).
  // الشبكة بتتغير من برّه الشاشة، فالإشارة في ValueNotifier عشان
  // بانر الانقطاع بس هو اللي يتبني، مش الشاشة كلها.
  final ValueNotifier<bool> _online = ValueNotifier<bool>(true);
  /// لحظة إنشاء الشاشة (≈ لحظة الضغط على المحادثة). بادئ الحقل مش
  /// `initState` عن قصد: القياس مالوش لازمة يتلمس فيه.
  final DateTime _openedAt = DateTime.now();
  /// مؤقت إعادة المحاولة لأقرب موعد محفوظ في الطابور.
  Timer? _outboxRetry;
  int _outboxRetryGeneration = 0;
  /// رسايل لسه ما اتأكدتش من السيرفر — بتتعرض فوق الكل فورًا.
  ///
  /// الـ seq المحلي عالي عمدًا (2^40) عشان ما يتعارضش مع seq الحقيقي،
  /// والترتيب على الشاشة بيفضل بالـ seq.
  final List<ChatMessage> _outgoing = <ChatMessage>[];
  /// رسايل كاش وقتها عدّى قبل ما نعرف المحفوظين: بتستنى رد النجمة، واللي
  /// منها محفوظ بيرجع للقايمة. من غيرها كانت بتتشال من الشاشة أول ما
  /// الكاش يتقرا قبل النجمة.
  final List<ChatMessage> _pendingStarCheck = <ChatMessage>[];
  /// مؤقّت المراجعة: بيفحص اللي لسه «بتتبعت» كل ١٥ ثانية.
  Timer? _pendingTimer;
  /// إشارات التثبيت من الطرف التاني (نفس قناة المحادثة).
  Timer? _pinRefresh;
  StreamSubscription<String>? _pinSub;
  Timer? _pollRefresh;
  StreamSubscription<String>? _pollSub;
  late final PostSendHousekeeping _postSendHousekeeping;
  ChatPresence? _presence;
  StreamSubscription<Set<String>>? _presenceSub;
  Timer? _presenceTimer;
  /// فيه رسالة دخلت الطابور بسبب **انقطاع نت** (مش رفض سيرفر ولا rate limit).
  /// `NetworkStatus` ممكن يقول «متصل» وإحنا لسه بناخد أخطاء شبكة (بلجن
  /// الشبكة بيتأخر، والويب بيعتمد على `navigator.onLine`)، فالشريط كان
  /// بيقول «بتتبعت دلوقتي» لرسالة مش بتتبعت خالص. العلم ده بيتشال أول ما
  /// الشبكة ترجع فعلًا.
  bool _queuedOffline = false;
  Timer? _reactionRefresh;
  StreamSubscription<String>? _reactionSub;
  /// إعادة محاولة إرسال القراءة بعد فشل.
  ///
  /// قبل كده الفشل (نت قطع لحظة) كان بيرجّع `_lastReadSent = 0` وبس،
  /// والانتظار على الدورة الجاية: سكرول، أو رسالة جديدة، أو خروج من
  /// الشات. فلو المستخدم فتح المحادثة وقرا وساب الموبايل، العلامة عند
  /// المرسل تفضل ✓✓ رمادية دقايق — وده اللي اشتُكي منه.
  Timer? _readRetry;
  Timer? _readTimer;
  /// ثواني التسجيل الجارية لشريط «بنسجل …» (المسار القديم، بيتفعّل بس لو
  /// `FeatureFlags.voiceLockAndPause` اتقفل). الستريم الحقيقي في الإنتاج هو
  /// `VoiceRecordController.elapsed`، والعدّاد ده بيتصفّر عند البدء وبس —
  /// مفيش مؤقّت بيعدّ هنا.
  final ValueNotifier<int> _recSeconds = ValueNotifier<int>(0);
  /// في الجروب: لما عضو يقرأ بنسأل السيرفر عن أقل رقم على طول، بدل ما
  /// نستنى الدورة الجاية (20 ثانية).
  Timer? _receiptRefresh;
  StreamSubscription<int>? _receiptSub;
  /// رجوع الاشتراك الحيّ (قناة المستخدم) بعد انقطاع.
  ///
  /// على الموبايل `NetworkStatus` بيقول true على طول، فده الإشارة الوحيدة
  /// اللي بتقول إن الشبكة رجعت فعلًا. من غيرها الرسالة المستنية كانت
  /// بتستنى الباك أوف (لحد ١٠ دقايق) بعد رجوع الشبكة.
  StreamSubscription<String>? _reconnectSub;
  final ScrollController _scroll = ScrollController();
  /// شفافية بيّلة التاريخ في الهيدر: 0 = اسم المحادثة، 1 = البيّلة.
  /// بتتحرك مع السكرول من غير setState.
  final ValueNotifier<double> _scrollUpFade = ValueNotifier<double>(0);
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  /// مين يقدر يبعت في المجموعة زي ما السيرفر قال (`patch_137`).
  ///
  /// `null` = العمود لسه مش على السيرفر، فمفيش قفل ولا سطر توضيحي — نفس
  /// قاعدة صف «من يقدر يبعت» في معلومات المجموعة. القيمة بتتحدّث لما
  /// أرجع من معلومات المجموعة، ولما توصل رسالة نظام (التغيير بيتبعت
  /// كرسالة نظام، فالعضو التاني بيعرف من غير ما يقفل الشات).
  String? _sendPermission;
  /// سقف الرسايل اللي السيرفر بيعرفه (`chats.seq`). الكاش المحلي ممكن يكون
  /// أكبر منه (رسايل اتمسحت على السيرفر) — والفرق ده هو اللي كان بيعرض
  /// ٢٠٠ رسالة في محادثة السيرفر بيقول إن آخرها ١٧.
  int _seqCeiling = 0;
  /// تايمر أول لحظة الفراغ — بيتلغي في dispose عشان ما يفضلش معلّق.
  Timer? _settleTimer;
  /// أول لحظة في الشاشة: القايمة فاضية لحد ما الرسايل توصل، فبنعرض تحميل
  /// مش «مفيش رسايل لسه». من غيره المستخدم بيشوف رسالة فراغ كاذبة ٢-٥ ثواني.
  bool _settled = false;
  /// مؤقّت تنظيف اللينكات الموقّعة المنتهية.
  ///
  /// اللينك الموقّع عمره ٥٥ دقيقة، والخريطة كانت بتكبر مع كل صورة
  /// وكل فيديو اتفتح في الجلسة، والمدخلات المنتهية بتفضل فيها لحد ما
  /// الشاشة تتقفل. مؤقّت واحد كل ٥ دقايق بيمسح اللي فات — أرخص من فحص
  /// عند كل قراءة، وبيتشال في dispose زي باقي المؤقّتات.
  Timer? _signedUrlsSweep;
  /// الرسايل المحفوظة (ids) — بنحمّلها مرة وبنحدّثها محليًا.
  Set<String> _starred = <String>{};
  /// عرفنا المحفوظات ولا لسه؟ الشيل مابيبدأش قبل كده: لو شيلنا قبل ما
  /// نعرف، الرسالة المحفوظة بتتمسح في أول فريم ومش بترجع.
  bool _starredLoaded = false;
  final LocalMessageStore _store = LocalMessageStore();
  StreamSubscription<List<ChatMessage>>? _sub;
  Timer? _tickTimer;
  /// اليوم اللي في أعلى الشاشة — نص البيّلة.
  final ValueNotifier<String> _topDay = ValueNotifier<String>('');
  final ValueNotifier<Map<String, DateTime>> _typers =
      ValueNotifier<Map<String, DateTime>>(<String, DateTime>{});
  /// مؤشر الكتابة: آخر إشارة وصلت من كل عضو + تنضيف القديم.
  late final TypingService _typing =
      TypingService(repository: widget.repository, myUserId: widget.me.id);
  StreamSubscription<TypingEvent>? _typingSub;
  Timer? _typingSweep;
  /// تقدّم رفع المرفق الحالي (0..1) — null يعني مفيش رفع شغال.
  ///
  /// قبل كده كان سبينر بس: المستخدم ما كانش عارف الملف بيتحرّك ولا واقف،
  /// وما كانش قادر يجرّب تاني من غير ما يختار الملف من الأول. النسبة دي
  /// حقيقية: بايتات اتبعتت ÷ حجم الملف.
  ///
  /// Notifier مش double في الحالة: المصدر بيبلّغ كل chunk (بايتات في
  /// الستريم على الموبايل، XHR progress على الويب)، وكل إشارة كانت
  /// setState على الشاشة كلها — يعني إعادة بناء المحادثة عشرات المرات في
  /// الثانية. كده شريط الرفع بس هو اللي بيتبني.
  final ValueNotifier<double?> _uploadProgress = ValueNotifier<double?>(null);
  StreamSubscription<Map<String, dynamic>>? _userReceiptSub;
  final ValueNotifier<double?> _videoJobProgress = ValueNotifier<double?>(null);
  /// ماكينة التسجيل الصوتي السبع حالات (المرحلة ٢).
  ///
  /// بتتعمل مرة واحدة مع الشاشة، وبتتقفل في [dispose]. لو
  /// [FeatureFlags.voiceLockAndPause] اتقفل، الكومبوزر ما بيشوفهاش
  /// والسلوك القديم (ضغطة تبدأ التسجيل) بيرجع بالكامل.
  VoiceRecordController? _voice;
  /// مؤقت قفل التلميح: التلميح مابيفضلش ماسك مساحة فوق شريط الكتابة
  /// لحد ما المستخدم يدوس «فهمت» — كان بيقصّ آخر رسالة في القايمة.
  Timer? _voiceHintTimer;
  final ValueNotifier<Duration> _voicePosition =
      ValueNotifier<Duration>(Duration.zero);
  StreamSubscription<PlayerState>? _voiceStateSub;
  /// مؤقت نبض الشريط: بيقرا الموضع الحقيقي كل ٢٠٠ مللي.
  ///
  /// الستريم لوحده مش كفاية على الويب (شوف [VoiceProgressClock])، ومؤقت
  /// ثابت في الشات هو اللي بيملأ الفراغ.
  Timer? _voiceTick;
  /// الويب: لصق صورة أو سحب ملف على المحادثة.
  StreamSubscription<PickedMedia>? _webFiles;

  // ── إعلانات الدوال اللي كود الإقلاع بيناديها (الأجساد في _ChatScreenState) ──
void _applyCeilings({int? delivered, int? read});
Future<void> _applyServerClearState();
Future<void> _bootAfterStarred();
Future<void> _catchUp();
Future<void> _commitDeleteForMeSilently(ChatMessage message);
Future<void> _commitDeleteSilently(ChatMessage message);
Future<void> _decodeRestOfCache( List<Object?> items, int end, List<ChatMessage> first,   );
Future<void> _flushAfterReconnect();
Future<void> _flushCacheSave();
Future<void> _flushOutbox();
Future<void> _flushRead();
bool _handleEscape(KeyEvent event);
void _handleRemoved();
void _initVoiceRecorder();
// ignore: unused_element_parameter
Future<void> _jumpToSeq({int? seq, String? messageId});
  /// تقريب مكان رسالة مش مبنية (الجسم في `_ChatScreenState`).
  void _approximateJump(int seq);
bool _keepCached(ChatMessage? m, DateTime now);
Future<void> _loadBlocked();
Future<void> _loadFlags();
Future<void> _loadPinned();
// ignore: unused_element_parameter
Future<void> _loadPolls(       {bool onlyMissing = false, List<String>? onlyIds});
void _loadPollsSoon();
// ignore: unused_element_parameter
Future<void> _loadReactions({bool onlyMissing = false});
void _loadReactionsSoon();
Future<void> _loadStarred();
Future<void> _loadVoiceHintSeen();
Future<void> _loadWallpaper();
void _maybeStartDeferred();
void _onComposerFocusChanged();
void _onScroll();
void _onVoiceState(PlayerState state);
void _pruneExpired();
void _pruneSignedUrls();
void _put(ChatMessage message);
Future<void> _refreshCeilings();
Future<void> _refreshChatRow();

/// الهيدر بيقرا من صف المحادثة (`_liveChat`) مش من الميتا: اسم المجموعة
/// والصورة مش في `ChatMeta`. رسالة نظام معناها حاجة في المجموعة اتغيّرت،
/// فنقرا الصف كامل — مش الميتا بس.
Future<void> _refreshLiveChat();
Future<void> _refreshPresence();
void _repairMissingMedia(Iterable<ChatMessage> messages);
Future<void> _restoreDraft();
void _scheduleAutoplay();
void _scheduleCacheSave();
void _scheduleRead();
void _scheduleSeenRead();
Future<void> _settlePendingHides(Set<String> ids);
Future<void> _stageIncomingShare(PickedMedia media);
Future<void> _stageIncomingShares(List<PickedMedia> media);
void _startCatchUp();
void _startChannelHealthCheck();
void _startLiveTimers();
Future<void> _syncAfterResume();
void _trimHeld();
Future<void> _verifyMembership();
  Map<String, ({ChatMessage message, bool forEveryone})> get _pendingDeletes;
}

/// دورة حياة الشاشة والإقلاع: `initState` و`dispose` و`_bootInner`
/// و`_listen` و`_startDeferredWork` — الأجساد منقولة بالحرف.
mixin _ChatBoot on _ChatBootBase {
  @override
  void initState() {
    super.initState();
    _postSendHousekeeping = PostSendHousekeeping(
      onFlush: ({
        required bool includeRead,
        required bool includeReactions,
      }) {
        if (!mounted) return;
        if (includeRead) _scheduleRead();
        unawaited(_refreshCeilings());
        if (includeReactions) unawaited(_loadReactions(onlyMissing: true));
      },
    );
    unawaited(SupabaseConnectionWarmup.onChatOpenedOrResumed());
    // فتح شات مجموعة بعد ما خرجت منها (من إشعار، لينك، أو صف قديم في
    // القايمة) كان بيفتح بكومبوزر شغال و`myRole` قديم من الكاش. بنسأل
    // العضوية من أول لحظة، فالشات بيفتح مقفول لو مش عضو.
    unawaited(_verifyMembership());
    // ساعة السيرفر: قرارات زي نافذة «حذف للجميع» بتتحسب عليها، مش على
    // ساعة الجهاز.
    unawaited(widget.repository.syncServerClock());
    // سرعة الفويس المحفوظة للمستخدم ده (تتفعّل أول ما يشغّل أي رسالة صوتية).
    unawaited(VoiceService.instance.bindUser(widget.me.id));
    _voiceStateSub = VoiceService.instance.playerState.listen(_onVoiceState);
    WidgetsBinding.instance.addObserver(this);
    // كليك يمين على الرسالة كان بيفتح قائمة المتصفح، فالتطبيق عمره ما شاف
    // الزر التاني. بنقفلها هنا مش في `main`: قفلها للتطبيق كله كان بيقتل
    // لصق بيمين في الكومبوزر ونسخ النص وفتح في تاب جديد.
    if (kIsWeb) BrowserContextMenu.disableContextMenu();
    // علامة «الفريم الأول اترسم»: بعدها بس يبدأ الشغل المؤجّل (لو
    // استعلام الرسايل كان طلع قبله).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _firstFramePainted = true;
      _maybeStartDeferred();
    });
    // فتح المحادثة = قراءة اللي وصل وانت بره.
    //
    // قبل كده أول إرسال قراءة كان بيستنى سكرول أو رسالة جديدة أو خروج،
    // فمحادثة فيها رسايل واصلة بتفضل ✓✓ رمادية عند المرسل لحد ما يحصل
    // أي من التلاتة. بعد أول فريم (وإحنا في آخر الشات) بنبعت على طول.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_atBottom) return;
      _scheduleSeenRead();
    });
    _initVoiceRecorder();
    unawaited(_loadVoiceHintSeen());
    _scroll.addListener(_onScroll);
    _scroll.addListener(_scheduleAutoplay);
    // المحادثة المفتوحة مش بنبعت إشعارات عنها
    NotificationService.instance.setActiveChat(widget.chat.id);
    if (widget.chat.unreadCount > 0 && widget.chat.myLastReadSeq > 0) {
      _firstUnreadSeq = widget.chat.myLastReadSeq + 1;
    }
    final incoming = widget.initialText?.trim();
    if (incoming != null && incoming.isNotEmpty) {
      // نص جاي من بره: بيفضل في المربع للمراجعة، والمسودة القديمة ما تمسحوش.
      _input.text = incoming;
      _input.selection = TextSelection.collapsed(offset: incoming.length);
    } else {
      unawaited(_restoreDraft());
    }
    final incomingShares = <PickedMedia>[
      if (widget.initialShare != null) widget.initialShare!,
      ...?widget.initialShares,
    ];
    if (incomingShares.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_stageIncomingShares(incomingShares));
      });
    }
    if (kIsWeb) {
      // لصق صورة (Ctrl+V) أو سحب ملف على المحادثة: نفس مسار الملف الجاي
      // من «شارك مع Kokly» — معاينة، تعليق، وبعدها إرسال.
      final intake = web_intake.WebFileIntake.instance;
      _webFiles = intake.files.listen(
        (PickedMedia media) => unawaited(_stageIncomingShare(media)),
      );
      intake.start();
    }
    // المحفوظات قبل التحميل: الكاش والمخزن بيشيلوا اللي عدّى وقته، ولو
    // شالوا قبل ما نعرف المحفوظين، الرسالة المحفوظة بتضيع ومش بترجع.
    unawaited(_bootAfterStarred());
    // الرسايل المختفية: الإعداد الحالي + متابعة تغيّره من أي عضو، ومؤقت
    // بيطابق اللي على الشاشة مع الوقت الحقيقي (مش بس وقت التحميل).
    _disappearingSeconds = widget.chat.disappearingSeconds;
    _sendPermission = widget.chat.sendPermission;
    _expiryTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      // design-lint: ok (تطابق مع الوقت الحقيقي)
      _pruneExpired();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _pruneExpired());
    _signedUrlsSweep = Timer.periodic(
      const Duration(minutes: 5), // design-lint: ok (دورة تنظيف، مش حركة)
      (_) => _pruneSignedUrls(),
    );
    unawaited(_loadWallpaper());
    unawaited(_flushOutbox());
    // بعد ٩٠٠ مللي: لو لسه فاضية، ساعتها بس «مفيش رسايل لسه» بتظهر.
    _settleTimer = Timer(const Duration(milliseconds: 900), () {
      // design-lint: ok (مهلة استقرار العرض، مش حركة)
      if (mounted) setState(() => _settled = true);
    });
    // الشبكة: أول ما المتصفح يقول إن النت رجع، بنحاول نبعت فورًا بدل ما
    // نستنى المستخدم يقفل الشات ويفتحه تاني.
    NetworkStatus.instance.start();
    _composerFocus.addListener(_onComposerFocusChanged);
    _online.value = NetworkStatus.instance.isOnline;
    _networkSub = NetworkStatus.instance.changes.listen((online) {
      if (!mounted) return;
      _online.value = online;
      if (!online) return;
      _queuedOffline = false;
      unawaited(_flushAfterReconnect());
      // رجع النت والشات لسه فاضي (اتفتح أوفلاين من غير كاش): بنسحب على
      // طول بدل ما نستنى دورة الفحص (٣٠ ثانية) والرسايل موجودة على
      // السيرفر والشاشة قاعدة على حالة خطأ.
      if (_bySeq.isEmpty) unawaited(_catchUp());
    });
    _reconnectSub = UserRealtime.instance.reconnected.listen((uid) {
      if (!mounted || uid != widget.me.id) return;
      unawaited(_flushAfterReconnect());
      // اللي فات أثناء الانقطاع: القناة كانت ميتة، فالرسايل الجديدة ما
      // وصلتش. بنعمل مزامنة كاملة بدل ما نستنى رسالة جديدة تحرّك الشاشة.
      unawaited(_syncAfterResume());
    });
    _typingSweep = Timer.periodic(const Duration(seconds: 2), (_) {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      if (_typers.value.isEmpty || !mounted) return;
      final cutoff = DateTime.now().subtract(_ChatScreenState._typingLifetime);
      final stale = _typers.value.entries
          .where((e) => e.value.isBefore(cutoff))
          .map((e) => e.key)
          .toSet();
      if (stale.isEmpty) return;
      _typers.value = <String, DateTime>{
        for (final e in _typers.value.entries)
          if (!stale.contains(e.key)) e.key: e.value,
      };
    });
  }

  /// الشغل التاني: قراءات وقنوات مش محتاجة تبان على الشاشة الأولى.
  ///
  /// كلها بترسم نفسها لما توصل (setState أو ValueNotifier)، فمفيش حاجة
  /// بتستنى ردها على أول فريم — لكن كانت كلها بتطلع في نفس لحظة فتح
  /// الشات، فبتزاحم استعلام الرسايل على نفس الاتصال. دلوقتي بتبدأ بعد ما
  /// الفريم الأول اترسم وبعد ما الاستعلام طلع فعلاً.
  /// الشغل المؤجّل بيمشي لما: أول فريم اترسم، واستعلام الرسايل طلع،
  /// وأول صفحة رسايل وصلت (أو عدّت مهلة الانتظار).
  ///
  /// التلاتة مش مضمون ترتيبهم: الاستعلام بيعتمد على الكاش (ممكن يتأخر
  /// عن الفريم)، والفريم ممكن يتأخر لو الكاش كبير. وانتظار أول صفحة
  /// مقصود: قياس ٣١ ديسمبر على الويب بيّن إن الفتح بيطلع ١٤–١٦ طلب في
  /// نفس اللحظة، وأول صفحة رسايل بتزنق ورا chat_members (١.٩ث)
  /// وmessage_reactions (١.٧ث) على نفس الاتصال — فالفقاعات بتتأخر.
  /// المحظورين/المثبت/الأعلام/المحفوظات/الردود/الاستطلاعات/السقوف/
  /// الحضور مش محتاجين يسبقوا أول رسم.
  ///
  /// المهلة بديلة مش تعليق: لو الصفحة ما وصلتش خالص (نت واقف) الشغل
  /// بيمشي بعدها، فمفيش حاجة بتفضل معلّقة للأبد.
  void _deferredFallback() {
    _deferredWait = null;
    if (mounted && !_deferredStarted) _startDeferredWork();
  }

  void _startDeferredWork() {
    _deferredStarted = true;
    unawaited(_loadBlocked());
    unawaited(_loadPinned());
    _disappearingSub =
        widget.repository.disappearingSignals(widget.chat.id).listen((signal) {
      final seconds = signal['seconds'];
      if (!mounted || seconds is! num) return;
      setState(() => _disappearingSeconds = seconds.toInt());
    });
    // النسخة اللي فتحت الشات ممكن تكون قديمة أو بصفر: بعد إنشاء مجموعة
    // الشات بيتفتح بنسخة محلية، والتريجر بيحط المدة الافتراضية على السيرفر
    // بعد الإنشاء. بنقرا الحقيقة مرة عند الفتح.
    unawaited(_refreshChatRow());
    unawaited(_loadFlags());
    unawaited(_loadStarred());
    _reactionSub =
        widget.repository.watchReactionChanges(widget.chat.id).listen((_) {
      _reactionRefresh?.cancel();
      _reactionRefresh = Timer(const Duration(milliseconds: 400), () {
        // design-lint: ok (مؤقت أو مهلة، مش حركة)
        unawaited(_loadReactions());
      });
    });
    // صوت على استطلاع من عضو تاني: التريجر بيبعت `poll_changed` على نفس
    // قناة المحادثة (patch_172)، والشاشة بتعيد قراءة الاستطلاع اللي اتغير.
    _pollSub = widget.repository.watchPollChanges(widget.chat.id).listen(
      (String messageId) {
        _pollRefresh?.cancel();
        _pollRefresh = Timer(const Duration(milliseconds: 400), () {
          // design-lint: ok (مؤقت أو مهلة، مش حركة)
          unawaited(_loadPolls(onlyIds: <String>[messageId]));
        });
      },
    );
    // التثبيت/الإلغاء بيوصل من الطرف التاني على نفس قناة المحادثة.
    // بنعيد قراءة القائمة كلها (RLS بتتحقق على كل قراءة)، مع تأخير بسيط
    // لأن الإشارة ممكن توصل قبل ما الصف يظهر في القراءة.
    _pinSub = widget.repository.watchPinnedChanges(widget.chat.id).listen((_) {
      _pinRefresh?.cancel();
      _pinRefresh = Timer(const Duration(milliseconds: 300), () {
        // design-lint: ok (مؤقت أو مهلة، مش حركة)
        unawaited(_loadPinned());
      });
    });
    // القناة بتبعت المجموعة كاملة مع كل حدث، مش فرق.
    final presence = widget.repository.watchPresence(widget.chat.id);
    _presence = presence;
    _presenceSub = presence.online.listen((ids) {
      if (!mounted) return;
      _liveOnline.value = <String>{...ids};
    });
    unawaited(presence.open());
    unawaited(_refreshCeilings());
    unawaited(_loadReactions());
    unawaited(_loadPolls());
    // المؤقتات اللي بتشتغل طول ما الشات مفتوح. في دالة لوحدها عشان
    // الإيقاف في الخلفية والرجوع يرجعوا يشغّلوها بدل ما يتكرروا.
    _startLiveTimers();
    _typingSub = _typing.watch(widget.chat.id).listen((event) {
      if (!mounted) return;
      _typers.value = <String, DateTime>{
        ..._typers.value,
        event.userId: event.at,
      };
    });
    _receiptSub = _typing.receipts.listen((seq) {
      // في الجروب الإشارة دي بتيجي من عضو واحد، والقاعدة إن العلامة
      // بتتحول بس لما أقل رقم بين الباقيين يعدّي الرسالة — فبنطلب من
      // السيرفر يحسب الأقل على طول (سؤال واحد صغير) بدل ما نستنى الدورة.
      if (widget.chat.isGroup) {
        _receiptRefresh?.cancel();
        _receiptRefresh = Timer(const Duration(seconds: 1), () {
          // design-lint: ok (مؤقت أو مهلة، مش حركة)
          unawaited(_refreshCeilings());
        });
        return;
      }
      // قرأ ⟹ استلم: السقفين بيتحركوا مع بعض.
      _applyCeilings(read: seq, delivered: seq);
    });
    // إشارة التسليم من جهاز الطرف التاني (أو عضو في الجروب).
    _deliverySub = _typing.deliveries.listen((seq) {
      _applyCeilings(delivered: seq);
    });
    // نفس الإشارة بتيجي كمان على قناة المستخدم، ودي مضمونة إنها شغالة
    // والشاشة مفتوحة — عشان العلامة تتحرك في اللحظة بدل ما تستنى الدورة.
    _userReceiptSub = UserRealtime.instance.receipts.listen((signal) {
      if (signal['chat_id'] != widget.chat.id) return;
      final uid = signal['user_id'];
      if (uid is String && uid == widget.me.id) return;
      final delivered = (signal['last_delivered_seq'] as num?)?.toInt() ?? 0;
      final read = (signal['last_read_seq'] as num?)?.toInt() ?? 0;
      if (widget.chat.isGroup) {
        if (delivered > 0 || read > 0) unawaited(_refreshCeilings());
        return;
      }
      _applyCeilings(
        delivered: delivered > 0 ? delivered : null,
        read: read > 0 ? read : null,
      );
    });
    // آخر ظهور مش بيوصل كحدث، فبنعيد السؤال طول ما الشات مفتوح.
    //
    // كل دقيقتين مش كل ٣٠ ثانية: النبضة اللي بتكتب last_seen_at بقت كل
    // ٥ دقايق، فالسؤال أسرع من المصدر نفسه معناه طلبات من غير أي معلومة
    // جديدة.
    if (!widget.chat.isGroup) unawaited(_refreshPresence());
  }

  /// الشاشة بتتقفل دلوقتي. `mounted` بيفضل true طول `dispose`، فمش كفاية
  /// للحكم على إن مفيش مؤقت جديد يتعمل.
  bool _disposing = false;

  @override
  void dispose() {
    _disposing = true;
    // مستمع Escape بيتشال مع الشاشة، وإلا بيفضل ماسك مفتاح على مستوى
    // التطبيق بعد ما الشات يتقفل.
    HardwareKeyboard.instance.removeHandler(_handleEscape);
    _coalesceRebuild?.cancel();
    _coalesceRebuild = null;
    // مؤقّت انتظار أول صفحة بيتقفل مع الشاشة: من غيره بيفضل شغّال بعد ما
    // الشجرة تتقفل (يكسر `!timersPending` في أي تست بيفتح شات ويقفله في
    // أقل من ١٢٠٠ms) — ونفس عيلة المؤقتات اللي فوق.
    _deferredWait?.cancel();
    _deferredWait = null;
    _ceilingsDebounce?.cancel();
    _ceilingsDebounce = null;
    // مؤقت تجميع عدّاد الشبكة بيتقفل مع الشاشة: من غير كده بيفضل شغّال بعد
    // ما الشجرة تتقفل (بيكسر `!timersPending` في أي تست بيفتح شات وينزّل
    // صورة)، والكتابة المعلّقة بتتكتب دلوقتي بدل ما تضيع.
    unawaited(AppSettings.instance.flushNetworkBytes());
    _signedUrlsSweep?.cancel();
    _signedUrlsSweep = null;
    _voiceHintTimer?.cancel();
    // الماكينة قبل كل حاجة: بتقفل مؤقتاتها وبتلغي أي تسجيل شغال، وبعدها
    // بنحرر المسجل نفسه عشان نقطة المايك ما تفضلش شغالة.
    _voice?.dispose();
    _voice = null;
    PerfLog.channels('chat_closed');
    // رسالة الحالة (زي «الصوت مش بيشتغل») بتفضل متعلقة فوق الشاشات التانية
    // لو المستخدم خرج من المحادثة قبل ما الست ثواني تخلص. بنشيلها مع الخروج.
    try {
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    } catch (_) {
      // الشاشة اتقفلت خلاص
    }
    // الخروج من المحادثة = قراءة فورية: من غير كده العلامة بتستنى الدورة
    // الجاية والطرف التاني بيشوف ✓ رمادي دقايق بعد ما الرسالة اتقرأت.
    unawaited(_flushRead());
    _draftTimer?.cancel();
    _settleTimer?.cancel();
    // كل addListener ليه removeListener: الشاشة بتتقفل والقناة بتفضل
    // عايشة في بعض الحالات، فالمستمع ما يفضلش معلّق على State ميت.
    _scroll.removeListener(_onScroll);
    _composerFocus.removeListener(_onComposerFocusChanged);
    _composerFocus.dispose();
    unawaited(_presenceSub?.cancel());
    unawaited(_presence?.close());
    // بعد الطرد/الحذف مفيش حفظ: الحفظ بيكتب الرسايل في المخزن المحلي،
    // والمفروض إنها اتشالت خلاص.
    if (!_accessRevoked) unawaited(_flushCacheSave());
    // شبكة أمان: `_flushCacheSave` بيقفل المؤقت بس لما بيتنادى، ولو الحفظ
    // ممنوع (الوصول اتشال) المؤقت بيفضل معلّق بعد dispose.
    _cacheSaveTimer?.cancel();
    _cacheSaveTimer = null;
    // بنحفظ المسودة فورًا عند الخروج بدل ما نستنى المؤقت.
    final draft = _input.text;
    if (draft.trim() != _lastSavedDraft.trim()) {
      unawaited(_drafts.save(widget.chat.id, draft));
    }
    appRouteObserver.unsubscribe(this);
    NotificationService.instance.releaseActiveChat(widget.chat.id);
    WidgetsBinding.instance.removeObserver(this);
    _catchUpTimer?.cancel();
    _drainTimer?.cancel();
    _pendingTimer?.cancel();
    _readTimer?.cancel();
    _readRetry?.cancel();
    _outboxRetry?.cancel();
    _outboxRetryGeneration++;
    unawaited(_networkSub?.cancel());
    unawaited(_webFiles?.cancel());
    unawaited(_reconnectSub?.cancel());
    _tickTimer?.cancel();
    _typingSweep?.cancel();
    _expiryTimer?.cancel();
    unawaited(_disappearingSub?.cancel());
    _healthTimer?.cancel();
    _presenceTimer?.cancel();
    _receiptRefresh?.cancel();
    for (final timer in _deleteTimers.values) {
      timer.cancel();
    }
    _deleteTimers.clear();
    // حذف جماعي لسه في مهلة التراجع: بيتنفذ على طول. الرسايل نفسها
    // في _pendingDeletes فاللوب اللي تحت بيكمّلها.
    _bulkDeleteTimer?.cancel();
    // الشاشة بتتقفل ومهلة التراجع لسه شغالة: الحذف بيتنفذ على طول بدل ما
    // يضيع. من غير setState ولا رسالة (الشاشة بتتقفل)، والخطأ بيتاكل
    // بصمت عشان مفيش مستقبل من غير مستمع.
    for (final pending in _pendingDeletes.values) {
      unawaited(pending.forEveryone
          ? _commitDeleteSilently(pending.message)
          : _commitDeleteForMeSilently(pending.message));
    }
    _pendingDeletes.clear();
    // شبكة أمان أخيرة: اللي شفته على الشاشة بيتسجل مقروء وانت خارج،
    // مهما كان مسار الرسالة اللي وصّلته (نص، صورة، صوت، ملصق). من غير
    // كده أي مسار إرسال مش بينادي _scheduleRead بيخلّي شارة «غير مقروء»
    // على محادثتك انت.
    unawaited(_flushRead());
    unawaited(VoiceService.instance.cancel());
    unawaited(_voiceStateSub?.cancel());
    _voiceTick?.cancel();
    _voicePosition.dispose();
    for (final ValueNotifier<double> notifier in _downloadProgress.values) {
      notifier.dispose();
    }
    _downloadProgress.clear();
    _uploadProgress.dispose();
    _videoJobProgress.dispose();
    // قفل الشات = مشغل الفيديو يقف ويتشال من الذاكرة.
    _autoplayId = null;
    VideoPlayback.instance.stopAll();
    // القائمة رجعت للمتصفح: الشات مش مفتوح خلاص، فلصق بيمين وفتح في تاب
    // جديد لازم يشتغلوا زي أي صفحة تانية.
    if (kIsWeb) BrowserContextMenu.enableContextMenu();
    unawaited(_typingSub?.cancel());
    unawaited(_receiptSub?.cancel());
    unawaited(_pinSub?.cancel());
    _pinRefresh?.cancel();
    unawaited(_deliverySub?.cancel());
    unawaited(_userReceiptSub?.cancel());
    unawaited(_reactionSub?.cancel());
    _reactionRefresh?.cancel();
    _postSendHousekeeping.dispose();
    unawaited(_pollSub?.cancel());
    _pollRefresh?.cancel();
    unawaited(_typing.dispose());
    _sub?.cancel();
    _ceilings.dispose();
    _recSeconds.dispose();
    _scroll.dispose();
    _input.dispose();
    _online.dispose();
    _farFromBottom.dispose();
    _scrollUpFade.dispose();
    _topDay.dispose();
    _liveOnline.dispose();
    _dayPillTimer?.cancel();
    _dayPillHeld.dispose();
    _composerFocused.dispose();
    _highlightedMessageId.dispose();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _typers.dispose();
    super.dispose();
  }

  Future<void> _bootInner() async {
    final bootStarted = DateTime.now();
    // 1) الكاش المحلي الأول عشان الشاشة تفتح فورًا.
    //
    // التلاتة بيبدأوا مع بعض: الـrevision والمخفي قراءتين صغيرتين في
    // الـprefs، وفك الكاش هو التقيل. قبل كده كانوا ورا بعض (await ورا
    // await) والتأخير بيتجمع — والاستعلام نفسه ماكانش بيطلع غير بعدهم
    // كلهم.
    final revisionFuture = _store.loadRevision(widget.chat.id);
    final hiddenFuture = _store.loadHidden(widget.chat.id);
    final pendingFuture = _store.loadPendingHides(widget.chat.id);
    final clearedFuture = _store.loadClearedSeq(widget.chat.id);
    final hintFuture = _store.loadHint(widget.chat.id);
    // طالما النجمة ما وصلتش، ما بنرميش اللي وقته عدّى في الفك: بنستناه
    // ونقرر بعد ما نعرف المحفوظين (بدل ما الفقاعة تختفي ثم ترجع).
    //
    // **مهم:** النداء ده ما بيبدأش غير لما المسار القديم يحتاجه فعلًا.
    // قبل كده كان بيتنادى هنا على طول، و`load()` بتفك الكاش كله في مهمة
    // واحدة — فالفك على أجزاء تحت ماكانش بيلغي الفك الكامل، الاتنين كانوا
    // بيشتغلوا (٥٥٨ مللي كتلة واحدة في القياس على ٢٠٠ رسالة).
    Future<List<ChatMessage>>? cachedFuture;
    Future<List<ChatMessage>> loadWholeCache() => cachedFuture ??= _store.load(
          widget.chat.id,
          keep: _starred,
          dropExpired: _starredLoaded,
          maxSeq: _seqCeiling,
        );
    // الاستعلام ده طلع من البصمة قبل الفك؟ (بيتحسب هنا لأن
    // `_cachedRevision` بيتصفّر تحت لو الكاش طلع فاضي.)
    var hintUsed = false;
    _cachedRevision = await revisionFuture;
    // المخفي لازم يبقى في الذاكرة قبل أي رسالة تدخل: الكاش بيفلتر بنفسه،
    // والصفحة اللي بتيجي من السيرفر بتتفلتر في [_put].
    final hidden = await hiddenFuture;
    final pendingHides = await pendingFuture;
    // قبل أي رسم من الكاش: رقم المسح اللي عرفناه، وسقف الشات اللي جاي من
    // القايمة (بيتحدّث من السيرفر في [_applyServerClearState]).
    _clearedSeq = await clearedFuture;
    _seqCeiling = widget.chat.seq;
    if (!mounted) return;
    _hidden
      ..clear()
      ..addAll(hidden)
      // «حذف عندي» مستني من فتحة سابقة: بيتحسب مخفي من أول فريم عشان ما
      // يلمع ويختفي، والنداء للسيرفر بيتكمّل تحت.
      ..addAll(pendingHides);
    if (pendingHides.isNotEmpty) unawaited(_settlePendingHides(pendingHides));
    // البصمة: لو لسه متطابقة مع الـrevision المقروء، يعني فيه لقطة فيها
    // رسايل ظاهرة اتحفظت معاه. ساعتها نعرف afterSeq/afterRevision قبل
    // الفك، فالاستعلام بيطلع بالقيم اللي الكود القديم كان هيطلعها بالظبط
    // — بس من غير ما يستنى فك اللقطة كلها.
    //
    // البصمة بتقرر أي استعلام يطلع وبس: مفيش حاجة على الشاشة بتتقري منها.
    final hint = await hintFuture;
    final hintUsable = hint != null &&
        hint.revision == _cachedRevision &&
        hint.count > 0 &&
        hint.maxSeq > 0;
    if (hintUsable) {
      hintUsed = true;
      _listen(afterSeq: hint.maxSeq, afterRevision: hint.revision);
    }
    // الكاش بيتفكّ على أجزاء: أحدث شاشة الأول، والباقي بيكمّل على فريمات.
    // قبل كده كان الفك كله بيحصل في مهمة واحدة على المين ثريد وأول فريم
    // كان بيستناها.
    List<ChatMessage> cached;
    List<Object?>? items;
    var decodeFrom = 0;
    if (_ChatScreenState.kChunkedCacheDecode) {
      final raw = await _store.loadRaw(widget.chat.id);
      // `jsonDecode` لنص كبير متزامن على الـUI thread قبل أي فك متدرّج،
      // فبيتنفّذ في isolate فوق ٤٨ ك.ب. في التستات الفك متزامن
      // (`LocalMessageStore.debugInlineDecode`) لأن `compute` معلّق تحت
      // الساعة الوهمية.
      items =
          raw == null ? null : await LocalMessageStore.decodeItemsAsync(raw);
    }
    if (items == null) {
      // مفيش كاش، أو النص بايظ، أو المفتاح مقفول: نفس المسار القديم.
      cached = await loadWholeCache();
    } else {
      final DateTime now = WallClock.now();
      final watch = Stopwatch()..start();
      var i = items.length;
      // عدّاد منفصل عن `cached.length`: لو كل الرسايل مفلترة (مخفية/تحت
      // المسح/منتهية)، `cached.length` يفضل صفر والحلقة كانت بتلف على
      // الكاش كله (٢٠٠ رسالة) في فريم واحد — نفس التقطيع اللي الفك
      // المتدرّج موجود عشان يمنعه.
      var scanned = 0;
      cached = <ChatMessage>[];
      while (i > 0 &&
          scanned < _ChatScreenState._cacheMaxScanPerFrame &&
          (cached.length < _ChatScreenState._cacheFirstChunkMin ||
              watch.elapsedMilliseconds < _ChatScreenState._cacheDecodeBudgetMs)) {
        i--;
        scanned++;
        // **مصدر واحد للفلاتر** ([_keepCached]): الحلقة دي وحلقة التكميل
        // كانوا نسختين من نفس الشروط، وواحدة اتغيّرت والتانية لأ — فالرسايل
        // الممسوحة رجعت للشاشة في الفريم التاني.
        final ChatMessage? m = LocalMessageStore.decodeItem(items[i]);
        if (!_keepCached(m, now)) continue;
        cached.add(m!);
      }
      decodeFrom = i;
      cached.sort((a, b) => a.seq.compareTo(b.seq));
      // تشخيص مؤقت (٢٦٠): بيتشال بعد ما نثبت إن الفك على أجزاء شغال.
      debugPrint('[cache] أول فريم: ${cached.length} رسالة من '
          '${items.length} (${watch.elapsedMilliseconds}ms)');
      // قياس دائم: كم مللي دخلوا في فك الكاش (isolate + أول دفعة). على
      // الجهاز ده لو الرقم قرب ٨.٣٣ms يبقى الفتح لسه بياكل إطار كامل.
      unawaited(PerfLog.record('chat_cache_decode', watch.elapsedMilliseconds));
    }
    // كاش الرسايل ممكن يكون اتمسح أو فشل تحميله والـrevision فضل: تمرير
    // revision موجب مع مخزن فاضي بيخلّي watchMessages تفتكر إن كل اللي قبل
    // الـrevision متخزّن، تدخل فرع «التعديلات بس»، وعمرها ما تعمل
    // seedInitial — الشات يفضل فاضي للأبد. مفيش رسايل = مفيش revision.
    if (cached.isEmpty) _cachedRevision = 0;
    if (!mounted) return;
    if (cached.isNotEmpty) {
      // قياس على الجهاز (PERF_TRACE): من الضغط لحد ما الرسايل المحفوظة
      // بقت في الـstate، وبعدها لحد أول فريم بيرسمها. الرقمين دول هما
      // اللي بيقولوا الفتح بطيء فين على الموبايل.
      unawaited(PerfLog.record(
        'chat_cache_ready',
        DateTime.now().difference(_openedAt).inMilliseconds,
      ));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(PerfLog.record(
          'chat_first_frame',
          DateTime.now().difference(_openedAt).inMilliseconds,
        ));
      });
      setState(() {
        _firstPageArrived = true;
        final now = WallClock.now();
        for (final m in cached) {
          // وقته عدّى ولسه ما عرفناش لو محفوظ: بيتستنى رد النجمة.
          if (!_starredLoaded && m.isExpiredAt(now)) {
            _pendingStarCheck.add(m);
            continue;
          }
          _put(m);
        }
        // أول دفعة رسايل بتدخل بتدرّج 40ms لكل فقاعة (بحد أقصى 120ms)
        // عشان الشاشة تحس إنها بتترتب، مش إنها ظهرت كلها مرة واحدة.
        final newest = cached.toList()..sort((a, b) => b.seq.compareTo(a.seq));
        final motion = context.motion;
        for (var i = 0; i < newest.length && i < _ChatScreenState._staggerCount; i++) {
          final step = motion.staggerStep * i;
          _fresh[newest[i].id] = step > motion.fast ? motion.fast : step;
        }
      });
    }

    // أرقام السيرفر (المسح وسقف الشات) بتتجاب بعد أول رسم: الكاش بيفتح
    // الشاشة فورًا، وبعدها بنضيّق لو السيرفر شايف حاجة تانية.
    unawaited(_applyServerClearState());

    // مفيش _catchUp هنا: watchMessages بقى بياخد afterSeq من الكاش
    // وبيكمّل من آخر رسالة عنده، فمفيش فجوة أصلًا.
    if (_sub == null) {
      _listen();
    } else if (hintUsed && cached.isEmpty) {
      // البصمة كانت قديمة: الفك طلع مفيش رسالة ظاهرة (كله مخفي أو وقته
      // عدّى). البصمة قالت إن فيه رسايل، فبنقفل الاشتراك ونعيده من الصفر:
      // نفس نتيجة الكود القديم بالظبط، بس بطلب زيادة واحد.
      //
      // الشرط على `cached` (نتيجة الفك) مش على `_bySeq`: الاستعلام
      // اللي طلع بدري ممكن يكون وصّل صفحة من السيرفر قبل الفك، وده مش
      // دليل إن الكاش كان فيه رسايل.
      _sub?.cancel();
      _sub = null;
      // (0، 0) صريحة: الاستعلام اللي طلع بدري ممكن يكون ملّى `_bySeq` من
      // صفحة السيرفر، ولو حسبنا afterSeq من `_bySeq` هنا هنروح لفرع
      // «التعديلات» بـrevision صفر — يعني سحب المحادثة كلها بدل صفحة
      // واحدة. الكود القديم كان بيبدأ 0/0 في الحالة دي.
      _listen(afterSeq: 0, afterRevision: 0);
    }
    _messagesRequested = true;
    _maybeStartDeferred();
    // إصلاح الميديا الناقصة بعد ما الاستعلام طلع: كل نداء هنا
    // (fetchMessage) بياخد اتصال، والاستعلام أهم منه على أول فتح.
    if (cached.isNotEmpty) _repairMissingMedia(cached);
    // باقي الكاش بعد أول شاشة: بيتفكّ جزء جزء، وبين كل جزء فريم بيتنفس.
    if (items != null && decodeFrom > 0) {
      unawaited(_decodeRestOfCache(items, decodeFrom, cached));
    }
    // اللي ظاهر على الشاشة بيتسجل مقروء أول ما يترسم — مش لما توصل
    // رسالة جديدة بس. من غير كده شات فيه رسايل غير مقروءة كان بيفضل
    // غير مقروء لحد ما الطرف التاني يبعت تاني.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_atBottom) return;
      _scheduleSeenRead();
    });
    PerfLog.channels('chat_open');
    unawaited(PerfLog.record(
      'chat_open',
      DateTime.now().difference(bootStarted).inMilliseconds,
    ));
    final target = widget.initialMessageId;
    if (target != null) unawaited(_jumpToSeq(messageId: target));
  }

  void _listen({int? afterSeq, int? afterRevision}) {
    if (_sub != null) return;
    // التحديثات الحية للمحادثة دي بس (broadcast)، وبنبدأ من آخر seq عندنا
    // في الكاش بدل "آخر 30" — عشان ما تبقاش فجوة بين الكاش والداتابيز
    final cachedMax = afterSeq ??
        // SplayTreeMap.lastKey = O(log N). الـreduce كان بيلف على كل
        // الرسايل (١٠٠٠ رسالة = ٩٩٩ مقارنة) وبيتنادى مع كل رسالة واردة.
        (_bySeq.isEmpty ? 0 : _bySeq.lastKey()!);
    _sub = widget.repository
        .watchMessages(
      widget.chat.id,
      afterSeq: cachedMax,
      // نفس السبب: مخزن فاضي = نبدأ من الصفر، مش من revision قديم.
      // _bySeq هو اللي اتعبّى من الكاش فوق، ففاضي هنا = الكاش فاضي.
      afterRevision: afterRevision ?? (_bySeq.isEmpty ? 0 : _cachedRevision),
    )
        .listen(
      (incoming) {
        if (!mounted) return;
        // أول دفعة في شات من غير كاش = تحميل تاريخ المحادثة، مش وصول
        // لحظي — قياسها بيطلّع بالساعات. بنقيس اللي بعدها بس.
        final hadSeen = _maxSeenSeq > 0;
        ChatMessage? newestInbound;
        setState(() {
          // أول إصدار = أول صفحة وصلت (ولو فاضية، دي إجابة كمان).
          _firstPageArrived = true;
          // عدّاد "وصل جديد وأنا مش تحت" بقى في `_keepNewestVisible`:
          // مصدر واحد يعدّ من الصفوف اللي بترسم فعلًا، فمايتعدش مرتين لو
          // نفس الرسالة وصلت من مسارين (بث + مزامنة).
          for (final m in incoming) {
            // seq أعلى من اللي شفناه = رسالة جديدة فعلًا، مش تحديث.
            if (m.seq > _maxSeenSeq) _fresh[m.id] = Duration.zero;
            _put(m);
            if (m.seq > _maxSeenSeq) {
              // أحدث رسالة واردة جديدة في الدفعة — بنقيسها بعد الحلقة.
              // الدفعة ممكن تحتوي كذا رسالة (رجوع من أوفلاين)، وأقدمهم
              // مش هو اللي المستخدم حاسس بتأخيره.
              if (m.senderId != widget.me.id &&
                  (newestInbound == null || m.seq > newestInbound!.seq)) {
                newestInbound = m;
              }
              _maxSeenSeq = m.seq;
            }
          }
          // الرسالة رجعت من السيرفر: نشيل نسختها المؤقتة.
          //
          // المقارنة على _bySeq كله مش على الدفعة اللي وصلت بس: الدفعة
          // ممكن ما تحتويش الصف (الكاش جايب الرسالة قبل كده، أو المزامنة
          // رجعت التعديلات بس)، والفقاعة كانت تتضاف بعد كده من الطابور
          // فتعيش للأبد والصف موجود. أي صف محمّل بنفس الـclient_msg_id
          // معناه الرسالة اتأكدت — تبقى علامة، مش ساعة.
          final acked = <String>{
            ...incoming.map((m) => m.clientMsgId).whereType<String>(),
            ..._bySeq.values.map((m) => m.clientMsgId).whereType<String>(),
          };
          if (acked.isNotEmpty) {
            _outgoing.removeWhere((m) => acked.contains(m.clientMsgId));
          }
          _trimHeld();
          _error = null;
        });
        // أول صفحة وصلت: الشغل المؤجّل بيمشي دلوقتي بدل ما يستنى المهلة.
        _maybeStartDeferred();
        // زمن وصول الرسالة الواردة: من وقت إنشائها على السيرفر لحد ما
        // دخلت الليستة (نفس فكرة `bubble` في الإرسال). قياس واحد لكل
        // دفعة — المخزن ١٠٠ قياس بس، والرسايل مش المفروض تاكله.
        final arrived = newestInbound;
        if (hadSeen && arrived != null) {
          unawaited(PerfLog.record(
            'inbound',
            DateTime.now().difference(arrived.createdAt).inMilliseconds,
          ));
        }
        // رسالة نظام = حاجة في المجموعة اتغيّرت (عضو، دور، أو إعداد
        // «من يقدر يبعت»). بنقرا الإعداد تاني بدل ما نستنى إعادة فتح الشات.
        if (incoming.any((m) => m.type == 'system')) {
          unawaited(_refreshChatRow());
          // **اسم المجموعة مش في `ChatMeta`.** تغيير الاسم بيوصل كرسالة
          // نظام، و`_refreshChatRow` بيحدّث الإعدادات والعدد بس — فالهيدر
          // كان بيفضل على الاسم القديم لحد ما الشات يتقفل ويتفتح.
          unawaited(_refreshLiveChat());
          // «خرجت/اتشلت» بيوصل كرسالة نظام كمان: بنسأل العضوية هنا بدل ما
          // نستنى إعادة فتح الشات.
          unawaited(_verifyMembership());
        }
        _repairMissingMedia(incoming);
        _scheduleCacheSave();
        _loadReactionsSoon();
        _loadPollsSoon();
        // جهازي استلم الرسايل دي: بلاغ التسليم للمُرسل (✓✓ الرمادية).
        unawaited(DeliveryMarker.instance.markNow(widget.chat.id, _latestSeq));
        // بنحفظ أعلى revision وصلناه: من غيره كل فتح للشات بيعيد تنزيل
        // تاريخ المحادثة من revision = 0 (باندويدث مجاني بيتحرق).
        var maxRev = _cachedRevision;
        for (final m in incoming) {
          if (m.revision > maxRev) maxRev = m.revision;
        }
        if (maxRev > _cachedRevision) {
          // الذاكرة بتتحدّث فورًا، والقرص بياخد الـrevision جوه
          // _saveCacheSnapshot بعد ما حفظ الرسايل ينجح — مش هنا.
          _cachedRevision = maxRev;
          _scheduleCacheSave();
        }
        // بنعلّم مقروء بس لو الرسايل ظاهرة على الشاشة فعلاً.
        if (_atBottom) _scheduleSeenRead();
      },
      onError: (Object e) {
        if (!mounted) return;
        if (e is ChatAccessRevoked) {
          _handleRemoved();
          return;
        }
        // مفيش نت: الشريط اللي فوق الكومبوزر بيقول كده أصلًا. شريط أحمر
        // بـ«حصل خطأ غير متوقع» جنبه بيخلي المستخدم مش عارف يصدّق مين —
        // وده كان بيحصل مع كل رسالة بتدخل الطابور.
        if (isOfflineError(e) || !NetworkStatus.instance.isOnline) {
          // مفيش صفحة هتوصل، فالشاشة بتقول الحقيقة بدل ما تفضل على
          // الهيكل. وفيه كاش معروض؟ الشريط فوق الكومبوزر بيقول «مفيش نت»
          // ومش محتاجين شريط أحمر تاني فوقه. مفيش كاش؟ الجسم كان بيرسم
          // «مفيش رسايل لسه — ابدأ الكلام» للأبد من غير أي طريق للتعافي،
          // فبقى خطأ بزر «جرّب تاني». السحب الدوري هو اللي بيرجّع الشات
          // لوحده أول ما النت يرجع.
          setState(() {
            _firstPageArrived = true;
            if (_bySeq.isEmpty) _error = _ChatScreenState.offlineMessage;
          });
          return;
        }
        // الخطأ الحقيقي بيتسجل بالـid: «حصل خطأ غير متوقع» على الشاشة
        // مش بتقول أي حاجة، والمرة الوحيدة اللي نقدر نعرف السبب فيها هي
        // السجل. من غير السطر ده كان أي تحقيق بيبدأ من الصفر.
        if (e is! PostgrestException) {
          CrashReporting.record(e, StackTrace.current,
              reason: 'chat.messages(${widget.chat.id})');
        } else {
          CrashReporting.record(e, StackTrace.current,
              reason:
                  'chat.messages(${widget.chat.id}) code=${e.code} ${e.message}');
        }
        setState(() {
          _error = AuthService.arabicError(e);
          _firstPageArrived = true;
        });
      },
    );
    _startCatchUp();
    _startChannelHealthCheck();
  }

  /// آخر رسالة لازم تبقى قدام المستخدم بعد أي تحميل أو وصول.
  ///
  /// العيب اللي الفحص لقاه: المستخدم بيدوس على صف في القايمة، الشات بيفتح،
  /// وآخر رسالة **تحت الشاشة** — لازم يعمل scroll بنفسه، فيحسب إن الرسالة
  /// ما وصلتش أو إن التطبيق بيهنج. وكل رسالة جديدة بتوصل والشات مفتوح
  /// كانت بتقع تحت الشاشة بنفس الشكل.
  ///
  /// القاعدة (زي واتساب): **واقف عند آخر الشات ⇒ تفضل عند آخر الشات.**
  /// راجع لفوق يقرأ ⇒ **ما يتزحلقش**، والعدد على زر النزول بيزيد.
  ///
  /// القايمة معكوسة (`reverse: true`)، فآخر الشات = `minScrollExtent`
  /// (صفر) مش `maxScrollExtent`.
  void _keepNewestVisible(List<ChatMessage> rows) {
    final int newest = rows.isEmpty ? 0 : rows.first.seq;
    final int count = rows.length;
    final int previousNewest = _pinnedNewestSeq;
    final bool grew = count > _pinnedRowCount;
    _pinnedRowCount = count;
    _pinnedNewestSeq = newest;
    if (!grew && newest <= previousNewest) return;
    // أول تعبئة للشاشة: المستخدم لسه فاتح الشات، فمكانه آخر رسالة. لو
    // الشات اتفتح على رسالة معيّنة (بحث/رد) الشاشة بتحط الموضع بنفسها
    // في `_jumpToSeq`، فما نزاحمهاش.
    final bool firstFill = previousNewest == 0 && newest > 0;
    if (firstFill && widget.initialMessageId != null) return;
    // أول فتح وعندي رسايل غير مقروءة: الموضع ملك فاصل «رسايل جديدة»
    // (`_positionOnOpenOnce`)، مش القاع.
    if (firstFill && _firstUnreadSeq != null) return;
    if (firstFill || _atBottom) {
      _schedulePinToNewest();
      return;
    }
    if (newest > previousNewest && previousNewest > 0) {
      final int fresh = rows
          .where((ChatMessage m) =>
              m.seq > previousNewest && m.senderId != widget.me.id)
          .length;
      if (fresh == 0) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _atBottom) return;
        setState(() => _missedWhileAway += fresh);
      });
    }
  }

  /// قفزة واحدة للقاع بعد الفريم، لو المستخدم لسه عند آخر الشات.
  ///
  /// بعد الفريم لأن القايمة بتكون اتبنت وقياسات السكرول بقت صح؛ ومرة
  /// واحدة لأن الدفعة الواحدة ممكن تضيف عشر صفوف.
  void _schedulePinToNewest() {
    if (_pinJumpScheduled) return;
    _pinJumpScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pinJumpScheduled = false;
      if (!mounted || !_scroll.hasClients) return;
      if (!_atBottom) return;
      final ScrollPosition position = _scroll.positions.last;
      if (position.pixels != position.minScrollExtent) {
        position.jumpTo(position.minScrollExtent);
      }
      if (_missedWhileAway != 0) setState(() => _missedWhileAway = 0);
    });
  }

  /// موضع الفتح: فاصل «رسايل جديدة» عند أعلى الشاشة (زي واتساب)، **إلا**
  /// لو اللي تحت الفاصل كله بيدخل الشاشة — ساعتها القاع، عشان الرسالة
  /// الجديدة تبان.
  ///
  /// العيب اللي الفحص لقاه: الشات كان بيفتح والفاصل هو اللي بيحدد المكان،
  /// والرسايل الجديدة تطلع برّه الشاشة — ٣/٣ على الباندل المنشور. القاعدة
  /// اللي بتفرّق الحالتين: مسافة المحتوى الجديد (من القاع للفاصل) مقابل
  /// ارتفاع الشاشة.
  void _positionOnOpenOnce(List<ChatMessage> rows) {
    if (_openedPositioned) return;
    final int? firstUnread = _firstUnreadSeq;
    final bool hasUnread = firstUnread != null &&
        rows.any((ChatMessage m) => m.seq >= firstUnread);
    // لسه مفيش داتا: أول بناء بيحصل قبل ما الرسايل توصل، فلو علّمنا
    // «اتظبط» هنا، الموضع ما بيتحسبش أبدًا بعد كده — وده كان بيخلّي
    // القاعدة كلها ماتشتغلش في الفتحة الحقيقية.
    if (rows.isEmpty) return;
    // الشات مفتوح على رسالة معيّنة (بحث/رد): الموضع ملك `_jumpToSeq`.
    if (!hasUnread || widget.initialMessageId != null) {
      _openedPositioned = true;
      return;
    }
    _openedPositioned = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _positionOnDivider(rows, firstUnread);
    });
  }

  /// الموضع على الفاصل — **بحساب**، مش بقياس ودجت.
  ///
  /// القياس الهندسي هنا مش موثوق: القايمة lazy، وصف الفاصل ممكن يكون مبني
  /// أو متشال حسب الكاش، فأي قراءة لمكانه بتطلع على محتوى تاني.
  /// الحساب من أبعاد السكرول الحقيقية مستقر: مسافة الفاصل من القاع =
  /// عدد الصفوف الأحدث منه × متوسط ارتفاع الصف.
  ///
  /// لو المسافة أصغر من الشاشة → كل الجديد بيدخل شاشة واحدة → القاع
  /// (المستخدم يشوف كل اللي وصله). لو أكبر → الفاصل عند أعلى الشاشة
  /// والرسايل الجديدة تحته (زي واتساب).
  void _positionOnDivider(List<ChatMessage> rows, int firstUnread) {
    if (!mounted || !_scroll.hasClients || rows.isEmpty) return;
    final ScrollPosition position = _scroll.positions.last;
    if (position.maxScrollExtent <= 0) return;
    final int newer =
        rows.where((ChatMessage m) => m.seq >= firstUnread).length;
    if (newer <= 0) return;
    final double contentExtent =
        position.maxScrollExtent + position.viewportDimension;
    final double average = (contentExtent / rows.length).clamp(24.0, 600.0);
    final double unreadExtent = newer * average;
    if (unreadExtent <= position.viewportDimension) {
      position.jumpTo(position.minScrollExtent);
      return;
    }
    position.jumpTo(
      unreadExtent.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
    // بعد القفزة: تصحيح متدرّج لحد ما الفاصل يستقر عند أعلى الشاشة.
    //
    // التصحيح مقصوص بـ٦٠٪ من الشاشة لكل خطوة: القفزة الكبيرة كانت بتعدّي
    // الفاصل فيتشال الصف من الشجرة (`currentContext` بتبقى null) وما نقدرش
    // نقيسه تاني. خطوات صغيرة + ٤ محاولات بتوصل، والصف بيفضل مبني.
    _settleDivider(firstUnread, 0);
  }

  void _settleDivider(int firstUnread, int attempt) {
    if (!mounted || !_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final ScrollPosition pos = _scroll.positions.last;
      final RenderObject? divider =
          _unreadDividerKey.currentContext?.findRenderObject();
      final RenderObject? viewportObject =
          _scroll.position.context.storageContext.findRenderObject();
      if (divider is RenderBox &&
          viewportObject is RenderBox &&
          divider.attached &&
          viewportObject.attached) {
        final double delta = divider.localToGlobal(Offset.zero).dy -
            viewportObject.localToGlobal(Offset.zero).dy;
        if (delta.abs() < 2 || attempt >= 4) return;
        final double limit = pos.viewportDimension * 0.6;
        final double step = delta.clamp(-limit, limit);
        pos.jumpTo(
          (pos.pixels + step).clamp(pos.minScrollExtent, pos.maxScrollExtent),
        );
        _settleDivider(firstUnread, attempt + 1);
        return;
      }
      // الفاصل مش مبني (بعيد): قفزة تقديرية ناحية أول رسالة غير مقروءة.
      if (attempt >= 4) return;
      _approximateJump(firstUnread);
      _settleDivider(firstUnread, attempt + 1);
    });
  }
}
