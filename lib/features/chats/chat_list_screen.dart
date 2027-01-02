import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/app_motion.dart';

import '../../core/timeouts.dart';
import '../../data/app_lock_service.dart';
import '../../data/ar_text.dart';
import '../../data/auth_service.dart';
import '../../design/widgets/app_filled_button.dart';
import 'starred_screen.dart';
import '../../data/chat_custom_lists.dart';
import '../../data/chat_lists_prefs.dart';
import '../settings/app_lock_settings_screen.dart';
import '../../data/chat_lock_store.dart';
import 'chat_favourites_store.dart';
import '../../data/batch_receipts.dart';
import '../../data/bulk_mark_read.dart';
import '../../data/chat_repository.dart';
import '../../data/session_expiry.dart';
import '../auth/invite_code_dialog.dart';
import '../../design/widgets/design.dart';
import '../../domain/models/app_user.dart';
import '../../data/manual_unread_store.dart';
import '../../domain/models/chat_summary.dart';
import '../../data/notification_service.dart';
import '../../data/user_realtime.dart';
import '../../data/permission_service.dart';
import '../../data/push_health_ledger.dart';
import '../../data/push_service.dart';
import '../../data/status_repository.dart';
import '../../data/supabase_status_repository.dart';
import '../permissions/permission_prompt.dart';
import '../chat/chat_snack.dart';
import '../chat/sticker_import_sheet.dart';
import '../chat/new_group_screen.dart';
import '../settings/settings_screen.dart';
import '../../theme/app_palette.dart';
import '../../theme/chat_colors.dart';
import '../../theme/app_theme.dart';
import '../../data/app_update.dart';
import '../../data/update_notice.dart';
import '../../data/update_prefs.dart';
import '../update/update_banner.dart';
import '../update/update_gate.dart';
import '../update/update_sheet.dart';
import '../common/highlighted_text.dart';
import '../../design/widgets/chat_search_empty.dart';
import '../../design/widgets/app_menu.dart';
import '../../design/widgets/chat_list_skeleton.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../contacts/contacts_discovery.dart';
import '../../data/draft_store.dart';
import '../../data/incoming_intent.dart';
import '../chat/group_invite_sheet.dart';
import '../../data/web_links_stub.dart'
    if (dart.library.js_interop) '../../data/web_links.dart' as web_links;
import '../chat/share_target_picker.dart';
import '../../data/saved_chat.dart';
import 'chat_list_preview.dart';
import 'local_preview_source.dart';
import '../../data/outbox.dart';
import '../../data/outbox_flusher.dart';
import '../../data/network_status.dart';
import '../../data/chat_list_cache.dart';
import '../../data/local_message_store.dart';
import '../../data/supabase_chat_repository.dart';
import '../../data/chat_font_loader.dart';
import '../../data/perf_log.dart';
import '../../data/offline_error.dart';
import '../common/user_avatar.dart';
import 'add_person_sheet.dart';
import '../calls/call_history_screen.dart';
import '../chat/chat_screen.dart';
import '../status/status_page.dart';
import '../status/status_tray.dart';
import '../chat/camera_screen.dart';
import '../contacts/contacts_screen.dart';
import '../settings/lists_settings_screen.dart';
import '../../design/widgets/keyboard_shortcut_scope.dart';
import '../settings/settings_widgets.dart';
import '../../theme/design_tokens.dart';
import '../../design/numerals.dart';
import '../../design/smart_date_ar.dart';
import '../../core/haptics/app_haptics.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
    this.messageChanges,
    this.chatListChanges,
    this.receiptChanges,
    this.enableRealtimeFallback,
    this.reconnections,
    this.pendingChatIds,
    this.statusRepository,
    this.onSignOut,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;

  /// الخروج من الحساب. بيتحول لإعدادات زي ما هو — الصف في الإعدادات
  /// بيختفي لو ده null، وكان مكان بيتمرر من هنا فالزرار كان ميت في
  /// المسار الأساسي (الفروع التانية بتوصل الإعدادات من غير الخروج).
  final Future<void> Function()? onSignOut;
  final Stream<Map<String, dynamic>>? messageChanges;

  /// إشارات «المحادثة دي بقت موجودة عندي» (جروب جديد أو ضافة). منفصلة عن
  /// [messageChanges] لأن وراها مفيش رسالة.
  final Stream<Map<String, dynamic>>? chatListChanges;

  /// إشارات التسليم/القراءة (`delivery_receipt` / `read_receipt`).
  ///
  /// **ده اللي كان ناقص:** العلامات (✓ / ✓✓ / الأزرق) كانت بتتحرك جوه
  /// المحادثة بس، لأن `chat_boot` هو اللي بيسمع على
  /// `UserRealtime.instance.receipts`. القايمة مكانتش بتسمع خالص، فالمستخدم
  /// بره الشات لازم يفتح المحادثة عشان يعرف رسالته وصلت ولا اتقرت.
  final Stream<Map<String, dynamic>>? receiptChanges;

  /// شبكة أمان التحديث الدوري (شوف [_startRealtimeFallback]).
  ///
  /// الافتراضي: بتشتغل لما الشاشة بتسمع على `UserRealtime` بنفسها. لما حد
  /// بيمرّر مصدر أحداث من برّه (اختبار)، صاحب المصدر هو المسؤول عن التحديث
  /// — ومفيش poll من غير داعي.
  final bool? enableRealtimeFallback;
  final Stream<String>? reconnections;

  /// محادثات فيها رسالة لسه في طابور الإرسال — حقن للتستات.
  ///
  /// null (الافتراضي في التطبيق) = الشاشة بتقراها بنفسها من `Outbox`،
  /// فالساعة ⏱ بتظهر لما ترجع من الشات ورسالتك لسه مابعتتش.
  final Set<String>? pendingChatIds;

  /// مصدر الحالات. الاختبارات بتمرر واحد مزيف؛ التطبيق بيستخدم Supabase.
  final StatusRepository? statusRepository;

  /// عدّاد تشخيص للاختبارات بس: كام صف محادثة اتبنى.
  static int debugRowBuilds = 0;

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with WidgetsBindingObserver {
  List<ChatSummary>? _chats;
  Map<String, ChatFlags> _flags = <String, ChatFlags>{};

  /// مسودات مكتوبة ومش مبعوتة — بتتعرض في مكان آخر رسالة.
  Map<String, String> _drafts = <String, String>{};
  final DraftStore _draftStore = DraftStore();

  /// محادثات آخر رسالة فيها لسه في الطابور (بتتبعت) — علامتها ⏱ زي واتساب.
  ///
  /// بتيجي من `Outbox` (مصدر واحد للإرسال)، وبتتحدّث عند فتح القايمة،
  /// وكل دقيقة مع تفريغ الطابور، وعند الرجوع من شات. الرسالة اللي
  /// اتقالت للسيرفر بتخرج من الطابور، فالساعة بتتشال و✓ بتحل مكانها.
  Set<String> _pendingChatIds = <String>{};

  /// معاينات مبنية من الكاش المحلي بدل صف السيرفر: «حذف عندي» لآخر
  /// رسالة، أو رسالة في الكاش أحدث من الصف. الصف بيقراها لو موجودة.
  Map<String, ChatPreviewOverride> _localPreviews =
      <String, ChatPreviewOverride>{};
  final LocalPreviewSource _previewSource = LocalPreviewSource();
  bool _previewsRunning = false;
  bool _previewsDirty = false;

  /// بنعرض المحادثات المؤرشفة بس؟ (زرار الأرشيف في الهيدر بيقلبها)
  bool _showArchived = false;

  /// آخر محادثة اتفتحت باختصار «الدردشة التالية/السابقة». -1 = لسه مفيش.
  int _shortcutChatIndex = -1;

  /// بنعرض المحادثات المقفولة؟ بيتفتح بالرقم السري من صف «المحادثات
  /// المقفولة» فوق القايمة، وبيرجع مقفول مع كل فتح للتطبيق.
  bool _showLocked = false;

  /// التبويب الحالي: ٠ دردشات، ١ تحديثات، ٢ مكالمات (شريط سفلي زي واتساب).
  int _tab = 0;

  /// فلتر القايمة: الكل / غير مقروءة / المجموعات (شرائح فوق القايمة).
  ChatListFilter _listFilter = ChatListFilter.all;

  /// وضع التحديد المتعدد: معرّفات المحادثات المختارة. فاضي = مفيش تحديد.
  final Set<String> _selectedIds = <String>{};

  /// وضع التحديد مفتوح من غير ما يكون فيه صف مختار («تحديد الدردشات» من
  /// قائمة ⋮). من غيره الوضع كان بيرجع يتقفل أول ما آخر صف يتشال.
  bool _selectMode = false;

  bool get _selecting => _selectMode || _selectedIds.isNotEmpty;

  /// قائمة مخصصة مفعّلة كفلتر (null = مفيش). بتتفعّل من شريحتها.
  String? _customListId;

  /// اللي أنا حاظرهم — محادثاتهم الفردية مش بتظهر في القايمة.
  Set<String> _blocked = <String>{};

  /// بحث في نص الرسايل عبر كل المحادثات (على السيرفر).
  List<MessageSearchHit> _hits = <MessageSearchHit>[];
  bool _hitsLoading = false;
  bool _hitsUnavailable = false;

  /// سقف نتايج الرسايل اللي السيرفر بيرجّعه في النداء الواحد (الدالة
  /// `search_messages` بتقصّ على ٥٠). النداء والواجهة بيقروا الرقم من
  /// هنا عشان مايفترقوش.
  static const int _hitsCap = 30;
  Timer? _searchDebounce;
  String _hitsQuery = '';

  /// فلاتر البحث: النوع والمدى الزمني. السيرفر بياخدها كبارامترات.
  String? _hitsType;
  int _hitsDays = 0;

  /// بحث في قايمة المحادثات — بالاسم أو بآخر رسالة.
  bool _searching = false;
  final TextEditingController _searchQuery = TextEditingController();

  /// نص البحث زي ما القايمة بتقراه.
  ///
  /// Notifier مش قراءة مباشرة من الـcontroller: الـcontroller بيبلّغ
  /// كمان لما المؤشر أو التحديد يتغيّر، وإحنا عايزين القايمة تتبني
  /// لما النص يتغيّر بس. وقبل كده كان setState فاضي على الشاشة كلها
  /// مع كل حرف.
  final ValueNotifier<String> _searchText = ValueNotifier<String>('');
  String? _error;
  bool _loading = true;
  bool _busy = false;
  /// محادثات علّمتها كغير مقروءة بإيدي (محلي، مش على السيرفر).
  Set<String> _manualUnread = <String>{};
  StreamSubscription<String>? _pushOpenSub;

  /// محادثة اتفتحت من إشعار والتطبيق مقفول: بنستناها لحد ما القفل يتفتح.
  /// من غير كده المحادثة كانت بتتفتح ورا شاشة القفل، وعلامات القراءة
  /// كانت بتتبعت لصاحبها قبل ما المستخدم يشوف حاجة.
  String? _lockedPendingChat;

  /// مشاركة/لينك جاي من بره والتطبيق مقفول: بيتأجّل لحد ما القفل يتفتح،
  /// وإلا محتوى المشاركة يبان فوق شاشة القفل.
  IncomingIntent? _lockedPendingIntent;
  StreamSubscription<IncomingIntent>? _incomingSub;
  StreamSubscription<String>? _webInvitesSub;
  StreamSubscription<String>? _webLinksSub;
  Timer? _outboxTimer;

  /// الشبكة: أول ما النت يرجع بنحاول نبعت المستني فورًا، مش نستنى المؤقت.
  StreamSubscription<bool>? _networkSub;
  Timer? _changesDebounce;
  StreamSubscription<Map<String, dynamic>>? _messageChanges;
  StreamSubscription<Map<String, dynamic>>? _chatListChanges;
  StreamSubscription<Map<String, dynamic>>? _receiptChanges;
  StreamSubscription<String>? _reconnections;
  final Set<String> _changedChatIds = <String>{};
  bool _appActive = true;
  bool _applyingChanges = false;
  int _fullLoadGeneration = 0;
  bool _fullLoadInFlight = false;

  /// طلب تحديث صامت وصل وإحنا بنحمّل: بيتنفّذ بعد ما الشغال يخلص بدل ما
  /// يتبلع. قبل كده إعادة الاتصال وسط تحميل كانت بتضيع خالص والقايمة
  /// تفضل على حالها القديم لحد التحديث اللي بعده.
  bool _fullLoadQueued = false;

  /// اتسجل قياس «القايمة وصلت» مرة واحدة في التشغيل ده.
  bool _bootMarked = false;

  /// تاريخ الكتم الدائم. نفس عمود muted_until، وأبعد من أي «النهاردة».
  static final DateTime _foreverUntil = DateTime.utc(9999, 12, 31);

  /// حجم صفحة قايمة المحادثات. القايمة مش مسقوفة: بتيجي صفحة صفحة مع
  /// التمرير، عشان صاحب 300 محادثة يشوفهم كلهم.
  static const int _pageSize = 50;

  /// فيه صفحة جاية على السيرفر؟
  bool _hasMoreChats = false;

  /// بنحمّل صفحة واحدة بس في المرة، حتى لو الفوتر اتبني كذا مرة.
  bool _loadingMore = false;

  /// مصدر بيانات شريط الحالات.
  late final StatusRepository _statuses =
      widget.statusRepository ?? SupabaseStatusRepository();

  /// بيتغيّر مع كل سحب للتحديث عشان الشريط يعيد قراءة الحالات.
  int _statusTick = 0;

  /// المحادثات اللي وصلها رسالة دلوقتي: صفها بيتلوّن بـ unreadHighlightBg
  /// ويرجع لطبيعته لوحده بعد highlightHold.
  final Set<String> _flashChatIds = <String>{};
  Timer? _flashTimer;

  @override
  void initState() {
    super.initState();
    // القوائم المخصصة محلية: بنحمّلها مرة وبنسمع عليها عشان الشريحة تظهر
    // وتختفي مع التغيير من غير إعادة بناء الشاشة.
    unawaited(ChatCustomListsStore.instance.load());
    ChatCustomListsStore.instance.lists.addListener(_onCustomListsChanged);
    WidgetsBinding.instance.addObserver(this);
    _messageChanges = (widget.messageChanges ?? UserRealtime.instance.messages).listen((event) {
      final chatId = event['chat_id'];
      if (chatId is! String || chatId.isEmpty || !_appActive) return;
      // العدّاد من الحدث نفسه قبل ما نقرا السيرفر.
      //
      // الحدث جاي بـ`seq` الرسالة الجديدة، والقايمة بتعرض
      // `unread_count = seq - my_last_read_seq` من السيرفر. لو استنينا
      // قراءة الصف، برست رسايل بيفضل العدّاد متأخر (شوف: ٣ رسايل ورا
      // بعض = الشارة فضلت «١»). العدّاد هنا بيتحسب من الـseq اللي في
      // إيدينا، وقراءة الصف بعد كده بتأكّده أو بتصحّحه.
      _bumpUnreadFromEvent(chatId, event);
      _changedChatIds.add(chatId);
      _flashRow(chatId);
      _scheduleChatChanges();
    });
    // محادثة بقت موجودة عندي: بنقراها من السيرفر وبنحطها في القايمة. من
    // غير المسار ده الجروب الجديد كان مابيظهرش غير بعد ريلود كامل، لأن
    // قناة المستخدم مكانت بتبعت إلا `message_changed` (من تريجر الرسائل).
    _chatListChanges =
        (widget.chatListChanges ?? UserRealtime.instance.chatChanges)
            .listen((event) {
      final chatId = event['chat_id'];
      if (chatId is! String || chatId.isEmpty || !_appActive) return;
      _changedChatIds.add(chatId);
      _scheduleChatChanges();
    });
    // علامات التسليم والقراءة: الصف بيتقرا تاني لما توصل إشارة لمحادثة
    // مش مفتوحة. من غير السطر ده العلامة كانت بتتحرك جوه الشات بس.
    _receiptChanges =
        (widget.receiptChanges ?? UserRealtime.instance.receipts)
            .listen((signal) {
      final chatId = signal['chat_id'];
      if (chatId is! String || chatId.isEmpty || !_appActive) return;
      // قراءتي أنا بتتحسب في المسار اللي بيكتب `my_last_read_seq`، والإشارة
      // دي جاية من الطرف التاني — اللي بتهمنا علاماته.
      final uid = signal['user_id'];
      if (uid is String && uid == widget.me.id) return;
      _changedChatIds.add(chatId);
      _scheduleChatChanges();
    });
    _reconnections = (widget.reconnections ?? UserRealtime.instance.reconnected).listen((uid) {
      if (uid != widget.me.id || !_appActive) return;
      unawaited(_load(silent: true));
      // النت رجع: الباك أوف ممكن يكون وصل ١٠ دقايق، فمنستناش. بنصفّره
      // وبنحاول على طول — الرسالة تطلع في نفس لحظة رجوع الشبكة.
      unawaited(_flushAfterReconnect());
    });
    _load();
    // شرائح الفلتر من تفضيلات المستخدم (شاشة «القوائم» بتعدّلها).
    unawaited(ChatListsPrefs.instance.load());
    unawaited(ChatFavouritesStore.instance.load());
    // تغيير المفضلة من صف المحادثة بيحدّث الشريحة والقايمة فورًا.
    ChatFavouritesStore.instance.ids.addListener(_onFavouritesChanged);
    // القفل: القايمة بتسمع على المجموعة عشان قفل محادثة من «معلومات
    // المحادثة» يشيلها من القايمة على طول من غير ما تحتاج إعادة فتح.
    unawaited(ChatLockStore.instance.load());
    ChatLockStore.instance.ids.addListener(_onFavouritesChanged);
    // آخر نسخة محفوظة بتتعرض في نفس لحظة الفتح، قبل ما السيرفر يرد.
    unawaited(_primeFromCache());    unawaited(_loadDrafts());
    // المحظورين مستقلة تمامًا عن القايمة (الفلاتر بتتطبق في الواجهة)،
    // فبتتبعت مع الموجة الأولى بدل ما تقعد لوحدها بعدها (اتقاس ٦٢٦ مللي
    // في ٣٠٨ كطلب منفرد بين الموجتين).
    unawaited(_loadBlocked());
    unawaited(_loadManualUnread());
    _startOutboxTimer();
    unawaited(_refreshPendingChats());
    _startRealtimeFallback();
    NetworkStatus.instance.start();
    _networkSub = NetworkStatus.instance.changes.listen((online) {
      if (!online) return;
      unawaited(_flushAfterReconnect());
      // الشاشة كانت واقفة على خطأ شبكة: بنعيد التحميل لوحدنا بدل ما
      // المستخدم يدوس «جرّب تاني» ويلاقي رسايله المستنية اتبعتت.
      if (mounted && _error != null) unawaited(_load(silent: true));
    });
    // تسجيل توكن الإشعارات (لو Firebase مظبوط). أي فشل بيتبلع جوه الخدمة.
    // بعد أول إطار: التسجيل مش شرط لرسم القايمة، وطلب `register_device_token`
    // كان بيتبعت في نفس لحظة طلب القايمة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(PushService.instance.start(widget.me.id, widget.repository));
      }
    });
    // الدوس على إشعار بيفتح المحادثة بتاعته — سواء التطبيق كان في الخلفية
    // أو مقفول خالص (getInitialMessage بترجّعها مرة واحدة عند الفتح).
    _pushOpenSub = PushService.instance.chatOpens.listen(_openFromPush);
    // مشاركة من تطبيق تاني أو لينك محادثة: أندرويد بيبعتهم على القناة.
    _incomingSub = IncomingIntentService.instance.events.listen(
      (IncomingIntent intent) => unawaited(_handleIncoming(intent)),
    );
    unawaited(IncomingIntentService.instance.bind());
    // روابط المحادثة على الويب: /#/chat/<id> بيفتح المحادثة زي الإشعار.
    _webLinksSub = web_links.WebLinks.instance.opens.listen((String chatId) {
      unawaited(_openFromPush(chatId, fromNotification: false));
      // الرابط بيتنضف بعد الفتح: الـid اللي بيفضل في العنوان بيفتح المحادثة
      // تاني مع كل ريفريش (نفس عيب كود الدعوة).
      web_links.WebLinks.instance.consumeChat();
    });
    // دعوة مجموعة على الويب: /#/join/<code> — نفس مسار اللينك الجاي
    // من أندرويد.
    _webInvitesSub = web_links.WebLinks.instance.inviteOpens.listen(
      (String code) => unawaited(_joinFromInvite(code)),
    );
    web_links.WebLinks.instance.start();
    AppLockService.instance.locked.addListener(_onLockChanged);
    // إشعار اتفتح والتطبيق كان مقفول خالص: الحدث بييجي قبل ما الشاشة
    // تكون مستمعة، فبناخد المحادثة المستنية من PushService.
    final pending = PushService.instance.takePendingChat();
    if (pending != null) {
      unawaited(_openFromPush(pending));
    }
    // إذن الإشعارات بعد تسجيل الدخول، مش قبل أول إطار.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      NotificationService.instance.attachNativeChatOpener(_openNativeChat);
      unawaited(_askNotificationPermission());
      // خط الشات (159KB) بيبدأ تحميله من الإقلاع (`main.dart` ←
      // `ChatFontLoader.kickAtBoot`) بعد أول فريم. النداء ده شبكة أمان لو
      // الإقلاع اتأخر: بياخد نفس الـfuture المشترك، فمفيش تحميل تاني.
      // `catchError`: `ensureLoaded` بيعيد رمي الفشل عشان `_guard`
      // يعدّ المحاولات — وهنا مفيش مستخدم للخطأ، فالفتح بيكمّل بخط الواجهة.
      unawaited(ChatFontLoader.ensureLoaded().catchError((Object _) {}));
    });
  }

  /// إذن الإشعارات بعد أول دخول.
  ///
  /// الخدمة الموحّدة هي اللي بتقرر: لو الإذن مفتوح مفيش أي حوار، ولو
  /// اتسأل قبل كده بتطلب من النظام على طول، ولو بقى مقفول نهائيًا بتقول
  /// للمستخدم يفتح الإعدادات بدل ما تزعجه كل مرة.
  Future<void> _askNotificationPermission() async {
    try {
      final service = PermissionService.instance;
      // من غير منصة (اختبار) مفيش حاجة تتطلب.
      if (!await service.supported) return;
      if (await service.status(AppPermission.notifications) ==
          PermissionState.granted) {
        return;
      }
      // استنى شوية عشان الحوار ما يطلعش فوق شاشة بتتفتح لسه.
      await Future<void>.delayed(const Duration(milliseconds: 800)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
      if (!mounted) return;
      await askForPermission(context, AppPermission.notifications);
    } catch (_) {
      // أي فشل هنا مش حرج
    }
  }

  void _onCustomListsChanged() {
    if (!mounted) return;
    final String? active = _customListId;
    setState(() {
      // القائمة اللي الفلتر عليها اتشالت: بنرجع «الكل» بدل قايمة فاضية
      // المستخدم مش عارف يرجع منها.
      if (active != null && ChatCustomListsStore.instance.byId(active) == null) {
        _customListId = null;
      }
    });
  }

  @override
  void dispose() {
    ChatCustomListsStore.instance.lists.removeListener(_onCustomListsChanged);
    NotificationService.instance.detachNativeChatOpener(_openNativeChat);
    _searchDebounce?.cancel();
    _flashTimer?.cancel();
    _rowRefreshRetry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _outboxTimer?.cancel();
    _realtimeFallback?.cancel();
    unawaited(_networkSub?.cancel());
    _changesDebounce?.cancel();
    unawaited(_messageChanges?.cancel());
    unawaited(_chatListChanges?.cancel());
    unawaited(_receiptChanges?.cancel());
    unawaited(_reconnections?.cancel());
    unawaited(_pushOpenSub?.cancel());
    unawaited(_incomingSub?.cancel());
    unawaited(_webInvitesSub?.cancel());
    unawaited(_webLinksSub?.cancel());
    AppLockService.instance.locked.removeListener(_onLockChanged);
    ChatFavouritesStore.instance.ids.removeListener(_onFavouritesChanged);
    ChatLockStore.instance.ids.removeListener(_onFavouritesChanged);
    super.dispose();
  }

  /// شبكة أمان للرسالة الواصلة: القايمة بتعتمد على قناة `user:<uid>` إن
  /// رسالة جديدة تبان. لو القناة وقعت (سوكت ميت من غير ما المكتبة تعرف)،
  /// مفيش أي حدث بيوصل — والصف بيفضل زي ما هو لحد ريفريش يدوي. اتقاس على
  /// ٣٢١: رسالة وصلت وظهرت في القايمة بعد ~٤٩ ثانية، و`inbound` ٢٦٩٥ms.
  ///
  /// بنسأل السيرفر كل ٢٠ ثانية **بس** لما القناة مش متصلة، ووقت ما القايمة
  /// ظاهرة والتطبيق في المقدمة. القناة سليمة = صفر طلبات زيادة.
  static const Duration _fallbackEvery = Duration(seconds: 20); // design-lint: ok (دورة شبكة، مش حركة)
  Timer? _realtimeFallback;

  void _startRealtimeFallback() {
    // ممكن تتنادى من حدث realtime بعد ما الشاشة تتقفل (إلغاء الاشتراك
    // غير متزامن)، وساعتها كنا بنعمل Timer.periodic جديد محدش هيلغيه —
    // مؤقت بيسأل السيرفر كل ٢٠ ثانية لشاشة مش موجودة.
    if (!mounted) return;
    final bool enabled =
        widget.enableRealtimeFallback ?? (widget.messageChanges == null);
    if (!enabled) return;
    _realtimeFallback?.cancel();
    _realtimeFallback = Timer.periodic(_fallbackEvery, (_) { // design-lint: ok (مؤقت شبكة)
      if (!mounted || !_appActive) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (UserRealtime.instance.isConnected) return;
      unawaited(_load(silent: true));
    });
  }

  void _startOutboxTimer() {
    if (!mounted) return;
    _outboxTimer?.cancel();
    _outboxTimer = Timer.periodic(const Duration(minutes: 1), (_) { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      unawaited(_flushOutbox());
      // الشاشة واقفة على خطأ شبكة: بنحاول تاني كل دقيقة بدل ما تفضل
      // واقفة لحد ما المستخدم يدوس «جرّب تاني».
      if (mounted && _error != null) unawaited(_load(silent: true));
    });
  }

  void _scheduleChatChanges() {
    _changesDebounce?.cancel();
    _changesDebounce = Timer(const Duration(milliseconds: 250), () { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      unawaited(_applyChatChanges());
    });
  }

  Future<void> _applyChatChanges() async {
    if (!mounted || !_appActive || _applyingChanges || _fullLoadInFlight || _chats == null) return;
    // القايمة مش ظاهرة (شات مفتوح فوقها أو شيت): كل رسالة بتوصل كانت
    // بتعمل قراءة شبكة للمحادثة دي (`chat_list?...&id=eq.`) و`setState`
    // على شاشة محدش شايفها. القياس: ٤ قراءات من النوع ده في دقيقة واحدة
    // وإحنا جوه شات، كل واحدة ٣١٠–٣٧٥ مللي. بنأجّلها لحد الرجوع، ولحظة
    // الرجوع `_load(silent: true)` بتجيب القايمة كلها أصلاً.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      // مش بنفضّي المجموعة: التحديث بيتأجل مش بيتشال. الرجوع بيعمل
      // `_load(silent: true)`، وأي حدث جديد بعد الرجوع بيلقط الباقي.
      return;
    }
    _applyingChanges = true;
    final ids = _changedChatIds.toList(growable: false);
    final generation = _fullLoadGeneration;
    _changedChatIds.clear();
    // الدفعة بتتجمع هنا وبتتنشر مرة واحدة في الآخر: قبل كده كل محادثة
    // كانت بتعمل setState لوحدها مع ترتيب كامل للقايمة، فدفعة من عشرين
    // محادثة كانت بتعيد بناء الشاشة وترتيب القايمة عشرين مرة.
    final loaded = <String, ChatSummary?>{};
    try {
      for (final id in ids) {
        try {
          final updated = await widget.repository.loadChat(id);
          if (!mounted || !_appActive) return;
          if (generation != _fullLoadGeneration) {
            _changedChatIds.addAll(ids);
            return;
          }
          loaded[id] = updated;
        } catch (e, st) {
          // جلسة ميتة: بنوقف الدفعة كلها بدل ما كل محادثة تطلع 401 لوحدها.
          if (SessionExpiry.reportIfExpired(e)) {
            _changedChatIds.clear();
            return;
          }
          // لو النت وقع، المزامنة عند رجوع الاتصال بتجيب الحالة الحالية.
          // أي حاجة تانية — وأهمها خطأ في ChatSummary.fromMap لمحادثة
          // جديدة — كانت بتتبلع هنا فيختفي الصف من غير أثر.
          debugPrint('chat_list.applyChanges($id): $e\n$st');
        }
      }
      if (loaded.isEmpty) return;
      final current = _chats;
      if (current == null) return;
      setState(() {
        for (final entry in loaded.entries) {
          // الصف القديم قبل الشيل: منه بناخد تقدّم الإيصالات اللي عرفناه
          // (✓✓ رمادية من `fillDeliveredSeqs`) — الـview مش بيضمنها.
          final int oldIndex =
              current.indexWhere((chat) => chat.id == entry.key);
          final ChatSummary? previous =
              oldIndex >= 0 ? current[oldIndex] : null;
          current.removeWhere((chat) => chat.id == entry.key);
          ChatSummary? updated = entry.value;
          if (updated != null && previous != null) {
            updated = updated.withReceiptProgressFrom(previous);
          }
          if (updated != null) {
            // القراءة أقدم من آخر حدث شفناه؟ مالناش دعوة ننزّل العدّاد:
            // السيرفر لسه مالحقش يحدّث صف المحادثة. بنعيد حساب العدّاد من
            // **أحدث** `my_last_read_seq` اللي في الصف (مش من الرقم
            // القديم اللي في الشاشة): لو المستخدم قرا وسط البرست، الصف
            // بيرجّع القراءة الجديدة والعدّاد بيطلع صح.
            final int floor = _unreadSeqFloor[entry.key] ?? 0;
            if (updated.seq <= floor) {
              final int optimistic = floor - updated.myLastReadSeq;
              if (optimistic > updated.unreadCount) {
                updated = updated.copyWith(unreadCount: optimistic);
              }
            }
            current.add(updated);
          }
        }
        _sortChats(current);
      });
      unawaited(_syncLocalPreviews(current));
    } finally {
      _applyingChanges = false;
      if (mounted && _appActive && _changedChatIds.isNotEmpty) _scheduleChatChanges();
    }
  }

  /// عدّاد غير المقروء من حدث الرسالة نفسه.
  ///
  /// [event] فيه `seq` الرسالة و`sender_id`. بنحسب
  /// `seq - my_last_read_seq` ونحطه لو أكبر من الموجود — يعني الشارة
  /// بتزيد مع كل رسالة فورًا بدل ما تستنى قراءة الصف. رسايلي أنا مش
  /// «وارد» فمش بتزوّد العدّاد. والقايمة مش ظاهرة (شات مفتوح فوقها)
  /// مش بتتلمس: الرجوع بيعمل تحميل كامل.
  /// أعلى `seq` شفناه في حدث لكل محادثة. القراءة اللي بترجع أقدم من كده
  /// (السيرفر لسه مالحقش) مابتنزّلش العدّاد اللي حسبناه من الحدث.
  final Map<String, int> _unreadSeqFloor = <String, int>{};

  void _bumpUnreadFromEvent(String chatId, Map<String, dynamic> event) {
    final chats = _chats;
    if (chats == null) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final senderId = event['sender_id'];
    if (senderId is String && senderId == widget.me.id) return;
    final rawSeq = event['seq'];
    if (rawSeq is! num) return;
    final int index = chats.indexWhere((ChatSummary c) => c.id == chatId);
    if (index < 0) return;
    final ChatSummary chat = chats[index];
    final int eventSeq = rawSeq.toInt();
    final int floor = _unreadSeqFloor[chatId] ?? 0;
    if (eventSeq > floor) _unreadSeqFloor[chatId] = eventSeq;
    final int unread = eventSeq - chat.myLastReadSeq;
    if (unread <= chat.unreadCount) return;
    setState(() => chats[index] = chat.copyWith(unreadCount: unread));
  }

  /// إبراز صف وصلته رسالة: بيقفل لوحده، ومفيش أنيميشن متكرر.
  void _flashRow(String chatId) {
    if (!mounted) return;
    setState(() => _flashChatIds.add(chatId));
    _flashTimer?.cancel();
    _flashTimer = Timer(AppTiming.base.highlightHold, () {
      if (!mounted) return;
      setState(_flashChatIds.clear);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appActive = true;
      unawaited(_load(silent: true));
      _startOutboxTimer();
      unawaited(_refreshPendingChats());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _appActive = false;
      _outboxTimer?.cancel();
      _changesDebounce?.cancel();
      _changedChatIds.clear();
    }
  }

  /// بيفرّغ طابور الرسايل المستنية لكل المحادثات.
  ///
  /// بيتنادى مع فتح القايمة (أول ما التطبيق يفتح والنت رجع) وكل دقيقة
  /// وهو شغال. قبل كده النص كان بيتبعت بس لو فتحت الشات، والصورة كانت
  /// بتضيع خالص.
  Future<void> _flushOutbox() async {
    final pending = await Outbox.instance.all();
    _setPendingChats(pending);
    if (pending.isEmpty) return;
    await OutboxFlusher.flush(repository: widget.repository, uid: widget.me.id);
    // الرسائل اللي اتبعتت بتحدّث الصف بالقناة، مش بسحب القايمة كلها.
    // اللي لسه مستني (النت لسه مقفول) بيفضل عليه ⏱.
    if (mounted) unawaited(_refreshPendingChats());
  }

  /// ⏱ في القايمة = رسالة لسه في الطابور. العنصر اللي فشل نهائيًا
  /// (`failed`/`tooLarge`) مالوش ساعة: مستني تدخّل المستخدم مش مستني نت.
  void _setPendingChats(List<OutboxItem> items) {
    final Set<String> next = <String>{
      for (final OutboxItem item in items)
        if (!item.failed && !item.tooLarge) item.chatId,
    };
    if (setEquals(next, _pendingChatIds) || !mounted) return;
    setState(() => _pendingChatIds = next);
  }

  /// بيقرا الطابور ويعرض الساعة على صفوفه. أي فشل بيتبلع: الطابور مش
  /// حالة حرجة زي القايمة، وأسوأ حاجة إن الساعة ما تظهرش.
  Future<void> _refreshPendingChats() async {
    try {
      _setPendingChats(await Outbox.instance.all());
    } catch (_) {
      // مفيش طابور متاح (لسه بيتحمّل أو فشل قراءة).
    }
  }

  /// بعد رجوع الشبكة: بنصفّر الباك أوف الأول وبعدين بنفرّغ.
  Future<void> _flushAfterReconnect() async {
    await Outbox.instance.makeAllDue();
    if (!mounted) return;
    await _flushOutbox();
  }

  void _toggleSearch() {
    // المؤقّت بيتشال هنا مرة واحدة: الخروج من البحث بيحصل من مكانين
    // (زرار الرجوع و«امسح البحث»)، ولو المستخدم كتب وخرج قبل الـ٤٠٠ms
    // المؤقّت بيضرب بعد الخروج وبيعيد استعلام على شاشة اتقفلت.
    _searchDebounce?.cancel();
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchQuery.clear();
        _searchText.value = '';
        _hits = <MessageSearchHit>[];
        _hitsQuery = '';
      }
    });
  }

  /// مسح نص البحث من غير ما تقفل وضعه — زر «امسح البحث» في الحالة
  /// الفاضية (ك-٣).
  void _clearSearchText() {
    _searchQuery.clear();
    setState(() {
      _searchText.value = '';
      _hits = <MessageSearchHit>[];
      _hitsQuery = '';
      _hitsLoading = false;
    });
  }

  /// بحث في نص الرسايل: بعد ما المستخدم يسكت 400ms، وعلى السيرفر.
  void _scheduleSearch() {
    _searchDebounce?.cancel();
    final query = _searchQuery.text.trim();
    if (query.length < 2) {
      setState(() {
        _hits = <MessageSearchHit>[];
        _hitsQuery = '';
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 400), () { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      unawaited(_runSearch(query));
    });
  }

  Future<void> _runSearch(String query) async {
    setState(() {
      _hitsLoading = true;
      _hitsQuery = query;
    });
    try {
      final hits = await widget.repository.searchAllMessages(
        query,
        limit: _hitsCap,
        type: _hitsType,
        from: _hitsDays == 0
            ? null
            : DateTime.now().subtract(Duration(days: _hitsDays)),
      );
      if (!mounted || _hitsQuery != query) return;
      setState(() {
        _hits = hits;
        _hitsLoading = false;
        _hitsUnavailable = false;
      });
    } catch (_) {
      if (!mounted) return;
      // الترحيل لسه ما اتطبقش: بنقولها صريح بدل ما نقول "مفيش نتايج".
      setState(() {
        _hits = <MessageSearchHit>[];
        _hitsLoading = false;
        _hitsUnavailable = true;
      });
    }
  }

  Future<void> _openHit(MessageSearchHit hit) async {
    final chats = _chats ?? <ChatSummary>[];
    ChatSummary? chat;
    for (final c in chats) {
      if (c.id == hit.chatId) chat = c;
    }
    // البحث بيدوّر في كل المحادثات، والقايمة بتتحمّل 50 في المرة. نتيجة من
    // محادثة لسه ما اتحمّلتش كانت بتضرب توست «مش في القايمة» — يعني نتيجة
    // ظاهرة ومش قابلة للفتح. بنجيب المحادثة نفسها بدل ما نرفضها.
    if (chat == null) {
      try {
        chat = await widget.repository.loadChat(hit.chatId);
      } catch (_) {
        chat = null;
      }
      if (!mounted) return;
    }
    if (chat == null) {
      _toast('المحادثة دي مش موجودة');
      return;
    }
    await ChatFontLoader.readyForChat();
    if (!mounted) return;
    await Navigator.of(context).push(
      appChatPageRoute<void>(
        // التكبير بقى على مستوى التطبيق كله (AppTextScale في app.dart).
        (_) => BlockSemantics(
          child: ChatScreen(
          repository: widget.repository,
          me: widget.me,
          chat: chat!,
          initialMessageId: hit.messageId,
        )),
      ),
    );
    if (mounted) _load(silent: true);
  }

  /// الرقم اللي لازم نبعتّه لـ`mark_read` عشان المحادثة تتعلّم مقروءة كلها.
  ///
  /// `chat.seq` لوحده مش كفاية: القايمة ممكن تكون اتحمّلت قبل وصول آخر
  /// رسالة، فالسيرفر بيحدّ الرقم بسقف المحادثة ويسيب الرسالة الجديدة
  /// «غير مقروءة» — والزرار يقول «اتعلّمت» والشارة باقية. آخر رسالة غير
  /// مقروءة معروفة من (آخر قراءة + عدد غير المقروء)، فبناخد الأكبر.
  int _readTargetOf(ChatSummary chat) {
    final int fromUnread =
        chat.myLastReadSeq + (chat.unreadCount > 0 ? chat.unreadCount : 0);
    return chat.seq > fromUnread ? chat.seq : fromUnread;
  }

  /// بيسجّل القراءة فعليًا ويرجّع الرقم اللي السيرفر سجّله (٠ = مفيش حاجة
  /// اتسجلت). لو الرقم اللي معانا قديم، بنجيب المحادثة من السيرفر ونحاول
  /// تاني بالرقم الحقيقي بدل ما نقول للمستخدم إنها اتعلّمت وهي ما اتعلّمتش.
  /// تشخيص مؤقت: الكونسول + `client_error_logs`. الـ`debugPrint` بيتشال في
  /// build الـrelease على الويب، فسطر في الكونسول مش دليل ولا وسيلة متابعة.
  void _diag(String message) {
    debugPrint(message);
    // أسطر النجاح بتفضل في الكونسول بس: الجدول بقى للأخطاء (شوف
    // ClientLogPolicy) — ٥٤٠ سطر نجاح كانوا بيدفنوا ٤١٤ خطأ حقيقي.
    final bool isError = message.contains('ERROR') || message.contains('FAIL');
    if (!isError) return;
    final repo = widget.repository;
    if (repo is SupabaseChatRepository) repo.logDiagnostic(message);
  }

  Future<int> _applyRead(ChatSummary chat) async {
    // ١) الطريق الصح: السيرفر بيحدّ لسقف المحادثة بنفسه (patch_155)، فمفيش
    // رقم قديم يتبعت. بيرجّع -1 لو الدالة لسه ما اترحّلتش.
    final int viaRpc = await widget.repository.markChatRead(chat.id);
    // سطر تشخيص: بيروح لـ`client_error_logs` كمان مش للكونسول بس — في
    // release web الـ`debugPrint` بيتشال، فالكونسول بيفضل فاضي.
    _diag('[mark_read] chat=${chat.id} rpc=$viaRpc '
        'listSeq=${chat.seq} myLastRead=${chat.myLastReadSeq} '
        'unread=${chat.unreadCount}');
    if (viaRpc >= 0) return viaRpc;
    // ٢) قاعدة أقدم من الترحيل: الطريقة القديمة بالرقم المحسوب.
    var target = _readTargetOf(chat);
    if (target <= 0) return 0;
    var applied = await widget.repository.markRead(chatId: chat.id, seq: target);
    _diag('[mark_read] fallback target=$target applied=$applied');
    if (applied > 0) return applied;
    final fresh = await widget.repository.loadChat(chat.id);
    if (fresh == null || fresh.seq <= target) return applied;
    applied = await widget.repository.markRead(chatId: chat.id, seq: fresh.seq);
    _diag('[mark_read] retry freshSeq=${fresh.seq} applied=$applied');
    return applied;
  }

  /// بيكمّل صفحات القايمة (٥٠ في الصفحة) عشان «قراءة الكل» تشمل المحادثات
  /// اللي لسه ما اتحمّلتش. فشل تحميل صفحة ما يمنعش تعليم اللي معانا.
  Future<List<ChatSummary>> _withRemainingPages(List<ChatSummary> loaded) async {
    if (!_hasMoreChats) return loaded;
    final List<ChatSummary> out = List<ChatSummary>.of(loaded);
    final Set<String> seen = out.map((ChatSummary c) => c.id).toSet();
    for (var page = 0; page < 40; page++) {
      List<ChatSummary> next;
      try {
        next = await widget.repository
            .loadChats(offset: out.length, limit: _pageSize);
      } catch (_) {
        break;
      }
      var added = 0;
      for (final ChatSummary c in next) {
        if (seen.add(c.id)) {
          out.add(c);
          added++;
        }
      }
      if (added == 0 || next.length < _pageSize) break;
    }
    return out;
  }

  /// «قراءة الكل»: بيمشي على المحادثات اللي فيها غير مقروء ويعلّمها مقروءة.
  Future<void> _markAllRead() async {
    final list = _chats;
    if (list == null) return;
    // نداء دفعة واحد بدل رحلة لكل محادثة (٣٠ محادثة = ٣٠ رحلة بالتسلسل).
    // لو الدالة مش منشورة أو رمت، `bulkMarkRead` بيكمّل واحد واحد زي الأول.
    // القايمة بتيجي صفحة صفحة (٥٠). «قراءة الكل» كانت بتعلّم المحمّل بس،
    // فمحادثة عليها شارة في صفحة لسه ما اتحمّلتش كانت تفضل غير مقروءة،
    // والتوست يقول «مش قادر أعلّم كل حاجة» — وإعادة المحاولة ما بتنفعش،
    // لأن الصفحة دي مش بتتحمّل غير لما المستخدم يسكرول لها.
    final List<ChatSummary> all = await _withRemainingPages(list);
    final List<ChatSummary> unread =
        all.where((ChatSummary c) => _unreadOf(c) > 0).toList();
    final int attempted = unread.length;
    final ChatRepository repo = widget.repository;
    final BatchReceiptsRepository? bulk =
        repo is BatchReceiptsRepository ? repo as BatchReceiptsRepository : null;
    final int done = await bulkMarkRead(
      chatIds: unread.map((ChatSummary c) => c.id).toList(),
      seqs: unread.map((ChatSummary c) => c.seq).toList(),
      bulk: bulk == null
          ? null
          : (List<String> ids, List<int> seqs) =>
              bulk.markReadBatch(chatIds: ids, seqs: seqs),
      single: (String id) =>
          _applyRead(unread.firstWhere((ChatSummary c) => c.id == id)),
    );
    // «قراءة الكل» بتمسح العلامات اليدوية كمان: العلامة إضافة فوق غير
    // المقروء الحقيقي، ولو فضلت الشارة تفضل بعد ما المستخدم قال «علّم
    // الكل مقروء».
    if (_manualUnread.isNotEmpty) {
      final flagged = _manualUnread.toList();
      if (mounted) setState(() => _manualUnread.clear());
      for (final id in flagged) {
        unawaited(ManualUnreadStore.instance.clear(id));
      }
    }
    if (!mounted) return;
    // «مفيش حاجة غير مقروءة» رد على تبويب «غير مقروءة» ولقاه فاضي — مش
    // رسالة عامة. في أي فلتر تاني (المفضلة/المجموعات/الكل) البانر كان
    // بيقعد فوق الصفوف ويقول للمستخدم حاجة مالهاش معنى وهو شايف قايمة
    // مليانة. لو مفيش حاجة اتعلّمت، وفي فلتر مش بتاع «غير مقروءة»: سكوت.
    await _load(silent: true);
    if (!mounted) return;
    // بنقرا النتيجة من القايمة بعد التحديث، مش من عدد النداءات: لو فيه
    // محادثة لسه عليها شارة يبقى العملية ما تمّتش، ومش صح نقول «اتعلّمت».
    final stillUnread = (_chats ?? const <ChatSummary>[])
        .where((c) => _unreadOf(c) > 0)
        .length;
    _diag('[mark_read] markAll done=$done stillUnread=$stillUnread');
    // النجاح لازم يعني إن كل اللي كان غير مقروء اتعلّم — مش اللي في
    // الصفحة الأولى بس (اللي فشل في صفحة تانية مايتقالش عليه «اتعلّمت»).
    // اللي فاضل = اللي فشل في الدفعة، أو اللي لسه عليه شارة بعد التحديث
    // (أكبر الاتنين). «done >= attempted» معناه الدفعة نجحت كلها.
    final int left = done >= attempted ? stillUnread : attempted - done;
    if (done > 0 && left == 0) {
      _toast('اتعلّمت مقروءة');
    } else if (done > 0) {
      // جزء نجح وجزء لأ: بنقول الأرقام. «مش قادر جرّب تاني» بعد ما علّم
      // نصهم مش معلومة مفيدة.
      _toast('اتعلّم ${Ar.number(done)} من ${Ar.number(attempted)} محادثة — '
          'الباقي جرّب تاني');
    } else if (attempted > 0) {
      // حاولنا ومفيش ولا واحدة اتسجلت: ما نكدبش.
      _toast('مش قادر أعلّم كل حاجة مقروءة — جرّب تاني');
    } else if (_listFilter == ChatListFilter.unread) {
      _toast('مفيش حاجة غير مقروءة');
    }
  }

  /// قائمة صف المحادثة (ك-١): ٨ بنود، من غير خطوط فاصلة ومن غير تلوين
  /// أحمر — كلهم بنفس لون النص زي واتساب، والسهم بس على اللي له قائمة
  /// فرعية (كتم الإشعارات، إضافة إلى القائمة).
  ///
  /// بتفتح عند مكان المؤشر (كليك يمين على الصف) أو تحت زر ⋮ في شريط
  /// التحديد. آخر بند بيتغيّر حسب نوع الصف: جروب ← الخروج من المجموعة،
  /// فردية ← حظر جهة الاتصال.
  Future<void> _showChatActions(ChatSummary chat, {Rect? anchor}) async {
    // المفضلة والقوائم محلية وبتتحمّل مرة واحدة: لو القائمة فتحت قبل ما
    // التحميل يخلص، البند بيقول «إضافة» على حاجة متضافة فعلًا.
    await ChatFavouritesStore.instance.load();
    await ChatCustomListsStore.instance.load();
    if (!mounted) return;
    final ChatFlags flags = _flags[chat.id] ?? const ChatFlags();
    final int unread = _unreadOf(chat);
    final Rect rect = anchor ?? _overflowRect();

    final String? chosen = await showAppMenu<String>(
      context: context,
      anchor: rect,
      color: context.p.surface,
      elevation: Elevations.menu,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.r8),
      ),
      semanticLabel: 'خيارات المحادثة',
      items: <PopupMenuEntry<String>>[
        _rowMenuItem(
          'archive',
          flags.archived ? 'إلغاء الأرشفة' : 'أرشفة الدردشة',
        ),
        _rowMenuItem('mute', 'كتم الإشعارات', submenu: true),
        _rowMenuItem(
          'pin',
          flags.pinned ? 'إلغاء تثبيت الدردشة' : 'تثبيت الدردشة',
        ),
        _rowMenuItem(
          'read',
          unread > 0 ? 'تمييز كمقروءة' : 'تمييز كغير مقروءة',
        ),
        _rowMenuItem(
          'favourite',
          ChatFavouritesStore.instance.contains(chat.id)
              ? 'إزالة من المفضلة'
              : 'إضافة إلى المفضلة',
        ),
        _rowMenuItem('list', 'إضافة إلى القائمة', submenu: true),
        _rowMenuItem('clear', 'مسح الدردشة'),
        _rowMenuItem(
          chat.isGroup ? 'leave' : 'block',
          chat.isGroup ? 'الخروج من المجموعة' : 'حظر جهة الاتصال',
        ),
      ],
    );
    if (chosen == null || !mounted) return;
    switch (chosen) {
      case 'archive':
        await _setArchived(chat, !flags.archived);
      case 'mute':
        await _openRowMuteMenu(chat, rect, flags);
      case 'pin':
        await _pinChat(chat, !flags.pinned);
      case 'read':
        if (unread > 0) {
          await _markChatRead(chat);
        } else {
          await _markChatUnread(chat);
        }
      case 'favourite':
        await ChatFavouritesStore.instance.toggle(chat.id);
        if (!mounted) return;
        setState(() {});
        _toast(ChatFavouritesStore.instance.contains(chat.id)
            ? 'اتضافت للمفضلة'
            : 'اتشالت من المفضلة');
      case 'list':
        await _openRowAddToListMenu(chat, rect);
      case 'clear':
        await _clearChat(chat);
      case 'leave':
        await _leaveChat(chat);
      case 'block':
        await _blockContactFromRow(chat);
    }
  }

  /// بند في قائمة الصف: نص بس، بارتفاع ٤٠، وبسهم على اللي له قائمة فرعية.
  PopupMenuItem<String> _rowMenuItem(
    String value,
    String label, {
    bool submenu = false,
  }) =>
      PopupMenuItem<String>(
        value: value,
        height: 40, // design-lint: ok (ارتفاع بند قائمة واتساب)
        padding: const EdgeInsets.symmetric(horizontal: Space.u16),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (submenu)
              Icon(
                Icons.chevron_left_rounded,
                size: Sizes.iconSm,
                color: context.colors.textSecondary,
              ),
          ],
        ),
      );

  /// قائمة فرعية بتفتح عند نفس مكان القائمة الأصلية.
  Future<String?> _openRowSubmenu(
    String semanticLabel,
    Rect anchor,
    List<PopupMenuEntry<String>> items,
  ) {
    return showAppMenu<String>(
      context: context,
      anchor: anchor,
      color: context.p.surface,
      elevation: Elevations.menu,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.r8),
      ),
      semanticLabel: semanticLabel,
      items: items,
    );
  }

  /// «كتم الإشعارات ▸» من قائمة الصف.
  Future<void> _openRowMuteMenu(
    ChatSummary chat,
    Rect anchor,
    ChatFlags flags,
  ) async {
    final String? chosen = await _openRowSubmenu(
      'كتم الإشعارات',
      anchor,
      <PopupMenuEntry<String>>[
        if (!flags.muted) ...<PopupMenuEntry<String>>[
          _rowMenuItem('mute8', '٨ ساعات'),
          _rowMenuItem('mute7', 'أسبوع'),
          _rowMenuItem('muteForever', 'دائمًا'),
        ] else
          _rowMenuItem('unmute', 'إلغاء الكتم'),
      ],
    );
    if (chosen == null || !mounted) return;
    switch (chosen) {
      case 'mute8':
        await _muteChat(chat, const Duration(hours: 8)); // design-lint: ok (مدة كتم)
      case 'mute7':
        await _muteChat(chat, const Duration(days: 7)); // design-lint: ok (مدة كتم)
      case 'muteForever':
        await _muteChat(chat, null, forever: true);
      case 'unmute':
        await _muteChat(chat, null);
    }
  }

  /// «إضافة إلى القائمة ▸» من قائمة الصف.
  Future<void> _openRowAddToListMenu(ChatSummary chat, Rect anchor) async {
    final ChatCustomListsStore store = ChatCustomListsStore.instance;
    final List<ChatCustomList> lists = store.lists.value;
    final String? chosen = await _openRowSubmenu(
      'إضافة إلى القائمة',
      anchor,
      <PopupMenuEntry<String>>[
        for (final ChatCustomList list in lists)
          PopupMenuItem<String>(
            value: 'list:' + list.id,
            height: 40, // design-lint: ok (ارتفاع بند قائمة واتساب)
            padding:
                const EdgeInsets.symmetric(horizontal: Space.u16),
            child: Row(
              children: <Widget>[
                Icon(
                  list.contains(chat.id)
                      ? Icons.check_rounded
                      : Icons.playlist_add_rounded,
                  size: Sizes.iconSm,
                  color: context.colors.textSecondary,
                ),
                const SizedBox(width: Space.u12),
                Expanded(
                  child: Text(
                    list.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (lists.isNotEmpty) const PopupMenuDivider(height: 1),
        _rowMenuItem('new', 'قائمة جديدة'),
      ],
    );
    if (chosen == null || !mounted) return;
    if (chosen == 'new') {
      await _createCustomList(withChatId: chat.id);
      return;
    }
    if (!chosen.startsWith('list:')) return;
    final String listId = chosen.substring('list:'.length);
    final ChatCustomList? list = store.byId(listId);
    if (list == null) return;
    final bool member = list.contains(chat.id);
    await store.setMember(listId, chat.id, !member);
    if (!mounted) return;
    _toast(member ? 'اتشالت من «' + list.name + '»' : 'اتضافت لـ«' + list.name + '»');
  }

  /// «حظر جهة الاتصال» من قائمة الصف — نفس نداء شاشة المحادثة بعد تأكيد.
  Future<void> _blockContactFromRow(ChatSummary chat) async {
    final String? other = chat.otherUid(widget.me.id);
    if (other == null) return;
    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('حظر ' + chat.titleFor(widget.me.id) + '؟'),
        content: const Text('مش هتقدر تبعت له رسايل، ومحادثته هتختفي من القايمة.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: context.colors.danger),
            child: const Text('حظر'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await widget.repository.blockUser(other);
      if (!mounted) return;
      setState(() => _blocked = <String>{..._blocked, other});
      _toast('اتحظر — المحادثة اتشالت من القايمة');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// «قائمة جديدة»: الاسم، بعدين اختيار المحادثات اللي جواها.
  Future<void> _createCustomList({String? withChatId}) async {
    final String? name = await _askListName();
    if (name == null || !mounted) return;
    if (withChatId != null) {
      final ChatCustomList? created =
          await ChatCustomListsStore.instance.createWithChat(name, withChatId);
      if (!mounted) return;
      if (created != null) {
        setState(() {
          _customListId = created.id;
          _listFilter = ChatListFilter.all;
          _showArchived = false;
        });
        _toast('اتعملت «' + created.name + '» وضفت لها المحادثة');
      }
      return;
    }
    final Set<String>? picked = await _pickChatsForList(name);
    if (picked == null || !mounted) return;
    final ChatCustomList? created =
        await ChatCustomListsStore.instance.create(name, chatIds: picked);
    if (created == null || !mounted) return;
    setState(() {
      _customListId = created.id;
      _listFilter = ChatListFilter.all;
      _showArchived = false;
    });
    _toast('اتعملت «' + created.name + '»');
  }

  /// حوار اسم القائمة.
  ///
  /// من غير `TextEditingController`: الحوار بيقفل بحركة، والـcontroller كان
  /// بيتشال والحوار لسه بيرسم، فالـTextField بيتعاد بناؤه على controller
  /// متشال (انهيار «used after being disposed»). النص بيتجمع في متغير.
  Future<String?> _askListName() async {
    String typed = '';
    final String? name = await showAppDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('قائمة جديدة'),
        content: TextField(
          autofocus: true,
          maxLength: ChatCustomListsStore.maxNameLength,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(hintText: 'اسم القائمة'),
          onChanged: (String text) => typed = text,
          onSubmitted: (String text) => Navigator.of(dialogContext).pop(text),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(typed),
            child: const Text('التالي'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return null;
    return name;
  }

  /// اختيار محادثات القائمة: شيت بمربعات اختيار و«تم».
  Future<Set<String>?> _pickChatsForList(String listName) {
    final List<ChatSummary> chats = (_chats ?? const <ChatSummary>[])
        .where((ChatSummary c) => !SavedChat.isSaved(c, widget.me.id))
        .toList();
    final Set<String> picked = <String>{};
    return showAppSheet<Set<String>>(
      context: context,
      scrollBody: false,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (
            BuildContext context,
            void Function(void Function()) setSheet,
          ) {
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      Space.u16,
                      Space.u16,
                      Space.u16,
                      Space.u8,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '«' + listName + '» — اختار المحادثات',
                        style: context.texts.titleMedium,
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: <Widget>[
                        for (final ChatSummary chat in chats)
                          CheckboxListTile(
                            value: picked.contains(chat.id),
                            title: Text(
                              chat.titleFor(widget.me.id),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onChanged: (bool? on) {
                              setSheet(() {
                                if (on == true) {
                                  picked.add(chat.id);
                                } else {
                                  picked.remove(chat.id);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(Space.u16),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: TextButton(
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(),
                            child: const Text('إلغاء'),
                          ),
                        ),
                        const SizedBox(width: Space.u12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(picked),
                            child: Text('تم (' + Ar.number(picked.length) + ')'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// «تحديد كمقروء» من القايمة: بنعلّم آخر رقم كمقروء وبنشيل الشارة
  /// في مكانها، من غير إعادة تحميل القايمة كلها.
  Future<void> _markChatRead(ChatSummary chat) async {
    final target = _readTargetOf(chat);
    if (target <= 0) return;
    try {
      final applied = await _applyRead(chat);
      if (!mounted) return;
      if (applied <= 0) {
        // السيرفر ما سجّلش حاجة: ما بنشيلش الشارة محليًا كأنها نجحت.
        _toast('مش قادر أعلّمها مقروءة — جرّب تاني');
        return;
      }
      _replaceChat(
        chat.id,
        (c) => c.copyWith(unreadCount: 0, myLastReadSeq: applied),
      );
      _toast('اتعلّمت مقروءة');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// [forever] = كتم دائم: بنكتب تاريخ بعيد جدًا في نفس العمود، والسيرفر
  /// بيفهمه على إنه مكتوم (مفيش عمود جديد ومفيش تغيير في الداتابيز).
  /// «تحديد كغير مقروء»: الشارة بترجع عشان المحادثة تفضل في دماغك.
  Future<void> _markChatUnread(ChatSummary chat) async {
    if (chat.seq <= 0) return;
    // محلي بالكامل: تنزيل last_read_seq على السيرفر كان بيرجّع علامة
    // «تمت القراءة» عند الطرف التاني.
    setState(() => _manualUnread = <String>{..._manualUnread, chat.id});
    await ManualUnreadStore.instance.mark(chat.id);
    if (mounted) _toast('اتعلّمت كغير مقروءة');
  }

  Future<void> _muteChat(ChatSummary chat, Duration? period,
      {bool forever = false, bool quiet = false}) async {
    final until =
        forever ? _foreverUntil : (period == null ? null : DateTime.now().add(period));
    final previous = _flags[chat.id];
    try {
      // الشكل بيتغير في السطر فورًا، والسيرفر بيثبّت بعدها.
      setState(() {
        _flags = <String, ChatFlags>{
          ..._flags,
          chat.id: ChatFlags(
            mutedUntil: until,
            pinnedAt: previous?.pinnedAt,
            wallpaper: previous?.wallpaper,
            // الأرشفة بتفضل زي ما هي: بناء ChatFlags من غير الحقل ده كان
            // بيلغيها محليًا، فمحادثة مؤرشفة كانت ترجع للقايمة أول ما تكتمها.
            archivedAt: previous?.archivedAt,
          ),
        };
      });
      await widget.repository.setChatMute(chat.id, until);
      // خدمة الإشعارات بتتحدّث جوه `setChatMute` نفسها (كل مسارات الكتم)،
      // فمش بنستبدل القايمة هنا برايات القايمة: الرايات دي ممكن تكون قديمة
      // لمحادثة اتكتمت من جوه الشات، والاستبدال كان بيفكّ كتمها محليًا.
      if (!mounted || quiet) return;
      _toast(until == null
          ? 'اتشال الكتم'
          : (forever ? 'اتكتمت دائماً' : 'اتكتمت'));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final restored = <String, ChatFlags>{..._flags};
        if (previous != null) {
          restored[chat.id] = previous;
        } else {
          restored.remove(chat.id);
        }
        _flags = restored;
      });
      _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _pinChat(ChatSummary chat, bool pinned) async {
    final previous = _flags[chat.id];
    try {
      setState(() {
        _flags = <String, ChatFlags>{
          ..._flags,
          chat.id: ChatFlags(
            mutedUntil: previous?.mutedUntil,
            pinnedAt: pinned ? DateTime.now() : null,
            wallpaper: previous?.wallpaper,
            // نفس سبب الكتم: التثبيت ما يلغيش الأرشفة.
            archivedAt: previous?.archivedAt,
          ),
        };
        final list = _chats;
        if (list != null) _sortChats(list);
      });
      await widget.repository.setChatPin(chat.id, pinned);
      if (mounted) _toast(pinned ? 'اتثبتت' : 'اتشال التثبيت');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final restored = <String, ChatFlags>{..._flags};
        if (previous != null) {
          restored[chat.id] = previous;
        } else {
          restored.remove(chat.id);
        }
        _flags = restored;
        final list = _chats;
        if (list != null) _sortChats(list);
      });
      _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _leaveChat(ChatSummary chat) async {
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تخرج من المجموعة؟'),
        content: const Text('مش هتوصلك رسايلها تاني، وتقدر ترجع لو حد ضافك.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'خروج',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.repository.leaveChat(chat.id);
      if (!mounted) return;
      setState(() => _chats?.removeWhere((c) => c.id == chat.id));
      _toast('خرجت من المجموعة');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _clearChat(ChatSummary chat) async {
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تمسح المحادثة؟'),
        content: const Text(
            'الرسايل هتختفي من عندك انت بس. الطرف التاني هيفضل شايفها.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'امسح',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.repository.clearChat(chat.id);
      // السيرفر مش بيغيّر رقم المحادثة بالمسح، فبنعلّم آخر رقم كمقروء
      // عشان الشارة تختفي.
      if (chat.seq > 0) {
        try {
          await widget.repository.markRead(chatId: chat.id, seq: chat.seq);
        } catch (_) {
          // الشارة هتختفي مع أول فتحة للشات.
        }
      }
      if (!mounted) return;
      // الكاش المحلي ما يفضلش فيه النص الممسوح: الفتحة اللي بعدها من غير
      // نت (أو تطبيق اتقفل قبل تحميل القايمة) كانت بتعرضه من الكاش.
      unawaited(_forgetClearedPreview(chat));
      _toast('اتمسحت');
      await _load(silent: true);
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// مسح المحادثة من القايمة: الكاش المحلي يتفضّى في نفس اللحظة.
  ///
  /// `chat_list` هو مصدر المعاينة، والكاش نسخة منه بتتعرض قبل الرد (وعند
  /// انقطاع النت). من غير التفضية دي، المسح بيوصل السيرفر والقايمة بتتحدّث
  /// — لكن الكاش بيفضل شايل النص القديم، فأول فتحة من غير رد (أو تطبيق
  /// اتقفل قبل التحميل) بتعرض رسالة المستخدم مسحها.
  Future<void> _forgetClearedPreview(ChatSummary chat) async {
    try {
      await ChatListCache.instance.clearPreview(widget.me.id, chat.id);
    } catch (_) {
      // الكاش رفاهية
    }
    try {
      if (chat.seq > 0) {
        await LocalMessageStore().saveClearedSeq(chat.id, chat.seq);
      }
    } catch (_) {
      // مش حرج
    }
  }

  /// أرشفة/رجوع. المؤرشفة بتختفي من القايمة الرئيسية وبتظهر في شاشة
  /// الأرشيف، والرسايل بتوصل عادي — الأرشفة تنظيم مش كتم.
  Future<void> _setArchived(ChatSummary chat, bool archived,
      {bool quiet = false}) async {
    final previous = _flags[chat.id];
    try {
      setState(() {
        _flags = <String, ChatFlags>{
          ..._flags,
          chat.id: ChatFlags(
            mutedUntil: previous?.mutedUntil,
            pinnedAt: previous?.pinnedAt,
            wallpaper: previous?.wallpaper,
            archivedAt: archived ? DateTime.now() : null,
          ),
        };
      });
      await widget.repository.setChatArchived(chat.id, archived);
      if (!mounted || quiet) return;
      _toast(archived ? 'اتأرشفت' : 'رجعت للقايمة');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final restored = <String, ChatFlags>{..._flags};
        if (previous != null) {
          restored[chat.id] = previous;
        } else {
          restored.remove(chat.id);
        }
        _flags = restored;
      });
      _toast(AuthService.arabicError(e));
    }
  }

  /// عدد المحادثات المؤرشفة — بيظهر زرار الأرشيف في الهيدر بس لو فيه.
  int get _archivedCount =>
      _flags.values.where((f) => f.archived).length;

  /// بيستبدل صف في القايمة بالنسخة المعدّلة منه.
  void _replaceChat(String id, ChatSummary Function(ChatSummary) update) {
    final list = _chats;
    if (list == null) return;
    final index = list.indexWhere((c) => c.id == id);
    if (index == -1) return;
    setState(() => list[index] = update(list[index]));
  }

  /// القايمة بعد الفلترة. البحث محلي لأن القايمة كلها في الذاكرة أصلاً.
  ///
  /// المحادثة ظاهرة في القايمة اللي على الشاشة دلوقتي؟
  ///
  /// الأرشيف شاشة لوحده، والمقفولة مخفية لحد ما تفتح، والمحظور بيغطّي
  /// محادثاته. العدّادات على الشرائح لازم تمشي على نفس القاعدة دي، وإلا
  /// الشريحة بتقول «٣» والقايمة فيها ١.
  bool _visibleInList(ChatSummary c) {
    final bool archived = _flags[c.id]?.archived ?? false;
    if (archived != _showArchived) return false;
    if (!_showLocked && ChatLockStore.instance.contains(c.id)) return false;
    // **المحادثة المحظورة بتفضل في القايمة** زي واتساب: البانر والكتابة
    // المقفولة فوقها بيقولوا إنها محظورة، والقايمة ما بتنطّش. الفلترة كانت
    // بتخفي الصف بعد الحظر وتعيده بعد فك الحظر — وده كان بيخلي المستخدم
    // يشوف القايمة بتتغيّر لوحدها.
    return true;
  }

  /// تجميعة البحث العام: البحث بيدوّر في **كل** المحادثات، مش في القايمة
  /// المفلترة. كان بيستخدم `_filtered`، فالبحث وأنت على شريحة «غير مقروءة»
  /// بيرجّع ٢ من ٩، والمحادثة المؤرشفة مكانتش بتتلاقى بالاسم خالص.
  ///
  /// المقفولة والمحظورة لسه مستبعدة: دي حجب، مش فلتر عرض.
  /// المحادثات اللي داخلة في نتايج البحث.
  ///
  /// **الفلترة بالنص كانت ناقصة:** الدالة كانت بتشيل المحادثات المقفولة
  /// والمحظوظة وبس، ومابتلمسش كلمة البحث خالص — فكتابة أي حاجة كانت
  /// بترجّع **كل** المحادثات، والحالة الفاضية («مفيش نتايج») عمرها ما كانت
  /// بتظهر.
  ///
  /// المطابقة بنفس دالة القايمة العادية: `ArText.matches` على
  /// `titleFor(me)` وآخر رسالة. **مش `c.title` الخام** — في المحادثة
  /// الفردية العنوان فاضي والاسم بييجي من الطرف التاني، فالفلترة على
  /// `title` كانت بترجّع صفر لكل بحث.
  List<ChatSummary> _searchPool(List<ChatSummary> chats, String query) {
    final String q = query.trim();
    return chats.where((ChatSummary c) {
      if (!_showLocked && ChatLockStore.instance.contains(c.id)) return false;
      if (q.isEmpty) return true;
      return ArText.matches(c.titleFor(widget.me.id), q) ||
          ArText.matches(c.lastMessageText, q);
    }).toList();
  }

  List<ChatSummary> _filtered(List<ChatSummary> chats) {
    final visible = chats.where(_visibleInList).toList()
      ..removeWhere((ChatSummary c) {
        switch (_listFilter) {
          case ChatListFilter.all:
            return false;
          case ChatListFilter.unread:
            return _unreadOf(c) <= 0;
          case ChatListFilter.favourites:
            return !ChatFavouritesStore.instance.contains(c.id);
          case ChatListFilter.groups:
            // «الرسائل المحفوظة» جروب بعضو واحد (أنا)، فكانت بتعدّي الفلتر
            // وتظهر كأنها مجموعة. مش مجموعة للمستخدم.
            return !c.isGroup || SavedChat.isSaved(c, widget.me.id);
        }
      });

    // القائمة المخصصة: القايمة بتعرض المحادثات اللي جواها بس.
    final String? customListId = _customListId;
    if (customListId != null) {
      final ChatCustomList? list =
          ChatCustomListsStore.instance.byId(customListId);
      final Set<String> members =
          list == null ? const <String>{} : list.chatIds.toSet();
      visible.removeWhere((ChatSummary c) => !members.contains(c.id));
    }

    // المطابقة على النص المطبَّع (نفس تطبيع البحث في الرسايل): «احمد» بيلاقي
    // «أحمد»، و«2024» بيلاقي «٢٠٢٤». قبل كده كانت `toLowerCase().contains`
    // خام، فأي شكل حرف مختلف كان بيخفي المحادثة من النتايج.
    final q = _searchText.value.trim();
    if (!_searching || q.isEmpty) return visible;
    return visible.where((c) {
      return ArText.matches(c.titleFor(widget.me.id), q) ||
          ArText.matches(c.lastMessageText, q);
    }).toList();
  }

  /// القفل اتفتح: لو فيه محادثة مستنية من إشعار، بنفتحها دلوقتي.
  void _onLockChanged() {
    if (AppLockService.instance.isLocked) return;
    NotificationService.instance.retryNativeActions();
    final pending = _lockedPendingChat;
    if (pending != null) {
      _lockedPendingChat = null;
      unawaited(_openFromPush(pending));
    }
    final shared = _lockedPendingIntent;
    if (shared != null) {
      _lockedPendingIntent = null;
      unawaited(_handleIncoming(shared));
    }
  }

  /// انضمام لمجموعة من كود دعوة (patch_142). الشيت والحوار والفتح كلهم
  /// في [joinGroupByInvite]، وهنا بس بنحدّث القايمة بعد ما ينضم.
  Future<void> _joinFromInvite(String code) async {
    if (!mounted) return;
    final bool joined;
    try {
      joined = await joinGroupByInvite(
        context,
        repository: widget.repository,
        me: widget.me,
        code: code,
      );
    } finally {
      // الرابط بيتنضف بعد الحوار (انضم أو لأ): الكود اللي بيفضل في العنوان
      // بيسأل تاني مع كل فتح للتطبيق — واتساب بيسأل مرة واحدة.
      web_links.WebLinks.instance.consumeInvite();
    }
    if (joined && mounted) await _load(silent: true);
  }

  /// حاجة جاية من بره التطبيق: لينك محادثة، أو مشاركة من تطبيق تاني.
  Future<void> _handleIncoming(IncomingIntent intent) async {
    if (!mounted) return;
    if (AppLockService.instance.isLocked) {
      _lockedPendingIntent = intent;
      return;
    }
    if (intent.error == 'too_large') {
      _toast('الملف كبير أوي — الحد ١٥٠ ميجا');
      return;
    }
    if (intent.error == 'copy_failed') {
      _toast('مش قادر أقرا الملف اللي جاي من التطبيق التاني');
      return;
    }
    // حزمة ملصقات: من تطبيق تاني بيبعت عرض «أضف الحزمة»، أو ملف
    // `.wastickers` اتشارك مع Kokly. الاتنين بيوصلوا لنفس شاشة الاستيراد،
    // ومش بيعدّوا على اختيار محادثة — الحزمة مش رسالة.
    if (intent.kind == IncomingIntent.stickerPackKind || intent.isWastickers) {
      final path = intent.path;
      if (path == null || path.isEmpty) {
        _toast('الحزمة مش مرفقة — اختار ملف .wastickers بنفسك من شيت الملصقات');
        return;
      }
      final added = await importWastickersFile(context, File(path));
      if (added && mounted) await _load(silent: true);
      return;
    }
    // دعوة مجموعة: `messenger://join/<code>` أو رابط ويب `#/join/<code>`.
    final String? inviteCode = intent.inviteCode;
    if (inviteCode != null && inviteCode.isNotEmpty) {
      await _joinFromInvite(inviteCode);
      return;
    }
    if (intent.kind == IncomingIntent.linkKind) {
      final chatId = intent.chatId;
      if (chatId == null || chatId.isEmpty) {
        _toast('اللينك ده مش لينك محادثة');
        return;
      }
      await _openChatLink(chatId);
      return;
    }
    // القايمة ممكن تكون لسه بتتحمّل (التطبيق اتفتح من المشاركة نفسها):
    // بنستناها شوية بدل ما نضيّع اللي المستخدم شاركه.
    var chats = _chats;
    for (var attempt = 0;
        attempt < 20 && (chats == null || chats.isEmpty);
        attempt++) {
      await Future<void>.delayed(
          const Duration(milliseconds: 250)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
      if (!mounted) return;
      chats = _chats;
    }
    if (chats == null || chats.isEmpty) {
      _toast('مش لاقي محادثات — افتح التطبيق وجرّب تاني');
      return;
    }
    // القايمة كلها مش المفلترة: بحث المستخدم في القايمة مش المفروض يخبّي
    // محادثات من شيت المشاركة.
    final chat = await showShareTargetPicker(
      context,
      chats: chats,
      meId: widget.me.id,
    );
    if (chat == null || !mounted) return;
    final media = intent.asPickedMediaList();
    if (media.isEmpty && intent.text == null) {
      _toast('مفيش حاجة تتبعت من المشاركة دي');
      return;
    }
    if (intent.partial) {
      _toast('بعض الملفات كانت كبيرة أوي واتخطّت');
    }
    await ChatFontLoader.readyForChat();
    if (!mounted) return;
    await Navigator.of(context).push(
      appChatPageRoute<void>(
        (_) => BlockSemantics(
          child: ChatScreen(
          repository: widget.repository,
          me: widget.me,
          chat: chat,
          initialText: intent.text,
          initialShares: media,
        )),
      ),
    );
    if (mounted) _load(silent: true);
  }

  /// فتح محادثة من لينك. لو مش موجودة أو المستخدم مش عضو فيها، بنقول له
  /// بدل ما اللينك يبان كأنه مش شغال.
  Future<void> _openChatLink(String chatId) async {
    final chats = _chats;
    if (chats != null) {
      for (final chat in chats) {
        if (chat.id == chatId) {
          if (!mounted) return;
          await _open(chat);
          return;
        }
      }
    }
    ChatSummary? chat;
    try {
      chat = await widget.repository.loadChat(chatId);
    } catch (_) {
      chat = null;
    }
    if (!mounted) return;
    if (chat == null) {
      _toast('المحادثة دي مش موجودة أو مش من محادثاتك');
      return;
    }
    await _open(chat);
  }

  Future<bool> _openNativeChat(String chatId) async {
    if (!mounted || AppLockService.instance.isLocked) return false;
    if (NotificationService.instance.activeChatId == chatId) return true;
    final chat = await widget.repository.loadChat(chatId);
    if (chat == null || !mounted || AppLockService.instance.isLocked) return false;
    if (NotificationService.instance.activeChatId == chatId) return true;
    unawaited(_pushChat(chat));
    return true;
  }

  /// فتح محادثة جاية من إشعار. لو القايمة لسه ما اتحمّلتش، بنحمّلها الأول.
  ///
  /// [fromNotification] بيفرّق بين دوسة على إشعار ولينك محادثة على الويب:
  /// الطبقة الرابعة في شاشة التشخيص بتحكي عن الدوسة على الإشعار بس، فلينك
  /// مايسجّلش فيها دليل نجاح ولا فشل.
  Future<void> _openFromPush(
    String chatId, {
    bool fromNotification = true,
  }) async {
    final bool? reached = await _openChatFromPush(chatId);
    // null = الفتح اتأجّل (التطبيق مقفول) — مش فشل ومش نجاح.
    if (reached == null || !fromNotification) return;
    await PushHealthLedger.instance.recordOpen(reached: reached);
  }

  /// نفس الفتح، بس بيرجّع وصلت ولا لأ. `null` = اتأجّل لحد ما القفل يتفتح.
  Future<bool?> _openChatFromPush(String chatId) async {
    // والتطبيق مقفول: بنأجّل الفتح لحد ما المستخدم يفتح القفل. الفتح
    // هنا معناه تعليم الرسايل مقروءة، وده مش صح قبل ما يشوفها.
    if (AppLockService.instance.isLocked) {
      _lockedPendingChat = chatId;
      return null;
    }
    final chats = _chats;
    // المحادثة غالبًا موجودة في اللي معانا — بنفتحها على طول.
    if (chats != null) {
      for (final chat in chats) {
        if (chat.id == chatId) {
          if (!mounted) return false;
          await _open(chat);
          return true;
        }
      }
    }
    // مش في القايمة: يا إما لسه ما اتحمّلتش، يا إما هي محادثة قديمة
    // برّه الصفحات المحمّلة. بنسأل عنها بالـ id بدل ما ندوس الإشعار
    // وميحصلش حاجة.
    ChatSummary? chat;
    try {
      chat = await widget.repository.loadChat(chatId);
    } catch (_) {
      return false;
    }
    if (chat == null) return false; // اتشالت أو مش عضو فيها
    if (!mounted) return false;
    await _open(chat);
    return true;
  }

  /// تفعيل كود دعوة من القايمة الفاضية (التطبيق invite-only).
  Future<void> _enterInviteCode() async {
    final ok = await showInviteCodeDialog(context, widget.repository);
    if (!mounted || !ok) return;
    await _load(silent: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتفعّل — تقدر تبدأ محادثات دلوقتي')),
    );
  }

  /// القايمة من الكاش المحفوظ على الجهاز.
  ///
  /// ليه: الإقلاع كان بيقف على هيكل تحميل لحد ما أول استعلام يرجع،
  /// والاستعلام الواحد بياخد ثانيتين وأكتر على شبكة بطيئة. بالكاش
  /// الشاشة بتفتح على محادثات المستخدم فورًا، والبيانات الحقيقية بتحل
  /// مكانها أول ما توصل.
  /// القايمة اترسمت مرة من الكاش المحفوظ؟
  ///
  /// بعد كده التدرّج بيتقفل: الصفوف اللي جاية من الكاش تظهر فورًا، لأن
  /// اللي فاتح التطبيق مستني محادثاته مش مستني حركة.
  bool _primedFromCacheOnce = false;

  /// تشخيص مؤقت: الصفوف الحالية جاية من الكاش ولا من الشبكة؟
  bool _rowsFromCache = false;

  Future<void> _primeFromCache() async {
    try {
      final cached = await ChatListCache.instance.load(widget.me.id);
      if (!mounted || cached.isEmpty || _chats != null) return;
      _primedFromCacheOnce = true;
      setState(() {
        _chats = cached;
        _rowsFromCache = true;
        _sortChats(cached);
        _loading = false;
      });
      unawaited(PerfLog.mark('boot_list_cached'));
      unawaited(_syncLocalPreviews(cached));
    } catch (_) {
      // الكاش رفاهية: فشله مش بيمنع التحميل من السيرفر
    }
  }

  /// بيجيب حالة «اتوصلت» لصفوف القايمة بعد أول رسم ويدمجها.
  ///
  /// أي فشل أو تحميل جديد في النص → بنسيب القايمة اللي على الشاشة زي ما
  /// هي. العلامة تفضل ✓ عادية، مفيش رسالة خطأ.
  Future<void> _applyDeliveredSeqs(int generation) async {
    final List<ChatSummary>? current = _chats;
    if (current == null || current.isEmpty) return;
    final List<ChatSummary> filled =
        await widget.repository.fillDeliveredSeqs(current);
    if (!mounted || generation != _fullLoadGeneration) return;
    if (identical(filled, current)) return;
    setState(() {
      _chats = filled;
      _sortChats(filled);
    });
  }

  Future<void> _load({bool silent = false}) async {
    // نداء صامت والتحميل لسه شغال = نفس الاستعلام مرتين على السيرفر.
    // بنستنى الشغال بدل ما نبلع الطلب: إعادة الاتصال بتوصل في نص تحميل
    // كتير، وكانت بتضيع.
    if (silent && _fullLoadInFlight) {
      _fullLoadQueued = true;
      return;
    }
    final generation = ++_fullLoadGeneration;
    _fullLoadInFlight = true;
    // النداء اللي بدأ ده بيلبّي أي طلب مستني: لو سيبنا العلم شغال،
    // finally بتاع النداء ده هيعمل نداء تاني بعد ما الطلب اتنفّذ خلاص
    // — نداءين على السيرفر لإعادة اتصال واحدة.
    _fullLoadQueued = false;
    if (!silent && mounted) setState(() => _loading = true);
    try {
      // عند إعادة المزامنة نحافظ على عدد الصفحات المفتوحة.
      final loaded = _chats?.length ?? 0;
      final want = loaded > _pageSize ? loaded : _pageSize;
      // القايمة والرايات بيتمّوا مع بعض: الاتنين مستقلين، وواحد ورا
      // التاني كان بيضيف رحلة شبكة كاملة (≈ نصف زمن فتح القايمة).
      // نداء واحد بدل اتنين: `boot_snapshot()` بترجّع القايمة والرايات مع
      // بعض (patch_169). كل نداء PostgREST بيكلف ~٣٠٠–٤٠٠ مللي ثابتة،
      // فالأولى إننا نوفر رحلة كاملة عند الفتح.
      //
      // أي فشل (الدالة مش مطبقة، شكل رد غير متوقع، شبكة) بيرجع للمسار
      // القديم بنفس النداءين — البوابة مش بتاخد الشاشة معاها.
      BootSnapshot? snapshot;
      bool snapshotTimedOut = false;
      try {
        // سقف انتظار: النداء ده هو اللي بيقفل `boot_list`. معلّق من غير
        // سقف = الشاشة تفضل على مؤشر التحميل.
        snapshot = await widget.repository
            .bootSnapshot()
            .timeout(Timeouts.bootSnapshot);
      } on TimeoutException {
        // **المهلة مش زي ٤٠٣.** ٤٠٣ معناها الدالة مش مطبقة → المسار القديم
        // هو الحل. المهلة معناها الشبكة بطيئة والنداء لسه شغال عند طبقة
        // الشبكة (سقفها ٢٠ث)؛ الرجوع للمسار القديم كان بيبعت رحلتين
        // جداد بياخدوا نفس الوقت على نفس الشبكة البطيئة — يعني المستخدم
        // يستنى ١٢ ثانية وبعدها يستنى تاني، والقايمة اللي في الكاش ما
        // تتحدّثش. لو فيه قايمة معروضة بنسيبها ونستنى التحديث الدوري
        // أو رجوع الشبكة؛ من غير قايمة بنروح للمسار القديم زي الأول.
        snapshot = null;
        snapshotTimedOut = true;
        _diag('[boot_snapshot] TIMEOUT ${Timeouts.bootSnapshot.inSeconds}s');
      } catch (e) {
        // السبب بيتسجل قبل الرجوع للمسار القديم: `catch (_)` هنا كان
        // بيخبّي ٤٠٣ على `boot_snapshot` ويسيب المسار القديم يفشل كمان
        // بالسبب نفسه، والشاشة تقول «حصل خطأ» بلا أي أثر يتتبع.
        snapshot = null;
        _diag('[boot_snapshot] ERROR ${_reasonOf(e)}');
      }
      List<ChatSummary> chats;
      Map<String, ChatFlags> flags;
      if (snapshot != null) {
        chats = snapshot.chats.take(want).toList();
        flags = snapshot.flags;
      } else if (snapshotTimedOut && (_chats?.isNotEmpty ?? false)) {
        // القايمة معروضة من الكاش: مفيش رحلة تانية. الإقلاع خلص من ناحية
        // المستخدم — اللي فاضل تحديث بيجي لوحده.
        if (!mounted || generation != _fullLoadGeneration) return;
        if (!_bootMarked) {
          _bootMarked = true;
          PerfLog.channels('list');
          unawaited(PerfLog.mark('boot_list'));
        }
        setState(() => _loading = false);
        return;
      } else {
        final results = await Future.wait<Object?>([
          widget.repository.loadChats(limit: want),
          // الحالة دي إضافية: لو الترحيل لسه ما اتطبقش، القائمة تفضل شغالة
          widget.repository.loadChatFlags().catchError(
            (Object _) => <String, ChatFlags>{},
          ),
        ]);
        chats = results[0] as List<ChatSummary>;
        flags = (results[1] as Map<String, ChatFlags>?) ??
            <String, ChatFlags>{};
      }
      if (!mounted || generation != _fullLoadGeneration) return;
      // CHAT-024: التحديث بيجيب لقطة الإقلاع (سقفها `kBootSnapshotRowCap`)
      // أو صفحة واحدة، مش كل اللي المستخدم حمّله. الاستبدال المباشر كان
      // بيخفّض القايمة من ١٠٠ صف لـ١٠ عند أول تحديث صامت، والباقي يرجع
      // بس لما يمرّر تاني. بنضم اللي كان محمّل وما رجعش بدل ما نرميه —
      // نفس اللي `_loadMoreChats` بيعمله مع الصفحات الجديدة.
      final List<ChatSummary> alreadyLoaded = _chats ?? const <ChatSummary>[];
      if (alreadyLoaded.length > chats.length) {
        final Set<String> fresh = <String>{
          for (final ChatSummary row in chats) row.id,
        };
        chats = <ChatSummary>[
          ...chats,
          for (final ChatSummary row in alreadyLoaded)
            if (!fresh.contains(row.id)) row,
        ];
      }
      NotificationService.instance.setMutedChats(
        flags.entries.where((e) => e.value.muted).map((e) => e.key).toSet(),
      );
      // نفس الصفوف اللي وصلت هنا هي اللي الخدمة محتاجاها لأسماء الإشعارات
      // وعلامات التسليم — بدل ما كانت تقرا `chat_list` كلها تاني بعد أول
      // إطار (رحلة شبكة زيادة في الإقلاع بترجّع نفس الصفوف).
      NotificationService.instance.applyChats(chats);
      // المثبّت الأول، وبعد كده الأحدث
      _flags = flags;
      _sortChats(chats);
      unawaited(_flushOutbox());
      unawaited(ChatListCache.instance.save(widget.me.id, chats));
      if (!_bootMarked) {
        _bootMarked = true;
        PerfLog.channels('list');
        unawaited(PerfLog.mark('boot_list'));
      }
      // علامات «غير مقروء» اليدوية اللي بقت قديمة (وصلت رسالة أحدث):
      // بتتشال قبل الرسم عشان الشارة تعكس الواقع.
      _dropStaleManualUnread(chats);
      setState(() {
        _chats = chats;
        _rowsFromCache = false;
        _flags = flags;
        // `boot_snapshot` بيرجّع عدد محدود من المحادثات (مش كل الحساب)،
        // فالحكم إن «مفيش صفحات تانية» مايتاخدش منه: كان بيقفل الترقيم
        // عند ١٠ محادثات وحساب فيه ٢٠٥. النداء الجاي هو اللي بيحسم.
        //
        // وسقف اللقطة مش سقف الحساب: لقطة بـ١٠ صفوف معناها إن السيرفر
        // بعت ١٠، مش إن الحساب خلص. كان الحكم `length >= 40` بيقفل
        // الترقيم عند ١٠ محادثات وحساب فيه ١٢٠، والمستخدم مايلاقيش طريق
        // للباقي. النداء الجاي هو اللي بيحسم: `_loadMoreChats` بتقفل
        // الترقيم أول ما صفحة ترجع أقل من `_pageSize`.
        _hasMoreChats = true;
        _error = null;
        _loading = false;
      });
      // بعد ما القايمة ترسم: سؤال «الرسائل المحفوظة» مش داخل في أول رسم.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_ensureSavedChat(chats));
        // علامة ✓✓ الرمادية بعد أول فريم: القيمة مش في اللقطة، والنداء
        // قبل الرسم كان بيضيف رحلة شبكة على مسار الإقلاع.
        unawaited(_applyDeliveredSeqs(generation));
      });
      unawaited(_loadDrafts());
      unawaited(_syncLocalPreviews(chats));
    } catch (e) {
      if (!mounted || generation != _fullLoadGeneration) return;
      // جلسة ميتة: بانر «حصل خطأ غير متوقع» وإعادة محاولة كل ٢٠ ثانية
      // بتوكن مرفوض مش حل — التطبيق بيخرج ويودّي المستخدم للدخول،
      // والمؤقتات بتقف عشان مايفضلش يضرب السيرفر على باقة المستخدم.
      if (SessionExpiry.reportIfExpired(e)) {
        _realtimeFallback?.cancel();
        _realtimeFallback = null;
        _outboxTimer?.cancel();
        _outboxTimer = null;
        _fullLoadQueued = false;
        _changedChatIds.clear();
        setState(() {
          _loading = false;
          _error = null;
        });
        return;
      }
      // مفيش نت: بنعرض آخر قايمة محفوظة بدل شاشة خطأ فاضية، ومعاها
      // سطر واضح إن اللي معروض قديم.
      final cached = await ChatListCache.instance.load(widget.me.id);
      if (!mounted || generation != _fullLoadGeneration) return;
      setState(() {
        _loading = false;
        if (cached.isNotEmpty) {
          _chats = cached;
          _sortChats(cached);
          _error = isOfflineError(e)
              ? 'مفيش نت — اللي معروض آخر نسخة محفوظة'
              : _staleReason(e);
        } else if (!silent) {
          _error = isOfflineError(e)
              ? 'مفيش نت — جرّب تاني لما الشبكة ترجع'
              : _staleReason(e);
        }
      });
    } finally {
      if (generation == _fullLoadGeneration) {
        _fullLoadInFlight = false;
        if (mounted && _appActive && _changedChatIds.isNotEmpty) _scheduleChatChanges();
        if (_fullLoadQueued && mounted) {
          _fullLoadQueued = false;
          unawaited(_load(silent: true));
        }
      }
    }
  }

  /// «الرسائل المحفوظة» موجودة دايمًا.
  ///
  /// أول فتحة بعد التثبيت بتنشئها، ولو المستخدم مسحها بترجع تاني في
  /// الفتحة اللي بعدها. المحاولة مرة واحدة في كل فتحة — لو النت وقع
  /// مش هنكرر الطلب مع كل تحديث للقايمة.
  bool _savedChatEnsured = false;


  /// بتضيف محادثة للقايمة المعروضة (أو بتحدّثها) من غير تحميل كامل.

  Future<void> _ensureSavedChat(List<ChatSummary> chats) async {
    if (_savedChatEnsured) return;
    // الـid المحفوظ قبل أي قرار: من غيره (اسم متغيّر) كنا بنعمل محادثة
    // تانية فاضية والمستخدم يفكر إن كل حاجة ضاعت.
    await SavedChat.loadId(widget.me.id);
    if (!mounted) return;
    final existing = SavedChat.find(chats, widget.me.id);
    if (existing != null) {
      _savedChatEnsured = true;
      await SavedChat.remember(widget.me.id, existing.id);
      return;
    }
    // الـid المحفوظ مش في القايمة اللي معانا: يا إما مش في الصفحة دي، يا
    // إما المحادثة اتمسحت فعلًا. بنسأل عن الـid بالظبط قبل أي إنشاء —
    // إنشاء واحد جديد والمحادثة القديمة (المعاد تسميتها) لسه موجودة
    // بيسيبها منسية للأبد، والمستخدم يشوف نسخة فاضية.
    final storedId = await SavedChat.loadId(widget.me.id);
    if (storedId != null) {
      ChatSummary? alive;
      try {
        alive = await widget.repository.loadChat(storedId);
      } catch (_) {
        // فشل قراءة (نت/صلاحيات) مش دليل على إنها اتمسحت: ما نعملش نسخة
        // تانية على شك، الفتحة الجاية تحاول تاني.
        return;
      }
      if (!mounted) return;
      if (alive != null) {
        _savedChatEnsured = true;
        return;
      }
      // مش موجودة فعلًا: الـid بقى قديم، والإنشاء تحت بيسجّل واحد جديد.
    }
    _savedChatEnsured = true;
    try {
      final chatId = await widget.repository.createSavedChat();
      await SavedChat.remember(widget.me.id, chatId);
      if (!mounted) return;
      // كنا بنعمل `_load(silent: true)` هنا: تحميل كامل للقايمة تاني، وده
      // كان بيخلي الفتح الأول يطلب القايمة مرتين من السيرفر (مرة من
      // initState ومرة بعد إنشاء المحفوظات) — القايمة كانت بتظهر بعد
      // رحلتين شبكة متتاليتين. بنجيب المحادثة الجديدة لوحدها ونحطها مكانها.
      final created = await widget.repository.loadChat(chatId);
      if (!mounted) return;
      final current = _chats;
      if (current == null) {
        // مفيش قايمة في الذاكرة أصلًا (التحميل لسه ما خلصش): تحميل كامل.
        unawaited(_load(silent: true));
        return;
      }
      if (created == null) {
        // المحادثة اتعملت بس مش راجعة دلوقتي: هتيجي مع أول تحديث للقايمة.
        return;
      }
      final list = current;
      setState(() {
        list.removeWhere((chat) => chat.id == created.id);
        list.add(created);
        _sortChats(list);
        _chats = list;
        _rowsFromCache = false;
      });
      unawaited(ChatListCache.instance.save(widget.me.id, list));
    } catch (_) {
      // مفيش نت أو الحساب لسه مش مفعّل — نحاول تاني في الفتحة الجاية
      _savedChatEnsured = false;
    }
  }

  /// بتحمّل الصفحة اللي بعد اللي معروض. بتتنادى من فوتر القايمة لما
  /// يظهر في الشاشة (تمرير لتحت).
  Future<void> _loadMoreChats() async {
    if (_loadingMore || _fullLoadInFlight || !_hasMoreChats) return;
    final generation = _fullLoadGeneration;
    final loaded = _chats?.length ?? 0;
    _loadingMore = true;
    try {
      final more = await widget.repository.loadChats(
        offset: loaded,
        limit: _pageSize,
      );
      if (!mounted || generation != _fullLoadGeneration) return;
      setState(() {
        final int before = _chats?.length ?? 0;
        final byId = {for (final row in more) row.id: row};
        for (final row in _chats ?? const <ChatSummary>[]) {
          byId[row.id] = row;
        }
        _chats = byId.values.toList();
        _rowsFromCache = false;
        // صفحة فاضية أو أقل من صفحة = خلصنا. وصفحة كلها صفوف معروفة
        // (الـoffset زحزح) = مفيش جديد، وبنقفل الترقيم بدل ما نلف على نفس
        // الصفحة للأبد.
        _hasMoreChats =
            more.length >= _pageSize && _chats!.length > before;
        _sortChats(_chats!);
      });
    } catch (_) {
      // نت أو صلاحيات: نقفل الترقيم بدل ما الفوتر يفضل معلّق. السحب من
      // فوق (pull to refresh) بيعيد التحميل ويفتحه تاني.
      if (mounted) setState(() => _hasMoreChats = false);
    } finally {
      _loadingMore = false;
    }
  }

  /// المثبّت الأول، وبعد كده الأحدث. مستخدمة في التحميل الأول وفي
  /// ضم الصفحات الجديدة.
  void _sortChats(List<ChatSummary> chats) {
    // المفاتيح بتتحسب مرة لكل محادثة قبل الترتيب، مش جوّه المقارنة:
    // المقارنة بتتنادى n log n مرة، وكانت بتحسب SavedChat.isSaved لكل طرف
    // فيها (ومعاها title.trim() اللي بيعمل نص جديد) وقريتين من _flags —
    // وكله بيحصل جوّه setState.
    final keyed = <({ChatSummary chat, bool saved, bool pinned, DateTime? at})>[
      for (final chat in chats)
        (
          chat: chat,
          saved: SavedChat.isSaved(chat, widget.me.id),
          pinned: _flags[chat.id]?.pinned ?? false,
          at: chat.lastMessageAt,
        ),
    ];
    keyed.sort((a, b) {
      // المحفوظات فوق كل حاجة — مش محتاجة تثبيت من المستخدم.
      if (a.saved != b.saved) return a.saved ? -1 : 1;
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final at = a.at;
      final bt = b.at;
      if (at == null && bt == null) return b.chat.id.compareTo(a.chat.id);
      if (at == null) return 1;
      if (bt == null) return -1;
      final int byTime = bt.compareTo(at);
      // نفس اللحظة: ترتيب ثابت بالـid زي السيرفر، مش ترتيب عشوائي بيتغير
      // من rebuild لـrebuild.
      return byTime != 0 ? byTime : b.chat.id.compareTo(a.chat.id);
    });
    for (var i = 0; i < keyed.length; i++) {
      chats[i] = keyed[i].chat;
    }
  }

  /// هل الحساب مفعّل بكود الدعوة؟ `null` معناها «معرفناش» (شبكة أو فحص
  /// فشل) — وساعتها بنقول للمستخدم الرسالة العامة مش رسالة مضلّلة.
  Future<bool?> _inviteActivated() async {
    try {
      return await widget.auth.inviteActivated();
    } catch (_) {
      return null;
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(ChatSummary chat) async {
    // المحفوظات بالذات: الصف اللي في اللستة ممكن يكون نسخة قديمة (الاسم
    // اتغيّر، أو الـid المخزّن بيشاور على محادثة مش في الصفحة دي).
    // بنفتحها بنسخة طازة من السيرفر، ولو مش موجودة بنقولها صريح بدل ما
    // ندخل شات كل قراءة جواه بتفشل.
    if (SavedChat.isSaved(chat, widget.me.id)) {
      final storedId = await SavedChat.loadId(widget.me.id);
      final targetId = (storedId != null && storedId.isNotEmpty)
          ? storedId
          : chat.id;
      try {
        final fresh = await widget.repository.loadChat(targetId);
        if (!mounted) return;
        if (fresh == null) {
          _toast('مش لاقي الرسايل المحفوظة — بنحدّث القايمة.');
          unawaited(_load(silent: true));
          return;
        }
        return _pushChat(fresh);
      } catch (_) {
        // فشل قراءة: نفتح باللي معانا بدل ما نمنع الفتح.
        if (!mounted) return;
      }
    }
    return _pushChat(chat);
  }

  Future<void> _pushChat(ChatSummary chat) async {
    // الخط قبل الرسم: لو لسه بيتحمّل بنستناه (نفس الـfuture المشترك، مش
    // تحميل تاني)، وبسقف — فشل التحميل مش بيمنع الفتح.
    await ChatFontLoader.readyForChat();
    if (!mounted) return;
    // «غير مقروء» اليدوية بتتشال بمجرد الفتح: العلامة كانت بتتحط ومحدش
    // بيشيلها أبدًا، فالشارة تفضل على المحادثة للأبد حتى والسيرفر بيقول
    // صفر غير مقروء.
    if (_manualUnread.remove(chat.id)) {
      setState(() {});
      unawaited(ManualUnreadStore.instance.clear(chat.id));
    }
    return Navigator.of(context).push(
      appChatPageRoute<void>(
        (_) => BlockSemantics(
          child: ChatScreen(
          repository: widget.repository,
          me: widget.me,
          chat: chat,
        )),
      ),
    ).then((_) {
      if (!mounted) return;
      // قبل كده: `_load(silent: true)` — تحميل القايمة كلها من السيرفر وإعادة
      // بناء كل صف، مع إن اللي بيتغيّر فعليًا هو صف المحادثة اللي رجعنا منها.
      // المعاينة بتتحسب بعد تحديث الصف (اللي بيعمل قراءة شبكة): «حذف
      // عندي» بيتكتب على القرص في اللحظة اللي الشات بيتقفل فيها، فالقراءة
      // بعده بتلاقيه.
      unawaited(_refreshChatAfterOpen(chat.id).whenComplete(() {
        final rows = _chats;
        if (rows != null) unawaited(_syncLocalPreviews(rows));
      }));
      unawaited(_refreshPendingChats());
      unawaited(_loadDrafts());
      unawaited(_loadBlocked());
      // **الرايات كمان.** الأرشفة/إلغاء الأرشفة من جوه الشات بيغيّر حالة
      // الأرشفة، ومن غير إعادة القراءة دي القايمة كانت تفضل شايفة المحادثة
      // في «المؤرشفة» بعد ما السيرفر رجّع 200 — والفلتر بيمشي على `_flags`.
      // `loadChatFlags` هي نفس اللي `_load` بيستخدمها، من غير تحميل القايمة.
      unawaited(_reloadFlagsOnly());
    });
  }

  /// بعد الرجوع من شات: بيحدّث صف المحادثة اللي رجعنا منها بس.
  ///
  /// اللي ممكن يتغيّر وأنت جوه الشات هو صف واحد: seq المحادثة، آخر
  /// رسالة، وعدد غير المقروء. تحميل القايمة كلها (٥٠ محادثة + الرايات)
  /// كان بيرجّع نفس الصفوف التانية زي ما هي ويعيد بناءها من الأول.
  /// ولو الصف ما اتغيّرش خالص، مفيش setState أصلًا: صفر إعادة بناء.
  /// مؤقّت إعادة قراءة صف واحد بعد الرجوع من شات.
  Timer? _rowRefreshRetry;

  /// بيعيد قراءة رايات المحادثات بس (كتم/تثبيت/أرشفة) — من غير تحميل
  /// القايمة كلها. بتتنادى بعد الرجوع من شات لأن الأرشفة بتتغيّر من جواه.
  Future<void> _reloadFlagsOnly() async {
    try {
      final Map<String, ChatFlags> flags =
          await widget.repository.loadChatFlags();
      if (!mounted) return;
      setState(() => _flags = flags);
      NotificationService.instance.setMutedChats(
        flags.entries.where((e) => e.value.muted).map((e) => e.key).toSet(),
      );
    } catch (_) {
      // فشل قراءة الرايات مش سبب لتعطيل القايمة — القايمة معروضة بالفعل.
    }
  }

  Future<void> _refreshChatAfterOpen(String chatId, {bool retry = true}) async {
    final current = _chats;
    if (current == null) {
      // مفيش قايمة في الرام (التحميل الأول لسه ما وصلش): الكامل هو الصح.
      unawaited(_load(silent: true));
      return;
    }
    ChatSummary? updated;
    try {
      updated = await widget.repository.loadChat(chatId);
    } catch (_) {
      // النت وقع: القايمة اللي على الشاشة أحسن من مفيش، والمزامنة بتلحق.
      return;
    }
    if (!mounted) return;
    if (updated == null) {
      // المحادثة مش موجودة بعد الرجوع = خرجت منها أو اتشالت. الصف القديم كان
      // بيفضل في القايمة (وفي الكاش) لحد إعادة تشغيل التطبيق، والمستخدم
      // بيدوس عليه فيلاقي «مش عضو».
      setState(() => current.removeWhere((c) => c.id == chatId));
      unawaited(ChatListCache.instance.removeChat(widget.me.id, chatId));
      return;
    }
    final index = current.indexWhere((c) => c.id == chatId);
    if (index < 0) {
      // مش في القايمة (شات لسه اتفتح من «شخص جديد»): لازم تحميل كامل
      // عشان الصف الجديد يظهر.
      unawaited(_load(silent: true));
      return;
    }
    if (_sameRow(current[index], updated)) {
      // الصف زي ما هو، بس لسه فيه غير مقروء؟ يعني الشارة اللي كانت قبل
      // الفتح لسه موجودة. الشات بيبعت `mark_read` بعد ٦٠٠ مللي (تجميع)،
      // والرجوع بيسبقه، فالقراءة دي بترجع الصف القديم. إعادة قراءة واحدة
      // بعد ثانية — من غيرها الشارة تفضل على الشاشة لحد إعادة التشغيل،
      // والسيرفر يكون سجّل القراءة فعلًا (اتشافت في ٣٠٨).
      if (retry && updated.unreadCount > 0) _retryRowRefresh(chatId);
      return;
    }
    // نفس سبب الدمج في `_applyChatChanges`: القراءة من الـview ممكن ترجّع
    // أعضاء من غير `last_delivered_seq`، و✓✓ الرمادية كانت بتتمسح معاها.
    final ChatSummary next = updated.withReceiptProgressFrom(current[index]);
    setState(() {
      current[index] = next;
      _sortChats(current);
    });
    unawaited(ChatListCache.instance.save(widget.me.id, current));
  }

  /// إعادة قراءة صف واحد مرة واحدة، بعد ما القراءة توصل السيرفر.
  void _retryRowRefresh(String chatId) {
    _rowRefreshRetry?.cancel();
    _rowRefreshRetry = Timer(const Duration(seconds: 1), () { // design-lint: ok (مؤقت، مش حركة)
      _rowRefreshRetry = null;
      if (mounted) unawaited(_refreshChatAfterOpen(chatId, retry: false));
    });
  }

  /// معاينات الصفوف من الكاش المحلي (شوف [LocalPreviewSource]).
  ///
  /// بتتنادى بعد تحميل القايمة وبعد الرجوع من شات (هناك بيحصل «حذف عندي»).
  /// لو نداء جه وهي شغالة، ما بتفتحش شغل متراكم: بتعلّم إن فيه تحديث
  /// وبتلف تاني في الآخر — دفعة realtime من عشرين محادثة كانت هتفتح
  /// عشرين دورة على نفس الملفات.
  Future<void> _syncLocalPreviews(List<ChatSummary> chats) async {
    if (_previewsRunning) {
      _previewsDirty = true;
      return;
    }
    _previewsRunning = true;
    try {
      do {
        _previewsDirty = false;
        final rows = List<ChatSummary>.of(chats);
        final next = <String, ChatPreviewOverride>{};
        for (final chat in rows) {
          if (!mounted) return;
          final preview = await _previewSource.resolve(chat);
          if (preview != null) next[chat.id] = preview;
        }
        if (!mounted) return;
        if (_samePreviews(next, _localPreviews)) continue;
        setState(() => _localPreviews = next);
      } while (_previewsDirty && mounted);
    } finally {
      _previewsRunning = false;
    }
  }

  static bool _samePreviews(
    Map<String, ChatPreviewOverride> a,
    Map<String, ChatPreviewOverride> b,
  ) {
    if (a.length != b.length) return false;
    for (final MapEntry<String, ChatPreviewOverride> entry in a.entries) {
      final ChatPreviewOverride? other = b[entry.key];
      if (other == null || !entry.value.sameAs(other)) return false;
    }
    return true;
  }

  /// بصمة تقدّم الإيصالات: مجموع سقوف القراءة والتسليم لكل الأعضاء.
  ///
  /// السقوف بتزيد بس، فمجموعهم بيتغيّر مع كل إيصال — مقارنة رقم واحد
  /// أرخص من مقارنة قايمة أعضاء، وكفاية لكشف «الصف اتغيّر».
  static int _receiptMark(ChatSummary chat) {
    int sum = 0;
    for (final ChatMemberInfo member in chat.members) {
      sum += member.lastReadSeq + member.lastDeliveredSeq;
    }
    return sum;
  }

  /// نفس الصف اللي على الشاشة؟ المقارنة على اللي بيتعرض بس.
  ///
  /// **الإيصالات جزء من «اللي بيتعرض»:** صف آخر رسالته منّي بيتغيّر شكله
  /// (✓ → ✓✓ → أزرق) لما الطرف التاني يقرا، من غير أي تغيير في seq أو
  /// النص. المقارنة القديمة مكانتش بتشوف ده، فالصف كان بيترمي والعلامة
  /// تفضل زي ما هي — وده اللي خلّى عبدالله يفتح الشات عشان يعرف.
  static bool _sameRow(ChatSummary a, ChatSummary b) =>
      a.seq == b.seq &&
      a.unreadCount == b.unreadCount &&
      a.myLastReadSeq == b.myLastReadSeq &&
      a.lastMessageText == b.lastMessageText &&
      a.lastMessageAt == b.lastMessageAt &&
      a.lastSenderId == b.lastSenderId &&
      a.title == b.title &&
      a.photoUrl == b.photoUrl &&
      a.disappearingSeconds == b.disappearingSeconds &&
      a.groupMinReadSeq == b.groupMinReadSeq &&
      _receiptMark(a) == _receiptMark(b);

  Future<void> _loadBlocked() async {
    try {
      final ids = await widget.repository.myBlockedIds();
      if (!mounted) return;
      final next = ids.toSet();
      // نفس المجموعة = مفيش setState: القايمة مش بتتبني من الأول على الفاضي.
      if (setEquals(next, _blocked)) return;
      setState(() => _blocked = next);
    } catch (_) {
      // مش حرج
    }
  }

  Future<void> _loadManualUnread() async {
    final ids = await ManualUnreadStore.instance.loadAll();
    if (!mounted) return;
    setState(() => _manualUnread = ids);
  }

  /// عدد غير المقروء اللي بيتعرض: غير المقروء الحقيقي، وإلا العلامة
  /// اليدوية.
  ///
  /// محادثة «الرسائل المحفوظة» مالهاش غير مقروء أبدًا: هي محادثة مع نفسك،
  /// ورسايلك أنت مش «وارد». السيرفر كان بيرجّع لها عدّاد (+99) لأن
  /// `last_read_seq` فيها ما بيتحدّثش زي أي محادثة عادية.
  int _unreadOf(ChatSummary chat) {
    if (SavedChat.isSaved(chat, widget.me.id)) return 0;
    return chat.unreadCount > 0
        ? chat.unreadCount
        : (_manualUnread.contains(chat.id) ? 1 : 0);
  }

  /// وصلت رسالة أحدث في محادثة معلّمة يدويًا: العلامة بقت قديمة، وخلاص
  /// السيرفر هو اللي بيقول فيه غير مقروء ولا لأ.
  void _dropStaleManualUnread(List<ChatSummary> chats) {
    if (_manualUnread.isEmpty) return;
    final stale = <String>{
      for (final chat in chats)
        if (chat.unreadCount > 0 && _manualUnread.contains(chat.id)) chat.id,
    };
    if (stale.isEmpty) return;
    _manualUnread.removeAll(stale);
    for (final id in stale) {
      unawaited(ManualUnreadStore.instance.clear(id));
    }
  }

  Future<void> _loadDrafts() async {
    final drafts = await _draftStore.loadAll();
    if (!mounted) return;
    // المسودات ما اتغيّرتش: مفيش setState.
    if (mapEquals(drafts, _drafts)) return;
    setState(() => _drafts = drafts);
  }

  /// «إضافة شخص»: شيت سفلي بحقل @اسم المستخدم، والبحث بيفضل هنا زي ما
  /// كان — الشيت بيرجّع الحساب بس.
  Future<void> _startDirect() async {
    final user = await showAddPersonSheet(
      context: context,
      lookup: (username) async {
        final found = await widget.repository.findByUsername(username);
        if (found == null) {
          // سببين مختلفين كانوا بيطلعوا نفس الرسالة: الاسم مش موجود، أو
          // الحساب نفسه لسه ما فعّلش كود الدعوة (وساعتها البحث بيرجع فاضي
          // لأي اسم). بنسأل قبل ما نقول للمستخدم إن الاسم غلط.
          final bool? activated = await _inviteActivated();
          return activated == false
              ? const AddPersonInvitePending()
              : const AddPersonNotFound();
        }
        if (found.id == widget.me.id) return const AddPersonSelf();
        return AddPersonFound(found);
      },
    );
    if (user == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final chatId = await widget.repository.createDirectChat(user.id);
      if (!mounted) return;
      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.direct,
          title: '',
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            ChatMemberInfo(
              userId: user.id,
              role: ChatRole.member,
              username: user.username,
              displayName: user.displayName,
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// "من الأصحاب": بيقرا دفتر التليفونات، يبعت بصمات الأرقام، ويعرض
  /// اللي عندهم حساب. مفيش رقم بيطلع من الموبايل.
  /// شرح صريح لما بيطلع من الجهاز. مفيش وعد بالخصوصية هنا، لأن
  /// بصمة رقم موبايل سهلة المطابقة بالرقم بالتجربة.
  Future<bool> _askContactsConsent() async {
    if (await ContactsConsent.isEnabled()) return true;
    if (!mounted) return false;

    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تلاقي أصحابك من التليفونات؟'),
        content: const Text(
          'بنقرا أرقام التليفونات على جهازك، وبنحوّل كل رقم لبصمة على الموبايل نفسه — الرقم نفسه مش بيطلع ولا بيتخزن في أي مكان، والبصمات بس هي اللي بتطلع.\n\n'
          'البصمة مش الرقم، بس أي حد عنده البصمة يقدر يطابقها بالرقم بالتجربة. يعني اعتبرها معلومة عن الرقم، مش سر.\n\n'
          'مش بنبعت الأسماء ولا أي حاجة تانية. الغرض حاجة واحدة: نلاقي أصحابك اللي عندهم حساب في التطبيق. تقدر تقفلها في أي وقت من البروفايل.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('لا شكراً'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('موافق'),
          ),
        ],
      ),
    );

    if (agreed == true) {
      await ContactsConsent.enable();
      return true;
    }
    await ContactsConsent.disable();
    return false;
  }

  Future<void> _startFromContacts() async {
    final allowed = await _askContactsConsent();
    if (!allowed) {
      if (mounted) _toast('مقفولة. تقدر تفتحها من البروفايل لو حبيت.');
      return;
    }
    setState(() => _busy = true);
    ContactsDiscoveryResult result = const ContactsDiscoveryResult();
    try {
      // مسار واحد: الدفتر المحفوظ الأول، والمطابقة المتخزنة بتتحدّث مرة كل
      // ٢٤ ساعة. قبل كده كل ضغطة كانت بتقرا دفتر الجهاز كله وتبعت آلاف
      // البصمات، والحد اليومي (٢٥٠٠٠ بصمة) كان بيقفل المطابقة في السكوت.
      result = await ContactsDiscovery.instance.run(
        repo: widget.repository,
        uid: widget.me.id,
      );
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;

    if (result.denied) {
      // «مرفوض نهائيًا» مش بيظهر فيه حوار تاني، فمن غير زرار الإعدادات
      // كان المستخدم بيفضل ياخد نفس الرسالة كل مرة من غير أي مخرج.
      showChatSnack(
        context,
        'محتاج إذن التليفونات عشان نلاقي أصحابك',
        actionLabel: 'الإعدادات',
        onAction: () async {
          await PermissionService.instance.openSettings();
        },
      );
      return;
    }

    // الفشل بيتقال بدل ما يبان كأن مفيش حد على التطبيق.
    if (result.failed) {
      _toast('معرفناش نحدّث المطابقة — جرّب تاني');
    }
    final List<ContactMatch> matches = result.matches;

    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('من الأصحاب'),
        content: SizedBox(
          width: double.maxFinite,
          child: matches.isEmpty
              ? Text('مفيش حد من أصحابك عنده حساب لسه. ابعتله كود دعوة.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: matches.length,
                  itemBuilder: (_, index) {
                    final m = matches[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: context.colors.border,
                        child: Icon(
                          Icons.person,
                          color: context.colors.textSecondary,
                        ),
                      ),
                      title: Text(m.displayName.isEmpty ? m.username : m.displayName),
                      subtitle: Text(
                        m.contactName.isEmpty
                            ? '@${m.username}'
                            : '@${m.username} · ${m.contactName}',
                        style: context.texts.bodySmall
                            ?.copyWith(color: context.colors.textSecondary),
                      ),
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        unawaited(_openWithUser(m));
                      },
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// فتح شات مباشر مع مستخدم عرفناه من المطابقة.
  Future<void> _openWithUser(ContactMatch match) async {
    setState(() => _busy = true);
    try {
      final chatId = await widget.repository.createDirectChat(match.userId);
      if (!mounted) return;
      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.direct,
          title: '',
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            ChatMemberInfo(
              userId: match.userId,
              role: ChatRole.member,
              username: match.username,
              displayName: match.displayName,
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startGroup() async {
    // الإنشاء بقى شاشة كاملة: اختيار الأعضاء من قايمة الأصحاب، بعدين
    // الاسم والصورة، بعدين الإنشاء — زي واتساب. الحوار القديم (اسم +
    // أسماء مستخدمين بفواصل) اتشال، ومنطق الإنشاء نفسه بقى في الشاشة،
    // فالملف ده ما بقاش فيه غير الفتحة.
    final ChatSummary? created = await Navigator.of(context).push<ChatSummary>(
      appVerticalPageRoute<ChatSummary>(
        (_) => NewGroupScreen(repository: widget.repository, me: widget.me),
      ),
    );
    if (created == null || !mounted) return;
    await _open(created);
    // القايمة تتحدّث لما نرجع من المحادثة، عشان المجموعة تبان حتى لو
    // المستخدم رجع على طول.
    if (mounted) unawaited(_load(silent: true));
  }

  /// شيت «محادثة جديدة»: مقبض سحب مركزي 36×4، كل أيقونة في دايرة ناعمة
  /// 40×40، صفوف أضيق، وفواصل خفيفة بينهم.
  /// شيت «محادثة جديدة»: إطار الشيت الموحّد (مقبض ٣٦×٤ من
  /// زر ⋮ في الهيدر (فريم ٠٠٢): قائمة منسدلة، مش شيت من تحت.
  final GlobalKey _overflowKey = GlobalKey();

  /// مستطيل زر ⋮ على الشاشة (global). لو مش متاح بنرجع لطرف الشريط.
  ///
  /// القائمة بتتفتح تحت الزر بالظبط زي واتساب؛ القياس من الزر نفسه مش من
  /// رقم ثابت، عشان أي تغيير في ارتفاع الهيدر ما يزحلقش القائمة.
  Rect _overflowRect() {
    final RenderBox? box =
        _overflowKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      final double top = MediaQuery.paddingOf(context).top + 48.0;
      return Rect.fromLTWH(Space.u8, top, 48.0, 1);
    }
    final Offset pos = box.localToGlobal(Offset.zero);
    return Rect.fromLTWH(pos.dx, pos.dy + box.size.height, box.size.width, 1);
  }

  /// بنود قائمة ⋮ في قايمة المحادثات — ٦ بنود بترتيب واتساب بالحرف (ب-٧).
  ///
  /// «الإعدادات» و«جهات الاتصال» و«المحفوظات» و«المكالمات» اتشالوا من هنا
  /// لأنهم مش في واتساب: الإعدادات بقت أيقونة في الهيدر، جهات الاتصال من
  /// شيت «محادثة جديدة»، المحفوظات صف في القايمة، والمكالمات تاب في الشريط
  /// السفلي — مفيش مدخل اتقفل.
  static const List<String> _listMenuLabels = <String>[
    'مجموعة جديدة',
    'الرسائل المميزة بنجمة',
    'تحديد الدردشات',
    'تمييز كل الدردشات كمقروءة',
    'قفل التطبيق',
    'تسجيل الخروج',
  ];

  /// قائمة ⋮ في قائمة المحادثات.
  Future<void> _openListMenu() async {
    final String? chosen = await showAppMenu<String>(
      context: context,
      anchor: _overflowRect(),
      color: context.p.surface,
      elevation: Elevations.menu,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.r8),
      ),
      semanticLabel: 'خيارات المحادثات',
      items: <PopupMenuEntry<String>>[
        for (int i = 0; i < _listMenuLabels.length; i++) ...<PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: _listMenuLabels[i],
            height: 40, // design-lint: ok (فريم ٠٠٢: ٨ صفوف في ٣٢٢px)
            padding: const EdgeInsets.symmetric(horizontal: Space.u16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(_listMenuLabels[i], style: context.typography.body),
            ),
          ),
          if (i != _listMenuLabels.length - 1)
            const PopupMenuDivider(height: 1),
        ],
      ],
    );
    if (!mounted || chosen == null) return;
    switch (chosen) {
      case 'مجموعة جديدة':
        await _startGroup();
      case 'الرسائل المميزة بنجمة':
        await Navigator.of(context).push(
          AppPageRoute<void>(
            builder: (_) =>
                StarredScreen(repository: widget.repository, me: widget.me),
          ),
        );
      case 'تحديد الدردشات':
        setState(() {
          _selectedIds.clear();
          _selectMode = true;
        });
      case 'تمييز كل الدردشات كمقروءة':
        await _markAllRead();
      case 'قفل التطبيق':
        await _lockAppNow();
      case 'تسجيل الخروج':
        await _confirmSignOut();
    }
  }

  /// «قفل التطبيق»: بيقفل على طول لو الرقم السري متسجّل. لو القفل مش
  /// متفعّل بنفتح إعداداته — بند بيقول «قفل» ومايقفلش أسوأ من مفيش بند.
  Future<void> _lockAppNow() async {
    if (AppLockService.instance.lockNow()) return;
    _toast('فعّل قفل التطبيق الأول');
    await Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => const AppLockSettingsScreen()),
    );
  }

  /// «تسجيل الخروج»: تأكيد، بعدين نفس مسار الإعدادات.
  Future<void> _confirmSignOut() async {
    final Future<void> Function()? signOut = widget.onSignOut;
    if (signOut == null) {
      _toast('تسجيل الخروج مش متاح من هنا');
      return;
    }
    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        content: const Text('هترجع لشاشة الدخول، والرسايل هتتقفل عندك.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: context.colors.danger),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    // نفس مسار الإعدادات (settings_screen:305-307): الخروج ممكن يفشل
    // والشبكة مقطوعة، ومن غير catch الشاشة بتفضل على المحادثات من غير أي
    // إشارة — المستخدم بيفتكر إنه خرج وهو لسه داخل.
    try {
      await signOut();
    } catch (_) {
      if (mounted) _toast('الخروج مكملش. جرّب تاني.');
    }
  }

  /// الإعدادات من أيقونة الهيدر (كانت بند في قائمة ⋮).
  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => SettingsScreen(
          repository: widget.repository,
          auth: widget.auth,
          me: widget.me,
          onSignOut: widget.onSignOut,
        ),
      ),
    );
  }

  /// [Sizes.sheetHandleWidth]/[Sizes.sheetHandleHeight]، استدارة ٢٤، خلفية
  /// معتمة بتحترم الكيبورد) وصفوف مسطّحة بفاصل شعري واحد.
  void _showNewChatSheet() {
    showAppSheet<void>(
      context: context,
      // الإطار بيرسم خلفيته بنفسه، فالشيت نفسه شفاف.
      backgroundColor: Colors.transparent,
      scrollBody: false,
      builder: (sheetContext) {
        return RsBottomSheetFrame(
          title: 'محادثة جديدة',
          // الشيت بيتسكرول من جوّه الإطار لو الشاشة قصيرة.
          child: SingleChildScrollView(
            child: RsSection(
              // الفاصل يبدأ من بداية النص (١٦ + ٤٠ الأيقونة + ١٢) زي ما كان.
              dividerIndent: Space.u16 + Space.u40 + Space.u12,
              children: <Widget>[
                RsListTile(
                  leading: const _SheetRowIcon(icon: Icons.person_add_alt_1),
                  title: 'محادثة جديدة',
                  subtitle: 'باسم المستخدم',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startDirect();
                  },
                ),
                RsListTile(
                  leading: const _SheetRowIcon(icon: Icons.people_outline),
                  title: 'من الأصحاب',
                  subtitle: 'اللي عندهم حساب في تليفونك',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startFromContacts();
                  },
                ),
                RsListTile(
                  leading: const _SheetRowIcon(icon: Icons.contacts_outlined),
                  title: 'جهات الاتصال',
                  subtitle: 'دفتر جهاتك',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(Navigator.of(context).push(
                      AppPageRoute<void>(
                        builder: (_) => ContactsScreen(
                          repository: widget.repository,
                          me: widget.me,
                        ),
                      ),
                    ));
                  },
                ),
                RsListTile(
                  leading: const _SheetRowIcon(icon: Icons.group_add),
                  title: 'مجموعة جديدة',
                  subtitle: 'باسم + أعضاء',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startGroup();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// المفضلة اتغيّرت: القايمة والشريحة بيتحدّثوا من غير إعادة تحميل.
  void _onFavouritesChanged() {
    if (mounted) setState(() {});
  }

  /// عدّاد الشريحة: «غير مقروءة» = مجموع غير المقروء، «المجموعات» = عدد
  /// المحادثات الجماعية، «المفضلة» = عدد المفضّلة. صفر = مفيش عدّاد.
  int _chipCount(ChatListChip chip) {
    // نفس نطاق القايمة بالظبط: المؤرشفة والمقفولة والمحظورة مش في القايمة،
    // فمالهاش تدخل في عدّاد الشريحة. قبل كده الشريحة كانت بتجمع كل
    // `_chats` والقايمة بتعرض أقل — رقم بيخالف اللي المستخدم شايفه.
    final chats = (_chats ?? const <ChatSummary>[])
        .where(_visibleInList)
        .toList(growable: false);
    switch (chip) {
      case ChatListChip.unread:
        var total = 0;
        for (final chat in chats) {
          total += _unreadOf(chat);
        }
        return total;
      case ChatListChip.favourites:
        return chats
            .where((ChatSummary c) =>
                ChatFavouritesStore.instance.contains(c.id))
            .length;
      case ChatListChip.groups:
        // نفس نطاق الفلتر بالظبط: المحفوظات مش مجموعة، والمؤرشف مش في
        // القايمة. قبل كده العدّاد كان بيحسب الاتنين والنتيجة كانت واحد.
        return chats
            .where((ChatSummary c) =>
                c.isGroup && !SavedChat.isSaved(c, widget.me.id))
            .length;
    }
  }

  /// نص الشريحة: الاسم + العدّاد لو فيه عدّاد («غير مقروءة ٩٩+»).
  /// نص «مفيش نتايج» بيتبع الفلتر: «مفيش صورة…» مش «مفيش رسالة…».
  ///
  /// قبل كده كان نص واحد لكل الفلاتر — المستخدم يفلتر «صور» وياخد
  /// «مفيش رسالة فيها الكلمة دي»، اللي بيوحي إن الفلتر ما اتطبقش.
  String _noHitsText() {
    switch (_hitsType) {
      case 'text':
        return 'مفيش رسالة نصية فيها الكلمة دي';
      case 'image':
        return 'مفيش صورة فيها الكلمة دي';
      case 'file':
        return 'مفيش ملف فيه الكلمة دي';
      case 'voice':
        return 'مفيش تسجيل صوتي فيه الكلمة دي';
      default:
        return 'مفيش رسالة فيها الكلمة دي';
    }
  }

  String _chipLabel(ChatListChip chip) {
    final count = _chipCount(chip);
    if (count <= 0) return chip.label;
    return '${chip.label} ${_countLabel(count)}';
  }

  /// شاشة «القوائم»: الشرائح الظاهرة وترتيبها + إدارة القوائم المخصصة.
  /// بتفتح بضغطة مطولة على شريحة السهم (كانت على زرار «+» قبل كده).
  Future<void> _openListsSettings() async {
    await Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => const ListsSettingsScreen()),
    );
  }

  /// شريحة الأيقونة (سهم لتحت) جنب الشرائح: قائمة «قوائم إضافية» (ك-٢).
  Widget _chipOverflowButton(BuildContext context) {
    return Builder(
      builder: (BuildContext buttonContext) => Semantics(
        button: true,
        label: 'قوائم إضافية',
        child: Material(
          color: Colors.transparent, // design-lint: ok
          shape: const StadiumBorder(),
          child: InkWell(
            key: const Key('chat_lists_add_chip'),
            customBorder: const StadiumBorder(),
            onTap: () => unawaited(_openChipOverflowMenu(buttonContext)),
            onLongPress: () => unawaited(_openListsSettings()),
            // ك-٢: شريحة الأيقونة ٣٦×٣٢ بإطار ١px زي باقي الشرائح.
            child: Container(
              width: 36,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(context.radii.pill),
                border: Border.all(
                  color: context.colors.border,
                  width: Sizes.borderWidth,
                ),
              ),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: Sizes.iconSm,
                color: context.colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// قائمة «قوائم إضافية»: المجموعات بعدّادها + قائمة جديدة.
  Future<void> _openChipOverflowMenu(BuildContext buttonContext) async {
    final RenderBox? box = buttonContext.findRenderObject() as RenderBox?;
    final bool hasBox = box != null && box.hasSize;
    final Offset origin = hasBox ? box.localToGlobal(Offset.zero) : Offset.zero;
    final Size size = hasBox
        ? box.size
        : const Size(Sizes.touchTargetMin, Sizes.touchTargetMin);
    final int groups = _chipCount(ChatListChip.groups);
    final String? chosen = await showAppMenu<String>(
      context: context,
      anchor: Rect.fromLTWH(origin.dx, origin.dy + size.height, size.width, 1),
      color: context.p.surface,
      elevation: Elevations.menu,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.r8),
      ),
      semanticLabel: 'قوائم إضافية',
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'groups',
          height: 40, // design-lint: ok (ارتفاع بند قائمة واتساب)
          padding: const EdgeInsets.symmetric(horizontal: Space.u16),
          child: Row(
            children: <Widget>[
              const Expanded(child: Text('المجموعات')),
              if (groups > 0) _UnreadPill(unread: groups, muted: false),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'new',
          height: 40, // design-lint: ok (ارتفاع بند قائمة واتساب)
          padding: const EdgeInsets.symmetric(horizontal: Space.u16),
          child: const Row(
            children: <Widget>[
              Expanded(child: Text('قائمة جديدة')),
              Icon(Icons.add_rounded, size: Sizes.iconSm),
            ],
          ),
        ),
        // زيادة على ك-٢ (اللي فيه عنصرين): إدارة القوائم — تغيير الاسم
        // والحذف. من غير البند ده الإدارة كانت على ضغطة مطولة على شريحة
        // السهم، وده مدخل مخفي محدش بيكتشفه.
        PopupMenuItem<String>(
          value: 'manage',
          height: 40, // design-lint: ok (ارتفاع بند قائمة واتساب)
          padding: const EdgeInsets.symmetric(horizontal: Space.u16),
          child: const Row(
            children: <Widget>[
              Expanded(child: Text('إدارة القوائم')),
              Icon(Icons.tune_rounded, size: Sizes.iconSm),
            ],
          ),
        ),
      ],
    );
    if (chosen == null || !mounted) return;
    if (chosen == 'groups') {
      setState(() {
        _customListId = null;
        _listFilter = ChatListFilter.groups;
        _showArchived = false;
      });
      return;
    }
    if (chosen == 'manage') {
      await _openListsSettings();
      return;
    }
    await _createCustomList();
  }

  /// مدة الرسائل المختفية بالعربي — نفس قيم السيرفر (`disappearingSeconds`).
  String _disappearingLabel(int seconds) => switch (seconds) {
        86400 => '٢٤ ساعة',
        604800 => '٧ أيام',
        7776000 => '٩٠ يوم',
        _ => 'مدة محددة',
      };

  /// «٩٩+» زي واتساب لما يعدّي ٩٩.
  String _countLabel(int count) =>
      count > 99 ? '${Ar.number(99)}+' : Ar.number(count);

  /// قسم نتايج البحث في نص الرسايل.
  List<Widget> _buildHitSection() {
    final texts = context.texts;
    final items = <Widget>[
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          context.spacing.lg, context.spacing.lg, context.spacing.lg, context.spacing.sm,
        ),
        child: Text(
          'رسايل فيها "${_hitsQuery}"',
          style: texts.labelMedium,
        ),
      ),
      // مجموعتين منفصلتين: النوع لوحده، والوقت لوحده. قبل كده كانوا في
      // Wrap واحد فـ«صوت» وقع وسط فلاتر الوقت والمستخدم مش فاهم إن دول
      // حاجتين مختلفين.
      Padding(
        padding: EdgeInsets.symmetric(horizontal: context.spacing.lg),
        child: _chipWrap(
          context,
          <Widget>[
            for (final entry in <String?, String>{
              null: 'الكل',
              'text': 'نص',
              'image': 'صور',
              'file': 'ملفات',
              'voice': 'صوت',
            }.entries)
              _hitChip(
                context,
                label: entry.value,
                selected: _hitsType == entry.key,
                onTap: () {
                  setState(() => _hitsType = entry.key);
                  unawaited(_runSearch(_hitsQuery));
                },
              ),
          ],
        ),
      ),
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          context.spacing.lg, context.spacing.xs, context.spacing.lg, 0,
        ),
        child: _chipWrap(
          context,
          <Widget>[
            for (final entry in <int, String>{
              0: 'أي وقت',
              1: 'اليوم',
              7: 'أسبوع',
              30: 'شهر',
            }.entries)
              _hitChip(
                context,
                label: entry.value,
                selected: _hitsDays == entry.key,
                onTap: () {
                  setState(() => _hitsDays = entry.key);
                  unawaited(_runSearch(_hitsQuery));
                },
              ),
          ],
        ),
      ),
    ];
    if (_hitsLoading) {
      items.add(Padding(
        padding: EdgeInsets.all(context.spacing.lg),
        child: const Center(child: CircularProgressIndicator()),
      ));
      return items;
    }
    if (_hitsUnavailable) {
      items.add(Padding(
        padding: EdgeInsets.all(context.spacing.lg),
        child: Text(
          'البحث في الرسايل مش متاح دلوقتي — جرّب تاني بعد شوية.',
          style: texts.bodySmall,
        ),
      ));
      return items;
    }
    if (_hits.isEmpty) {
      items.add(Padding(
        padding: EdgeInsets.all(context.spacing.lg),
        child: Text(_noHitsText(), style: texts.bodySmall),
      ));
      return items;
    }
    if (_hits.length >= _hitsCap) {
      items.add(Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          context.spacing.lg, context.spacing.xs, context.spacing.lg, 0,
        ),
        child: Text(
          'بيبان أول ${Ar.number(_hitsCap)} نتيجة — ضيّق البحث بكلمة أو فلتر '
          'عشان توصل للأقدم.',
          style: texts.bodySmall,
        ),
      ));
    }
    for (final hit in _hits) {
      // اسم المحادثة اللي في النتيجة: السيرفر بيرجّع chat_title، ولو جه
      // فاضي بنجيب الاسم من القايمة المحلية بنفس chatId، وبعدها بس
      // «محادثة». قبل كده الافتراضي كان على طول «محادثة» فكل النتايج
      // كانت بتبان بنفس الاسم.
      final ChatSummary? chat = _chatForHit(hit.chatId);
      final String serverTitle = hit.chatTitle.trim();
      final String localTitle =
          chat == null ? '' : chat.titleFor(widget.me.id).trim();
      final String name = serverTitle.isNotEmpty ? serverTitle : localTitle;
      items.add(ConstrainedBox(
        // نفس ارتفاع صف القايمة، والصورة في المقدمة زيها.
        constraints: const BoxConstraints(minHeight: Sizes.listTileMinHeight),
        child: ListTile(
          onTap: () => _openHit(hit),
          minVerticalPadding: 0,
          horizontalTitleGap: context.spacing.md,
          contentPadding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u10,
            Space.u16,
            Space.u10,
          ),
          // صورة المحادثة زي صف القايمة: صورة حقيقية، أو حرفين للجروب،
          // أو أيقونة شخص. من غير Hero: القايمة تحت ممكن تكون بتعرض نفس
          // المحادثة، والـtag المكرر بيرمي.
          // نفس أفاتار صف القايمة بالظبط: `RsAvatarSize.list` = 48dp
          // (`Sizes.listAvatar` من الـAPK). قبل كده كان `UserAvatar` لوحده
          // بـ`Sizes.avatarMd / 2` = ٥٢، فنتايج البحث كانت أفاتاراتها أكبر
          // من صفوف القايمة اللي فوقها في نفس اللستة.
          leading: ExcludeSemantics(
            child: RsAvatar.child(
              size: RsAvatarSize.list,
              name: name.isEmpty ? 'محادثة' : name,
              customChild: UserAvatar(
                uid: chat != null && !chat.isGroup
                    ? chat.otherUid(widget.me.id)
                    : null,
                chatId: chat != null && chat.isGroup ? chat.id : null,
                isGroup: chat?.isGroup ?? false,
                name: name.isEmpty ? 'محادثة' : name,
                path: chat == null
                    ? null
                    : (chat.isGroup
                        ? chat.photoUrl
                        : chat.otherAvatar(widget.me.id)),
                radius: Sizes.listAvatar / 2,
              ),
            ),
          ),
          title: Text(
            name.isEmpty ? 'محادثة' : name,
            style: texts.titleMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: HighlightedText(
            hit.senderName.isEmpty
                ? hit.snippet
                : '${hit.senderName}: ${hit.snippet}',
            query: _hitsQuery,
            style: texts.bodyMedium,
          ),
          trailing: SmartDateText(
            timestamp: hit.createdAt,
            style: WaListRowText.time.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
      ));
    }
    return items;
  }

  /// المحادثة المحلية اللي نتيجة البحث بتخصها — عشان الاسم والصورة.
  /// `_chats` فاضية قبل أول تحميل، فبنمشي على ليستة فاضية بدل ما نرمي.
  ChatSummary? _chatForHit(String chatId) {
    for (final chat in _chats ?? const <ChatSummary>[]) {
      if (chat.id == chatId) return chat;
    }
    return null;
  }

  Widget _chipWrap(BuildContext context, List<Widget> chips) {
    return Wrap(
      spacing: context.spacing.sm,
      runSpacing: context.spacing.xs,
      children: chips,
    );
  }

  /// chip فلتر واحد. الـlabel من غير سطر جديد ولا قص: «أسبوع» كانت
  /// بتطلع «أسوأ» لأن النص اتقص في الـchip.
  Widget _hitChip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    // شكل واتساب: pill بحدود هادية، والمختار بيتعبّى بلمسة أكسنت خفيفة
    // بدل التعبئة الكاملة وعلامة الصح.
    final accent = context.p.accent;
    // قارئ الشاشة كان بيقول الشرائح دي «checkbox» — والفلاتر مش مربعات
    // اختيار، دي اختيار واحد من مجموعة. البوابة بتعلّمها كزر مختار جوه
    // مجموعة، وبتشيل دلالات الـChoiceChip الداخلية اللي كانت بتقول
    // checkbox، وبتنقل فعل الضغط نفسه للـSemantics عشان قارئ الشاشة يقدر
    // يفعّلها.
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      // (ك-٦): الشريحة ارتفاعها 32، كبسولة كاملة، حد 1px، ونصها 13.33.
      child: SizedBox(
        height: WaChip.height,
        child: ChoiceChip(
          showCheckmark: false,
          // المختار: تعبئة زمردية واضحة، مش إطار رفيع. الإطار الرفيع
          // كان بيبان باهت على خلفية غامقة (ملاحظة المراجعة).
          side: selected
              ? BorderSide.none
              : BorderSide(
                  color: context.colors.border,
                  width: Sizes.borderWidth,
                ),
          backgroundColor: accent.withValues(alpha: 0),
          selectedColor: accent.withValues(alpha: Opacities.a25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadiusDirectional.circular(context.radii.pill),
          ),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          label: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: context.texts.labelMedium?.copyWith(
              fontSize: WaChip.fontSize,
              color: selected ? accent : context.colors.textSecondary,
              fontWeight: FontWeight.w400,
            ),
          ),
          // حشو مضبوط عشان الأربع شرائح يدخلوا **سطر واحد** على ٣٦٠dp:
          // بالحشو القديم (`spacing.sm` + حشو الـChoiceChip الافتراضي) كانوا
          // بيعدّوا العرض فيلفّوا سطرين، والسهم يفضل معلّق لوحده (شوف
          // test/chat_list_chip_width_test.dart). واتساب بيفضّل سطر واحد.
          padding: const EdgeInsets.symmetric(horizontal: Space.u4),
          labelPadding: const EdgeInsets.symmetric(horizontal: Space.u2),
          selected: selected,
      // التبديل بين الفلاتر: نقرة خفيفة (selectionClick)، مش نبضة.
          onSelected: (_) {
            AppHaptics.trigger(AppHaptic.selection);
            onTap();
          },
        ),
      ),
    );
  }

  /// سوايب الصف: يمين = أرشفة، شمال = كتم ٨ ساعات. الصف المثبّت مايتسحبش،
  /// والسوايب بيرجّع الصف مكانه بعد ما ينفّذ (مش dismiss).
  /// شريط التحديد المتعدد: عدد المحدد + إغلاق + الإجراءات الجماعية.
  ///
  /// «⋮» بيفتح شيت المحادثة المفردة لما يكون فيه صف واحد محدَّد بس — عشان
  /// خيارات زي «ثبّت» و«امسح المحادثة عندي» و«اخرج من المجموعة» تفضل
  /// موجودة بعد ما الضغطة المطولة بقت بتحدد.
  PreferredSizeWidget _selectionHeader(BuildContext context, AppPalette palette) {
    final chats = _selectedChats();
    return AppHeader(
      backgroundColor: palette.bg,
      title: '${Ar.number(_selectedIds.length)} محددة',
      scale: MediaQuery.textScalerOf(context).scale(1),
      titleStyle:
          WaHeaderText.title.copyWith(color: context.colors.textPrimary),
      titleBottomPadding: WaHeaderText.bottomPadding,
      leading: IconButton(
        tooltip: 'إلغاء التحديد',
        icon: const Icon(Icons.close_rounded),
        onPressed: _clearSelection,
      ),
      actions: <AppHeaderAction>[
        // الوضع مفتوح من «تحديد الدردشات» بقايمة فاضية: الأزرار بتتعطّل
        // لحد ما المستخدم يختار صف، بدل ما تدوس حاجة مابتعملش حاجة.
        AppHeaderAction(
          icon: Icons.done_all_rounded,
          tooltip: 'تحديد كمقروء',
          enabled: chats.isNotEmpty,
          onPressed: () => unawaited(_bulkMarkRead(chats)),
        ),
        AppHeaderAction(
          icon: _showArchived ? Icons.unarchive_outlined : Icons.archive_outlined,
          tooltip: _showArchived ? 'رجّعها للقايمة' : 'أرشفة',
          enabled: chats.isNotEmpty,
          onPressed: () => unawaited(_bulkArchive(chats)),
        ),
        AppHeaderAction(
          icon: Icons.notifications_off_outlined,
          tooltip: 'كتم',
          enabled: chats.isNotEmpty,
          onPressed: () => unawaited(_bulkMute(chats)),
        ),
        AppHeaderAction(
          icon: Icons.delete_outline_rounded,
          tooltip: 'حذف',
          enabled: chats.isNotEmpty,
          onPressed: () => unawaited(_bulkDelete(chats)),
        ),
        if (chats.length == 1)
          AppHeaderAction(
            icon: Icons.more_vert,
            tooltip: 'خيارات المحادثة',
            onPressed: () => unawaited(_showChatActions(chats.first)),
          ),
      ],
    );
  }

  List<ChatSummary> _selectedChats() => <ChatSummary>[
        for (final chat in _chats ?? const <ChatSummary>[])
          if (_selectedIds.contains(chat.id)) chat,
      ];

  void _toggleSelect(ChatSummary chat) {
    setState(() {
      if (!_selectedIds.remove(chat.id)) {
        _selectedIds.add(chat.id);
        _selectMode = true;
      }
      // آخر صف اتشال: الوضع بيقفل زي واتساب، وإلا شريط التحديد يفضل فاضي
      // وأزراره مالهاش معنى.
      if (_selectedIds.isEmpty) _selectMode = false;
    });
  }

  void _clearSelection() {
    if (_selectedIds.isEmpty && !_selectMode) return;
    setState(() {
      _selectedIds.clear();
      _selectMode = false;
    });
  }

  /// قراءة: نفس نداء الصف الواحد لكل محادثة عليها غير مقروء.
  Future<void> _bulkMarkRead(List<ChatSummary> chats) async {
    var done = 0;
    for (final chat in chats) {
      if (_unreadOf(chat) <= 0) continue;
      try {
        await widget.repository.markRead(chatId: chat.id, seq: chat.seq);
        done++;
        // **مفيش [_forgetClearedPreview] هنا.** «قراءة الكل» بتعلّم مقروء
        // بس؛ النداء ده بيمسح معاينة الكاش ويسجّل `cleared_seq` محليًا —
        // يعني محادثة المستخدم تفضل فاضية بعد ما يدوس «قراءة الكل».
        // التفضية مكانها مسح المحادثة ([_clearChat]) مش القراءة.
      } catch (_) {
        // محادثة فشلت ما توقفش الباقي.
      }
    }
    if (!mounted) return;
    _clearSelection();
    _toast(done == 0 ? 'مفيش حاجة غير مقروءة' : 'اتعلّمت مقروءة');
    await _load(silent: true);
  }

  /// أرشفة: بيخرجوا من القايمة الرئيسية ويروحوا للأرشيف.
  Future<void> _bulkArchive(List<ChatSummary> chats) async {
    final target = !_showArchived;
    for (final chat in chats) {
      await _setArchived(chat, target, quiet: true);
    }
    if (!mounted) return;
    _clearSelection();
    // الشكل اتغيّر في السطر خلاص (الرايات اتحدّثت)، فمفيش إعادة تحميل
    // بترجّع الصفوف تاني.
    _toast(target
        ? '${Ar.number(chats.length)} محادثة اتأرشفت'
        : '${Ar.number(chats.length)} محادثة رجعت للقايمة');
  }

  /// كتم جماعي: ٨ ساعات — نفس مدة السحب، و«دائماً» لسه من شيت المحادثة.
  Future<void> _bulkMute(List<ChatSummary> chats) async {
    for (final chat in chats) {
      await _muteChat(chat, const Duration(hours: 8), // design-lint: ok (مدة كتم)
          quiet: true);
    }
    if (!mounted) return;
    _clearSelection();
    _toast('${Ar.number(chats.length)} محادثة اتكتمت');
  }

  /// حذف جماعي: تأكيد واحد للكل، وبعدين مسح عندي لكل محادثة.
  Future<void> _bulkDelete(List<ChatSummary> chats) async {
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(chats.length == 1
            ? 'تمسح المحادثة؟'
            : 'تمسح ${Ar.number(chats.length)} محادثات؟'),
        content: const Text(
            'الرسايل هتختفي من عندك انت بس. الطرف التاني هيفضل شايفها.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'امسح',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    for (final chat in chats) {
      try {
        await widget.repository.clearChat(chat.id);
        if (chat.seq > 0) {
          try {
            await widget.repository.markRead(chatId: chat.id, seq: chat.seq);
          } catch (_) {
            // الشارة هتختفي مع أول فتحة.
          }
        }
      } catch (_) {
        // محادثة فشلت ما توقفش الباقي.
      }
    }
    if (!mounted) return;
    _clearSelection();
    _toast('اتمسحت');
    await _load(silent: true);
  }

  /// آخر صف مثبَّت في القايمة (اللي بعده مش مثبَّت)؟
  bool _isPinnedBoundary(List<ChatSummary> visible, int index) {
    final bool pinnedHere = _flags[visible[index].id]?.pinned ?? false;
    if (!pinnedHere || index + 1 >= visible.length) return false;
    return !(_flags[visible[index + 1].id]?.pinned ?? false);
  }

  Widget _swipeable(ChatSummary chat, Widget row) {
    // وضع التحديد: مفيش سحب. السحب كان هيأرشف صف وانت بتحدد صفوف.
    if (_selecting) return row;
    final pinned = _flags[chat.id]?.pinnedAt != null;
    return Dismissible(
      key: ValueKey<String>('swipe-${chat.id}'),
      direction: pinned ? DismissDirection.none : DismissDirection.horizontal,
      // في RTL: السحب لليمين = endToStart، وللشمال = startToEnd.
      background: Container(
        color: context.colors.card,
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 0, 0),
        child: const Icon(Icons.volume_off_rounded),
      ),
      secondaryBackground: Container(
        color: context.colors.card,
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u0, Space.u0, Space.u24, Space.u0),
        child: const Icon(Icons.archive_outlined),
      ),
      confirmDismiss: (DismissDirection direction) async {
        if (direction == DismissDirection.endToStart) {
          // سحب لليمين = أرشفة في القايمة الرئيسية، ورجوع للقايمة في الأرشيف.
          // كان `true` ثابتة، فالسحب في شاشة الأرشيف كان بيعيد الأرشفة
          // والتوست يقول «اتأرشفت» والمحادثة تفضل مكانها.
          await _setArchived(chat, !_showArchived);
        } else {
          // سحب للشمال = كتم ٨ ساعات.
          await _muteChat(chat, const Duration(hours: 8)); // design-lint: ok (مدة كتم)
        }
        return false;
      },
      child: row,
    );
  }

  /// سطر المعاينة لما فيه مسودة: كلمة «مسودة» بلون العلامة، ونص المسودة
  /// بلون السطر العادي — عشان يبان إن ده مش آخر رسالة.
  /// سطر المعاينة مع علامة آخر رسالة قبله (زي واتساب).
  ///
  /// العلامة بتتقص مع النص: `Expanded` على النص و`Flexible` على العلامة،
  /// فالصف مايفيضش على الشاشات الضيقة.
  /// شاتات اتطبع لها سطر التشخيص مرة واحدة (تشخيص مؤقت).
  final Set<String> _tickDiag = <String>{};

  Widget _tickedSubtitle(
    String subtitle,
    ChatLastMessageTick tick,
    int unread,
  ) {
    // زي واتساب: ⏱ بتتبعت · ✓ واحدة = اتبعتت · ✓✓ رمادي = اتوصلت ·
    // ✓✓ أزرق = اتقريت.
    final bool pending = tick == ChatLastMessageTick.pending;
    final bool doubleTick = tick == ChatLastMessageTick.read ||
        tick == ChatLastMessageTick.delivered;
    final bool read = tick == ChatLastMessageTick.read;
    // **نفس لون الفقاعة بالحرف.** كان `colors.primary` — والـprimary في
    // التطبيق **أخضر** (#21C063)، فالقايمة كانت بتقول «اتقريت» بالأخضر
    // والفقاعة تقولها بالأزرق (#53BDEB): شاشتين بلونين لحالة واحدة.
    // `statusRead` هو نفس الثابت اللي الفقاعة بتقرا منه
    // (`chat_screen.dart` و`chat_bubble_core.dart`)، فمفيش رقم جديد هنا.
    final Color color =
        read ? AppChatColors.of(context).statusRead : context.colors.textSecondary;
    return Row(
      mainAxisSize: MainAxisSize.max,
      children: <Widget>[
        Icon(
          pending
              ? Icons.schedule_rounded
              : (doubleTick ? Icons.done_all_rounded : Icons.done_rounded),
          size: Sizes.iconSm,
          color: color,
        ),
        const SizedBox(width: Space.u4),
        Expanded(
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: WaListRowText.subtitle.copyWith(
              color: unread > 0
                  ? context.colors.textPrimary
                  : context.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _draftSubtitle(String draft, int unread) {
    final TextStyle style = WaListRowText.subtitle.copyWith(
      color: unread > 0
          ? context.colors.textPrimary
          : context.colors.textSecondary,
    );
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(
            text: 'مسودة: ',
            style: style.copyWith(
              color: context.colors.accentGold,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: draft),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  Widget _buildTile(ChatSummary chat) {
    ChatListScreen.debugRowBuilds++;
    final texts = context.texts;
    final scheme = context.colors;

    final title = chat.titleFor(widget.me.id);
    final saved = SavedChat.isSaved(chat, widget.me.id);
    final String draft = (_drafts[chat.id] ?? '').trim();
    final ChatPreviewOverride? local = _localPreviews[chat.id];
    final subtitle = chatListSubtitle(
      chat: chat,
      meId: widget.me.id,
      saved: saved,
      draft: draft,
      // الكاش المحلي بيعرف حاجات السيرفر ما يعرفهاش (رسالة مخفية
      // «حذف عندي»، أو رسالة لسه ما وصلتش للصف) — لو عنده بديل، هو الصح.
      local: local,
    );

    // علامة آخر رسالة: ⏱ لسه بتتبعت · ✓ اتبعتت · ✓✓ رمادي اتوصلت ·
    // ✓✓ أزرق اتقريت. بتظهر بس لو آخر رسالة منّي — نفس واتساب.
    //
    // الرسالة المستنية مش في صف السيرفر بعد، فبنقول للعلامة مرسل
    // المعاينة المعروضة (الكاش المحلي) مش `last_sender_id` القديم.
    final Set<String> pendingIds = widget.pendingChatIds ?? _pendingChatIds;
    final ChatLastMessageTick tick = chat.lastMessageTickFor(
      widget.me.id,
      pending: pendingIds.contains(chat.id),
      previewSenderId: local?.senderId,
    );
    // تشخيص مؤقت (بيتشال بعد القياس): القيم الخام اللي العلامة بتتحسب منها.
    // مرة واحدة لكل شات في الجلسة عشان اللوج ما يغرقش.
    if (_tickDiag.add(chat.id)) {
      ChatMemberInfo? other;
      for (final ChatMemberInfo m in chat.members) {
        if (m.userId != widget.me.id) {
          other = m;
          break;
        }
      }
      debugPrint('[tick] id=${chat.id} lastSender=${chat.lastSenderId} '
          'me=${widget.me.id} seq=${chat.seq} '
          'read=${other?.lastReadSeq} delivered=${other?.lastDeliveredSeq} '
          'members=${chat.members.length} fromCache=$_rowsFromCache tick=$tick');
    }
    final unread = _unreadOf(chat);
    final isMuted = _flags[chat.id]?.muted ?? false;
    final isPinned = _flags[chat.id]?.pinned ?? false;

    // الأفاتار من المكتبة: صورة حقيقية للطرف التاني أو للجروب، والمحفوظات
    // بأيقونة كتاب على نفس الدايرة. الحلقة والنقطة مش مستخدمة هنا عشان
    // الشكل ما يتغيرش.
    final Widget leading = saved
        ? RsAvatar.child(
            size: RsAvatarSize.list,
            name: title,
            customChild: ColoredBox(
              color: scheme.primary.withValues(alpha: 0.12), // design-lint: ok — شفافية خلفية أيقونة محفوظة، مش حركة
              child: Center(
                child: Icon(
                  Icons.bookmark_rounded,
                  color: scheme.primary,
                  size: Sizes.avatarMd / 2,
                ),
              ),
            ),
          )
        : Hero(
            tag: 'chat_avatar_${chat.id}',
            // الصورة ديكور: الاسم مكتوب جنبها في نفس الصف، فقارئ الشاشة
            // مالوش لازمة يسمعها مرتين.
            child: ExcludeSemantics(
              child: RsAvatar.child(
                size: RsAvatarSize.list,
                // الاسم هنا كمان: RsAvatar بيرسم خلفيته من اللوحة، فلو
                // الطفل ماوصلش (صورة بتتحمّل) مايبقاش فيه دايرة رمادية
                // فاضية تحته.
                name: title,
                customChild: UserAvatar(
                  uid: chat.isGroup ? null : chat.otherUid(widget.me.id),
                  chatId: chat.isGroup ? chat.id : null,
                  isGroup: chat.isGroup,
                  name: title,
                  path: chat.isGroup ? chat.photoUrl : chat.otherAvatar(widget.me.id),
                  radius: Sizes.avatarMd / 2,
                ),
              ),
            ),
          );

    // الصف من المكتبة: نفس اللمسة، ونفس الضغطة المطولة، ونفس الشارة —
    // بس الشكل من مكان واحد.
    return _swipeable(chat, RsListTile(
      // في وضع التحديد: الدوسة بتزوّد/تشيل من التحديد بدل ما تفتح الشات.
      onTap: () => _selecting ? _toggleSelect(chat) : _open(chat),
      // الضغطة المطولة بتبدأ التحديد المتعدد (زي واتساب أندرويد).
      // خيارات المحادثة المفردة بقت في ⋮ اللي في شريط التحديد.
      onLongPress: () => _toggleSelect(chat),
      // كليك يمين على الصف (ماوس/ويب): قائمة الصف (ك-١) عند مكان المؤشر،
      // زي واتساب ويب — نفس القائمة اللي ⋮ بيفتحها لما يكون فيه صف
      // واحد محدَّد، فمفيش نسختين منها.
      onSecondaryTap: (Offset position) => unawaited(_showChatActions(
            chat,
            anchor: Rect.fromLTWH(position.dx, position.dy, 1, 1),
          )),
      // وصلت رسالة في المحادثة دي: الصف بيتلوّن بلون الإبراز.
      // المختار في وضع التحديد ليه لون التحديد، وهو الأهم.
      backgroundColor: _selectedIds.contains(chat.id)
          ? context.colors.primary.withValues(alpha: Opacities.a16)
          : (_flashChatIds.contains(chat.id)
              ? context.colors.unreadHighlightBg
              : null),
      // شارة غير المقروء مكانها تحت الوقت على شمال الصف (سكرين شوت
      // المستخدم) — مش على الأفاتار. بقت في العمود اللي في `trailing`.
      leading: leading,
      gap: Space.u16,
      // المواصفة: fromSTEB(16,10,16,10) وارتفاع 76 على الأقل.
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u10,
        Space.u16,
        Space.u10,
      ),
      minHeight: Sizes.listTileMinHeight,
      // النص الكبير ما يتقصّش: السقف بيتشال في صف المحادثة.
      maxHeight: double.infinity,
      title: title,
      titleStyle: WaListRowText.title.copyWith(color: texts.titleMedium?.color),
      // الكلمة المطابقة في اسم الدردشة بتتلوّن أخضر (ك-٣) — نفس تظليل نص
      // الرسالة بس باللون، مش بخلفية.
      titleWidget: (_searching && _searchText.value.trim().isNotEmpty)
          ? _highlightedTitle(title, _searchText.value.trim())
          : null,
      // المسودة: «مسودة:» بلون العلامة ووزن أعلى (زي واتساب) بدل ما تكون
      // نص عادي ملزوق في آخر الرسالة.
      subtitle: draft.isEmpty && tick == ChatLastMessageTick.none
          ? subtitle
          : null,
      subtitleWidget: draft.isNotEmpty
          ? _draftSubtitle(draft, unread)
          : (tick == ChatLastMessageTick.none
              ? null
              : _tickedSubtitle(subtitle, tick, unread)),
      subtitleStyle: WaListRowText.subtitle,
      subtitleColor: unread > 0
          ? context.colors.textPrimary
          : context.colors.textSecondary,
      // العمود الشمال: الوقت فوق، وتحته الدبوس وشارة غير المقروء
      // (سكرين شوت المستخدم: الشارة دايرة خضرا بالأرقام تحت الوقت).
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        // في واتساب العربي الصف من اليمين للشمال والوقت/التاريخ على أقصى
        // الشمال (end في RTL) — ده السلوك المطابق، مش عيب. اللي بيخليه
        // يبان بعيد هو إن القايمة بتتمط لعرض المتصفح كله على الشاشات
        // العريضة. (رجّعت end بعد ما جرّبت start بناءً على تشخيص غلط.)
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          // سطر الوقت: أيقونة المؤقّت (لو المحادثة عليها رسايل مختفية)
          // وأيقونة الكتم جنب الوقت — زي واتساب. الاتنين بيتحطوا **قبل**
          // الوقت مش تحت بعض، عشان الصف ما يتزنقش لما يبقوا موجودين مع
          // بعض (محادثة مكتومة وعليها مؤقّت).
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (chat.disappearingSeconds > 0)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: Space.u4),
                  child: Tooltip(
                    message:
                        'الرسايل بتختفي بعد ${_disappearingLabel(chat.disappearingSeconds)}',
                    child: Icon(
                      Icons.timer_outlined,
                      key: Key('chat-timer-${chat.id}'),
                      size: Sizes.iconXs,
                      color: unread > 0
                          ? context.p.accent
                          : context.colors.textSecondary,
                    ),
                  ),
                ),
              if (isMuted)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: Space.u4),
                  child: Icon(
                    Icons.volume_off_rounded,
                    key: Key('chat-muted-${chat.id}'),
                    size: Sizes.iconXs,
                    color: context.colors.textDisabled,
                  ),
                ),
              SmartDateText(
                timestamp: chat.lastMessageAt,
          style: WaListRowText.time.copyWith(
            // طابع الوقت للمحادثة المقروءة كان رمادي فاتح (تباين 1.76:1
            // في الوضع الفاتح). الرمادي الغامق ده بيوصل 4.5+ على
            // الخلفية الفاتحة، وغير المقروء بيفضل بلون العلامة.
            color: unread > 0
                ? context.p.accent
                : (Theme.of(context).brightness == Brightness.dark
                    ? context.colors.textSecondary
                    : const Color(0xFF5F6B66)), // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
            fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w500,
              // ممنوع tabularFigures هنا: على الويب بتستبدل الأرقام
              // العربية-هندية بحروف من مجموعة تانية في خط Cairo،
              // فالتوقيت بيطلع «IV:··» بدل «١٧:٠٠».
            ),
          ),
            ],
          ),
          const SizedBox(height: Space.u4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (unread > 0)
                _UnreadPill(
                  // مفتاح ثابت للتستات: الشارة بتتقرا بالـid بدل ما نلمس
                  // صفوف الواجهة (finder هشّ كان بيرجّع وقت الرسالة بدالها).
                  key: ValueKey<String>('unread_badge_${chat.id}'),
                  unread: unread,
                  muted: isMuted,
                ),
              if (isPinned)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: unread > 0 ? Space.u4 : 0,
                  ),
                  child: Icon(
                    Icons.push_pin_rounded,
                    key: Key('chat-pin-${chat.id}'),
                    size: Sizes.iconXs,
                    // رمادي زي واتساب: الدبوس علامة ترتيب، مش علامة تنبيه.
                    color: context.colors.textSecondary,
                  ),
                ),
            ],
          ),
        ],
      ),
    ));
  }

  /// شريط البحث اللي تحت الهيدر (فريم ٠٠٢): كبسولة بلون حقل الكتابة،
  /// أيقونة بحث على البداية ونص «ابحث». دوسة واحدة بتفتح وضع البحث
  /// الموجود (نفس `_toggleSearch`)، فالشريط ده مدخل مش حقل تاني.
  Widget _searchBarRow() {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u12,
        0,
        Space.u12,
        Space.u8,
      ),
      child: Semantics(
        button: true,
        label: 'ابحث',
        // النص «ابحث» جوه الشريط بيعلن نفسه كمان، فقارئ الشاشة كان بيقول
        // «ابحث ابحث». الاسم اللي فوق كفاية.
        excludeSemantics: true,
        child: Material(
          color: context.colors.card,
          // كبسولة عن قصد (قاعدة الاستدارة): 12 للأزرار اللي بتحمل نص،
          // وكبسولة للأيقونة والشيبس والحبوب. شريط البحث حبّة مش زرار نص
          // — وواتساب بيسيبه كبسولة كمان.
          // حد شعرة واحد: هو اللي بيدي إحساس «سطح» بدل «بقعة لون».
          // اللون من الباليت (#14FFFFFF) مش قيمة مكتوبة هنا.
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.pill),
            side: BorderSide(
              color: context.colors.border,
              width: Sizes.borderWidth,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('chat_search_bar'),
            onTap: _toggleSearch,
            child: SizedBox(
              height: 40, // design-lint: ok (فريم ٠٠٢: شريط البحث ~40)
              child: Row(
                children: <Widget>[
                  const SizedBox(width: Space.u12),
                  Icon(
                    Icons.search_rounded,
                    size: Sizes.iconSm,
                    color: context.colors.textSecondary,
                  ),
                  const SizedBox(width: Space.u8),
                  Text(
                    'ابحث',
                    style: context.typography.body.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// شاشة قصيرة (موبايل أفقي 568×320، أو نافذة صغيرة): الهيدر وشريط
  /// البحث والتاب بار بياكلوا كل الارتفاع، والقايمة كانت بتطلع بارتفاع
  /// صفر. في الوضع ده بنشيل شرائح الفلترة (أقل عنصر أساسي) وبنقلّل الحشو
  /// السفلي بتاع الزر العائم.
  bool get _tight => MediaQuery.sizeOf(context).height < 480;

  /// اختصارات لوحة المفاتيح على قائمة الدردشات.
  ///
  /// القايمة في شاشة «اختصارات لوحة المفاتيح» هي نفس اللي هنا بالحرف:
  /// أي سطر هناك له اختصار شغّال هنا، وأي اختصار هنا مكتوب هناك.
  Map<ShortcutActivator, VoidCallback> _shortcutBindings() =>
      <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.slash,
            control: true, alt: true): _toggleSearch,
        // بديل سريع زي واتساب ويب الجديد: Ctrl/Cmd+K.
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _toggleSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _toggleSearch,
        // Alt + ↓/↑ للتنقل بين المحادثات.
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true):
            () => unawaited(_openRelativeChat(1)),
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
            () => unawaited(_openRelativeChat(-1)),
        const SingleActivator(LogicalKeyboardKey.keyN,
            control: true, alt: true): () {
          if (!_busy) _showNewChatSheet();
        },
        const SingleActivator(LogicalKeyboardKey.comma,
            control: true, alt: true): () => unawaited(_openSettings()),
        const SingleActivator(LogicalKeyboardKey.bracketRight,
                control: true,
                alt: true,
                shift: true): () => unawaited(_openRelativeChat(1)),
        const SingleActivator(LogicalKeyboardKey.bracketLeft,
                control: true,
                alt: true,
                shift: true): () => unawaited(_openRelativeChat(-1)),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_searching) _toggleSearch();
        },
      };

  /// الدردشة اللي بعد/قبل الحالية بنفس ترتيب القايمة المعروضة.
  Future<void> _openRelativeChat(int delta) async {
    final List<ChatSummary> visible =
        _filtered(_chats ?? const <ChatSummary>[]);
    if (visible.isEmpty) return;
    final int base = _shortcutChatIndex < 0
        ? (delta > 0 ? -1 : 0)
        : _shortcutChatIndex.clamp(0, visible.length - 1);
    final int next = (base + delta) % visible.length;
    _shortcutChatIndex = next < 0 ? next + visible.length : next;
    await _open(visible[_shortcutChatIndex]);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        // الرجوع النظامي بيقفل الوضع المفتوح (تحديد متعدد / بحث / أرشيف)
        // قبل ما يخرج من الشاشة. الشاشة دي هي جذر التطبيق ومفيش فوقها
        // route تاني: قبل كده كان زر الرجوع بيخرج من التطبيق والمستخدم
        // لسه في نص وضع — نفس العطل في كل الأوضاع التلاتة، مش في البحث بس.
        canPop: !_searching && !_selecting && !_showArchived,
        onPopInvokedWithResult: (bool didPop, Object? result) {
          if (didPop) return;
          if (_selecting) {
            _clearSelection();
            return;
          }
          if (_searching) {
            _toggleSearch();
            return;
          }
          if (_showArchived) setState(() => _showArchived = false);
        },
        child: _buildScreen(context),
      );

  Widget _buildScreen(BuildContext context) {
    final chats = _chats;
    // خلفية القائمة = خلفية الثيم (#0B141A) زي home في واتساب
    // (`root_view` في `0x7f0e0ba0` بياخد `?0x7f0409d8`).
    final palette = context.p;
    return KeyboardShortcutScope(
      bindings: _shortcutBindings(),
      child: Scaffold(
        backgroundColor: palette.bg,
      // هيدر التطبيق الواحد بدل AppBar خاص: نفس الشكل في كل الشاشات.
      appBar: _selecting
          ? _selectionHeader(context, palette)
          : AppHeader(
        backgroundColor: palette.bg,
        title: _showArchived
            ? 'المؤرشفة'
            : _tab == 1
                ? 'التحديثات'
                : _tab == 2
                    ? 'المكالمات'
                    : 'Kokly',
        // العنوان بنفس مقاس `toolbar_logo_text` في الـAPK (23.5sp).
        // البار بيكبر مع تكبير نص النظام (نفس اللي شاشات تانية بتعمله)،
        // وإلا حقل البحث على ٣٢٠×١.٣ بيفيض ٤px في الفريم الانتقالي.
        scale: MediaQuery.textScalerOf(context).scale(1),
        titleStyle: WaHeaderText.title.copyWith(color: context.colors.textPrimary),
        titleBottomPadding: WaHeaderText.bottomPadding,
        search: _searching
            ? AppHeaderSearch(
                controller: _searchQuery,
                onClose: _toggleSearch,
                hintText: 'دوّر على محادثة أو رسالة',
                onChanged: (String value) {
                  _searchText.value = value;
                  _scheduleSearch();
                },
              )
            : null,
        // الهيدر: كاميرا + ⋮ بس (فريم ٠٠٢). البحث بقى شريط تحت الهيدر.
        actions: <AppHeaderAction>[
          // زرار الأرشيف بيظهر بس لما يكون فيه حاجة مؤرشفة (أو انت جواه).
          if (_tab == 0 && (_showArchived || _archivedCount > 0))
            AppHeaderAction(
              // **أيقونة رجوع، مش إلغاء أرشفة.** الزرار ده بيقلب العرض بين
              // القايمة والأرشيف — مش بيرجّع محادثة. أيقونة `unarchive`
              // ونص «رجّعها للقايمة» كانوا بيوعدوا بفعل تاني خالص.
              icon: _showArchived ? Icons.arrow_forward : Icons.archive_outlined,
              tooltip: _showArchived ? 'رجوع' : 'المؤرشفة',
              onPressed: () => setState(() => _showArchived = !_showArchived),
            ),
          // بديل الزر العائم في الأفقي: نفس الفعل، في الهيدر، من غير ما
          // يغطّي أي صف.
          if (_tab == 0 && _tight && !_selecting)
            AppHeaderAction(
              icon: Icons.chat_rounded,
              tooltip: 'محادثة جديدة',
              onPressed: () {
                if (!_busy) _showNewChatSheet();
              },
            ),
          if (_tab == 0)
            AppHeaderAction(
              icon: Icons.photo_camera_outlined,
              tooltip: 'الكاميرا',
              onPressed: () => Navigator.of(context).push(
                AppPageRoute<void>(
                  builder: (_) => CameraScreen(
                    repository: widget.repository,
                    me: widget.me,
                  ),
                ),
              ),
            ),
          // الإعدادات: أيقونة في الهيدر بدل بند في قائمة ⋮ (زي واتساب
          // ويب اللي بيحط الترس بره القائمة). بعد ما القائمة بقت ٦ بنود زي
          // واتساب، الأيقونة دي هي الطريق الوحيد للإعدادات.
          AppHeaderAction(
            icon: Icons.settings_outlined,
            tooltip: 'الإعدادات',
            onPressed: () => unawaited(_openSettings()),
          ),
          AppHeaderAction(
            key: _overflowKey,
            icon: Icons.more_vert,
            tooltip: 'خيارات',
            onPressed: () => unawaited(_openListMenu()),
          ),
        ],
      ),
      // الزر العائم: مكوّن واحد للعائم في التطبيق (`AppFab`) — ٥٦dp،
      // استدارة ١٦، خلفية كارت، حد ذهبي رفيع، أيقونة ذهبية، وتوهج ذهبي.
      // في الأفقي (ارتفاع < 480) الزر العائم بيقع في نص القايمة (الـ
      // viewport ١٢٠px) ويغطّي صف محادثة، فبيتحوّل لأيقونة في الهيدر.
      floatingActionButton: (_tab != 0 || _selecting || _tight)
          ? null
          : AppFab(
              label: 'محادثة جديدة',
              icon: Icons.chat_rounded,
              innerKey: const Key('new_chat_fab'),
              onPressed: _busy ? null : _showNewChatSheet,
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (int i) => setState(() {
          _tab = i;
          _showArchived = false;
          if (_searching) _toggleSearch();
          // الرجوع لتبويب «الدردشات» بيرجّع الفلتر «الكل» دايمًا.
          // قبل كده كان بيرجّعه بس لو الفلتر فاضي، فـ«المفضلة» كانت تفضل
          // مفعّلة بعد الرجوع من «المكالمات» — والمستخدم يفتكر إن قائمته
          // ناقصة. التبويب هو نقطة البداية، فيبدأ من غير فلتر.
          if (i == 0 && _listFilter != ChatListFilter.all) {
            _listFilter = ChatListFilter.all;
          }
        }),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'الدردشات',
          ),
          NavigationDestination(
            icon: Icon(Icons.donut_large_outlined),
            selectedIcon: Icon(Icons.donut_large),
            label: 'التحديثات',
          ),
          NavigationDestination(
            icon: Icon(Icons.call_outlined),
            selectedIcon: Icon(Icons.call),
            label: 'المكالمات',
          ),
        ],
      ),
      body: _tab == 1
          ? StatusPage(
              repository: _statuses,
              me: widget.me,
              refreshTick: _statusTick,
            )
          : _tab == 2
              ? const CallHistoryScreen(showBack: false)
              // عمود بعرض أقصى ومتوسّط على الشاشات العريضة: على ١٢٨٠
              // كان العنوان في أقصى اليمين وأزرار الهيدر في أقصى الشمال،
              // والصفوف مفرودة على العرض كله. نفس قاعدة عمود المحادثة
              // وعمود الإعدادات (`Layout.maxWidthList`).
              //
              // على الموبايل العرض أقل من السقف، فالـConstrainedBox مش
              // بيأثر خالص.
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: Layout.maxWidthList,
                    ),
                    child: Column(
        children: <Widget>[
          // شريط التحديث الهادي: بيظهر بس لو فيه نسخة أحدث، ومش بيمنع
          // استخدام التطبيق.
          UpdateBanner(
            onOpen: _openUpdate,
            onDismiss: (update) async {
              await UpdatePrefs().dismiss(update.build);
              UpdateNotice.clear();
            },
          ),
          // فريم ٠٠٢: البحث شريط تحت الهيدر، مش أيقونة في الهيدر.
          //
          // كان فيه شريطين: واحد من `_searchBarRow` (اللي التستات بتدوس
          // عليه بمفتاح `chat_search_bar`) وواحد تاني مكتوب هنا بالإيد.
          // المستخدم كان بيشوف شريطين بحث فوق بعض. المكرر اتشال.
          // وفي وضع التحديد الشريط والشرائح بيتشالوا: انت بتختار صفوف.
          if (!_searching && !_showArchived && !_selecting) _searchBarRow(),
          // شريط «مفيش نت» الرفيع تحت الهيدر (صف ٤١).
          const OfflineStrip(),
          // شرائح الفلتر: «الكل» + الشرائح اللي المستخدم سايبها من الإعدادات.
          //
          // المصدر `ChatListsPrefs`: إطفاء شريحة أو تغيير ترتيبها من شاشة
          // «القوائم» بيبان هنا فورًا، والقايمة بتفضل شغالة على نفس الفلتر
          // لو الشريحة لسه ظاهرة.
          // الشرائح بتفضل ظاهرة في وضع الأرشيف كمان، وإلا المستخدم
          // بيدخل الأرشيف ومفيش شريحة «الكل» يرجع بيها.
          if (!_searching && !_selecting && !_tight)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u8, Space.u16, Space.u4),
              child: ValueListenableBuilder<List<ChatListChip>>(
                valueListenable: ChatListsPrefs.instance.chips,
                builder: (BuildContext context,
                    List<ChatListChip> visibleChips, Widget? _) {
                  // لو الفلتر الحالي على شريحة اتشالت، بنرجع لـ«الكل» بدل ما
                  // القايمة تفضل مفلترة على شريحة مش موجودة على الشاشة.
                  if (_listFilter != ChatListFilter.all &&
                      !visibleChips.contains(_chipFor(_listFilter))) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _listFilter != ChatListFilter.all) {
                        setState(() => _listFilter = ChatListFilter.all);
                      }
                    });
                  }
                  // صف أفقي بيتسحب: الشرائح + «+» في سطر واحد. الـWrap
                  // كان بينزّل «+» لسطر تاني أول ما العدّادات تكبر.
                  // «+» مثبّت بره الصف اللي بيتسحب: على ٣٢٠ عرض الشرائح
                  // مش بتدخل سطر واحد، فكان بيفضل بره الشاشة — يعني مفيش
                  // طريق لشاشة «القوائم» خالص. الشرائح نفسها لسه بتتسحب.
                  final List<Widget> chips = <Widget>[
                      _hitChip(context,
                          label: 'الكل',
                          // في وضع الأرشيف «الكل» مش محدّد: القايمة المعروضة
                          // هي المؤرشفة، مش كل المحادثات.
                          selected: !_showArchived &&
                              _customListId == null &&
                              _listFilter == ChatListFilter.all,
                          onTap: () => setState(() {
                            _listFilter = ChatListFilter.all;
                            _customListId = null;
                            _showArchived = false;
                          })),
                      for (final ChatListChip chip in visibleChips) ...<Widget>[
                        _hitChip(context,
                            label: _chipLabel(chip),
                            selected: !_showArchived &&
                                _listFilter == _filterFor(chip),
                            onTap: () => setState(() {
                              _listFilter = _filterFor(chip);
                              _customListId = null;
                              _showArchived = false;
                            })),
                      ],
                      // القوائم المخصصة: كل قائمة شريحة، ومحتواها الفلتر.
                      for (final ChatCustomList list
                          in ChatCustomListsStore.instance.lists.value) ...<Widget>[
                        _hitChip(context,
                            label: list.name,
                            selected: !_showArchived && _customListId == list.id,
                            onTap: () => setState(() {
                              _customListId = list.id;
                              _listFilter = ChatListFilter.all;
                              _showArchived = false;
                            })),
                      ],
                      // «الأرشيف»: شريحة عرض، مش إجراء. قبل كده المكان
                      // الوحيد كان أيقونة في الهيدر بتظهر بس لما يكون فيه
                      // مؤرشفة، فالمستخدم كان بيؤرشف محادثة ومش لاقي طريق
                      // يرجّعها. الشريحة بتظهر لما يبقى فيه مؤرشفة أو لما
                      // تكون في وضع الأرشيف نفسه.
                      if (_showArchived || _archivedCount > 0) ...<Widget>[
                        _hitChip(context,
                            label: 'الأرشيف',
                            selected: _showArchived,
                            onTap: () => setState(() {
                                  _showArchived = true;
                                  _listFilter = ChatListFilter.all;
                                })),
                      ],
                  ];
                  return Row(
                    children: <Widget>[
                      Expanded(
                        // الشرائح بتلفّ بدل ما تتقصّ.
                        //
                        // قبل كده كان صف أفقي بيتسحب: آخر شريحة بتتقصّ عند
                        // حرف الشاشة. على ٣٦٠dp «المجموعات» كانت بتظهر
                        // ٢٣px بس من أصل عرضها — النص مقروء في شجرة الـa11y
                        // ومقطوع للعين، والسحب مكانش بيبان كإن فيه حاجة
                        // مستخبية. `Wrap` بيسيب كل شريحة بعرض نصها كامل،
                        // ولو الأربعة مش داخلين سطر بينزلوا سطر تاني.
                        // التست: test/chat_list_chip_width_test.dart.
                        child: Wrap(
                          // ٦ مش ٨: الفرق ٦px على ٣٦٠dp هو اللي بينزل
                          // «المجموعات» سطر تاني (القياس: ٢٨٣ مقابل ٢٨٤
                          // متاح).
                          spacing: Space.u6,
                          runSpacing: Space.u8,
                          children: chips,
                        ),
                      ),
                      const SizedBox(width: Space.u8),
                      // شريحة الأيقونة (سهم لتحت): «قوائم إضافية» (ك-٢) —
                      // المجموعات بعدّادها، وقائمة جديدة.
                      _chipOverflowButton(context),
                    ],
                  );
                },
              ),
            ),
          // القايمة بس هي اللي بتتبني مع كل حرف في البحث، مش الهيدر
          // والزر العائم.
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: _searchText,
              builder: (BuildContext context, String _, Widget? __) =>
                  _buildBody(chats),
            ),
          ),
        ],
                    ),
                  ),
                ),
      ),
    );
  }

  Future<void> _openUpdate(AppUpdate update) async {
    final gate = UpdateGateScope.maybeOf(context);
    if (gate != null) {
      await gate.openSheet(update);
      return;
    }
    await UpdateSheet.show(context, update: update);
  }

  /// عدد المحادثات المقفولة الظاهرة في القايمة الحالية (غير المؤرشفة).
  int _lockedCountIn(List<ChatSummary> chats) {
    final Set<String> ids = ChatLockStore.instance.ids.value;
    if (ids.isEmpty) return 0;
    int n = 0;
    for (final ChatSummary c in chats) {
      if (!ids.contains(c.id)) continue;
      if (_flags[c.id]?.archived ?? false) continue;
      n++;
    }
    return n;
  }

  /// صف «المحادثات المقفولة»: بيفتح القايمة المخفية بعد الرقم السري.
  Widget _lockedRow(int n) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.u48 + Space.u8),
      child: ListTile(
        key: const Key('chat-locked-row'),
        onTap: _showLocked
            ? () => setState(() => _showLocked = false)
            : _revealLocked,
        contentPadding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u10,
          Space.u16,
          Space.u10,
        ),
        leading: SizedBox(
          width: Space.u40,
          height: Space.u40,
          child: Icon(
            _showLocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
            size: Sizes.iconLg,
            color: context.colors.textSecondary,
          ),
        ),
        title: Text(
          _showLocked ? 'اخفاء المحادثات المقفولة' : 'المحادثات المقفولة',
          style: context.texts.titleMedium?.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
        // من غير alignment: نفس سبب صف الأرشيف — ListTile بترمي
        // «trailing consumes the entire tile width».
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.u6),
          constraints: const BoxConstraints(minHeight: Space.u22),
          decoration: BoxDecoration(
            color: context.colors.unreadBadgeMutedBg,
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: Text(
            Ar.number(n),
            style: context.texts.labelSmall?.copyWith(
              color: context.colors.unreadBadgeMutedText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  /// فتح المقفولة: الرقم السري بتاع قفل التطبيق لو مفعّل.
  ///
  /// من غير رقم سري مفيش حاجة تتحقق منها، فبنفتحها وبنقول للمستخدم إن
  /// الحماية الحقيقية محتاجة قفل التطبيق — أحسن من قفل شكله بيحمي ومش بيحمي.
  Future<void> _revealLocked() async {
    final AppLockService service = AppLockService.instance;
    if (!service.hasPin) {
      setState(() => _showLocked = true);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
              'القفل بيخفي المحادثة بس. فعّل قفل التطبيق برقم سري من الإعدادات.'),
        ),
      );
      return;
    }
    final String? pin = await _askLockPin();
    if (pin == null || !mounted) return;
    // verifyPin بقت async (الحساب بقى في isolate تاني)، فمحتاج فحص
    // mounted تاني بعد الـawait قبل ما نلمس setState/context.
    final bool ok = await service.verifyPin(pin);
    if (!mounted) return;
    if (ok) {
      setState(() => _showLocked = true);
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('الرقم السري غلط')),
    );
  }

  Future<String?> _askLockPin() {
    final TextEditingController pin = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('الرقم السري'),
        content: TextField(
          controller: pin,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: AppLockService.maxPinLength,
          decoration: const InputDecoration(counterText: ''),
          onSubmitted: (String v) => Navigator.of(dialogContext).pop(v),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(pin.text),
            child: const Text('فتح'),
          ),
        ],
      ),
    ).whenComplete(pin.dispose);
  }

  /// صف «المؤرشفة» في القايمة: بيفتح وضع الأرشيف.
  Widget _archiveRow() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.u48 + Space.u8),
      child: ListTile(
        onTap: () => setState(() => _showArchived = true),
        contentPadding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u10,
          Space.u16,
          Space.u10,
        ),
        leading: SizedBox(
          width: Space.u40,
          height: Space.u40,
          child: Icon(
            Icons.archive_outlined,
            size: Sizes.iconLg,
            color: context.colors.textSecondary,
          ),
        ),
        title: Text(
          'المؤرشفة',
          style: context.texts.titleMedium?.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
        // من غير alignment: الـContainer بـalignment بياخد أقصى عرض متاح،
        // وListTile بترمي «trailing consumes the entire tile width».
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.u6),
          constraints: const BoxConstraints(minHeight: Space.u22),
          decoration: BoxDecoration(
            color: context.colors.unreadBadgeMutedBg,
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: Text(
            Ar.number(_archivedCount),
            style: context.texts.labelSmall?.copyWith(
              color: context.colors.unreadBadgeMutedText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  /// اسم الدردشة والكلمة المطابقة متلوّنة أخضر (ك-٣).
  ///
  /// بنستخدم `Text.rich` مش RichText عشان التستات وقارئ الشاشة يفضلوا
  /// شايفين النص كامل زي الأول.
  Widget _highlightedTitle(String title, String query) {
    final TextStyle base = WaListRowText.title.copyWith(
      color: context.texts.titleMedium?.color,
    );
    final List<ArMatch> ranges = ArText.matchesIn(title, query);
    if (ranges.isEmpty) {
      return Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: base,
      );
    }
    final TextStyle hit = base.copyWith(
      color: context.p.accent,
      fontWeight: FontWeight.w600,
    );
    final List<TextSpan> spans = <TextSpan>[];
    int cursor = 0;
    for (final ArMatch range in ranges) {
      if (range.start > cursor) {
        spans.add(TextSpan(text: title.substring(cursor, range.start)));
      }
      spans.add(TextSpan(text: title.substring(range.start, range.end), style: hit));
      cursor = range.end;
    }
    if (cursor < title.length) {
      spans.add(TextSpan(text: title.substring(cursor)));
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// شاشة نتايج البحث (ك-٣): أقسام بعناوين صغيرة رمادية — «الدردشات»
  /// الأول، وبعدها «المجموعات المشتركة»، وبعدهم الرسايل اللي فيها الكلمة.
  Widget _buildSearchResults(List<ChatSummary> chats, String query) {
    final List<ChatSummary> matches = _searchPool(chats, query);
    final List<ChatSummary> direct = <ChatSummary>[
      for (final ChatSummary c in matches)
        if (!c.isGroup) c,
    ];
    final List<ChatSummary> groups = <ChatSummary>[
      for (final ChatSummary c in matches)
        if (c.isGroup) c,
    ];
    final bool loading = _hitsLoading;
    final bool empty = direct.isEmpty && groups.isEmpty && _hits.isEmpty;

    // الحالة اللي مفيش فيها ولا دردشة ولا رسالة: جاري / مش متاح / مفيش.
    if (empty) {
      if (loading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_hitsUnavailable) {
        return Center(
          child: Padding(
            padding: EdgeInsets.all(context.spacing.xxl),
            child: Text(
              'البحث في الرسايل مش متاح دلوقتي — جرّب تاني بعد شوية.',
              textAlign: TextAlign.center,
              style: context.texts.bodyMedium?.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ),
        );
      }
      // الحالة الفاضية لازم تبان على أي شاشة.
      //
      // قبل كده كانت `ListView` فيها الفلاتر + مسافة = ١٦٪ من الشاشة قبل
      // نص «مفيش نتايج». على شاشة قصيرة (أو في تست بـ٨٠٠px) النص كان
      // بيتزحلق تحت الحد فالـListView ما بيبنيهوش أصلًا — المستخدم يشوف
      // شاشة فاضية من غير أي رسالة ولا طريق خروج. `Column` + `Expanded`
      // بيخلّي النص في النص بالظبط مهما كان الارتفاع.
      return Column(
        children: <Widget>[
          // الفلاتر ظاهرة هنا كمان: مفيش نتايج خالص هو بالظبط الوقت اللي
          // المستخدم محتاج يغيّر الفلتر فيه.
          ..._buildHitSection(),
          Expanded(
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  top: MediaQuery.sizeOf(context).height * 0.08,
                ),
                child: ChatSearchEmpty(onClear: _clearSearchText),
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: Space.u88),
      children: <Widget>[
        if (direct.isNotEmpty) _searchSectionHeader('الدردشات'),
        for (final ChatSummary c in direct) _buildTile(c),
        if (groups.isNotEmpty) _searchSectionHeader('المجموعات المشتركة'),
        for (final ChatSummary c in groups) _buildTile(c),
        // قسم الرسايل بيظهر كمان وانت لسه بتدوّر أو لما البحث يفشل:
        // قبل كده كان بيظهر بس لما فيه نتايج، ففشل `search_messages` ورا
        // نتيجة دردشة واحدة كان بيسكت خالص والمستخدم يستنتج إن مفيش رسايل.
        // الشيبس وفشل البحث لازم يفضلوا ظاهرين حتى لو مفيش نتايج رسايل:
        // كانوا جوه قسم بيظهر بس لما فيه نتايج، فاختيار «صور» بنتايج صفر
        // كان بيخفيهم ومفيش طريقة ترجع لـ«الكل» غير مسح البحث كله.
        ..._buildHitSection(),
      ],
    );
  }

  /// عنوان قسم صغير رمادي فوق نتايج البحث.
  Widget _searchSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u16,
        Space.u16,
        Space.u6,
      ),
      child: Text(
        title,
        style: context.texts.labelMedium?.copyWith(
          color: context.colors.textSecondary,
        ),
      ),
    );
  }

  /// سبب مقروء لفشل التحميل: الصلاحيات بتتقال بنفسها مش «حصل خطأ».
  String _staleReason(Object e) {
    final String raw = _reasonOf(e).toLowerCase();
    if (raw.contains('permission denied') || raw.contains('403')) {
      return 'مش مسموح بقراءة قايمة المحادثات — القايمة مش بتتحدّث';
    }
    return AuthService.arabicError(e);
  }

  /// نص الخطأ من غير تكرار: بعض الأخطاء بتحط السبب في `toString` مرتين.
  String _reasonOf(Object e) {
    final String raw = e.toString();
    return raw.length > 160 ? raw.substring(0, 160) : raw;
  }

  /// شريط خفيف فوق القايمة لما اللي معروض يبقى كاش قديم بسبب فشل التحديث.
  ///
  /// قبل كده `_error` كان بيترسم **بس** لما مفيش قايمة خالص؛ مع كاش موجود
  /// كان الخطأ بيتخزن ومش بيظهر، فالمستخدم شايف قايمة ثابتة مش بتتحدّث
  /// ومفيش أي إشارة إنها قديمة.
  Widget _staleBanner(BuildContext context) {
    final String? message = _error;
    if (message == null) return const SizedBox.shrink();
    final AppColors colors = context.colors;
    return Container(
      width: double.infinity,
      margin: EdgeInsetsDirectional.fromSTEB(
          Space.u12, Space.u8, Space.u12, Space.u0),
      padding: EdgeInsetsDirectional.symmetric(
          horizontal: Space.u12, vertical: Space.u8),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: Opacities.a16),
        borderRadius: BorderRadius.circular(Radii.r12),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.sync_problem_rounded, size: Sizes.iconSm,
              color: colors.warning),
          SizedBox(width: Space.u8),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.typography.subtitle
                  .copyWith(color: colors.textSecondary),
            ),
          ),
          TextButton(onPressed: _load, child: const Text('تحديث')),
        ],
      ),
    );
  }

  Widget _buildBody(List<ChatSummary>? chats) {
    final texts = context.texts;
    final scheme = context.colors;

    if (_loading && chats == null) {
      // هيكل تحميل بدل حلقة: الشاشة بتبان بتترتب، ولما البيانات توصل
      // مفيش قفزة في المقاسات.
      return ChatListSkeleton();
    }
    if (_error != null && chats == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // حالة خطأ: دايرة بلون الخطأ + أيقونة، بدل أيقونة عايمة.
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: scheme.danger.withValues(alpha: Opacities.a16),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.cloud_off, size: 36, color: scheme.danger),
              ),
              SizedBox(height: context.spacing.sm),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: texts.bodyMedium?.copyWith(color: context.colors.textSecondary),
              ),
              SizedBox(height: context.spacing.xl),
              AppFilledButton(onPressed: _load, child: Text('جرّب تاني')),
            ],
          ),
        ),
      );
    }
    // كاش قديم + فشل تحديث: الشريط بيقول كده فوق القايمة. قبل كده الخطأ
    // كان بيتخزن ومش بيترسم لما فيه قايمة، فالمستخدم كان شايف قايمة
    // ثابتة ومش عارف إنها مش بتتحدّث.
    if (_error != null) {
      return Column(
        children: <Widget>[
          _staleBanner(context),
          Expanded(child: _chatListBody(chats)),
        ],
      );
    }
    return _chatListBody(chats);
  }

  Widget _chatListBody(List<ChatSummary>? chats) {
    final texts = context.texts;
    final scheme = context.colors;
    // الشريحة المختارة بتكسب على «مفيش محادثات لسه»: على حساب جديد كان
    // اختيار «غير مقروءة» مالوش أي أثر ظاهر — نفس الحالة العامة بالظبط،
    // فالمستخدم بيحس إن الفلتر مش شغال. الحالة العامة لشريحة «الكل» بس.
    if (chats == null ||
        (chats.isEmpty && _listFilter == ChatListFilter.all)) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                // design-lint: ok (دايرة حالة ٨٠×٨٠ — محتاجة توكن حالة، دين مسجّل)
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: scheme.selectedRowBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.forum_outlined,
                  size: 36,
                  color: scheme.primary,
                ),
              ),
              SizedBox(height: context.spacing.sm),
              Text('مفيش محادثات لسه', style: texts.titleLarge),
              SizedBox(height: context.spacing.sm),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 280),
                child: Text(
                  'دوس على الزرار تحت وابدأ محادثة باسم صاحبك.',
                  textAlign: TextAlign.center,
                  style: texts.bodyMedium?.copyWith(color: context.colors.textSecondary),
                ),
              ),
              SizedBox(height: context.spacing.md),
              // التطبيق للأصحاب بس: اللي معندوش كود بيقف هنا، فلازم يلاقي
              // مكان يفعّله من غير ما يلف في الإعدادات.
              TextButton.icon(
                onPressed: _enterInviteCode,
                icon: const Icon(Icons.confirmation_number_outlined, size: 18),
                label: const Text('عندك كود دعوة؟ فعّله'),
              ),
            ],
          ),
        ),
      );
    }

    // بحث مكتوب: الشاشة بقت شاشة نتايج بأقسام (ك-٣) — الدردشات،
    // المجموعات المشتركة، وبعدهم الرسايل. من غير قسم فاضي بياخد مساحة.
    final String searchQuery = _searchText.value.trim();
    if (_searching && searchQuery.isNotEmpty) {
      return _buildSearchResults(chats, searchQuery);
    }

    final visible = _filtered(chats);
    final showHits = _searching && _hitsQuery.isNotEmpty;
    if (visible.isEmpty && _searching && !showHits) {
      // سطر واحد من غير طريق خروج كان بيسيب المستخدم واقف في بحث فاضي.
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded,
                  size: Sizes.iconXxl, color: context.colors.textDisabled),
              SizedBox(height: context.spacing.sm),
              Text('مفيش محادثة بالاسم ده', style: texts.titleMedium),
              SizedBox(height: context.spacing.sm),
              Text(
                'جرّب حرف أقل، أو امسح البحث وارجع للقايمة.',
                textAlign: TextAlign.center,
                style: texts.bodyMedium
                    ?.copyWith(color: context.colors.textSecondary),
              ),
              SizedBox(height: context.spacing.md),
              TextButton(
                // الزرار بيقول «امسح البحث وارجع للقايمة»: فبيخرج من وضع
                // البحث كمان. قبل كده كان بيمسح النص بس، والمستخدم بيفضل
                // على شاشة بحث فاضية («مفيش رسالة فيها الكلمة دي»).
                // `_toggleSearch` هي مصدر واحد للخروج (مسح النص + الهيتس +
                // إلغاء مؤقّت البحث).
                onPressed: _toggleSearch,
                child: const Text('امسح البحث'),
              ),
            ],
          ),
        ),
      );
    }
    // كل المحادثات مؤرشفة: القايمة الرئيسية فاضية بس فيه حاجة تتشاف.
    // من غير الرسالة دي المستخدم يشوف شاشة فاضية ويظن إن رسايليه راحت.
    if (visible.isEmpty && !_showArchived && _archivedCount > 0) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.archive_outlined,
                  size: Sizes.iconXxl, color: scheme.primary),
              SizedBox(height: context.spacing.sm),
              Text('كل محادثاتك في الأرشيف', style: texts.titleLarge),
              SizedBox(height: context.spacing.sm),
              Text(
                'مفيش محادثة في القايمة دلوقتي. اللي أرشفته موجود في '
                'الأرشيف ورسايله زي ما هي.',
                textAlign: TextAlign.center,
                style: texts.bodyMedium
                    ?.copyWith(color: context.colors.textSecondary),
              ),
              SizedBox(height: context.spacing.md),
              AppFilledButton(
                onPressed: () => setState(() => _showArchived = true),
                child: const Text('افتح الأرشيف'),
              ),
            ],
          ),
        ),
      );
    }
    if (visible.isEmpty && _showArchived) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.archive_outlined,
                  size: Sizes.iconXxl, color: scheme.primary),
              SizedBox(height: context.spacing.sm),
              Text('مفيش محادثات مؤرشفة', style: texts.titleLarge),
              SizedBox(height: context.spacing.sm),
              Text(
                'الأرشفة بتخفي المحادثة من القايمة من غير ما تمسح رسايلها. '
                'تقدر ترجعها من نفس المكان.',
                textAlign: TextAlign.center,
                style: texts.bodyMedium
                    ?.copyWith(color: context.colors.textSecondary),
              ),
              SizedBox(height: context.spacing.md),
              TextButton(
                onPressed: () => setState(() => _showArchived = false),
                child: const Text('ارجع للمحادثات'),
              ),
            ],
          ),
        ),
      );
    }

    // فلتر فاضي (غير مقروءة / المفضلة / المجموعات): كان بيرجّع Center فاضي
    // والشاشة تبقى بيضا من غير أي كلمة. بنفس مستوى رسالة البحث.
    if (visible.isEmpty && !_searching && !_showArchived &&
        _listFilter != ChatListFilter.all) {
      final (IconData icon, String title, String hint) = switch (_listFilter) {
        ChatListFilter.unread => (
            Icons.mark_chat_unread_outlined,
            'مفيش حاجة غير مقروءة',
            'كل رسايلك اتقريت. أول ما تيجي رسالة جديدة هتلاقيها هنا.',
          ),
        ChatListFilter.favourites => (
            Icons.star_border_rounded,
            'مفيش محادثات في المفضلة',
            'دوس مطوّل على أي محادثة وضيفها للمفضلة عشان تلاقيها بسرعة.',
          ),
        ChatListFilter.groups => (
            Icons.groups_outlined,
            'مفيش مجموعات',
            'لما تعمل مجموعة أو حد يضيفك في واحدة هتظهر هنا.',
          ),
        ChatListFilter.all => (
            Icons.chat_bubble_outline_rounded,
            'مفيش محادثات',
            '',
          ),
      };
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: Sizes.iconXxl, color: context.colors.textDisabled),
              SizedBox(height: context.spacing.sm),
              Text(title, style: texts.titleMedium),
              if (hint.isNotEmpty) ...<Widget>[
                SizedBox(height: context.spacing.sm),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: texts.bodyMedium
                      ?.copyWith(color: context.colors.textSecondary),
                ),
              ],
              SizedBox(height: context.spacing.md),
              TextButton(
                onPressed: () => setState(() => _listFilter = ChatListFilter.all),
                child: const Text('ارجع للكل'),
              ),
            ],
          ),
        ),
      );
    }

    final hits = showHits ? _buildHitSection() : const <Widget>[];
    // فوتر "بيحمّل" بيظهر بس لما يكون فيه صفحة جاية، وبيشغّل التحميل
    // أول ما يتعرض (يعني المستخدم وصل لآخر اللي عنده).
    final footer = (_hasMoreChats && !_searching) ? 1 : 0;
    // شريط الحالات بيقعد فوق القايمة. بيختفي وقت البحث عشان النتائج
    // تبدأ من أول الشاشة.
    // شريط الحالات مش جزء من الأرشيف: شاشة المؤرشفة بتعرض المحادثات بس.
    // وبيختفي وقت البحث (النتايج تبدأ من أول الشاشة) ووقت التحديد (انت
    // بتختار صفوف). التبويب التاني (التحديثات) ليه صفحته الكاملة، والشريط
    // هنا هو اللي بيوصل للحالات من غير ما تسيب قايمة المحادثات.
    //
    // كان `const int trayCount = 0` ففرع `StatusTray` كله (٨١٣ سطر) كان
    // كود ميّت: الشريط ماكانش بيتبني في أي شاشة، والوصول الوحيد للحالات
    // كان تبويب «التحديثات».
    // الشريط مسموح بس في القايمة العادية. مساحته الفعلية بتتحسب تحت من
    // ارتفاع القايمة نفسه (LayoutBuilder)، مش من رقم ثابت.
    final bool trayAllowed = !_searching && !_showArchived && !_selecting;
    // صف «المؤرشفة» تحت شريط الحالات: بيظهر بس لو فيه محادثات مؤرشفة
    // وانت مش في وضع الأرشيف ولا بتدوّر.
    final archiveCount =
        (!_searching && !_showArchived && _archivedCount > 0) ? 1 : 0;
    // صف «المحادثات المقفولة»: بيظهر لو فيه مقفولة في القايمة الحالية،
    // ويفضل ظاهر بعد الفتح عشان يبقى فيه طريق نقفلها تاني.
    final int lockedTotal = (!_searching && !_showArchived)
        ? _lockedCountIn(chats)
        : 0;
    final lockedRow = lockedTotal > 0 ? 1 : 0;

    // مساحة الزر العائم بقت **جوه** القايمة مش حواليها.
    //
    // كانت بره، فالقايمة كانت بتخسر ٨٨px من ارتفاعها في كل الحالات: خمس
    // محادثات كانت بتطلع صفين والتالت مقطوع والباقي مش بيتقفل عليه
    // (لازم سكرول) رغم إن فيه ٨٨px فاضية تحت الصف الأخير. البادنج الداخلي
    // بيدي نفس الحماية لآخر صف على أقصى سكرول من غير ما ياخد من مساحة
    // العرض المرئية.
    return Padding(
      padding: EdgeInsets.zero,
      // شريط الحالات عنصر جوه القايمة، فمساحته بتتحسب من ارتفاع القايمة
      // نفسه: بنسيب للقايمة [_minChatListExtent] على الأقل، والشريط بياخد
      // الباقي. على ٣٢٠×٥٦٨ الباقي ما يكفيش الشريط فبيختفي خالص والقايمة
      // بتاخد الشاشة (كانت بتفضل ~١٥px والقايمة مش مقروءة ولا بتتسحب).
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double trayBudget = constraints.maxHeight - _minChatListExtent;
          // شريط الحالات مش في قايمة المحادثات: ده قرار مراجعة القايمة
          // (`qa_list_nav_test` N4)، والوصول للحالات من تبويب «التحديثات».
          // الفرع تحت سايبه لأنه هو اللي بيرسم الشريط لو رجعنا نستخدمه،
          // بس الرقم ده هو اللي بيقول «مفيش شريط هنا».
          // ignore: unused_local_variable
          final int trayCount = trayAllowed && trayBudget >= 0 ? 0 : 0;
          final int count = trayCount +
              archiveCount +
              lockedRow +
              visible.length +
              hits.length +
              footer;
          return RefreshIndicator(
        onRefresh: () async {
          if (mounted) setState(() => _statusTick++);
          await _load(silent: true);
        },
        child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        // في الوضع الضيّق الحشو السفلي اتقلّل (عشان القايمة تاخد مساحة)،
        // فبنعوّضه جوه القايمة: كده آخر صف بيفضل فوق الزر العائم عند أقصى
        // سكرول.
        padding: EdgeInsets.only(bottom: _tight ? Space.u72 : Space.u88),
        itemCount: count,
        itemBuilder: (_, index) {
          if (trayCount == 1 && index == 0) {
            return StatusTray(
              repository: _statuses,
              me: widget.me,
              refreshTick: _statusTick,
              maxHeight: trayBudget,
              // مفيش عنوان فوق الشريط في قايمة المحادثات: الشريط نفسه
              // واضح من صورته، والعنوان كان بياخد سطر كامل فوق القايمة
              // (والتست بيثبت إنه اتشال — `qa_list_nav_test` N4).
              showTitle: false,
            );
          }
          final afterTray = index - trayCount;
          if (archiveCount == 1 && afterTray == 0) {
            return _archiveRow();
          }
          final afterArchive = afterTray - archiveCount;
          if (lockedRow == 1 && afterArchive == 0) {
            return _lockedRow(lockedTotal);
          }
          final listIndex = afterArchive - lockedRow;
          if (listIndex < visible.length) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // أول فتح: أول ١٢ صف بيدخلوا بتدرّج ٤٠ms. بيتقفل لو الحركة
                // مقفولة أو النظام طالب تقليل الحركة.
                StaggerIn(
                  index: listIndex,
                  // القايمة اللي جاية من الكاش تفتح فورًا: المستخدم مستني
                  // محادثاته مش يشوفها بتتدرّج. التدرّج لسه بيحصل في أول
                  // تحميل من السيرفر.
                  enabled: !_primedFromCacheOnce,
                  child: _buildTile(visible[listIndex]),
                ),
                // فاصل شعري بيبدأ من بداية النص (80 = 16 + 52 + 12).
                // بين المثبتة والباقي الفاصل أتخن: المجموعتين مش نفس الحاجة.
                if (listIndex != visible.length - 1)
                  Divider(
                    key: _isPinnedBoundary(visible, listIndex)
                        ? const Key('chat-pinned-divider')
                        : null,
                    indent: 80,
                    endIndent: 16,
                    thickness: _isPinnedBoundary(visible, listIndex)
                        ? Sizes.dividerThickness * 2
                        : null,
                  ),
              ],
            );
          }
          final hitIndex = listIndex - visible.length;
          if (hitIndex < hits.length) return hits[hitIndex];
          if (footer == 1) {
            // بناء الفوتر = المستخدم وصل لآخره. بنطلب الصفحة الجاية.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              unawaited(_loadMoreChats());
            });
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: Space.u16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return const SizedBox.shrink();
        },
        ),
          );
        },
      ),
    );
  }
}

/// أيقونة صف جوه شيت: دايرة ناعمة 40×40 بدل أيقونة عريانة.
class _SheetRowIcon extends StatelessWidget {
  const _SheetRowIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: Space.u40,
      height: Space.u40,
      decoration: BoxDecoration(
        color: context.colors.selectedRowBg,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: Sizes.iconMd, color: context.colors.accentGold),
    );
  }
}

/// شارة غير المقروء: دايرة خضرا بالرقم (أو ٩٩+)، جنب أفاتار المحادثة.
class _UnreadPill extends StatelessWidget {
  const _UnreadPill({
    super.key,
    required this.unread,
    required this.muted,
  });

  final int unread;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    return Container(
      constraints: BoxConstraints(
        minWidth: context.sizes.unreadBadgeMin,
        minHeight: context.sizes.unreadBadgeMin,
      ),
      alignment: Alignment.center,
      // هامش ٤dp من ناحية البداية قبل الشارة (من الـAPK). كان ناقص،
      // فالشارة كانت بتلزق في الأفاتار.
      margin: const EdgeInsetsDirectional.only(start: Space.u4),
      decoration: BoxDecoration(
        color: muted
            ? context.colors.unreadBadgeMutedBg
            : context.p.badge,
        borderRadius: BorderRadius.circular(context.radii.pill),
      ),
      child: Text(
        unread > 99 ? '${Ar.number(99)}+' : Ar.number(unread),
        textAlign: TextAlign.center,
        style: texts.labelSmall?.copyWith(
          // (ي): نص الشارة 12 جوه دايرة 20، بلون غامق على الأخضر.
                  fontSize: FontSizes.s12,
          color: muted
              ? context.colors.unreadBadgeMutedText
              : context.colors.unreadBadgeText,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// أقل مساحة تتسيب لقايمة المحادثات تحت شريط الحالات: صفّين تقريبًا.
///
/// الشريط بيقعد جوه القايمة، فلو أخد كل المساحة على شاشة قصيرة القايمة
/// بتختفي (٣٢٠×٥٦٨ كان بيتبقى لها ~١٥px). الرقم ده محجوز للقايمة دايماً،
/// والشريط بياخد اللي بعده.
const double _minChatListExtent = 150;

/// فلتر قائمة المحادثات (الشرائح فوق القايمة).
enum ChatListFilter { all, unread, favourites, groups }

/// ربط شريحة الإعدادات بفلتر القايمة: نفس المعنى، اسمين لطبقتين.
ChatListFilter _filterFor(ChatListChip chip) => switch (chip) {
      ChatListChip.unread => ChatListFilter.unread,
      ChatListChip.favourites => ChatListFilter.favourites,
      ChatListChip.groups => ChatListFilter.groups,
    };

/// العكس — عشان نعرف الفلتر الحالي لسه له شريحة ظاهرة ولا لأ.
ChatListChip _chipFor(ChatListFilter filter) => switch (filter) {
      ChatListFilter.unread => ChatListChip.unread,
      ChatListFilter.favourites => ChatListChip.favourites,
      ChatListFilter.groups => ChatListChip.groups,
      ChatListFilter.all => ChatListChip.unread,
    };
