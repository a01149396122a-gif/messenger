// ═══════════════════════════════════════════════════════════════════════
// ملف تحت التفكيك — **مفيش إضافات جديدة هنا**.
//
// أي تعديل جديد بيخرج كـwidget خارجي (StatelessWidget في ملف لوحده) أو
// كـpart، مش كدالة helper جوه الملف ده. السبب: الملف ١٣ ألف سطر، والوكيل
// بيفقد السياق ويكسر ثوابت مش ظاهرة في الجزء اللي بيعدّله.
//
// الدالة الـhelper مش بديل عن widget: `_buildBubble()` بتمنع Flutter من
// تخطي إعادة بناء الفقاعة، وبتخلق تبعية كاملة لـ`build()` الأم. الفقاعة
// والصورة الرمزية وفاصل التاريخ لازم يبقوا StatelessWidget مستقلين.
//
// السقف محروس في `check.sh`: الملف مسموح يصغر بس.
// ═══════════════════════════════════════════════════════════════════════
import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
// حالة المشغل نفسها: هي اللي بتقول «خلص» و«اتوقف»، مش مؤقت ثابت.
import 'package:just_audio/just_audio.dart' show PlayerState, ProcessingState;
import '../../design/app_motion.dart';
import '../../design/widgets/keyboard_shortcut_scope.dart';
import '../../design/widgets/app_menu.dart';
import '../../design/widgets/wa_date_picker.dart';
import '../../design/numerals.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/app_failure.dart';
import '../../core/errors/server_messages.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors/failure_kind.dart';
import '../../core/errors/safe_call.dart';
import '../../data/app_settings.dart';
import '../../data/app_lock_service.dart';
import '../../data/app_route_observer.dart';
import '../../data/auth_service.dart';
import '../../data/avatar_service.dart';
import '../calls/call_button.dart';
import '../calls/call_history_screen.dart';
import '../calls/call_service.dart';
import '../settings/settings_widgets.dart';
import '../../data/builtin_stickers.dart';
import '../../data/chat_repository.dart';
import 'read_cursor.dart';
import '../../data/crash_reporting.dart';
import '../../data/cache_save_guard.dart';
import '../../data/chat_wallpaper_store.dart';
import '../../data/delivery_marker.dart';
import '../../data/draft_store.dart';
import '../../data/auto_download_settings.dart';
import '../../data/media_cache.dart';
import '../../data/message_limits.dart';
import '../../data/media_download_preferences.dart';
import '../../domain/models/chat_wallpaper.dart';
import '../../data/gif_service.dart';
import '../../data/image_compressor.dart';
import '../../data/image_thumbnail.dart';
import '../../data/media_service.dart';
import '../../data/recent_stickers_store.dart';
import 'camera_capture.dart';
import 'video_recorder_screen.dart';
import 'manual_media_box.dart';
import 'media_send_sheet.dart';
import 'media_size_note.dart';
import 'media_io_stub.dart'
    if (dart.library.js_interop) 'media_io_web.dart'
    if (dart.library.io) 'media_io_android.dart' as media_io;
import '../../data/media_storage.dart';
import '../../data/message_delivery.dart';
import '../../data/presence_status.dart';
import '../../data/typing_service.dart';
import '../../data/user_realtime.dart';
import '../../data/offline_error.dart';
import '../../data/outbox.dart';
import '../../data/reconcile_policy.dart';
import '../../data/network_status.dart';
import '../../data/send_rate_limit.dart';
import '../../data/saved_chat.dart';
import '../../data/outbox_flusher.dart';
import '../../data/perf_log.dart';
import '../../data/post_send_housekeeping.dart';
import '../../data/timed_http_client.dart';
import '../../data/sticker_store.dart';
import '../../data/stickers/local_sticker_upload.dart';
import '../../data/sync_limits.dart';
import '../../data/video_media.dart';
import '../../data/video_meta.dart';
import '../../data/web_file_intake_stub.dart'
    if (dart.library.js_interop) '../../data/web_file_intake.dart'
    as web_intake;
import '../../data/web_link_parse.dart';
import '../../data/video_probe.dart';
import '../../data/video_service.dart';
import '../../data/voice_service.dart';
import '../../data/wall_clock.dart';
import '../../data/notification_service.dart';
import '../../data/permission_service.dart';
import '../../data/chat_exit_cleanup.dart';
import '../../data/contact_match_service.dart';
import '../../data/chat_list_cache.dart';
import '../../data/local_message_store.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../domain/models/message.dart';
import '../../domain/models/poll.dart';
import '../../domain/models/reply_snapshot.dart';
import '../../theme/app_theme.dart';
import '../../theme/call_tokens.dart';
import '../../theme/disappearing_tokens.dart';
import '../../theme/tokens.dart';
import '../permissions/permission_prompt.dart';
import 'cached_media_image.dart';
import 'chat_snack.dart';
import 'business_account_card.dart';
import 'group_system_text.dart';
import 'attach_sheet.dart';
import 'contact_pick_sheet.dart';
import 'sticker_editor_screen.dart';
import '../report/report_screen.dart';
import 'chat_document_card.dart';
import 'chat_media_bubble.dart';
import 'chat_text_bubble.dart';
import 'chat_composer_bar.dart';
import 'poll_bubble.dart';
import 'poll_create_screen.dart';
import 'poll_voters_sheet.dart';
import '../../core/flags/feature_flags.dart';
import '../../core/settings/app_settings_store.dart';
import 'voice/audio_recorder_adapter.dart';
import 'voice/record_package_adapter.dart';
import 'voice/voice_record_controller.dart';
import 'voice/voice_temp_file_store_io.dart';
import 'voice/voice_temp_file_store_web_stub.dart'
    if (dart.library.js_interop) 'voice/voice_temp_file_store_web.dart';
import 'voice/voice_web_recorder_adapter_stub.dart'
    if (dart.library.js_interop) 'voice/voice_web_recorder_adapter.dart';
import 'voice/voice_web_mime.dart';
import 'voice/voice_error_text.dart';
import 'chat_info_screen.dart';
import 'chat_voice_bubble.dart';
import 'voice_progress.dart';
import 'media_preview_screen.dart';
import 'forward_picker.dart';
import 'media_viewer.dart';
import 'message_info_sheet.dart';
import 'chat_wallpaper_layer.dart';
import '../../data/chat_custom_lists.dart';
import '../../data/quick_replies.dart';
import '../chats/chat_favourites_store.dart';
import 'widgets/quick_replies_sheet.dart';
import 'chat_wallpaper_sheet.dart';
import 'sticker_picker_sheet.dart';
import 'video_bubble.dart';
import '../../design/widgets/design.dart';
import '../common/user_avatar.dart';
import '../profile/avatar_crop_screen.dart';
import 'search_messages_sheet.dart';
import 'chat_search_bar.dart';
import 'group_photo.dart';
import 'widgets/message_actions_overlay.dart';
import 'widgets/message_context_overlay.dart';
import 'group_info_screen.dart';
import 'link_preview_card.dart';
import '../../core/haptics/app_haptics.dart';

/// شاشة محادثة واحدة.
///
/// العرض هنا مكتوب عندنا (مش مكتبة جاهزة) عشان الشكل يبقى بتاعنا بالكامل،
/// ويبقى RTL مظبوط من غير مفاجآت. البيانات كلها من الريبو.
/// اختيار المستخدم في دايلوج حذف الرسالة.
enum _DeleteChoice { forMe, forEveryone }

class ChatScreen extends StatefulWidget {
  /// عدّاد بناء الشاشة — للاختبارات بس (حارس أداء السكرول).
  @visibleForTesting
  static int debugBuildCount = 0;

  /// عدّاد حسابات القايمة المعروضة (الألبوم + خريطة الصفوف) — للاختبارات
  /// بس: بيورّي كام مرة الحساب التقيل ده اتنفّذ.
  @visibleForTesting
  static int debugDisplayBuilds = 0;

  const ChatScreen({
    super.key,
    required this.repository,
    required this.me,
    required this.chat,
    this.initialMessageId,
    this.enterSends = false,
    this.initialText,
    this.initialShare,
    this.initialShares,
    this.permissionService,
    this.clock = const SystemClock(),
  });

  final ChatRepository repository;
  final AppUser me;
  final ChatSummary chat;

  /// خدمة الأذونات اللي الشاشة بتسأل منها. null = النسخة العامة.
  ///
  /// موجودة عشان الاختبار يقدر يشغّل مسارات الإذن (المعرض، الكاميرا) من
  /// غير منصة: نسخة الاختبار بترد فورًا بدل ما تعلّق على قناة مش موجودة.
  final PermissionService? permissionService;

  /// الساعة اللي أقفال الضغط والتأجيل بتتقاس بيها (بتتحقن في الاختبار).
  final Clock clock;

  /// رسالة معيّنة نفتح الشات عليها (نتيجة بحث أو إشعار قديم).
  final String? initialMessageId;

  /// إجبار Enter على الإرسال مهما كان الإعداد. الافتراضي `false`: القرار
  /// من `chat.enter_sends` (اللي المفتاح في «المحادثات» بيكتب فيه)،
  /// وافتراضيه على الويب «بيبعت» و«بينزّل سطر» على الموبايل.
  ///
  /// المعامل باقي عشان الاختبار يقدر يشغّل مسار الويب على الآلة (اختبار
  /// الويب في CI مش بيشتغل أصلًا).
  final bool enterSends;

  /// نص جاي من بره التطبيق (مشاركة من تطبيق تاني، أو لينك): بيتحط في مربع
  /// الكتابة والمستخدم بيراجعه ويبعته بنفسه.
  final String? initialText;

  /// ملف جاي من «شارك مع Kokly»: بيفتح شاشة المعاينة والتعليق زي ما لو
  /// المستخدم اختاره من الجهاز.
  final PickedMedia? initialShare;

  /// أكتر من ملف في مشاركة واحدة (اختيار كذا صورة من الجاليري).
  final List<PickedMedia>? initialShares;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

/// في التست مفيش إطار بيتجدول بعد آخر جزء، فانتظار `endOfFrame` بعلّق
/// اللوب للأبد. التست بيقفلها، واللوب بيستنى microtask بدالها — نفس
/// التقسيم بالظبط، من غير ما يكون مربوط بدورة الرسم.
@visibleForTesting
bool kChunkedDecodeAwaitFrame = true;

class _ChatScreenState extends State<ChatScreen>
    with WidgetsBindingObserver, RouteAware {
  /// علامات لوحدها مش محتوى: «.» أو «…» أو سطور فاضية. نفس فلتر المعاينة
  /// في قايمة المحادثات، عشان الفقاعة الفاضية ما تتبعتش أصلاً.
  static final RegExp _punctuationOnly =
      RegExp(r'[\s.!?…،,؛;:\-–—_*#~^|\\/•·∙]+');

  /// شريحة التفاعل المعلّقة: شيب صغير لازق في حرف الفقاعة السفلي —
  /// نصه العلوي جوه الفقاعة وجزء كبير منه تحت الحرف، زي واتساب.
  static const double _reactionHang = 18;
  static const double _reactionChipInset = 8;

  final LocalMessageStore _store = LocalMessageStore();

  /// الرسايل اللي جرّبنا نصلّح مسارها مرة واحدة (ما نكررش النداء).
  final Set<String> _repairTried = <String>{};

  /// رسايل كاش وقتها عدّى قبل ما نعرف المحفوظين: بتستنى رد النجمة، واللي
  /// منها محفوظ بيرجع للقايمة. من غيرها كانت بتتشال من الشاشة أول ما
  /// الكاش يتقرا قبل النجمة.
  final List<ChatMessage> _pendingStarCheck = <ChatMessage>[];

  /// مؤقّت تجميع إعادات البناء في مرحلة الفتح.
  Timer? _coalesceRebuild;

  /// لحظة إنشاء الشاشة (≈ لحظة الضغط على المحادثة). بادئ الحقل مش
  /// `initState` عن قصد: القياس مالوش لازمة يتلمس فيه.
  final DateTime _openedAt = DateTime.now();

  /// أقصى استنى لحفظ الكاش قبل معرفة المحفوظين (لو نداء النجمة علّق).
  static const Duration _starredSaveGrace =
      Duration(seconds: 10); // design-lint: ok (سقف استنى، مش حركة)

  /// تغيير حالة + إعادة بناء واحدة مجمّعة.
  ///
  /// الحالة بتتغيّر فورًا زي `setState` بالظبط؛ اللي بيتأجّل هو إعادة
  /// البناء بس. كل تحميل في الفتح (نجمة، ردود فعل، مثبتة، رايات، حظر)
  /// كان بيعمل setState لوحده، وكل setState بيعيد بناء القايمة كلها —
  /// يعني رسم الفقاعات الظاهرة من أول وجديد. الفتح كان بيدفع تمن الفقاعات
  /// ٣–٤ مرات؛ دلوقتي مرة واحدة.
  void _setStateBatched(VoidCallback change) {
    if (!mounted) return;
    change();
    if (_coalesceRebuild != null) return;
    _coalesceRebuild = Timer(const Duration(milliseconds: 80), () {
      // design-lint: ok (تجميع إعادات بناء، مش حركة)
      _coalesceRebuild = null;
      if (mounted) setState(() {});
    });
  }

  /// مرتب بالـseq دايمًا (SplayTreeMap): `_visible()` بتتنادى في `build()`،
  /// وكانت بتعمل `toList()..sort()` على كل الرسايل المحمّلة في كل بناء.
  /// الشات بيتبني مع كل إشارة (رسالة جديدة، كتابة، حضور، رد فعل، علامة
  /// قراءة)، فالترتيب كان بيتكرر عشرات المرات في الثانية على 200 رسالة.
  /// الخريطة المرتّبة بتخلي الترتيب جزء من الإدخال مش شغل في الفريم.
  final SplayTreeMap<int, ChatMessage> _bySeq =
      SplayTreeMap<int, ChatMessage>();

  /// رسايل لسه ما اتأكدتش من السيرفر — بتتعرض فوق الكل فورًا.
  ///
  /// الـ seq المحلي عالي عمدًا (2^40) عشان ما يتعارضش مع seq الحقيقي،
  /// والترتيب على الشاشة بيفضل بالـ seq.
  final List<ChatMessage> _outgoing = <ChatMessage>[];
  // نفس سبب [localSeqFloor]: `1 << 40` بيطلع صفر على الويب، والعدّاد كان
  // بيبدأ من صفر فتتصادم أرقام الرسايل المحلية مع seq حقيقي.
  int _localSeqCounter = localSeqFloor;

  int _localSeq() => ++_localSeqCounter;

  /// صور لسه بتترفع: بايتات/مسار الملف المحلي لكل رسالة مؤقتة.
  ///
  /// الرفع بياخد ~١٠ ثواني على الويب، وقبل كده مكنش فيه فقاعة خالص —
  /// المستخدم بيبعت صورة ويشوف شريط تقدّم فوق الكومبوزر وبس، والصورة
  /// تظهر بعد ما الرفع يخلص. دلوقتي الفقاعة بتتحجز بمقاسها الحقيقي
  /// وبتعرض الملف المحلي فورًا، والتقدّم بيتحسب فوقه.
  final Map<String, _PendingImage> _pendingImages = <String, _PendingImage>{};

  /// رسالة صورة مؤقتة بتظهر في المحادثة قبل الرفع.
  void _showPendingUpload(
    PickedMedia media,
    String clientMsgId,
    String? caption,
  ) {
    final String typed = caption?.trim() ?? '';
    final bool image = media.isImage;
    final ChatMessage optimistic = ChatMessage(
      id: 'local-$clientMsgId',
      chatId: widget.chat.id,
      seq: _localSeq(),
      senderId: widget.me.id,
      content: typed.isNotEmpty ? typed : (image ? 'صورة' : media.name),
      type: image ? 'image' : 'file',
      createdAt: DateTime.now(),
      // نفس الميتاداتا اللي بتروح للسيرفر: العرض والارتفاع بيفضلوا من
      // غير مسار، فالصندوق بيحجز مقاسه الصح من أول فريم.
      metadata: media.toMetadata(''),
      clientMsgId: clientMsgId,
      localStatus: MessageStatus.sending,
    );
    _pendingImages[optimistic.id] = _PendingImage(
      bytes: media.bytes,
      path: media.localFile?.path,
      media: media,
    );
    setState(() => _outgoing.insert(0, optimistic));
  }

  /// شيل الصورة المؤقتة (نجح الرفع أو فشل) — الرسالة الحقيقية بتحل مكانها.
  void _clearPendingImage(String clientMsgId, {bool rebuild = true}) {
    void apply() {
      _outgoing.removeWhere((ChatMessage m) => m.clientMsgId == clientMsgId);
      _pendingImages.remove('local-$clientMsgId')?.progress.dispose();
    }

    if (rebuild && mounted) {
      setState(apply);
    } else {
      apply();
    }
  }

  /// المستخدم لغى رفع ملف من الفقاعة: التوكن بيقفل السوكت، والفقاعة
  /// بتتشال فورًا (مش بنستنى الرفع يرد).
  void _cancelUpload(String clientMsgId) {
    final _PendingImage? pending = _pendingImages['local-$clientMsgId'];
    if (pending == null) return;
    pending.cancel.cancel();
    _clearPendingImage(clientMsgId);
    _dismissUpload();
    _toast('اتلغى إرسال الملف');
  }

  /// إضافة/إزالة رسالة من التحديد المتعدد.
  ///
  /// كانت مكتوبة inline جوه `GestureDetector` بتاع **فقاعة النص** بس،
  /// فالصور والفيديو والملفات كانت بتتجاهل وضع التحديد: الدوس عليها
  /// بيفتح العارض/المشغّل، والعدّاد يفضل صفر — يعني مفيش طريقة تحدد
  /// وسائط وتعمل عليها حذف/تحويل دفعة واحدة.
  void _toggleSelection(ChatMessage message) {
    setState(() {
      if (!_selection.remove(message.id)) _selection.add(message.id);
    });
  }

  void _markOutgoing(String clientMsgId, MessageStatus status) {
    for (var i = 0; i < _outgoing.length; i++) {
      if (_outgoing[i].clientMsgId == clientMsgId) {
        _outgoing[i] = _outgoing[i].copyWith(localStatus: status);
        // القايمة المعروضة شايلة النسخة القديمة بالـid: لازم تتجدّد عشان
        // الفقاعة تشوف الحالة الجديدة (فشلت مثلًا).
        _displayEpoch++;
        return;
      }
    }
  }

  /// Shift+Enter اتضغط: السطر الجديد الجاي مقصود ومش إرسال.
  bool _keepNewline = false;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();

  /// الويب: لصق صورة أو سحب ملف على المحادثة.
  StreamSubscription<PickedMedia>? _webFiles;

  StreamSubscription<List<ChatMessage>>? _sub;
  Timer? _catchUpTimer;

  /// مؤقت السحب المتواصل: بيتفعّل بس لو دفعة واحدة ضربت السقف وفيه لسه
  /// رسايل مستنية، عشان الفتح ما يتعلّقش على backlog ضخم.
  Timer? _drainTimer;

  /// سحب شغال دلوقتي — بيمنع دورتين يتداخلوا ويجيبوا نفس الصفحة مرتين.
  bool _draining = false;

  /// بدايات الفتحات اللي جرّبنا نملأها. الفتحة ممكن تفضل فتحة للأبد لو
  /// رسايلها اتمسحت مسح نهائي، فمش بنعيد المحاولة كل دورة.
  final Set<int> _holesTried = <int>{};

  /// إعداد الرسايل المختفية في المحادثة (ثواني). 0 = مقفول.
  late int _disappearingSeconds;

  /// بيتغير لما عضو تاني يغيّر الإعداد (بث على قناة المحادثة).
  StreamSubscription<Map<String, dynamic>>? _disappearingSub;

  /// مؤقت بيشيل الرسايل اللي عدّى وقتها من الشاشة في لحظتها.
  Timer? _expiryTimer;

  /// فحص صحة القناة كل 5 دقايق: السوكيت ممكن يموت من غير ما يبلّغ (نص
  /// مفتوح)، وساعتها العميل فاكر إنه subscribed ومفيش رسايل بتوصل. في
  /// الحالة السليمة الفحص ده مبيعملش أي نداء شبكة.
  Timer? _healthTimer;
  Timer? _readTimer;
  bool _loadingOlder = false;

  /// أول لحظة في الشاشة: القايمة فاضية لحد ما الرسايل توصل، فبنعرض تحميل
  /// مش «مفيش رسايل لسه». من غيره المستخدم بيشوف رسالة فراغ كاذبة ٢-٥ ثواني.
  bool _settled = false;

  /// أول صفحة رسايل وصلت (أو الكاش كان فيه حاجة). قبل كده الشاشة بتبقى
  /// هيكل تحميل، وممنوع تظهر «مفيش رسايل لسه» وهي لسه بتجيب.
  bool _firstPageArrived = false;

  /// آخر مرة اتفتحت فيها قائمة أفعال الرسالة.
  ///
  /// الكليك اليمين بيوصل من مسارين (Listener على المؤشر + GestureDetector)،
  /// والقفل الزمني بيمنع قائمتين فوق بعض من غير ما يعلق لو الشيت ما فتحش.
  static const Duration _actionsDedupe = Duration(
      milliseconds: 500); // design-lint: ok (منع فتح القائمة مرتين، مش حركة)

  late final Cooldown _actionsGate =
      Cooldown(clock: widget.clock, window: _actionsDedupe);

  /// true لو فيه قائمة اتفتحت في نفس اللحظة دي (فنتجاهل التكرار).
  bool _actionsTooSoon() => _actionsGate.tooSoon();

  /// تايمر أول لحظة الفراغ — بيتلغي في dispose عشان ما يفضلش معلّق.
  Timer? _settleTimer;
  bool _hasMore = true;

  /// آخر revision محفوظ للمحادثة — بيتقرأ من الكاش وبيتبعت للمزامنة.
  int _cachedRevision = 0;

  /// حارس تفريغ الطابور: التفريغ بيتنادى من أكتر من مكان (فتح، رجوع
  /// للتطبيق، بعد الإرسال) وكان ممكن يشتغل مرتين على نفس العناصر.
  bool _flushing = false;

  /// إمتى بدأ التفريغ الشغّال دلوقتي.
  ///
  /// الحارس لوحده مش كفاية: تفريغ علّق في نص نداء شبكة بيسيب [_flushing]
  /// true للأبد، وساعتها كل دورة إعادة محاولة بترجع في صمت — والطابور
  /// بيقف والساعة على الرسايل بتفضل شغالة ساعات.
  DateTime? _flushingSince;

  /// رسايل بيتبعتوا دلوقتي على المسار المباشر (مش الطابور).
  /// المراجعة ما تلمسهمش: رد النداء نفسه هو اللي بيحسم حالتهم.
  final Set<String> _directSends = <String>{};

  /// عدد نداءات التحقق الفاشلة المتتالية لكل رسالة معلّقة.
  ///
  /// نداء فاشل واحد مش دليل إن الرسالة ضاعت، لكن نداء بيفشل كل ١٥ ثانية
  /// للأبد معناه فقاعة «بتتبعت» من غير أي أثر. بعد [maxReconcileFailures]
  /// بنعلّمها فاشلة — علامة خطأ بزرار «حاول تاني» أصدق من ساعة كدّابة.
  final Map<String, int> _reconcileFailures = <String, int>{};
  static const int maxReconcileFailures = 3;

  /// الـclient_msg_id للرسايل اللي لسه في طابور الإرسال. الساعة بتتعرض
  /// للفقاعة اللي هنا بس (أو اللي إرسالها المباشر شغال)، مش لأي فقاعة
  /// محلية قديمة.
  final Set<String> _queuedIds = <String>{};

  /// مؤقّت المراجعة: بيفحص اللي لسه «بتتبعت» كل ١٥ ثانية.
  Timer? _pendingTimer;

  /// كشف سؤال واحد شغّال دلوقتي.
  bool _reconciling = false;
  String? _error;

  /// الرسالة المردود عليها دلوقتي (لو فيه رد مفتوح).
  ChatMessage? _replyingTo;

  /// «رد خاص»: معرّف الشخص اللي الرد متوجّه له بعينه (جروبات بس).
  /// «رد خاص»: الحالة بتتسجّل هنا بس، ومش بتتبعت في الميتاداتا (شوف
  /// `_sendText`). الحقل سايبه لحد ما الفلترة على السيرفر تتبني — ساعتها
  /// بس يرجع يتكتب في `private_to`.
  // ignore: unused_field
  String? _privateReplyUid;

  /// مفاتيح الفقاعات — بنستخدمها عشان نقفز للرسالة الأصلية.
  final Map<String, GlobalKey> _bubbleKeys = <String, GlobalKey>{};

  /// الرسالة اللي رحنا لها دلوقتي — بتتلوّن لحظة عشان المستخدم يشوفها.
  final ValueNotifier<String?> _highlightedMessageId =
      ValueNotifier<String?>(null);

  /// وضع البحث جوه المحادثة: شريط في الهيدر بسهمين وعدّاد، زي الـAPK.
  bool _searchMode = false;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  List<ChatMessage> _searchResults = const <ChatMessage>[];
  int _searchIndex = 0;
  bool _searchBusy = false;

  /// الفيديو اللي الشات طلب منه يشتغل تلقائيًا (صامت) لأنه بان في الشاشة.
  String? _autoplayId;
  bool _autoplayScheduled = false;

  String? _searchType;
  int? _searchDays;
  String? _searchSender;

  /// يوم بعينه (فلتر «تاريخ»): الرسايل بتتقصّ على اليوم ده بس.
  DateTime? _searchDay;

  /// زرار التقويم في شريط البحث — منتقي التاريخ بيتفتح تحته بالظبط (م-٣).
  final GlobalKey _searchCalendarKey = GlobalKey();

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

  /// مين يقدر يبعت في المجموعة زي ما السيرفر قال (`patch_137`).
  ///
  /// `null` = العمود لسه مش على السيرفر، فمفيش قفل ولا سطر توضيحي — نفس
  /// قاعدة صف «من يقدر يبعت» في معلومات المجموعة. القيمة بتتحدّث لما
  /// أرجع من معلومات المجموعة، ولما توصل رسالة نظام (التغيير بيتبعت
  /// كرسالة نظام، فالعضو التاني بيعرف من غير ما يقفل الشات).
  String? _sendPermission;

  /// المشرفين بس اللي بيبعتوا في المجموعة دي وأنا مش منهم؟
  bool get _adminsOnlyForMe =>
      widget.chat.isGroup &&
      _sendPermission == ChatSendPermission.admins &&
      !widget.chat.isAdmin;

  /// قراءة صف المحادثة مرة واحدة للاتنين: «من يقدر يبعت» ومدة اختفاء
  /// الرسايل.
  ///
  /// الحقلين في نفس الصف على السيرفر، وكان كل واحد بيعمل قراءة لوحده —
  /// يعني قراءتين متطابقتين لنفس الصف في نفس لحظة فتح الشات. القياس على
  /// ٢٥٧: قراءتين بـ٦٠٠ و٧٣٥ مللي وإحنا لسه بنفتح. دلوقتي نداء واحد،
  /// والنداءات المتزامنة بتستنى نفس الـfuture بدل ما تكرره.
  Future<void>? _chatRowFetch;

  Future<void> _refreshChatRow() =>
      _chatRowFetch ??= _fetchChatRow().whenComplete(() {
        _chatRowFetch = null;
      });

  Future<void> _fetchChatRow() async {
    ChatMeta? fresh;
    try {
      fresh = await widget.repository.loadChatMeta(widget.chat.id);
    } catch (error, stack) {
      // الشبكة وقعت — القيم اللي معانا هي اللي بتتحكم. أي فشل تاني
      // (صلاحيات/شكل رد) بيتسجل بدل ما الشاشة تفضل على قيمة قديمة للأبد.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.refreshRow');
      }
      return;
    }
    if (!mounted || fresh == null) return;
    final String? permission = fresh.sendPermission;
    final int? seconds = fresh.disappearingSeconds;
    final bool permissionChanged =
        permission != null && permission != _sendPermission;
    final bool secondsChanged =
        seconds != null && seconds != _disappearingSeconds;
    if (!permissionChanged && !secondsChanged) return;
    setState(() {
      if (permissionChanged) _sendPermission = permission;
      if (secondsChanged) _disappearingSeconds = seconds;
    });
  }

  /// اللي أنا حاظرهم — بنستخدمه عشان ما نعرضش "بيكتب" من حد حاظره.
  final Set<String> _blockedIds = <String>{};

  /// الرسايل المثبتة في المحادثة (الأحدث تثبيتًا الأول).
  List<ChatMessage> _pinned = <ChatMessage>[];

  final StickerStore _stickers = StickerStore();

  /// وضع التحديد: ids الرسايل المختارة. الضغط المطول بيدخل عليه،
  /// والدوس بيضيف/يشيل، والشريط العلوي بيبقى العدد والأفعال.
  final Set<String> _selection = <String>{};

  /// وضع التحديد **مفتوح** حتى لو مفيش رسالة متحددة.
  ///
  /// قبل كده الحالة كانت متستنتجة من `_selection.isNotEmpty`، فبند
  /// «تحديد رسايل» في قائمة ⋮ ما كانش يقدر يفتح الوضع من غير ما تحدد
  /// رسالة الأول — يعني البند مالوش معنى. دلوقتي الوضع فلاج مستقل.
  bool _selectMode = false;

  bool get _selecting => _selectMode || _selection.isNotEmpty;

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

  /// اتشالت صلاحية الوصول للمحادثة (طرد من المجموعة أو حذف المحادثة).
  /// لما تبقى true، الـdispose ما بيحفظش الكاش المحلي تاني: الحفظ كان
  /// بيرجّع رسايل المجموعة اللي اتشال منها المستخدم للقرص بعد ما اتمسحت.
  bool _accessRevoked = false;

  /// خرجت من المجموعة (أو اتأكد إنك مش عضو) والشاشة لسه مفتوحة: الكومبوزر
  /// بيتقفل ويقول السبب، بدل ما يقبل كتابة وإرسال يرجّع خطأ سيرفر.
  bool _leftGroup = false;

  /// مؤقّت تنظيف اللينكات الموقّعة المنتهية.
  ///
  /// اللينك الموقّع عمره ٥٥ دقيقة، والخريطة كانت بتكبر مع كل صورة
  /// وكل فيديو اتفتح في الجلسة، والمدخلات المنتهية بتفضل فيها لحد ما
  /// الشاشة تتقفل. مؤقّت واحد كل ٥ دقايق بيمسح اللي فات — أرخص من فحص
  /// عند كل قراءة، وبيتشال في dispose زي باقي المؤقّتات.
  Timer? _signedUrlsSweep;

  /// ترتيب الحفظ: الرسايل الأول، والـrevision بعدها وبنفس اللقطة.
  final CacheSaveGuard _cacheSaveGuard = CacheSaveGuard();
  static const Duration _cacheSaveDebounce =
      Duration(seconds: 2); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  /// لينكات موقّعة للمرفقات — المفتاح هو id الرسالة مش المسار.
  ///
  /// اللينك الموقّع بيموت بعد ساعة. لو خزّناه بالمفتاح الغلط، الصورة
  /// بتفضل "مكسورة" لحد ما الشات يتقفل ويتفتح. فبنخزّن وقت الانتهاء
  /// مع اللينك، وبنجدده قبل ما يموت.
  final Map<String, _SignedMedia> _signedUrls = <String, _SignedMedia>{};

  /// عدد الرفعات الشغالة دلوقتي.
  ///
  /// قبل كده كان بوليان: أول ملف بيرفع بيقفل كل حاجة، فأي ملف تاني
  /// بيتصاد بالرسالة «في حاجة بتتبعت دلوقتي — استنى تخلص» ورسالة نصية
  /// عادية كانت بتستنى كمان. واتساب بيسمح بكل ده بالتوازي، وكل رفع
  /// عنده نسبته. العدّاد بيخلّي الكومبوزر يعرف إن في رفع شغال من غير
  /// ما يمنع اللي بعده.
  int _activeUploads = 0;

  bool get _sendingMedia => _activeUploads > 0;

  void _uploadStarted() => setState(() => _activeUploads++);

  void _uploadFinished() {
    if (!mounted) return;
    setState(
        () => _activeUploads = _activeUploads > 0 ? _activeUploads - 1 : 0);
  }

  /// منتقي ملفات مفتوح دلوقتي. أثناءه المايك مقفول: «ملفات وصوت» بيفتح
  /// منتقي النظام اللي بياخد لحظة، والمستخدم كان بيدوس تاني في نفس المكان
  /// فيلاقي نفسه بيسجّل رسالة صوتية بدل ما يفتح الملفات.
  bool _picking = false;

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

  /// اسم اللي بيترفع: «الصورة» / «الفيديو» / «الملف» / «الرسالة الصوتية».
  String _uploadLabel = '';

  /// آخر خطأ رفع — بيظهر معاه زرار «إعادة المحاولة».
  String? _uploadError;

  /// إعادة المحاولة: بتعيد نفس الرفع بنفس الملف ونفس التعليق.
  Future<void> Function()? _uploadRetry;

  /// سقفا العلامات: آخر رسالة وصلت جهاز الطرف التاني (✓✓ رمادي)، وآخر
  /// رسالة قرأها (✓✓ أزرق). الاتنين بيتحركوا للأمام بس — أي إشارة متأخرة
  /// أو ناقصة ما ترجّعش العلامة لورا.
  /// Notifier مش حقل عادي: السقف بيتحرك مع كل إشارة وصول أو قراءة،
  /// والحقل العادي كان بياخد setState على الشاشة كلها عشان لون تكتين.
  /// كده التكات هي اللي بتتبني، مش القايمة والهيدر والكومبوزر.

  /// أعلى رقم قرأه الطرف التاني — ده اللي بيحدد العلامة، زي النسخة
  /// اللي كانت شغالة (5992c21a). رقم واحد بسيط، مش سقفين.
  int _readCeiling = 0;

  final ValueNotifier<ReceiptCeilings> _ceilings =
      ValueNotifier<ReceiptCeilings>(const ReceiptCeilings());
  Timer? _tickTimer;

  /// مؤشر الكتابة: آخر إشارة وصلت من كل عضو + تنضيف القديم.
  late final TypingService _typing =
      TypingService(repository: widget.repository, myUserId: widget.me.id);
  final ValueNotifier<Map<String, DateTime>> _typers =
      ValueNotifier<Map<String, DateTime>>(<String, DateTime>{});
  StreamSubscription<TypingEvent>? _typingSub;

  /// مفتاح الإدخال بيبعت؟ الويب ببيبعت بـEnter دايمًا، والموبايل بيتبع
  /// `chat.enter_sends` من الإعدادات.
  bool get _enterSends => enterSendsEnabled(webDefault: widget.enterSends);
  StreamSubscription<int>? _receiptSub;
  StreamSubscription<String>? _pinSub;
  StreamSubscription<int>? _deliverySub;
  StreamSubscription<Map<String, dynamic>>? _userReceiptSub;
  Timer? _typingSweep;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  /// آخر ظهور للطرف التاني في المحادثة الفردية (profiles.last_seen_at).
  /// في الجروب مش بنسأل: العنوان بيقول عدد الأعضاء.
  DateTime? _otherLastSeen;
  Timer? _presenceTimer;

  /// في الجروب: لما عضو يقرأ بنسأل السيرفر عن أقل رقم على طول، بدل ما
  /// نستنى الدورة الجاية (20 ثانية).
  Timer? _receiptRefresh;

  /// إشارة الكتابة بتتبعت كل 3 ثواني بالكتير، ومبتختفيش قبل 4 ثواني،
  /// عشان ما نغرقش القناة بإشارة مع كل حرف.
  static const Duration _typingThrottle =
      Duration(seconds: 3); // design-lint: ok (مؤقت أو مهلة، مش حركة)
  static const Duration _typingLifetime =
      Duration(seconds: 6); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  /// تسجيل رسالة صوتية: الحالة والمؤقت اللي بيعرض الثواني.
  bool _recording = false;

  /// طلب الميك شغال: الإذن لسه معلّق أو `getUserMedia` لسه ما ردّتش.
  ///
  /// منفصلة عن [_recording] عن قصد: «بنسأل» مش «بنسجل». الشاشة بتعرض
  /// الانتظار، ومفيش عدّاد ولا نقطة حمرا لحد ما الصوت يبدأ فعلًا.
  bool _startingRecording = false;

  /// ماكينة التسجيل الصوتي السبع حالات (المرحلة ٢).
  ///
  /// بتتعمل مرة واحدة مع الشاشة، وبتتقفل في [dispose]. لو
  /// [FeatureFlags.voiceLockAndPause] اتقفل، الكومبوزر ما بيشوفهاش
  /// والسلوك القديم (ضغطة تبدأ التسجيل) بيرجع بالكامل.
  VoiceRecordController? _voice;

  /// مخزن تسجيل الويب (بايتس في الذاكرة). null على الموبايل، واللي بيقرا
  /// التسجيل بعد كده بيعرف من هنا إنه على الويب.
  WebVoiceTempFileStore? _voiceWebStore;

  /// رقم محاولة بدء التسجيل. كل ضغطة بترفع الرقم، فأي نتيجة بترجع لمحاولة
  /// بقت قديمة بتترمي بدل ما تلمس حالة المحاولة الجديدة.
  int _micAttempt = 0;

  /// محاولة البدء الشغالة دلوقتي (null = مفيش).
  ///
  /// `getUserMedia` بتتسلسل عليها: مفيش طلبين ميك في نفس الوقت. المسجل
  /// واحد، والنداء المتوازي كان بيسيب ستريم مفتوح من غير صاحب.
  Future<void>? _micStartInFlight;

  /// التسجيل مش مدعوم على المنصة دي (متصفح من غير MediaRecorder مثلًا).
  /// الزرار بيفضل ظاهر بس بيشرح السبب بدل ما يبان ميّت.
  bool _voiceUnsupported = false;

  /// لقياس ارتفاع الكومبوزر عشان الرسائل تظهر فوقه مش فوقه.
  final GlobalKey _composerKey = GlobalKey();

  static const double _pinnedBarMinHeight = 48;

  /// شفافية بيّلة التاريخ في الهيدر: 0 = اسم المحادثة، 1 = البيّلة.
  /// بتتحرك مع السكرول من غير setState.
  final ValueNotifier<double> _scrollUpFade = ValueNotifier<double>(0);

  /// اليوم اللي في أعلى الشاشة — نص البيّلة.
  final ValueNotifier<String> _topDay = ValueNotifier<String>('');

  /// البيّلة ظاهرة دلوقتي؟ بتظهر مع السكرول وتتلاشى بعد [dayPillHold] من
  /// آخر حركة، عشان ما تفضلش قاعدة فوق الرسايل وهي واقفة.
  final ValueNotifier<bool> _dayPillHeld = ValueNotifier<bool>(false);
  Timer? _dayPillTimer;

  /// قراءة مواضع فواصل الأيام مرة واحدة في الفريم مش مرة لكل حدث سكرول.
  bool _topDayScheduled = false;

  /// ظاهر/مخفي زر «انزل تحت». المسافة محسوبة من أحدث طرف بالقائمة المعكوسة.
  final ValueNotifier<bool> _farFromBottom = ValueNotifier<bool>(false);

  static const double _fabHideWithin = 240;

  /// مفاتيح الصفوف المبنية حاليًا، لاختيار تاريخ أول رسالة ظاهرة في الهيدر.
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};
  final Map<String, String> _messageDayLabels = <String, String>{};

  /// مفاتيح فواصل الأيام المحتفظ بها بحد أقصى عملي.
  static const int maxDayKeys = 60;
  final Map<String, GlobalKey> _dayKeys = <String, GlobalKey>{};
  final Map<String, String> _dayLabels = <String, String>{};

  /// ثواني التسجيل الجارية لشريط «بنسجل …» (المسار القديم، بيتفعّل بس لو
  /// `FeatureFlags.voiceLockAndPause` اتقفل). الستريم الحقيقي في الإنتاج هو
  /// `VoiceRecordController.elapsed`، والعدّاد ده بيتصفّر عند البدء وبس —
  /// مفيش مؤقّت بيعدّ هنا.
  final ValueNotifier<int> _recSeconds = ValueNotifier<int>(0);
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

  /// عرفنا المحفوظات ولا لسه؟ الشيل مابيبدأش قبل كده: لو شيلنا قبل ما
  /// نعرف، الرسالة المحفوظة بتتمسح في أول فريم ومش بترجع.
  bool _starredLoaded = false;

  /// ردود الفعل: message_id → (إمبوجي → عدد + إمبوجي بتاعي).
  Map<String, ReactionSummary> _reactions = <String, ReactionSummary>{};

  /// الرسايل اللي سألنا عن ردود فعلها خلاص — عشان ما نكرّرش نفس
  /// الاستعلام مع كل رسالة جديدة بتوصل.
  final Set<String> _reactionsLoaded = <String>{};

  /// استطلاعات الرسايل المعروضة: message_id → استطلاع (patch_172).
  Map<String, Poll> _polls = <String, Poll>{};

  /// الرسايل اللي سألنا عن استطلاعاتها خلاص.
  final Set<String> _pollsLoaded = <String>{};

  /// استطلاعات فيها طلب تصويت في الطريق — اللمس بيتقفل عليها لحد ما يرد
  /// السيرفر، عشان ضغطتين بسرعة ما يبعتوش نتيجتين متضادتين.
  final Set<String> _pollBusy = <String>{};

  StreamSubscription<String>? _pollSub;
  Timer? _pollRefresh;

  /// طابور عمليات لكل رسالة. ضغطتين بسرعة على نفس الرسالة بيتبعتوا
  /// بالترتيب، فمفيش رد قديم بيسبق رد أحدث ويحط شكله مكانه.
  final Map<String, Future<void>> _reactionOps = <String, Future<void>>{};

  /// رقم آخر تغيير على تفاعلات كل رسالة. أي رد (من الطابور أو من realtime)
  /// بدأ قبل رقم أحدث بيرجع من غير ما يكتب.
  final Map<String, int> _reactionVersion = <String, int>{};

  /// رسايل عليها عملية نجمة شغالة. ضغطة تانية عليها بتتجاهل لحد ما الطلب
  /// يخلص — فالرجوع عند الفشل بيرجّع الشكل اللي كان قبلها بالظبط.
  final Set<String> _starBusy = <String>{};
  StreamSubscription<String>? _reactionSub;
  Timer? _reactionRefresh;
  late final PostSendHousekeeping _postSendHousekeeping;

  /// إشارات التثبيت من الطرف التاني (نفس قناة المحادثة).
  Timer? _pinRefresh;

  /// الإمبوجيهات المتاحة للرد السريع.
  static const List<String> _reactionEmojis = <String>[
    '❤️',
    '👍',
    '😂',
    '😮',
    '😢',
    '🙏'
  ];
  bool _photoChanged = false;

  /// رسايل المحادثة دي المستنية النت.
  int _outboxCount = 0;

  /// فيه رسالة دخلت الطابور بسبب **انقطاع نت** (مش رفض سيرفر ولا rate limit).
  /// `NetworkStatus` ممكن يقول «متصل» وإحنا لسه بناخد أخطاء شبكة (بلجن
  /// الشبكة بيتأخر، والويب بيعتمد على `navigator.onLine`)، فالشريط كان
  /// بيقول «بتتبعت دلوقتي» لرسالة مش بتتبعت خالص. العلم ده بيتشال أول ما
  /// الشبكة ترجع فعلًا.
  bool _queuedOffline = false;

  /// رسايل السيرفر رفضها نهائيًا: بتظهر في شريط فوق مربع الكتابة بزر
  /// "حاول تاني" بدل ما تفضل تعيد بصمت.
  int _outboxFailed = 0;

  /// آخر حالة شبكة معروفة من المتصفح (navigator.onLine).
  // الشبكة بتتغير من برّه الشاشة، فالإشارة في ValueNotifier عشان
  // بانر الانقطاع بس هو اللي يتبني، مش الشاشة كلها.
  final ValueNotifier<bool> _online = ValueNotifier<bool>(true);

  /// تركيز حقل الكتابة: الحد بيتحول ذهبي 2 عند التركيز (المواصفة).
  final FocusNode _composerFocus = FocusNode();
  final ValueNotifier<bool> _composerFocused = ValueNotifier<bool>(false);

  /// الحضور اللحظي: قناة presence المحادثة. لو ما اتصلتش، «متصل الآن»
  /// بيرجع لـ lastSeenOf زي الأول.
  /// النسبة اللي شاشة المعاينة بتستقبلها أثناء الرفع (null = الشاشة مقفولة).
  ValueNotifier<double>? _previewProgress;

  ChatPresence? _presence;
  StreamSubscription<Set<String>>? _presenceSub;

  /// Notifier مش Set عادي: الحضور بيغيّر سطر «متصل الآن» في العنوان بس،
  /// وكان بياخد setState على الشاشة كلها مع كل عضو داخل أو خارج.
  final ValueNotifier<Set<String>> _liveOnline =
      ValueNotifier<Set<String>>(const <String>{});

  /// مؤقت إعادة المحاولة لأقرب موعد محفوظ في الطابور.
  Timer? _outboxRetry;
  int _outboxRetryGeneration = 0;
  StreamSubscription<bool>? _networkSub;

  /// رجوع الاشتراك الحيّ (قناة المستخدم) بعد انقطاع.
  ///
  /// على الموبايل `NetworkStatus` بيقول true على طول، فده الإشارة الوحيدة
  /// اللي بتقول إن الشبكة رجعت فعلًا. من غيرها الرسالة المستنية كانت
  /// بتستنى الباك أوف (لحد ١٠ دقايق) بعد رجوع الشبكة.
  StreamSubscription<String>? _reconnectSub;
  String? _playingVoiceUrl;

  /// مسار الرسالة اللي بتتشغّل دلوقتي (مش اللينك).
  ///
  /// على الويب بنشغّل لينك موقّع جديد كل مرة، واللينك بيتغيّر مع كل طلب،
  /// فالمقارنة باللينك كانت بتخلي الضغطة التانية على رسالة شغالة تفتكرها
  /// رسالة جديدة وتعيد التشغيل من الأول بدل ما توقف.
  String? _playingVoicePath;

  /// موضع تشغيل الرسالة الصوتية.
  ///
  /// ValueNotifier واحدة بتتحدّث من نبضة كل ٢٠٠ مللي في الشات (من
  /// [VoiceProgressClock])، وفقاعة الصوت الشغالة هي اللي بتسمعها. قبل كده
  /// كل نبضة كانت بتمشي في setState على الشاشة كلها.
  /// المسار اللي بيتنزّل دلوقتي: مؤشر صغير جوه زر التشغيل بدل ما الدوس
  /// يبان كأنه ما عملش حاجة.
  String? _voiceLoadingPath;

  final ValueNotifier<Duration> _voicePosition =
      ValueNotifier<Duration>(Duration.zero);
  StreamSubscription<PlayerState>? _voiceStateSub;

  /// مؤقت نبض الشريط: بيقرا الموضع الحقيقي كل ٢٠٠ مللي.
  ///
  /// الستريم لوحده مش كفاية على الويب (شوف [VoiceProgressClock])، ومؤقت
  /// ثابت في الشات هو اللي بيملأ الفراغ.
  Timer? _voiceTick;
  final VoiceProgressClock _voiceClock = VoiceProgressClock();
  ProcessingState _voiceState = ProcessingState.idle;

  /// آخر حالة تشغيل شوفناها من المشغل: منها بنعرف إن الوقفة جت من برّه
  /// (تحميل المقطع بيمرّ بـ`playing = false` كمان، وده مش وقفة).
  bool _voicePlaying = false;

  /// طول الرسالة الصوتية اللي بتتشغّل دلوقتي.
  ///
  /// الساعة بتزوّد الزمن لوحدها لما المشغل يفضل `buffering`، فمن غير السقف
  /// ده الشريط بيعدّي آخر الرسالة ويفضل ماشي لو `completed` ما وصلش.
  Duration _voiceTotal = Duration.zero;

  /// التشغيل واقف مؤقتًا (مش خلص): الشريط والموضع بيفضلوا زي ما هم.
  bool _voicePaused = false;

  /// شغل الفيديو الجاري (ضغط) — التسمية والنسبة اللي بتتعرض فوق الكومبوزر.
  ///
  /// النسبة Notifier لنفس سبب [_uploadProgress]: الضغط بيبلّغ تقدّم
  /// باستمرار، والبناء الكامل للشاشة مع كل نبضة بياكل فريمات.
  String? _videoJobLabel;
  final ValueNotifier<double?> _videoJobProgress = ValueNotifier<double?>(null);

  /// هل احنا في آخر المحادثة؟ (القائمة معكوسة: 0 = الأحدث)
  bool _atBottom = true;

  /// أقصى عدد رسائل بنحتفظ بيها في الذاكرة للشات المفتوح.
  static const int _maxHeld = kMaxHeldMessages;

  /// ميزانية فك الكاش في الفريم الواحد بالمللي.
  ///
  /// الفك محدود بالوقت مش بعدد ثابت: رسالة تقيلة ورسالة خفيفة مش زي
  /// بعض، والجهاز البطيء مش زي السريع. ٢ مللي على إطار ١٢٠Hz (٨.٣٣ms)
  /// بيسيبوا أكتر من ٦ مللي للبناء والرسم؛ ٨ مللي كانوا بياكلوا ٩٦% من
  /// الإطار على Helio G200 وأول سكرول بعد الفتح كان بيتقطّع.
  static const int _cacheDecodeBudgetMs = 2;

  /// أقل عدد رسايل بتتفك في أول دفعة حتى لو الميزانية خلصت — أول شاشة
  /// لازم يبقى فيها رسايل، مش فاضية.
  static const int _cacheFirstChunkMin = 4;

  /// أقصى عدد عناصر بنفحصها في الفريم الواحد، حتى لو كلهم اترموا بالفلترة.
  ///
  /// لازم في الحلقتين (أول دفعة وتكميل الكاش): الفلترة أرخص من المللي،
  /// فلو الكاش كله مفلتر الساعة ما بتتحركش والحلقة بتلف على الباقي كله
  /// في فريم واحد — نفس التقطيع اللي الفك المتدرّج موجود عشان يمنعه.
  static const int _cacheMaxScanPerFrame = 80;

  /// مفتاح رجوع: `--dart-define=CHUNKED_CACHE_DECODE=false` بيرجّع الفك
  /// القديم (كله مرة واحدة) من غير أي تغيير تاني.
  static const bool kChunkedCacheDecode =
      bool.fromEnvironment('CHUNKED_CACHE_DECODE', defaultValue: true);

  /// اتأكدنا إن أول فريم اترسم.
  bool _firstFramePainted = false;

  /// استعلام الرسايل طلع (بقى على السلك).
  bool _messagesRequested = false;

  /// الشغل المؤجّل بدأ خلاص.
  bool _deferredStarted = false;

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
      final cutoff = DateTime.now().subtract(_typingLifetime);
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

  /// الشغل المؤجّل بيمشي لما الشرطين يتحققوا: أول فريم اترسم، واستعلام
  /// الرسايل طلع. الاتنين مش مضمون ترتيبهم: الاستعلام بيعتمد على الكاش
  /// (يعني ممكن يتأخر عن الفريم)، والفريم ممكن يتأخر لو الكاش كبير.
  void _maybeStartDeferred() {
    if (_deferredStarted || !_firstFramePainted || !_messagesRequested) return;
    if (!mounted) return;
    _startDeferredWork();
  }

  /// الحفظ بيتم بعد ثانيتين من آخر تغيير، أو فورًا لما الشات يتقفل
  /// أو التطبيق يروح للخلفية.
  void _scheduleCacheSave() {
    // بعد سحب الوصول مفيش حفظ خالص: مؤقت هنا معناه لقطة بتتكتب بعد
    // `purgeLeftChat` وبترجّع رسايل المجموعة للكاش.
    if (_accessRevoked) return;
    _cacheSaveTimer?.cancel();
    _cacheSaveTimer = Timer(_cacheSaveDebounce, () {
      _cacheSaveTimer = null;
      unawaited(_saveCacheSnapshot());
    });
  }

  Future<void> _flushCacheSave() async {
    final timer = _cacheSaveTimer;
    if (timer == null) return;
    timer.cancel();
    _cacheSaveTimer = null;
    await _saveCacheSnapshot();
  }

  /// حفظ لقطة واحدة من الرسايل، وبعدها الـrevision.
  ///
  /// قبل كده كان `save` بيتدبّس و`saveRevision` بيتنادى فورًا: لو التطبيق
  /// اتقفل بينهم، الـrevision اتحفظ والرسايل لأ، والمزامنة بعدها بتفترض إن
  /// كل اللي قبل الـrevision متخزّن — يعني رسايل بتتخطّى للأبد.
  Future<void> _saveCacheSnapshot() async {
    // قبل معرفة المحفوظين، `_visible()` ممكن تكون شايلة رسالة محفوظة وقتها
    // عدّى — والحفظ بيها بيمسحها من الكاش للأبد. بنستنى النجمة، بس بسقف
    // زمني: لو نداء النجمة علّق، الكاش ما يفضلش من غير حفظ طول الجلسة.
    if (!_starredLoaded &&
        WallClock.now().difference(_openedAt) < _starredSaveGrace) {
      return;
    }
    final revision = _cachedRevision;
    // اللقطة بتتاخد هنا مش جوه الـclosure: الحفظ ممكن يتأخر، و`_pendingDeletes`
    // بيتفضّى مع الخروج — فاللقطة المتأخرة كانت بتشيل رسالة مستنية تراجع
    // من الكاش قبل ما نعرف السيرفر قبلها ولا لأ.
    final snapshot = _cacheMessages();
    LocalMessageStore.lastSaveSource = 'chat';
    final wrote = await _cacheSaveGuard.save(
      // البصمة بتتكتب مع اللقطة بنفس الـrevision: الفتحة الجاية بتعتمد
      // عليها في تحديد استعلام المزامنة قبل الفك.
      saveMessages: () =>
          _store.save(widget.chat.id, snapshot, revision: revision),
      revision: revision,
      saveRevision: (rev) => _store.saveRevision(widget.chat.id, rev),
    );
    // وصل revision أحدث وإحنا بنحفظ: اللقطة الجاية هي اللي تحمله.
    if (wrote && _cachedRevision > revision) _scheduleCacheSave();
  }

  /// الرسايل اللي بتتحفظ في الكاش: المعروضة + اللي مستنية مهلة التراجع.
  ///
  /// اللي مستنية تراجع لسه مش مخفية على السيرفر. لو اللقطة شالتها وهي
  /// مستنية وأخفاءها فشل (أو النت قطع)، الرسالة كانت تختفي من الكاش وما
  /// ترجعش غير بمزامنة كاملة. الإخفاء اللي بينجح بيتسجّل في طقم المخفي
  /// جوه `LocalMessageStore`، والتحميل بيفلتره — فالحفظ هنا مايقررش لوحده.
  List<ChatMessage> _cacheMessages() {
    final shown = _visible();
    if (_pendingDeletes.isEmpty) return shown;
    final present = shown.map((m) => m.id).toSet();
    final pending = <ChatMessage>[
      for (final entry in _pendingDeletes.values)
        if (!present.contains(entry.message.id)) entry.message,
    ];
    if (pending.isEmpty) return shown;
    return <ChatMessage>[...shown, ...pending]
      ..sort((a, b) => a.seq.compareTo(b.seq));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // بنتابع التنقل: لما شاشة تفتح فوق المحادثة أو تقفل، بنقول لخدمة
    // الإشعارات مين قدام المستخدم دلوقتي. من غير كده كانت بتسكت عن شات
    // مش مفتوح، وتنبّه عن شات مفتوح (بعد ما ترجع من شات فتحته من إشعار).
    final route = ModalRoute.of(context);
    if (route is PageRoute) appRouteObserver.subscribe(this, route);
  }

  /// شاشة فوق المحادثة اتقفلت: المحادثة دي رجعت قدام المستخدم.
  @override
  void didPopNext() {
    NotificationService.instance.setActiveChat(widget.chat.id);
  }

  /// شاشة تانية فتحت فوق المحادثة: المستخدم مش شايفها دلوقتي.
  @override
  void didPushNext() {
    NotificationService.instance.setActiveChat(null);
  }

  /// حد حقل الكتابة بيتحوّل ذهبي لما الحقل ياخد التركيز.
  void _onComposerFocusChanged() {
    if (!mounted || _composerFocused.value == _composerFocus.hasFocus) return;
    if (_composerFocus.hasFocus) {
      unawaited(SupabaseConnectionWarmup.onFirstComposerFocus());
    }
    _composerFocused.value = _composerFocus.hasFocus;
  }

  @override
  void dispose() {
    // مستمع Escape بيتشال مع الشاشة، وإلا بيفضل ماسك مفتاح على مستوى
    // التطبيق بعد ما الشات يتقفل.
    HardwareKeyboard.instance.removeHandler(_handleEscape);
    _coalesceRebuild?.cancel();
    _coalesceRebuild = null;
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

  // قناة الـ realtime بتتقفل واحنا في الخلفية، وبتتفتح تاني لما نرجع
  // (وبتجيب أي رسايل فاتت مع الفتح).
  /// رجوع للتطبيق: بنسحب أي رسالة بعد آخر seq عندنا. FCM مش مصدر
  /// وحيد — إشعار ممكن يضيع أو يتأخر، والرسالة نفسها لازم توصل.
  Future<void> _syncAfterResume() async {
    // سحب متواصل مش صفحة واحدة: صفحة واحدة كانت بتسيب أي فجوة أكبر من
    // ١٠٠ رسالة ناقصة للأبد، لأن loadOlder بيسحب «قبل أقدم رسالة محمّلة»
    // فمش بيلمس الفتحة اللي في النص.
    await _catchUp();
  }

  /// المؤقتات الدورية للشات المفتوح: علامة القراءة (شبكة أمان للجروب)،
  /// مراجعة الرسايل المعلّقة، وآخر ظهور في الفردي.
  ///
  /// في دالة لوحدها عشان الإيقاف في الخلفية والرجوع للمقدمة يشغّلوها
  /// بنفس التعريف. تعريفها في `initState` لوحده كان معناه إن الرجوع
  /// للمقدمة ما بيرجّعهاش، وتكرارها في المكانين معناه نسختين تفرّقوا.
  void _startLiveTimers() {
    // علامة القراءة بتتأخر عن الرسالة (الطرف التاني بيفتح الشات بعدها).
    // في الفردي مفيش سؤال دوري: القراءة بتوصل لحظيًا من إشارة القناة
    // (`_typing.receipts`) ومن قناة المستخدم، والسؤال كان ٣ طلبات في
    // الدقيقة لكل محادثة مفتوحة من غير أي معلومة جديدة. الجروب ليه
    // شبكة أمان كل ٦٠ ثانية: السقف فيه أضعف عضو، فالسؤال فيه معنى.
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      // السؤال الدوري اتشال من الفردي في 219 اعتمادًا على إشارات
      // الـrealtime، والقياس على 226 أثبت إن ده غلط: الطرف التاني استلم
      // وقرا (`last_delivered_seq` و`last_read_seq` بقوا 3 على السيرفر)
      // والعلامة عند المُرسِل فضلت ✓ واحدة. الإشارة مش مضمونة توصّل.
      // فالمرجع اللي عبدالله طلب الرجوع له (5992c21a) كان بيسأل كل ٢٠
      // ثانية، وده اللي رجّعناه.
      unawaited(_refreshCeilings());
      // شبكة أمان لعلامة القراءة: لو markRead فشل مرة (نت قطع في اللحظة
      // الغلط) الرسايل كانت تفضل «ما اتقرتش» عند الطرف التاني لحد ما
      // تجيله رسالة جديدة. بنعيد المحاولة طول ما إحنا تحت في آخر الشات.
      if (_atBottom) _scheduleSeenRead();
    });
    // فقاعة «بتتبعت» ما ينفعش تفضل كده من غير رقابة: كل 15 ثانية بنسأل
    // السيرفر عن اللي لسه معلّق (الدالة بترجع فورًا لو مفيش حاجة معلّقة).
    _pendingTimer?.cancel();
    _pendingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      // design-lint: ok (مؤقت مراجعة، مش حركة)
      unawaited(_reconcilePending());
    });
    // آخر ظهور مش بيوصل كحدث، فبنعيد السؤال طول ما الشات مفتوح.
    //
    // كل دقيقتين مش كل ٣٠ ثانية: النبضة اللي بتكتب last_seen_at بقت كل
    // ٥ دقايق، فالسؤال أسرع من المصدر نفسه معناه طلبات من غير أي معلومة
    // جديدة.
    if (!widget.chat.isGroup) {
      _presenceTimer?.cancel();
      _presenceTimer = Timer.periodic(const Duration(minutes: 2), (_) {
        // design-lint: ok (مؤقت أو مهلة، مش حركة)
        unawaited(_refreshPresence());
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // الصفحة رجعت للفوكس: لو منتقي الويب لسه معلّق، العملية خلصت أو
      // اتلغت — من غير السطر ده الحالة بتفضل مستنية للأبد.
      final Completer<void>? pending = _webPickerReturn;
      if (pending != null && !pending.isCompleted) pending.complete();
      unawaited(SupabaseConnectionWarmup.onChatOpenedOrResumed());
      _listen();
      // المؤقتات اللي اتقفلت في الخلفية ترجع تشتغل.
      _startLiveTimers();
      unawaited(_refreshPresence());
      unawaited(_flushOutbox());
      // مش بنعتمد على FCM لوحده: بنسحب أي رسالة بعد آخر seq عندنا.
      unawaited(_syncAfterResume());
      // العلامات: اللي حصل واحنا بره (الطرف التاني قرأ أو جهازه استلم)
      // مش بيتبعت لنا كإشارة وإحنا مقفولين، فبنسأل عن السقفين عند الرجوع.
      unawaited(_refreshCeilings());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // تسجيل شغّال وانت بره التطبيق = المايك محجوز ومحدش هيقفله. الجهاز
      // بيفضل يقول لأي تطبيق تاني «الميكروفون مستخدم بواسطة تطبيق آخر»،
      // والتسجيل ده ملهوش لازمة أصلًا وانت مش شايف الشاشة. واتساب بيقطع
      // التسجيل في اللحظة دي بالظبط.
      // الخلفية = تثبيت التسجيل، مش قطعه: صوت المستخدم ما يضيعش أبدًا
      // (spec صاحب المشروع). ده بديل السطر القديم اللي كان بيلغي التسجيل
      // هنا لما `_recording` كانت true في المسار القديم.
      _voice?.onAppPaused();
      unawaited(_flushRead());
      unawaited(_flushCacheSave());
      _stopListening();
      // مؤقتات الشات مالهاش لازمة واحنا بره التطبيق: مفيش حد شايف
      // العلامة ولا «بيكتب»، والوقت اللي بتقضيه في الخلفية بيتحسب في
      // البطارية. الرجوع بيرجع يشغّلهم ويــسأل عن السقفين فورًا
      // (`_refreshCeilings` في فرع resumed فوق)، فأي حاجة فاتت بتتلم
      // في اللحظة اللي المستخدم بيرجع فيها.
      _tickTimer?.cancel();
      _tickTimer = null;
      _pendingTimer?.cancel();
      _pendingTimer = null;
      _presenceTimer?.cancel();
      _presenceTimer = null;
      // الفيديو مش بيتشغل واحنا في الخلفية: الصوت بيكمل والجهاز مش شايف
      // حاجة، والمستخدم فاكر إن الفيديو وقف.
      VideoPlayback.instance.stopAll();
    }
  }

  void _updateScrollState(ScrollMetrics metrics) {
    final bool atBottom = metrics.extentBefore <= 40;
    final bool far = metrics.extentBefore > _fabHideWithin;
    if (atBottom != _atBottom || far != _farFromBottom.value) {
      _atBottom = atBottom;
      _farFromBottom.value = far;
      if (atBottom) {
        _missedWhileAway = 0;
        _trimHeld();
        _scheduleSeenRead();
      }
    }
  }

  bool _onScrollMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    _updateScrollState(notification.metrics);
    if (notification.metrics.extentBefore > 0) _scheduleTopDay();
    return false;
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final ScrollPosition position = _scroll.position;
    _updateScrollState(position);
    if (position.pixels >= position.maxScrollExtent - 200) {
      _loadOlder();
    }
    // بيّلة التاريخ: شفافيتها متدرّجة مع مسافة السكرول (ValueNotifier،
    // مش setState)، واليوم بيتحدّث لما يتغيّر بس.
    _scrollUpFade.value =
        (position.extentBefore / Layout.headerDatePillScroll).clamp(0.0, 1.0);
    if (position.extentBefore > 0) {
      _scheduleTopDay();
      _holdDayPill();
    }
  }

  /// «جرّب تاني» في حالة الفشل: بنقفل القناة القديمة ونعيد التحميل من
  /// الأول. الهيكل بيرجع مكانه لحد ما أول صفحة توصل، والخطأ بيتشال عشان
  /// المستخدم يشوف إن الزرار عمل حاجة.
  void _retryLoad() {
    // لازم يتصفّر: `_listen` بترجع فورًا لو `_sub != null`، فمن غير السطر
    // ده الزرار كان بيقفل الهيكل بس والاشتراك عمره ما بيرجع — الشاشة تفضل
    // على الهيكل للأبد.
    _sub?.cancel();
    _sub = null;
    setState(() {
      _error = null;
      _firstPageArrived = false;
      _bySeq.clear();
      _fresh.clear();
    });
    unawaited(_boot());
  }

  /// بتفتح الشات؛ المحفوظات بتيجي مع الشغل المؤجّل بعد أول فريم.
  Future<void> _bootAfterStarred() async {
    // النجمة كانت بتطلع هنا مع أول لحظة فتح، يعني نداء شبكة بيتنافس مع
    // قراءة الكاش واستعلام الرسايل على نفس الاتصال. هي مش محتاجة تقرر
    // أول فريم: المحفوظ اللي وقته عدّى بيستنى النجمة (شوف
    // [_pendingStarCheck])، والحفظ بيتستنى لحد [_starredSaveGrace].
    // فبقت في [_startDeferredWork] زي باقي القراءات الثانوية.
    await _boot();
  }

  /// الفتح نفسه: أي استثناء هنا ما يصحّش يوقف باقي الشات.
  ///
  /// [_startDeferredWork] بيتشغّل لما `_messagesRequested` يبقى true، والحقل
  /// ده بيتحط في آخر [_bootInner]. من غير الحماية دي، استثناء واحد في أي
  /// مكان قبل كده كان بيسيب الشات من غير محظورين ولا مثبت ولا أعلام ولا
  /// حضور ولا كتابة ولا علامات — ومفيش حاجة بتعيد المحاولة.
  Future<void> _boot() async {
    try {
      await _bootInner();
    } catch (error, stack) {
      CrashReporting.record(error, stack, reason: 'chat.boot');
    } finally {
      // حتى لو الفتح وقع في النص: الشغل التاني بيمشي، والاستعلام بيتعاد
      // من غير الكاش بدل ما الشات يفضل فاضي.
      if (mounted && _sub == null) _listen();
      _messagesRequested = true;
      _maybeStartDeferred();
    }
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
    if (kChunkedCacheDecode) {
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
          scanned < _cacheMaxScanPerFrame &&
          (cached.length < _cacheFirstChunkMin ||
              watch.elapsedMilliseconds < _cacheDecodeBudgetMs)) {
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
        for (var i = 0; i < newest.length && i < _staggerCount; i++) {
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

  /// نفس فلاتر الدفعة الأولى: المخفي، وتحت المسح، وفوق سقف السيرفر،
  /// والمنتهي اللي لسه ما عرفناش لو محفوظ.
  ///
  /// **كان ناقص في حلقة التكميل**: كانت بتفلتر `_hidden` بس، فأول ما الفك
  /// بقى على أكتر من فريم (ميزانية ٢ مللي) بقت رسايل ممسوحة/فوق السقف
  /// بترجع للشاشة في الفريم التاني — ظهر في `cleared_cache_filter_test`.
  bool _keepCached(ChatMessage? m, DateTime now) {
    if (m == null) return false;
    if (_hidden.contains(m.id)) return false;
    if (_clearedSeq > 0 && m.seq > 0 && m.seq <= _clearedSeq) return false;
    if (_seqCeiling > 0 && m.seq > _seqCeiling && m.localStatus == null) {
      return false;
    }
    if (_starredLoaded && m.isExpiredAt(now) && !_starred.contains(m.id)) {
      return false;
    }
    return true;
  }

  /// بتكمّل فك كاش الرسايل بعد أول شاشة، جزء في كل فريم.
  ///
  /// [end] هو آخر عنصر لسه ما اتفكش (الرسايل الأقدم)، و[first] اللي
  /// اترسم خلاص. الرسايل بتتضاف بالـseq في `_bySeq` (SplayTreeMap)،
  /// والقايمة معكوسة (الأحدث تحت)، فإضافة الأقدم بتزيد فوق من غير ما
  /// موضع السكرول يتغيّر. أي فشل في جزء بيوقف الفك وبيسيب اللي اترسم —
  /// والمزامنة مع السيرفر بتكمّل الباقي زي ما كانت.
  Future<void> _decodeRestOfCache(
    List<Object?> items,
    int end,
    List<ChatMessage> first,
  ) async {
    final all = <ChatMessage>[...first];
    var next = end;
    var frames = 0;
    while (next > 0 && mounted) {
      frames++;
      final watch = Stopwatch()..start();
      final chunk = <ChatMessage>[];
      var i = next;
      // نفس سقف الحلقة الأولى: الفلترة أرخص من المللي، فالساعة ممكن ما
      // تتحركش والحلقة تلف على الباقي كله في فريم واحد.
      var scanned = 0;
      // الساعة مرة واحدة للفريم، مش نداء لكل عنصر.
      final DateTime now = WallClock.now();
      while (i > 0 &&
          scanned < _cacheMaxScanPerFrame &&
          watch.elapsedMilliseconds < _cacheDecodeBudgetMs) {
        i--;
        scanned++;
        final ChatMessage? m = LocalMessageStore.decodeItem(items[i]);
        if (_keepCached(m, now)) chunk.add(m!);
      }
      // ضمانة تقدم: عنصر واحد على الأقل في الدورة، وإلا اللوب يلف للأبد.
      if (i == next) {
        i = next - 1;
        final ChatMessage? m = LocalMessageStore.decodeItem(items[i]);
        if (_keepCached(m, now)) chunk.add(m!);
      }
      next = i;
      if (!mounted) return;
      if (chunk.isNotEmpty) {
        setState(() {
          final now = WallClock.now();
          for (final m in chunk) {
            // نفس قاعدة الدفعة الأولى: وقته عدّى ولسه ما عرفناش لو محفوظ
            // بيتستنى رد النجمة، والمحفوظ بيفضل، والباقي بيتشال.
            if (m.isExpiredAt(now)) {
              if (!_starredLoaded) {
                _pendingStarCheck.add(m);
              } else if (_starred.contains(m.id)) {
                _put(m);
              }
              continue;
            }
            _put(m);
          }
        });
        all.addAll(chunk);
      }
      // فريم بيتنفس: من غير كده اللوب ده بيقفل المين ثريد زي الأول.
      if (kChunkedDecodeAwaitFrame) {
        await WidgetsBinding.instance.endOfFrame;
      } else {
        await Future<void>.delayed(Duration.zero);
      }
    }
    // تشخيص مؤقت (٢٦٠): بيتشال بعد ما نثبت إن الفك على أجزاء شغال.
    debugPrint('[cache] باقي الكاش: ${all.length - first.length} رسالة '
        'في $frames فريم');
    if (mounted && all.length > first.length) _repairMissingMedia(all);
  }

  /// رسالة ميديا وصلت من غير مسار (كاش قديم أو بث ناقص) والصف في
  /// الداتابيز سليم: بنقرا الصف مرة واحدة ونحدّث القايمة.
  ///
  /// من غير كده كل فقاعة كانت بتقع على «جرّب تاني» رغم إن الملف موجود —
  /// وده كان بيبان كأن الميديا مكسورة وهي سليمة.
  void _repairMissingMedia(Iterable<ChatMessage> messages) {
    for (final m in messages) {
      if (!(m.isImage || m.isVideo || m.isFile || m.isVoice)) continue;
      final missingPath = m.attachmentPath == null;
      // نسخة قديمة من الكاش: المسار موجود بس المصغرة/المدة اتحطوا في
      // الداتابيز بعد ما الرسالة اتحفظت محليًا. `watchMessages` بيجيب
      // الجديد والمتعدّل بس (revision)، فالرسالة دي ماكانتش بتتحدّث
      // أبدًا — والفقاعة تفضل مربع فاضي رغم إن الصف فيه المصغرة.
      final missingThumb = m.isVideo && (m.thumbnailPath ?? '').isEmpty;
      final missingDuration = m.isVideo && m.videoDurationMs <= 0;
      if (!missingPath && !missingThumb && !missingDuration) continue;
      if (!_repairTried.add(m.id)) continue;
      unawaited(() async {
        final full = await widget.repository.fetchMessage(
          chatId: widget.chat.id,
          messageId: m.id,
        );
        if (!mounted || full == null) return;
        if (full.attachmentPath == null || full.seq != m.seq) return;
        // لازم الصف الجديد يضيف حاجة فعلًا، وإلا النداء ده ملوش لازمة.
        if ((full.thumbnailPath ?? '').isEmpty &&
            m.isVideo &&
            (m.thumbnailPath ?? '').isEmpty &&
            full.videoDurationMs <= m.videoDurationMs) {
          return;
        }
        final current = _bySeq[m.seq];
        // ما نكتبش فوق نسخة أحدث وصلت في الوقت ده.
        if (current != null && current.revision > m.revision) return;
        setState(() => _put(full));
      }());
    }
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
            if (_bySeq.isEmpty) _error = offlineMessage;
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

  /// شبكة الأمان الأخيرة: كل 5 دقايق نتأكد إن القناة subscribed فعلًا
  /// وإن السوكيت متصل. لو لأ: بنعيد الاشتراك، والاشتراك الجديد بيسحب
  /// اللي فات، وبننادي التعافي كمان احتياطي.
  void _startChannelHealthCheck() {
    _healthTimer?.cancel();
    _healthTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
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

  // شبكة الأمان: قناة الـ realtime ممكن تفصل في صمت (السيرفر قطع الاتصال
  // من غير إشارة)، والاعتماد عليها لوحدها كان معناه إن الفجوة مش هتتلم.
  // كل ٣٠ ثانية بنسأل سؤال واحد رخيص: «فيه رسالة بعد آخر seq عندي؟»
  // (صف واحد على فهرس (chat_id, seq)) — وبنصفح بس لما الرأس يتحرك.
  void _startCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = Timer.periodic(
      const Duration(seconds: 30), // design-lint: ok (مؤقت أو مهلة، مش حركة)
      (_) {
        unawaited(_pollHead());
      },
    );
  }

  /// نص حالة «مفيش نت» في جسم الشات. نفس نص `AuthService.arabicError`
  /// لخطأ الشبكة، عشان الشريط فوق الكومبوزر والجسم يقولوا نفس الكلام.
  static const String offlineMessage = 'مفيش نت — جرّب تاني لما الشبكة ترجع.';

  /// فحص رأس المحادثة: نداء واحد بيرجّع صف واحد لو فيه جديد، وبعده سحب.
  ///
  /// مفيش شرط على [_bySeq]: الشات اللي اتفتح أوفلاين من غير كاش بيبدأ
  /// فاضي، والفحص ده هو اللي بيرجّعه أول ما النت يرجع (بـafterSeq = 0).
  /// حارس التزاحم على `_pollHead`: إشارة جاية وprobe شغال ما بتفتحش probe
  /// تاني — بتتأجل لآخر النافذة.
  ///
  /// السبب: أكتر من إشارة (realtime، إعادة اتصال، رجوع التطبيق) كانت
  /// بتفتح probe لكل واحدة، فالإرسال الواحد كان بيطلّع ٢–٣ طلبات `messages`
  /// GET. الحارس مش بيغيّر منطق السحب — بس بيمنع التزاحم (زي
  /// `_ceilingsInFlight` بالظبط).
  bool _probeInFlight = false;
  bool _probeRerun = false;

  Future<void> _pollHead() async {
    if (!mounted) return;
    if (_probeInFlight) {
      _probeRerun = true;
      return;
    }
    _probeInFlight = true;
    try {
      do {
        _probeRerun = false;
        await _pollHeadOnce();
      } while (_probeRerun && mounted);
    } finally {
      _probeInFlight = false;
    }
  }

  Future<void> _pollHeadOnce() async {
    if (!mounted) return;
    List<ChatMessage> probe;
    try {
      probe = await widget.repository.loadNewer(
        chatId: widget.chat.id,
        afterSeq: _latestSeq,
        limit: 1,
      );
    } catch (error, stack) {
      // مسار متكرر: التسجيل مرة واحدة في الجلسة عشان العطل الواقف
      // ما يملاش التقارير بنفس السطر كل ثانية.
      recordOncePerSession(error, stack, stage: 'chat.pollHead');
      return; // نت أو صلاحيات — الدورة الجاية
    }
    if (!mounted) return;
    if (probe.isNotEmpty) await _catchUp();
    if (!mounted) return;
    // الفتحات اللي في النص مالهاش علاقة بالرأس: بنتفحصها محليًا (مسح خريطة
    // الذاكرة، مفيش شبكة) وبنسحب بس اللي ناقص فعلًا.
    await _fillInteriorHoles();
  }

  void _stopCatchUp() {
    _catchUpTimer?.cancel();
    _catchUpTimer = null;
    _drainTimer?.cancel();
    _drainTimer = null;
    _healthTimer?.cancel();
    _healthTimer = null;
  }

  /// حجم الصفحة في السحب المتواصل.
  static const int _catchUpPageSize = 100;

  /// سقف الصفحات في الدفعة الواحدة: ١٠ × ١٠٠ = ١٠٠٠ رسالة. الفتح مش
  /// بيستنى السحب، وأي باقي بيتجدول في دفعة تانية بدل ما يتنسى.
  static const int _catchUpMaxPages = 10;

  /// بتسحب أي رسالة أحدث من آخر seq عندنا لحد ما السيرفر يبقى مالوش جديد
  /// (أو لحد السقف، وساعتها بنعيد الجدولة).
  Future<void> _catchUp() async {
    if (_draining) return;
    _draining = true;
    var capped = false;
    try {
      // مخزن فاضي (شات اتفتح أوفلاين من غير كاش): السحب من seq = 0
      // بيرجّع أقدم الرسايل مش أحدثها، فبنبدأ بآخر صفحة. بعد كده السحب
      // العادي بيكمّل من آخر seq عندنا.
      if (_bySeq.isEmpty) {
        List<ChatMessage> recent;
        try {
          recent = await widget.repository.refreshRecent(
            chatId: widget.chat.id,
            count: _catchUpPageSize,
          );
        } catch (error, stack) {
          recordOncePerSession(error, stack, stage: 'chat.catchUp.recent');
          return; // نت أو صلاحيات — الدورة الجاية
        }
        if (!mounted || recent.isEmpty) return;
        setState(() {
          for (final m in recent) {
            _put(m);
          }
          _trimHeld();
          _error = null;
          _firstPageArrived = true;
        });
        unawaited(DeliveryMarker.instance.markNow(widget.chat.id, _latestSeq));
        return;
      }
      for (var page = 0; page < _catchUpMaxPages; page++) {
        final newest = _latestSeq;
        List<ChatMessage> rows;
        try {
          rows = await widget.repository.loadNewer(
            chatId: widget.chat.id,
            afterSeq: newest,
            limit: _catchUpPageSize,
          );
        } catch (error, stack) {
          // مسار متكرر: التسجيل مرة واحدة في الجلسة عشان العطل الواقف
          // ما يملاش التقارير بنفس السطر كل ثانية.
          recordOncePerSession(error, stack, stage: 'chat.catchUp');
          return; // نت أو صلاحيات — نحاول في الدورة الجاية
        }
        if (!mounted || rows.isEmpty) return;
        setState(() {
          for (final m in rows) {
            _put(m);
          }
          _trimHeld();
          _error = null;
        });
        unawaited(DeliveryMarker.instance.markNow(widget.chat.id, _latestSeq));
        if (rows.length < _catchUpPageSize) return;
        capped = page == _catchUpMaxPages - 1;
      }
    } finally {
      _draining = false;
      if (capped && mounted) _scheduleDrain();
    }
  }

  /// دفعة كمان بعد لحظة: الـbacklog أكبر من السقف، مش نسيبه.
  void _scheduleDrain() {
    _drainTimer?.cancel();
    _drainTimer = Timer(
      const Duration(seconds: 2), // design-lint: ok (مهلة، مش حركة)
      () {
        unawaited(_catchUp().then((_) => _fillInteriorHoles()));
      },
    );
  }

  /// أول فتحة في الـseq بين رسالتين محمّلتين.
  ///
  /// الفتحة لازم تكون *بين* رسالتين موجودتين: التقليم بيشيل من الأطراف بس،
  /// فالناقص في النص معناه رسايل فعلًا ما اتسحبتش.
  Future<void> _fillInteriorHoles() async {
    if (!mounted) return;
    final seqs = _bySeq.keys.toList()..sort();
    for (var i = 1; i < seqs.length; i++) {
      final from = seqs[i - 1];
      final to = seqs[i];
      if (to - from <= 1) continue;
      if (_holesTried.contains(from)) continue;
      await _fillGap(from, to);
      if (!mounted) return;
    }
  }

  /// بيملأ الفتحة (fromSeq, toSeq) بسحب للأمام من fromSeq لحد ما يوصل
  /// للي بعدها. بيتوقف على سقف صفحات، وأي باقي بيتاخد في الدورة الجاية
  /// (البداية متسجلة في [_holesTried] فالمرة الجاية بتكمل من نفس المكان).
  Future<void> _fillGap(int fromSeq, int toSeq) async {
    _holesTried.add(fromSeq);
    var cursor = fromSeq;
    for (var page = 0; page < _holeFillMaxPages; page++) {
      List<ChatMessage> rows;
      try {
        rows = await widget.repository.loadNewer(
          chatId: widget.chat.id,
          afterSeq: cursor,
          limit: _catchUpPageSize,
        );
      } catch (error, stack) {
        // مسار متكرر: التسجيل مرة واحدة في الجلسة عشان العطل الواقف
        // ما يملاش التقارير بنفس السطر كل ثانية.
        recordOncePerSession(error, stack, stage: 'chat.fillGap');
        return;
      }
      if (!mounted || rows.isEmpty) return;
      final inside = <ChatMessage>[
        for (final m in rows)
          if (m.seq < toSeq) m,
      ];
      if (inside.isNotEmpty) {
        setState(() {
          for (final m in inside) {
            _put(m);
          }
        });
      }
      cursor = rows.last.seq;
      // وصلنا للرسالة اللي بعد الفتحة، أو السيرفر ماعندوش أكتر منها.
      if (cursor >= toSeq || rows.length < _catchUpPageSize) return;
    }
  }

  /// سقف صفحات ملء الفتحة الواحدة.
  static const int _holeFillMaxPages = 5;

  /// للاختبارات: الرسائل المحمّلة بترتيب الـseq.
  @visibleForTesting
  List<ChatMessage> get debugLoadedMessages =>
      _bySeq.values.toList()..sort((a, b) => a.seq.compareTo(b.seq));

  /// أحدث seq في الشات.
  int get _latestSeq => _bySeq.isEmpty ? 0 : _bySeq.lastKey()!;

  /// يجمع أعمال ما بعد الإرسال عشان ما تنافسش الرسالة اللي بعدها:
  /// إيصال القراءة، سقوف التسليم/القراءة، وردود الفعل الناقصة.
  /// كل إرسال جديد يعيد المهلة، فدفعة الرسائل تعمل قراءة واحدة.
  void _schedulePostSendHousekeeping({
    bool includeRead = true,
    bool includeReactions = true,
  }) {
    _postSendHousekeeping.schedule(
      includeRead: includeRead,
      includeReactions: includeReactions,
    );
  }

  /// بنبلّغ السيرفر إننا قرأنا لحد آخر رسالة. مجمّعة (debounce) عشان
  /// ما نعملش تحديث لكل رسالة بتوصل.
  void _scheduleRead() {
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 600), () {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      unawaited(_flushRead());
    });
  }

  Future<void> _flushRead() async {
    _readTimer?.cancel();
    _readTimer = null;
    // والتطبيق مقفول مفيش قراءة بتتبعت: المستخدم مش شايف الشاشة، وعلامة
    // القراءة بتقول لصاحب الرسالة إنه اتقرأ — وده مش صح.
    if (AppLockService.instance.isLocked) return;
    // واقف في آخر الشات دلوقتي؟ يبقى اللي محمّل هو اللي شايفه. غير كده
    // (طالع فوق، أو سايب الشات) الرسايل المحمّلة مش قراءة.
    if (_atBottom) _read.sawUpTo(_latestSeq);
    // مفيش رسايل محمّلة (أول فتح على جروب كبير قبل ما الصفحة الأولى توصل):
    // بنعلّم لحد سقف المحادثة اللي معانا بدل ما نرجع من غير أي نداء.
    final int target =
        _read.target > 0 ? _read.target : (_atBottom ? widget.chat.seq : 0);
    if (target <= 0 || target <= _lastReadSent) return;
    _lastReadSent = target;
    try {
      int applied =
          await widget.repository.markRead(chatId: widget.chat.id, seq: target);
      // سباق مع وصول آخر رسالة: `mark_read` بيرجّع الرقم اللي **قبل**
      // أحدث رسالة (٨٢ والسقف ٨٣)، والسيرفر بيسجّله زي ما هو — فالشارة
      // تفضل «١» لحد ما نداء تاني يجي. بنقرا السقف من السيرفر نفسه، ولو
      // لسه فوق اللي اتسجل بنعيد بالرقم ده (بحد أقصى مرتين).
      // السقف اللي بنقارن بيه هو **آخر رقم في المحادثة**، مش سقف قراءة
      // الطرف التاني: `fetchCeilings(...).read` بيرجّع `chat_read_ceiling`
      // = أعلى `last_read_seq` عند الطرف التاني (أو أقل رقم في الجروب)،
      // وده بتاع علامة ✓✓ مش بتاع قراءتي. استخدامه هنا كان بيبعت
      // `mark_read` برقم أكبر من اللي أنا شفته — يعني رسايل ماقرتهاش
      // تتعلم مقروءة.
      int ceiling = 0;
      try {
        ceiling = (await widget.repository.loadChat(widget.chat.id))?.seq ?? 0;
      } catch (_) {
        ceiling = 0;
      }
      for (var attempt = 0; ceiling > applied && attempt < 2; attempt++) {
        final int again = await widget.repository
            .markRead(chatId: widget.chat.id, seq: ceiling);
        if (again <= applied) break;
        applied = again;
      }
      _readRetryCount = 0;
      _read.committed(applied > 0 ? applied : target);
    } catch (error, stack) {
      // نت أو صلاحيات — إعادة محاولة واحدة قريبة، مش استنى الدورة.
      _lastReadSent = 0;
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.flushRead');
      }
      // سقف ٥ محاولات: من غير السقف تايمر كل ٣ ثواني بيلف للأبد وانت
      // أوفلاين. لو فشلت الخمسة، الدورة العادية (سكرول/رسالة/خروج)
      // هي اللي هتحاول تاني.
      if (_readRetryCount < 5) {
        _readRetryCount++;
        _readRetry?.cancel();
        _readRetry = Timer(const Duration(seconds: 3), () {
          // design-lint: ok (مؤقت أو مهلة، مش حركة)
          _readRetry = null;
          if (mounted) unawaited(_flushRead());
        });
      }
    }
  }

  int _lastReadSent = 0;

  /// إعادة محاولة إرسال القراءة بعد فشل.
  ///
  /// قبل كده الفشل (نت قطع لحظة) كان بيرجّع `_lastReadSent = 0` وبس،
  /// والانتظار على الدورة الجاية: سكرول، أو رسالة جديدة، أو خروج من
  /// الشات. فلو المستخدم فتح المحادثة وقرا وساب الموبايل، العلامة عند
  /// المرسل تفضل ✓✓ رمادية دقايق — وده اللي اشتُكي منه.
  Timer? _readRetry;
  int _readRetryCount = 0;

  /// عدّاد القراءة: `max(current, آخر رسالة بعتها أو شافتها)`.
  /// مش «أحدث seq في الشات» — الرسايل اللي اتحمّلت ومظهرتش للمستخدم
  /// (إرسال أوفلاين ورسالة واردة في نفس اللحظة) مش قراءة.
  final ReadCursor _read = ReadCursor();

  /// المستخدم واقف في آخر الشات: اللي محمّل دلوقتي هو اللي شايفه.
  void _scheduleSeenRead() {
    _read.sawUpTo(_latestSeq);
    _scheduleRead();
  }

  /// بنبعت إشارة "بيكتب" مش أكتر من مرة كل 3 ثواني.
  void _signalTyping() {
    if (!widget.chat.canWrite) return;
    // ساعة التطبيق الموثوقة (مقاومة لقفزة ساعة الجهاز) — نفس الساعة
    // اللي باقي المسارات بتستخدمها، ومصدرها القابل للاستبدال في التستات
    // هو `WallClock.wallSource`.
    final now = WallClock.now();
    if (now.difference(_lastTypingSent) < _typingThrottle) return;
    _lastTypingSent = now;
    unawaited(_typing.send(chatId: widget.chat.id));
  }

  /// اللي بيكتب دلوقتي — أسماء جاهزة للعرض.
  List<String> get _typingNames {
    final cutoff = DateTime.now().subtract(_typingLifetime);
    return _typers.value.entries
        .where((e) => e.value.isAfter(cutoff) && !_blockedIds.contains(e.key))
        .map((e) {
      final name = widget.chat.nameOf(e.key);
      return name.isEmpty ? 'حد' : name;
    }).toList();
  }

  /// بيحاول يبعت أي رسالة مستنية في المحادثة دي.
  ///
  /// بنقف عند أول فشل بدل ما نلف على الباقي: لو النت لسه قاطع، كل
  /// محاولة هتاخد وقت من غير فايدة.
  Future<void> _flushOutbox() async {
    if (_flushing) {
      final since = _flushingSince;
      // تفريغ شغّال: نسيبه يكمل، إلا لو عدّى السقف — ساعتها معناه علّق في
      // نص نداء، وكل دورة إعادة محاولة كانت بترجع في صمت.
      if (since != null &&
          DateTime.now().difference(since) < OutboxFlusher.maxFlushAge) {
        return;
      }
    }
    _flushing = true;
    _flushingSince = DateTime.now();
    try {
      await _flushOutboxInner();
    } finally {
      _flushing = false;
      _flushingSince = null;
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
        // الرقم في الرسالة بيتحسب من نوع الملف، مش ثابت: صورة ١٥، صوت ٢٥،
        // مستند ٥٠، فيديو ١٥٠ — نفس جدول السيرفر.
        final int itemLimit = MediaService.limitFor(
          mime: item.metadata?['mime'] as String?,
        );
        final String limitMb =
            Ar.number(itemLimit ~/ (1024 * 1024)); // design-lint: ok (ميجا)
        _outgoing.add(ChatMessage(
          id: id,
          chatId: widget.chat.id,
          seq: _localSeq(),
          senderId: widget.me.id,
          content: item.permanentError ??
              (item.tooLarge
                  ? 'الملف أكبر من الحد ($limitMb ميجا) — مش هينفع يتبعت.'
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
      // بعد reload الرسايل المؤقتة مش موجودة في الذاكرة: من غير ما نرجّعها
      // المستخدم بيفتح المحادثة ومالقاش الرسالة اللي كان بعتها — يعني
      // ضياع في نظره حتى لو هي في الطابور.
      _restorePendingBubbles(pending);
    });
    _syncOutboxRetryTimer();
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
            _put(m);
          }
        });
      }
    } catch (error, stack) {
      // مش حرج للعرض (الإشارة الحية هتجيبها)، بس الفشل الصامت هنا بيسيب
      // فقاعة «بتتبعت» من غير أثر — بنسجّله مرة في الجلسة.
      recordOncePerSession(error, stack, stage: 'chat.flushLoadNewer');
    }
    final remaining = await Outbox.instance.forChat(widget.chat.id);
    if (!mounted) return;
    final acked =
        _bySeq.values.map((m) => m.clientMsgId).whereType<String>().toSet();
    setState(() {
      _outboxCount = remaining.where((e) => !e.failed).length;
      _outboxFailed = remaining.where((e) => e.failed).length;
      // اللي اتبعت فعلاً ووصل السيرفر: نشيل نسخته المؤقتة
      _outgoing.removeWhere((m) => acked.contains(m.clientMsgId));
      _restorePendingBubbles(remaining);
    });
    _syncOutboxRetryTimer();
    // اللي لسه «بتتبعت» بعد التفريغ ده بيتسأل عنه السيرفر: إما اتأكد
    // وبيتعرض عادي، أو ما اتبعتش وبيبان فاشل بزر «حاول تاني».
    unawaited(_reconcilePending());
  }

  /// بترجّع رسايل الطابور للشاشة كفقاعات "بتتبعت".
  ///
  /// بتشتغل بعد reload أو فتح المحادثة: الطابور محفوظ على الجهاز، فلازم
  /// يبان للمستخدم إن رسالته لسه موجودة ومستنية — مش تختفي في صمت.
  void _restorePendingBubbles(List<OutboxItem> pending) {
    _queuedIds
      ..clear()
      ..addAll(pending.map((e) => e.clientMsgId));
    final acked =
        _bySeq.values.map((m) => m.clientMsgId).whereType<String>().toSet();
    for (final item in pending) {
      if (item.kind != 'send') continue;
      // دول بيتعرضوا في _showLostFiles برسالة واضحة.
      if (item.lostFile || item.tooLarge || item.permanentError != null) {
        continue;
      }
      if (acked.contains(item.clientMsgId)) continue;
      if (_outgoing.any((m) => m.clientMsgId == item.clientMsgId)) continue;
      _outgoing.add(ChatMessage(
        id: 'local-${item.clientMsgId}',
        chatId: widget.chat.id,
        seq: _localSeq(),
        senderId: widget.me.id,
        content: item.text,
        type: item.type,
        createdAt: item.createdAt,
        replyTo: item.replyTo,
        metadata: item.metadata,
        clientMsgId: item.clientMsgId,
        localStatus: item.failed ? MessageStatus.failed : MessageStatus.sending,
      ));
    }
  }

  /// بتصلّح أي فقاعة «بتتبعت» ما بقاش لها مالك.
  ///
  /// الفقاعة المؤقتة حالتها مملوكة لمسار الإرسال: رد النداء، أو echo حيّ،
  /// أو مراجعة الطابور. لو التلاتة ضاعوا (طلب علّق بعد ما السيرفر حفظ
  /// الرسالة، إشارة ما وصلتش، التفريغ اتعلّق، أو الطابور اتمسح) الفقاعة
  /// كانت تفضل ساعة للأبد — والمستخدم يفتكر إن الرسالة لسه في السكة أو إنها
  /// وصلت وهي أصلًا ما وصلتش. الدالة دي بتسأل السيرفر عن الحقيقة:
  ///   - الصف موجود ⟹ الرسالة اتأكدت: بتتحول لرسالة عادية بتكاتها.
  ///   - مش موجود والطابور مفيهوش حاجة ليها ⟹ ما اتبعتتش خلاص: بتتعلم
  ///     فاشلة بزر «حاول تاني» بدل ساعة كدّابة.
  ///   - مش موجود ولسه في الطابور ⟹ مستنية النت فعلًا: الساعة صح.
  ///
  /// السؤال بيفشل (شبكة/صلاحيات) = «مش عارف»، مش «مش موجود»: بنسيبها زي
  /// ما هي ونحاول في الدورة الجاية.
  Future<void> _reconcilePending() async {
    if (_reconciling || _outgoing.isEmpty || !mounted) return;
    final candidates = <ChatMessage>[];
    for (final m in _outgoing) {
      final id = m.clientMsgId;
      if (id == null) continue;
      if (m.localStatus != MessageStatus.sending) continue;
      // نداء إرسال مباشر شغّال دلوقتي: صاحبه هيعرف يرد بنفسه.
      if (_directSends.contains(id)) continue;
      candidates.add(m);
    }
    if (candidates.isEmpty) return;
    _reconciling = true;
    try {
      final Set<String> queued;
      try {
        queued = (await Outbox.instance.forChat(widget.chat.id))
            .map((e) => e.clientMsgId)
            .toSet();
      } catch (_) {
        // مش قادرين نقرا الطابور: مفيش إجابة، فمنستنتجش حاجة.
        return;
      }
      if (!mounted) return;
      for (final m in candidates) {
        final id = m.clientMsgId!;
        if (!mounted) return;
        // الصف محمّل عندنا بالفعل: مفيش داعي نسأل السيرفر أصلًا.
        final loaded = _bySeq.values
            .where((e) => e.clientMsgId == id)
            .cast<ChatMessage?>()
            .firstWhere((e) => true, orElse: () => null);
        if (loaded != null) {
          setState(() => _outgoing.removeWhere((e) => e.clientMsgId == id));
          continue;
        }
        final ChatMessage? confirmed;
        try {
          // مهلة: نداء على سوكت نص مفتوح كان بيسيب `_reconciling` مقفول
          // للأبد، فمافيش مراجعة تانية في الجلسة كلها وكل فقاعة محلية
          // تفضل ساعة لحد ما التطبيق يتقفل.
          confirmed = await widget.repository
              .fetchByClientMsgId(
                chatId: widget.chat.id,
                clientMsgId: id,
              )
              .timeout(const Duration(seconds: 10));
        } catch (_) {
          // خطأ شبكة أو مهلة مش إجابة: مصير الرسالة لسه **مجهول**. قبل كده
          // كل خطأ شبكة كان بيزوّد عدّاد «المرات»، وبعد ٣ كانت الرسالة
          // بتتعلّم «فشلت» نهائيًا — يعني عطل شبكة متكرر كان بيحوّل رسالة
          // ممكن تكون وصلت لعلامة فشل كدابة (أو تتبعت تاني وتتكرر).
          // العدّاد بقى للسيرفر لما يرد صريح «مش موجودة» بس، والقرار كله
          // في `reconcileDecision` عشان يبقى له تست.
          if (reconcileDecision(
                error: true,
                serverSaysMissing: false,
                inOutbox: false,
                previousMisses: _reconcileFailures[id] ?? 0,
                maxMisses: maxReconcileFailures,
              ) ==
              ReconcileAction.markFailed) {
            setState(() => _markOutgoing(id, MessageStatus.failed));
          }
          continue;
        }
        if (!mounted) return;
        _reconcileFailures.remove(id);
        if (confirmed != null) {
          setState(() {
            _put(confirmed!);
            _outgoing.removeWhere((e) => e.clientMsgId == id);
          });
          continue;
        }
        if (queued.contains(id)) continue;
        // السيرفر رد صريح إنها مش موجودة، ومش في الطابور. بنستنى
        // [maxReconcileFailures] إجابات صريحة زي دي قبل ما نعلّمها فاشلة،
        // عشان سباق وصول متأخر ما يحرقهاش من أول مرة.
        final int previous = _reconcileFailures[id] ?? 0;
        final ReconcileAction action = reconcileDecision(
          error: false,
          serverSaysMissing: true,
          inOutbox: false,
          previousMisses: previous,
          maxMisses: maxReconcileFailures,
        );
        if (action == ReconcileAction.keepWaiting) {
          _reconcileFailures[id] = previous + 1;
          continue;
        }
        // ما وصلتش السيرفر ومش في الطابور: خلاص، مش هتتبعت لوحدها.
        setState(() => _markOutgoing(id, MessageStatus.failed));
      }
    } finally {
      _reconciling = false;
    }
  }

  /// المرسلون اللي ليهم رسايل محمّلة، بالاسم — لفلتر «من أي حد».
  Map<String, String> get _searchSenders {
    final Map<String, String> out = <String, String>{};
    for (final ChatMessage m in _bySeq.values) {
      if (m.senderId.isEmpty) continue;
      out.putIfAbsent(
        m.senderId,
        () =>
            m.senderId == widget.me.id ? 'انت' : widget.chat.nameOf(m.senderId),
      );
    }
    return out;
  }

  /// فيه نص أو فلتر يستدعي طلب بحث؟ (يستخدم لعرض العدّاد)
  bool get _searchStarted =>
      _searchCtrl.text.trim().isNotEmpty ||
      _searchType != null ||
      _searchDays != null ||
      _searchSender != null ||
      _searchDay != null;

  /// فتح وضع البحث: الهيدر بيبقى شريط بحث وفلاتر تحته.
  void _enterSearchMode() {
    setState(() {
      _searchMode = true;
      _searchResults = const <ChatMessage>[];
      _searchIndex = 0;
      _searchType = null;
      _searchDays = null;
      _searchSender = null;
      _searchDay = null;
    });
  }

  void _exitSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _searchMode = false;
      _searchResults = const <ChatMessage>[];
      _searchIndex = 0;
      _searchBusy = false;
    });
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      unawaited(_runSearch(value));
    });
  }

  /// بحث: المحلي فورًا، وبعدين السيرفر. النتيجة الأولى بتتنقل لها
  /// والقايمة بتقف عندها، والسهمين بيمشوا بينها.
  Future<void> _runSearch(String value) async {
    final String text = value.trim();
    final bool noFilters = _searchType == null &&
        _searchDays == null &&
        _searchSender == null &&
        _searchDay == null;
    if (text.isEmpty && noFilters) {
      if (mounted) {
        setState(() {
          _searchResults = const <ChatMessage>[];
          _searchIndex = 0;
          _searchBusy = false;
        });
      }
      return;
    }
    final ChatSearchFilter filter = ChatSearchDayFilter(
      type: _searchType,
      days: _searchDays,
      senderId: _searchSender,
      day: _searchDay,
    );
    final List<ChatMessage> local =
        ChatSearchFilter.apply(_bySeq.values, filter, query: text);
    if (mounted) {
      setState(() {
        _searchResults = local;
        _searchIndex = 0;
        _searchBusy = true;
      });
    }
    if (local.isNotEmpty) _jumpToSearchHit(local.first);

    List<ChatMessage> remote = const <ChatMessage>[];
    try {
      remote = text.isEmpty
          ? await widget.repository
              .chatMediaMessages(chatId: widget.chat.id, limit: 200)
          : await widget.repository.searchMessages(
              chatId: widget.chat.id,
              query: text,
              // فلتر الوقت بيقصّ من برّه، فبنطلب أكتر.
              limit: _searchDays == null ? 50 : 200,
            );
    } catch (error) {
      // النتايج المحلية معروضة، فالشاشة مكمّلة — بس فشل السيرفر مش معناه
      // «مفيش نتايج»: من غير السطر ده كان عطل حي (RLS، ترحيل لسه ما اتطبقش،
      // TypeError) بيبان للمستخدم كأن البحث مالقاش حاجة.
      // اللي بيتبعت للتشخيص تصنيف مغلق من `failureKindOf`: مفيش نص الاستثناء،
      // ولا تفاصيله، ولا الـstack، ولا أي محتوى من الطلب. والنت المقطوع
      // بيتصنّف هنا من الخطأ الخام قبل ما أي حاجة تتبعت.
      if (!isOfflineError(error)) {
        recordOncePerSession(
          failureKindOf(error),
          null,
          stage: 'chat.searchRemote',
          ignoreOffline: false,
        );
      }
    }
    if (!mounted) return;
    final Map<String, ChatMessage> byId = <String, ChatMessage>{
      for (final ChatMessage m in remote) m.id: m,
      for (final ChatMessage m in local) m.id: m,
    };
    final List<ChatMessage> results =
        ChatSearchFilter.apply(byId.values, filter, query: text);
    setState(() {
      _searchResults = results;
      _searchIndex = 0;
      _searchBusy = false;
    });
    if (results.isNotEmpty) _jumpToSearchHit(results.first);
  }

  /// سهم فوق/تحت: ينقل للنتيجة اللي قبلها أو بعدها ويحددها.
  void _stepSearch(int delta) {
    if (_searchResults.isEmpty) return;
    final int next = (_searchIndex + delta).clamp(0, _searchResults.length - 1);
    if (next == _searchIndex) return;
    setState(() => _searchIndex = next);
    _jumpToSearchHit(_searchResults[next]);
  }

  /// شيبس «تاريخ»: يوم بعينه. الفلاتر التانية بتقيس فترة نسبية، وده بيسأل
  /// على يوم بالتقويم. الشيبس بيفضل ظاهر حتى وهو مش مختار، وبيتعلم عليه
  /// وبيمسح من نفسه لما يتختار.
  Widget _searchBar() => ChatSearchBar(
        controller: _searchCtrl,
        onChanged: _onSearchChanged,
        onClose: _exitSearch,
        onCalendar: () => unawaited(_pickSearchDay()),
        calendarKey: _searchCalendarKey,
        onUp: () => _stepSearch(-1),
        onDown: () => _stepSearch(1),
        busy: _searchBusy,
        counter: _searchStarted
            ? searchCounter(_searchIndex, _searchResults.length)
            : '',
        hasResults: _searchResults.isNotEmpty,
      );

  Widget _searchFilters() => ChatSearchFilters(
        type: _searchType,
        days: _searchDays,
        senderId: _searchSender,
        senders: _searchSenders,
        onType: (String? value) {
          setState(() => _searchType = value);
          unawaited(_runSearch(_searchCtrl.text));
        },
        onDays: (int? value) {
          setState(() => _searchDays = value);
          unawaited(_runSearch(_searchCtrl.text));
        },
        onSender: (String? value) {
          setState(() => _searchSender = value);
          unawaited(_runSearch(_searchCtrl.text));
        },
        onShowAll: _openSearch,
      );

  /// طبقة البحث كاملة: هيدر + فلاتر + سطر حالة على سطح معتم فوق نتائج الشات.
  Widget _searchChrome() => Material(
        key: const ValueKey<String>('chat-search-chrome'),
        color: AppChatColors.of(context).chatBackground,
        elevation: Elevations.menu,
        child: SafeArea(
          top: true,
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _searchBar(),
              _searchFilters(),
              _searchDayChip(),
              _searchHintLine(),
            ],
          ),
        ),
      );

  /// سطر الحالة اللي تحت الفلاتر: قبل ما يكتب حاجة بيقول هو
  /// بيدوّر فين، ولما البحث يخلص من غير نتايج بيقولها بالنص.
  Widget _searchHintLine() {
    final bool started = _searchStarted;
    final bool empty = started && !_searchBusy && _searchResults.isEmpty;
    if (!started) {
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          0,
          Space.u16,
          Space.u8,
        ),
        child: Text(
          'البحث عن رسائل في الدردشة مع ${widget.chat.titleFor(widget.me.id)}',
          key: const Key('chat-search-hint'),
          textAlign: TextAlign.center,
          style: context.texts.bodySmall?.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      );
    }
    if (!empty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        0,
        Space.u16,
        Space.u8,
      ),
      child: Text(
        'لم يتم العثور على رسائل',
        key: const Key('chat-search-empty'),
        textAlign: TextAlign.center,
        style: context.texts.bodyMedium?.copyWith(
          color: context.colors.textPrimary,
        ),
      ),
    );
  }

  Widget _searchDayChip() {
    final DateTime? day = _searchDay;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        0,
        Space.u16,
        Space.u8,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: day == null
            ? ChoiceChip(
                avatar: const Icon(Icons.event_outlined, size: Sizes.iconSm),
                label: const Text('تاريخ'),
                selected: false,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => unawaited(_pickSearchDay()),
              )
            // اليوم المختار: شيبس بيتقفل من نفسه (×) عشان المسح يبقى واضح،
            // والدوسة على النص بتفتح التقويم تاني.
            : InputChip(
                label: Text(Ar.dayMonth(day)),
                selected: true,
                visualDensity: VisualDensity.compact,
                onPressed: () => unawaited(_pickSearchDay()),
                onDeleted: _clearSearchDay,
                deleteIcon: const Icon(Icons.close, size: Sizes.iconSm),
                deleteButtonTooltipMessage: 'شيل اليوم',
              ),
      ),
    );
  }

  Future<void> _pickSearchDay() async {
    final DateTime now = DateTime.now();
    // (م-٣): منتقي التاريخ بتاع واتساب — قايمة 330 تحت زرار التقويم،
    // سطر شهر وشبكة 7 أعمدة، مش حوار Material بتقويم مختلف.
    final DateTime? picked = await showWaDatePicker(
      context,
      anchorKey: _searchCalendarKey,
      initial: _searchDay ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    // إلغاء الحوار مش مسح لليوم المختار قبل كده.
    if (picked == null || !mounted) return;
    setState(
        () => _searchDay = DateTime(picked.year, picked.month, picked.day));
    unawaited(_runSearch(_searchCtrl.text));
  }

  void _clearSearchDay() {
    setState(() => _searchDay = null);
    unawaited(_runSearch(_searchCtrl.text));
  }

  /// تشغيل تلقائي صامت: بنختار الفيديو اللي باين أكتر في نص الشاشة ونطلب
  /// منه يشتغل من غير صوت. اللي خرج من الشاشة بيتوقف، ومفيش صوت بيشتغل
  /// لوحده — المستخدم هو اللي بيدوس عشان يسمع.
  void _scheduleAutoplay() {
    if (_autoplayScheduled || !mounted) return;
    _autoplayScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoplayScheduled = false;
      if (mounted) _refreshAutoplay();
    });
  }

  void _refreshAutoplay() {
    if (!mounted) return;
    final Size screen = MediaQuery.sizeOf(context);
    // الحزام اللي بنعتبره «باين»: نص الشاشة الأوسط. فيديو تحت الهيدر أو
    // تحت الكومبوزر مش محسوب.
    final double top = screen.height * 0.18;
    final double bottom = screen.height * 0.82;
    String? best;
    double bestArea = 0;
    for (final ChatMessage m in _bySeq.values) {
      if (!m.isVideo || m.mediaExpired) continue;
      final BuildContext? ctx = _bubbleKeys[m.id]?.currentContext;
      if (ctx == null) continue;
      final RenderObject? render = ctx.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) continue;
      final Offset at = render.localToGlobal(Offset.zero);
      final Rect rect =
          Rect.fromLTWH(at.dx, at.dy, render.size.width, render.size.height);
      final double visibleTop = rect.top.clamp(top, bottom);
      final double visibleBottom = rect.bottom.clamp(top, bottom);
      final double height = visibleBottom - visibleTop;
      if (height <= 0) continue;
      final double area = height * rect.width;
      if (area > bestArea) {
        bestArea = area;
        best = m.id;
      }
    }
    final String? current = _autoplayId;
    if (best == current) return;
    _autoplayId = best;
    if (best != null) {
      VideoPlayback.instance.playMuted(best);
    } else if (current != null) {
      VideoPlayback.instance.stop(current);
    }
  }

  void _jumpToSearchHit(ChatMessage m) {
    setState(() => _put(m));
    unawaited(_jumpToSeq(seq: m.seq, messageId: m.id));
  }

  /// بحث في رسايل المحادثة. النتيجة اللي تدوس عليها بتفتح مكانها في الشات،
  /// ولو مش محمّلة بنضيفها للذاكرة عشان تتعرض في مكانها الصح.
  Future<void> _openSearch() async {
    final picked = await showAppSheet<ChatMessage>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SearchMessagesSheet(
        repository: widget.repository,
        chatId: widget.chat.id,
        // الرسايل اللي على الشاشة: البحث المحلي فيها بيرجّع نتايج فورًا.
        localMessages: _bySeq.values.toList(growable: false),
        // أسماء المرسلين لفلتر «من أي حد»: من المحادثة نفسها، مش من الشبكة.
        senderNameOf: widget.chat.nameOf,
        myId: widget.me.id,
      ),
    );
    if (picked == null || !mounted) return;

    setState(() => _put(picked));
    // نتيجة البحث: نمرّر الـseq كمان عشان `_jumpToSeq` تعرف تحمّل حوالين
    // الرسالة وتقرّب المكان قبل ensureVisible (القايمة lazy).
    unawaited(_jumpToSeq(seq: picked.seq, messageId: picked.id));
  }

  /// بيفتح النافذة حوالين رسالة مش محمّلة، وبعدين بيروح لها.
  ///
  /// من غيرها: نتيجة بحث أو إشعار أو رد على رسالة قديمة كان بيقول
  /// "اسحب لفوق" — وده مش حل.
  Future<void> _jumpToSeq({int? seq, String? messageId}) async {
    // المسار السريع مسموح بس لو الفقاعة **مبنية فعلًا**. وجود الرسالة في
    // `_bySeq` مش كفاية: القايمة lazy، والفقاعة البعيدة مش موجودة،
    // فـ`_scrollToBubble` كانت بتدور عليها 12 مرة وتستسلم — وده اللي كان
    // بيخلي نتيجة البحث تقفل الشيت وتفضل القايمة مكانها.
    bool built(int targetSeq) =>
        _bubbleKeys[_bySeq[targetSeq]?.id]?.currentContext != null;
    if (seq != null && _bySeq.containsKey(seq)) {
      if (built(seq)) {
        _scrollToBubble(_bySeq[seq]!.id);
      } else {
        _approximateJump(seq);
        _scrollToBubble(_bySeq[seq]!.id);
      }
      return;
    }
    // الرسالة موجودة في الذاكرة بس الفقاعة مش مبنية (قايمة lazy): بنقرّب
    // المكان بالـseq، وبعدها `_scrollToBubble` بتظبّط بدقة.
    if (seq == null && messageId != null) {
      for (final m in _bySeq.values) {
        if (m.id == messageId) {
          if (_bubbleKeys[m.id]?.currentContext != null) {
            _scrollToBubble(m.id);
          } else {
            _approximateJump(m.seq);
            _scrollToBubble(m.id);
          }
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
          _put(m);
        }
        _hasMore = true;
      });
      final target = (seq != null ? _bySeq[seq] : null) ??
          window.firstWhere(
            (m) => messageId == null || m.id == messageId,
            orElse: () => window.first,
          );
      _approximateJump(target.seq);
      _scrollToBubble(target.id);
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// سكرول لرسالة معروضة. الفقاعة ممكن تكون لسه ما اتبنتش، فبنحاول
  /// تاني بعد فريم بدل ما نقول "مش موجودة".
  /// تقريب مكان رسالة مش مبنية: القايمة معكوسة، فالفهرس من تحت × ارتفاع
  /// تقديري. الغرض إن الفقاعة تدخل نطاق البناء فيقدر `ensureVisible` يظبّطها.
  void _approximateJump(int seq) {
    if (!_scroll.hasClients) return;
    final ordered = _visible();
    final index = ordered.indexWhere((m) => m.seq == seq);
    if (index < 0) return;
    final fromBottom = ordered.length - 1 - index;
    // متوسط ارتفاع الصف من أبعاد السكرول الحقيقية، مش 64px ثابتة: الفيديو
    // والألبوم والنص الطويل بيعملوا صفوف أطول بكتير، فالتقدير الثابت كان
    // بيحط المكان بعيد ويخلّي الفقاعة ما تدخلش نطاق البناء.
    final double contentExtent =
        _scroll.position.maxScrollExtent + _scroll.position.viewportDimension;
    final double average = (contentExtent / ordered.length).clamp(24.0, 600.0);
    final estimate =
        (fromBottom * average).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.jumpTo(estimate);
  }

  void _scrollToBubble(String messageId, {int attempt = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _bubbleKeys[messageId]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: context.motion.normal,
          alignment: 0.35,
        );
        _highlightedMessageId.value = messageId;
        Future<void>.delayed(AppTiming.base.highlightHold, () {
          if (mounted && _highlightedMessageId.value == messageId) {
            _highlightedMessageId.value = null;
          }
        });
        return;
      }
      // الفقاعة مش مبنية لسه: القايمة معكوسة وبناء العنصر بياخد أكتر من
      // فريم على الشات الطويل، و3 محاولات مكانوش كفاية (نتيجة البحث
      // كانت بتقفل البحث وتفضل القايمة مكانها). بنحاول أطول شوية بفاصل
      // صغير بدل ما نستسلم.
      if (attempt < 12) {
        Future<void>.delayed(const Duration(milliseconds: 60), () {
          // design-lint: ok (مؤقت أو مهلة، مش حركة)
          if (mounted) _scrollToBubble(messageId, attempt: attempt + 1);
        });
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
    // أرقام الإصدار بتتاخد **قبل** الطلب: الرد ده بيمثل اللحظة دي. أي
    // رسالة اتغيّرت بعد كده (ضغطة أو تحديث تاني) شكلها المحلي أحدث منه،
    // فمش بنكتبه فوقها — حتى لو الطابور كان خلص وقت ما الرد وصل.
    final versions = <String, int>{
      for (final id in ids) id: _reactionVersion[id] ?? 0,
    };
    try {
      final map = await widget.repository.loadReactions(
        chatId: widget.chat.id,
        messageIds: ids,
      );
      if (!mounted) return;
      _setStateBatched(() {
        final merged = onlyMissing
            ? <String, ReactionSummary>{..._reactions, ...map}
            : <String, ReactionSummary>{...map};
        for (final entry in versions.entries) {
          if ((_reactionVersion[entry.key] ?? 0) == entry.value) continue;
          final local = _reactions[entry.key];
          if (local == null) {
            merged.remove(entry.key);
          } else {
            merged[entry.key] = local;
          }
        }
        _reactions = merged;
        _reactionsLoaded.addAll(ids);
      });
    } catch (error, stack) {
      // الترحيل لسه ما اتطبقش — الشات شغال من غير ردود
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.loadReactions');
      }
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
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      final missing = _visible().any((m) => !_reactionsLoaded.contains(m.id));
      if (missing) unawaited(_loadReactions(onlyMissing: true));
    });
  }

  /// استطلاعات الرسايل المعروضة.
  ///
  /// [onlyIds] بيستخدم لما يوصل تغيير صوت على استطلاع واحد: بنقرا ده بس،
  /// مش الشاشة كلها. [onlyMissing] بيستخدم مع كل دفعة رسايل جديدة.
  Future<void> _loadPolls(
      {bool onlyMissing = false, List<String>? onlyIds}) async {
    final List<String> ids = onlyIds ??
        _visible()
            .where((ChatMessage m) => m.isPoll)
            .map((ChatMessage m) => m.id)
            .where((String id) => !onlyMissing || !_pollsLoaded.contains(id))
            .toList();
    if (ids.isEmpty) return;
    try {
      final Map<String, Poll> map = await widget.repository.loadPolls(
        chatId: widget.chat.id,
        messageIds: ids,
      );
      if (!mounted) return;
      _setStateBatched(() {
        _polls = <String, Poll>{..._polls, ...map};
        _pollsLoaded.addAll(ids);
      });
    } catch (error, stack) {
      // الترحيل لسه ما اتطبقش، أو الشبكة قطعت: الشات شغال، والاستطلاع
      // بيفضل على «بيتحمّل» لحد ما الطلب ده ينجح في مرة جاية.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.loadPolls');
      }
    }
  }

  /// استطلاعات الرسايل اللي لسه ما سألناش عنها (بعد أي دفعة رسايل جديدة).
  void _loadPollsSoon() {
    final bool missing = _visible()
        .any((ChatMessage m) => m.isPoll && !_pollsLoaded.contains(m.id));
    if (!missing) return;
    _pollRefresh?.cancel();
    _pollRefresh = Timer(const Duration(milliseconds: 300), () {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      unawaited(_loadPolls(onlyMissing: true));
    });
  }

  /// ضغطة على خيار في استطلاع.
  ///
  /// الشكل بيتغيّر في نفس الفريم (نفس قاعدة ردود الفعل)، والسيرفر هو
  /// المرجع: ردُّه بيستبدل الشكل المحلي بالكامل. لو الطلب فشل، بنرجّع الشكل
  /// القديم بدل ما نسيب المستخدم شايف تصويت مش متسجل.
  Future<void> _votePoll(ChatMessage message, String optionId) async {
    if (!mounted) return;
    final Poll? current = _polls[message.id];
    if (current == null) return;
    if (_pollBusy.contains(message.id)) return;
    if (current.isClosedAt(widget.repository.now)) return;

    final Poll optimistic = current.withMyVote(optionId);
    setState(() {
      _pollBusy.add(message.id);
      _polls = <String, Poll>{..._polls, message.id: optimistic};
    });
    try {
      final Poll? updated = await widget.repository.votePoll(
        pollId: current.id,
        optionIds: optimistic.myOptionIds,
      );
      if (!mounted) return;
      setState(() {
        _pollBusy.remove(message.id);
        if (updated != null) {
          _polls = <String, Poll>{..._polls, message.id: updated};
        }
        _pollsLoaded.add(message.id);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pollBusy.remove(message.id);
        _polls = <String, Poll>{..._polls, message.id: current};
      });
      _toast(AuthService.arabicError(e));
    }
  }

  /// «شوف الأصوات»: شيت فيه كل خيار ومين صوّت له.
  Future<void> _openPollVoters(ChatMessage message) async {
    final Poll? poll = _polls[message.id];
    if (poll == null) return;
    await showPollVotersSheet(context: context, poll: poll);
  }

  /// فتح شاشة إنشاء استطلاع، وإدخال النتيجة في المحادثة على طول.
  Future<void> _openCreatePoll() async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    if (_adminsOnlyForMe) {
      _toast('المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.');
      return;
    }
    // الاستطلاع محتاج السيرفر (الرسالة والخيارات بيتعملوا في معاملة واحدة
    // هناك)، فمن غير نت بنقول للمستخدم بدل ما نحاول ويفشل بصمت.
    if (!NetworkStatus.instance.isOnline) {
      _toast('مفيش نت — الاستطلاع محتاج اتصال عشان يتبعت');
      return;
    }
    // النوع صريح: `route()` بترجّع `Route<CreatedPoll?>` (الشاشة بترجّع
    // null لو المستخدم قفل)، والاستنتاج كان بيعمل `Route<CreatedPoll>`.
    final CreatedPoll? created = await Navigator.of(context).push<CreatedPoll?>(
      PollCreateScreen.route(
        repository: widget.repository,
        chatId: widget.chat.id,
        replyTo: _replyingTo?.id,
      ),
    );
    if (!mounted || created == null) return;
    setState(() {
      _replyingTo = null;
      _bySeq[created.message.seq] = created.message;
      _polls = <String, Poll>{..._polls, created.message.id: created.poll};
      _pollsLoaded.add(created.message.id);
    });
    _scrollToLatest();
    _read.sentByMe(created.message.seq);
    _schedulePostSendHousekeeping();
  }

  /// التفاعل بيتحط على الشاشة في نفس الفريم، والنداء للسيرفر بيتصفّ ورا
  /// اللي قبله على نفس الرسالة.
  ///
  /// ليه طابور: قبل كده كل ضغطة كانت بتفتح نداءين (toggleReaction ثم
  /// loadReactions) من غير أي ترتيب. ضغطتين متتاليتين كانتا بتطلعوا
  /// أربع نداءات متوازية، ورد الأول كان ممكن يوصل بعد التاني ويكتب شكله
  /// القديم فوق الجديد. دلوقتي العملية الواحدة بتخلص قبل ما اللي بعدها
  /// تبتدي، والسيرفر هو المرجع في الآخر.
  Future<void> _react(ChatMessage message, String emoji) {
    // الرد بيتنادى من كولباكات بعد await (قائمة الرسالة، العارض): لو
    // الشاشة اتقفلت في النص، الـsetState هنا بيرمي.
    if (!mounted) return Future<void>.value();
    final id = message.id;
    final version = (_reactionVersion[id] ?? 0) + 1;
    _reactionVersion[id] = version;
    setState(() => _reactions[id] = _toggledReaction(_reactions[id], emoji));
    return _queuePerMessage(_reactionOps, id, () async {
      try {
        await widget.repository.toggleReaction(messageId: id, emoji: emoji);
      } catch (e) {
        if (mounted) _toast(AuthService.arabicError(e));
      }
      // نجح أو فشل، السيرفر هو المرجع: بنجيب شكل الرسالة دي الحقيقي.
      await _refreshReaction(id, version);
    });
  }

  /// بتربط عملية بطابور رسالة واحدة: بتنفّذ بعد اللي قبلها، مش معاها.
  Future<void> _queuePerMessage(
    Map<String, Future<void>> queue,
    String id,
    Future<void> Function() op,
  ) {
    final previous = queue[id];
    final next = Future<void>(() async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // العملية اللي قبلها فشلت: الطابور بيكمّل
        }
      }
      await op();
    });
    queue[id] = next;
    unawaited(next.whenComplete(() {
      if (identical(queue[id], next)) queue.remove(id);
    }));
    return next;
  }

  /// شكل تفاعلات رسالة واحدة من السيرفر.
  ///
  /// [version] هو رقم الضغطة اللي العملية دي بتخصها: لو المستخدم داس تاني
  /// والعملية دي لسه بترجع، الشكل الأحدث هو اللي يفضل والرد ده بيتـرمى.
  Future<void> _refreshReaction(String id, int version) async {
    try {
      final fresh = await widget.repository.loadReactions(
        chatId: widget.chat.id,
        messageIds: <String>[id],
      );
      if (!mounted || _reactionVersion[id] != version) return;
      final row = fresh[id];
      setState(() {
        if (row == null || row.isEmpty) {
          _reactions.remove(id);
        } else {
          _reactions[id] = row;
        }
      });
    } catch (_) {
      // مفيش شبكة: الشكل اللي على الشاشة بيفضل، وأول تحديث ناجح بيصحّحه
    }
  }

  /// نفس منطق السيرفر: إمبوجي أنا حاطه بيتشال، وغيره بيحل مكانه —
  /// الشخص الواحد ليه تفاعل واحد على الرسالة.
  ReactionSummary _toggledReaction(ReactionSummary? current, String emoji) {
    final counts = <String, int>{...?current?.counts};
    final reactors = <String, List<String>>{
      for (final entry
          in (current?.reactors ?? const <String, List<String>>{}).entries)
        entry.key: List<String>.from(entry.value),
    };

    void drop(String who) {
      final left = (counts[who] ?? 1) - 1;
      if (left <= 0) {
        counts.remove(who);
      } else {
        counts[who] = left;
      }
      reactors[who]?.remove(widget.me.id);
      if (reactors[who]?.isEmpty ?? false) reactors.remove(who);
    }

    final mine = current?.mine;
    if (mine == emoji) {
      drop(emoji);
      return ReactionSummary(counts: counts, mine: null, reactors: reactors);
    }
    if (mine != null) drop(mine);
    counts[emoji] = (counts[emoji] ?? 0) + 1;
    reactors[emoji] = <String>[...?reactors[emoji], widget.me.id];
    return ReactionSummary(counts: counts, mine: emoji, reactors: reactors);
  }

  Future<void> _loadStarred() async {
    try {
      final starred = await widget.repository.myStarredMessages();
      if (!mounted) return;
      _setStateBatched(() {
        _starred = starred.map((m) => m.id).toSet();
        // الاستبدال الكامل ممكن يخلّي العدد زي ما هو، والمحفوظ بيأثر في
        // [_visible] (المحفوظ ما بيتشالش لما وقته يخلص).
        _displayEpoch++;
        _starredLoaded = true;
        // المحفوظ اللي كان وقته عدّى وانتظر النجمة: بيرجع مكانه.
        for (final m in _pendingStarCheck) {
          if (_starred.contains(m.id)) _put(m);
        }
        _pendingStarCheck.clear();
      });
    } catch (error, stack) {
      // الترحيل لسه ما اتطبقش — النجمة مش هتظهر، والباقي شغال.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.loadStarred');
      }
      if (mounted) {
        _setStateBatched(() {
          _starredLoaded = true;
          _pendingStarCheck.clear();
        });
      }
    }
    // بعد ما عرفنا المحفوظات: نشيل اللي عدّى وقته من غير المحفوظين.
    _pruneExpired();
  }

  /// نجمة المحفوظات: قلب فوري، وضغطة واحدة شغالة لكل رسالة.
  ///
  /// الضغطة التانية والطلب لسه ما خلصش بتتجاهل (الشكل اتقلب خلاص من
  /// الضغطة الأولى، فمفيش حاجة المستخدم يستناها). ليه: الرجوع عند الفشل
  /// بيشتغل صح بس لو مفيش ضغطة أحدث لمست الشكل في النص — من غير الحارس
  /// ده، ضغطتين سريعتين + فشل الأولى بيسيبوا الشكل عكس السيرفر.
  Future<void> _toggleStar(ChatMessage message) async {
    final id = message.id;
    if (_starBusy.contains(id)) return;
    _starBusy.add(id);
    final on = _starred.contains(id);
    setState(() {
      if (on) {
        _starred.remove(id);
      } else {
        _starred.add(id);
      }
    });
    try {
      if (on) {
        await widget.repository.unstarMessage(id);
      } else {
        await widget.repository.starMessage(id);
      }
      if (mounted) _toast(on ? 'اتشالت من المحفوظات' : 'اتحفظت');
      // شيل النجمة معناه الرسالة بقت زي أي رسالة: لو وقتها عدّى بتتشال
      // في اللحظة دي، مش تستنى المؤقت (١٥ ثانية) وهي معروضة.
      if (on) _pruneExpired();
    } catch (e) {
      if (!mounted) return;
      // الرجوع آمن هنا: الشكل ما اتغيّرش من الضغطة دي، فالعكس بيرجّعه
      // بالظبط للحالة اللي كان عليها.
      setState(() {
        if (on) {
          _starred.add(id);
        } else {
          _starred.remove(id);
        }
      });
      _toast(AuthService.arabicError(e));
    } finally {
      _starBusy.remove(id);
    }
  }

  /// مسح المحادثة عندي: بنمسح من عندي بس، وبنعلّم آخر رقم كمقروء عشان
  /// شارة غير المقروء تختفي (الرقم في السيرفر مش بيتغير بالمسح).
  Future<void> _clearChat() async {
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تمسح المحادثة؟'),
        content: const Text(
            'الرسايل هتختفي من عندك انت بس. الطرف التاني هيفضل شايفها.'),
        actions: [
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

    // مفيش مهلة تراجع هنا. كانت ٦ ثواني: النداء بيتأجل، والتوست بيقول
    // «اتمسحت» فورًا — ولو الشاشة اتقفلت في المهلة النداء ممكن ما يوصلش
    // والسيرفر عمره ما يعرف، والمستخدم شاف نجاح. واتساب ماعندهاش تراجع
    // لمسح المحادثة أصلًا.
    final snapshot = Map<int, ChatMessage>.of(_bySeq);
    final seq = _latestSeq > 0 ? _latestSeq : widget.chat.seq;
    setState(_bySeq.clear);
    // مفيش رسايل، فمفيش حد «جديد» بعد المسح.
    _fresh.clear();
    await _commitClearChat(seq, restore: snapshot);
  }

  /// بياخد `cleared_seq` و`chats.seq` من السيرفر ويضيّق بيهم المعروض.
  ///
  /// الكاش المحلي مش مصدر حقيقة للاتنين: ممكن يكون فيه ٢٠٠ رسالة
  /// والسيرفر بيقول آخر رسالة ١٧ (رسايل اتمسحت)، وممكن يبقى فيه رسايل
  /// تحت `cleared_seq` (المسح حصل من جهاز تاني). الاتنين بيتفلتروا وقت
  /// القراءة، والكاش على القرص بيتنضّف بعدها.
  Future<void> _applyServerClearState() async {
    int cleared;
    int serverSeq;
    try {
      cleared = await widget.repository.fetchClearedSeq(widget.chat.id);
      serverSeq = await widget.repository.fetchChatSeq(widget.chat.id);
    } catch (_) {
      // شبكة: الفلتر المحلي اللي اتطبق في البداية كفاية دلوقتي.
      return;
    }
    if (!mounted) return;
    final int nextCleared = cleared > _clearedSeq ? cleared : _clearedSeq;
    final int nextCeiling = serverSeq > 0 ? serverSeq : _seqCeiling;
    if (nextCleared == _clearedSeq && nextCeiling == _seqCeiling) return;
    _clearedSeq = nextCleared;
    _seqCeiling = nextCeiling;
    await _store.saveClearedSeq(widget.chat.id, nextCleared);
    if (!mounted) return;
    final doomed = <int>{
      for (final entry in _bySeq.entries)
        if ((_clearedSeq > 0 &&
                entry.value.seq > 0 &&
                entry.value.seq <= _clearedSeq) ||
            (_seqCeiling > 0 &&
                entry.value.seq > _seqCeiling &&
                entry.value.localStatus == null))
          entry.key,
    };
    if (doomed.isNotEmpty) {
      setState(() {
        for (final seq in doomed) {
          _bySeq.remove(seq);
        }
      });
    }
    // الحفظ لازم يحصل حتى لو الذاكرة فاضية: الكاش على القرص ممكن يكون فيه
    // ٢٠٠ رسالة والذاكرة ضيّقتها لصفر قبل ما نوصل هنا — والقرص لازم
    // يتنضّف زي الشاشة بالظبط.
    _scheduleCacheSave();
  }

  /// نداء المسح للسيرفر. «اتمسحت» ما تتقالش غير بعد ما السيرفر يرد،
  /// والفشل بيرجّع اللي كان معروض وبيقول السبب بزر محاولة.
  Future<void> _commitClearChat(
    int seq, {
    Map<int, ChatMessage>? restore,
  }) async {
    // السيرفر الأول، والمحلي بعد ما ينجح: مسح الكاش قبل النداء كان معناه
    // إن فشل النداء بيسيب الشاشة فاضية والمخزن رايح، والرسايل ترجع من
    // السيرفر أول ما المحادثة تتفتح تاني — يعني «اتمسحت» وبعدين رجعت.
    try {
      await widget.repository.clearChat(widget.chat.id);
      if (seq > 0) {
        try {
          await widget.repository.markRead(chatId: widget.chat.id, seq: seq);
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      // الشاشة مفتوحة: الرسايل ترجع زي ما كانت (السيرفر لسه شايفها)،
      // والخطأ بيقول السبب ومعاه محاولة تانية.
      if (restore != null && restore.isNotEmpty) {
        setState(() {
          for (final ChatMessage m in restore.values) {
            _putUnlessNewer(m);
          }
        });
      }
      _toast(
        AuthService.arabicError(e),
        actionLabel: 'حاول تاني',
        onAction: () => unawaited(_retryClearChat(restore)),
      );
      return;
    }
    // «مسح المحادثة» لازم يمسح اللي على الجهاز كمان: الرسايل في المخزن
    // المحلي واللينكات الموقّعة في الذاكرة. قبل كده كان بيفضّي `_bySeq`
    // في الرام بس، فإعادة فتح المحادثة بترجّع الرسايل من القرص.
    _signedUrls.clear();
    try {
      await _store.clear(widget.chat.id);
    } catch (_) {
      // المخزن مش متاح: السيرفر اتمسح خلاص.
    }
    // الرقم يتسجل بعد المسح (المسح بيشيل المفاتيح كلها): الفتحة الجاية
    // بتعرف إن أي رسالة تحته ممسوحة حتى لو الكاش رجع من مكان تاني.
    _clearedSeq = seq;
    try {
      await _store.saveClearedSeq(widget.chat.id, seq);
    } catch (_) {
      // مش حرج: السيرفر لسه بيفلتر.
    }
    // كاش القايمة على الجهاز كان بيفضل فيه النص اللي اتمسح لحد ما القايمة
    // تتحمّل تاني — والتطبيق اللي بيتقفل جوه الشات (أو الفتحة اللي بعدها
    // من غير نت) كانت بتعرضه. `chat_list` هو مصدر المعاينة، والكاش نسخة
    // منه، فلازم يتفضّى في نفس لحظة المسح.
    try {
      await ChatListCache.instance.clearPreview(widget.me.id, widget.chat.id);
    } catch (_) {
      // الكاش رفاهية
    }
    // النجاح بيتقال هنا: السيرفر رد والمحلي اتمسح. قبل كده كان بيتقال
    // قبل النداء خالص.
    if (mounted) _toast('اتمسحت');
  }

  /// «حاول تاني» بعد فشل المسح: بيفضّي الشاشة تاني ويبعته للسيرفر.
  Future<void> _retryClearChat(Map<int, ChatMessage>? restore) async {
    if (!mounted) return;
    final snapshot = restore ?? Map<int, ChatMessage>.of(_bySeq);
    final seq = _latestSeq > 0 ? _latestSeq : widget.chat.seq;
    setState(_bySeq.clear);
    _fresh.clear();
    await _commitClearChat(seq, restore: snapshot);
  }

  Future<void> _loadFlags() async {
    try {
      final flags = await widget.repository.loadChatFlags();
      if (!mounted) return;
      final mine = flags[widget.chat.id] ?? const ChatFlags();
      _setStateBatched(() => _flags = mine);
      // الخلفية بتيجي مع نفس النداء — لو الجهاز لسه معندهوش حاجة، ناخدها.
      if (mine.wallpaper != null) {
        await _wallpapers.syncFromServer(<String, ChatWallpaper>{
          widget.chat.id: ChatWallpaper.fromJson(mine.wallpaper),
        });
        if (mounted) await _loadWallpaper();
      }
    } catch (error, stack) {
      // الترحيل لسه ما اتطبقش — القائمة بتفضل شغالة من غيره
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.loadFlags');
      }
    }
  }

  /// تغيير اسم المجموعة — للأدمن والمالك بس (القاعدة في الداتابيز).
  Future<void> _renameGroup() async {
    final current = _titleOverride ?? widget.chat.titleFor(widget.me.id);
    final name = await showAppDialog<String>(
      context: context,
      builder: (_) => _RenameGroupDialog(current: current),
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
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تخرج من المجموعة؟'),
        content: const Text(
            'هتخرج ومش هيوصلك رسايل منها تاني. تقدر ترجع لو حد ضافك.'),
        actions: [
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
      await widget.repository.leaveChat(widget.chat.id);
      // الحفظ المؤجل يتقفل قبل المسح، وإلا الـdispose بيرجّع الرسايل للكاش.
      _revokeAccess();
      // نفس تنظيف الخروج من شاشة المعلومات: كاش الرسايل والوسائط والقايمة.
      await purgeLeftChat(chatId: widget.chat.id, uid: widget.me.id);
      if (!mounted) return;
      setState(() => _leftGroup = true);
      await _verifyMembership();
      if (!mounted) return;
      // بعد المغادرة الشات بيقفل ويرجع للقايمة: محادثة مش عضو فيها
      // مالهاش معنى مفتوحة. `maybePop` بدل `pop` لأن الشات ممكن يكون
      // الجذر (فتح من إشعار أو لينك) و`pop` على الجذر بترمي.
      if (!_closeAfterLeave()) return;
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// عدد الأعضاء اللي بيتعرض في الهيدر.
  ///
  /// بعد مغادرة ناجحة أنا مش عضو، فالمجموع الصح هو اللي بعده — الهيدر
  /// كان بيفضل يقول العدد القديم (٢ بعد ما بقيت ١).
  int get _visibleMemberCount {
    final int total = widget.chat.members.length;
    if (!_leftGroup) return total;
    return total > 0 ? total - 1 : 0;
  }

  /// بيقفل شاشة المحادثة بعد المغادرة ويرجّع المستخدم للقايمة.
  ///
  /// `maybePop` بتقفل لو فيه حاجة تحتها. لو الشات هو الجذر (فتح من إشعار
  /// أو لينك)، بنطلع لأول روت في الستاك — والقايمة هي أول روت دايمًا.
  /// لو حتى ده مش ممكن (تست أو شجرة من غير ستاك)، بنسيب الشاشة بحالة
  /// «مش عضو» بدل ما نرمي.
  bool _closeAfterLeave() {
    if (!mounted) return false;
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return true;
    }
    nav.popUntil((Route<dynamic> route) => route.isFirst);
    return false;
  }

  /// صورة المجموعة: بتترفع على نفس الباكت ونفس المسار
  /// chat-media/<chat_id>/<uid>/<file> اللي الصور بتترفع عليه،
  /// والمسار بس هو اللي بيتحفظ على المحادثة.
  Future<void> _changeGroupPhoto() async {
    await askForPermission(context, AppPermission.photos,
        service: widget.permissionService);
    if (!mounted) return;
    PickedMedia? picked;
    try {
      picked = await MediaService.instance.pickImage();
    } on ImageFormatUnsupported catch (e) {
      _toast(e.message);
      return;
    } catch (_) {
      _toast('مش قادر أفتح المعرض');
      return;
    }
    if (picked == null || !mounted) return;
    try {
      // نفس مسار صورة البروفايل: قص مربع وضغط، فالنتيجة صورة صغيرة
      // ومربعة زي واتساب بدل صورة كاميرا كاملة.
      // الويب: المنتقي بيرجّع بايتات من غير ملف محلي، فبنقرا منها على طول.
      final raw = await GroupPhoto.bytesOf(picked);
      if (!mounted) return;
      final cropped = await Navigator.of(context).push<Uint8List>(
        appVerticalPageRoute<Uint8List>(
          (_) => AvatarCropScreen(bytes: raw),
        ),
      );
      if (cropped == null || !mounted) return;
      final jpeg = await AvatarService.instance.compress(cropped);
      // نفس مسار `GroupPhoto.upload` بالظبط (ويب: بايتات، موبايل: ملف
      // مؤقت) — قبل كده الفرع ده كان بيكتب ملف مؤقت، وعلى الويب
      // `getTemporaryDirectory` بترمي فالصورة ماكانتش بتترفع.
      final path = await GroupPhoto.upload(
        repository: widget.repository,
        chatId: widget.chat.id,
        uid: widget.me.id,
        jpeg: jpeg,
      );
      if (!mounted) return;
      setState(() {
        _photoOverride = path;
        _photoChanged = true;
      });
      _toast('اتغيرت');
    } on AvatarRejected catch (e) {
      if (mounted) _toast(e.message);
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  Future<void> _chatMenu(String action) async {
    try {
      switch (action) {
        case 'select':
          setState(() {
            _selection.clear();
            _selectMode = true;
          });
          return;
        case 'search':
          // شريط البحث في الهيدر، مش الشيت القديم: كان فيه اتنين بحث،
          // واحد في أيقونة الهيدر وواحد في القائمة — والقائمة كانت بتفتح
          // الشيت القديم. دلوقتي الاتنين بيوصلوا لنفس الشريط.
          _enterSearchMode();
          return;
        case 'info':
          await Navigator.of(context).push(AppPageRoute<void>(
            builder: (_) => ChatInfoScreen(
              repository: widget.repository,
              chat: widget.chat,
              me: widget.me,
            ),
          ));
          return;
        case 'call':
          _startVoiceCall();
        case 'callHistory':
          _openCallHistory();
          return;
        case 'mute8':
          await widget.repository.setChatMute(
            widget.chat.id,
            DateTime.now().add(const Duration(
                hours: 8)), // design-lint: ok (مؤقت أو مهلة، مش حركة)
          );
        case 'mute7':
          await widget.repository.setChatMute(
            widget.chat.id,
            DateTime.now().add(const Duration(days: 7)),
          );
        case 'muteForever':
          // كتم دائم: نفس عمود muted_until بتاريخ بعيد (زي القايمة).
          await widget.repository.setChatMute(
            widget.chat.id,
            DateTime.utc(9999, 12, 31),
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
        case 'theme':
          await _openWallpaperSheet();
          return;
        case 'mute':
          await _openMuteSubmenu();
          return;
        case 'list':
          await _openAddToListSubmenu();
          return;
        case 'favourite':
          await _toggleFavouriteChat();
          return;
        case 'export':
          await _exportChat();
          return;
        case 'archive':
          await _toggleArchiveChat();
          return;
        case 'deleteChat':
          await _deleteChatEverywhere();
          return;
        case 'block':
          await _toggleBlock();
          return;
        case 'copyLink':
          await _copyChatLink();
          return;
        case 'clear':
          await _clearChat();
          return;
        case 'disappearing':
          await _pickDisappearing();
          return;
        case 'report':
          await _reportChat();
          return;
      }
      await _loadFlags();
      if (mounted) _toast('تم');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// إبلاغ عن رسالة: شاشة الإبلاغ الكاملة (أسباب + كتابة + إرسال حقيقي).
  Future<void> _reportMessage(ChatMessage message) async {
    await Navigator.of(context).push(AppPageRoute<void>(
      builder: (_) => ReportScreen(
        repository: widget.repository,
        subject: ReportSubject.message,
        subjectId: message.id,
        chatId: widget.chat.id,
      ),
    ));
  }

  /// إبلاغ عن الشخص في الفردية أو عن المجموعة — من نفس شاشة الإبلاغ،
  /// وبعد الإرسال الشاشة بتعرض الحظر (فردية) أو المغادرة (مجموعة).
  Future<void> _reportChat() async {
    final bool isGroup = widget.chat.isGroup;
    // الفردية: اللي بيتبلّغ عنه هو الطرف التاني. المجموعة: المحادثة نفسها.
    final String targetId = isGroup
        ? widget.chat.id
        : (widget.chat.otherUid(widget.me.id) ?? widget.chat.id);
    await Navigator.of(context).push(AppPageRoute<void>(
      builder: (_) => ReportScreen(
        repository: widget.repository,
        subject: isGroup ? ReportSubject.chat : ReportSubject.user,
        subjectId: targetId,
        chatId: widget.chat.id,
        subjectName: widget.chat.titleFor(widget.me.id),
        canBlock: !isGroup,
        canLeave: isGroup,
      ),
    ));
  }

  /// حظر مباشر بعد تأكيد المستخدم (من غير حوار تأكيد تاني).
  Future<void> _blockNow() async {
    final String? other = _otherMemberId;
    if (other == null || _otherBlocked) return;
    HapticFeedback.heavyImpact();
    try {
      await widget.repository.blockUser(other);
      if (!mounted) return;
      setState(() {
        _blockedIds.add(other);
        _otherBlocked = true;
      });
      _toast('اتحظر — المحادثة هتختفي من القايمة');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// بابل نظامية محلية (تغيير مدة الاختفاء).
  void _appendSystemNote(String text) {
    if (!mounted) return;
    final int nextSeq = _bySeq.isEmpty ? 1 : _bySeq.lastKey()! + 1;
    setState(() {
      _bySeq[nextSeq] = ChatMessage(
        id: 'local-system-$nextSeq',
        chatId: widget.chat.id,
        seq: nextSeq,
        senderId: widget.me.id,
        content: text,
        type: 'system',
        createdAt: WallClock.now(),
      );
    });
  }

  Future<void> _loadPinned() async {
    try {
      final pinned = await widget.repository.pinnedMessages(widget.chat.id);
      if (!mounted) return;
      // المحذوفة للجميع مالهاش مكان في شريط المثبتات: البار بيعرض نصها،
      // والنص ده بقى «—» على السيرفر.
      _setStateBatched(
          () => _pinned = pinned.where((m) => !m.isDeleted).toList());
    } catch (error, stack) {
      // patch_033 لسه ما اتطبقش: الشات شغال من غير مثبت
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.loadPinned');
      }
    }
  }

  /// مين يقدر يثبت: أي عضو في الفردية، وأدمن/مالك في المجموعة.
  bool get _canPin => !widget.chat.isGroup || widget.chat.isAdmin;

  /// المحفوظات: جروب بعضو واحد (أنا)، بس مش جروب في الواجهة.
  bool get _isSavedChat => SavedChat.isSaved(widget.chat, widget.me.id);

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
      // الخروج من وضع التحديد مع المسح: من غيره العنوان بيفضل «٠ محدد»
      // والشريط عالق مفتوح بعد ما العملية خلصت.
      setState(() {
        _selection.clear();
        _selectMode = false;
      });
      _toast('اتنسخ');
    }
  }

  Future<void> _starSelection() async {
    final ids = List<String>.from(_selection);
    final saved = <String>[];
    var failed = 0;
    for (final id in ids) {
      try {
        await widget.repository.starMessage(id);
        saved.add(id);
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    setState(() {
      // المحفوظ بيتعلّم في نفس الـsetState: من غير السطر ده [_starred]
      // ما كانش بيتغيّر خالص، فنجمة الرسالة ما كانتش بتظهر بعد «حفظ
      // المحدد» — الرسالة تفضل شبه اللي ما اتحفظتش لحد ما الشات يتفتح
      // تاني (وقتها [_loadStarred] هو اللي بيجيبها من السيرفر).
      _starred.addAll(saved);
      _selection.clear();
      _selectMode = false;
    });
    _toast(failed == 0
        ? 'اتحفظوا'
        : 'اتحفظ ${Ar.number(saved.length)}، و${Ar.number(failed)} فشلوا');
  }

  /// حذف جماعي عندي أنا بس — نداء واحد للسيرفر.
  Future<void> _deleteSelection() async {
    final ids = List<String>.from(_selection);
    if (ids.isEmpty) return;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_isSavedChat
            ? 'حذف ${Ar.number(ids.length)} رسالة محفوظة؟'
            : 'حذف ${Ar.number(ids.length)} رسالة؟'),
        content: Text(
          // المحفوظ مالهوش طرف تاني: الكلام عن «الطرف التاني» بيعكس
          // الحقيقة، والرسايل المحفوظة بتتشال خلاص ومش بترجع.
          _isSavedChat
              ? 'الرسايل المحفوظة هتتشال ومش ترجع تاني.'
              : 'هتتشال من عندك انت بس. الطرف التاني هيفضل شايفها.',
          style: context.typography.body,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'احذف',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // نفس مسار حذف الرسالة الواحدة (_deleteMessage): الشاشة بتتحدّث على
    // طول، والنداء للسيرفر بيستنى مهلة «تراجع»، فلو المستخدم رجع مفيش
    // حاجة بتوصل للسيرفر أصلًا.
    final removed = <ChatMessage>[];
    setState(() {
      for (final m in _visible()) {
        if (ids.contains(m.id)) {
          removed.add(m);
          _bySeq.remove(m.seq);
          _pendingDeletes[m.id] = (message: m, forEveryone: false);
        }
      }
      _selection.clear();
      _selectMode = false;
    });
    if (removed.isEmpty) return;
    _bulkDeleteTimer?.cancel();
    _bulkDeleteTimer = Timer(const Duration(seconds: 6), () {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      _bulkDeleteTimer = null;
      for (final m in removed) {
        _pendingDeletes.remove(m.id);
      }
      unawaited(_commitBulkDelete(removed));
    });
    _toast(
      'بيتشالوا…',
      actionLabel: 'تراجع',
      onAction: () {
        if (!mounted) return;
        _bulkDeleteTimer?.cancel();
        _bulkDeleteTimer = null;
        for (final m in removed) {
          _pendingDeletes.remove(m.id);
        }
        setState(() {
          for (final ChatMessage m in removed) {
            _putUnlessNewer(m);
          }
        });
      },
    );
  }

  /// النداء الحقيقي للسيرفر بعد ما مهلة التراجع الجماعي تخلص.
  Future<void> _commitBulkDelete(List<ChatMessage> messages) async {
    try {
      final count = await widget.repository.deleteMyMessages(
        messages.map((m) => m.id).toList(),
      );
      // السيرفر بيرجّع عدد الصفوف اللي اتكتبت فعلًا. أي عدد أقل من المختار
      // معناه إن فيه رسايل ما اتخفتش: تسجيلها كلها مخفية كان بيخليها
      // تختفي من الجهاز للأبد وهي لسه موجودة عنده.
      if (count < messages.length) {
        if (!mounted) return;
        setState(() {
          for (final m in messages) {
            _put(m);
          }
        });
        _toast(count <= 0
            ? 'الحذف ما تمّش — الرسايل رجعت زي ما هي'
            : 'مقدرناش نحذف كل الرسايل — جرّب تاني');
        return;
      }
      _rememberHidden(messages.map((m) => m.id));
      if (mounted) _toast('اتشالوا');
    } catch (e) {
      if (!mounted) return;
      _toast(AuthService.arabicError(e));
      setState(() {
        for (final ChatMessage m in messages) {
          _putUnlessNewer(m);
        }
      });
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
  /// تسمية المدة بالعربي (نفس القيم اللي السيرفر بيقبلها).
  /// نفس تسميات `disappearingLabel` في `chat_info_screen.dart` بالحرف،
  /// بما فيها الاحتياطي: القيمة اللي مش معروفة بتتقال «مقفولة» بدل سلسلة
  /// فاضية بتخلي الشريط يقول «الرسايل بتختفي بعد » من غير مدة.
  String _disappearingLabel(int seconds) => switch (seconds) {
        86400 => '٢٤ ساعة',
        604800 => '٧ أيام',
        7776000 => '٩٠ يوم',
        _ => 'مقفولة',
      };

  /// بيشيل من الشاشة أي رسالة عدّى وقتها.
  ///
  /// السيرفر بيخفيها بـRLS في نفس اللحظة، بس الشات المفتوح عنده الصف في
  /// الذاكرة، فمن غير المؤقت ده البابل بتفضل ظاهرة لحد ما الشات يتعاد
  /// تحميله — وده بالظبط اللي المفروض ما يحصلش.
  void _pruneExpired() {
    if (!mounted) return;
    // قبل ما نعرف المحفوظات مفيش شيل: الرسالة المحفوظة ما تتبلاش بالغلط.
    if (!_starredLoaded) return;
    // الوقت الموثوق مش ساعة الجهاز: قفزة في الساعة كانت بتمسح رسايل
    // لسه وقتها من الشات المفتوح.
    final now = WallClock.now();
    final before = _bySeq.length;
    // «احتفظ بالرسالة» بيمنع الشيل: الرسالة المحفوظة بتفضل حتى لو
    // `expiresAt` عدّى — ده اللي بيخلي الزرار حقيقي مش زينة.
    //
    // كان التعليق بيقول كده والكود بيشيل كل حاجة عدّى وقتها، فالمحفوظة
    // كانت بتتمسح معاهم. الشرط هنا هو اللي بيمنع ده.
    bool kept(ChatMessage m) => _starred.contains(m.id);
    _bySeq.removeWhere((_, m) => m.isExpiredAt(now) && !kept(m));
    _outgoing.removeWhere((m) => m.isExpiredAt(now) && !kept(m));
    if (_bySeq.length == before) return;
    setState(() {});
    _scheduleCacheSave();
  }

  /// شيت اختيار مدة الاختفاء: مقفولة / ٢٤ ساعة / ٧ أيام.
  Future<void> _pickDisappearing() async {
    final options = <int, String>{
      0: 'مقفولة',
      86400: '٢٤ ساعة',
      604800: '٧ أيام',
      7776000: '٩٠ يوم',
    };
    final picked = await showAppSheet<int>(
      context: context,
      showDragHandle: true,
      // الشيت بيتلف لو المحتوى أطول من المساحة (تكبير نص أو شاشة قصيرة)،
      // بدل ما الـColumn يطفح بـoverflow.
      scrollBody: false,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // الأرقام من APK: حشو الشيت ٢٤، العنوان ٢٠sp وبعده ١٦،
              // وكل خيار ١٦sp بحشو ١٦ فوق وتحت، والشرح ١٦sp بزيادة سطر ٤sp.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  DisappearingTokens.sheetPad,
                  DisappearingTokens.sheetPad,
                  DisappearingTokens.sheetPad,
                  DisappearingTokens.titleGap,
                ),
                child: Text(
                  'الرسايل المختفية',
                  style: context.typography.listTitle
                      .copyWith(fontSize: DisappearingTokens.titleSize),
                ),
              ),
              for (final entry in options.entries)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: DisappearingTokens.sheetPad,
                    vertical: DisappearingTokens.optionPadV,
                  ),
                  leading: Icon(
                    entry.key == _disappearingSeconds
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: entry.key == _disappearingSeconds
                        ? context.colors.primary
                        : context.colors.textSecondary,
                  ),
                  title: Text(
                    entry.value,
                    style: context.typography.body
                        .copyWith(fontSize: DisappearingTokens.optionSize),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(entry.key),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  DisappearingTokens.sheetPad,
                  DisappearingTokens.bodyGapTop,
                  DisappearingTokens.sheetPad,
                  DisappearingTokens.sheetPad,
                ),
                child: Text(
                  'الرسايل الجديدة بس اللي بتختفي، والعدّاد بيبدأ من لحظة الإرسال. '
                  'لما الوقت يخلص الرسالة بتختفي عند الكل، وملفاتها بتتشال من التخزين.',
                  // ١٦sp + زيادة سطر ٤sp في APK؛ بنسيب ارتفاع سطر Cairo زي ما هو
                  // عشان الحروف العربية ما تتقصّش.
                  style: context.typography.body.copyWith(
                    fontSize: DisappearingTokens.bodySize,
                    color: context.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked == _disappearingSeconds) return;
    try {
      await widget.repository.setChatDisappearing(widget.chat.id, picked);
      if (!mounted) return;
      setState(() => _disappearingSeconds = picked);
      // بابل نظامية في المحادثة في نفس اللحظة: السيرفر بيكتب واحدة بنفس
      // النص، بس المستخدم مش لازم يستنى دورة الشبكة عشان يشوف إن التغيير
      // حصل. أول ما رسالة السيرفر توصل بتاخد نفس الـseq فمفيش تكرار.
      _appendSystemNote(
        picked == 0
            ? 'قفلت مدة الرسائل المختفية'
            : 'غيّرت مدة الرسائل المختفية إلى ${_disappearingLabel(picked)}',
      );
      _toast(
        picked == 0
            ? 'الرسايل المختفية اتقفلت'
            : 'الرسايل الجديدة هتختفي بعد ${_disappearingLabel(picked)}',
      );
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// شريط «انت حظرت الشخص ده» فوق الرسايل.
  ///
  /// المحادثة بتفضل مفتوحة للقراءة، والكتابة مقفولة (سببها مكتوب في
  /// مربع الكتابة)، وفيه طريق مباشر لإلغاء الحظر.
  Widget _blockedBar() {
    if (!_otherBlocked) return const SizedBox.shrink();
    final c = AppChatColors.of(context);
    final String name = widget.chat.titleFor(widget.me.id);
    return Material(
      color: c.inputBarBg,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.lg,
          vertical: context.spacing.sm,
        ),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.barDivider)),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.block, size: Sizes.iconSm, color: context.colors.danger),
            SizedBox(width: context.spacing.sm),
            Expanded(
              child: Text(
                // المكالمات كمان، مش الرسايل بس: زرار المكالمة بيختفي من
                // الهيدر في المحادثة دي، والسطر ده هو اللي بيقول ليه.
                'انت حظرت $name — مفيش مكالمات لحد ما تلغي الحظر',
                style: context.typography.meta.copyWith(color: c.secondaryText),
              ),
            ),
            TextButton(
              onPressed: _toggleBlock,
              child: const Text('إلغاء الحظر'),
            ),
          ],
        ),
      ),
    );
  }

  /// شريط ثابت تحت الهيدر بيقول إن الاختفاء مفعّل، وبيوصل لنفس الشيت.
  Widget _disappearingBar() {
    if (_disappearingSeconds <= 0) return const SizedBox.shrink();
    final c = AppChatColors.of(context);
    return Material(
      color: c.inputBarBg,
      child: InkWell(
        onTap: _pickDisappearing,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: context.spacing.lg,
            vertical: context.spacing.sm,
          ),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.barDivider)),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.timer_outlined, size: 16, color: c.inputIcon),
              SizedBox(width: context.spacing.sm),
              Expanded(
                child: Text(
                  'الرسايل بتختفي بعد ${_disappearingLabel(_disappearingSeconds)}',
                  // سطر تاني بدل القص: النص بيطول مع تكبير الخط وعلى 320.
                  maxLines: 2,
                  softWrap: true,
                  overflow: TextOverflow.ellipsis,
                  style: context.typography.caption
                      .copyWith(color: c.incomingText),
                ),
              ),
              Icon(Icons.chevron_right,
                  size: 16,
                  color: c.inputIcon,
                  textDirection: TextDirection.rtl),
            ],
          ),
        ),
      ),
    );
  }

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
          // المواصفة: 48 ارتفاع، إطار ذهبي رفيع، ومسافة 12×6 حواليه.
          margin: EdgeInsetsDirectional.symmetric(
            horizontal: context.spacing.md,
            vertical: Space.u6,
          ),
          // سقف ارتفاع صريح: الشريط بيتبني جوه Column بارتفاع غير محدود،
          // وأي ولد بياخد ارتفاع غير محدود بياكل مساحة القايمة والكومبوزر
          // كلها (ده اللي كان بيحصل: الشريط ظاهر والباقي كله مختفي).
          constraints: const BoxConstraints(
            minHeight: _pinnedBarMinHeight,
            maxHeight: _pinnedBarMinHeight * 2,
          ),
          decoration: BoxDecoration(
            color: context.colors.accentGoldSubtle,
            border: Border.all(
              color: context.colors.accentGoldBorder,
              width: Sizes.borderWidth,
            ),
            borderRadius: BorderRadius.circular(Corners.medium),
            boxShadow: context.shadows.card,
          ),
          // Row مسطّح من غير stretch: الشريط جوه Column بارتفاع غير محدود،
          // وstretch كان بيبعت ارتفاع لانهائي للولاد فيكسر الشجرة كلها أول
          // ما يظهر شريط مثبتة.
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.spacing.lg,
              vertical: context.spacing.sm,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.push_pin_rounded,
                  size: Sizes.iconXs,
                  color: context.colors.accentGold,
                ),
                SizedBox(width: context.spacing.sm),
                Expanded(
                  child: Text(
                    label.isEmpty ? 'رسالة مثبتة' : label,
                    // شريط المثبتة بيلتف على سطرين بدل ما يقص اسم المرسل.
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.meta.copyWith(
                      color: context.colors.textPrimary,
                    ),
                  ),
                ),
                if (_pinned.length > 1)
                  Text(
                    '${Ar.number(_pinned.length)} مثبتة',
                    style: context.typography.meta
                        .copyWith(color: context.colors.textSecondary),
                  ),
                IconButton(
                  tooltip: 'إلغاء التثبيت',
                  onPressed: () => unawaited(_togglePin(newest)),
                  icon: Icon(
                    Icons.close_rounded,
                    size: Sizes.iconSm,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _loadBlocked() async {
    try {
      final ids = await widget.repository.myBlockedIds();
      if (!mounted) return;
      _setStateBatched(() {
        _blockedIds
          ..clear()
          ..addAll(ids);
        final other = _otherMemberId;
        _otherBlocked = other != null && _blockedIds.contains(other);
      });
    } catch (error, stack) {
      // الجدول مش موجود أو النت واقف: الشات شغال عادي. أي فشل تاني
      // (صلاحيات، شكل رد غريب) بيتسجل بتصنيف بدل ما يختفي.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.loadBlocked');
      }
    }
  }

  String? get _otherMemberId {
    if (widget.chat.isGroup) return null;
    for (final id in widget.chat.memberIds) {
      if (id != widget.me.id) return id;
    }
    return null;
  }

  /// الطرف التاني لو حسابه تجاري — الكارت بيتعرض في أول المحادثة (ك-٤).
  ///
  /// المجموعات مالهاش كارت: الحساب التجاري في واتساب بيتعامل معاه في
  /// محادثة فردية بس، وكارت جوه مجموعة هيبقى بيانات حد فوق رسايل ناس
  /// تانية.
  ChatMemberInfo? get _businessPeer {
    final String? uid = _otherMemberId;
    if (uid == null) return null;
    final ChatMemberInfo? member = widget.chat.memberById(uid);
    if (member == null || !member.isBusiness) return null;
    return member;
  }

  Future<void> _toggleBlock() async {
    final other = _otherMemberId;
    if (other == null) return;
    final blocking = !_otherBlocked;
    final name = widget.chat.nameOf(other);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(blocking ? 'حظر $name؟' : 'إلغاء حظر $name؟'),
        content: Text(
          blocking
              ? 'مش هيقدر يبعتلك رسايل، والمحادثة دي هتختفي من القايمة. تقدر ترجع في أي وقت من الإعدادات.'
              : 'هتقدر تتكلموا تاني والمحادثة هترجع للقايمة.',
          style: context.typography.body,
        ),
        actions: <Widget>[
          // الفعل الخطير أحمر ومفصول عن الآمن، والآمن هو الافتراضي
          // (autofocus) — قبل كده الاتنين كانوا بنفس اللون وجنب بعض،
          // فضغطة غلط حظرت حساب حقيقي.
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.colors.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(blocking ? 'احظر' : 'إلغاء الحظر'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    HapticFeedback.heavyImpact();
    try {
      if (blocking) {
        await widget.repository.blockUser(other);
        if (!mounted) return;
        setState(() {
          _blockedIds.add(other);
          _otherBlocked = true;
        });
        // الحظر مابيقفلش المحادثة: بتفضل مفتوحة للقراءة، وشريط فوق
        // بيقول إنك حظرته، ومربع الكتابة مقفول. ده اللي واتساب بيعمله —
        // الخروج من الشات بيسيب المستخدم مش فاهم حصل إيه.
        _toast('اتحظر — المحادثة هتختفي من القايمة');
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
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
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
      _setStateBatched(() => _wallpaper = wallpaper);
    }
  }

  Future<void> _openWallpaperSheet() async {
    final result = await showAppSheet<ChatWallpaper>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ChatWallpaperSheet(
        initial: _wallpaper,
        store: _wallpapers,
      ),
    );
    if (result == null || !mounted) return;
    // الشيت بيرجّع نفس القيمة اللي اتمررت له لو المستخدم مالمسش حاجة، فلو
    // كتبناها على السيرفر كنا بنرجّع الخلفية القديمة بعد ما تتمسح. بنقارن
    // قبل الـsetState عشان منكتبش نفس القيمة مرتين.
    final previous = _wallpaper;
    setState(() => _wallpaper = result);
    if (result != previous) await _wallpapers.set(widget.chat.id, result);
  }

  /// بترفع السقفين للأمام بس. مصدرهم ثلاث طرق (أول تحميل، إشارة realtime،
  /// ودورة تأمين)، وأي واحدة ممكن توصل متأخرة — فمن غير القاعدة دي كان
  /// ممكن المستخدم يشوف ✓✓ أزرق بيرجع رمادي.
  void _applyCeilings({int? delivered, int? read}) {
    final next = _ceilings.value.advancedBy(delivered: delivered, read: read);
    if (next == _ceilings.value || !mounted) return;
    _ceilings.value = next;
    _readCeiling = next.read;
    // مفيش `setState` هنا: [_tick] بيلفّ نفسه في
    // `ValueListenableBuilder<ReceiptCeilings>` وبيقرا السقفين من الـ
    // notifier جوه الباني. يعني اللي بيتعرض بيتحدّث من أي مسار (نص/ميديا/
    // ملصق)، من غير إعادة بناء الشات كله لكل إيصال.
    //
    // قياس على الجهاز: لو الفريم عدّى ٨ مللي (ميزانية ١٢٠Hz) بيتسجل
    // `receipt_jank` بالرقم. غيابه في اللوج = الإيصال مش بيعمل تقطيع.
    unawaited(PerfFrames.jank('receipt_jank'));
  }

  /// هل فيه سؤال على السقفين شغال دلوقتي؟
  ///
  /// من غير الحارس ده، على نت بطيء (الطلب بياخد أكتر من دورة المؤقت)
  /// الطلبات بتتراكم: كل دورة بتفتح طلب جديد، وكلهم بيرجعوا ويطبّقوا على
  /// نفس الحالة.
  bool _ceilingsInFlight = false;

  /// نداء جه والسؤال شغال: بيتعاد مرة واحدة بعد ما يخلص.
  ///
  /// من غيرها النداء اللي بعد الإرسال أو بعد إعادة الاتصال بيضيع
  /// وبيستنى الدورة الجاية، يعني العلامة بتتأخر من غير سبب.
  bool _ceilingsRerun = false;

  /// آخر مرة قرينا السقفين، وأقرب فاصل بين قراءتين.
  ///
  /// بعد الإرسال بتوصل إشارات ورا بعضها (صدى رسالتي، تحديث التسليم، تحديث
  /// القراءة)، وكل إشارة كانت بتعمل رحلتين على السيرفر لنفس الرقمين —
  /// والرحلة الواحدة ~٣٠٠ مللي. الإشارة اللي جوه النافذة بتتأجل لآخرها
  /// بدل ما تتبعت على طول، فالتحديث الحقيقي ما بيضيعش، والعدد بيقل.
  DateTime _ceilingsAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _ceilingsDebounce;
  static const Duration _ceilingsMinGap =
      Duration(seconds: 5); // design-lint: ok (توقيت شبكة، مش حركة)

  /// بيقرا السقفين مرة واحدة. النداءات المتزاحمة بتتصفّ ورا بعضها
  /// بدل ما تبقى طلبات متوازية على نفس الحاجة.
  Future<void> _refreshCeilings() async {
    final DateTime now = DateTime.now();
    final Duration since = now.difference(_ceilingsAt);
    if (since < _ceilingsMinGap) {
      _ceilingsDebounce?.cancel();
      _ceilingsDebounce = Timer(_ceilingsMinGap - since, () {
        _ceilingsDebounce = null;
        if (!mounted) return;
        unawaited(_refreshCeilings());
      });
      return;
    }
    if (_ceilingsInFlight) {
      _ceilingsRerun = true;
      return;
    }
    _ceilingsInFlight = true;
    _ceilingsAt = now;
    try {
      do {
        _ceilingsRerun = false;
        await _refreshCeilingsOnce();
      } while (_ceilingsRerun && mounted);
    } finally {
      _ceilingsInFlight = false;
    }
  }

  Future<void> _refreshCeilingsOnce() async {
    try {
      final value = await widget.repository.fetchCeilings(widget.chat.id);
      _applyCeilings(delivered: value.delivered, read: value.read);
    } catch (error, stack) {
      // مسار متكرر: التسجيل مرة واحدة في الجلسة عشان العطل الواقف
      // ما يملاش التقارير بنفس السطر كل ثانية.
      recordOncePerSession(error, stack, stage: 'chat.refreshCeilings');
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
  ///
  /// **ممنوع** نرمي رسالة معروضة على الشاشة: لو المستخدم طالع فوق يقرأ
  /// القديم ووصلت رسالة جديدة، التقليم القديم كان بياخد أقدم الرسايل —
  /// اللي هي اللي قدامه بالظبط — فالقايمة تنط من مكانها والرسالة اللي
  /// بيقراها تختفي. بنقف عند أقدم فقاعة **مبنية** دلوقتي، والباقي
  /// بيتشال لما يرجع لتحت.
  void _trimHeld() {
    if (_bySeq.length <= _maxHeld) return;
    final keys = _bySeq.keys.toList()..sort();
    var drop = keys.length - _maxHeld;
    for (var i = 0; i < keys.length; i++) {
      final message = _bySeq[keys[i]];
      if (message == null) continue;
      if (_bubbleKeys[message.id]?.currentContext == null) continue;
      // أقدم فقاعة على الشاشة: كل اللي قبلها مش معروض، فيقدر يتشال.
      if (drop > i) drop = i;
      break;
    }
    for (var i = 0; i < drop; i++) {
      final message = _bySeq[keys[i]];
      if (message != null) _bubbleKeys.remove(message.id);
      _bySeq.remove(keys[i]);
    }
  }

  /// الوصول للمحادثة اتشال (خروج، طرد، أو تأكدنا إنك مش عضو).
  ///
  /// لازم يتنادى **قبل** أي مسح للكاش: [dispose] بينادي `_flushCacheSave`
  /// اللي بيكتب `_bySeq` في المخزن المحلي، فلو الحفظ المؤجل فضل شغّال
  /// بيرجّع الرسايل اللي `purgeLeftChat` مسحها للقرص من تاني — والمجموعة
  /// اللي خرجت منها تفضل مقروءة على الجهاز من غير صلاحية.
  void _revokeAccess() {
    _accessRevoked = true;
    _cacheSaveTimer?.cancel();
    _cacheSaveTimer = null;
  }

  void _handleRemoved() {
    if (!mounted) return;
    // الصلاحية اتشالت: بنوقف الحفظ المؤجل قبل أي حاجة، وبنمسح الكاش
    // المحلي (رسايل + ملفات وسائط نزّلتها) زي ما `GroupInfoScreen`
    // بيعمل لما المستخدم يخرج بنفسه.
    //
    // والكومبوزر بيتقفل كمان: `maybePop` مابتعملش حاجة لو الشات مفتوح
    // كراوت جذري (من إشعار أو لينك)، والمستخدم كان يقدر يكتب ويبعت في
    // مجموعة اتشال منها.
    _revokeAccess();
    setState(() => _leftGroup = true);
    unawaited(purgeLeftChat(chatId: widget.chat.id, uid: widget.me.id));
    _toast('اتشلت من المجموعة دي.');
    // نفس مسار المغادرة الذاتية: الشات بيقفل ويرجع للقايمة.
    _closeAfterLeave();
  }

  /// بتحط رسالة في الذاكرة، إلا لو مخفية عن صاحب الحساب.
  ///
  /// كل مسار بيجيب رسايل من السيرفر بيمر من هنا (الصفحة الأولى، السحب،
  /// الفتحات، الأقدم، التحريك). سياسة القراءة بتستثني المخفي، بس أي مسار
  /// تاني ممكن يرجّعه، والرسالة المخفية ممنوع ترجع للشاشة.
  void _put(ChatMessage message) {
    if (_hidden.contains(message.id)) return;
    // تحت cleared_seq = اتمسحت من عندي. الفلتر على القراءة مش على الكتابة:
    // الكاش القديم لسه فيه الرسايل دي.
    if (_clearedSeq > 0 && message.seq > 0 && message.seq <= _clearedSeq) {
      return;
    }
    _bySeq[message.seq] = message;
    // نسخة جديدة لنفس الـseq (تعديل، إصلاح ميديا، تأكيد رسالة): الطول
    // ما اتغيّرش، فالمفتاح الرخيص مش هيلقطها.
    _displayEpoch++;
  }

  /// نفس [_put]، بس بيسيب النسخة الأحدث لو اللي في القايمة أحدث من دي.
  ///
  /// مسارات الحذف والتعديل بتمسك الرسالة قبل نداء شبكة وبترجّعها بعدين.
  /// لو الطرف التاني عدّل أو مسح في النص، الكتابة العمياء بترجّع النسخة
  /// القديمة فوق الأحدث — تم حذف هذه الرسالة ترجع بنصها القديم، أو «تم تعديل»
  /// يطلع فوق شاهد قبر. نفس حماية [_repairMissingMedia] بالظبط.
  void _putUnlessNewer(ChatMessage message) {
    if (_hidden.contains(message.id)) return;
    if (_clearedSeq > 0 && message.seq > 0 && message.seq <= _clearedSeq) {
      return;
    }
    final ChatMessage? current = _bySeq[message.seq];
    if (current != null && current.revision > message.revision) return;
    _bySeq[message.seq] = message;
    _displayEpoch++;
  }

  List<ChatMessage> _visible() {
    final now = WallClock.now();
    // المحذوفة بتفضل في القايمة: المستخدم لازم يشوف «تم حذف هذه الرسالة» في مكانها،
    // مش الرسالة تختفي من غير أثر. اللي بيتشال هي المنتهية بس.
    //
    // مفيش `sort` هنا: `_bySeq` بقى SplayTreeMap، فـ`values` بتطلع مرتّبة
    // بالـseq خلاص. الدالة دي بتتنادى من `build()`، وأي ترتيب هنا كان
    // بيتنفّذ على كل بناء (≈ كل إشارة واردة) مش على تغيير في الرسايل بس.
    // المحفوظة بتفضل معروضة حتى لو وقتها عدّى (نفس قاعدة الشيل).
    return _bySeq.values
        .where((m) =>
            !_hidden.contains(m.id) &&
            (!m.isExpiredAt(now) || _starred.contains(m.id)))
        .toList();
  }

  /// رسالة قصيرة فوق الكومبوزر.
  ///
  /// قبل كده كانت بتظهر في القاع (fixed) وبتغطي شريط الكتابة بالكامل —
  /// على 360 كانت بتخفي المايك والحقل. دلوقتي floating وبهامش سفلي
  /// بقدر ارتفاع الكومبوزر + 8، وعمرها 6 ثواني بدل 4، ومعاها «فهمت»
  /// عشان المستخدم يقفلها بدل ما يستنى.
  void _toast(String message, {String? actionLabel, VoidCallback? onAction}) {
    if (!mounted) return;
    final composerHeight = _composerKey.currentContext?.size?.height ?? 72;
    showChatSnack(
      context,
      message,
      bottomInset: composerHeight,
      actionLabel: actionLabel ?? 'فهمت',
      onAction: onAction,
    );
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || !_hasMore || _bySeq.isEmpty) return;
    _loadingOlder = true;
    try {
      // firstKey = O(log N) بدل المرور على كل الرسايل.
      final int oldestSeq = _bySeq.firstKey()!;
      final older = await widget.repository.loadOlder(
        chatId: widget.chat.id,
        beforeSeq: oldestSeq,
      );
      if (!mounted) return;
      setState(() {
        if (older.isEmpty) _hasMore = false;
        for (final m in older) {
          _put(m);
        }
        _trimHeld();
      });
    } catch (error, stack) {
      // مسار متكرر: التسجيل مرة واحدة في الجلسة عشان العطل الواقف
      // ما يملاش التقارير بنفس السطر كل ثانية.
      recordOncePerSession(error, stack, stage: 'chat.loadOlder');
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
    if (replyTo == null) return null;
    // الهدف بيتجاب بالـid من الرسايل المحمّلة، مش من `_replyingTo`:
    // رفع الميديا بياخد ثواني، ولو المستخدم لغى الرد أو ردّ على رسالة
    // تانية في الوقت ده، الحالة المتغيّرة كانت بتخلي اللمحة تتشال
    // (أو تتحفظ لرسالة غلط).
    final ChatMessage? target =
        _byId(replyTo) ?? (_replyingTo?.id == replyTo ? _replyingTo : null);
    if (target == null) return null;
    final snapshot = ReplySnapshot.of(
      target,
      widget.chat.nameOf(target.senderId),
    );
    return <String, dynamic>{replySnapshotKey: snapshot.toJson()};
  }

  /// الزرار بيفضل في حالة إرسال لحد ما الرسالة تتأكد.
  ///
  /// من غير كده أول ما الرسالة تدخل الشاشة (والنص بيتفضى) الزرار بيرجع
  /// مايك على طول، فضغطة تانية بتبدأ تسجيل صوت بالغلط بدل ما تبعت.
  bool _sendingText = false;

  /// أقصى وقت بنستناه لرد السيرفر قبل ما نعتبر الرسالة مستنية النت.
  ///
  /// من غيره لو الطلب علّق (شبكة بتقطع في النص، fetch معلّق في المتصفح)
  /// الحارس بيفضل مقفول للأبد، وكل ضغطة بعده بترجع في صمت: لا فقاعة ولا
  /// رسالة خطأ، والنص فاضل في الكومبوزر.
  static const Duration _sendTimeout =
      Duration(seconds: 20); // design-lint: ok (شبكة)

  Future<void> _send() async {
    // قياس الفقاعة: من اللمسة لحد ما الفقاعة تدخل الشجرة.
    final int tapAtMs = DateTime.now().millisecondsSinceEpoch;
    // الحارس للزرار بس (شكله). لو حاول يبعت وهو مشغول، الرسالة الجديدة
    // لازم تروح — مش تختفي. الدوسة على الفاضي = مفيش نص، سيبها ترجع.
    if (_sendingText && _input.text.trim().isEmpty) return;
    // شرائح المرفقات بتقفل مع الإرسال: كانت تفضل مفتوحة تحت الكومبوزر
    // بعد ما الرسالة تتبعت، فالمستخدم يشوف صف أزرار مش ليه لازمة.
    if (_attachChips) _setAttachChips(false);
    setState(() => _sendingText = true);
    try {
      await _sendNow(tapAtMs);
    } finally {
      if (mounted) setState(() => _sendingText = false);
    }
  }

  Future<void> _sendNow(int? tapAtMs) async {
    // نص الـIME لسه بيتكوّن: بنثبّت التركيب الأول وبعدين نبعت النص الكامل.
    //
    // قبل كده كان `return` صامت: المستخدم يدوس إرسال ومايحصلش أي حاجة —
    // لا فقاعة ولا خطأ ولا حتى مسح للنص. الحرف الواحد اللي كان بيتبعت بدل
    // الجملة الكاملة هو اللي خلّى الحارس ده يتولد؛ تثبيت التركيب بيحل
    // الاتنين: النص كامل، والضغطة بتعمل حاجة.
    if (_input.value.composing.isValid) {
      final String composed = _input.text;
      _input.value = TextEditingValue(
        text: composed,
        selection: TextSelection.collapsed(offset: composed.length),
      );
    }
    final text = _input.text.trim();
    if (text.isEmpty) return;
    // رسالة من علامات بس («.» أو «…») مش رسالة: كانت بتتبعت كفقاعة خضرا
    // فاضية فيها نقطة والوقت. نفس فلتر المعاينة في القايمة.
    if (text.replaceAll(_punctuationOnly, '').isEmpty) {
      _input.clear();
      return;
    }

    // السيرفر بيرفض أي محتوى أطول من `kMaxMessageChars` بخطأ قيد (23514)
    // من غير رسالة مفهومة، والفقاعة كانت بتتحول فاشلة بسبب مش واضح.
    // بنمنعها هنا وبنقول السبب، والنص بيفضل في الحقل عشان المستخدم
    // يقصّره بدل ما يضيع.
    if (text.length > kMaxMessageChars) {
      _toast(
        'الرسالة طويلة أوي — ${Ar.number(kMaxMessageChars)} حرف هو الحد الأقصى',
      );
      return;
    }

    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }

    if (_adminsOnlyForMe) {
      _toast('المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.');
      return;
    }

    final replyTo = _replyingTo?.id;
    // `private_to` بيرجع يتكتب زي الأصل (قرار عبدالله ٢٤ ديسمبر).
    final Map<String, dynamic>? replyMeta = <String, dynamic>{
      ...?_replyMetadata(replyTo),
      if (_privateReplyUid != null) 'private_to': _privateReplyUid,
    };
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
      _fresh[optimistic.id] = Duration.zero;
      _outgoing.insert(0, optimistic);
      _input.clear();
      _replyingTo = null;
      _privateReplyUid = null;
    });
    // الرقم ده هو الفقاعة نفسها: كل اللي قبله في المسار متزامن، والشبكة
    // بتبدأ بعده. أي تأخير هنا يعني فريم تقيل، مش طلب.
    if (tapAtMs != null) {
      unawaited(PerfLog.record(
        'bubble',
        DateTime.now().millisecondsSinceEpoch - tapAtMs,
      ));
    }
    _lastSavedDraft = '';
    unawaited(_drafts.clear(widget.chat.id));
    // التمرير لآخر رسالة بعد الإرسال — بنفس المسار الآمن اللي بيحترم
    // «تقليل الحركة» بدل animateTo اللي بيرفض مدة صفر.
    _scrollToLatest();

    try {
      // مفيش نت من وجهة نظر المتصفح: مش بنستنى محاولة شبكة معروفة النتيجة،
      // الرسالة بتروح الطابور على طول.
      if (!NetworkStatus.instance.isOnline) {
        await _queueOffline(clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      _directSends.add(clientId);
      final sent = await widget.repository
          .sendMessage(
            chatId: widget.chat.id,
            senderId: widget.me.id,
            text: text,
            clientMsgId: clientId,
            metadata: replyMeta,
            replyTo: replyTo,
          )
          .timeout(_sendTimeout);
      if (!mounted) return;
      if (sent == null) {
        // السيرفر رد من غير صف (رد مش 2xx اتلغى في الطريق، أو رفض مش
        // متصنّف): الرسالة **مش** اتبعتت. قبل كده الفقاعة كانت بتتشال هنا
        // على أي حال — يعني رسالة تختفي من الشات ومن غير صف في الطابور
        // ولا أي خطأ. دلوقتي بترجع الطابور كمستحقة وتتعاد لوحدها.
        await _queueOffline(clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        _bySeq[sent.seq] = sent;
      });
      if (sent != null) {
        unawaited(PerfLog.record(
          'send_ack',
          DateTime.now().difference(optimistic.createdAt).inMilliseconds,
        ));
        // بعت رسالة ⟹ قريت لحد رسالتي أنا بس. «لحد آخر رقم في الشات»
        // كانت بتعلّم رسالة الطرف التاني اللي نزلت في نفس اللحظة (وصلت
        // وانت أوفلاين) مقروءة وانت ما شفتهاش.
        _read.sentByMe(sent.seq);
        // قراءة السقف وردود الفعل تتأجل وتتجمع بدل ما تزاحم الإرسال التالي.
        _schedulePostSendHousekeeping();
      }
    } catch (e) {
      // **الحفظ قبل أي شرط على الشاشة.** كان هنا `if (!mounted) return;`
      // قبل ما الرسالة تدخل الطابور: لو المستخدم خرج من المحادثة والطلب
      // فشل بعدها، الرسالة كانت تضيع — لا وصلت السيرفر ولا اتحفظت في
      // الطابور (١٢ رسالة من ٦٠ في اختبار الضغط، في تلات دفعات).
      if (e is TimeoutException || isOfflineError(e)) {
        // مفيش نت (أو الطلب علّق): بتدخل الطابور وبتتبعت لوحدها. الحالة
        // بتفضل "بتتبعت" مش "فشلت" — الفشل معناه إن حد لازم يتصرف.
        await _queueOffline(clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      if (!mounted) {
        // خطأ حقيقي والشاشة اتقفلت: بنحفظها فاشلة في الطابور عشان تظهر
        // لصاحبها لما يرجع، بدل ما تضيع.
        await _persistFailedSend(
            clientId, text, optimistic, replyTo, replyMeta);
        return;
      }
      // حد سرعة الإرسال: الرسالة مش فاشلة، بتستنى في الطابور وتتعاد
      // لوحدها بعد المدة اللي السيرفر حددها.
      final rateLimit = SendRateLimit.from(e);
      if (rateLimit != null) {
        final queued = await Outbox.instance.enqueue(OutboxItem(
          clientMsgId: clientId,
          chatId: widget.chat.id,
          text: text,
          createdAt: optimistic.createdAt,
          type: optimistic.type,
          replyTo: replyTo,
          // **السياق لازم يمشي مع الصف.** من غير `replyMeta` الرسالة اللي
          // بتضرب حد السرعة بتتبعت بعدين كرسالة عادية: لقطة الرد بتضيع
          // (فالرد يبان مش رد)، و`private_to` بيضيع — يعني رد خاص يتبعت
          // لكل أعضاء المحادثة. ده تسريب، مش شكل.
          metadata: replyMeta,
        ));
        if (!mounted) return;
        if (queued) {
          await Outbox.instance.postpone(
            clientId,
            attempts: 0,
            nextAttemptAt: widget.clock.now().add(rateLimit.retryAfter),
          );
          if (!mounted) return;
          setState(() => _outboxCount = _outboxCount + 1);
          _syncOutboxRetryTimer();
          _toast(rateLimit.message);
          return;
        }
      }
      // خطأ حقيقي (صلاحيات، محادثة اتشالت): الرسالة بتفضل ظاهرة بزر
      // إعادة محاولة بدل ما تختفي.
      //
      // وبتتحفظ في الطابور كـfailed كمان: الفقاعة لوحدها في الذاكرة كانت
      // بتختفي مع أول قفل للتطبيق، والمستخدم فاكر إنه بعت أو إن كلامه ضاع.
      // الفقاعة بتتعلّم فاشلة على طول (الشاشة مش بتستنى القرص)، والحفظ
      // في الطابور بيكمّل في الخلفية.
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(AuthService.arabicError(e));
      unawaited(
        _persistFailedSend(clientId, text, optimistic, replyTo, replyMeta),
      );
    } finally {
      _directSends.remove(clientId);
    }
  }

  /// بتحط رسالة نصية في الطابور لما النت يكون قاطع (أو الطلب علّق).
  ///
  /// الرسالة بتفضل في الطابور على الجهاز (ملف على الموبايل، localStorage
  /// في المتصفح) وتتبعت لوحدها لما النت يرجع — مش بتضيع مع reload.
  Future<void> _queueOffline(
    String clientId,
    String text,
    ChatMessage optimistic,
    String? replyTo,
    Map<String, dynamic>? replyMeta,
  ) async {
    final queued = await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: clientId,
      chatId: widget.chat.id,
      text: text,
      createdAt: optimistic.createdAt,
      replyTo: replyTo,
      metadata: replyMeta,
    ));
    if (!mounted) return;
    if (!queued) {
      // الطابور مليان أو مش قادرين نحفظ على الجهاز: منقولش "هتتبعت"
      // وهي مش محفوظة أصلًا.
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(Outbox.instance.lastWriteError != null
          ? 'مش قادر أحفظ الرسالة على الجهاز — المساحة خلصت؟'
          : 'الطابور مليان — امسح شوية رسايل مستنية وجرّب تاني');
      return;
    }
    setState(() {
      _outboxCount = _outboxCount + 1;
      _queuedOffline = true;
    });
    _syncOutboxRetryTimer();
    // الأعداد من الطابور نفسه: ممكن العنصر كان في الطابور كـfailed
    // واتشال وأتضاف تاني، فالعدّاد اليدوي بيبقى غلط.
    final pending = await Outbox.instance.forChat(widget.chat.id);
    if (mounted) {
      setState(() {
        _outboxCount = pending.where((e) => !e.failed).length;
        _outboxFailed = pending.where((e) => e.failed).length;
        // الرسالة دي بقت في الطابور فعلًا: الساعة عليها صح.
        _queuedIds.add(clientId);
      });
    }
    _toast('مفيش نت — الرسالة هتتبعت لوحدها لما يرجع');
  }

  /// بتحفظ رسالة فشلت فشل حقيقي (مش شبكة) في الطابور كـfailed.
  ///
  /// من غير كده الفقاعة كانت بتعيش في الذاكرة بس: المستخدم يقفل التطبيق
  /// وتختفي، ويحسب إنها اتبعتت. في الطابور بتفضل ظاهرة بزر «حاول تاني»
  /// لحد ما يقرر، ومش بتتبعت لوحدها (الطابور بيتخطى الـfailed).
  Future<void> _persistFailedSend(
    String clientId,
    String text,
    ChatMessage optimistic,
    String? replyTo,
    Map<String, dynamic>? replyMeta,
  ) async {
    try {
      final queued = await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: clientId,
        chatId: widget.chat.id,
        text: text,
        createdAt: optimistic.createdAt,
        type: optimistic.type,
        replyTo: replyTo,
        metadata: replyMeta,
      ));
      // الطابور مليان: الفقاعة بتفضل في الذاكرة بس. لازم المستخدم يعرف
      // إنها **مش محفوظة** — السكوت هنا معناه إنها تضيع مع أول قفل للتطبيق
      // والمستخدم فاكرها اتبعتت.
      if (!queued) {
        // مش قادرين نحفظها: الفقاعة لازم تبان فاشلة (مش «بتتبعت» للأبد)،
        // والنص يرجع لصندوق الكتابة عشان المستخدم يقدر ينسخه، ومسودة
        // محفوظة كخط أخير لو الشاشة اتقفلت قبل ما ياخد باله.
        unawaited(_drafts.save(widget.chat.id, text));
        if (!mounted) return;
        setState(() => _markOutgoing(clientId, MessageStatus.failed));
        if (_input.text.trim().isEmpty) {
          _input.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        }
        _toast('مش قادر أحفظ الرسالة على الجهاز — الطابور مليان. '
            'النص رجع في صندوق الكتابة.');
        return;
      }
      await Outbox.instance.fail(clientId, rejections: Outbox.maxRejections);
      if (!mounted) return;
      final pending = await Outbox.instance.forChat(widget.chat.id);
      if (!mounted) return;
      setState(() {
        _outboxCount = pending.where((e) => !e.failed).length;
        _outboxFailed = pending.where((e) => e.failed).length;
      });
      _syncOutboxRetryTimer();
    } catch (_) {
      // الطابور مش متاح: أسوأ حالة إن الفقاعة تعيش لحد ما الشات يتقفل.
    }
  }

  /// قائمة الرسالة اللي لسه على الجهاز (فشلت أو مستنية النت).
  ///
  /// الرسالة الفاشلة بقيت محفوظة، فلازم يبقى فيه طريقة يشيلها بيها
  /// المستخدم — وإلا فقاعة فاشلة تفضل في الشات للأبد ومفيش غير
  /// «حاول تاني».
  Future<void> _localMessageMenu(ChatMessage message) async {
    final clientId = message.clientMsgId;
    if (clientId == null || _actionsTooSoon()) return;
    final action = await showAppSheet<String>(
      context: context,
      // ١٤ بند: على شاشة قصيرة «حذف» كان بيتقطع من تحت. المسافة السفلية
      // الآمنة بتخلي آخر بند بعيد عن حرف الشاشة.
      scrollBody: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.refresh_rounded),
              title: const Text('حاول تاني'),
              onTap: () => Navigator.of(sheetContext).pop('retry'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('شيل الرسالة'),
              onTap: () => Navigator.of(sheetContext).pop('remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'retry') {
      await _retryOutgoing(message);
    } else if (action == 'remove') {
      await _dismissLocalMessage(message);
    }
  }

  /// شيل رسالة لسه على الجهاز (فشلت ومش هتتبعت).
  Future<void> _dismissLocalMessage(ChatMessage message) async {
    final clientId = message.clientMsgId;
    if (clientId == null) return;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('شيل الرسالة؟'),
        content:
            const Text('الرسالة دي ما اتبعتتش. لو شلتها هتختفي ومش هتتبعت.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'شيل',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await Outbox.instance.remove(clientId).catchError((Object _) {});
    if (!mounted) return;
    // العدّادات بتتقرا من الطابور نفسه: من غير كده شريط «رسايل فشلت»
    // بيفضل ظاهر بعد ما المستخدم يشيل آخر رسالة.
    final remaining = await Outbox.instance.forChat(widget.chat.id);
    if (!mounted) return;
    setState(() {
      _outgoing.removeWhere((m) => m.clientMsgId == clientId);
      _outboxCount = remaining.where((e) => !e.failed).length;
      _outboxFailed = remaining.where((e) => e.failed).length;
    });
    _syncOutboxRetryTimer();
  }

  /// بيشغّل إعادة المحاولة عند أقرب موعد محفوظ في الطابور، بدل ما يسيب
  /// حد السرعة ينتظر دورة المؤقت الدوري كل ١٠ ثواني.
  void _syncOutboxRetryTimer() {
    final int generation = ++_outboxRetryGeneration;
    _outboxRetry?.cancel();
    _outboxRetry = null;
    unawaited(() async {
      final pending = await Outbox.instance.forChat(widget.chat.id);
      if (!mounted || generation != _outboxRetryGeneration) return;
      final DateTime now = widget.clock.now();
      DateTime? nextAttempt;
      for (final item in pending) {
        if (item.failed || item.tooLarge || item.lostFile) continue;
        final DateTime? dueAt = item.nextAttemptAt;
        if (dueAt == null) continue;
        if (nextAttempt == null || dueAt.isBefore(nextAttempt)) {
          nextAttempt = dueAt;
        }
      }
      if (nextAttempt == null) return;
      final Duration delay = nextAttempt.difference(now);
      final Duration wait = delay.isNegative
          ? Duration.zero
          : delay + const Duration(milliseconds: 5);
      _outboxRetry = Timer(
        wait,
        () {
          if (!mounted || generation != _outboxRetryGeneration) return;
          _outboxRetry = null;
          unawaited(_flushOutbox());
          unawaited(_reconcilePending());
        },
      );
    }());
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
    // ميديا: الملف ممكن ما يكونش اترفع أصلًا، فالإرسال المباشر بالـmetadata
    // القديمة بيبعت رسالة بلا مسار والطرف التاني يشوف «تعذّر التحميل» للأبد.
    // الرجوع للطابور هو المسار اللي بيرفع الملف الأول.
    if (message.type != 'text') {
      final queued = await Outbox.instance
          .retryOne(clientId)
          .catchError((Object _) => false);
      if (!mounted) return;
      if (queued) {
        setState(() => _markOutgoing(clientId, MessageStatus.sending));
        unawaited(_flushOutbox());
        return;
      }
    }
    setState(() => _markOutgoing(clientId, MessageStatus.sending));
    // بنشيلها من الطابور قبل المحاولة عشان لو رجعت للطابور تبقى نسخة
    // نضيفة (مش `failed` — العنصر المرفوض مش بيتحاول لوحده).
    unawaited(Outbox.instance.remove(clientId).catchError((Object _) {}));
    _directSends.add(clientId);

    try {
      // مهلة: من غيرها الطلب على سوكت نص مفتوح بيفضل معلّق، والرسالة
      // بتفضل "بتتبعت" للأبد.
      final sent = await widget.repository
          .sendMessage(
            chatId: widget.chat.id,
            senderId: widget.me.id,
            text: message.content,
            clientMsgId: clientId,
            type: message.type,
            metadata: message.metadata,
            replyTo: message.replyTo,
          )
          .timeout(_sendTimeout);
      if (!mounted) return;
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        if (sent != null) _bySeq[sent.seq] = sent;
      });
    } catch (e) {
      if (!mounted) return;
      if (e is TimeoutException || isOfflineError(e)) {
        // الشبكة قطعت في نص المحاولة: ترجع للطابور زي أي رسالة مستنية،
        // مش "فشلت" — الفشل معناه إن حد لازم يتصرف.
        await _queueOffline(
          clientId,
          message.content,
          message,
          message.replyTo,
          message.metadata,
        );
        return;
      }
      final rateLimit = SendRateLimit.from(e);
      if (rateLimit != null) {
        // بترجع للطابور بتأجيل، مش "فشلت".
        final queued = await Outbox.instance.enqueue(OutboxItem(
          clientMsgId: clientId,
          chatId: widget.chat.id,
          text: message.content,
          createdAt: message.createdAt,
          type: message.type,
          replyTo: message.replyTo,
          metadata: message.metadata,
        ));
        if (!mounted) return;
        if (!queued) {
          // الطابور مليان: الرسالة اتشالت منه فوق قبل المحاولة، فلو سيبناها
          // كده بتضيع من غير أي إشارة. بنرجّعها «فشلت» بزر إعادة محاولة.
          setState(() => _markOutgoing(clientId, MessageStatus.failed));
          _toast('الطابور مليان — الرسالة ما اتبعتتش، جرّب تاني');
          return;
        }
        await Outbox.instance.postpone(
          clientId,
          attempts: 0,
          nextAttemptAt: widget.clock.now().add(rateLimit.retryAfter),
        );
        if (!mounted) return;
        setState(() {
          _markOutgoing(clientId, MessageStatus.sending);
          _outboxCount = _outboxCount + 1;
        });
        _toast(rateLimit.message);
        return;
      }
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(AuthService.arabicError(e));
      // نفس اللي بيحصل في الإرسال الأول: الفشل بيتحفظ عشان ما يضيعش
      // مع قفل التطبيق.
      unawaited(_persistFailedSend(
        clientId,
        message.content,
        message,
        message.replyTo,
        message.metadata,
      ));
    } finally {
      _directSends.remove(clientId);
    }
  }

  Future<void> _editMessage(ChatMessage message) async {
    final result = await showAppDialog<String>(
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
          _putUnlessNewer(message.copyWith(
            content: result,
            editedAt: DateTime.now(),
          ));
        });
      }
    } on MessageGoneException catch (e) {
      // السيرفر قال إن التعديل مش ممكن (الرسالة اتشالت أو النافذة قفلت):
      // مش حالة شبكة، فمفيش طابور ومفيش «هيتبعت لما النت يرجع».
      if (mounted) _toast(e.message);
      return;
    } on StateError catch (e) {
      // نفس المعنى لما يجي من نسخة أقدم من الريبو بترمي StateError بدل
      // النوع الجديد — قبل كده كان بيتعامل كأنه انقطاع نت ويتحفظ في
      // الطابور ويوعد بإرسال مستحيل.
      if (isMessageGone(e)) {
        if (mounted) _toast(editWindowClosedText);
        return;
      }
      rethrow;
    } on PostgrestException catch (e) {
      // أخطاء الداتابيز بتتقال زي ما هي — أشهرها إن الرسالة اتحذفت
      // وانت مش واصل، والتعديل ساعتها مستحيل ينجح.
      _toast(AuthService.arabicError(e));
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.editMessage');
      }
      // النت قطع: التعديل بيتحفظ في الطابور وبيتحاول تاني بدل ما يضيع
      final queued = await Outbox.instance.enqueue(OutboxItem(
        clientMsgId:
            'edit-${message.id}-${DateTime.now().millisecondsSinceEpoch}',
        chatId: widget.chat.id,
        text: result,
        createdAt: DateTime.now(),
        kind: 'edit',
        messageId: message.id,
      ));
      if (!mounted) return;
      if (!queued) {
        _toast(Outbox.instance.lastWriteError != null
            ? 'مش قادر أحفظ التعديل على الجهاز — المساحة خلصت؟'
            : 'الطابور مليان — التعديل ما اتحفظش، جرّب تاني');
        return;
      }
      setState(() {
        _putUnlessNewer(message.copyWith(
          content: result,
          editedAt: DateTime.now(),
        ));
        _outboxCount = _outboxCount + 1;
      });
      _toast('مفيش نت — التعديل هيتحفظ ويتبعت لما يرجع');
    }
    // التعديل بيغيّر نص رسالة متخزنة في الكاش المحلي. من غير الحفظ ده،
    // قفل الشات وفتحه بيرجّع النص القديم لحد ما التعديل يتفلش (واللي
    // بياخد وقت أطول بكتير لو النت لسه مقطوع).
    if (mounted) _scheduleCacheSave();
  }

  /// سبب السيرفر لو التحويل اترفض لأن الطرف التاني حاظر بداية المحادثة،
  /// وإلا `null` (واللي بينادي بيقع على الرسالة العامة).
  ///
  /// المطابقة على **النص** زي `serverMessageArabic` مش على كود 42501:
  /// الكود ده بيجي من RLS كمان، وأي رفض صلاحيات تاني مالهوش نفس المعنى.
  static String? _blockedChatReason(Object error) {
    if (error is PostgrestException) {
      final String? known = serverMessageArabic(error.message);
      if (known == chatWithBlockedUserText) return known;
    }
    return null;
  }

  /// تحويل رسالة (نص أو ميديا) لمحادثة واحدة أو أكتر.
  ///
  /// الميديا مش بتترفع تاني: نفس مسار التخزين بيتحفظ في الرسالة الجديدة،
  /// فالملف واحد على السيرفر مهما اتحوّل لناس كتير. العلامة `forwarded`
  /// في الـ metadata هي اللي بتخلي الفقاعة تقول «تم التحويل».
  Future<void> _forwardMessage(ChatMessage message) async {
    List<ChatSummary> chats;
    try {
      chats = await widget.repository.loadChats(limit: 200);
    } catch (e) {
      if (!mounted) return;
      // حد السرعة على قراءة المحادثات مش فشل: «استنى شوية» وزرار يعيد
      // التحويل. قبل كده كان بانر خطأ عام والشيت ما بيفتحش خالص — ميزة
      // التحويل كانت واقفة تمامًا.
      final SendRateLimit? rate = SendRateLimit.from(e);
      _toast(
        rate != null
            ? 'السيرفر مشغول شوية — ${rate.message}'
            : 'مش قادر أحمّل المحادثات — ${AppFailure.from(e).message}',
        actionLabel: 'حاول تاني',
        onAction: () => unawaited(_forwardMessage(message)),
      );
      return;
    }
    chats = chats.where((c) => c.id != widget.chat.id && c.canWrite).toList();
    if (!mounted) return;
    if (chats.isEmpty) {
      _toast('مفيش محادثة تانية تحوّلها');
      return;
    }

    // جهات الاتصال كمان، مش المحادثات بس. اللي عنده رقم في الدفتر أو اسم
    // محفوظ ولسه مفتحش محادثة كان مش موجود في الشيت خالص.
    var contacts = const <AppUser>[];
    try {
      contacts = await widget.repository.loadPrivacyContacts();
    } catch (_) {
      // القايمة مش حرجة: الشيت بيفتح بالمحادثات بس.
    }
    if (!mounted) return;
    final selection = await showForwardPicker(
      context,
      chats: chats,
      contacts: contacts,
      meId: widget.me.id,
    );
    if (selection == null || selection.isEmpty) return;
    // الشخص اللي مالوش محادثة: بنفتحها الأول — `createDirectChat` بيرجّع
    // الموجودة لو كانت موجودة أصلًا، فمفيش محادثة مكررة.
    final targets = <String>{...selection.chatIds};
    var openFailed = 0;
    // سبب السيرفر لو الفشل كله كان رفض بداية محادثة (الطرف التاني حاظر):
    // «التحويل فشل» العامة مابتقولش للمستخدم يعمل إيه ولا ليه.
    String? blockedReason;
    // كام واحد من الفشل كان سببه الحجب: لو كل الفشل حجب، سطر الفشل
    // الجزئي بيقول السبب بدل ما يقول «فشلت في X» من غير ليه.
    var blockedFailed = 0;
    for (final uid in selection.userIds) {
      try {
        targets.add(await widget.repository.createDirectChat(uid));
      } catch (e) {
        openFailed++;
        final String? reason = _blockedChatReason(e);
        if (reason != null) {
          blockedReason ??= reason;
          blockedFailed++;
        }
      }
    }
    if (targets.isEmpty) {
      if (mounted) _toast(blockedReason ?? 'التحويل فشل — جرّب تاني');
      return;
    }

    // قائمة مفاتيح مسموحة بدل نسخ الميتاداتا كلها.
    //
    // النسخ الخام كان بيودّي مع الرسالة المحوّلة: `private_to` (رد خاص
    // موجّه لناس معيّنة)، و`reply_snapshot` (الرسالة اللي كان بيرد عليها)،
    // و`thumb_local` (مسار ملف على جهاز المرسل) — يعني بيانات تخص
    // المحادثة الأصلية بتظهر في محادثة تانية.
    const Set<String> forwardableKeys = <String>{
      'path',
      'name',
      'mime',
      'size',
      'width',
      'height',
      'thumb',
      'waveform',
      'duration',
      'duration_ms',
      'playable',
      'pack_id',
    };
    final metadata = <String, dynamic>{
      for (final entry
          in (message.metadata ?? const <String, dynamic>{}).entries)
        if (forwardableKeys.contains(entry.key)) entry.key: entry.value,
      'forwarded': true,
    };
    final type = message.type == 'system' ? 'text' : message.type;
    var sent = 0;
    // المحادثات اللي ماقدرناش نفتحها للشخص المختار بتتحسب فشل.
    var failed = openFailed;
    for (final chatId in targets) {
      try {
        await widget.repository.sendMessage(
          chatId: chatId,
          senderId: widget.me.id,
          text: message.content,
          type: type,
          metadata: metadata,
        );
        sent++;
      } catch (e) {
        failed++;
        final String? reason = _blockedChatReason(e);
        if (reason != null) {
          blockedReason ??= reason;
          blockedFailed++;
        }
      }
    }
    if (!mounted) return;
    final String sentLabel = _countLabel(
      sent,
      one: 'محادثة واحدة',
      two: 'محادثتين',
      few: 'محادثات',
      many: 'محادثة',
    );
    if (failed == 0) {
      _toast(sent == 1 ? 'اتحوّلت' : 'اتحوّلت لـ$sentLabel');
    } else if (sent == 0) {
      // كل التحويل فشل: لو السبب إن الطرف التاني حاظر، بنقول السبب.
      _toast(blockedReason ?? 'التحويل فشل — جرّب تاني');
    } else {
      final String failedLabel = _countLabel(
        failed,
        one: 'محادثة واحدة',
        two: 'محادثتين',
        few: 'محادثات',
        many: 'محادثة',
      );
      // جزء اتفرورد وجزء لأ: السطر بيقول الاتنين — كام واحد راح، والباقي
      // مشي ليه. الحجب بيتقال بكلامنا («المحادثة محظورة») مش بنص السيرفر
      // الخام، والشرط إن **كل** الفشل كان حجب: لو فيه فشل تاني معاه،
      // السبب مش واحد فالسطر العام أصدق.
      _toast(blockedFailed == failed
          ? 'اتحوّلت لـ$sentLabel والباقي مش راح لأن المحادثة محظورة'
          : 'اتحوّلت لـ$sentLabel وفشلت في $failedLabel');
    }
  }

  /// الرسايل اللي بتتشال دلوقتي: بتفضل في القايمة لحد ما طيّها يخلص.
  final Set<String> _collapsing = <String>{};

  /// حذف ناعم: الرسالة بتتشال من الشاشة على طول، والنداء للسيرفر بيستنى
  /// مهلة التراجع. لو المستخدم رجعها، مفيش أي حاجة بتوصل للسيرفر.
  final Map<String, Timer> _deleteTimers = <String, Timer>{};

  /// مؤقت التراجع الجماعي: الحذف بيتنفذ بعده لو المستخدم مرجعش.
  Timer? _bulkDeleteTimer;

  /// الرسايل اللي مستنية مهلة التراجع، بالرسالة نفسها مش بالمعرّف بس.
  ///
  /// الشاشة لو اتقفلت قبل المهلة، الحذف لازم يتنفذ برضه: من غير الخريطة دي
  /// كان المؤقت بيتلغي والرسالة تفضل على السيرفر وتظهر تاني لما المحادثة
  /// تتفتح — يعني المستخدم شافها اتشذفت وهي راجعة.
  /// الرسايل اللي مستنية مهلة التراجع. النية محفوظة معاها: «للجميع»
  /// ولا «عندي بس». من غيرها كان الخروج من الشات جوه المهلة بيحوّل
  /// «حذف عندي» لحذف للجميع، فالطرف التاني يشوف «تم حذف هذه الرسالة» في
  /// حاجة المستخدم قصد يشيلها من عنده هو بس.
  final Map<String, ({ChatMessage message, bool forEveryone})> _pendingDeletes =
      <String, ({ChatMessage message, bool forEveryone})>{};

  /// رسايل وصلت دلوقتي (إرسال أو realtime): بتدخل بحركة، والقديمة لأ.
  /// القيمة = تأخير الحركة (لتدرّج أول دفعة رسايل لما الشات يفتح).
  final Map<String, Duration> _fresh = <String, Duration>{};

  /// آخر رسالة اترد عليها: شريط الرد بيفضل يعرضها وهو بينطوي.
  ChatMessage? _lastReplyTarget;

  /// عدد الفقاعات اللي بتدخل بتدرّج أول ما الشات يفتح.
  static const int _staggerCount = 6;

  /// **كل** مسارات حذف الرسالة بتعدي من هنا: زرار السلة في شريط الأكشن،
  /// بنود ⋮، وشاشة المحفوظات. الدايلوج بيسأل اختيارين زي واتساب، وبعده
  /// كل اختيار بيمشي على مساره الحقيقي ([_deleteForEveryone] أو
  /// [_deleteForMe]) — مفيش حذف مباشر بضغطة واحدة من غير تأكيد.
  ///
  /// «حذف للجميع» مابيتعرضش أصلًا لو مش مسموح (مش رسالتي، أو عدّت نافذة
  /// الحذف، أو محادثة محفوظة) — بدل ما يتعرض وبعدين يفشل على السيرفر.
  Future<void> _confirmDelete(ChatMessage message) async {
    final bool canEveryone = _messageActionsFor(message).any(
      (MessageContextAction a) => a.id == MessageContextAction.idDelete,
    );
    final _DeleteChoice? choice = await showAppDialog<_DeleteChoice>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف الرسالة'),
        contentPadding: const EdgeInsets.symmetric(vertical: Space.u8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              key: const Key('delete_for_me'),
              leading: const Icon(Icons.delete_outline),
              title: const Text('حذف عندي'),
              subtitle: const Text('هتتشال من عندك بس، والباقي هيفضل شايفها.'),
              onTap: () => Navigator.of(dialogContext).pop(_DeleteChoice.forMe),
            ),
            if (canEveryone)
              ListTile(
                key: const Key('delete_for_everyone'),
                leading: const Icon(Icons.delete_sweep_outlined),
                title: const Text('حذف للجميع'),
                subtitle:
                    const Text('هتتشال من عندك وعند كل اللي في المحادثة.'),
                onTap: () =>
                    Navigator.of(dialogContext).pop(_DeleteChoice.forEveryone),
              ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == _DeleteChoice.forEveryone) {
      await _deleteForEveryone(message);
    } else {
      await _deleteForMe(message);
    }
  }

  /// حذف للجميع بعد التأكيد: طوي ← تراجع ٦ ثواني ← نداء السيرفر.
  ///
  /// الرسالة بتطوي ([MaybeCollapseAway] هي اللي بترسم الطي) وبتتشال من
  /// القايمة على طول، ورسالة الحالة بتدّي «تراجع» 6 ثواني. النداء للسيرفر
  /// بيتبعت بعد المهلة دي، فلو المستخدم رجعها مفيش حاجة بتوصل للسيرفر
  /// أصلًا. لو السيرفر رفض، بترجع في مكانها بالخطأ المكتوب.
  Future<void> _deleteForEveryone(ChatMessage message) async {
    if (!mounted) return;
    // **الصف بيفضل ظاهر لحد ما السيرفر يرد.**
    //
    // قبل كده كان بيتشال من القايمة قبل النداء، فالرسالة تختفي والمستخدم
    // شاف إنها اتحذفت — ولو الطلب ما وصلش (شبكة، جلسة، خطأ في القاعدة)
    // السيرفر يفضل شايفها والتطبيق بيقول إنها اتحذفت. الشيل المبكر كان
    // بيكدب في الحالتين: نجاح مش مضمون، وإعادة الفتح بترجّعها.
    // النجاح = السيرفر رد → الصف بيتحوّل tombstone في [_commitDelete].
    setState(() => _collapsing.add(message.id));
    final settle = context.motion.normal;
    await Future<void>.delayed(settle);
    if (!mounted) return;
    setState(() => _collapsing.remove(message.id));
    // **مفيش مهلة تراجع هنا.** الحذف للجميع بيتنفّذ فورًا زي واتساب:
    // المهلة كانت وعد في الذاكرة بس — المستخدم يقفل التطبيق أو يعمل
    // reload في الست ثواني، المؤقّت يموت، والرسالة تفضل على السيرفر
    // ومختفية من الشات (فراغ ما بيتحلّش، ورسالة «اتحذفت» وهي ما اتحذفتش).
    // النجاح بيتقال بعد رد السيرفر ([_commitDelete])، والفشل بيرجّع
    // الرسالة بتوست فيه السبب.
    await _commitDelete(message);
  }

  /// «حذف عندي» نجح على السيرفر: بنسجّله في طقم المخفي في الكاش.
  ///
  /// قبل كده الكاش كان بيرجّع الرسالة ولو السيرفر مش بيرجّعها، فالرسالة
  /// كانت تختفي وتفضل مخفية على السيرفر، وترجع تاني أول ما المحادثة
  /// تتفتح من الكاش — الحل كان مسح كاش الشات، وده اللي بيحصل هنا.
  void _rememberHidden(Iterable<String> ids) {
    final list = ids.toList();
    if (list.isEmpty) return;
    // الذاكرة فورًا: أي رسالة ترجع من السيرفر بعد كده بتتفلتر في [_put].
    _hidden.addAll(list);
    unawaited(_store.addHidden(widget.chat.id, list));
    _scheduleCacheSave();
  }

  /// حذف صامت وقت الخروج: الشاشة بتتقفل، فمفيش رسالة ولا setState ولا
  /// خطأ بيطلع لمستمع مفيش موجود.
  Future<void> _commitDeleteSilently(ChatMessage message) async {
    try {
      await widget.repository.deleteMessage(
        chatId: widget.chat.id,
        messageId: message.id,
      );
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack,
            reason: 'chat.commitDeleteSilently');
      }
      // الشاشة اتقفلت: مفيش حد يسمع. الحذف هيتكرر مع أي محاولة تانية.
    }
  }

  /// نفس فكرة [_commitDeleteSilently] لكن للحذف من عندي أنا بس.
  Future<void> _commitDeleteForMeSilently(ChatMessage message) async {
    try {
      final count =
          await widget.repository.deleteMyMessages(<String>[message.id]);
      // صفر = الإخفاء ما اتحفظش: منسجلش حاجة، والرسالة تفضل في الكاش
      // (اللقطة بتشمل المستني) فترجع تبان زي ما هي. السيرفر رد، فالمعرّف
      // بيتشال من المستني — إعادة المحاولة مش هتغيّر حاجة.
      if (count <= 0) {
        await _store.removePendingHide(widget.chat.id, <String>[message.id]);
        return;
      }
      // الشاشة اتقفلت: مفيش setState ولا حفظ مجدول، بس الطقم لازم يتكتب
      // وإلا الرسالة ترجع من الكاش في الفتحة الجاية.
      await _store.addHidden(widget.chat.id, <String>[message.id]);
      await _store.removePendingHide(widget.chat.id, <String>[message.id]);
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(
          error,
          stack,
          reason: 'chat.commitDeleteForMeSilently',
        );
      }
      // شبكة: المعرّف بيفضل مستني، و[_settlePendingHides] بتحاول في أول
      // فتحة للشات.
    }
  }

  /// بيكمّل «حذف عندي» اللي التطبيق اتقفل قبل ما يبعته للسيرفر.
  ///
  /// المعرّفات بتيجي من المخزن وبتتحسب مخفية من أول فريم، فالرسالة ما
  /// بترجعش للشاشة في النص. لو النداء فشل بشبكة بيسيبها مستنية للفتحة
  /// الجاية؛ ولو السيرفر رد (حتى بصفر) بنسجّلها مخفية ونشيلها من المستني —
  /// المستخدم طلب إخفاها، وإعادة المحاولة على رسالة السيرفر رافضها أو
  /// مش لاقيها مش هتنجح.
  Future<void> _settlePendingHides(Set<String> ids) async {
    if (ids.isEmpty) return;
    final list = ids.toList();
    try {
      await widget.repository.deleteMyMessages(list);
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.settlePendingHides');
      }
      return;
    }
    if (!mounted) return;
    await _store.addHidden(widget.chat.id, list);
    await _store.removePendingHide(widget.chat.id, list);
  }

  /// النداء الحقيقي للسيرفر بعد ما مهلة التراجع تخلص.
  ///
  /// النجاح بيتقال بعد ما السيرفر يقبل بس: قبل كده كان التوست بيقول
  /// «الرسالة اتحذفت» من أول الضغطة، والسيرفر بيرفض، فالمستخدم بيتبلّغ
  /// بحذف للجميع ما حصلش.
  Future<void> _commitDelete(ChatMessage message) async {
    try {
      await widget.repository.deleteMessage(
        chatId: widget.chat.id,
        messageId: message.id,
      );
      // **الصف بيفضل في مكانه كـtombstone، مش بيتشال.**
      //
      // الشيل كان بيخلي الشكل يعتمد على توقيت تحديث السيرفر: بعض الرسايل
      // كانت تسيب «تم حذف هذه الرسالة» في مكانها (لما الصف المحذوف يوصل مع
      // التحديث) وبعضها تسيب فراغ (لما الشيل المحلي يسبق التحديث). واتساب
      // بيسيب الصف. فبنحوّله هنا: نفس المكان ونفس `seq`، محتوى فاضي،
      // معلَم محذوف، من غير ميتاداتا (لقطة الرد والـprivate_to بيتشالوا).
      final ChatMessage tombstone = message.copyWith(
        content: '',
        deletedAt: DateTime.now(),
        metadata: const <String, dynamic>{},
      );
      if (mounted) {
        setState(() {
          _deleteFailed.remove(message.id);
          _putUnlessNewer(tombstone);
        });
        _scheduleCacheSave();
      }
      // الردود اللي بتقتبس الرسالة دي: الاقتباس بيتعرض من اللمحة المحفوظة
      // في `metadata`، فبتفضل فيها نص الرسالة الأصلية. السيرفر بيكتب
      // «تم حذف هذه الرسالة» في نسخته، والكاش المحلي لازم يعمل نفس الشيء.
      _scrubReplySnapshots(message.id);
      if (mounted) _toast('الرسالة اتحذفت');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // العلامة على الصف تفضل لحد ما الحذف ينجح — مش التوست اللي بيختفي.
        _deleteFailed.add(message.id);
        _putUnlessNewer(message);
      });
      // حد السرعة (٣٠ حذف في الدقيقة) مش فشل: «استنى شوية». والسيرفر
      // بيرجّعه 429 أو 500، الاتنين بيتقروا من هنا.
      final SendRateLimit? rate = SendRateLimit.from(e);
      _toast(
        rate != null
            ? 'حذفت بسرعة أكتر من المسموح — ${rate.message}'
            : deletionFailureMessage(e, what: 'الحذف للجميع'),
        // زرار حقيقي مش نص: بيعيد نفس العملية.
        actionLabel: 'حاول تاني',
        onAction: () => unawaited(_retryDeleteForEveryone(message)),
      );
    }
  }

  /// إعادة محاولة الحذف للجميع من زرار «حاول تاني».
  ///
  /// الصف بيتشال تاني (زي الضغطة الأصلية) وبعدها نفس النداء — فالفشل
  /// المتكرر بيرجّعه بنفس الرسالة، والنجاح بيسيب الـtombstone.
  Future<void> _retryDeleteForEveryone(ChatMessage message) async {
    if (!mounted) return;
    // مفيش شيل للصف قبل المحاولة: نفس قاعدة الضغطة الأصلية.
    await _commitDelete(message);
  }

  /// بيمسح نص الرسالة المحذوفة من لمحات الردود المحمّلة.
  ///
  /// بيشتغل على الذاكرة والكاش مع بعض: لو اشتغل على الذاكرة بس، اللمحة
  /// القديمة ترجع مع أول فتح للشات من اللقطة.
  void _scrubReplySnapshots(String deletedId) {
    var changed = false;
    for (final MapEntry<int, ChatMessage> entry in _bySeq.entries.toList()) {
      final ChatMessage m = entry.value;
      final Map<String, dynamic>? meta = m.metadata;
      if (meta == null) continue;
      final Object? snap = meta[replySnapshotKey];
      if (snap is! Map) continue;
      if (snap['id'] != deletedId) continue;
      // السيرفر بيكتب الصيغة القديمة في نسخته، فبنقبلها زي الجديدة.
      if (snap['preview'] == 'تم حذف هذه الرسالة' ||
          snap['preview'] == 'رسالة محذوفة') {
        continue;
      }
      _bySeq[entry.key] = m.copyWith(
        metadata: <String, dynamic>{
          ...meta,
          replySnapshotKey: <String, dynamic>{
            ...Map<String, dynamic>.from(snap),
            'preview': 'تم حذف هذه الرسالة',
          },
        },
      );
      changed = true;
    }
    if (!changed) return;
    _scheduleCacheSave();
    if (mounted) setState(() {});
  }

  /// مين عمل التفاعل — بيتفتح بالدوس المطول على شريط التفاعل تحت
  /// الفقاعة. الدوس العادي بيسيب/يحط تفاعلي زي ما هو.
  void _showReactors(ChatMessage message, String emoji) {
    final summary = _reactions[message.id];
    if (summary == null || summary.counts.isEmpty) return;

    final ordered = summary.counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    showAppSheet<void>(
      context: context,
      scrollBody: false,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: context.spacing.sm),
              for (final entry in ordered)
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.spacing.lg,
                    vertical: context.spacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(entry.key,
                              style: const TextStyle(
                                  fontSize:
                                      20)), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                          SizedBox(width: context.spacing.sm),
                          Text(Ar.number(entry.value),
                              style: context.typography.button),
                          if (summary.mine == entry.key) ...[
                            const SizedBox(width: Space.u6),
                            Text('(انت)', style: context.typography.meta),
                          ],
                        ],
                      ),
                      SizedBox(height: context.spacing.xs),
                      for (final uid in summary.reactorsFor(entry.key))
                        Padding(
                          padding: const EdgeInsets.only(top: Space.u2),
                          child: InkWell(
                            // اسمي أنا في القايمة بيدوس عليه فيشيل تفاعلي —
                            // ده المكان الطبيعي لإزالة التفاعل بعد ما الدوس
                            // على الشريط بقى بيفتح القايمة.
                            onTap: uid == widget.me.id
                                ? () {
                                    Navigator.of(sheetContext).pop();
                                    unawaited(_react(message, entry.key));
                                  }
                                : null,
                            child: Text(
                              uid == widget.me.id
                                  ? 'انت (دوس تشيل تفاعلك)'
                                  : widget.chat.nameOf(uid),
                              style: context.typography.body,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              SizedBox(height: context.spacing.sm),
            ],
          ),
        ),
      ),
    );
  }

  /// موضع آخر ضغطة على الشات (global). الكبسولة بتطلع من النقطة دي.
  Offset? _pressAt;

  /// شرائح المرفقات فوق مربع الكتابة (فريم ١٠٨) — بتتفتح من زر المرفقات
  /// وبتقفل بعد أي اختيار، مش بوتوم شيت.
  bool _attachChips = false;

  /// المايك مقفول من المتصفح/النظام: بانر فيه الشرح و«فهمت».
  ///
  /// على الويب التوست كان بيقول «محتاج إذن الميكروفون» وبس، ومفيش أي
  /// إعدادات تطبيق يفتحها المتصفح — الطريق الوحيد إن المستخدم يفتح قفل
  /// العنوان ويسمح بالميك بنفسه. البانر بيقول ده بالظبط.
  bool _micBlocked = false;

  /// فتح/قفل شرائح المرفقات، ومعاه مستمع Escape.
  ///
  /// Escape مش بيوصل للكومبوزر لما الفوكس يطلع منه (ودوسة زرار «مرفقات»
  /// بتطلّعه)، فالمستمع على `HardwareKeyboard` — بيشتغل مهما كان الفوكس
  /// فين، وبيتشال أول ما الشرائح تقفل عشان ما يسرقش Escape من أي حاجة
  /// تانية.
  void _setAttachChips(bool open) {
    if (open == _attachChips) return;
    setState(() => _attachChips = open);
    if (open) {
      HardwareKeyboard.instance.addHandler(_handleEscape);
    } else {
      HardwareKeyboard.instance.removeHandler(_handleEscape);
    }
  }

  /// فتح/قفل شرائح المرفقات — الزرار في الكومبوزر واختصار Alt+A.
  void _toggleAttachments() {
    unawaited(_dismissVoiceHint());
    _setAttachChips(!_attachChips);
  }

  /// اختصارات لوحة المفاتيح جوه المحادثة.
  ///
  /// نفس قاعدة شاشة «اختصارات لوحة المفاتيح»: كل سطر هناك شغّال هنا، وكل
  /// سطر هنا مكتوب هناك. Escape مش هنا لأنه متغطّي بالفعل: شرائح المرفقات
  /// ليها مستمع على `HardwareKeyboard`، وعارض الوسائط والتحديد ليهم
  /// مستمعيهم — أي واحد فيهم بياخد المفتاح قبلنا، والباقي بيقفل الشات.
  Map<ShortcutActivator, VoidCallback> _shortcutBindings() =>
      <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyF,
            control: true, shift: true): () => unawaited(_openSearch()),
        const SingleActivator(LogicalKeyboardKey.keyS,
            control: true, alt: true): () => unawaited(_openStickerPicker()),
        const SingleActivator(LogicalKeyboardKey.keyA, alt: true):
            _toggleAttachments,
        const SingleActivator(LogicalKeyboardKey.keyI, alt: true): () {
          if (widget.chat.isGroup) {
            unawaited(_openGroupInfo());
          } else {
            unawaited(_openContactProfile());
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          // لو فيه تحديد رسايل أو شرائح مرفقات مفتوحة، Escape بيقفلها هي
          // الأول (شوف `_handleEscape`) — هنا بنقفل الشات نفسه.
          if (_selectMode || _attachChips) return;
          Navigator.of(context).maybePop();
        },
      };

  /// Escape والشرائح مفتوحة = اقفلها.
  bool _handleEscape(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.escape) return false;
    if (!_attachChips) return false;
    _setAttachChips(false);
    return true;
  }

  /// تلميح «اضغط مع الاستمرار عشان تسجل». كان SnackBar عايم فوق الكومبوزر
  /// وبياكل اللمس عن صف الشرائح. بقى بانر **جوه** الكومبوزر فوق الشرائح،
  /// وبيختفي عند أول تفاعل مع أي كنترول في الكومبوزر.
  /// التلميح مش بيبدأ ظاهر: كان بياخد سطر فوق شريط الكتابة في كل شات
  /// يتفتح. بقى بيظهر لما المستخدم يدوس دوسة سريعة على المايك، وبيروح
  /// لوحده أو بـ«فهمت».
  bool _voiceHint = false;

  /// تلميح «اضغط مع الاستمرار عشان تسجل» بيظهر **مرة واحدة في العمر**،
  /// وبعد «فهمت» ما يرجعش تاني. قبل كده كان بيبدأ `true` في كل مرة
  /// الشات بتتفتح، فكان بيقعد شريط دايم فوق الكومبوزر — وده مش واتساب.
  static const String _voiceHintSeenKey = 'voice_hint_seen_v1';

  /// مؤقت قفل التلميح: التلميح مابيفضلش ماسك مساحة فوق شريط الكتابة
  /// لحد ما المستخدم يدوس «فهمت» — كان بيقصّ آخر رسالة في القايمة.
  Timer? _voiceHintTimer;

  /// مفتاح زر ⋮ في شريط الأكشن — قائمة ⋮ بتتفتح تحته بالظبط.
  final GlobalKey _overflowKey = GlobalKey();

  /// شريط أكشن الرسالة زي واتساب: أيقونات ثابتة فوق الشاشة + كبسولة تفاعل
  /// عايمة فوق الرسالة. مفيش كارت ولا sheet.
  ///
  /// الشريط من اليمين للشمال: تحويل، تحديد، نجمة، حذف، نسخ، رد، و⋮ في
  /// أقصى الشمال. البنود الثقيلة (تعديل/مشاركة/رد خاص/إبلاغ/حذف عندي/
  /// تثبيت) في قائمة ⋮.
  Future<void> _openMessageMenu(ChatMessage message) async {
    final Offset? at = _pressAt;
    _pressAt = null;
    // رسايل النظام (إضافة عضو، خروج، تغيير دور، مكالمة) مالهاش قائمة
    // رسالة، والمتحذوفة كمان — زي واتساب.
    if (message.type == 'system') return;
    if (message.isDeleted) return;
    if (_actionsTooSoon()) return;

    AppHaptics.trigger(AppHaptic.medium);
    _highlightedMessageId.value = message.id;

    final AppMotion motion = context.motion;
    final Size size = MediaQuery.sizeOf(context);
    final Offset anchor = at ?? size.center(Offset.zero);
    // مستطيل الفقاعة نفسها: الكبسولة بتتحسب من حدودها عشان تطلع فوقها أو
    // تحتها، مش من نقطة الضغط اللي بتبقى جوه الفقاعة.
    final Rect? bubbleRect = _bubbleRectOf(message.id);

    final List<MessageContextAction> all = _messageActionsFor(message);
    final List<MessageContextAction> bar = _barActions(all);

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: context.colors.scrim,
      transitionDuration: motion.normal,
      pageBuilder: (BuildContext dialogContext, _, __) => MessageActionsOverlay(
        anchor: anchor,
        bubbleRect: bubbleRect,
        barActions: bar,
        palette: MessageContextOverlayConfig.localPalette,
        onAction: (MessageContextAction action) {
          Navigator.of(dialogContext).pop();
          _runMessageAction(action.id, message);
        },
        onReact: (String emoji) {
          Navigator.of(dialogContext).pop();
          unawaited(_react(message, emoji));
        },
        onOverflow: () =>
            unawaited(_showMessageOverflow(dialogContext, message, all)),
        onMoreEmoji: () => unawaited(_openEmojiPicker(dialogContext, message)),
        overflowKey: _overflowKey,
      ),
    );
    if (mounted && _highlightedMessageId.value == message.id) {
      _highlightedMessageId.value = null;
    }
  }

  /// زر «+» في الكبسولة: منتقي إيموجي كامل، وبعد الاختيار بيتحط التفاعل.
  Future<void> _openEmojiPicker(
    BuildContext dialogContext,
    ChatMessage message,
  ) async {
    final String? emoji = await showReactionEmojiPicker(dialogContext);
    if (emoji == null) return;
    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
    await _react(message, emoji);
  }

  /// كل البنود المتاحة للرسالة دي — نفس المصدر اللي بيحسب نافذة التعديل
  /// ونافذة الحذف، فمفيش قايمة تانية مكتوبة بالإيد.
  List<MessageContextAction> _messageActionsFor(ChatMessage message) {
    final bool mine = message.senderId == widget.me.id;
    final bool hasText =
        message.type == 'text' && message.content.trim().isNotEmpty;
    // «حذف للجميع» على رسالة حد تاني: مشرف جروب بس. في الفردية `isAdmin`
    // بيرجّع true لأي مالك، فالبند كان بيظهر على رسالة الطرف التاني.
    final bool canDeleteOther =
        !mine && widget.chat.isGroup && widget.chat.isAdmin;
    const MessageContextOverlayConfig limits =
        MessageContextOverlayConfig.serverDefaults;
    return MessageContextAction.buildStandardActions(
      // ساعة السيرفر: نفس مصدر قرار السيرفر في النافذة، مش ساعة الجهاز.
      now: widget.repository.now,
      deleteEveryoneUntil: message.deleteEveryoneUntil,
      isMine: mine,
      hasText: hasText,
      isPinned: _pinned.any((m) => m.id == message.id),
      isStarred: _starred.contains(message.id),
      createdAt: message.createdAt,
      editWindowSeconds: limits.editWindowSeconds,
      deleteEveryoneSeconds: limits.deleteEveryoneSeconds,
      isDeleted: message.isDeleted,
      canPin: _canPin,
      canDeleteOther: canDeleteOther,
      canReplyPrivately: !mine && widget.chat.isGroup && !message.isDeleted,
    );
  }

  /// ترتيب الشريط زي لقطة واتساب (RTL: أول عنصر = أقصى اليمين):
  /// تحويل، نجمة، حذف، نسخ، رد، و⋮ في أقصى الشمال.
  ///
  /// «تحديد» مش في الشريط: واتساب بيحطها جوه ⋮ (والباقي اللي مش في الشريط
  /// بيتحسب تلقائيًا في `_showMessageOverflow`).
  List<MessageContextAction> _barActions(List<MessageContextAction> all) {
    MessageContextAction? pick(List<String> ids) {
      for (final String id in ids) {
        for (final MessageContextAction action in all) {
          if (action.id == id) return action;
        }
      }
      return null;
    }

    final List<MessageContextAction?> ordered = <MessageContextAction?>[
      pick(<String>[MessageContextAction.idForward]),
      pick(<String>[
        MessageContextAction.idStar,
        MessageContextAction.idUnstar,
      ]),
      pick(<String>[
        MessageContextAction.idDelete,
        MessageContextAction.idDeleteForMe,
      ]),
      pick(<String>[MessageContextAction.idCopy]),
      pick(<String>[MessageContextAction.idReply]),
    ];
    return ordered.whereType<MessageContextAction>().toList();
  }

  /// مستطيل فقاعة الرسالة على الشاشة (global)، أو null لو الرسالة مش
  /// مبنية دلوقتي (اتمرّرت بره الشاشة أو لسه بتتبني).
  Rect? _bubbleRectOf(String id) {
    final RenderBox? box =
        _bubbleKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// مستطيل زر ⋮ على الشاشة (global). لو مش متاح بنرجع لشمال الشريط.
  Rect _overflowRect() {
    final RenderBox? box =
        _overflowKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      final Size size = MediaQuery.sizeOf(context);
      final double top = MediaQuery.paddingOf(context).top;
      return Rect.fromLTWH(Space.u8, top, MessageActionsOverlay.tapTarget,
          MessageActionsOverlay.tapTarget);
    }
    final Offset pos = box.localToGlobal(Offset.zero);
    // نقطة الارتكاز تحت الزر مش فوقه: القائمة تطلع تحت الشريط مش فوقه.
    return Rect.fromLTWH(pos.dx, pos.dy + box.size.height, box.size.width, 1);
  }

  /// قائمة ⋮: كل بند مكانه مش في الشريط.
  Future<void> _showMessageOverflow(
    BuildContext dialogContext,
    ChatMessage message,
    List<MessageContextAction> all,
  ) async {
    // القائمة بتحتوي **كل** الأفعال، مش اللي مش في الشريط بس: «انسخ النص»
    // كان في الشريط كأيقونة بس، فمين يدوّر عليه في منيو الضغط المطوّل
    // ما يلاقيهوش.
    final List<MessageContextAction> rest = all;
    if (rest.isEmpty) return;

    final Size size = MediaQuery.sizeOf(context);
    final double top = MediaQuery.paddingOf(context).top + 56;
    final String? chosen = await showMenu<String>(
      context: dialogContext,
      position: RelativeRect.fromRect(_overflowRect(), Offset.zero & size),
      items: <PopupMenuEntry<String>>[
        for (final MessageContextAction action in rest)
          PopupMenuItem<String>(
            value: action.id,
            child: Row(
              children: <Widget>[
                Icon(
                  action.icon,
                  size: Sizes.iconMd,
                  color: action.isDestructive ? context.colors.danger : null,
                ),
                const SizedBox(width: Space.u12),
                Text(
                  action.label,
                  style: action.isDestructive
                      ? TextStyle(color: context.colors.danger)
                      : null,
                ),
              ],
            ),
          ),
      ],
    );
    if (chosen == null) return;
    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
    _runMessageAction(chosen, message);
  }

  /// تنفيذ بند من قائمة الرسالة. القائمة بتقفل قبل النداء، فمفيش
  /// context بيتقفل تحت إيدينا.
  void _runMessageAction(String id, ChatMessage message) {
    switch (id) {
      case MessageContextAction.idSelect:
        setState(() {
          _selection.clear();
          _selection.add(message.id);
          _selectMode = true;
        });
      case MessageContextAction.idReply:
        setState(() {
          _replyingTo = message;
          _privateReplyUid = null;
        });
      case MessageContextAction.idInfo:
        unawaited(showMessageInfoSheet(
          context: context,
          message: message,
          repository: widget.repository,
          chat: widget.chat,
          me: widget.me,
          // نفس الحالة المرسومة على الفقاعة بالحرف.
          delivery: deliveryStateOf(
            localStatus: message.localStatus,
            seq: message.seq,
            deliveredCeiling: _ceilings.value.delivered,
            readCeiling: _ceilings.value.read,
          ),
        ));
      case MessageContextAction.idReplyPrivately:
        setState(() {
          _replyingTo = message;
          _privateReplyUid = message.senderId;
        });
      case MessageContextAction.idPin:
      case MessageContextAction.idUnpin:
        unawaited(_togglePin(message));
      case MessageContextAction.idCopy:
        unawaited(_copyMessageText(message));
      case MessageContextAction.idShare:
        unawaited(_shareMessage(message));
      case MessageContextAction.idStar:
      case MessageContextAction.idUnstar:
        _toggleStar(message);
      case MessageContextAction.idReact:
        unawaited(_reactFromMenu(message));
      case MessageContextAction.idQuickReply:
        unawaited(_insertQuickReply());
      case MessageContextAction.idForward:
        _forwardMessage(message);
      case MessageContextAction.idEdit:
        _editMessage(message);
      case MessageContextAction.idDelete:
      case MessageContextAction.idDeleteForMe:
        // الاتنين بيفتحوا نفس الدايلوج: القايمة بتقول نية مبدئية، والقرار
        // النهائي (عندي/للجميع) بيتاخد جوه الدايلوج.
        unawaited(_confirmDelete(message));
      case MessageContextAction.idReport:
        unawaited(_reportMessage(message));
    }
  }

  /// «تفاعل» من قائمة الرسالة: نفس منتقي الإيموجي اللي في الكبسولة.
  Future<void> _reactFromMenu(ChatMessage message) async {
    final String? emoji = await showReactionEmojiPicker(context);
    if (emoji == null || !mounted) return;
    await _react(message, emoji);
  }

  /// «ردود سريعة»: بيحط النص المختار في حقل الكتابة (مش بيبعته)،
  /// والمستخدم يعدّله ويبعت — زي واتساب.
  Future<void> _insertQuickReply() async {
    await QuickRepliesStore.instance.load();
    if (!mounted) return;
    final String? text = await showQuickRepliesSheet(context);
    if (text == null || !mounted) return;
    setState(() {
      _input.text = text;
      _input.selection = TextSelection.collapsed(offset: text.length);
    });
    _composerFocus.requestFocus();
  }

  Future<void> _copyMessageText(ChatMessage message) async {
    await Clipboard.setData(ClipboardData(text: message.content));
    if (mounted) _toast('اتنسخ');
  }

  /// حذف عندي بس: نفس حركة الطوي والتراجع، لكن النداء للسيرفر
  /// `deleteMyMessages` — الرسالة بتتشال من قايمتي أنا، والطرف التاني
  /// بيفضل شايفها. ده اللي بيحصل بعد نافذة «حذف للجميع».
  Future<void> _deleteForMe(ChatMessage message) async {
    setState(() => _collapsing.add(message.id));
    final Duration settle = context.motion.normal;
    await Future<void>.delayed(settle);
    if (!mounted) return;
    setState(() {
      _collapsing.remove(message.id);
      _bySeq.remove(message.seq);
    });
    _pendingDeletes[message.id] = (message: message, forEveryone: false);
    // المهلة بتعيش في الذاكرة بس: لو التطبيق اتقفل في الست ثواني، الطلب
    // كان يضيع والرسالة ترجع في الفتحة الجاية. بنسجّله على القرص فورًا
    // عشان [_settlePendingHides] تكمّله أول ما الشات يتفتح تاني.
    unawaited(_store.addPendingHide(widget.chat.id, <String>[message.id]));
    // مش «اتشالت»: السيرفر لسه ما ردّش. النجاح بيتقال بعد ردّه
    // ([_commitDeleteForMe])، والفشل بيرجّع الرسالة ويقول السبب.
    _toast(
      'بيتشال من عندك…',
      actionLabel: 'تراجع',
      onAction: () {
        if (!mounted) return;
        _deleteTimers.remove(message.id)?.cancel();
        _pendingDeletes.remove(message.id);
        unawaited(
          _store.removePendingHide(widget.chat.id, <String>[message.id]),
        );
        setState(() => _putUnlessNewer(message));
      },
    );
    _deleteTimers.remove(message.id)?.cancel();
    _deleteTimers[message.id] = Timer(const Duration(seconds: 6), () {
      // design-lint: ok (مؤقت أو مهلة، مش حركة)
      _deleteTimers.remove(message.id);
      _pendingDeletes.remove(message.id);
      unawaited(_commitDeleteForMe(message));
    });
  }

  Future<void> _commitDeleteForMe(ChatMessage message) async {
    try {
      final count =
          await widget.repository.deleteMyMessages(<String>[message.id]);
      // صفر = السيرفر ما أضافش صف إخفاء (الرسالة مش موجودة عنده، أو
      // العضوية اتلغت). قبل كده كنا بنعدّ النداء اللي ما رجعش خطأ نجاح،
      // فبنقول «اتشالت» ونسجلها مخفية وهي هترجع بعد إعادة الفتح.
      if (count <= 0) {
        if (!mounted) return;
        // السيرفر رد (بصفر): مفيش فايدة من إعادة المحاولة، فالمعرّف
        // بيتشال من المستني والرسالة بترجع زي ما هي.
        unawaited(
          _store.removePendingHide(widget.chat.id, <String>[message.id]),
        );
        setState(() => _putUnlessNewer(message));
        _toast('الحذف عندي ما تمّش — الرسالة لسه موجودة');
        return;
      }
      _rememberHidden(<String>[message.id]);
      unawaited(
        _store.removePendingHide(widget.chat.id, <String>[message.id]),
      );
      if (mounted) _toast('اتشالت من عندك');
    } catch (e) {
      if (!mounted) return;
      // فشل والشات مفتوح: المستخدم شاف الرسالة رجعت، فما ينفعش تختفي
      // لوحدها في فتحة تانية — المعرّف بيتشال من المستني.
      unawaited(
        _store.removePendingHide(widget.chat.id, <String>[message.id]),
      );
      // الإرجاع أولًا، وبعده رسالة بالسبب الحقيقي: قبل كده الرسالة كانت
      // ترجع بصمت بعد ~٦ ثواني ومعاها «حصل خطأ غير متوقع» — المستخدم
      // يشوف حذفها رجع من غير ما يعرف ليه.
      setState(() => _putUnlessNewer(message));
      _toast(deletionFailureMessage(e, what: 'الحذف عندي'));
    }
  }

  /// الساعة من `Ar` — مصدر واحد للأرقام العربية-الهندية في التطبيق كله.
  String _clock(DateTime at) => Ar.clock12(at);

  String _humanSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '${Ar.number(bytes)} بايت';
    if (bytes < 1024 * 1024) {
      return '${Ar.digits((bytes / 1024).toStringAsFixed(0))} ك.ب';
    }
    return '${Ar.digits((bytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
  }

  /// حجم للرسالة: من غير «.٠» في الآخر («٤٨ م.ب» مش «٤٨.٠ م.ب»).
  String _sizeLabel(int bytes) => _humanSize(bytes).replaceAll('.٠', '');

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
      expiresAt: now.add(const Duration(
          minutes: 55)), // design-lint: ok (مؤقت أو مهلة، مش حركة)
    );
    return url;
  }

  /// مشاركة نص الرسالة (أو اللينك اللي جواها) لتطبيق تاني عبر شيت النظام.
  ///
  /// على الويب `navigator.share` مش موجود في كل المتصفحات (كروم لينكس
  /// مثلًا). زمان الضغطة كانت بتقفل القايمة وتضيع في سكوت: الدالة بترجع
  /// false والشرط كان بيطلع من غير توست، وأي استثناء كان بيتبلع في
  /// `unawaited`. دلوقتي أي طريق غير «المشاركة حصلت» بينسخ النص ويقول
  /// للمستخدم إنه اتنسخ.
  Future<void> _shareMessage(ChatMessage message) async {
    final text = message.content.trim();
    if (text.isEmpty) {
      _toast('الرسالة دي مفيهاش نص يتشارك');
      return;
    }
    bool shared = false;
    try {
      shared = await media_io.shareText(text);
    } catch (_) {
      shared = false;
    }
    if (!mounted || shared) return;
    bool copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      copied = false;
    }
    if (!mounted) return;
    _toast(copied
        ? 'المشاركة مش متاحة هنا — النص اتنسخ'
        : 'مش قادر أشارك — انسخ النص وانشره');
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      _toast('اللينك مش صالح');
      return;
    }
    // الموضع اللي المستخدم واقف فيه. الفتح الخارجي بيقفل الكيبورد وبيسيب
    // الشاشة، والقايمة المقلوبة كانت بتتثبّت على آخر رسالة — يعني ضغطة
    // على مرفق بتضيّع مكان القارئ. بنحفظ الموضع ونرجّعه بعد الفريم.
    final double before = _scroll.hasClients ? _scroll.position.pixels : -1;
    void restore() {
      if (before < 0) return;
      void once() {
        if (!mounted || !_scroll.hasClients) return;
        final ScrollPosition p = _scroll.position;
        if ((p.pixels - before).abs() < 1) return;
        _scroll.jumpTo(before.clamp(p.minScrollExtent, p.maxScrollExtent));
      }

      // مرتين: الفريم اللي بعد الفتح، وكمان بعد ما أنيميشن قفل الكيبورد
      // (~٢٥٠ms) يخلص ويكون غيّر ارتفاع القايمة.
      WidgetsBinding.instance.addPostFrameCallback((_) => once());
      unawaited(Future<void>.delayed(const Duration(milliseconds: 320), once));
    }

    var opened = false;
    // الفتح هنا **متزامن** مع حدث الضغط: الكارت بيجهّز اللينك على نزول
    // الصباع ([_fileBubble]) فالنداء ده بيوصل والمتصفح لسه شايف تفاعل
    // مستخدم — عشان كده تاب جديد مقبول. لو اللينك مش جاهز، الكارت ما
    // بيناديش الدالة دي أصلاً (كانت بتفتح about:blank).
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      // مفيش تطبيق مسجّل للامتداد (PDF من غير قارئ، أو <queries> ناقص على
      // أندرويد ١١+): بنفتحه في تاب جوه التطبيق بدل ما الضغطة تروح هدر.
      try {
        opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      } catch (_) {
        opened = false;
      }
    }
    if (!mounted) return;
    if (!opened) {
      _toast('مفيش تطبيق بيفتح النوع ده على الجهاز');
      return;
    }
    restore();
  }

  /// كارت الاقتباس: عمود أخضر مستقيم بعرض 3.5 بكامل الارتفاع على اليمين،
  /// مقصوص بـ ClipRRect عشان مايلفّش حول الزوايا، والاسم فوق والنص سطر
  /// واحد بيتقصّر بـ «…».
  /// كارت الاقتباس: الرسم في [ChatReplyQuote]، وهنا بس بنحدد اسم صاحب
  /// الرسالة الأصلية ونصها، والقفز للأصل.
  /// اسم ونص الرسالة المردود عليها — مصدر واحد لصندوق الاقتباس ولقياس
  /// عرضه ([_quoteMinWidth])، عشان الاتنين ما يختلفوش أبداً.
  ({String name, String text}) _quoteContent(ChatMessage message) {
    final original = _byId(message.replyTo ?? '');
    // الأصل مش محمّل (رد على رسالة قديمة) — بنستخدم اللمحة اللي اتحفظت
    // مع الرد وقت الإرسال.
    final snapshot =
        original == null ? ReplySnapshot.fromMetadata(message.metadata) : null;
    if (original != null) {
      return (
        name: widget.chat.nameOf(original.senderId),
        text: ReplySnapshot.previewOf(original),
      );
    }
    if (snapshot != null) {
      return (
        name: snapshot.senderName.isEmpty ? 'رسالة' : snapshot.senderName,
        text: snapshot.preview.isEmpty ? 'رسالة' : snapshot.preview,
      );
    }
    return (name: 'رسالة', text: 'رسالة مش موجودة');
  }

  /// أقل عرض لفقاعة النص: عرض صندوق الاقتباس اللي فوقها.
  ///
  /// القياس بيمشي مع حشوات [ChatReplyQuote] بالحرف (6 + شريط 3 + 8 + النص
  /// + 10). لو الحشوة اتغيّرت هناك، الاختبار
  /// `test/wa_meta_pin_test.dart` بيمسك الانحراف: بيفشل لو الوقت مش في
  /// زاوية الفقاعة النهائية.
  double _quoteMinWidth(ChatMessage message) {
    if (message.replyTo == null) return 0;
    final ({String name, String text}) quote = _quoteContent(message);
    final double maxBubble =
        (MediaQuery.sizeOf(context).width * Sizes.messageMaxWidthFraction)
            .clamp(0.0, Layout.bubbleMaxWidthWide);
    // عرض متاح لصندوق الاقتباس جوه الفقاعة: حشوة الفقاعة 4+4 وهامش الذيل 8.
    final double avail = math.max(0, maxBubble - 8 - Sizes.bubbleTailWidth);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextStyle base = DefaultTextStyle.of(context).style;
    double measure(String value, double size, FontWeight weight) {
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: value,
          style: base.copyWith(fontSize: size, fontWeight: weight),
        ),
        textDirection: TextDirection.rtl,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final double width = tp.width;
      tp.dispose();
      return width;
    }

    final double textW = math.max(
      measure(quote.name, ChatTypography.quoteSenderSize, FontWeight.w600),
      measure(quote.text, ChatTypography.quoteBodySize, FontWeight.w400),
    );
    // 6 (بداية) + 3 (شريط) + 8 (فراغ بعد الشريط) + 10 (نهاية).
    return math.min(avail, 27 + textW);
  }

  Widget _replyQuote(ChatMessage message) {
    final mine = message.senderId == widget.me.id;
    final ({String name, String text}) content = _quoteContent(message);
    final String name = content.name;
    final String text = content.text;

    return ChatReplyQuote(
      name: name,
      text: text,
      mine: mine,
      onTap: () {
        final ctx = _bubbleKeys[message.replyTo]?.currentContext;
        if (ctx == null) {
          unawaited(_jumpToSeq(messageId: message.replyTo));
          return;
        }
        Scrollable.ensureVisible(
          ctx,
          duration: context.motion.normal,
          alignment: 0.3,
        );
      },
    );
  }

  Widget _expiredMedia(String label, IconData icon) {
    return Container(
      width: 220,
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.md,
        vertical: context.spacing.md,
      ),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(context.radii.lg),
        border: Border.all(color: context.colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 18, color: context.colors.textSecondary),
          SizedBox(width: context.spacing.sm),
          Flexible(
            child: Text(
              label,
              style: context.typography.meta
                  .copyWith(color: context.colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// «٢٨١ ك.ب بدل ٤.٦ م.ب · وفّرت ٩٤٪» — من الحجمين المحفوظين مع الرسالة.
  ///
  /// السطر بيظهر بس لما التوفير يعدّي ٥٠٪ (انظر [imageSizeNote])، وبخط
  /// رمادي صغير. سطر تحت كل صورة بيبقى زحمة، فالرسالة اللي التوفير فيها
  /// عادي بتبان زي أي صورة.
  /// فيديو محتواه مجرد اسم الملف (يعني مفيش تعليق كتبه المستخدم).
  /// هل الرسالة المرفقة معاها تعليق كتبه المستخدم فعلًا؟
  ///
  /// الفقاعة كانت بتشيل النص بالكامل لأي ميديا، فتعليق الصورة كان بيضيع
  /// من الشات. بنعرض النص لو موجود ومش مجرد اسم الملف الافتراضي.
  bool _hasUserCaption(ChatMessage message) {
    final String text = message.content.trim();
    if (text.isEmpty) return false;
    final String? name = message.attachmentName;
    if (name != null && text == name.trim()) return false;
    // رسايل قديمة كانت بتحفظ مسار المرفق في content نفسه — المسار مش تعليق.
    if (VideoMedia.looksLikeStoragePath(text)) return false;
    // البدائل الافتراضية اللي بيتحطها الإرسال مش تعليق كتبه المستخدم.
    const Set<String> placeholders = <String>{
      'صورة',
      'فيديو',
      'ملف',
      'رسالة صوتية',
      'ملصق',
      'صورة/فيديو',
    };
    if (placeholders.contains(text)) return false;
    return true;
  }

  bool _isVideoNameOnly(ChatMessage message) {
    if (!message.isVideo) return false;
    final String text = message.content.trim();
    if (text.isEmpty) return true;
    final String name = (message.attachmentName ?? '').trim();
    final String lastPath =
        (message.attachmentPath ?? '').split('/').last.trim();
    return text == name || (lastPath.isNotEmpty && text == lastPath);
  }

  /// فقاعة الصورة: الرسم في [ChatImageBubble]، وهنا بس حراس المحتوى
  /// وحالة «مفيش مسار».
  /// الوقت والتكات فوق الصورة نفسها: كبسولة غامقة شفافة بتفضل مقروءة على
  /// أي صورة، واللون بيتحسب من الخلفية الغامقة دي (فاتح) مش من لون الفقاعة.
  Widget _photoMeta(ChatMessage message, {required bool mine}) {
    // وقت الصورة جوه حدودها: الفقاعة بترسم جراديينت غامق في آخر الصورة،
    // والميتا بتقعد فوقه من غير كبسولة. الكبسولة القديمة كانت بتبان كأنها
    // ملصق ملزوق على الصورة ومش جزء منها.
    return _meta(message, mine: mine, overlayOn: context.p.scrim);
  }

  // ---------------------------------------------------------------------
  // ميديا مش متحمّلة (التحميل التلقائي مقفول): مربع «نزّل» بدل ما الفقاعة
  // تفضل فاضية أو تبان كأنها فشلت.
  // ---------------------------------------------------------------------

  /// حالة كل ميديا اتسألنا عنها: مش متحمّلة / بتتنزّل بنسبة / فشلت بسبب.
  final Map<String, _ManualMediaState> _manualMedia =
      <String, _ManualMediaState>{};

  /// نسبة تنزيل الميديا اليدوي لكل رسالة.
  ///
  /// Notifier مش حقل في [_manualMedia]: مصدر النسبة بيبلّغ مع كل chunk،
  /// وكل إبلاغ كان بيعمل setState على الشات كله — يعني القايمة كلها
  /// بتتبني آلاف المرات لفيديو واحد. كده الصندوق الصغير هو اللي بيتبني
  /// (نفس علاج [_uploadProgress] في الرفع).
  final Map<String, ValueNotifier<double>> _downloadProgress =
      <String, ValueNotifier<double>>{};

  /// معرّفات الرسايل المخفية عن صاحب الحساب («حذف عندي») في المحادثة دي.
  ///
  /// بتتحمّل من الكاش أول ما الشات يفتح، وبتزيد مع كل إخفاء بينجح. كل
  /// مسار بيحط رسالة في [_bySeq] بيمر على [_put] اللي بيفلترها، و[_visible]
  /// بتفلتر كمان — لأن الإخفاء على السيرفر بيستثني الصف من القراءة، وأي
  /// مسار تاني (بث، نسخة قديمة، RPC) ممكن يرجّعه.
  final Set<String> _hidden = <String>{};

  /// رسايل فشل «حذف للجميع» عليها. العلامة بتفضل على الصف لحد ما الحذف
  /// ينجح أو المستخدم يدوس عليها تحاول تاني.
  ///
  /// ليه مش توست بس: التوست بيعيش ٦ ثواني، ونصه بيطلب من المستخدم يستنى
  /// الشبكة ترجع — والانتظار ده ممكن ياخد دقايق. بعد ما التوست يختفي كان
  /// مفيش أي أثر إن الحذف فشل، ومفيش زرار يحاول تاني.
  final Set<String> _deleteFailed = <String>{};

  /// آخر `cleared_seq` عرفناه («مسح المحادثة عندي») — أي رسالة تحته ممنوعة
  /// تظهر، سواء جاية من الكاش أو من السيرفر.
  int _clearedSeq = 0;

  /// سقف الرسايل اللي السيرفر بيعرفه (`chats.seq`). الكاش المحلي ممكن يكون
  /// أكبر منه (رسايل اتمسحت على السيرفر) — والفرق ده هو اللي كان بيعرض
  /// ٢٠٠ رسالة في محادثة السيرفر بيقول إن آخرها ١٧.
  int _seqCeiling = 0;

  /// رسايل اتشالت عنها علامة الفشل في الفريم ده (صورة رجعت اترسمت).
  /// بيتجمّعوا في setState واحد بدل setState لكل صورة.
  final Set<String> _mediaRecovered = <String>{};

  /// فيه setState مجمّع متجدول للرسايل اللي فوق؟
  bool _mediaRecoverScheduled = false;

  /// المسارات اللي اتفحصت مرة واحدة (عشان ما نسألش الكاش كل بناء).
  final Set<String> _mediaChecked = <String>{};

  /// بنسأل الكاش مرة واحدة لكل ميديا: موجود؟ لو لأ، والتحميل التلقائي مش
  /// مسموح، بنعرض مربع «نزّل». المصغّرات مش داخلة هنا — بتتنزّل عادي.
  void _ensureMediaGate(ChatMessage message) {
    if (_mediaChecked.contains(message.id)) return;
    final String? path = message.attachmentPath;
    if (path == null || path.isEmpty) return;
    // على الويب مفيش كاش قرص أصلاً: MediaCache بيعتمد على dart:io وده بيرمي
    // في المتصفح، فالاستثناء كان بيطلع لبرّه ويترجم لـ«مش قادر أحمّل الملف»
    // على كل صورة. الفقاعة في المتصفح بترسم من اللينك الموقّع مباشرة.
    if (kIsWeb) return;
    _mediaChecked.add(message.id);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      File? cached;
      try {
        cached = await MediaCache.instance.lookup(path);
      } catch (_) {
        // الكاش نفسه وقع (قرص مقفول/صلاحية): نتعامل كأن الملف مش موجود،
        // مش نرمي في postFrame ونوقّع الشات كله.
        cached = null;
      }
      if (cached != null || !mounted) return;
      // الصوت مالهوش نوع في الإعدادات (صور/فيديو/حالات)، فبيمشي مع
      // «الصور والملصقات» لحد ما يبقى له مفتاح لوحده.
      bool allowed;
      try {
        allowed = await MediaDownloadPreferences.instance
            .permits(message.isVideo ? MediaKind.video : MediaKind.images);
      } catch (_) {
        // سؤال الإعدادات نفسه فشل: ما نمنعش الميديا على المستخدم بسببه.
        allowed = true;
      }
      if (!mounted) return;
      if (!allowed) {
        // مقفول: مربع «نزّل» بالنوع والحجم، مستني دوسة المستخدم.
        setState(() => _manualMedia[message.id] = const _ManualMediaState());
        return;
      }
      // مسموح: بننزّلها من هنا بنفس مسار الدوس اليدوي عشان الفقاعة تعرض
      // نسبة حقيقية وشريط بدل سبينر مالوش آخر. [_downloadManual] بيحط
      // حالة التقدم بنفسه، فمفيش setState مكرر.
      unawaited(_downloadManual(message));
    });
  }

  Future<void> _downloadManual(ChatMessage message) async {
    final String? path = message.attachmentPath;
    if (path == null || path.isEmpty) {
      setState(() => _manualMedia[message.id] = const _ManualMediaState(
            failure: VideoFailureReason.broken,
          ));
      return;
    }
    // محاولة واحدة في الوقت الواحد: دوسة تانية أثناء التنزيل كانت بتبدأ
    // تنزيل تاني فوق الأول.
    if (_manualMedia[message.id]?.progress != null) return;
    _downloadProgress[message.id] = ValueNotifier<double>(0);
    setState(
        () => _manualMedia[message.id] = const _ManualMediaState(progress: 0));
    try {
      final File? file = await MediaCache.instance.getStreamed(
        path,
        onProgress: (double value) {
          // النسبة على الـNotifier بس: مفيش setState هنا، فالقايمة ما
          // بتتبنيش تاني مع كل chunk. الخريطة بتتشال قبل الإحراق، فأي
          // chunk بيوصل بعد النهاية بيلاقي null ومش بيكتب على محرَّر.
          _downloadProgress[message.id]?.value = value.clamp(0.0, 1.0);
        },
      );
      if (!mounted) return;
      setState(() {
        _dropDownloadProgress(message.id);
        if (file == null) {
          _manualMedia[message.id] = const _ManualMediaState(
            failure: VideoFailureReason.offline,
          );
        } else {
          // بقى في الكاش: الفقاعة الحقيقية بترسمه من هنا ورايح.
          _manualMedia.remove(message.id);
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _dropDownloadProgress(message.id);
        _manualMedia[message.id] =
            _ManualMediaState(failure: videoFailureReason(error));
      });
    }
  }

  /// بيشيل نوتيفاير التقدّم من الخريطة **قبل** ما يتحرر.
  void _dropDownloadProgress(String messageId) {
    _downloadProgress.remove(messageId)?.dispose();
  }

  /// للاختبارات: نفس بداية [_downloadManual] من غير شبكة، عشان نقدر نقيس
  /// عدد إعادات البناء مع كل نسبة.
  @visibleForTesting
  void debugStartManualDownload(String messageId) {
    _downloadProgress[messageId] = ValueNotifier<double>(0);
    setState(
        () => _manualMedia[messageId] = const _ManualMediaState(progress: 0));
  }

  /// للاختبارات: نفس جسم `onProgress` بتاع التنزيل بالحرف.
  @visibleForTesting
  void debugPumpDownloadProgress(String messageId, double value) {
    _downloadProgress[messageId]?.value = value.clamp(0.0, 1.0);
  }

  /// للاختبارات: نفس مسار الإيصال بالظرف
  /// ([_applyCeilings] ← setState ← build).
  @visibleForTesting
  void debugApplyReceipt(int seq) => _applyCeilings(delivered: seq, read: seq);

  /// للاختبارات: تسجيل شغّال من غير ميك (شريط التسجيل يظهر).
  @visibleForTesting
  void debugSetRecording(bool value, {int seconds = 0}) {
    setState(() {
      _recording = value;
      _recSeconds.value = seconds;
    });
  }

  /// للاختبارات: نفس جسم مؤقّت التسجيل بالحرف (ثانية واحدة).
  @visibleForTesting
  void debugTickRecSeconds() {
    _recSeconds.value = _recSeconds.value + 1;
  }

  /// المربع اللي بيقوله «لسه ما نزّلناهوش» أو «بيتنزّل» أو «فشل».
  ///
  /// الرسم كله في [ManualMediaBox]؛ هنا بس التصنيف والحجم اللي بنعرفهم من
  /// الرسالة نفسها.
  Widget _manualMediaBox(
    ChatMessage message,
    _ManualMediaState state, {
    required double width,
    double? height,
  }) {
    final ValueNotifier<double>? progress = _downloadProgress[message.id];
    if (progress == null) {
      return _manualMediaBoxWith(message, state, width: width, height: height);
    }
    // النسبة بتتغيّر من غير setState، فالصندوق هو اللي بيتبني معاها.
    return ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (BuildContext _, double value, Widget? __) =>
          _manualMediaBoxWith(
        message,
        _ManualMediaState(progress: value, failure: state.failure),
        width: width,
        height: height,
      ),
    );
  }

  Widget _manualMediaBoxWith(
    ChatMessage message,
    _ManualMediaState state, {
    required double width,
    double? height,
  }) {
    final int size = message.attachmentSize;
    return ManualMediaBox(
      kindLabel: message.isImage
          ? 'صورة'
          : message.isVideo
              ? 'فيديو'
              : message.isVoice
                  ? 'رسالة صوتية'
                  : 'ملف',
      sizeLabel: size > 0 ? ' · ${_humanSize(size)}' : '',
      progress: state.progress,
      failure: state.failure,
      onDownload: () => unawaited(_downloadManual(message)),
      width: width,
      height: height,
    );
  }

  /// شارة «GIF» فوق أي شكل للصورة (فقاعة، خلية ألبوم، مربع تنزيل/فشل).
  ///
  /// قبل كده الشارة كانت بتركب على مسار الصورة المنزّلة بس، فأول ما المستخدم
  /// يشوف الصورة قبل ما تتحمّل (أو التحميل التلقائي مقفول) الشارة كانت
  /// بتختفي. وفي خلية الألبوم الإعداد ده ما كانش بيوصل لشجرة الودجتس أصلاً
  /// (اتقاس: `ChatImageBubble` موجود، `Text('GIF')` صفر)، فالـStack هنا
  /// بيضمن إنها تترسم طول ما الخلية موجودة.
  Widget _withGifBadge(ChatMessage message, Widget child) {
    if (message.metadata?['animated'] != true) return child;
    return Stack(
      children: <Widget>[
        child,
        const PositionedDirectional(
          top: Space.u6,
          end: Space.u6,
          child: _GifBadge(),
        ),
      ],
    );
  }

  /// فقاعة الصورة وهي بتترفع: الملف المحلي بمقاس الصندوق الحقيقي،
  /// وفوقه نسبة الرفع. مفيش سبينر على مربع فاضي.
  Widget _pendingImageBubble(ChatMessage message, {Widget? overlay}) {
    final _PendingImage? pending = _pendingImages[message.id];
    if (pending == null) return const SizedBox.shrink();
    final ({double width, double? height, BoxFit fit}) box =
        chatImageBox(message);
    final double boxHeight = box.height ?? box.width;
    return SizedBox(
      width: box.width,
      height: boxHeight,
      child: ClipRRect(
        borderRadius: BorderRadiusDirectional.circular(Corners.medium),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _pendingImageFile(pending),
            // تعتيم خفيف: النسبة لازم تتقري على أي صورة، فاتحة أو غامقة.
            ColoredBox(color: context.colors.scrim.withValues(alpha: 0.35)),
            Center(
              child: ValueListenableBuilder<double?>(
                valueListenable: pending.progress,
                builder: (BuildContext context, double? value, Widget? _) =>
                    _pendingImageProgress(value),
              ),
            ),
            if (overlay != null)
              PositionedDirectional(
                end: Space.u8,
                bottom: Space.u6,
                child: overlay,
              ),
          ],
        ),
      ),
    );
  }

  /// الملف المحلي نفسه. على الويب البايتات هي اللي متاحة، وعلى الموبايل
  /// المسار — وبنستخدم اللي موجود بدل ما نستنى السيرفر.
  Widget _pendingImageFile(_PendingImage pending) {
    final Uint8List? bytes = pending.bytes;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
    }
    final String? path = pending.path;
    if (path != null && path.isNotEmpty) {
      return Image.file(
        File(path),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (BuildContext _, Object __, StackTrace? ___) =>
            ColoredBox(color: context.colors.card),
      );
    }
    return ColoredBox(color: context.colors.card);
  }

  /// دايرة التقدّم + النسبة. النسبة الحقيقية جاية من نفس `_uploadProgress`
  /// اللي شريط الرفع بيقرا منه، فالاتنين بيقولوا نفس الرقم.
  Widget _pendingImageProgress(double? value) {
    final bool known = value != null && value > 0;
    final int percent = ((value ?? 0) * 100).clamp(0, 100).round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: Space.u32,
          height: Space.u32,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            value: known ? value.clamp(0.0, 1.0) : null,
            color: context.colors.textPrimary,
            backgroundColor: context.colors.textPrimary.withValues(alpha: 0.25),
          ),
        ),
        const SizedBox(height: Space.u6),
        Text(
          known ? '${Ar.number(percent)}٪' : 'بيترفع…',
          style: context.typography.meta.copyWith(
            color: context.colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _imageBubble(ChatMessage message, {Widget? overlay}) {
    // صورة لسه بتترفع: الفقاعة بتعرض الملف المحلي فورًا بدل ما تفضل
    // الشاشة فاضية لحد ما الرفع يخلص.
    if (_pendingImages.containsKey(message.id)) {
      return _pendingImageBubble(message, overlay: overlay);
    }
    if (message.mediaExpired) {
      return _expiredMedia(
        'الصورة دي اتشالت لتوفير المساحة — الرسالة لسه موجودة',
        Icons.image_not_supported_outlined,
      );
    }
    // مقاس الصندوق من الميتاداتا: الفقاعة بتحجز ارتفاعها الحقيقي من أول
    // فريم، فالصورة ما بتزقّش اللي تحتها لما تتحمّل.
    final box = chatImageBox(message);
    final path = message.attachmentPath;
    // التحميل التلقائي مقفول والميديا مش على الجهاز: مربع «نزّل» بدل صورة
    // هتفضل فاضية.
    //
    // البوابة لكل الأنواع — والصور كمان. كانت الصور مستثناة عشان «تنزل
    // لوحدها زي واتساب»، بس الاستثناء ده كان بيتخطى إعداد المستخدم كمان:
    // اللي قافل التحميل التلقائي للصور (توفير باقة) كان التطبيق بينزّل
    // صوره بالعافية، ومكانش شايف زرار «نزّل» خالص. البوابة نفسها بتسأل
    // `MediaDownloadPreferences.permits` — فالإعداد مفتوح = تنزيل فوري
    // من غير مربع، ومقفول = المربع.
    _ensureMediaGate(message);
    final _ManualMediaState? manual = _manualMedia[message.id];
    if (manual != null) {
      return _withGifBadge(
        message,
        _manualMediaBox(message, manual, width: box.width, height: box.height),
      );
    }
    if (path == null) {
      // رسالة صورة من غير مسار: كانت بتترسم أيقونة غامقة على خلفية غامقة
      // فبتبان مربع فاضي — والتك كان بيفضل ✓ عادية كأن الصورة وصلت.
      // دلوقتي بنعلّمها فشل (فالتك بيبقى علامة خطأ) وبنعرض مربع فشل
      // فيه «إعادة المحاولة» بدل مستطيل ميت من غير أي إجراء.
      // سطر تشخيصي: مكانه في نسخة التطوير بس.
      if (kDebugMode) {
        debugPrint('chat image without path: ${message.id}');
      }
      _markMediaFailed(message.id);
      return _withGifBadge(
        message,
        _manualMediaBox(
          message,
          const _ManualMediaState(failure: VideoFailureReason.unknown),
          width: box.width,
          height: box.height ?? box.width,
        ),
      );
    }
    // صورتك انت: الملف موجود على جهازك أصلًا، فمفيش أي سبب تسأل «نزّل»
    // قبل ما تبان.
    final mine = message.senderId == widget.me.id;
    // «GIF» زي واتساب: الصورة المتحركة بتتعرف من الميتاداتا اللي اتكتبت
    // وقت الإرسال (البايتات نفسها gif، والنوع المعلن jpeg).
    final bool animated = message.metadata?['animated'] == true;
    // الشارة بتقعد جنب وقت الرسالة في نفس شريط الميتاداتا (الـoverlay slot
    // في الفقاعة بياخد مقاسه من اللي جواه، فمفيش Stack هنا).
    final Widget? overlayWithBadge = animated
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const _GifBadge(),
              if (overlay != null) overlay,
            ],
          )
        : overlay;
    return ChatImageBubble(
      path: path,
      width: box.width,
      height: box.height,
      fit: box.fit,
      // **البوّابة هي اللي بتقرر، مش الفقاعة.**
      //
      // كان `alwaysLoad: true` هنا، وده كان بيعدّي إعداد «التنزيل التلقائي»
      // بالكامل: صورة جاية في الشات كانت بتتنزّل من الشبكة من غير أي دوس
      // حتى لو المستخدم قافل الصور (أو قافل الشبكة دي). مع `false`
      // `CachedMediaImage` بيقرا الكاش الأول، ولو الصورة مش موجودة
      // و`MediaDownloadPreferences` مش سامحة بيسيب زرار «نزّل» بدل ما
      // يسحب من باقة المستخدم.
      alwaysLoad: false,
      overlay: overlayWithBadge,
      // وضع التحديد بياخد الأولوية: الدوس بيحدد بدل ما يفتح العارض.
      onTap: () =>
          _selecting ? _toggleSelection(message) : unawaited(_showImage(path)),
      onError: (String? reason) => _markMediaFailed(message.id),
      onLoaded: () => _clearMediaFailure(message.id),
    );
  }

  /// الصورة فشلت في التحميل أو الفك: بنعلّمها فشل عشان التك يبقى علامة
  /// خطأ بدل ✓ (الرسالة نفسها متحفوظة، فال✓ كانت بتقول للمستخدم إن كل
  /// حاجة تمام والصورة مش ظاهرة). بنسجّل مرة واحدة لكل رسالة.
  void _markMediaFailed(String messageId) {
    if (_manualMedia[messageId]?.failure != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_manualMedia[messageId]?.failure != null) return;
      setState(() {
        _manualMedia[messageId] = const _ManualMediaState(
          failure: VideoFailureReason.unknown,
        );
      });
    });
  }

  /// الصورة رجعت تترسم (أول فريم): علامة الفشل اللي على التك بقت كذب.
  ///
  /// [_markMediaFailed] بتحط الفشل في [_manualMedia]، ومفيش أي حاجة كانت
  /// بتشيله — فصورة اتحمّلت بعد ما الشبكة رجعت، أو بعد «جرّب تاني»، كانت
  /// بتفضل متعلّمة بأيقونة خطأ حمرا للأبد. بيتنادى من `onFirstFrame` جوه
  /// البناء، فالشغل كله مؤجّل لآخر الفريم ومتجمّع في setState واحد.
  void _clearMediaFailure(String messageId) {
    if (_manualMedia[messageId]?.failure == null) return;
    _mediaRecovered.add(messageId);
    if (_mediaRecoverScheduled) return;
    _mediaRecoverScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mediaRecoverScheduled = false;
      final ids = <String>{..._mediaRecovered};
      _mediaRecovered.clear();
      if (!mounted) return;
      // مفيش حاجة اتغيّرت فعلًا (حد تاني شالها): مفيش setState على الفاضي.
      if (!ids.any((id) => _manualMedia[id]?.failure != null)) return;
      setState(() {
        for (final id in ids) {
          // الحالة اتغيّرت في النص (تنزيل جاري، أو فشل جديد): مش بنلمسها.
          if (_manualMedia[id]?.failure != null) _manualMedia.remove(id);
        }
      });
    });
  }

  /// ملصق: من غير فقاعة زي واتساب، وحجم ثابت.
  ///
  /// الملف بيتنزّل من مساره (مش من لينك محفوظ)، فملصق من باكت مش مثبت
  /// عند المستقبل لسه بيظهر — السياسة على bucket stickers بتسمح لأي
  /// مستخدم مسجل بالقراءة.
  /// ملصق لوحده: مربع بحجمه الطبيعي على حرف الرسالة، والوقت والتك
  /// تحته في سطر صغير — من غير أي فقاعة ولا خلفية.
  Widget _stickerOnlyBubble(ChatMessage message) {
    final bool mine = message.senderId == widget.me.id;
    // الملصق مالوش فقاعة، فالميتا كانت بتترسم **نص عريان على خلفية
    // المحادثة** تحت الملصق. على خلفية فيها نقوش الوقت بيبان باهت ومعلّق
    // في الفراغ. زي واتساب أندرويد: كبسولة صغيرة شفافة على ركن الملصق
    // نفسه، نص فاتح على غامق — بتفضل مقروءة على أي خلفية.
    // النص أبيض ثابت: `_metaStyle` بتختار أعلى تباين مع خلفية الفقاعة،
    // وهنا الخلفية سوداء شفافة معروفة، فاللون بيتحدد هنا مش من الثيم.
    final TextStyle metaStyle = _metaStyle(AppChatColors.of(context),
            mine: mine, onColor: _StickerMetaPill.background)
        .copyWith(color: _StickerMetaPill.textOn);
    final Widget meta = DefaultTextStyle(
      style: metaStyle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('\u2066${_clock(message.createdAt)}\u2069', style: metaStyle),
          if (mine && !message.isDeleted) ...<Widget>[
            const SizedBox(width: 4), // design-lint: ok (مسافة الوقت-التك 4dp)
            _tick(message),
          ],
        ],
      ),
    );
    return Stack(
      // الكبسولة جوه حدود الملصق، فالقطع مش محتاجينه.
      clipBehavior: Clip.none,
      children: <Widget>[
        _stickerBubble(message),
        PositionedDirectional(
          end: _StickerMetaPill.inset,
          bottom: _StickerMetaPill.inset,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _StickerMetaPill.background,
              borderRadius: BorderRadius.circular(_StickerMetaPill.radius),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _StickerMetaPill.padH,
                vertical: _StickerMetaPill.padV,
              ),
              child: meta,
            ),
          ),
        ),
      ],
    );
  }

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
    final boxWidth = width != null && width > 0
        ? width.clamp(96.0, Sizes.stickerDisplaySide)
        : Sizes.stickerDisplaySide;
    final boxHeight = height != null && height > 0
        ? height.clamp(96.0, Sizes.stickerDisplaySide)
        : Sizes.stickerDisplaySide;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.spacing.xs),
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
                  // أصل مش موجود أو مش بيتفك: بديل ظاهر بدل مربع فاضي.
                  // المربع الفاضي كان بيبان «طابع وقت بس» — المستخدم مش
                  // شايف ملصق ولا فاهم ليه.
                  errorBuilder: (_, __, ___) => _expiredMedia(
                      'ملصق مش متاح', Icons.emoji_emotions_outlined),
                )
              : CachedMediaImage(
                  path: path,
                  bucket: MediaCache.stickerBucket,
                  width: boxWidth,
                  height: boxHeight,
                  fit: BoxFit.contain,
                  placeholder: const SizedBox(
                    height: Sizes.stickerDisplaySide,
                    width: Sizes.stickerDisplaySide,
                    child: Center(
                      child: SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  errorWidget: _expiredMedia(
                      'ملصق مش متاح', Icons.emoji_emotions_outlined),
                ),
        ),
      ),
    );
  }

  /// عارض الصور: كل صور المحادثة في تمرير واحد، مع عدّاد واسم المرسل
  /// وحفظ/مشاركة.
  Future<void> _showImage(String path) async {
    final images = _visible()
        .where((m) => m.isImage && (m.attachmentPath ?? '').isNotEmpty)
        .toList();
    final items = <MediaViewerItem>[
      for (final m in images)
        MediaViewerItem(
          path: m.attachmentPath!,
          // المصغّرة بتتعرض فورًا بدل ما نستنى الملف الكامل (~٩ ثواني
          // لصورة ٢.٦ ميجا). المسار موجود في الرسالة أصلًا — مفيش تحميل.
          thumbPath: m.thumbnailPath,
          senderName: m.senderId == widget.me.id
              ? 'انت'
              : widget.chat.nameOf(m.senderId),
          width: (m.metadata?['width'] as num?)?.toDouble(),
          height: (m.metadata?['height'] as num?)?.toDouble(),
          // مرجع الرسالة: العارض بيحتاجه لأي فعل على الرسالة نفسها.
          message: m,
        ),
    ];
    if (items.isEmpty) return;
    final index =
        items.indexWhere((i) => i.path == path).clamp(0, items.length - 1);
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        // الحاجز شفاف والعارض هو اللي بيرسم الكانفس الغامق: كده لما
        // الصورة تتسحب لتحت الكانفس يبهت ويبان الشات اللي ورا (صف ٣١).
        barrierColor: Colors.transparent,
        pageBuilder: (_, __, ___) => MediaViewer(
          items: items,
          initialIndex: index < 0 ? 0 : index,
          resolveUrl: kIsWeb ? MediaService.instance.signedUrl : null,
          // عنوان سطرين زي واتساب: اسم المرسل (في items) واسم المحادثة.
          chatTitle: widget.chat.titleFor(widget.me.id),
          // النجمة حالة في الشات، فالعارض بيقراها من هنا وبيبلّغ بالتغيير
          // عبر onStar.
          isStarred: (ChatMessage m) => _starred.contains(m.id),
          onStar: (ChatMessage m) async {
            await _toggleStar(m);
            return true;
          },
          onEdit: (ChatMessage m) async {
            await _editMessage(m);
            return true;
          },
          onViewInChat: (ChatMessage m) async {
            unawaited(_jumpToSeq(seq: m.seq, messageId: m.id));
            return true;
          },
          onForward: (ChatMessage m) async {
            // نفس مسار تحويل الفقاعة بالظبط: نفس قائمة اختيار المحادثة
            // ونفس علامة isForwarded. مفيش مسار تاني للتحويل.
            await _forwardMessage(m);
            return true;
          },
          onDelete: (ChatMessage m) async {
            await _confirmDelete(m);
            return true;
          },
          onReact: (ChatMessage m, String emoji) async {
            await _react(m, emoji);
            return true;
          },
          onReply: (ChatMessage m) {
            if (!mounted) return;
            setState(() {
              _replyingTo = m;
              _privateReplyUid = null;
            });
          },
        ),
      ),
    );
  }

  /// فقاعة الملف: بطاقة المستند في [ChatDocumentCard]، وهنا فتح اللينك بس.
  /// فقاعة ملف لسه بيترفع: نفس بطاقة المستند الحقيقية (الاسم، الحجم،
  /// الصيغة) وعليها حلقة نسبة الرفع.
  ///
  /// قبل كده الملف ما كانش بيبان خالص لحد ما الرفع يخلص — المستخدم
  /// بيدوس إرسال ويبص على شات فاضي، فبيحس إن حاجة واقفة. واتساب بيحط
  /// الفقاعة فورًا وبيحرّك النسبة جوّاها.
  Widget _pendingFileBubble(ChatMessage message) {
    final _PendingImage? pending = _pendingImages[message.id];
    final PickedMedia? media = pending?.media;
    return Stack(
      children: <Widget>[
        ChatDocumentCard(
          name: message.attachmentName ?? (media?.name ?? 'ملف'),
          mime: message.attachmentMime ?? media?.mime,
          sizeLabel: _humanSize(message.attachmentSize ?? media?.size ?? 0),
          mine: true,
          onTap: () {},
        ),
        // ✕ إلغاء: على حرف البطاقة فوق، بعيد عن الاسم والحجم.
        if (pending != null)
          PositionedDirectional(
            top: Space.u4,
            end: Space.u4,
            child: Material(
              color: context.colors.scrim.withValues(alpha: 0.55),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _cancelUpload(message.clientMsgId ?? ''),
                child: Padding(
                  padding: const EdgeInsets.all(Space.u4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16, // design-lint: ok (زرار إلغاء صغير جوه الفقاعة)
                    color: context.colors.onMedia,
                  ),
                ),
              ),
            ),
          ),
        // حلقة صغيرة **على أيقونة النوع** جوه مساحة المعاينة.
        //
        // البطاقة نفسها ما بتتلمسش: الاسم والحجم والصيغة بيقروا من أول
        // لحظة زي واتساب. قبل كده كانت طبقة رمادية + حلقة كبيرة في نص
        // البطاقة بتدفن الاسم، والفقاعة كانت بتبان مكسورة.
        if (pending != null)
          PositionedDirectional(
            top: DocCardMetrics.iconCenterY - _pendingRingSize / 2,
            start: 0,
            end: 0,
            child: Center(
              child: ValueListenableBuilder<double>(
                valueListenable: pending.progress,
                builder: (BuildContext context, double value, Widget? _) {
                  final bool known = value > 0;
                  final int percent = (value * 100).clamp(0, 100).round();
                  return SizedBox(
                    width: _pendingRingSize,
                    height: _pendingRingSize,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        CircularProgressIndicator(
                          strokeWidth: 2.5,
                          value: known ? value.clamp(0.0, 1.0) : null,
                          color: context.colors.primary,
                          backgroundColor:
                              context.colors.primary.withValues(alpha: 0.18),
                        ),
                        if (known)
                          Text(
                            Ar.number(percent),
                            style: context.typography.meta.copyWith(
                              fontSize:
                                  9, // design-lint: ok (رقم جوه حلقة صغيرة)
                              height: 1,
                              color: context.colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  /// قطر حلقة الرفع اللي بتقعد على أيقونة الملف.
  static const double _pendingRingSize = 28;

  Widget _fileBubble(ChatMessage message, {Widget? meta, bool flush = false}) {
    if (message.mediaExpired) {
      return _expiredMedia(
        'الملف ده اتشال لتوفير المساحة',
        Icons.insert_drive_file_outlined,
      );
    }
    return Listener(
      // بنجهّز لينك الملف على **نزول الصباع** مش على الضغط: التجهيز نداء
      // شبكة، والفتح لازم يحصل جوه حدث الضغط نفسه — أي `await` قبل الفتح
      // بيخلي المتصفح يفتح تاب `about:blank` فاضي ويمنع التنقّل (ده كان
      // عطل المستندات/PDF على الويب). النزول بيسبق الرفع بعشرات
      // الميلي-ثانية، والنداء عادةً بيرجع في نفس النافذة.
      onPointerDown: (_) => unawaited(_urlFor(message)),
      child: ChatDocumentCard(
        meta: meta,
        flush: flush,
        path: message.attachmentPath,
        mime: message.attachmentMime,
        name: message.attachmentName ?? 'ملف',
        sizeLabel: _humanSize(message.attachmentSize),
        mine: message.senderId == widget.me.id,
        onTap: () {
          if (_selecting) {
            _toggleSelection(message);
            return;
          }
          final cached = _signedUrls[message.id]?.url;
          if (cached == null) {
            // لسه بيجهّز: مفيش تاب فاضي ومفيش سكوت — بنكمّل التجهيز
            // وبنقول للمستخدم يدوس تاني.
            unawaited(_urlFor(message));
            _toast('بنجهّز الملف — دوس عليه تاني كمان لحظة');
            return;
          }
          // متزامن مع الضغط: تاب جديد شغال على الويب.
          unawaited(_openUrl(cached));
        },
      ),
    );
  }

  Widget _replyBar({ChatMessage? target}) {
    target ??= _replyingTo;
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
    // كارت الرد فوق صندوق الكتابة، زي واتساب: خلفية + شريط لون جانبي +
    // اسم المرسل + نص الرسالة + ✕ واضح. قبل كده كان سطر عريان من غير
    // كارت، والـ✕ أيقونة رمادية صغيرة مالهاش وجود بصري.
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u8,
        Space.u8,
        Space.u8,
        Space.u0,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: c.inputFieldBg,
          borderRadius: BorderRadiusDirectional.circular(Corners.small),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u8,
          Space.u8,
          Space.u4,
          Space.u8,
        ),
        child: Row(
          children: [
            // الشريط الجانبي: لون الاقتباس الصادر (أخضر واتساب).
            Container(
              width: Space.u3,
              height: Space.u32,
              decoration: BoxDecoration(
                color: c.quoteOutBar,
                borderRadius: BorderRadiusDirectional.circular(Corners.small),
              ),
            ),
            const SizedBox(width: Space.u8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.chat.nameOf(target.senderId),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12, // design-lint: ok (عنصر صغير جوه المكوّن)
                      fontWeight: FontWeight.w700,
                      color: c.quoteOutBar,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13, // design-lint: ok (عنصر صغير جوه المكوّن)
                      color: c.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
            // ✕ واضح: دايرة صغيرة قابلة للمس 32dp.
            InkResponse(
              onTap: () => setState(() => _replyingTo = null),
              radius: 20,
              child: Tooltip(
                message: 'إلغاء الرد',
                child: Padding(
                  padding: const EdgeInsets.all(Space.u6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 18, // design-lint: ok (أيقونة الإلغاء في كارت الرد)
                    color: c.secondaryText,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// المنتقي مفتوح دلوقتي، ولسه مستنيين ردّه (الويب).
  Completer<void>? _webPickerReturn;

  /// بنستنى المنتقي مع حاجز أمان.
  ///
  /// على الويب المنتقي مدخل ملف في المتصفح: لو المستخدم قفله من غير اختيار،
  /// مفيش حدث `change` بيوصل والـFuture بيفضل معلّق. الحل: أول ما الصفحة
  /// ترجع للفوكس (`resumed`) والـfuture لسه معلّق، بنعتبر العملية خلصت —
  /// مع مهلة قصيرة (٣٠٠ مللي) عشان الاختيار اللي بيوصل بعد الفوكس بلحظة
  /// ما يضيعش. وعلى أندرويد/غيره المنتقي بيرجع `null` عادي، فمفيش حارس
  /// زيادة — بس مهلة ٣٠ ثانية كشبكة أمان.
  Future<T?> _awaitPicker<T>(Future<T?> future) async {
    final Future<T?> guarded;
    if (kIsWeb) {
      final Completer<void> returned = Completer<void>();
      _webPickerReturn = returned;
      guarded = Future.any<T?>(<Future<T?>>[
        future,
        returned.future.then<T?>(
          (_) => Future<T?>.delayed(
            const Duration(milliseconds: 300),
            () => null,
          ),
        ),
      ]);
    } else {
      guarded = future;
    }
    // حاجز الأمان بمؤقّت بنقفله بنفسنا بدل `Future.timeout`.
    //
    // `timeout(onTimeout: () => null)` كان بيرمي TypeError وقت التشغيل:
    // الـ`timeout` بتاخد نوعها من نوع الـFuture اللي بتنادى عليه، والـFuture
    // اللي راجع من المنتقي المتعدد `Future<List<PickedMedia>>` (مش
    // nullable)، فكانت مستنية `() => FutureOr<List<PickedMedia>>` —
    // و`() => null` مش كده. النتيجة إن كل نداء للمنتقي المتعدد كان بيفشل
    // فورًا ورسالة «مش قادر أفتح المعرض» تظهر على كل منصة.
    final Completer<T?> done = Completer<T?>();
    final Timer guard = Timer(kPickerTimeout, () {
      if (!done.isCompleted) done.complete(null);
    });
    guarded.then<void>(
      (T? value) {
        if (!done.isCompleted) done.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        if (!done.isCompleted) done.completeError(error, stack);
      },
    );
    try {
      return await done.future;
    } finally {
      guard.cancel();
      _webPickerReturn = null;
    }
  }

  Future<void> _pickAndSend({required bool image}) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    // إذن الصور بيتشرح ويتطلب لحظة الإرسال، ومش بيظهر أصلاً على أندرويد 13+
    // لأن منتقي الصور بتاع النظام مش محتاج إذن.
    //
    // **الرفض مش بيقفل الخاصية**: منتقي النظام (ACTION_GET_CONTENT) بيفتح
    // من غير إذن تخزين على أندرويد 7–12 كمان، فقبل كده كان المستخدم اللي
    // رفض الإذن مش قادر يبعت صورة خالص رغم إنها شغالة.
    if (image) {
      await askForPermission(context, AppPermission.photos,
          service: widget.permissionService);
      if (!mounted) return;
    }
    if (_picking) return;
    _picking = true;
    final List<PickedMedia> picked;
    try {
      if (image) {
        final one = await _awaitPicker<PickedMedia>(
          MediaService.instance.pickImage(),
        );
        picked = one == null ? const <PickedMedia>[] : <PickedMedia>[one];
      } else {
        // مدير الملفات بقى بيسمح باختيار متعدد: نفس المسار، وكل ملف
        // بياخد معاينته وتعليقه قبل الإرسال.
        picked = await _awaitPicker<List<PickedMedia>>(
              MediaService.instance.pickFiles(),
            ) ??
            const <PickedMedia>[];
      }
    } on ImageFormatUnsupported catch (e) {
      _toast(e.message);
      return;
    } on UnsupportedMediaType {
      _toast('النوع ده مش مدعوم. المسموح: صور، PDF، Word، Excel، نص، وصوت.');
      return;
    } catch (_) {
      _toast(image ? 'مش قادر أفتح المعرض' : 'مش قادر أفتح الملفات');
      return;
    } finally {
      _picking = false;
    }
    if (picked.isEmpty || !mounted) return;
    await _sendPickedBatch(picked);
  }

  /// مسار الصورة الواحد: من المعرض أو من الكاميرا.
  ///
  /// الضغط صامت: الصورة بتتصغّر وتتحول WebP قبل الرفع من غير أي خطوة
  /// زيادة على المستخدم، والتوفير بيظهر في الفقاعة. اللي عايز الأصل
  /// بيفتح المفتاح من الإعدادات مرة واحدة.
  Future<void> _sendPickedImage(PickedMedia picked) async {
    final PickedMedia? compressed = await _compressImageForSend(picked);
    if (compressed == null || !mounted) return;
    final PickedMedia media = compressed;
    await _previewMedia(
      media,
      // المعاينة بتقفل فورًا؛ النسبة بقت بتتعرض على شريط الرفع وجوه
      // فقاعة الصورة في المحادثة، فمفيش notifier بيتكتب عليه بعد القفل.
      onSend: (String caption, ValueNotifier<double> _) =>
          _sendMedia(media, caption: caption),
    );
  }

  /// التقاط صورة من الكاميرا: على الويب معاينة حية بـgetUserMedia، وعلى
  /// الموبايل كاميرا النظام. النتيجة بتمشي في نفس مسار صورة المعرض.
  Future<void> _capturePhoto() async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    if (_sendingMedia) {
      _toast('في حاجة بتتبعت دلوقتي — استنى تخلص');
      return;
    }
    if (!kIsWeb) {
      // نفس مسار الفيديو: شرح وطلب الإذن قبل فتح الكاميرا، مرة واحدة.
      final outcome = await askForPermission(context, AppPermission.camera,
          service: widget.permissionService);
      if (!mounted) return;
      if (outcome != PermissionOutcome.granted) return;
    }
    PickedMedia? media;
    try {
      media = await captureFromCamera(context, video: false);
    } catch (_) {
      _toast('مش قادر أفتح الكاميرا');
      return;
    }
    if (media == null || !mounted) return;
    await _sendPickedImage(media);
  }

  /// «الكاميرا»: صورة ولا فيديو؟
  ///
  /// واتساب بيسأل نفس السؤال. الشرائح مكانها محدود، فبدل شريحتين كاميرا
  /// شريحة واحدة بتفتح الاختيار ده.
  Future<void> _showCameraChooser() async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    final String? choice = await showAppSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('صورة'),
              onTap: () => Navigator.of(sheetContext).pop('photo'),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('فيديو'),
              onTap: () => Navigator.of(sheetContext).pop('video'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'photo') {
      await _capturePhoto();
      return;
    }
    await _recordVideoInApp();
  }

  /// «فيديو» من الكاميرا: كاميرا **جوه التطبيق** (حزمة camera) بمؤقت وحد
  /// ٦٠ ثانية وقفل تسجيل، ولو الجهاز/المنصة مش مدعومة بنرجع لكاميرا النظام
  /// زي الأول — مفيش جهاز يبقى عنده زرار ميّت.
  Future<void> _recordVideoInApp() async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    if (_sendingMedia) return;
    // الإذنين قبل ما الكاميرا تفتح: كاميرا للصورة وميك للصوت في الفيديو.
    if (!kIsWeb) {
      final camera = await askForPermission(context, AppPermission.camera,
          service: widget.permissionService);
      if (!mounted) return;
      if (camera != PermissionOutcome.granted) return;
      await askForPermission(context, AppPermission.microphone,
          service: widget.permissionService);
      if (!mounted) return;
    }
    // النوع مستنتج: الشات مش محتاج يعرف حزمة الكاميرا، الحزمة محصورة
    // في شاشة التسجيل.
    final cameras = await availableRecordingCameras();
    if (!mounted) return;
    if (cameras.isEmpty) {
      // ويب أو جهاز من غير حزمة الكاميرا: المسار القديم (كاميرا النظام).
      await _pickAndSendVideo(camera: true);
      return;
    }
    final RecordedVideo? recorded = await recordVideo(context);
    if (recorded == null || !mounted) return;
    final int size;
    try {
      size = await recorded.file.length();
    } catch (_) {
      _toast('مش قادر أقرا الفيديو — جرّب تاني');
      return;
    }
    final String stamp = DateTime.now().millisecondsSinceEpoch.toString();
    final PickedMedia media = PickedMedia(
      file: recorded.file,
      name: 'فيديو_$stamp.mp4',
      mime: 'video/mp4',
      size: size,
      isVideo: true,
    );
    // نفس مسار فيديو المعرض: مصغّرة + مدة + ضغط اختياري.
    await _sendVideo(
      media,
      original: recorded.file,
      duration: recorded.duration,
      caption: '',
    );
  }

  /// اختيار فيديو من المعرض أو تصويره، ومساره كله: مصغرة، رفع، إرسال.
  ///
  /// حد الـ١٥٠ ميجا بيتقال **قبل** أي رفع (في القائمة وفي أول ما يتختار
  /// الملف). الفيديو اللي أكبر من كده مش بيتحول لرسالة فاشلة: بيتبعت
  /// كمرفق عادي، بيتعلّم `playable: false`، فبيتعرض كملف من غير مشغل.
  Future<void> _pickAndSendVideo({required bool camera}) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    if (_sendingMedia) return;

    // التصوير بيمشي على كاميرا النظام. المعرض بيتشرح له الإذن، لكن رفضه
    // مش بيمنع الفتح: منتقي النظام بيفتح من غير إذن تخزين.
    if (!camera) {
      await askForPermission(context, AppPermission.photos,
          service: widget.permissionService);
      if (!mounted) return;
    } else if (!kIsWeb) {
      // إذن الكاميرا بيتطلب هنا مرة واحدة بحوار شرح، قبل ما المنتقي
      // يتفتح. المنتقي نفسه مبقى ما بيطلبش إذن ولا بيرمي استثناء، عشان
      // مايبقاش فيه حوارين ورا بعض.
      final outcome = await askForPermission(context, AppPermission.camera,
          service: widget.permissionService);
      if (!mounted) return;
      if (outcome != PermissionOutcome.granted) return;
    }

    PickedMedia? media;
    try {
      // على الويب التصوير بقى getUserMedia (معاينة حية + تسجيل)، وعلى
      // الموبايل بيمشي على كاميرا النظام من نفس الدالة.
      media = kIsWeb && camera
          ? await captureFromCamera(context, video: true)
          : await MediaService.instance.pickVideo(camera: camera);
    } on CameraPermissionDenied {
      // شبكة أمان بس: الإذن بقى بيتطلب قبل المنتقي، فالمسار ده نادر.
      // مفيش حوار تاني هنا — كان بيخلي المستخدم يشوف طلبين ورا بعض.
      // قبل كده كان بيرجع null والزرار بيبان ميّت من غير أي رسالة.
      final blocked =
          await PermissionService.instance.status(AppPermission.camera) ==
              PermissionState.permanentlyDenied;
      _toast(
        'محتاج إذن الكاميرا عشان تصوّر',
        actionLabel: blocked ? 'الإعدادات' : null,
        onAction:
            blocked ? () => PermissionService.instance.openSettings() : null,
      );
      return;
    } on UnsupportedMediaType {
      _toast(
          'صيغة الفيديو دي مش مدعومة. المسموح: mp4 وmov.'); // numerals-lint: ok (امتدادات ملفات)
      return;
    } catch (_) {
      _toast('مش قادر أفتح الفيديو');
      return;
    }
    if (media == null || !mounted) return;
    await _sendPickedVideo(media);
  }

  /// «المعرض»: صور وفيديو في منتقي واحد، زي واتساب.
  ///
  /// المنتقي بيرجّع النوع بنفسه، فالفيديو بيمشي على مسار الفيديو (مصغرة،
  /// مدة، مشغل) والصورة على مسار الصورة (ضغط، معاينة، تعليق). قبل كده
  /// كان فيه شيت فيه بند «فيديو من المعرض» محدش بيوصله، والشرائح نفسها
  /// مفيهاش غير صور.
  Future<void> _pickAndSendGallery() async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    if (_sendingMedia) return;
    // نفس إذن الصور: من غير شرح هنا — منتقي النظام بيفتح من غير إذن
    // تخزين على أندرويد ٧–١٢، والرفض مش بيقفل المنتقي.
    await askForPermission(context, AppPermission.photos,
        service: widget.permissionService);
    if (!mounted) return;
    if (_picking) return;
    _picking = true;
    List<PickedMedia> picked = const <PickedMedia>[];
    try {
      // اختيار متعدد: المستخدم بيعلّم على اللي عايزه في المعرض مرة واحدة.
      picked = await _awaitPicker<List<PickedMedia>>(
            MediaService.instance.pickGalleryMediaMulti(),
          ) ??
          const <PickedMedia>[];
    } on ImageFormatUnsupported catch (e) {
      _toast(e.message);
      return;
    } on UnsupportedMediaType {
      _toast(
          'النوع ده مش مدعوم. المسموح: صور، فيديو، PDF، Word، Excel، نص، وصوت.');
      return;
    } on MediaTooLarge {
      _toast('الملف أكبر من الحد — مش هينفع يتبعت. اختار ملف أصغر.');
      return;
    } catch (_) {
      _toast('مش قادر أفتح المعرض');
      return;
    } finally {
      _picking = false;
    }
    if (picked.isEmpty || !mounted) return;
    await _sendPickedBatch(picked);
  }

  /// مجموعة اتاختارت مرة واحدة (معرض أو ملفات) — الإرسال بيتنفّذ على كل
  /// عنصر، مش على أول واحد.
  ///
  /// عنصر واحد بيمشي على مساره القديم بالحرف (معاينة + تعليق + ضغط).
  /// أكتر من عنصر بيفتح معاينة واحدة فيها كل العناصر وتعليق واحد بيتحط
  /// على كل رسالة — نفس اللي واتساب بيعمله لما تعلّم على كذا صورة.
  Future<void> _sendPickedBatch(List<PickedMedia> items) async {
    if (items.isEmpty) return;
    if (items.length == 1) {
      final PickedMedia one = items.single;
      if (one.isImage) {
        await _sendPickedImage(one);
        return;
      }
      if (one.isVideo || VideoMedia.isVideoMime(one.mime)) {
        await _sendPickedVideo(one);
        return;
      }
      await _previewAndSendDocument(one);
      return;
    }

    // الضغط قبل المعاينة: اللي المستخدم بيشوفه هو اللي هيتبعت فعلًا.
    final List<PickedMedia> prepared = <PickedMedia>[];
    for (final PickedMedia item in items) {
      if (!mounted) return;
      if (item.isImage) {
        final PickedMedia? compressed = await _compressImageForSend(item);
        prepared.add(compressed ?? item);
      } else {
        prepared.add(item);
      }
    }
    if (prepared.isEmpty || !mounted) return;
    final int totalBytes =
        prepared.fold<int>(0, (int sum, PickedMedia m) => sum + m.size);
    await Navigator.of(context).push<String>(
      AppPageRoute<String>(
        builder: (_) => MediaPreviewScreen(
          preview: _batchPreview(prepared),
          name: '${Ar.number(prepared.length)} عناصر',
          size: totalBytes,
          // المعاينة بتقفل فورًا؛ كل ملف في الدفعة بيبعت بنسبته في شريط
          // الرفع جوه المحادثة.
          onSend: (String caption, ValueNotifier<double> _) async {
            {
              final String text = caption.trim();
              final String? itemCaption = text.isEmpty ? null : text;
              // الفيديو بيفضل بالتسلسل (الضغط والمصغرة تقيلة)، لكن الصور
              // والملفات بتترفع مع بعض ٣ في المرة. الرفع المتسلسل القديم
              // كان بيخلي ٥ ملفات تاخد مجموع أوقاتهم.
              final List<PickedMedia> plain = <PickedMedia>[];
              for (var i = 0; i < prepared.length; i++) {
                if (!mounted) return;
                final PickedMedia media = prepared[i];
                if (media.isVideo || VideoMedia.isVideoMime(media.mime)) {
                  // في دفعة مفيش شيت اختيار لكل فيديو: القرار الافتراضي
                  // (المضغوط لو أصغر) زي ما المستخدم كان هيختار.
                  final _VideoSendChoice? choice =
                      await _chooseVideoSend(media, ask: false);
                  if (choice == null) continue;
                  await _sendVideo(
                    choice.media,
                    original: media.localFile,
                    compressed: choice.compressed,
                    duration: choice.duration,
                    caption: itemCaption,
                  );
                } else {
                  plain.add(media);
                }
              }
              const int parallel = 3;
              for (var i = 0; i < plain.length; i += parallel) {
                if (!mounted) return;
                final int end =
                    i + parallel > plain.length ? plain.length : i + parallel;
                await Future.wait(<Future<void>>[
                  for (final PickedMedia media in plain.sublist(i, end))
                    _sendMedia(media, caption: itemCaption),
                ]);
              }
            }
          },
        ),
      ),
    );
  }

  /// شبكة مصغّرات لمعاينة الدفعة: المستخدم بيشوف كل اللي هيتبعت في نظرة.
  Widget _batchPreview(List<PickedMedia> items) {
    return GridView.count(
      crossAxisCount: items.length <= 4 ? 2 : 3,
      mainAxisSpacing: Space.u6,
      crossAxisSpacing: Space.u6,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: <Widget>[
        for (final PickedMedia item in items)
          ClipRRect(
            borderRadius: BorderRadius.circular(Corners.medium),
            child: item.isImage
                ? previewForImage(
                    bytes: item.bytes,
                    path: item.localFile?.path,
                  )
                : item.isVideo || VideoMedia.isVideoMime(item.mime)
                    ? VideoPreviewFrame(
                        path: item.localFile?.path,
                        bytes: item.bytes,
                        mime: item.mime,
                      )
                    : previewFallback(isVideo: false),
          ),
      ],
    );
  }

  /// مستند من نفس المنتقي (PDF/Word/…): معاينة وتعليق وبعدين رفع.
  Future<void> _previewAndSendDocument(PickedMedia picked) async {
    await _previewMedia(
      picked,
      onSend: (String caption, ValueNotifier<double> _) =>
          _sendMedia(picked, caption: caption),
    );
  }

  /// الفيديو بعد ما اتختار (من المعرض أو من الكاميرا): معاينة وتعليق،
  /// اختيار الضغط، وبعدها الإرسال.
  Future<void> _sendPickedVideo(PickedMedia media) async {
    // معاينة قبل الإرسال. الفيديو لسه مااتضغطش هنا، فالمعاينة بتعرض
    // المصغّرة/أيقونة الفيديو — الضغط بيحصل بعد ما المستخدم يوافق.
    final caption = await _previewMedia(media, isVideo: true);
    if (caption == null || !mounted) return;

    // فيديو موبايل دقيقة واحدة بيبقى ٨٠–١٥٠ ميجا. الشيت بيوري الحجم
    // الحقيقي قبل وبعد الضغط، والمستخدم بيختار يبعت المضغوط (الافتراضي)
    // أو الأصلي — والضغط نفسه في الخلفية، مش قافل الإرسال.
    final original = media.localFile;
    final choice = await _chooseVideoSend(media);
    if (choice == null) return;
    if (!mounted) {
      await VideoService.instance.discard(choice.compressed);
      return;
    }
    await _sendVideo(
      choice.media,
      original: original,
      compressed: choice.compressed,
      duration: choice.duration,
      caption: caption,
    );
  }

  /// كل ملفات المشاركة الواحدة: كل ملف بياخد معاينته وتعليقه، والمستخدم
  /// هو اللي بيأكد كل واحد — مفيش إرسال تلقائي.
  Future<void> _stageIncomingShares(List<PickedMedia> media) async {
    for (final item in media) {
      if (!mounted) return;
      await _stageIncomingShare(item);
    }
  }

  /// ملف جاي من «شارك مع Kokly»: نفس مسار الاختيار من الجهاز — معاينة،
  /// تعليق، وبعدها إرسال. المستخدم هو اللي بيأكد، مفيش إرسال تلقائي.
  Future<void> _stageIncomingShare(PickedMedia media) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    var prepared = media;
    if (media.isImage) {
      final compressed = await _compressImageForSend(media);
      if (compressed == null || !mounted) return;
      prepared = compressed;
    }
    await _previewMedia(
      prepared,
      onSend: (String caption, ValueNotifier<double> _) =>
          _sendMedia(prepared, caption: caption),
    );
  }

  Future<String?> _previewMedia(
    PickedMedia media, {
    bool isVideo = false,
    Future<void> Function(String caption, ValueNotifier<double> progress)?
        onSend,
  }) async {
    if (!mounted) return null;
    final Widget preview;
    if (media.isImage) {
      preview =
          previewForImage(bytes: media.bytes, path: media.localFile?.path);
    } else if (isVideo || media.isVideo) {
      // فيديو: أول فريم حقيقي بدل أيقونة فيلم رمادية على مربع فاضي.
      // الفريم بيتحمّل جوه الشاشة نفسها (مش هنا) عشان المعاينة تفتح
      // فورًا حتى لو الاستخراج اتأخر أو فشل.
      preview = VideoPreviewFrame(
        path: media.localFile?.path,
        bytes: media.bytes,
        mime: media.mime,
      );
    } else {
      // مستند (PDF/Word/…): أيقونة ملف، ومفيش أي محاولة استخراج فريم.
      preview = previewFallback(isVideo: false);
    }
    return Navigator.of(context).push<String>(
      AppPageRoute<String>(
        builder: (_) => MediaPreviewScreen(
          preview: preview,
          name: media.name,
          size: media.size,
          isVideo: isVideo || media.isVideo,
          onSend: onSend,
        ),
      ),
    );
  }

  /// ضغط صورة قبل الإرسال من غير أي خطوة إضافية على المستخدم.
  ///
  /// الافتراضي مضغوط؛ مفتاح «الجودة الأصلية» في الإعدادات بيلغي الضغط
  /// خالص. لو الضغط مش متاح أو فشل أو اتأخر، الأصل هو اللي بيتبعت — الإرسال
  /// ما بيفشلش بسبب الضغط أبدًا.
  Future<PickedMedia?> _compressImageForSend(PickedMedia original) async {
    if (AppSettings.instance.imageOriginalQuality.value) return original;
    // صورة متحركة: أي إعادة ترميز بتحوّلها صورة ساكنة، فبتتبعت زي ما هي.
    if (original.animated) return original;
    final prepared = await MediaService.instance.prepareImageForSend(original);
    return prepared.preferred;
  }

  /// اختيار الفيديو: الحجم قبل وبعد، والضغط في الخلفية.
  ///
  /// الفيديو الصغير (أقل من ٣ ميجا) بيعدي زي ما هو — إعادة ترميزه وقت
  /// وبطارية من غير توفير محسوس. واللي أكبر من الحد بيتضغط لحد ما يدخل
  /// تحت الحد (مفيش اختيار «الأصلي» ساعتها لأنه هيترفض من الباكت).
  Future<_VideoSendChoice?> _chooseVideoSend(
    PickedMedia original, {
    bool ask = true,
  }) async {
    final native = original.localFile != null;
    if (!native || original.size <= VideoService.compressFloor) {
      return _VideoSendChoice(media: original);
    }
    if (original.size > VideoMedia.maxBytes) {
      final result = await _compressVideo(original);
      if (!mounted) {
        await VideoService.instance.discard(result?.file);
        return null;
      }
      if (result == null) {
        _toast('مش قادر أضغط الفيديو ده — جرّب فيديو أصغر.');
        return null;
      }
      if (!result.fits) {
        await VideoService.instance.discard(result.file);
        if (!mounted) return null;
        _toast(_tooLongMessage(result));
        return null;
      }
      return _VideoSendChoice(
        media: _videoMediaFrom(result),
        duration: result.duration,
        compressed: result.file,
      );
    }

    final progress = ValueNotifier<MediaSendProgress>(
      MediaSendProgress(originalBytes: original.size, busy: true, progress: 0),
    );
    var cancelled = false;
    final job = VideoService.instance
        .compressTo720p(
      video: original.file,
      onProgress: (value) {
        if (cancelled) return;
        progress.value = MediaSendProgress(
          originalBytes: original.size,
          progress: value,
          busy: true,
        );
      },
    )
        .then((value) {
      if (!cancelled) {
        final smaller =
            value != null && value.size > 0 && value.size < original.size;
        progress.value = MediaSendProgress(
          originalBytes: original.size,
          compressedBytes: smaller ? value.size : null,
          busy: false,
          failed: !smaller,
        );
      }
      return value;
    });
    if (!ask) {
      // دفعة: مفيش شيت لكل فيديو — بناخد الافتراضي (المضغوط لو أصغر).
      final value = await job;
      progress.dispose();
      final usable =
          value != null && value.size > 0 && value.size < original.size;
      if (!usable) {
        await VideoService.instance.discard(value?.file);
        return _VideoSendChoice(media: original);
      }
      return _VideoSendChoice(
        media: _videoMediaFrom(value),
        duration: value.duration,
        compressed: value.file,
      );
    }
    final choice = await showMediaSendSheet(
      context: context,
      kind: MediaSendKind.video,
      progress: progress,
      preferOriginal: AppSettings.instance.videoOriginalQuality.value,
    );
    cancelled = true;
    progress.dispose();
    final value = await job;
    final usable =
        value != null && value.size > 0 && value.size < original.size;
    if (choice == null) {
      await VideoService.instance.discard(value?.file);
      return null;
    }
    if (choice == MediaSendChoice.original || !usable) {
      await VideoService.instance.discard(value?.file);
      return _VideoSendChoice(media: original);
    }
    return _VideoSendChoice(
      media: _videoMediaFrom(value),
      duration: value.duration,
      compressed: value.file,
    );
  }

  /// PickedMedia من ناتج الضغط (الاسم والنوع بيتحددوا من الامتداد الفعلي).
  ///
  /// [CompressedVideo.originalSize] لازم يمشي مع الميديا: من غيره الميتاداتا
  /// مبتاخدش `original_size`، وسطر «اتوفر كذا» مش بيظهر في فقاعة الفيديو
  /// زي ما بيظهر في الصور.
  PickedMedia _videoMediaFrom(CompressedVideo result) {
    final ext = result.file.path.split('.').last.toLowerCase();
    final safeExt = VideoMedia.mimeFor('a.$ext') == null ? 'mp4' : ext;
    return PickedMedia(
      file: result.file,
      name: 'فيديو_${DateTime.now().millisecondsSinceEpoch}.$safeExt',
      mime: VideoMedia.mimeFor('a.$safeExt') ?? 'video/mp4',
      size: result.size,
      isVideo: true,
      originalSize: result.originalSize,
    );
  }

  /// ضغط الفيديو مع شريط تقدم واضح.
  Future<CompressedVideo?> _compressVideo(PickedMedia media) async {
    if (!mounted) return null;
    setState(() => _videoJobLabel = 'بنجهّز الفيديو…');
    _videoJobProgress.value = 0;
    try {
      return await VideoService.instance.compressToFit(
        video: media.file,
        maxBytes: VideoMedia.maxBytes,
        onProgress: (progress) {
          if (!mounted) return;
          _videoJobProgress.value = progress;
        },
      );
    } finally {
      if (mounted) {
        setState(() => _videoJobLabel = null);
        _videoJobProgress.value = null;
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
        'أقصى مدة تنفع حوالي ${Ar.number(allowed.inMinutes)} دقيقة — قصّ الفيديو وجرّب تاني.';
  }

  /// بيبعت فيديو: مصغرة أولاً (لو ممكن)، وبعدين الفيديو، وبعدين الرسالة.
  ///
  /// نوع الرسالة 'file' (أنواع الرسايل المسموحة مفيهاش 'video')، والفرق
  /// في الـ mime: أي فيديو مسجّل كـ video/* بيتعرض بمشغل جوه الشات.
  Future<void> _sendVideo(
    PickedMedia media, {
    File? original,
    File? compressed,
    Duration? duration,
    String? caption,
    String? clientMsgId,
  }) async {
    if (_sendingMedia) {
      // قبل كده كان بيرجع بسكوت: المستخدم يدوس تاني ويفتكر إن الزرار
      // ميت وهو مستني رفع شغّال.
      _toast('في حاجة بتتبعت دلوقتي — استنى تخلص');
      return;
    }
    final replyTo = _replyingTo?.id;
    _uploadStarted();
    // الـid بيتعمل مرة واحدة قبل `_beginUpload` ويتقفل عليه في إعادة
    // المحاولة: كل محاولة كانت بتولّد id جديد، والسيرفر ماعندهوش حاجة
    // يمنع بيها تكرار الرسالة لو المحاولة الأولى وصلت والرد ضاع.
    final String clientId = clientMsgId ?? newClientMessageId();
    _beginUpload(
      'الفيديو',
      () => _sendVideo(
        media,
        original: original,
        compressed: compressed,
        duration: duration,
        caption: caption,
        clientMsgId: clientId,
      ),
    );
    // المصغرة من الفيديو الأصلي (جودة أعلى)، والضغط بيأثر على المرفوع بس.
    //
    // الموبايل: المصغرة والمدة من بلجن الفيديو. الويب: البلجن مش موجود
    // (dart:io)، فبناخد أول فريم من عنصر <video> في المتصفح نفسه ونرسمه على
    // canvas، والمدة من loadedmetadata — نفس الحاجة اللي بتشوفها على الموبايل.
    File? thumb;
    Uint8List? thumbBytes;
    if (original != null) {
      thumb = await VideoService.instance.thumbnailFor(original);
      duration ??= await VideoService.instance.durationOf(original);
    } else if (kIsWeb && media.bytes != null) {
      // المدة من بايتات الملف نفسها (مفيش dart:io ولا بلجن على الويب).
      final meta = readVideoMeta(media.bytes!);
      final metaMs = meta.durationMs ?? 0;
      if (metaMs > 0) duration = Duration(milliseconds: metaMs);
      // المصغرة محتاجة المتصفح: أول فريم عند 0.5 ثانية على canvas.
      var probe = await probeVideoBytes(media.bytes!, mime: media.mime);
      thumbBytes = probe?.thumbnail;
      duration ??= probe?.duration;
      if (thumbBytes == null) {
        // محاولة تانية من أول فريم: فيديو قصير أو بِت ريت غريب ممكن ما
        // يدّيش فريم عند نص ثانية.
        probe = await probeVideoBytes(
          media.bytes!,
          mime: media.mime,
          seekSeconds: 0,
        );
        thumbBytes = probe?.thumbnail;
        duration ??= probe?.duration;
      }
      if (thumbBytes == null) {
        // مهم يتسجل: من غير كده الفيديو بيتبعت بلا مصغرة والفشل بيعدي صامت.
        if (kDebugMode) {
          debugPrint('video thumb: المتصفح ما رجّعش فريم — هيتبعت بلا مصغرة');
        }
      }
    }
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        onProgress: _onUploadProgress,
      );
      // المصغرة مش حرجة: لو فشلت، الفيديو بيتبعت وبيتعرض ببديل بسيط.
      final thumbPath = thumbBytes != null
          ? await _uploadThumbBytes(thumbBytes)
          : await _uploadThumb(thumb);
      if (thumbPath == null && (thumbBytes != null || thumb != null)) {
        // المصغرة اتولدت بس الرفع فشل: الرسالة هتتحفظ من غيرها — بنسجّل
        // السبب بدل ما يبان كأن التوليد ما اشتغلش.
        if (kDebugMode) {
          debugPrint('video thumb: رفع المصغرة فشل — الرسالة هتتحفظ بلا مصغرة');
        }
      }
      final sent = await _insertVideoMessage(
        media: media,
        path: path,
        thumbPath: thumbPath,
        replyTo: replyTo,
        clientId: clientId,
        duration: duration,
        caption: caption,
      );
      if (!mounted) return;
      _endUpload();
      setState(() {
        if (sent != null) _bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع أي إرسال خلص، حتى لو السيرفر رجّع null:
        // قبل كده كان بيفضل مفتوح والرسالة اللي بعده تطلع باقتباس مش مقصود.
        _replyingTo = null;
      });
    } catch (e) {
      if (!mounted) return;
      // فشل دائم: نفس الملف هيفشل بنفس الشكل كل مرة.
      if (MediaService.isTooLargeError(e)) {
        _dismissUpload();
        _toast('الفيديو أكبر من ١٥٠ ميجا — مش هينفع يتبعت. اختار فيديو أصغر.');
        return;
      }
      if (isOfflineError(e) && media.localFile == null) {
        // على الويب مفيش طابور ملفات على القرص.
        _dismissUpload();
        _toast('مفيش نت — جرّب تبعت الفيديو تاني لما الشبكة ترجع.');
      } else if (isOfflineError(e)) {
        _dismissUpload();
        await _queueVideo(
          media: media,
          thumb: thumb,
          replyTo: replyTo,
          duration: duration,
          clientMsgId: clientId,
        );
      } else {
        _failUpload('فشل رفع الفيديو — ${AuthService.arabicError(e)}');
      }
    } finally {
      // المؤقتات (المصغرة وناتج الضغط) خلص دورها في كل الحالات: الطابور
      // بياخد نسخة دائمة من الملف قبل ما نوصل هنا.
      await VideoService.instance.discard(thumb);
      await VideoService.instance.discard(compressed);
      _uploadFinished();
    }
  }

  /// بتخزّن رسالة الفيديو بنوع `file`.
  ///
  /// القيد `messages_type_check` مفيهوش `'video'` خالص (شوف
  /// patch_023_stickers.sql)، فمحاولة `'video'` كانت نداء بيفشل دايمًا
  /// بـ23514 قبل ما الإرسال ينجح — نداء زيادة وضجيج أخطاء في اللوج على كل
  /// فيديو. الصورة والمشغل بيعتمدوا على الـmime مش على النوع.
  Future<ChatMessage?> _insertVideoMessage({
    required PickedMedia media,
    required String path,
    required String? thumbPath,
    required String? replyTo,
    required String clientId,
    Duration? duration,
    String? caption,
  }) async {
    final durationMs = duration?.inMilliseconds ?? 0;
    final typed = caption?.trim() ?? '';
    Map<String, dynamic> metadata() => <String, dynamic>{
          ...media.toMetadata(path),
          if (thumbPath != null) 'thumb': thumbPath,
          // شارة المدة على الفقاعة — من غيرها الفيديو بيبان من غير طول.
          if (durationMs > 0) 'duration_ms': durationMs,
          ...?_replyMetadata(replyTo),
        };
    return widget.repository.sendMessage(
      chatId: widget.chat.id,
      senderId: widget.me.id,
      text: typed.isNotEmpty ? typed : VideoMedia.displayName(media.name),
      clientMsgId: clientId,
      type: 'file',
      metadata: metadata(),
      replyTo: replyTo,
    );
  }

  /// نفس [_uploadThumb] بس من بايتات (الويب: أول فريم من المتصفح).
  Future<String?> _uploadThumbBytes(Uint8List bytes) async {
    if (bytes.isEmpty) return null;
    try {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      return await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: PickedMedia.fromBytes(
          bytes: bytes,
          // اسم ASCII: العربي بيتحوّل لشرطات سفلية في المسار، وكان بيطلع
          // اسم زي `1797___1797.jpg`.
          name: 'thumb_$stamp.jpg',
          mime: 'image/jpeg',
          isImage: true,
        ),
      );
    } catch (error, stack) {
      // رفع المصغّرة تحسين مش أساسي، بس فشله المتكرر بيخلي كل الصور
      // بلا مصغّرة من غير أي أثر — لازم يتسجل.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.uploadThumb');
      }
      return null;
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
    } catch (error, stack) {
      // رفع المصغّرة من ملف: تحسين، بس فشله المتكرر بيسيب كل
      // الصور بلا مصغّرة من غير أي أثر في السجلات.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.uploadThumbFile');
      }
      return null;
    }
  }

  /// رفع مصغّرة الصورة اللي اتولدت بالتوازي مع الأصل.
  ///
  /// مفيش استثناء بيطلع من هنا: المصغّرة تحسين، وفشلها مش سبب يفشّل الإرسال.
  Future<String?> _uploadImageThumb(Future<CompressedImage?> work) async {
    try {
      final CompressedImage? thumb = await work;
      if (thumb == null) return null;
      final PickedMedia picked = thumb.file != null
          ? PickedMedia(
              file: thumb.file!,
              name: thumb.name,
              mime: thumb.mime,
              size: thumb.size,
              isImage: true,
            )
          : PickedMedia.fromBytes(
              bytes: thumb.bytes!,
              name: thumb.name,
              mime: thumb.mime,
              isImage: true,
            );
      return await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: picked,
      );
    } catch (error, stack) {
      // رفع مصغّرة الصورة: تحسين، بس فشله المتكرر بيسيب الصور بلا
      // مصغّرة في القايمة من غير أي أثر.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.uploadImageThumb');
      }
      return null;
    }
  }

  /// نسخة محلية من المصغّرة للطابور (الإرسال وإنت offline).
  Future<String?> _stashThumb(Future<CompressedImage?> work) async {
    try {
      final CompressedImage? thumb = await work;
      final File? file = thumb?.file;
      if (file == null) return null;
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/outbox_media/${widget.me.id}',
      );
      if (!await dir.exists()) await dir.create(recursive: true);
      final target = File(
        '${dir.path}/thumb_${DateTime.now().millisecondsSinceEpoch}.webp',
      );
      await file.copy(target.path);
      return target.path;
    } catch (error, stack) {
      // نسخ المصغّرة للطابور: فشله معناه إن الرسالة المعلّقة هتتبعت
      // بلا مصغّرة بعد ما النت يرجع، ومن غير أي أثر في السجلات.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.stashThumb');
      }
      return null;
    }
  }

  /// فيديو مشي في الطابور: الفيديو والمصغرة بيتحفظوا على الجهاز، والمسار
  /// المحلي للمصغرة بيمشي في الـ metadata لحد ما تترفع مع الفيديو.
  Future<void> _queueVideo({
    required PickedMedia media,
    required File? thumb,
    String? replyTo,
    Duration? duration,
    String? clientMsgId,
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
      clientMsgId: clientMsgId,
      extra: <String, dynamic>{
        ...?_replyMetadata(replyTo),
        if (thumbLocal != null) 'thumb_local': thumbLocal,
        if ((duration?.inMilliseconds ?? 0) > 0)
          'duration_ms': duration!.inMilliseconds,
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
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.discardTemp');
      }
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
    String? clientMsgId,
  }) async {
    // الـid اللي الفقاعة المؤقتة اتعملت بيه هو نفسه اللي بيتحفظ في الطابور:
    // لو المحاولة الأولى وصلت للسيرفر والرد ضاع، إعادة الإرسال من الطابور
    // بتروح بنفس الـclient_msg_id فالسيرفر بيمنع التكرار. قبل كده كان
    // `newClientMessageId()` بيتنادي هنا، فالطابور بيبعت id جديد والضمانة
    // اللي في `_sendMedia`/`_sendVideo` بتضيع بالظبط في حالة انقطاع النت.
    final clientId = clientMsgId ?? newClientMessageId();
    String? stashed;
    try {
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/outbox_media/${widget.me.id}',
      );
      if (!await dir.exists()) await dir.create(recursive: true);
      final safe = name.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
      final target =
          File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$safe');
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
      _toast(Outbox.instance.lastWriteError != null
          ? 'مش قادر أحفظ الملف على الجهاز — المساحة خلصت؟'
          : 'الطابور مليان — امسح شوية رسايل مستنية وجرّب تاني');
      return;
    }
    setState(() {
      _outboxCount = _outboxCount + 1;
      _queuedOffline = true;
      _replyingTo = null;
    });
    _toast('مفيش نت — الملف هيتبعت لوحده لما يرجع');
  }

  /// بيبعت ملصق: رسالة نوعها sticker، والمسار والباكت في الـ metadata.
  ///
  /// الملصقات المستوردة من تطبيقات الملصقات محفوظة على الجهاز، فبتترفع
  /// للتخزين أول مرة تتبعت (والرفع بيتخزن، فبعدها بتبعت من غير شبكة زيادة).
  Future<void> _sendSticker(StickerItem sticker, String packId) async {
    final String? replyTo = _replyingTo?.id;
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    if (_adminsOnlyForMe) {
      _toast('المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.');
      return;
    }
    if (!NetworkStatus.instance.isOnline) {
      _toast('مفيش نت — الملصق ما اتبعتش. جرّب تاني لما يرجع.');
      return;
    }
    var path = sticker.path;
    var pack = packId;
    if (sticker.isLocalFile) {
      try {
        final uploaded =
            await LocalStickerUpload.instance.ensureUploaded(sticker);
        if (uploaded == null) {
          throw const LocalStickerUploadException('مش قادر أجهّز الملصق ده.');
        }
        path = uploaded.path;
        pack = uploaded.packId;
      } catch (error) {
        if (!mounted) return;
        _toast(error is LocalStickerUploadException
            ? error.message
            : 'مش قادر أجهّز الملصق ده. جرّب تاني.');
        return;
      }
    }
    if (!mounted) return;
    final clientId = newClientMessageId();
    final optimistic = ChatMessage(
      id: 'local-$clientId',
      chatId: widget.chat.id,
      seq: _localSeq(),
      senderId: widget.me.id,
      content: '',
      type: 'sticker',
      createdAt: DateTime.now(),
      metadata: <String, dynamic>{'path': path, 'pack_id': pack},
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
        metadata: <String, dynamic>{'path': path, 'pack_id': pack},
        replyTo: replyTo,
      );
      if (!mounted) return;
      if (sent == null) {
        setState(() => _markOutgoing(clientId, MessageStatus.failed));
        _toast('مش قادر نبعت الملصق دلوقتي. جرّب تاني.');
        return;
      }
      setState(() {
        _outgoing.removeWhere((m) => m.clientMsgId == clientId);
        _bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع الملصق كمان: قبل كده كان بيفضل مفتوح،
        // والرسالة اللي بعده تطلع وفيها اقتباس مش مقصود.
        if (_replyingTo?.id == replyTo) _replyingTo = null;
      });
      unawaited(() async {
        try {
          await RecentStickersStore().record(sticker);
        } catch (_) {
          // «الأخيرة» اختيارية؛ فشل التخزين ما يغيّرش نجاح الإرسال.
        }
      }());
    } catch (e) {
      if (!mounted) return;
      setState(() => _markOutgoing(clientId, MessageStatus.failed));
      _toast(AuthService.arabicError(e));
    }
  }

  /// لوحة الملصقات مفتوحة أو بتتفتح.
  bool _stickerSheetOpen = false;

  Future<void> _openStickerPicker() async {
    // ضغطتين ورا بعض كانت بتفتح لوحتين فوق بعض: قفل التانية بيقفل الأولى
    // ويسيب الراوت في نص، فالزرار يبان ميّت بعد كام استخدام.
    if (_stickerSheetOpen) return;
    _stickerSheetOpen = true;
    try {
      await _pickSticker();
    } finally {
      _stickerSheetOpen = false;
    }
  }

  Future<void> _pickSticker() async {
    // اللوحة بترجّع StickerItem (ملصق) أو String (إيموجي من تاب الإيموجي).
    final picked = await showAppSheet<Object>(
      context: context,
      isScrollControlled: true,
      scrollBody: false,
      // صريح مش افتراضي: الدوسة بره اللوحة لازم تقفلها، ورجوع النظام
      // لازم يقفل اللوحة مش المحادثة — فالشيت على الراوت الجذري.
      isDismissible: true,
      enableDrag: true,
      useRootNavigator: true,
      builder: (_) => StickerPickerSheet(store: _stickers),
    );
    if (picked == null || !mounted) return;
    if (picked is String) {
      // إيموجي: بيتحط في مربع الكتابة مكان المؤشر، مش بيتبعت لوحده.
      final text = _input.text;
      final selection = _input.selection;
      final at = selection.isValid ? selection.start : text.length;
      final next = text.replaceRange(
        at < 0 ? text.length : at,
        selection.isValid ? selection.end : text.length,
        picked,
      );
      _input.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(
          offset: (at < 0 ? text.length : at) + picked.length,
        ),
      );
      return;
    }
    // GIF من تاب الـGIF: بنزّل البايتات ونبعتها كصورة متحركة — نفس مسار
    // الصورة، فبتاخد فقاعة صورة وشارة «GIF» في المحادثة (زي واتساب).
    if (picked is GifItem) {
      await _sendGif(picked);
      return;
    }
    if (picked is! StickerItem) return;
    await _sendSticker(picked, BuiltinStickers.packIdForPath(picked.path));
  }

  /// إرسال GIF: تنزيل النسخة الأصلية من Giphy ثم إرسالها كصورة متحركة.
  ///
  /// التنزيل هنا مش في اللوحة: اللوحة بتقفل فورًا بعد الاختيار، والمستخدم
  /// بيشوف فقاعة الرفع في المحادثة بدل ما يستنى في لوحة مفتوحة.
  Future<void> _sendGif(GifItem gif) async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    final List<int> bytes;
    try {
      bytes = await GifService.instance.download(gif);
    } on GifException catch (error) {
      _toast(
        error.failure == GifFailure.offline
            ? 'مفيش نت — مش قادر أجيب الـGIF'
            : 'مش قادر أجيب الـGIF — جرّب تاني',
      );
      return;
    } catch (_) {
      _toast('مش قادر أجيب الـGIF — جرّب تاني');
      return;
    }
    if (!mounted) return;
    // `animated: true`: البايتات بتتبعت زي ما هي (الضغط بيقتل الحركة)،
    // والشات بيعرض شارة «GIF» على الفقاعة.
    final PickedMedia media = PickedMedia.fromBytes(
      bytes: Uint8List.fromList(bytes),
      name: '${gif.id}.gif',
      mime: 'image/gif',
      isImage: true,
      animated: true,
      width: gif.width,
      height: gif.height,
    );
    await _sendMedia(media, caption: '');
  }

  Future<void> _sendMedia(
    PickedMedia media, {
    String? caption,
    String? clientMsgId,
  }) async {
    // مفيش قفل هنا: أكتر من ملف بيترفعوا مع بعض، وكل واحد ليه فقاعته
    // ونسبته (زي واتساب). القفل القديم كان بيخلي المستخدم يستنى الملف
    // الأول يخلص قبل ما يقدر يبعت أي حاجة تانية.
    //
    // سقف الحجم قبل الرفع: قبل كده المستخدم كان بيستنى الرفع كله وبعدين
    // يشوف «فشل» من غير سبب مفهوم.
    final int limit =
        MediaService.limitFor(mime: media.mime, isVideo: media.isVideo);
    if (media.size > limit) {
      _toast('الملف ${_sizeLabel(media.size)} — الحد ${_sizeLabel(limit)}. '
          'مش هينفع يتبعت.');
      return;
    }
    final replyTo = _replyingTo?.id;
    final label = media.isImage ? 'الصورة' : 'الملف';
    _uploadStarted();
    // نفس الـclientMsgId للفقاعة المؤقتة وللرسالة الحقيقية، فالاستبدال
    // بيمشي على نفس مسار التطابق الموجود (clientMsgId).
    final String clientId = clientMsgId ?? newClientMessageId();
    // فقاعة فورية لكل ملف، مش للصور بس: قبل كده الملف كان بيختفي من
    // الشات لحد ما الرفع يخلص، والمستخدم مش شايف أي حاجة غير شريط فوق
    // الكومبوزر — فبيحس إن الإرسال واقف.
    _showPendingUpload(media, clientId, caption);
    // إعادة المحاولة بتعيد نفس الملف بنفس التعليق **وبنفس الـclientMsgId**:
    // الشبكة تقطع في النص فالمستخدم ما يبقاش مضطر يختار الملف ويكتب
    // التعليق من الأول، والسيرفر بيمنع تكرار الرسالة بنفس الـid.
    _beginUpload(
      label,
      () => _sendMedia(media, caption: caption, clientMsgId: clientId),
    );
    // المصغّرة بتتولد وتترفع بالتوازي مع الأصل. فشلها تحسين مفقود بس،
    // مش فشل إرسال للصورة.
    final Future<CompressedImage?> thumbWork = media.isImage
        ? ImageThumbnail.generate(
            file: media.localFile,
            bytes: media.bytes,
            name: media.name,
            mime: media.mime,
            originalSize: media.size,
          )
        : Future<CompressedImage?>.value();
    final Future<String?> thumbUploadWork =
        media.isImage ? _uploadImageThumb(thumbWork) : Future<String?>.value();
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        // النسبة بتتكتب على فقاعة الملف نفسه، وبرضه على الشريط العام
        // (التوافق مع مسارات تانية).
        onProgress: (double value) {
          _pendingImages['local-$clientId']?.progress.value = value;
          _onUploadProgress(value);
        },
        cancel: _pendingImages['local-$clientId']?.cancel,
      );
      final String? thumbPath = await thumbUploadWork;
      final typed = caption?.trim() ?? '';
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: typed.isNotEmpty ? typed : (media.isImage ? 'صورة' : media.name),
        clientMsgId: clientId,
        type: media.isImage ? 'image' : 'file',
        metadata: <String, dynamic>{
          ...media.toMetadata(path),
          // المصغّرة: المعرض والقايمة بيعرضوا دي من غير ما ينزّلوا الأصل.
          if (thumbPath != null) 'thumb': thumbPath,
          ...?_replyMetadata(replyTo),
        },
        replyTo: replyTo,
      );
      if (!mounted) return;
      _endUpload();
      setState(() {
        // الفقاعة المؤقتة بتتشال في نفس اللحظة اللي الرسالة الحقيقية بتحل
        // فيها، فمفيش فقاعة صورة من غير مسار تفضل في القايمة.
        _clearPendingImage(clientId, rebuild: false);
        if (sent != null) _bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع أي إرسال خلص، حتى لو السيرفر رجّع null:
        // قبل كده كان بيفضل مفتوح والرسالة اللي بعده تطلع باقتباس مش مقصود.
        _replyingTo = null;
      });
      if (sent != null) {
        _schedulePostSendHousekeeping(
          includeRead: false,
          includeReactions: false,
        );
        await _discardTempAfterSend(media.localFile);
      }
    } catch (e) {
      // لو الأصل فشل، المصغّرة ما تفضلش يتيمة في التخزين. التنضيف
      // بيكمل في الخلفية عشان ما يزودش وقت إظهار فشل الرفع الأساسي.
      unawaited(thumbUploadWork.then((String? thumbPath) async {
        if (thumbPath == null) return;
        try {
          await MediaService.instance.deleteUploaded(thumbPath);
        } catch (_) {
          // فشل التنضيف ما يغيّرش نتيجة رفع الأصل.
        }
      }));
      if (!mounted) return;
      // المستخدم لغى بنفسه: الفقاعة بتتشال بهدوء، ومفيش رسالة فشل ولا
      // «إعادة محاولة» — الإلغاء قرار مش عطل.
      if (e is UploadCancelled) {
        _clearPendingImage(clientId);
        _dismissUpload();
        return;
      }
      // الفقاعة المؤقتة بتتشال مع أي فشل: شريط الرفع فوق الكومبوزر هو
      // اللي بيقول للمستخدم إيه حصل، وإعادة المحاولة بتحط الفقاعة تاني.
      _clearPendingImage(clientId);
      // فشل دائم: نفس الملف هيفشل بنفس الشكل كل مرة، فمش بيدخل الطابور.
      if (MediaService.isPermanentUploadError(e)) {
        _dismissUpload();
        // الرسالة بتطبع الحد الحقيقي اللي اتطبّق (كانت بتطبع ١٥٠ ميجا
        // ثابتة لأي ملف، و١٠ ميجا في مسار تاني — الاتنين كلام مش من
        // القيمة اللي رفضت الملف).
        final String limitText = MediaService.permanentUploadMessage(e);
        // «اختار ملف أصغر» بتتقال بس لو المشكلة حجم فعلًا. النوع المرفوض
        // أو ملف تالف مش هيتحل بملف أصغر.
        final bool sizeProblem =
            e is MediaTooLarge || MediaService.isTooLargeError(e);
        _toast(sizeProblem
            ? (media.isVideo
                ? '$limitText. اختار فيديو أصغر.'
                : '$limitText. اختار ملف أصغر.')
            : limitText);
        return;
      }
      if (isOfflineError(e) && media.localFile == null) {
        _dismissUpload();
        _toast('مفيش نت — جرّب تبعت الملف تاني لما الشبكة ترجع.');
      } else if (isOfflineError(e)) {
        _dismissUpload();
        final String? thumbLocal = await _stashThumb(thumbWork);
        await _queueMedia(
          file: media.localFile!,
          name: media.name,
          mime: media.mime,
          size: media.size,
          isImage: media.isImage,
          text: _typedOrName(caption, media),
          type: media.isImage ? 'image' : 'file',
          replyTo: replyTo,
          clientMsgId: clientId,
          extra: <String, dynamic>{
            ...?_replyMetadata(replyTo),
            // الطابور بيرفع المصغّرة مع الأصل لما النت يرجع (نفس مسار
            // الفيديو: thumb_local → thumb).
            if (thumbLocal != null) 'thumb_local': thumbLocal,
          },
        );
      } else if (e is MediaVerifyFailed) {
        // الملف اترفع فعلًا بس السيرفر ما أكّدش: رسالة محددة، مش «فشل
        // رفع الملف» العامة.
        _failUpload(e.userMessage);
      } else {
        // فشل عابر (سيرفر/شبكة): الشريط بيفضل بزرار إعادة المحاولة بدل
        // ما الملف يضيع والمستخدم يبدأ من الأول.
        _failUpload('فشل رفع $label — ${AuthService.arabicError(e)}');
      }
    } finally {
      _uploadFinished();
    }
  }

  /// نص الرسالة: التعليق لو المستخدم كتبه، وإلا الاسم الافتراضي.
  String _typedOrName(String? caption, PickedMedia media) {
    final typed = caption?.trim() ?? '';
    if (typed.isNotEmpty) return typed;
    return media.isImage ? 'صورة' : media.name;
  }

  bool _sameDay(DateTime a, DateTime b) {
    final x = a.toLocal();
    final y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  GlobalKey _messageAnchor(ChatMessage message) {
    final String id = message.id;
    if (_messageKeys.length >= maxDayKeys * 2 &&
        !_messageKeys.containsKey(id)) {
      String? detached;
      for (final String key in _messageKeys.keys) {
        if (_messageKeys[key]?.currentContext == null) {
          detached = key;
          break;
        }
      }
      if (detached != null) {
        _messageKeys.remove(detached);
        _messageDayLabels.remove(detached);
      }
    }
    _messageDayLabels[id] = Ar.dayLabel(message.createdAt.toLocal());
    return _messageKeys.putIfAbsent(id, () => GlobalKey());
  }

  Widget _daySeparator(DateTime at, String rowId) {
    final local = at.toLocal();
    // «اليوم / أمس / اسم اليوم / ٢٠ ديسمبر ٢٠٢٦» من مكان واحد (Ar.dayLabel)،
    // نفس تنسيق واتساب العربي.
    final String label = Ar.dayLabel(local);
    // فاصل اليوم: شيب صغير بحشوة فاتحة ونص هادي، زي المرجع.
    // المفتاح بيسجّل مكان الفاصل عشان بيّلة الهيدر تعرف اليوم اللي فوق.
    // المفتاح بالرسالة اللي بتبدأ اليوم مش بنص اليوم: نص اليوم بيتكرر
    // (رسالتين في نفس اليوم أو نفس التاريخ)، والـGlobalKey لازم يكون
    // واحد لكل ودجت.
    // سقف للخرايطتين: كانت بتكبر مع كل يوم بيتحمّل في الجلسة.
    if (_dayLabels.length >= maxDayKeys && !_dayLabels.containsKey(rowId)) {
      // بنشيل فاصل **مش مبني دلوقتي**، مش أقدم واحد اتسجّل: أقدم مفتاح
      // ممكن يكون فاصل ظاهر على الشاشة، وساعتها بيّلة اليوم في الهيدر
      // بتفقد اليوم اللي فوق. لو كل الفواصل ظاهرة بنسيب الخرايط تكبر
      // شوية بدل ما نكسر واحد منهم.
      String? detached;
      for (final String key in _dayLabels.keys) {
        if (_dayKeys[key]?.currentContext == null) {
          detached = key;
          break;
        }
      }
      if (detached != null) {
        _dayLabels.remove(detached);
        _dayKeys.remove(detached);
      }
    }
    _dayLabels[rowId] = label;
    return KeyedSubtree(
      key: _dayKeys.putIfAbsent(rowId, () => GlobalKey()),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: Space.u8),
        // (ي): شريحة اليوم ارتفاعها 24، استدارة 6، وحشو 4×12.
        constraints: const BoxConstraints(minHeight: WaDateChip.height),
        padding: const EdgeInsets.symmetric(
          horizontal: WaDateChip.paddingH,
          vertical: WaDateChip.paddingV,
        ),
        // واتساب: شارة مستطيلة مستديرة 8px، من غير أي حد، وخلفية أغمق من
        // الفقاعة الواردة (#182229 من الباليت).
        decoration: BoxDecoration(
          color: AppChatColors.of(context).dateChipBg,
          borderRadius: BorderRadius.circular(WaDateChip.radius),
        ),
        child: Text(
          label,
          style: context.typography.badge.copyWith(
            fontSize: WaDateChip.fontSize,
            color: AppChatColors.of(context).dateChipText,
          ),
        ),
      ),
    );
  }

  /// البيّلة تفضل ظاهرة طول ما المستخدم بيسكرول، وتختفي بهدوء بعد آخر
  /// حركة بمدة [AppTiming.dayPillHold].
  void _holdDayPill() {
    if (!_dayPillHeld.value) _dayPillHeld.value = true;
    _dayPillTimer?.cancel();
    _dayPillTimer = Timer(AppTiming.base.dayPillHold, () {
      if (mounted) _dayPillHeld.value = false;
    });
  }

  /// قراءة مواضع الفواصل مرة واحدة في الفريم: حدث السكرول بيجي أكتر من
  /// مرة في الفريم على 120Hz، والقراءة بتلف على كل المفاتيح.
  void _scheduleTopDay() {
    if (_topDayScheduled) return;
    _topDayScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _topDayScheduled = false;
      if (mounted) _updateTopDay();
    });
  }

  /// تاريخ أول رسالة ظاهرة تحت الهيدر هو اللي يظهر في شريط التاريخ.
  void _updateTopDay() {
    final double line = MediaQuery.paddingOf(context).top +
        ChatHeaderMetrics.barHeight +
        Space.u8;
    double viewportBottom = MediaQuery.sizeOf(context).height;
    if (_scroll.hasClients) {
      final RenderObject? viewport =
          _scroll.position.context.storageContext.findRenderObject();
      if (viewport is RenderBox && viewport.attached) {
        viewportBottom =
            viewport.localToGlobal(Offset.zero).dy + viewport.size.height;
      }
    }
    String? top;
    double best = double.infinity;
    for (final MapEntry<String, GlobalKey> entry in _messageKeys.entries) {
      final RenderObject? object =
          entry.value.currentContext?.findRenderObject();
      if (object is! RenderBox || !object.attached) continue;
      final double dy = object.localToGlobal(Offset.zero).dy;
      final double bottom = dy + object.size.height;
      if (bottom < line || dy > viewportBottom) continue;
      final double candidate = dy < line ? line : dy;
      if (candidate < best) {
        best = candidate;
        top = _messageDayLabels[entry.key];
      }
    }
    if (top != _topDay.value) _topDay.value = top ?? '';
  }

  /// علامة الحالة لرسايلي — نفس منطق واتساب بالترتيب:
  /// ساعة = لسه على الجهاز (مفيش نت)، ✓ = السيرفر حفظها،
  /// ✓✓ رمادي = وصلت جهاز الطرف التاني، ✓✓ أزرق = اتقرت،
  /// وعلامة خطأ تدوس عليها تحاول تاني.
  /// النزول لآخر رسالة بشكل آمن.
  ///
  /// `animateTo` بيرفض `Duration.zero` (وفي Debug بيرمي assertion صامت في
  /// المتصفح)، وده بيحصل لما «تقليل الحركة» يبقى مفعّل — كان الزر بيبان
  /// ميت تمامًا وهو شغال. بنستخدم moveTo (بتحوّل لـjumpTo لو المدة صفر)
  /// وبنحترم TickerMode، وبنقيس على minScrollExtent بدل 0 الصلب.
  void _scrollToLatest() {
    if (!_scroll.hasClients) return;
    final ScrollPosition position = _scroll.positions.last;
    final double target = position.minScrollExtent;
    final Duration duration = context.motion.normal;
    if (duration <= Duration.zero || !TickerMode.of(context)) {
      position.jumpTo(target);
      return;
    }
    position.moveTo(
      target,
      duration: duration,
      curve: context.motion.emphasizedCurve,
    );
  }

  Widget _tick(ChatMessage message) {
    final c = AppChatColors.of(context);
    // **مصدر واحد**: [deliveryStateOf] هي نفس الدالة اللي شيت «معلومات
    // الرسالة» بيقرا منها، فالفقاعة والشيت ما يتناقضوش أبدًا.
    //
    // أربع حالات زي واتساب: ✓ = السيرفر حفظها، ✓✓ رمادي = وصلت جهاز الطرف
    // التاني ولسه مفتحهاش، ✓✓ سماوي = قراها. السقفين جايين من السيرفر
    // (`fetchCeilings`) ومن إشارات الـrealtime.
    return ValueListenableBuilder<ReceiptCeilings>(
      valueListenable: _ceilings,
      builder: (BuildContext context, ReceiptCeilings ceilings, Widget? _) {
        final DeliveryState state = deliveryStateOf(
          localStatus: message.localStatus,
          seq: message.seq,
          deliveredCeiling: ceilings.delivered,
          readCeiling: ceilings.read,
        );
        switch (state) {
          case DeliveryState.pending:
            return Icon(
              Icons.schedule_rounded,
              size: Sizes.tickIconState,
              color: c.outgoingTime,
            );
          case DeliveryState.failed:
            return Icon(
              Icons.error_outline_rounded,
              size: Sizes.tickIconState,
              color: context.colors.danger,
            );
          case DeliveryState.unknown:
            // رسالة بلا seq حقيقي وبلا حالة محلية: مفيش أيقونة بدل ✓ كدابة.
            return const SizedBox.shrink();
          case DeliveryState.sent:
            return TickMark(color: c.statusSent, count: 1);
          case DeliveryState.delivered:
            return TickMark(color: c.statusSent, count: 2);
          case DeliveryState.read:
            return TickMark(color: c.statusRead, count: 2);
        }
      },
    );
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

  /// سطر الحالة القصير في الهيدر: «متصل الآن» أو «آخر ظهور» + وقت قصير.
  ///
  /// التاريخ الكامل (يوم/شهر/سنة) كان بيطلع «آخر ظهور 2/1/2020» ويفيض
  /// فيتقطع بنقط. للقديم بنعرض يوم/شهر بس، ولو مفيش معلومة بنسيب السطر
  /// فاضي بدل نص مقطوع.
  String get _shortPresenceLabel {
    final uid = _otherUid;
    if (uid != null && _liveOnline.value.contains(uid)) return 'متصل الآن';
    final presence = _otherPresence;
    if (!presence.known) return '';
    if (presence.online) return 'متصل الآن';
    final lastSeen = _otherLastSeen?.toLocal();
    if (lastSeen == null) return presence.label;
    final diff = (debugDisplayNow ?? DateTime.now()).difference(lastSeen);
    if (diff.inHours < 24) return presence.label;
    // تاريخ نسبي مش رقم مجرد: أيام، وبعد شهر شهور، وبعد سنة سنوات.
    if (diff.inDays < 30) {
      return 'آخر ظهور قبل ${_countLabel(diff.inDays, one: 'يوم واحد', two: 'يومين', few: 'أيام', many: 'يوم')}';
    }
    final months = (diff.inDays / 30).floor();
    if (months < 12) {
      return 'آخر ظهور قبل ${_countLabel(months, one: 'شهر واحد', two: 'شهرين', few: 'شهور', many: 'شهر')}';
    }
    final years = (months / 12).floor();
    return 'آخر ظهور قبل ${_countLabel(years, one: 'سنة واحدة', two: 'سنتين', few: 'سنين', many: 'سنة')}';
  }

  /// بيسأل السيرفر عن آخر ظهور للطرف التاني.
  Future<void> _refreshPresence() async {
    final uid = _otherUid;
    if (uid == null || uid.isEmpty) return;
    try {
      final at = await widget.repository.lastSeenOf(widget.chat.id, uid);
      if (mounted && at != _otherLastSeen) {
        setState(() => _otherLastSeen = at);
      }
    } catch (error, stack) {
      // مسار متكرر: التسجيل مرة واحدة في الجلسة عشان العطل الواقف
      // ما يملاش التقارير بنفس السطر كل ثانية.
      recordOncePerSession(error, stack, stage: 'chat.refreshPresence');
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
    await showAppSheet<void>(
      context: context,
      backgroundColor: context.colors.card,
      // على التابلت الشيت كان بيتحسب بعرض المحتوى (~108px) فالنص بيتقطع.
      // حد أقصى 400 وعرض كامل لحد الحد ده.
      constraints: const BoxConstraints(maxWidth: Layout.maxWidthSheet),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.u20),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                UserAvatar(
                  uid: uid,
                  name: name,
                  path: member?.avatarUrl,
                  radius: 34,
                ),
                SizedBox(height: context.spacing.md),
                Text(name, style: context.typography.chatTitle),
                if (member != null && member.username.isNotEmpty) ...<Widget>[
                  SizedBox(height: context.spacing.xs),
                  Text(
                    '@${member.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: context.typography.meta,
                  ),
                ],
                if (presence.known) ...<Widget>[
                  SizedBox(height: context.spacing.sm),
                  Text(
                    presence.label,
                    style: context.typography.meta.copyWith(
                      color: presence.online
                          ? context.colors.primary
                          : context.colors.textDisabled,
                    ),
                  ),
                ],
                SizedBox(height: context.spacing.lg),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('تمام'),
                ),
              ],
            ),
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
  /// ستايل الوقت/«معدّلة» جوه الفقاعة. المقاس واللون من نفس المصدر عشان
  /// حساب العرض والرسم ما يختلفوش.
  TextStyle _metaStyle(AppChatColors c, {required bool mine, Color? onColor}) {
    // الوقت والتكات بيقعدوا على خلفية الفقاعة نفسها. على فقاعة الميديا
    // الخضرا لون الميتا الغامق بيبان مش مقروء، فلو الخلفية معروفة بنختار
    // الأوضح من لون الميتا ونص الفقاعة — من غير ما نخترع لون جديد.
    final Color preferred = mine ? c.outgoingTime : c.incomingTime;
    final Color color = onColor == null
        ? preferred
        : _higherContrast(
            preferred,
            mine ? c.outgoingText : c.incomingText,
            onColor,
          );
    return TextStyle(
      // الميتا بخط نص الرسالة نفسه (Naskh): أرقامه العربية-الهندية أكبر
      // وأوضح من Cairo على نفس المقاس، وده اللي واتساب أندرويد بيعمله.
      fontFamily: AppFonts.chatFontOverride ??
          AppFonts.chatFamily, // design-lint: ok (خط المحادثة من التوكن)
      fontFamilyFallback: AppFonts.chatFallback,
      // المقاس من التوكن، مش رقم متشعبط: كان 13 هنا والتوكن بيقول 11.5.
      fontSize: ChatTypography.timeSize,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: 0,
      fontFeatures: const <FontFeature>[ChatTypography.tabular],
      color: color,
    );
  }

  /// اللونين المفضل والبديل على خلفية [background]: نرجّع الأعلى تباين.
  static Color _higherContrast(
    Color preferred,
    Color fallback,
    Color background,
  ) {
    final double bg = background.computeLuminance();
    double ratio(Color fg) {
      final double l = fg.computeLuminance();
      final double hi = l > bg ? l : bg;
      final double lo = l > bg ? bg : l;
      return (hi + 0.05) / (lo + 0.05);
    }

    return ratio(preferred) >= ratio(fallback) ? preferred : fallback;
  }

  /// عرض الميتا اللي محتاجينه في آخر سطر: الوقت + مسافة + التكات.
  double _metaWidth(ChatMessage message,
      {required bool mine, required BuildContext ctx}) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: _clock(message.createdAt),
        style: DefaultTextStyle.of(ctx)
            .style
            .merge(_metaStyle(AppChatColors.of(ctx), mine: mine)),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(ctx),
    )..layout();
    final double clockWidth = tp.width;
    // TextPainter بيمسك Paragraph أصلي (native) لازم يتقفل. من غير
    // dispose كان بيتراكم مع كل رسالة بتترسم، والرام بتكبر مع السكرول.
    tp.dispose();
    double width = clockWidth + 2; // عرض الأرقام في Cairo أوسع شوية من الحساب
    // الرسالة المحذوفة للجميع مالهاش «تم تعديل»: السيرفر بيسجّل
    // deleted_at بس، وedited_at بيفضل null، فالشارة كانت بتطلع على
    // شاهد القبر وتلبّس على المستخدم إن حد عدّل تم حذف هذه الرسالة.
    final bool showEdited = message.editedAt != null && !message.isDeleted;
    if (showEdited) {
      // «تم تعديل» بيتقاس زي الوقت بدل رقم ثابت: النص بيتغيّر مع تكبير
      // الخط وفي خط تاني، و44 كانت بتسيب فراغ أو تقصّه.
      final TextPainter edited = TextPainter(
        text: TextSpan(
          text: 'تم تعديل',
          style: DefaultTextStyle.of(ctx).style.merge(const TextStyle(
              fontSize: 10)), // design-lint: ok (نفس مقاس الودجت)
        ),
        textDirection: TextDirection.rtl,
        textScaler: MediaQuery.textScalerOf(ctx),
      )..layout();
      width += edited.width + Space.u6;
      edited.dispose();
    }
    if (mine) width += 4 + TickMark.width;
    return width;
  }

  /// علامة فشل «حذف للجميع» على الصف نفسه.
  ///
  /// بتفضل لحد ما الحذف ينجح (أو المستخدم يدوس عليها تحاول تاني)، عشان
  /// المستخدم ما يقعدش يدوّر على زرار اختفى مع توست.
  /// المستخدم شال العلامة بنفسه: بنسكت عن الرسالة دي، والضغطة المطوّلة
  /// بترجع تفتح القائمة العادية.
  void _dismissDeleteFailure(ChatMessage message) {
    if (!_deleteFailed.contains(message.id)) return;
    setState(() => _deleteFailed.remove(message.id));
  }

  Widget _deleteFailedMark(ChatMessage message) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: Space.u6),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        widthFactor: 1,
        child: InkWell(
          onTap: () => unawaited(_retryDeleteForEveryone(message)),
          borderRadius: BorderRadius.circular(Radii.r6),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.u4,
              vertical: Space.u2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.error_outline, size: 13, color: c.danger),
                const SizedBox(width: Space.u4),
                Text(
                  'الحذف فشل — حاول تاني',
                  style: TextStyle(
                    fontSize: 11, // design-lint: ok (شارة صغيرة جوه الفقاعة)
                    color: c.danger,
                  ),
                ),
                const SizedBox(width: Space.u6),
                // شيل العلامة: المستخدم شافها وقرر يكمل.
                InkWell(
                  onTap: () => _dismissDeleteFailure(message),
                  borderRadius: BorderRadius.circular(Radii.r6),
                  child: Semantics(
                    label: 'شيل علامة فشل الحذف',
                    button: true,
                    child: Icon(Icons.close, size: 13, color: c.danger),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _meta(ChatMessage message, {required bool mine, Color? overlayOn}) {
    final c = AppChatColors.of(context);
    // الميتا بتترسم جوه الفقاعة، فالخلفية معروفة.
    final Color onColor =
        overlayOn ?? (mine ? c.outgoingBubble : c.incomingBubble);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (message.editedAt != null && !message.isDeleted)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: Space.u6),
            child: Text(
              'تم تعديل',
              style: TextStyle(
                fontSize:
                    10, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                color: c.secondaryText,
              ),
            ),
          ),
        // الترتيب داخل الصف لاتجاه LTR عشان «✓✓ 10:26» تتقرأ صح مهما
        // كان اتجاه الفقاعة.
        // في RTL الوقت في أول الصف (يمين) والتكات بعده (شمال)، زي واتساب.
        // عزل اتجاهي حوالين الوقت عشان النقطتين ما يتقلبوش في العرض.
        Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '\u2066${_clock(message.createdAt)}\u2069',
                style: _metaStyle(c, mine: mine, onColor: onColor),
              ),
              // الرسالة المحذوفة للجميع مالهاش تكات زي واتساب: مفيش ✓
              // ولا ✓✓ ولا علامة قراءة على «تم حذف هذه الرسالة» — التكات معناها
              // «وصلت/اتقرت» ومفيش محتوى أصلاً. الوقت بيفضل زي ما هو.
              if (mine && !message.isDeleted) ...<Widget>[
                const SizedBox(
                    width: 4), // design-lint: ok (مسافة الوقت-التك 4dp)
                // ميديا فشلت في العرض: علامة فشل بدل التك. الرسالة نفسها
                // متحفوظة على السيرفر فالتك كان بيطلع ✓ وتقول للمستخدم إن
                // كل حاجة تمام وهي مش قادرة تعرض الملف.
                if (_manualMedia[message.id]?.failure != null)
                  Icon(
                    Icons.error_outline_rounded,
                    size: TickMark.width,
                    color: context.colors.danger,
                    semanticLabel: 'الميديا مش ظاهرة',
                  )
                else
                  _tick(message),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// فقاعة النص: الرسم والتخطيط في [ChatTextBubble]، وهنا بس اللي بياخده
  /// من حالة الشات (الميتا وعرضها وحالة «اقرأ المزيد»).
  Widget _messageText(ChatMessage message, {required bool mine}) {
    final c = AppChatColors.of(context);
    final Widget bubble = ChatTextBubble(
      message: message,
      mine: mine,
      // عرض صندوق الاقتباس: الفقاعة بتتثبّت عليه والوقت بيتحط على العرض
      // النهائي، فما يعومش في وسط فقاعة الرد.
      minWidth: _quoteMinWidth(message),
      meta: _meta(message, mine: mine),
      metaStyle: _metaStyle(c, mine: mine),
      metaWidth: (BuildContext ctx) =>
          _metaWidth(message, mine: mine, ctx: ctx),
      expanded: _expandedMessages.contains(message.id),
      onToggleExpanded: () => setState(() {
        if (_expandedMessages.remove(message.id)) return;
        _expandedMessages.add(message.id);
      }),
    );
    // كارت معاينة اللينك تحت النص، جوه نفس الفقاعة. الودجت نفسه بيرجع
    // مساحة صفر لو مفيش لينك واحد أو مفيش معاينة، فمفيش أثر على الرسايل
    // العادية.
    if (message.isDeleted) return bubble;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        bubble,
        MessageLinkPreview(text: message.content),
      ],
    );
  }

  /// الفقاعة: مفيش حدود خالص — الفصل بيحصل باللون والظل الخفيف، والزاوية
  /// اللي عليها «الذيل» (4) هي العليا من ناحية المرسل، والباقي 16.
  /// كبسولة رسالة نظامية في نص المحادثة.
  /// صف النظام («أحمد أضاف سارة»، «خرج من المجموعة»، «غيّرت مدة الرسائل»).
  ///
  /// الشكل من واتساب أندرويد (ح-٣ وح-٥ في مرجع التصميم): كبسولة في نص
  /// المحادثة على سطح الرسالة النظامية (`--WDS-systems-bubble-surface-system`
  /// = `#1D1F1F`، ونفس سطح شريحة التاريخ عندنا)، نص ١٢٫٥ رمادي، استدارة
  /// صغيرة، حشو ١٢×٤. مش فقاعة: مفيش جهة، مفيش وقت، مفيش تكات.
  ///
  /// الاسم في أول الجملة بيتجمّع في [systemRowText] لأن السيرفر بيخزّن
  /// الفعل بس.
  Widget _systemBubble(ChatMessage message) {
    final c = AppChatColors.of(context);
    final String text = systemRowText(
      body: message.content,
      isGroup: widget.chat.isGroup,
      isMe: message.senderId == widget.me.id,
      // nameOf بترجّع «حساب محذوف» لللي مش في القايمة، وده مش اسم حد —
      // [systemRowText] بتشيله وتفضل على الفعل لوحده.
      actorName: widget.chat.memberById(message.senderId) == null
          ? null
          : widget.chat.nameOf(message.senderId),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.u4),
      child: Center(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.8,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.u12,
            vertical: Space.u4,
          ),
          decoration: BoxDecoration(
            color: c.dateChipBg,
            borderRadius: BorderRadius.circular(Corners.small),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: context.typography.meta.copyWith(
              color: c.secondaryText,
              fontSize: ChatTypography.dateSize,
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }

  /// الفقاعة + زر التحويل العائم + شريحة التفاعل المعلّقة على طرفها.
  ///
  /// زر التحويل بيتحط **بره** الفقاعة على الناحية اللي في نص الشات، زي
  /// اللقطتين: الأيقونة 51×35px = 19.5×13.4dp (فمقاسها 20dp)، ومتوسّطة
  /// رأسيًا على الفقاعة. المسافة 38–39px = 15dp بين حرف الفقاعة والأيقونة
  /// بتطلع من هامش الفقاعة نفسه (15dp للصادر و12dp للوارد) — فمفيش فاصل
  /// زيادة في الـRow.
  /// صورتين ورا بعض من نفس المرسل في نفس الدقيقة، بدون كابشن ولا رد ولا
  /// تفاعل: دول ألبوم واحد وبيترسموا في صف واحد (زي واتساب).
  ///
  /// الشرط ضيّق عن قصد: أي حاجة زيادة على الصورة (نص، رد، تفاعل) بترجّع
  /// الفقاعة العادية، عشان ما نضيّعش اقتباس أو شيب تفاعل في صف مش بيترسم
  /// فيه.
  bool _albumCompatible(ChatMessage a, ChatMessage b) {
    if (!a.isImage || !b.isImage) return false;
    if (a.mediaExpired || b.mediaExpired) return false;
    if (a.senderId != b.senderId) return false;
    if (a.replyTo != null || b.replyTo != null) return false;
    // «صورة» الافتراضية اللي بيكتبها الإرسال مش تعليق — من غير الشرط ده
    // الألبوم عمره ما بيتكوّن، وكل صورة بتطلع فقاعة لوحدها.
    if (_hasUserCaption(a) || _hasUserCaption(b)) {
      return false;
    }
    if ((_reactions[a.id]?.counts.isNotEmpty ?? false) ||
        (_reactions[b.id]?.counts.isNotEmpty ?? false)) {
      return false;
    }
    if (!_sameDay(a.createdAt, b.createdAt)) return false;
    return a.createdAt.difference(b.createdAt).inSeconds.abs() < 120;
  }

  /// صف الألبوم: صورتين جنب بعض بعرض متساوي، والوقت على الأخيرة فيهم.
  ///
  /// [older] على اليمين في العربي (أول صورة زمنيًا) و[newer] على الشمال،
  /// والميتا بتترسم على [newer] بس — نفس اللي واتساب بيعمله.
  Widget _albumRow(ChatMessage older, ChatMessage newer) {
    final bool mine = older.senderId == widget.me.id;
    const double gap = Space.u2;
    final double cell = (ChatMediaMetrics.maxWidth - gap) / 2;

    Widget cellFor(ChatMessage message, {Widget? overlay}) {
      final String? path = message.attachmentPath;
      if (path == null) {
        return ChatMediaBroken(width: cell, height: cell);
      }
      return _withGifBadge(
        message,
        ChatImageBubble(
          path: path,
          width: cell,
          height: cell,
          fit: BoxFit.cover,
          alwaysLoad: mine,
          overlay: overlay,
          onTap: () => unawaited(_showImage(path)),
          onError: (String? reason) => _markMediaFailed(message.id),
          onLoaded: () => _clearMediaFailure(message.id),
        ),
      );
    }

    return Padding(
      // نفس هامش الفقاعة العادية من حرف الشاشة (12dp) عشان الصف ما يلزقش
      // في الحرف لما القايمة حشوتها 3dp بس.
      padding: const EdgeInsetsDirectional.symmetric(
        vertical: Space.u2,
        horizontal: Space.u12,
      ),
      child: Align(
        alignment: (mine == _ChatBubbleSide.outgoingAtStart)
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        // من غير widthFactor: الـAlign بياخد عرض الصف كله فيحاذي الصف على
        // جهة المرسل. مع widthFactor: 1 كان بيتقلّص لعرض ابنه، والـColumn
        // اللي فوقه (crossAxisAlignment الافتراضي center) كان بيوسّطه
        // في الشاشة — فالألبوم كان بيطلع في النص بدل جهة صاحبه.
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            cellFor(older),
            const SizedBox(width: gap),
            cellFor(newer, overlay: _photoMeta(newer, mine: mine)),
          ],
        ),
      ),
    );
  }

  Widget _bubble(
    ChatMessage message, {
    bool firstInGroup = true,
    bool lastInGroup = true,
    bool sameSenderGap = false,
  }) {
    final Widget core = _bubbleCore(
      message,
      firstInGroup: firstInGroup,
      lastInGroup: lastInGroup,
      sameSenderGap: sameSenderGap,
    );
    final bool mine = message.senderId == widget.me.id;
    final bool hasReactions =
        _reactions[message.id]?.counts.isNotEmpty ?? false;
    // زر التحويل لبطاقات الوسائط والملفات والملصقات بس — مش لكل رسالة.
    final bool canForward = !message.isDeleted &&
        message.type != 'system' &&
        (message.isImage ||
            message.isVideo ||
            message.isFile ||
            message.looksLikeSticker);
    if (!hasReactions) return core;

    final bool atStart = mine == _ChatBubbleSide.outgoingAtStart;
    // الشيب في Stack فوق الفقاعة، مش طفل في Column.
    //
    // طفل الـColumn بيحجز ارتفاعه في التخطيط، فكل رسالة عليها تفاعل كان
    // تحتها ~29dp فراغ زيادة، و`Transform.translate` بتزحزح الرسم بس مش
    // الحجز. الـStack بيرسم الشيب بره صندوق الفقاعة من غير ما يحجز مساحة —
    // الهامش السفلي `_reactionHang` هو المساحة المحجوزة أصلًا.
    //
    // الإحداثيات من **حرف الفقاعة** مش من صندوق الـStack: صندوق الـStack
    // هو الفقاعة + هامشها الجانبي، فبنزوّد الهامش على الـinset. من غيره
    // الشيب كان بيطلع بره حرف الفقاعة بـ11dp (مقاس في p27_chip_test).
    final double bubbleStartInset = mine ? 12 : 19;
    final Widget bubbleStack = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        core,
        if (hasReactions)
          PositionedDirectional(
            // نص القطر لفوق من قاع الهامش = مركز الشيب على حرف الفقاعة:
            // نصه فوق الحرف ونصه تحته مهما كان ارتفاع الفقاعة.
            bottom: _reactionHang - ChatReactionChips.diameter / 2,
            start: bubbleStartInset + _reactionChipInset,
            child: ChatReactionChips(
              counts: _reactions[message.id]!.counts,
              mine: _reactions[message.id]?.mine,
              onTap: (String emoji) => _showReactors(message, emoji),
              onLongPress: (String emoji) => _react(message, emoji),
            ),
          ),
      ],
    );
    // زر التحويل العايم اتشال: كان بيقف بره الفقاعة (وعلى 1280 كان بيطير
    // على حرف الشاشة بعيد عن أي فقاعة). التحويل موجود في قائمة الضغط
    // المطوّل وفي قائمة ⋮، فمفيش وظيفة اتضاعت.
    final Widget? forward = null;
    return Align(
      alignment: atStart
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          // الزر على ناحية نص الشات: بعد الفقاعة لو الفقاعة عند البداية،
          // وقبلها لو الفقاعة عند النهاية.
          if (!atStart && forward != null) forward,
          Flexible(child: bubbleStack),
          if (atStart && forward != null) forward,
        ],
      ),
    );
  }

  /// زر التحويل العائم: أيقونة بيضا على الخلفية من غير دايرة وراها (اللقطة
  /// فيها الرمز لوحده)، والضغطة بتمشي على نفس `_forwardMessage` بتاعة القائمة.
  Widget _forwardBubbleButton(ChatMessage message) {
    final bool mine = message.senderId == widget.me.id;
    final AppChatColors c = AppChatColors.of(context);
    return Padding(
      // 2dp حوالين الرمز عشان مساحة اللمس تبقى 24dp مش 20.
      padding: const EdgeInsets.all(2),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _forwardMessage(message),
        child: Icon(
          Icons.forward_rounded,
          // الرمز في اللقطة بيشاور يمين حتى في واجهة عربية: بنثبّت اتجاهه.
          textDirection: TextDirection.ltr,
          size: Sizes.iconMd,
          color: mine ? c.outgoingText : c.incomingText,
        ),
      ),
    );
  }

  /// فتح أفعال الرسالة من أي مسار (ضغط مطوّل، كليك يمين، زرار ⋮، أو غلاف
  /// الملصق). مصدر واحد عشان السلوك ما يتفرّقش بين المسارات.
  VoidCallback _openActionsFor(ChatMessage message) {
    if (message.isLocal) return () => unawaited(_localMessageMenu(message));
    // حذف للجميع فشل: الضغطة المطوّلة بتحاول تاني على طول.
    if (_deleteFailed.contains(message.id)) {
      return () => unawaited(_retryDeleteForEveryone(message));
    }
    return () => _openMessageMenu(message);
  }

  /// الملصق من غير فقاعة، بس بنفس غلاف اللمس بتاع أي رسالة تانية.
  ///
  /// قبل كده [_bubbleCore] كان بيرجّع [_stickerOnlyBubble] بدري، فكان
  /// بيتخطى الـGestureDetector وSwipeToReply اللي تحت في نفس الدالة:
  /// مفيش ضغط مطوّل يفتح منيو الرسالة، ومفيش سحب للرد، والتحديد المتعدد
  /// مش واصل للملصق أصلاً. الشكل ما اتغيّرش — الغلاف بس هو اللي اتضاف.
  ///
  /// الضغطة القصيرة **من غير فعل** (زي واتساب) إلا في حالتين: رسالة فشل
  /// إرسالها فبترجع تتبعت، ووضع التحديد المتعدد فبتتحدد.
  Widget _stickerWithGestures(ChatMessage message) {
    final Widget sticker = _stickerOnlyBubble(message);
    // نفس شروط السحب في الفقاعة العادية، مطبقة على الملصق.
    final bool canSwipeReply = !message.isLocal &&
        !_collapsing.contains(message.id) &&
        _selection.isEmpty &&
        message.type != 'system';
    return GestureDetector(
      // opaque مقصود: المساحة الشفافة حوالين رسم الملصق لازم تتلمس،
      // وإلا الضغط المطول بيروح للخلفية وما بيفتحش القايمة.
      behavior: HitTestBehavior.opaque,
      onLongPress: _openActionsFor(message),
      onTap: message.localStatus == MessageStatus.failed
          ? () => _retryOutgoing(message)
          : _selecting
              ? () => _toggleSelection(message)
              : null,
      child: canSwipeReply
          ? SwipeToReply(
              onReply: () => setState(() => _replyingTo = message),
              child: sticker,
            )
          : sticker,
    );
  }

  Widget _bubbleCore(
    ChatMessage message, {
    bool firstInGroup = true,
    bool lastInGroup = true,
    bool sameSenderGap = false,
  }) {
    final c = AppChatColors.of(context);
    // رسالة نظامية (تغيير مدة الاختفاء مثلًا): مش رسالة حد، فمالهاش فقاعة
    // ولا تكات ولا قائمة — كبسولة رمادية في نص المحادثة، زي واتساب.
    if (message.type == 'system') return _systemBubble(message);
    // الملصق: مالوش فقاعة خالص في واتساب — الملصق بحجمه المربع وبس،
    // والوقت والتك بيقعدوا في شريط صغير تحته. بنرجّعه من هنا بدري عشان
    // ما يعديش على صف الفقاعة اللي بيوسّع نفسه ويوسّط الملصق في الشاشة.
    // الرجوع المبكر ده كان بيتخطى غلاف اللمس كمان، فبنلفّ الملصق في
    // [_stickerWithGestures]: نفس الشكل، وبضغط مطوّل وسحب وتحديد.
    // نفس شرط الرسم اللي تحت: أي صف معاه pack_id ملصق، حتى لو نوعه في
    // الداتابيز مش 'sticker' (صفوف قديمة/خربانة). من غير الشرط ده الصف
    // كان بيعدّي على مسار الفقاعة ويطلع فقاعة صادرة فاضية.
    if (message.looksLikeSticker && !message.isDeleted) {
      return _stickerWithGestures(message);
    }
    final mine = message.senderId == widget.me.id;
    // مختارة في وضع التحديد المتعدد؟ الفقاعة بتاخد حلقة وصبغة، عشان
    // المستخدم يشوف اللي اختاره مش العدّاد في الهيدر بس.
    final bool selected = _selection.contains(message.id);
    // ناحية الذيل = ناحية الفقاعة نفسها: الصادر عند end (شمال في RTL)
    // والوارد عند start. نفس التعبير اللي الـAlign بيستخدم تحت.
    final showName = widget.chat.isGroup && !mine;
    final hasReactions = _reactions[message.id]?.counts.isNotEmpty ?? false;
    // من غير ذيل: كل الحواف بنفس الاستدارة (زي تيليجرام).
    // المحذوفة بتتعرض كنص بس: مفيش ميديا ولا ملصق لمحتوى اتشال.
    final isMedia = !message.isDeleted &&
        (message.isImage ||
            message.isFile ||
            message.isVoice ||
            message.isSticker);

    // صورة لوحدها من غير نص ولا رد ولا تفاعلات: الفقاعة بتختفي واللي
    // بيبان هو الصورة نفسها، والوقت والتكات بيقعدوا فوقها في كبسولة
    // غامقة — نفس اللي واتساب بيعمله. أي حاجة زيادة (نص، رد، تفاعل،
    // اسم مرسل) بترجّع الفقاعة العادية عشان تفضل مقروءة.
    // ملف من غير نص ولا رد: الوقت بيقعد في آخر الصف مع الاسم والحجم،
    // فما بندورش عليه تحت الفقاعة في سطر لوحده.
    // ملف لوحده من غير نص ولا رد: الفقاعة من غير حشوة والبطاقة بتحط
    // حشوتها بنفسها (4dp زي اللقطة)، والوقت بيقعد جوه البطاقة تحت اللوح.
    final bool bareDoc = message.isFile &&
        !message.isVideo &&
        !message.isDeleted &&
        !_hasUserCaption(message) &&
        message.replyTo == null &&
        !message.isForwarded &&
        !hasReactions &&
        !showName;
    // صورة من غير نص ولا رد: واتساب مابيرسمش فقاعة خلفها — الصورة نفسها
    // هي الفقاعة. التفاعل مش سبب لرسم الفقاعة (في واتساب الشيب بيقعد على
    // حرف الصورة)، عشان كده `hasReactions` مش شرط هنا.
    final bool barePhoto = message.isImage &&
        !message.isDeleted &&
        !_hasUserCaption(message) &&
        message.replyTo == null &&
        !message.isForwarded;
    // الملصق مالهوش فقاعة خالص في واتساب: لا خلفية ولا حشوة ولا ذيل.
    final bool bareSticker = message.isSticker &&
        !message.isDeleted &&
        message.content.trim().isEmpty &&
        message.replyTo == null;

    // سحب على الرسالة = رد عليها، زي واتساب: الفقاعة بتتحرك مع الصباع
    // وأيقونة الرد بتكبر، واللمسي الخفيف عند الحد (SwipeToReply).
    // كل مسارات فتح أفعال الرسالة (ضغط مطوّل، كليك يمين، وزرار ⋮ على
    // الـhover) بتمشي من هنا، عشان ما يبقاش كل مسار بيعمل حاجة لوحده.
    // لو الحذف للجميع فشل، الضغطة المطوّلة على الرسالة بتحاول تاني على طول
    // (النداء idempotent: نفس العملية، ونفس النتيجة لو فشلت تاني). القائمة
    // العادية بترجع أول ما المستخدم يشيل العلامة.
    final VoidCallback openActions = _openActionsFor(message);

    return Align(
      // جهة الفقاعة: الصادر عند end (شمال في RTL) والوارد عند start (يمين
      // في RTL). التحكم في _ChatBubbleSide.outgoingAtStart.
      alignment: (mine == _ChatBubbleSide.outgoingAtStart)
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      // widthFactor: 1 = الـAlign بيتقلّص لعرض الفقاعة نفسها بدل ما ياخد
      // عرض الصف كله (الشيب وزر التحويل بيتثبتوا على حرف الفقاعة).
      widthFactor: 1,
      // widthFactor: 1 = الـAlign بيتقلّص لعرض الفقاعة نفسها بدل ما ياخد
      // عرض الصف كله. ده اللي بيثبّت زر التحويل والشيب على حرف الفقاعة:
      // قبل كده الـAlign كان بياخد العرض كله فالسهم كان بيطير على حرف
      // الشاشة (وبيبان عايم في الفراغ على 1280) — والمحاذاة على حرف الشات
      // بقت شغل الـAlign اللي برّه في [_bubble].
      child: BubbleEnter(
        key: ValueKey<String>('enter-${message.id}'),
        fresh: _fresh.containsKey(message.id),
        // الحركة خلصت: الرسالة مش «جديدة» بعد كده، فمن غير ما نفضل
        // شايلينها في القائمة للأبد. الودجت بيفضل بنفس طبقات الرسم
        // (BubbleEnter بيفتكر إنها كانت جديدة) فالرسم ما بيتغيّرش.
        onEntered: () => _fresh.remove(message.id),
        outgoing: mine,
        delay: _fresh[message.id] ?? Duration.zero,
        child: Listener(
            // الـListener مش بيدخل الـgesture arena خالص، فمفيش حاجة تقدر
            // تسبقه: كليك يمين بيوصل هنا حتى لو مستمع السحب اللي جوه الفقاعة
            // كسب الـarena الأول. ده المسار المضمون على الويب.
            behavior: HitTestBehavior.translucent,
            onPointerDown: (PointerDownEvent event) {
              // موضع اللمسة لكل ضغطة: قائمة الرسالة بتطلع من هنا.
              _pressAt = event.position;
              if ((event.buttons & kSecondaryMouseButton) == 0) return;
              if (kDebugMode) {
                debugPrint('chat bubble right-click: ${message.id}');
              }
              openActions();
            },
            child: GestureDetector(
                // نفس الكليك كمان على GestureDetector (احتياطي): القفل الزمني
                // بيمنع إنه يفتح القائمة مرتين.
                behavior: HitTestBehavior.translucent,
                // Down وUp الاتنين مربوطين: بعض المتصفحات بتبعت Down بس،
                // والقفل الزمني (_actionsTooSoon) بيمنع الفتح مرتين.
                onSecondaryTapDown: (_) => openActions(),
                onSecondaryTap: openActions,
                child: SwipeToReply(
                  // مفيش سحب وقت التحديد المتعدد: الصف كله بيتحدد، والسحب كان
                  // بيفتح رد فوق وضع التحديد. ورسالة النظام مالهاش رد أصلًا.
                  enabled: !message.isLocal &&
                      !_collapsing.contains(message.id) &&
                      _selection.isEmpty &&
                      message.type != 'system',
                  onReply: () => setState(() => _replyingTo = message),
                  child: MaybeCollapseAway(
                    collapsing: _collapsing.contains(message.id),
                    child: _BubbleHoverMenu(
                        enabled: kIsWeb && message.type != 'system',
                        background: mine ? c.outgoingBubble : c.incomingBubble,
                        onPressed: openActions,
                        child: GestureDetector(
                          // الضغط المطول بيفتح القائمة زي الأول (رد/تفاعل/نسخ سريع)،
                          // والتحديد المتعدد من أول عنصر فيها — عشان ما نخسّرش الأفعال
                          // السريعة اللي بتتعمل كل يوم.
                          // الضغط المطوّل شغّال بالماوس كمان على الويب (Flutter بيبعت
                          // long-press للماوس)، ومش متعطّل بأي شرط kIsWeb.
                          // السلوك opaque: من غيره المساحة الفاضية جوه الفقاعة (جنب نص
                          // قصير، أو حشوة الفقاعة) مش بتتحسب لمس، والضغط المطول عليها كان
                          // بيروح للخلفية وما بيفتحش القايمة. النص هو اللي كان بيمسك اللمس.
                          behavior: HitTestBehavior.opaque,
                          onLongPress: openActions,
                          onTap: message.localStatus == MessageStatus.failed
                              ? () => _retryOutgoing(message)
                              : !_selecting
                                  ? null
                                  : () => _toggleSelection(message),
                          child: ValueListenableBuilder<String?>(
                            valueListenable: _highlightedMessageId,
                            // التمييز بيتغيّر لحظة الانتقال لنتيجة بحث بس، والفقاعة هي
                            // اللي بتتبني تاني مش الشاشة كلها.
                            builder: (context, highlightedId, _) => Container(
                              key: _bubbleKeys.putIfAbsent(
                                  message.id, () => GlobalKey()),
                              // هوامش الفقاعة من الـAPK: الوارد 19 بداية / 12 نهاية، والصادر
                              // 12 / 15. والصف 8 فوق و4 تحت — الـ8 بتيجي فوق مع فجوة المجموعة
                              // (12 بين مرسلين مختلفين)، والـ4 تحت بتفصل الرسالة عن اللي بعدها.
                              // ignore: lines_longer_than_80_chars
                              margin: EdgeInsetsDirectional.only(
                                  start: mine ? 12 : 19,
                                  end: mine ? 15 : 12,
                                  top: sameSenderGap ? 2.5 : 9,
                                  bottom: hasReactions
                                      ? _reactionHang
                                      : 4), // design-lint: ok (هوامش الفقاعة من الـAPK: وارد 19/12، صادر 12/15 + 27dp للتفاعل المعلّق)
                              // حشوة الفقاعة 4، وناحية الذيل بتاخد 8 كمان عشان الذيل جزء من
                              // مسار الفقاعة نفسه (شوف _WhatsAppBubblePainter) والنص ما يقعدش
                              // تحته. النص جوه بياخد 5 كمان، فالمجموع 9 زي المواصفة.
                              constraints: BoxConstraints(
                                // نسبة من العرض بسقف مطلق: على 1280 كانت النسبة بتطلع فقاعة
                                // 1010px لصورة 220px، يعني ~780px فراغ أخضر.
                                // المواصفة: نسبة 0.80 وبسقف bubbleMaxWidthWide 520 على الويب.
                                maxWidth: (MediaQuery.sizeOf(context).width *
                                        Sizes.messageMaxWidthFraction)
                                    .clamp(0.0, Layout.bubbleMaxWidthWide),
                              ),
                              decoration: BoxDecoration(
                                // الخلفية والزوايا والذيل بقوا مسار واحد في الرسّام تحت؛
                                // الـdecoration مش محتاج لون ولا حد. واتساب: صفر حدود.
                                // التحديد بعد البحث: حلقة لونية بدل حد بيغيّر مقاس الفقاعة.
                                // وفي وضع التحديد: حلقة بلون العلامة. قبل كده الرسالة
                                // المختارة كانت بتتشال وتتضاف من غير أي علامة على الشاشة.
                                boxShadow: selected
                                    ? <BoxShadow>[
                                        BoxShadow(
                                          color: context.colors.primary,
                                          spreadRadius: Sizes.ringSpread * 2,
                                        ),
                                      ]
                                    : highlightedId == message.id
                                        ? <BoxShadow>[
                                            BoxShadow(
                                                color: c.statusRead,
                                                spreadRadius: Sizes.ringSpread),
                                          ]
                                        : null,
                              ),
                              // صبغة فوق الفقاعة نفسها: علامة تلوين واضحة من غير ما يتغيّر
                              // مقاس الفقاعة ولا يتزحزح نصها.
                              foregroundDecoration: selected
                                  ? BoxDecoration(
                                      color: context.colors.primary
                                          .withValues(alpha: Opacities.a16),
                                      borderRadius:
                                          BorderRadiusDirectional.circular(
                                              Corners.medium),
                                    )
                                  : null,
                              child: CustomPaint(
                                // الذيل لأول فقاعة بالمجموعة بس، زي واتساب.
                                painter: (barePhoto || bareSticker)
                                    ? null
                                    : _WhatsAppBubblePainter(
                                        // الوارد **مصمت** #1F272A — أكده قياس مستقل على لقطة
                                        // واتساب رسمية (والـAPK: #20272B). الشفافية 90/96%
                                        // كانت بتخليه #1E2629.
                                        color: mine
                                            ? c.outgoingBubble
                                            : c.incomingBubble,
                                        // الذيل على أول فقاعة في المجموعة بس، وعلى ناحية
                                        // المرسل: الصادر عند النهاية (شمال في RTL) والوارد
                                        // عند البداية.
                                        tailSide:
                                            !firstInGroup ? 0 : (mine ? 1 : -1),
                                      ),
                                // الحشوة جوه الرسّام مش جوه الـContainer: الرسّام بيرسم
                                // في صندوقه هو، فلو الحشوة كانت برّاه الفقاعة كانت بتترسم
                                // على قد النص بالظبط (24px) والنص كان بيلزق في الحرف.
                                child: Padding(
                                  // فقاعة الصوت بس: حشوة أضيق (4 بدل 8/6.35) عشان صورة
                                  // المرسل تقعد على 3-4dp من حرف الفقاعة زي واتساب. أي فقاعة
                                  // تانية بتاخد الحشوة القديمة بالظبط.
                                  padding: (barePhoto || bareDoc || bareSticker)
                                      ? EdgeInsets.zero
                                      : message.isVoice
                                          ? const EdgeInsetsDirectional.only(
                                              start: 4,
                                              end: 4,
                                              top: 4,
                                              bottom: 4,
                                            )
                                          : EdgeInsetsDirectional.only(
                                              // design-lint: ok (حشوة النص من الـAPK)
                                              // من layout الرسالة في الـAPK: النص 8 بداية، 5 تحت،
                                              // و0/4 نهاية (الوارد 0 والصادر 4). مفيش مساحة
                                              // محجوزة للذيل — بيترسم بره الصندوق.
                                              start:
                                                  8, // design-lint: ok (padding_start من الـAPK)
                                              end: mine
                                                  ? 4
                                                  : 0, // design-lint: ok (padding_end من الـAPK)
                                              // الحشوة الرأسية من لقطة ٢٠٢٦: (37.7 − 27.7) / 2 = 5dp.
                                              top:
                                                  6.35, // design-lint: ok (P/2 من معادلة H(n)=nL+P)
                                              bottom:
                                                  6.35, // design-lint: ok (P/2 من معادلة H(n)=nL+P)
                                            ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      if (showName)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              bottom: Space.u3),
                                          child: Text.rich(
                                            // اللاتيني في الاسم بخط الواجهة (Cairo) والعربي بخط
                                            // الشات: الاسم بيورّث Naskh من ثيم الشاشة، وNaskh
                                            // عنده جليفات لاتيني فالاسم الإنجليزي بيطلع سيريف.
                                            chatTextSpan(
                                              widget.chat
                                                  .nameOf(message.senderId),
                                              TextStyle(
                                                fontSize: ChatTypography
                                                    .senderSize, // design-lint: ok
                                                fontWeight: FontWeight.w600,
                                                color: _senderColor(
                                                    c, message.senderId),
                                              ),
                                            ),
                                          ),
                                        ),
                                      // فقاعة الصوت مالهاش اقتباس: الصف اللي كان بيطلع جواها
                                      // («عبدالله — رسالة صوتية») كان بيبان كأن الصوت بيرد على
                                      // نفسه. الصوت بيتعرّف بصوته وموجته ووقته، خلاص.
                                      // الرسالة المتمسوحة مالهاش اقتباس: واتساب بيشيل صندوق
                                      // الرد مع المحتوى. من غير الشرط ده الفقاعة كانت بتفضل
                                      // بتوري اسم صاحب الرسالة الأصلية ونوعها («صورة») فوق
                                      // «تم حذف هذه الرسالة» — يعني المستخدم بيعرف إن اللي
                                      // اتمسح صورة، والاسم بيفضل ظاهر.
                                      if (message.replyTo != null &&
                                          !message.isVoice &&
                                          !message.isDeleted)
                                        _replyQuote(message),
                                      if (message.isForwarded)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              bottom: Space.u3),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Icon(
                                                Icons.forward_rounded,
                                                textDirection:
                                                    TextDirection.rtl,
                                                size: 13,
                                                color: context
                                                    .colors.textSecondary,
                                              ),
                                              const SizedBox(width: Space.u4),
                                              Text(
                                                'تم التحويل',
                                                style: TextStyle(
                                                  fontSize:
                                                      11, // design-lint: ok — حجم شارة صغيرة مش من مقياس النص
                                                  fontStyle: FontStyle.italic,
                                                  color: context
                                                      .colors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      Padding(
                                        padding: (barePhoto || bareDoc)
                                            ? EdgeInsets.zero
                                            : const EdgeInsetsDirectional
                                                .symmetric(
                                                horizontal:
                                                    5), // design-lint: ok (حشوة النص 5 + 4 = 9)
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            // التصنيف الحقيقي: أي صف معاه pack_id هو ملصق، حتى لو نوعه
                                            // في الداتابيز 'voice' — ده صف خربان، ومكانه مش زرار تشغيل.
                                            if (message.looksLikeSticker)
                                              _stickerBubble(message),
                                            if (message.isImage)
                                              _imageBubble(
                                                message,
                                                overlay: barePhoto
                                                    ? _photoMeta(message,
                                                        mine: mine)
                                                    : null,
                                              ),
                                            // الفيديو بياخد الفقاعة قبل الملف: نوعه 'file' بس الـ mime
                                            // بيقول إنه فيديو، وليه مشغل بدل أيقونة مرفق.
                                            if (message.isVideo)
                                              // التحديد المتعدد: المشغّل جواه onTap خاص بيه، فبنلفّه
                                              // عشان الدوس يحدد بدل ما يشغّل الفيديو.
                                              _SelectableMedia(
                                                selecting: _selecting,
                                                onTap: () =>
                                                    _toggleSelection(message),
                                                child: VideoBubble(
                                                  message: message,
                                                  // لو النسخة اللي في الواجهة ناقصة، الفقاعة بتجيب الصف
                                                  // الحقيقي من الداتابيز بدل ما تعرض «جرّب تاني».
                                                  resolveMessage: () => widget
                                                      .repository
                                                      .fetchMessage(
                                                    chatId: widget.chat.id,
                                                    messageId: message.id,
                                                  ),
                                                ),
                                              ),
                                            if (message.isFile &&
                                                !message.isVideo)
                                              _pendingImages
                                                      .containsKey(message.id)
                                                  ? _pendingFileBubble(message)
                                                  : _fileBubble(
                                                      message,
                                                      flush: bareDoc,
                                                      meta: bareDoc
                                                          ? _meta(message,
                                                              mine: mine)
                                                          : null,
                                                    ),
                                            if (message.isVoice)
                                              _voiceBubble(message, mine: mine),
                                            // استطلاع رأي: السؤال والخيارات والنسب في فقاعة واحدة،
                                            // والوقت والتكات في سطرها الأخير. المحذوف بيقع على مسار
                                            // النص العادي (يعرض «تم حذف هذه الرسالة»).
                                            if (message.isPoll &&
                                                !message.isDeleted)
                                              PollBubble(
                                                poll: _polls[message.id],
                                                mine: mine,
                                                now: widget.repository.now,
                                                meta:
                                                    _meta(message, mine: mine),
                                                busy: _pollBusy
                                                    .contains(message.id),
                                                onVote: (String optionId) =>
                                                    unawaited(_votePoll(
                                                        message, optionId)),
                                                onViewVotes: () => unawaited(
                                                    _openPollVoters(message)),
                                              ),
                                            // الفيديو من غير تعليق: محتواه هو اسم الملف، وكان بيترسم
                                            // بخط أبيض كبير فوق المصغّرة. اسم الملف مش محتاج يظهر خالص.
                                            if ((!message.isPoll ||
                                                    message.isDeleted) &&
                                                (!isMedia ||
                                                    _hasUserCaption(message)) &&
                                                !_isVideoNameOnly(
                                                    message)) ...<Widget>[
                                              _messageText(message, mine: mine),
                                              // مفيش كارت معاينة تاني هنا: `_messageText` بيرجّع الفقاعة
                                              // ومعاها الكارت جواها، فالنداء التاني كان بيرسم الكارت
                                              // مرتين تحت بعض في أي رسالة ميديا بتعليق فيه لينك.
                                            ],
                                            // سطر «وفّرت ٦٤٪» اتشال من الفقاعة: ده كلام للمطورين مش
                                            // للمستخدم، وكان بيبان تحت كل صورة مرسلة. الحجمين لسه
                                            // محفوظين في ميتاداتا الرسالة لو احتجناهم في شاشة تشخيص.
                                            // الرسالة الصوتية بتحط وقتها وتكاتها جوه صفها الرفيع، فممنوع
                                            // يتكرروا هنا بره الفقاعة.
                                            if (isMedia &&
                                                !message.isVoice &&
                                                !barePhoto &&
                                                !bareDoc &&
                                                // التعليق نفسه بيترسم بـ_meta جواه، فالسطر ده كان
                                                // بيطبع الوقت والتك مرتين تحت بعض.
                                                !_hasUserCaption(message))
                                              Padding(
                                                // 12: الوقت كان ملزوق في حرف الصورة من تحت.
                                                padding: const EdgeInsets.only(
                                                    top: Space.u12),
                                                child: Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerEnd,
                                                  // widthFactor: من غيره الـAlign بياخد أقصى عرض متاح،
                                                  // ففقاعة صورة 220 كانت بتتفرّد 320 وفاضل 100px فاضي.
                                                  // التعليق ده كان بيوصف الحل والسطر ناقص: على الويب
                                                  // الفقاعة كانت تفضل 520 مهما كان مقاس الفيديو.
                                                  widthFactor: 1,
                                                  child: _meta(message,
                                                      mine: mine),
                                                ),
                                              ),
                                            // العلامة آخر حاجة في الفقاعة: سطر حالة تحت الرسالة، مش
                                            // عنوان فوقها.
                                            if (_deleteFailed
                                                .contains(message.id))
                                              _deleteFailedMark(message),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )),
                  ),
                ))),
      ),
    );
  }

  /// الفراغ الجانبي اللي بيوسّط عمود المحادثة على الشاشات العريضة.
  /// أقصى عرض للعمود 800؛ أقل من كده مفيش فراغ.
  double _sideInset(BuildContext context) {
    const maxColumn = Layout.maxWidthChat;
    final width = MediaQuery.sizeOf(context).width;
    // أوسع من العمود: العمود بيتوسّط والباقي فراغ.
    if (width > maxColumn) return (width - maxColumn) / 2;
    // أضيق من العمود بس لسه تابلت/ديسكتوب (٦٠٠+): من غير حشو كان
    // الفقاعات بتلزق في حرف الشاشة على ٨٢٠×١١٨٠ — العمود بياخد العرض
    // كله والفقاعة عندها ١٢dp بس. حشو صغير بيفصلها عن الحرف.
    //
    // على الموبايل (أقل من ٦٠٠) مفيش تغيير خالص: المقاسات هناك متظبطة
    // على ٣٦٠/٣٢٠ بالظبط، وأي حشو زيادة بيضيّق الفقاعة بلا داعي.
    if (width >= Layout.webBreakpointMedium) return Space.u16;
    return 0;
  }

  /// بتجهّز ماكينة التسجيل مرة واحدة للشاشة.
  void _initVoiceRecorder() {
    if (!FeatureFlags.voiceLockAndPause) return;
    // على الويب مسجلنا: نوع التسجيل بيتأكد ببناء `MediaRecorder` نفسه،
    // لأن `isTypeSupported` بيرجّع true لنوع الباني بيرفضه، والتسجيل كان
    // بيفشل برسالة «المتصفح مش مدعوم» وهو سليم.
    final WebAudioRecorderAdapter? webRecorder =
        kIsWeb ? WebAudioRecorderAdapter() : null;
    final LazyRecordPackageAdapter? adapter =
        webRecorder == null ? LazyRecordPackageAdapter() : null;
    // على الويب مفيش ملفات: `record` بيسجل في الذاكرة وبيرجّع لينك `blob:`
    // بعد `stop()`، و`getTemporaryDirectory()` بيرمي هناك. فبنختار مخزن
    // الذاكرة ومسار وهمي على الويب بس — الموبايل زي ما هو بالظبط.
    final WebVoiceTempFileStore? webStore =
        kIsWeb ? WebVoiceTempFileStore() : null;
    _voiceWebStore = webStore;
    _voice = VoiceRecordController(
      recorder: webRecorder ?? adapter!,
      fileStore: webStore ?? const IoVoiceTempFileStore(),
      buildFilePath: (String localId) async {
        // المسار اللي بيتكتب هنا مش مستخدم على الويب (مفيش ملف يتكتب
        // فيه)، بس لازم يبقى فريد عشان يبقى مفتاح التسجيل في الذاكرة.
        if (webStore != null) return 'mem://$localId';
        final Directory dir = await getTemporaryDirectory();
        return '${dir.path}/$localId.m4a';
      },
      generateLocalId: () => 'voice_${DateTime.now().microsecondsSinceEpoch}',
      // إعداد المستخدم الحقيقي: economy/high من AppSettingsStore.
      isHighQuality: () =>
          AppSettingsStore.instance.bitrateMode.value == VoiceBitrateMode.high,
      onReadyToSend: _onVoiceReady,
      onQuickTapHint: () => setState(() => _voiceHint = true),
      onPermissionDenied: () => _toast(
        voiceProblemText(VoiceStartResult.denied),
      ),
      onRecorderError: (Object error) => _toast(_voiceRecorderError(error)),
    );
  }

  /// نص فشل المسجل.
  ///
  /// بيتصنّف زي `VoiceService` بالظبط: إذن مقفول، مفيش مايك، صيغة مش
  /// مدعومة، أو فشل عابر. قبل كده كل حاجة ما كانتش «unsupported» كانت
  /// بترد «جرّب تاني» — والإذن المقفول مش هيتحل بإعادة المحاولة.
  String _voiceRecorderError(Object error) => voiceRecorderErrorText(error);

  /// تسجيل جاهز من الماكينة: بيروح لنفس مسار رفع الصوت القديم بالظبط.
  void _onVoiceReady(RecordedVoicePayload payload) {
    final WebVoiceTempFileStore? webStore = _voiceWebStore;
    if (webStore != null) {
      unawaited(_sendWebVoice(webStore, payload));
      return;
    }
    final File file = File(payload.localPath);
    unawaited(
      _sendVoice(
        RecordedVoice(
          file: file,
          duration: Duration(milliseconds: payload.durationMs),
          size: payload.byteSize,
          // الموجة الحقيقية من الماكينة: ٤٨ رقم ٠..١٠٠ بيتحفظوا مع الرسالة،
          // فالمستقبِل يشوف شكل الصوت قبل ما ينزّل الملف.
          waveform: payload.waveformQuantized,
        ),
      ),
    );
  }

  /// تسجيل الويب: بايتس في الذاكرة، مفيش ملف.
  ///
  /// بنحوّلهم لنفس الحمولة اللي مسار الرفع بيعرفها ([RecordedVoice.bytes])،
  /// وبناخد النوع من المتصفح نفسه بعد شيل باراميتر الكوديك — الباكيت عنده
  /// قائمة أنواع صريحة.
  Future<void> _sendWebVoice(
    WebVoiceTempFileStore store,
    RecordedVoicePayload payload,
  ) async {
    VoiceBlob? blob;
    try {
      blob = await store.bytesOf(payload.localPath);
    } catch (_) {
      blob = null;
    }
    // البايتس بقت في الإيد: لينك الـblob المؤقت بيتشال على طول.
    unawaited(store.delete(payload.localPath));
    if (!mounted) return;
    if (blob == null || blob.bytes.isEmpty) {
      _toast('مش قادر أقرا التسجيل — جرّب تاني');
      return;
    }
    final ({String mime, String ext})? type = voiceUploadType(blob.mime);
    if (type == null) {
      // الباكيت بيرفض أنواع زي webm: بنقول للمستخدم إن المتصفح مش مدعوم
      // بدل ما نرفع ملف هيرجع «النوع مش مسموح».
      _toast('التسجيل مش متاح في المتصفح ده — جرّب كروم أو سفاري');
      return;
    }
    await _sendVoice(
      RecordedVoice.bytes(
        bytes: blob.bytes,
        name: '${payload.localId}.${type.ext}',
        duration: Duration(milliseconds: payload.durationMs),
        size: blob.bytes.lengthInBytes,
        mime: type.mime,
        waveform: payload.waveformQuantized,
      ),
    );
  }

  Future<void> _startRecording() async {
    // منتقي ملفات مفتوح: الضغطة التانية على نفس المكان ما تبدأش تسجيل.
    if (_recording || _picking) return;
    // كل ضغطة محاولة جديدة: بترفع الرقم (فالمحاولة القديمة تبقى قديمة)
    // وبتنشر حالة الانتظار في نفس الفريم، قبل أي await.
    final attempt = ++_micAttempt;
    setState(() => _startingRecording = true);
    // محاولة لسه شغالة: بنستنى نداها يخلص الأول. getUserMedia مش بتتنادى
    // مرتين في نفس الوقت.
    final inFlight = _micStartInFlight;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {
        // المحاولة اللي قبلها فشلت: دورنا
      }
    }
    // اتلغت أو الشاشة اتقفلت وهى مستنية: مش بنبدأ خالص.
    if (!mounted || attempt != _micAttempt) return;
    final job = _runMicStart(attempt);
    _micStartInFlight = job;
    try {
      await job;
    } finally {
      if (identical(_micStartInFlight, job)) _micStartInFlight = null;
    }
  }

  /// جسم محاولة البدء: إذن، ثم `getUserMedia`، ثم الحالة.
  ///
  /// كل نقطة بعد `await` بتتأكد إن المحاولة دي لسه هي الحالية؛ لو المستخدم
  /// لغى أو بدأ محاولة تانية، النتيجة بتترمى — ولو التسجيل بدأ فعلًا بيتقفل.
  Future<void> _runMicStart(int attempt) async {
    try {
      // إذن الميكروفون بيتطلب لحظة التسجيل، ومعاه شرح قصير أول مرة.
      final permission = await askForPermission(
        context,
        AppPermission.microphone,
        service: widget.permissionService,
      );
      // الإذن خلص والمحاولة اتلغت: مش بنبدأ تسجيل خالص.
      if (!mounted || attempt != _micAttempt) return;
      if (permission == PermissionOutcome.denied ||
          permission == PermissionOutcome.blocked) {
        final blocked = permission == PermissionOutcome.blocked;
        // على الويب مفيش «إعدادات تطبيق» تفتح إذن الميك — الإذن في
        // المتصفح نفسه، فبانر فيه الشرح و«فهمت» بدل توست مالوش طريق.
        if (kIsWeb) {
          setState(() => _micBlocked = true);
          return;
        }
        _toast(
          'محتاج إذن الميكروفون عشان تسجل',
          actionLabel: blocked ? 'الإعدادات' : null,
          onAction:
              blocked ? () => PermissionService.instance.openSettings() : null,
        );
        return;
      }
      final result = await VoiceService.instance.startDetailed();
      // التسجيل بدأ بس المحاولة دي اتلغت (أو الشاشة اتقفلت): بنقفله على طول
      // بدل ما الميك يفضل محجوز والشاشة مش بتقول إن فيه تسجيل.
      if (result == VoiceStartResult.ok &&
          (!mounted || attempt != _micAttempt)) {
        await VoiceService.instance.cancel();
        return;
      }
      if (!mounted || attempt != _micAttempt) return;
      if (result != VoiceStartResult.ok) {
        // أي ضغطة لازم يكون ليها رد فعل: قبل كده فشل getUserMedia (مفيش
        // ميك / الإذن مرفوض / الميك مشغول) كان بيعدي من غير أي رسالة.
        if (result == VoiceStartResult.unsupported) {
          setState(() => _voiceUnsupported = true);
        }
        _voiceProblem(result);
        return;
      }
      setState(() {
        _recording = true;
        _recSeconds.value = 0;
      });
      // مفيش مؤقّت عدّ هنا: `VoiceRecordController` هو اللي بيعدّ
      // (`elapsed` + `VoiceRecordState.limitReached`)، وهو اللي بيفرض السقف
      // (`VoiceTokens.maxRecordingMs`). مؤقّت تاني كان بيعدّ نفس الحاجة
      // لوحده — مصدرين للحقيقة، وواحد منهم بيوصل متأخر.
    } finally {
      // الانتظار خلص: بنقفل الشريط — بس لو المحاولة دي لسه هي الحالية،
      // عشان ما نقفلش شريط محاولة أحدث.
      if (mounted && attempt == _micAttempt && _startingRecording) {
        setState(() => _startingRecording = false);
      }
    }
  }

  Future<void> _cancelRecording() async {
    if (_startingRecording) {
      // لسه بنسأل على الإذن: مفيش تسجيل نشيله. بنرفع رقم المحاولة عشان أي
      // نتيجة ترجع بعد كده تترمى (ولو التسجيل بدأ فعلًا بيتقفل هناك)،
      // وبعدين بنقفل شريط الانتظار.
      _micAttempt++;
      setState(() => _startingRecording = false);
      return;
    }
    await VoiceService.instance.cancel();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recSeconds.value = 0;
    });
  }

  /// رسالة واضحة حسب سبب فشل بدء التسجيل.
  void _voiceProblem(VoiceStartResult result) {
    // النص في `voice_error_text.dart`: نفس النصوص بيستخدمها مسار الماكينة
    // (`_voiceRecorderError`)، فالحالتين ما يفترقوش في الكلام.
    final message = voiceProblemText(result);
    if (message.isEmpty) return;
    final canOpenSettings = result == VoiceStartResult.denied && !kIsWeb;
    _toast(
      message,
      actionLabel: canOpenSettings ? 'الإعدادات' : null,
      onAction: canOpenSettings
          ? () => PermissionService.instance.openSettings()
          : null,
    );
  }

  Future<void> _finishRecording() async {
    final clip = await VoiceService.instance.stop();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recSeconds.value = 0;
    });
    if (clip == null) {
      _toast('التسجيل قصير أوي — جرّب تاني');
      return;
    }
    await _sendVoice(clip);
  }

  Future<void> _sendVoice(RecordedVoice clip, {String? clientMsgId}) async {
    // الماكينة بتنده من `onReadyToSend`، وممكن تبلّغ بعد ما الشات يتقفل.
    if (!mounted || _sendingVoice) return;
    setState(() => _sendingVoice = true);
    // الـid بيتعمل مرة واحدة ويتقفل عليه في إعادة المحاولة: السيرفر بيمنع
    // التكرار على العمود ده، فلو المحاولة الأولى وصلت والرد ضاع، الإعادة
    // بترجّع نفس الصف بدل ما تطلع رسالة صوتية تانية.
    final String clientId = clientMsgId ?? newClientMessageId();
    _beginUpload(
      'الرسالة الصوتية',
      () => _sendVoice(clip, clientMsgId: clientId),
    );
    // على الويب التسجيل بيبقى بايتس في الذاكرة (مفيش ملف)، وعلى الموبايل
    // ملف في الكاش. الاتنين بيروحوا لنفس مسار الرفع.
    final bytes = clip.bytes;
    final file = clip.file;
    final media = bytes != null
        ? PickedMedia.fromBytes(
            bytes: bytes,
            name: clip.name,
            mime: clip.mime,
          )
        : PickedMedia(
            file: file!,
            name: clip.name,
            mime: clip.mime,
            size: clip.size,
          );
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        onProgress: _onUploadProgress,
      );
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: '',
        clientMsgId: clientId,
        type: 'voice',
        metadata: {
          ...media.toMetadata(path),
          // المدة بكسر عشري + بالملي: الثواني الصحيحة كانت بتقص 0.78 ث من
          // مقطع 5.78، والعداد كان بيوقف عندها.
          'duration': clip.duration.inMilliseconds / 1000,
          'duration_ms': clip.duration.inMilliseconds,
          if (clip.waveform != null) 'waveform': clip.waveform,
        },
        replyTo: _replyingTo?.id,
      );
      if (!mounted) return;
      _endUpload();
      setState(() {
        if (sent != null) _bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع أي إرسال خلص، حتى لو السيرفر رجّع null:
        // قبل كده كان بيفضل مفتوح والرسالة اللي بعده تطلع باقتباس مش مقصود.
        _replyingTo = null;
      });
      if (sent != null) {
        _schedulePostSendHousekeeping(
          includeRead: false,
          includeReactions: false,
        );
        await _discardTempAfterSend(file);
      }
    } catch (e) {
      if (!mounted) return;
      if (MediaService.isPermanentUploadError(e)) {
        _dismissUpload();
        _toast(MediaService.permanentUploadMessage(e));
        return;
      }
      if (isOfflineError(e) && file != null) {
        _dismissUpload();
        await _queueMedia(
          file: file,
          name: clip.name,
          mime: clip.mime,
          size: clip.size,
          isImage: false,
          text: '',
          type: 'voice',
          replyTo: _replyingTo?.id,
          extra: <String, dynamic>{
            'duration': clip.duration.inSeconds,
            if (clip.waveform != null) 'waveform': clip.waveform,
          },
        );
      } else {
        // على الويب مفيش ملف يتحفظ في الطابور، فبنعرض إعادة المحاولة.
        _failUpload('فشل رفع الرسالة الصوتية — ${AuthService.arabicError(e)}');
      }
    } finally {
      // الرد ما يفضلش معلّق بعد إرسال الصوت: كان بيسبق إنه يفضل متسجّل
      // فالرسالة الجديدة تطلع وفيها اقتباس مش مقصود.
      if (mounted) {
        setState(() {
          _sendingVoice = false;
          _replyingTo = null;
        });
      } else {
        _replyingTo = null;
      }
    }
  }

  Future<void> _toggleVoice(ChatMessage message) async {
    final path = message.attachmentPath;
    if (path == null) return;
    // الفويس بيتشغّل من الملف المحلي: أول مرة بيتنزّل، وبعدها فوري بدون نت.
    if (mounted) setState(() => _voiceLoadingPath = path);
    File? file;
    // على الويب مفيش ملفات على القرص أصلًا، فالبحث في الكاش بيفشل بعد ما
    // ياخد دورة كاملة لطلب لينك موقّع، وبعدها بنطلب لينك تاني — كل ده قبل
    // ما الصوت يبدأ. ده كان سبب التأخير بعد الدوس، فبنروح على اللينك
    // الموقّع مرة واحدة.
    if (!kIsWeb) {
      try {
        file = await MediaCache.instance.get(path);
      } catch (error, stack) {
        // شبكة أمان: MediaCache.get بتبلع أخطاء التنزيل وترجّع null، فالمسار
        // ده نادر — الفشل الحقيقي بيتغطى في الفرع اللي تحت.
        // قبل كده الخطأ كان بيتاكل في
        // unawaited، فالمستخدم بيدوس على التشغيل ومفيش أي رد خالص — لا صوت
        // ولا رسالة. دلوقتي بيقول له إيه اللي حصل، والسبب بيتسجل.
        CrashReporting.recordUnexpected(
          error,
          stack,
          reason: 'voice_download',
          stage: 'voice_download',
        );
        if (!mounted) return;
        setState(() => _voiceLoadingPath = null);
        _toast('الملف الصوتي مش راضي ينزل — جرّب تاني');
        return;
      }
    }
    if (mounted) setState(() => _voiceLoadingPath = null);
    String? url = file?.path;
    if (url == null && kIsWeb) {
      // على الويب مفيش ملفات على القرص (dart:io مش موجود)، فبنشغّل اللينك
      // الموقّع مباشرة. قبل كده الفويس على الويب كان بيقول «مش موجود على
      // السيرفر» والملف موجود فعلًا.
      final signed = await MediaService.instance.signedUrl(path);
      if (signed != null && signed.isNotEmpty) url = signed;
    }
    if (url == null) {
      // فشل صامت = المستخدم بيدوس ومفيش أي رد. لازم يعرف إن الملف مش
      // موجود على التخزين مش إن الزرار بايظ — والسبب المسجّل بيفرّق بين
      // «مش موجود» و«فشل تنزيل».
      final reason = MediaCache.instance.lastFailureFor(path);
      if (kDebugMode) {
        debugPrint('voice download failed: $path -> ${reason ?? 'unknown'}');
      }
      if (mounted) {
        // 404 من مسار التنزيل معناه «مش موجود» زي not_found بالظبط.
        final bool missing =
            reason == null || reason == 'not_found' || reason == 'http_404';
        _toast(missing
            ? 'الملف الصوتي مش موجود على السيرفر'
            : 'الملف الصوتي مش راضي ينزل — جرّب تاني');
      }
      return;
    }
    if (!mounted) return;
    final direct = kIsWeb && file == null;
    final VoiceTapAction action = voiceTapAction(
      sameMessage: _playingVoicePath == path && _playingVoiceUrl != null,
      playing: VoiceService.instance.isPlaying,
      paused: _voicePaused,
    );
    if (action == VoiceTapAction.pause) {
      // نفس الرسالة:
      // - شغالة: وقف مؤقت. الموضع بيفضل، ومفيش reset — الضغطة اللي بعدها
      //   بتكمّل من نفس النقطة (كان بينادي stopPlayback فبيرجع للأول).
      // - واقفة: كمّل من المكان اللي وقف عنده.
      await VoiceService.instance.pausePlayback();
      _stopVoiceTick();
      if (mounted) setState(() => _voicePaused = true);
      return;
    }
    if (action == VoiceTapAction.resume) {
      _voicePaused = false;
      _startVoiceTick();
      if (mounted) setState(() {});
      final resumed = direct
          ? await VoiceService.instance.play(_playingVoiceUrl!)
          : await VoiceService.instance.playFile(url);
      if (!resumed && mounted) {
        setState(() {
          _voicePaused = false;
          _playingVoiceUrl = null;
          _playingVoicePath = null;
        });
      }
      return;
    }
    // تشغيل جديد: الشريط بيرجع للصفر قبل أي رقم قديم، وإلا الفقاعة الجديدة
    // بتظهر على نسبة الرسالة اللي قبلها لحد ما أول نبضة توصل (كانت بتقف
    // عند ٤٥٪ وهي لسه ما بدأتش).
    _voiceClock.start();
    _voicePaused = false;
    // المدة المخزّنة أساس بس: العداد بياخد طول الملف الحقيقي من المشغل
    // أول ما يبقى معروف (شوف [_tickVoice]).
    _voiceTotal = message.voiceDuration;
    _voicePosition.value = Duration.zero;
    _startVoiceTick();
    setState(() {
      _playingVoiceUrl = url;
      _playingVoicePath = path;
    });
    final started = direct
        ? await VoiceService.instance.play(url)
        : await VoiceService.instance.playFile(url);
    if (!started) {
      // الملف المحلي ممكن يكون تالف، أو الصيغة مش مدعومة على الجهاز.
      // بنجرب اللينك الموقّع مباشرة قبل ما نقول للمستخدم إنها مش شغالة،
      // وقبل كده كان الفشل بيتاكل ومفيش أي رد على الدوس.
      final signed = await MediaService.instance.signedUrl(path);
      final played = (signed != null && signed.isNotEmpty)
          ? await VoiceService.instance.play(signed)
          : false;
      if (!played) {
        _stopVoiceTick();
        _voiceClock.reset();
        if (mounted) {
          setState(() {
            _playingVoiceUrl = null;
            _playingVoicePath = null;
          });
          final why = VoiceService.instance.lastPlaybackError;
          _toast(why == null || why.isEmpty
              ? 'الرسالة الصوتية مش بتشتغل على الجهاز ده'
              : 'مش بتشتغل: ${why.length > 90 ? why.substring(0, 90) : why}');
        }
        return;
      }
      // الاحتياطي شغّل اللينك الموقّع: الساعة تبدأ من الأول للرابط ده.
      _voiceClock.start();
      _voicePosition.value = Duration.zero;
    }
    // نهاية التشغيل بقت من حالة المشغل نفسها ([_onVoiceState])، مش من
    // فحص بعد ٨٠٠ مللي: just_audio بيسيب `playing = true` بعد نهاية المقطع
    // (الحالة بتبقى `completed`)، فالفحص القديم ما كانش بيلقط النهاية أبدًا،
    // والزرار والمؤشر بيفضلوا «شغّال» على آخر رقم للأبد.
  }

  String _durationLabel(int seconds) => formatVoiceDuration(seconds);

  /// فقاعة الرسالة الصوتية.
  ///
  /// الشكل والرسم كله في [ChatVoiceBubble]؛ هنا بس الحالات والحركات:
  /// المرفق اتشال ولا مش صوت، والرسالة دي هي اللي بتتشغّل ولا لأ.
  Widget _voiceBubble(ChatMessage message, {required bool mine}) {
    if (message.mediaExpired) {
      return _expiredMedia(
        'الرسالة الصوتية دي اتشالت لتوفير المساحة',
        Icons.volume_off_outlined,
      );
    }
    final path = message.attachmentPath;
    // نوع الرسالة في الداتابيز 'voice' بس الملف مش صوت (ملصق أو صورة
    // اتحفظوا بالنوع الغلط). زرار التشغيل هنا كنترول مالوش وجود — بياخد
    // 400 NoSuchKey ويفضل صامت.
    if (path == null || !message.isVoicePlayable) {
      return _expiredMedia(
        'المرفق ده مش صوت — مفيش حاجة تتشغّل',
        Icons.volume_off_outlined,
      );
    }
    // التحويل التلقائي مقفول والمقطع مش على الجهاز: مربع «نزّل» بالنوع
    // والحجم، بدل فقاعة صوت بتدوّر على الشبكة من غير ما المستخدم يطلب.
    _ensureMediaGate(message);
    final _ManualMediaState? manual = _manualMedia[message.id];
    if (manual != null) {
      return _manualMediaBox(
        message,
        manual,
        width: Sizes.voiceBubbleWidth,
      );
    }
    final c = AppChatColors.of(context);
    final playing = _playingVoicePath == path && _playingVoiceUrl != null;
    final Duration stored = message.voiceSeconds > 0
        ? Duration(seconds: message.voiceSeconds) // design-lint: ok
        : Duration.zero;
    // مدة المشغل الحقيقية أدق من ثواني الميتاداتا (بتتقرب لثانية، وبتختلف
    // عن طول الملف الفعلي)، فبنستخدمها للفقاعة اللي بتتشغّل لما تكون أطول.
    final Duration? realTotal = playing ? VoiceService.instance.duration : null;
    final Duration total = realTotal != null && realTotal > stored
        ? realTotal
        : (stored > Duration.zero
            ? stored
            : (VoiceService.instance.duration ?? Duration.zero));
    // المدة ووقت الرسالة بنفس ستايل الميتا بالظبط، وعلى خلفية الفقاعة نفسها.
    final Color onColor = mine ? c.outgoingBubble : c.incomingBubble;

    // صورة المرسل جوه الفقاعة للوارد بس، زي واتساب. الصادر مالوش صورة:
    // المستخدم عارف إنه هو اللي بعت.
    final Widget? voiceAvatar = VoiceSenderAvatar(
      badgeColor: mine ? c.outgoingBubble : c.incomingBubble,
      badgeIconColor:
          const Color(0xFF53BDEB), // design-lint: ok (لون مقيس من لقطة واتساب)
      child: UserAvatar(
        // الصادرة بتاخد صورة المرسل نفسه (المستخدم)، زي لقطة واتساب.
        uid: mine ? widget.me.id : message.senderId,
        name: widget.chat.nameOf(mine ? widget.me.id : message.senderId),
        path: widget.chat.avatarOf(mine ? widget.me.id : message.senderId),
        radius: Sizes.voiceAvatarSize / 2,
      ),
    );

    // ألوان الموجة من واتساب ٢٠٢٦ (مقيسة من لقطة المستخدم):
    // واردة: باهت #667781 ومتلوّن #53BDEB — صادرة: باهت #4F8A7E ومتلوّن #E9EDEF.
    final Color wavePlayed = mine
        ? const Color(0xFFE9EDEF)
        : const Color(0xFF53BDEB); // design-lint: ok (لون مقيس من لقطة واتساب)
    final Color wavePending = mine
        ? const Color(0xFF4F8A7E)
        : const Color(0xFF667781); // design-lint: ok (لون مقيس من لقطة واتساب)

    return ChatVoiceBubble(
      path: path,
      avatar: voiceAvatar,
      wavePlayed: wavePlayed,
      wavePending: wavePending,
      waveform: message.voiceWaveform,
      playing: playing && !_voicePaused,
      playingPath: playing ? _playingVoiceUrl : null,
      position: _voicePosition,
      seconds: message.voiceSeconds,
      total: total,
      meta: _meta(message, mine: mine),
      style: _metaStyle(c, mine: mine, onColor: onColor)
          .copyWith(fontSize: Sizes.voiceMetaTextSize),
      // المثلث بلون نص الفقاعة: مفيش دايرة وراه تدي تباين.
      playColor: mine ? c.outgoingText : c.incomingText,
      loading: _voiceLoadingPath == path,
      speed: VoiceService.instance.speed,
      onToggle: () => unawaited(_toggleVoice(message)),
      onSeek: (target) => unawaited(_seekVoice(target)),
      onCycleSpeed: () => unawaited(_cycleVoiceSpeed()),
    );
  }

  /// حالة المشغل الحقيقية: هي اللي بتقول «خلص» و«اتوقف».
  ///
  /// قبل كده كان فيه `await Future<void>.delayed(800ms)` وبعدها فحص
  /// `isPlaying`، وده ما كانش بيشتغل: just_audio بيسيب `playing = true`
  /// بعد نهاية المقطع (الحالة بتبقى `completed`)، فالزرار والمؤشر بيفضلوا
  /// «شغّال» للأبد على آخر رقم.
  void _onVoiceState(PlayerState state) {
    final bool wasPlaying = _voicePlaying;
    _voicePlaying = state.playing;
    _voiceState = state.processingState;
    if (state.processingState == ProcessingState.completed) {
      unawaited(_endVoicePlayback());
      return;
    }
    if (wasPlaying && !state.playing && _voiceTick != null) {
      // اتوقف من برّه (مكالمة، تطبيق تاني، سحب الأوديو فوكس): الشريط يقف
      // والفقاعة ترجع لزرار التشغيل بدل ما تفضل «بتشغّل».
      _stopVoiceTick();
      if (mounted) {
        setState(() {
          _playingVoiceUrl = null;
          _playingVoicePath = null;
        });
      }
    }
  }

  /// نهاية الرسالة: المشغل يتوقف فعلًا والشريط يرجع لأولها زي واتساب.
  Future<void> _endVoicePlayback() async {
    _stopVoiceTick();
    _voicePaused = false;
    // stop() مش pause(): بعد `completed` الـ`playing` لسه true، فالضغطة
    // الجاية على الزرار كانت هترجع من غير صوت.
    await VoiceService.instance.stopPlayback();
    _voiceClock.reset();
    _voicePosition.value = Duration.zero;
    if (mounted) {
      setState(() {
        _playingVoiceUrl = null;
        _playingVoicePath = null;
      });
    }
  }

  /// نهاية الرسالة للشريط: طول الملف الحقيقي من المشغل، وأطول من المدة
  /// المخزّنة لو دي أقصر.
  ///
  /// الـmetadata بتخزّن المدة كعدد صحيح (5 لملف 5.78 ث)، والسقف ده كان
  /// بيوقف التشغيل عند 5.0 والملف لسه فيه 0.78 — «بيقف قبل الآخر بـ12%».
  Duration _voiceEnd(VoiceService voice) {
    return voicePlaybackEnd(real: voice.duration, stored: _voiceTotal);
  }

  void _startVoiceTick() {
    _voiceTick?.cancel();
    _voiceTick = Timer.periodic(
      const Duration(milliseconds: 200), // design-lint: ok (نبضة عرض، مش حركة)
      (_) => _tickVoice(),
    );
  }

  void _stopVoiceTick() {
    _voiceTick?.cancel();
    _voiceTick = null;
  }

  /// نبضة الشريط: بتقرا الموضع الحقيقي من المشغل وبتحدّث النوتیفاير بس.
  void _tickVoice() {
    if (!mounted) return;
    final VoiceService voice = VoiceService.instance;
    final Duration before = _voicePosition.value;
    final Duration next = _voiceClock.tick(
      real: voice.position,
      playing: voice.isPlaying,
      state: _voiceState,
      speed: voice.speed,
      total: _voiceEnd(voice),
    );
    if (next != before) _voicePosition.value = next;
    // وصلنا آخر الرسالة والمشغل ما بعتش `completed` (سيناريو الويب):
    // بنقفل التشغيل بنفس مسار النهاية بدل ما الزرار يفضل «شغّال» والشريط
    // يعدّي آخر الرسالة.
    if (_voiceClock.reachedEnd && _voicePlaying) {
      unawaited(_endVoicePlayback());
    }
    if (kDebugMode) {
      // القياس اللي بيطلبوه: الرقم الحقيقي من المشغل مقابل المعروض.
      debugPrint('[voice-progress] real=${voice.position.inMilliseconds}ms '
          'shown=${before.inMilliseconds}->${next.inMilliseconds}ms '
          'state=${_voiceState.name} playing=${voice.isPlaying}');
    }
  }

  /// التنقل من الموجة: الشريط بيروح للمكان الجديد فورًا، وإلا الساعة ترجّعه
  /// لآخر رقم قديم لحد ما المشغل يبلّغ عن الـseek.
  Future<void> _seekVoice(Duration target) async {
    _voiceClock.seekTo(target);
    _voicePosition.value = target;
    await VoiceService.instance.seekTo(target);
  }

  /// 1x → 1.5x → 2x → 1x. السرعة بتتحفظ للمستخدم في الخدمة.
  Future<void> _cycleVoiceSpeed() async {
    final current = VoiceService.instance.speed;
    final index = VoiceService.speeds.indexOf(current);
    final next = VoiceService.speeds[(index + 1) % VoiceService.speeds.length];
    await VoiceService.instance.setSpeed(next);
    // زرار السرعة نفسه بيتغير، فالشات بيعيد الرسم (زي ما كان قبل التفكيك).
    if (mounted) setState(() {});
  }

  /// شريط تجهيز الفيديو بس هو اللي بيتبني مع كل نسبة تقدّم.
  Widget _videoJobBarSlot() {
    return ValueListenableBuilder<double?>(
      valueListenable: _videoJobProgress,
      builder: (BuildContext context, _, Widget? __) => _videoJobBar(),
    );
  }

  /// شريط تجهيز الفيديو: «بنجهّز الفيديو… ٤٠٪».
  ///
  /// الضغط بياخد وقت على فيديو كبير، والمستخدم لازم يعرف إن فيه شغل جاري
  /// مش إن التطبيق اتعلّق. النسبة بتتحرك مع تقدم البلاجن.
  Widget _videoJobBar() {
    final label = _videoJobLabel;
    if (label == null) return const SizedBox.shrink();
    final progress = (_videoJobProgress.value ?? 0).clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        right: Space.u20,
        left: Space.u20,
        bottom: context.spacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.movie_filter_outlined,
                  size: 14, color: context.colors.primary),
              const SizedBox(width: Space.u6),
              Expanded(
                child: Text(
                  '$label ${Ar.number(percent)}٪',
                  style: context.typography.meta
                      .copyWith(color: context.colors.textSecondary),
                ),
              ),
            ],
          ),
          SizedBox(height: context.spacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(context.radii.pill),
            child: LinearProgressIndicator(
              value: progress <= 0 ? null : progress,
              minHeight: 3,
              backgroundColor: context.colors.card,
              valueColor: AlwaysStoppedAnimation<Color>(context.colors.primary),
            ),
          ),
        ],
      ),
    );
  }

  /// بداية رفع: نسبة صفر، مفيش خطأ، وإعادة المحاولة متسجّلة.
  void _beginUpload(String label, Future<void> Function() retry) {
    if (!mounted) return;
    setState(() {
      _uploadLabel = label;
      _uploadError = null;
      _uploadRetry = retry;
    });
    _uploadProgress.value = 0;
  }

  /// رفع ناجح: الشريط يختفي.
  void _endUpload() {
    if (!mounted) return;
    setState(() {
      _uploadLabel = '';
      _uploadError = null;
      _uploadRetry = null;
    });
    _uploadProgress.value = null;
  }

  /// فشل رفع: الشريط بيفضل مكانه بزرار «إعادة المحاولة».
  void _failUpload(String message) {
    if (!mounted) return;
    setState(() => _uploadError = message);
    _uploadProgress.value = null;
  }

  /// إغلاق شريط الرفع الفاشل من غير إعادة محاولة.
  void _dismissUpload() {
    if (!mounted) return;
    setState(() {
      _uploadLabel = '';
      _uploadError = null;
      _uploadRetry = null;
    });
    _uploadProgress.value = null;
  }

  void _onUploadProgress(double value) {
    // شاشة المعاينة مفتوحة أثناء الرفع: بنمرّر نفس النسبة الحقيقية ليها.
    final preview = _previewProgress;
    if (preview != null) preview.value = value.clamp(0.0, 1.0);
    if (!mounted) return;
    // مفيش setState: النسبة بتتنشر على شريط الرفع بس، والمحادثة ما بتتبنيش
    // تاني مع كل chunk.
    _uploadProgress.value = value.clamp(0.0, 1.0);
  }

  Future<void> _retryUpload() async {
    final retry = _uploadRetry;
    if (retry == null) return;
    setState(() => _uploadError = null);
    _uploadProgress.value = 0;
    await retry();
  }

  /// شريط الرفع بس هو اللي بيتبني مع كل نسبة — مش الشاشة كلها.
  Widget _uploadBarSlot() {
    return ValueListenableBuilder<double?>(
      valueListenable: _uploadProgress,
      builder: (BuildContext context, _, Widget? __) => _uploadBar(),
    );
  }

  /// شريط الرفع: نسبة مئوية حقيقية، وعند الفشل زرار «إعادة المحاولة».
  ///
  /// السبينر القديم كان بيلف من غير ما يقول أي حاجة: مش عارف الملف بيتحرّك
  /// ولا واقف، وما كانش فيه طريق يجرّب تاني غير إنك تختار الملف من الأول.
  Widget _uploadBar() {
    final error = _uploadError;
    final progress = _uploadProgress.value;
    if (error == null && progress == null) return const SizedBox.shrink();
    // النسبة بقت جوه فقاعة الملف نفسها: شريط فوق الكومبوزر بيقول نفس
    // الحاجة مرتين وبياخد مساحة. واتساب ماعندهوش الشريط ده أصلًا.
    // لو الرفع مش ظاهر في الشات (رسالة صوتية مثلًا) أو فيه فشل محتاج
    // «إعادة محاولة»، الشريط بيفضل زي ما هو.
    if (error == null && _pendingImages.isNotEmpty) {
      return const SizedBox.shrink();
    }
    final percent = ((progress ?? 0) * 100).clamp(0, 100).round();
    final failed = error != null;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        right: Space.u20,
        left: Space.u20,
        bottom: context.spacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                failed ? Icons.error_outline : Icons.cloud_upload_outlined,
                size: 14,
                color: failed ? context.colors.danger : context.colors.primary,
              ),
              const SizedBox(width: Space.u6),
              Expanded(
                child: Text(
                  failed
                      ? error
                      // ١٠٠٪ معناها البايتات اتبعتت، وفاضل تأكيد
                      // السيرفر (media-verify). من غير النص ده الشريط
                      // يقف عند ١٠٠٪ ويبان كأن التطبيق اتعلّق.
                      : percent >= 100
                          ? 'بنتأكد من الملف على السيرفر…'
                          : 'بنرفع $_uploadLabel… ${Ar.number(percent)}٪',
                  style: context.typography.meta.copyWith(
                    color: failed
                        ? context.colors.danger
                        : context.colors.textSecondary,
                  ),
                ),
              ),
              if (failed && _uploadRetry != null)
                TextButton(
                  onPressed: _retryUpload,
                  child: const Text('إعادة المحاولة'),
                ),
              if (failed)
                IconButton(
                  tooltip: 'إغلاق',
                  iconSize: 18,
                  onPressed: _dismissUpload,
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          if (!failed) ...<Widget>[
            SizedBox(height: context.spacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(context.radii.pill),
              child: LinearProgressIndicator(
                value: (progress ?? 0) <= 0 ? null : progress,
                minHeight: 3,
                backgroundColor: context.colors.card,
                valueColor:
                    AlwaysStoppedAnimation<Color>(context.colors.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// بانر ثابت فوق الكومبوزر: مفيش نت / رسايل مستنية.
  ///
  /// قبل كده كان توست بيختفي بعد ثانيتين ومفيش أي أثر باقي، والمستخدم
  /// مكنش عارف هو offline ولا الرسالة ضاعت. البانر مربوط بعدد الطابور
  /// الحقيقي وبيختفي أول ما الطابور يفضى.
  Widget _outboxBar({required bool offline}) {
    final pending = _outboxCount;
    final failed = _outboxFailed;
    if (!offline && pending <= 0 && failed <= 0) {
      return const SizedBox.shrink();
    }
    return OutboxBar(
      failed: _outboxFailed,
      pending: _outboxCount,
      // الشريط كان بيقول «مستنية النت» على أي طابور، حتى والنت شغال
      // والرسايل بتتبعت بحد سرعة السيرفر (٣٠/دقيقة).
      offline: offline,
      onRetry: _retryFailedOutbox,
      onRetryPending: _retryOutboxNow,
    );
  }

  /// "جرّب تاني" اليدوي: بيصفّر الباك أوف ويحاول على طول.
  Future<void> _retryOutboxNow() async {
    if (!NetworkStatus.instance.isOnline) {
      _toast('لسه مفيش نت — أول ما يرجع هتتبعت لوحدها');
    }
    await Outbox.instance.makeDue(widget.chat.id);
    await _flushOutbox();
  }

  /// بعد رجوع الشبكة: تصفير الباك أوف ثم محاولة فورية.
  Future<void> _flushAfterReconnect() async {
    await Outbox.instance.makeDue(widget.chat.id);
    if (!mounted) return;
    await _flushOutbox();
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
      padding: EdgeInsets.symmetric(vertical: context.spacing.sm),
      child: Row(
        children: <Widget>[
          Expanded(
              child: Divider(
                  color:
                      context.colors.primary.withValues(alpha: Opacities.a45),
                  height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.u10),
            child: Text(
              'رسايل جديدة',
              style: context.typography.meta
                  .copyWith(color: context.colors.primary),
            ),
          ),
          Expanded(
              child: Divider(
                  color:
                      context.colors.primary.withValues(alpha: Opacities.a45),
                  height: 1)),
        ],
      ),
    );
  }

  Widget _typingBar() {
    final c = AppChatColors.of(context);
    final names = _typingNames;
    if (names.isEmpty) return const SizedBox.shrink();
    final text = names.length == 1
        ? '${names.first} بيكتب…'
        : '${Ar.number(names.length)} بيكتبوا…';
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        right: Space.u20,
        left: Space.u20,
        bottom: context.spacing.xs,
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: 12,
            color: c
                .online), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
      ),
    );
  }

  /// Enter على الويب = إرسال، Shift+Enter = سطر جديد.
  KeyEventResult _onComposerKey(FocusNode node, KeyEvent event) {
    if (!_enterSends) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final isEnter = key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (!isEnter) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isShiftPressed) {
      // سطر جديد مقصود: الحقل هيكتبه، والحارس تحت لازم يسيبه.
      _keepNewline = true;
      return KeyEventResult.ignored;
    }
    // تركيبة IME شغّالة (كيبورد عربي بيكتب جملة كاملة مرة واحدة): الـEnter
    // هنا جزء من تأكيد التركيبة مش أمر إرسال. الإرسال في اللحظة دي بياخد
    // النص اللي في المحرّك قبل ما التركيبة تتثبّت، فبيطلع حرف واحد بس.
    if (_input.value.composing.isValid) return KeyEventResult.ignored;
    if (_input.text.trim().isEmpty) return KeyEventResult.handled;
    _send();
    return KeyEventResult.handled;
  }

  /// شريط الكتابة: حقل كبسولة فيه الإيموجي يمين والمرفقات شمال، وزر دائري
  /// واحد برّه على الشمال، والشريط بيحترم مساحة الأمان تحت.
  /// المنشن: لما المستخدم يكتب @ في جروب، بنفتح قايمة أعضاء ونكمّل الاسم.
  ///
  /// بيتنادى من onChanged. بيرجع فورًا لو المحادثة مش جروب أو مفيش @ قبل
  /// المؤشر، فما بيأثرش على الكتابة العادية. القايمة بتتفلتر بالحروف اللي
  /// بعد @، والاختيار بيكمّل الاسم في مكان الـ@ اللي كتبه.
  bool _mentionPickerOpen = false;

  Future<void> _maybeOpenMentionPicker(String value) async {
    if (_mentionPickerOpen || !widget.chat.isGroup) return;
    final selection = _input.selection;
    if (!selection.isValid || !selection.isCollapsed) return;
    final caret = selection.baseOffset;
    if (caret < 0 || caret > value.length) return;

    final before = value.substring(0, caret);
    // البحث بعد @ بيقبل عربي كمان: أسماء العرض عربية، فلو حد كتب «@سا»
    // لازم القايمة تفتح وتفلتر. أسماء المستخدمين نفسها لاتيني، والتحويل
    // بيحصل عند الاختيار.
    final match = RegExp(r'(?<![\w@])@([^\s@]{0,32})$').firstMatch(before);
    if (match == null) return;

    final query = (match.group(1) ?? '').toLowerCase();
    final candidates = <ChatMemberInfo>[
      for (final m in widget.chat.members)
        if (m.userId != widget.me.id)
          if (query.isEmpty ||
              m.username.toLowerCase().startsWith(query) ||
              m.displayName.toLowerCase().contains(query))
            m,
    ];
    if (candidates.isEmpty) return;

    _mentionPickerOpen = true;
    final picked = await showAppDialog<ChatMemberInfo>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('منشن'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              for (final m in candidates.take(30))
                ListTile(
                  dense: true,
                  title: Text(
                    m.displayName.isEmpty ? m.username : m.displayName,
                  ),
                  subtitle: Text('@${m.username}'),
                  onTap: () => Navigator.of(dialogContext).pop(m),
                ),
            ],
          ),
        ),
      ),
    );
    _mentionPickerOpen = false;
    if (picked == null || !mounted) return;

    // النص ممكن يكون اتغيّر وقت القايمة مفتوحة (لصق أو حذف): منكتبش على
    // أساس نص قديم، بنرجع لو المؤشر بقى مش في مكانه.
    final current = _input.text;
    if (current.length < caret || !current.startsWith(before)) return;
    final replaced =
        current.replaceRange(match.start, caret, '@${picked.username} ');
    _input.value = TextEditingValue(
      text: replaced,
      selection: TextSelection.collapsed(offset: replaced.length),
    );
    _saveDraftSoon();
  }

  /// شريط الكتابة: الرسم كله في [ChatComposerBar]، وهنا بس الحالة والأفعال.
  Widget _composer({required bool focused}) {
    final Widget bar = _composerBar(focused: focused);
    final bool showHint = _voiceHint && !_sendingText;
    if (!_attachChips && !showHint && !_micBlocked) return bar;
    final Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // الترتيب من فوق: تلميح ← شرائح ← مربع الكتابة. مفيش تراكب.
        if (showHint) _voiceHintBanner(),
        if (_micBlocked) _micBlockedBanner(),
        if (_attachChips) _attachChipsRow(),
        bar,
      ],
    );
    return content;
  }

  /// تلميح التسجيل — بانر جوه الكومبوزر مش SnackBar عايم.
  /// بيقفل التلميح نهائي على الجهاز.
  Future<void> _dismissVoiceHint() async {
    _voiceHintTimer?.cancel();
    _voiceHintTimer = null;
    if (_voiceHint) setState(() => _voiceHint = false);
    _keepPinnedToBottom();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_voiceHintSeenKey, true);
    } catch (_) {
      // مفيش تخزين (اختبار/منصة غريبة): التلميح بيتقفل للجلسة دي بس.
    }
  }

  /// التلميح بيظهر **مرة واحدة في العمر**: أول فتح للشات لو المستخدم
  /// ماشافهوش قبل كده، أو أول نقرة سريعة على المايك.
  ///
  /// قبل كده مسار «أول فتح» ماكانش موجود خالص: `_voiceHint` بيبدأ false
  /// ومحدش بيخليه true غير `onQuickTapHint` (نقرة سريعة على المايك)،
  /// والدالة دي كانت بتقفل بس. يعني اللي بيدخل الشات أول مرة ومش بيدوس
  /// مايك كان عمره ما يشوف التلميح.
  Future<void> _loadVoiceHintSeen() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool seen = prefs.getBool(_voiceHintSeenKey) ?? false;
      if (!mounted) return;
      if (seen) {
        // شافه قبل كده: لو ظهر في اللحظة دي (نقرة سريعة سبقت قراءة
        // الـprefs) بيتشال.
        if (_voiceHint) setState(() => _voiceHint = false);
        return;
      }
      setState(() => _voiceHint = true);
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'chat.voiceHintSeen');
      }
      // مفيش تخزين: نسيب التلميح زي ما هو.
    }
  }

  /// التلميح بيقفل لوحده بعد ٨ ثواني: هو مساحة محجوزة فوق شريط الكتابة،
  /// وحجزه للأبد معناه إن آخر رسالة تفضل مقصوصة لحد ما المستخدم يقفله.
  void _armVoiceHintTimer() {
    _voiceHintTimer?.cancel();
    _voiceHintTimer = Timer(const Duration(seconds: 8), () {
      if (!mounted || !_voiceHint) return;
      unawaited(_dismissVoiceHint());
    });
  }

  /// لو المستخدم واقف عند آخر رسالة، ارتفاع الكومبوزر اللي اتغير (تلميح
  /// ظهر أو اتقفل) مايسيبش آخر فقاعة مقصوصة: بنرجّع القايمة للقاع.
  /// القايمة معكوسة فالقاع = offset صفر.
  void _keepPinnedToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (_farFromBottom.value) return;
      _scroll.jumpTo(0);
    });
  }

  Widget _voiceHintBanner() {
    // التلميح بيدخل نفسه بعد ٨ ثواني (أو لما المستخدم يقفل الشات).
    if (_voiceHintTimer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _voiceHint && _voiceHintTimer == null) {
          _armVoiceHintTimer();
        }
      });
    }
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u6,
        Space.u16,
        Space.u2,
      ),
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u12,
          vertical: Space.u8,
        ),
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(Corners.medium),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.mic_none,
                size: Sizes.iconSm, color: context.colors.textSecondary),
            const SizedBox(width: Space.u8),
            Expanded(
              child: Text(
                'اضغط مطوّلًا على المايك عشان تسجل',
                style: context.typography.meta,
              ),
            ),
            // مش TextButton: زر Material بيحرّك ستايل النص (lerp) بين
            // labelLarge بتاع الثيم والستايل العربي، والـlerp بين inherit
            // مختلفين بيرمي assertion في الاختبارات. InkWell بنص صريح
            // بيعمل نفس الحاجة من غير أي حركة على الستايل.
            InkWell(
              onTap: () => unawaited(_dismissVoiceHint()),
              borderRadius: BorderRadius.circular(Corners.small),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u8,
                  vertical: Space.u4,
                ),
                child: Text(
                  'فهمت',
                  style: context.typography.meta.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// بانر «المايك مقفول»: الشرح + «فهمت».
  Widget _micBlockedBanner() {
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u6,
        Space.u16,
        Space.u2,
      ),
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u12,
          vertical: Space.u8,
        ),
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(Corners.medium),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.mic_off_outlined,
                size: Sizes.iconSm, color: context.colors.textSecondary),
            const SizedBox(width: Space.u8),
            Expanded(
              child: Text(
                kIsWeb
                    ? 'الميكروفون مقفول. افتح قفل العنوان في المتصفح واسمح '
                        'بالميك، وبعدين جرّب تاني.'
                    : 'الميكروفون مقفول من إعدادات التطبيق. افتح الإعدادات '
                        'واسمح بالميك، وبعدين جرّب تاني.',
                style: context.typography.meta,
              ),
            ),
            // InkWell بنص صريح بدل TextButton: نفس سبب تلميح التسجيل
            // (الـlerp بين ستايلات inherit مختلفة بيرمي assertion).
            InkWell(
              onTap: () => setState(() => _micBlocked = false),
              borderRadius: BorderRadius.circular(Corners.small),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u8,
                  vertical: Space.u4,
                ),
                child: Text(
                  'فهمت',
                  style: context.typography.meta.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شرائح المرفقات (فريم ١٠٨): المعرض / ملفات وصوت / كاميرا — شرائح أفقية
  /// فوق مربع الكتابة، مش شيت من تحت.
  ///
  /// «المعرض» بيفتح صور وفيديو في منتقي واحد، و«كاميرا» بيسأل صورة ولا
  /// فيديو قبل ما يفتح.
  Widget _attachChipsRow() {
    void close() => _setAttachChips(false);

    return AttachSheet(
      // البندان اللي لسه مش مبنيين بيظهروا باهتين ومكتوب عليهم «قريبًا»
      // بدل ما يبقوا أزرار ميّتة: «استطلاع رأي» و«مناسبة» محتاجين نوع
      // رسالة جديد في `messages.type` (الأنواع الحالية: text/image/file/
      // voice/system/sticker) + جداول أصوات/ردود، وده شغل سيرفر مش شكل.
      // «مناسبة» لسه محتاجة نوع رسالة جديد؛ الاستطلاع جاهز (patch_172).
      comingSoon: const <AttachAction>{AttachAction.event},
      onSelected: (AttachAction action) {
        close();
        unawaited(_onAttachAction(action));
      },
    );
  }

  /// تنفيذ بند من ورقة المرفقات.
  ///
  /// كل بند هنا بيعمل حاجة حقيقية؛ اللي مش جاهز بيقول للمستخدم السبب بدل
  /// ما الضغطة تعدي من غير أي حاجة.
  Future<void> _onAttachAction(AttachAction action) async {
    switch (action) {
      case AttachAction.document:
        await _pickAndSend(image: false);
        break;
      case AttachAction.gallery:
        await _pickAndSendGallery();
        break;
      case AttachAction.camera:
        await _showCameraChooser();
        break;
      case AttachAction.audio:
        // نفس زرار المايك في الكومبوزر: التسجيل بيبدأ فورًا والشريط بيبان
        // مكان مربّع الكتابة.
        await _startRecording();
        break;
      case AttachAction.contact:
        await _sendContactCard();
        break;
      case AttachAction.sticker:
        await _createNewSticker();
        break;
      case AttachAction.poll:
        await _openCreatePoll();
        break;
      case AttachAction.event:
        _toast('المناسبات محتاجة تحديث للسيرفر — مش جاهزة بعد.');
        break;
    }
  }

  /// «جهة اتصال»: بنختار من دفتر الجهاز، والاسم والرقم بيتحطّوا في مربّع
  /// الكتابة كرسالة جاهزة.
  ///
  /// مش بيتبعت لوحده عن قصد: لو المستخدم كاتب حاجة في المربّع، الإرسال
  /// التلقائي كان هيبعت الاتنين في رسالة واحدة من غير ما يشوف. الكومبوزر
  /// الفاضي بقى بيتبعت على طول زي واتساب.
  Future<void> _sendContactCard() async {
    if (!widget.chat.canWrite) {
      _toast('انت قارئ في المجموعة دي — مش مسموح تبعت رسايل.');
      return;
    }
    final DeviceContactsResult? picked = await pickDeviceContact(context);
    if (!mounted || picked == null) return;
    if (picked.denied) {
      _toast('محتاج إذن جهات الاتصال عشان تبعت رقم من دفتر تليفونك');
      return;
    }
    if (picked.contacts.isEmpty) return;
    final DeviceContact contact = picked.contacts.first;
    final String name =
        contact.name.trim().isEmpty ? contact.phone : contact.name.trim();
    final String card = '$name\n${contact.phone}';
    final bool empty = _input.text.trim().isEmpty;
    _input.text = empty ? card : '${_input.text.trim()}\n$card';
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
    if (empty) {
      await _send();
    } else {
      _toast('جهة الاتصال جاهزة في مربّع الكتابة — ابعتها مع اللي كتبته');
    }
  }

  /// «ملصق جديد»: صورة من الجهاز بتتحوّل ملصق في «ملصقاتي» (نفس محرّر
  /// القص اللي بيطلع من عارض الصور).
  Future<void> _createNewSticker() async {
    if (kIsWeb) {
      // محرّر الملصق بيشتغل على ملف محلي (`File`)، والويب مالوش ملفات.
      _toast('إنشاء الملصقات من صورة على الموبايل بس');
      return;
    }
    PickedMedia? picked;
    try {
      picked = await MediaService.instance.pickImage();
    } catch (_) {
      _toast('مش قادر أفتح المعرض');
      return;
    }
    if (picked == null || !mounted) return;
    final File? file = picked.localFile;
    if (file == null) {
      _toast('مش قادر أجهّز الصورة');
      return;
    }
    final CreatedSticker? created =
        await Navigator.of(context).push<CreatedSticker>(
      AppPageRoute<CreatedSticker>(
        builder: (_) => StickerEditorScreen(image: file),
      ),
    );
    if (!mounted || created == null) return;
    _toast(
        'اتحفظ في «${StickerEditorScreen.myStickersPackName}» — هتلاقيه في لوحة الملصقات');
  }

  Widget _composerBar({required bool focused}) {
    return ChatComposerBar(
      canWrite: !_leftGroup &&
          widget.chat.canWrite &&
          !_otherBlocked &&
          !_adminsOnlyForMe,
      cannotWriteText: _leftGroup
          ? 'انت مش عضو في المجموعة دي — مش هتقدر تبعت رسايل.'
          : _otherBlocked
              ? 'مش هتقدر تبعت رسالة لحد حظرته — الغِ الحظر الأول.'
              : _adminsOnlyForMe
                  ? 'المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.'
                  : null,
      recording: _recording,
      startingRecording: _startingRecording,
      controller: _input,
      focusNode: _composerFocus,
      focused: focused,
      sideInset: _sideInset(context),
      enterSends: _enterSends,
      sendingMedia: _sendingMedia,
      sendingText: _sendingText,
      sendingVoice: _sendingVoice,
      voiceUnsupported: _voiceUnsupported,
      recordingLabel: 'بنسجل ${_durationLabel(_recSeconds.value)}',
      // العدّاد الحيّ: الكومبوزر بيسمعه ويبني سطر التسجيل بس كل ثانية.
      recordingSeconds: _recSeconds,
      recordingLabelBuilder: (int seconds) =>
          'بنسجل ${_durationLabel(seconds)}',
      recordingLimitLabel:
          '${Ar.number(VoiceService.maxRecording.inMinutes)} دقايق بالكتير',
      onKeyEvent: _onComposerKey,
      onChanged: (value) {
        // حارس تاني لو المتصفح كتب السطر الجديد قبل ما يوصلنا المفتاح:
        // نشيله ونبعت بدل ما الفقاعة تبقى فاضية بسطر.
        if (_keepNewline) {
          _keepNewline = false;
        } else if (_enterSends &&
            value.endsWith('\n') &&
            !_input.value.composing.isValid) {
          final text = value.substring(0, value.length - 1);
          _input.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
          _send();
          return;
        }
        // أول حرف = تفاعل: التلميح بيمشي (زي أي كنترول تاني في الكومبوزر).
        if (_voiceHint) unawaited(_dismissVoiceHint());
        _signalTyping();
        _saveDraftSoon();
        unawaited(_maybeOpenMentionPicker(value));
      },
      onSend: _send,
      onStartRecording: () => unawaited(_startRecording()),
      onCancelRecording: () => unawaited(_cancelRecording()),
      onFinishRecording: () => unawaited(_finishRecording()),
      onOpenStickers: _openStickerPicker,
      onOpenAttachments: _toggleAttachments,
      onOpenCamera: () {
        unawaited(_dismissVoiceHint());
        unawaited(_capturePhoto());
      },
      voice: FeatureFlags.voiceLockAndPause ? _voice : null,
    );
  }

  /// بيتأكد إنك لسه عضو، وبيقفل الكومبوزر لو لأ.
  ///
  /// الخروج من مجموعة ممكن يحصل من شاشة المعلومات، أو من منيو الشات، أو من
  /// جهاز تاني — والاعتماد على نتيجة `pop(true)` وحدها كان بيخلّي الكومبوزر
  /// شغال لما المسار يختلف (شاشة معلومات جوه مسار تاني، أو خروج من جهاز
  /// تاني). السؤال بيتبني على `chat_members` نفسها، مش على نتيجة تنقّل.
  Future<void> _verifyMembership() async {
    if (_leftGroup || !widget.chat.isGroup) return;
    bool member;
    try {
      member = await widget.repository.isMember(widget.chat.id);
    } catch (_) {
      // شبكة أو صلاحيات: مش دليل على خروج، فمنقفلش الشات بالغلط.
      return;
    }
    if (!mounted || member) return;
    // نفس مسار الطرد بالحرف، مش نصه: القايمة اللي في الذاكرة بتتفضى كمان،
    // مش القرص بس. الفتح من إشعار أو لينك على مجموعة اتطردت منها كان
    // بيمسح الكاش من القرص ويسيب رسايلها معروضة على الشاشة.
    _sub?.cancel();
    _sub = null;
    setState(() {
      _leftGroup = true;
      _bySeq.clear();
      _fresh.clear();
    });
    _revokeAccess();
    unawaited(purgeLeftChat(chatId: widget.chat.id, uid: widget.me.id));
    _toast('انت مش عضو في المجموعة دي — الكومبوزر اتقفل.');
    // وبيتقفل زي الطرد: محادثة مش عضو فيها مالهاش معنى مفتوحة، ولو مقدرناش
    // (راوت جذري) الشاشة بتفضل بحالة «مش عضو» برسايل مفضية.
    _closeAfterLeave();
  }

  /// سجل المكالمات (فيه الفائتة كمان) للمحادثة دي.
  void _openCallHistory() {
    Navigator.of(context).push(AppPageRoute<void>(
      builder: (_) => CallHistoryScreen(
        chatId: widget.chat.id,
        peerId: _otherUid,
        peerName: widget.chat.titleFor(widget.me.id),
      ),
    ));
  }

  /// مكالمة صوتية مع الطرف التاني في المحادثة.
  void _startVoiceCall() {
    final uid = _otherUid;
    if (uid == null) return;
    // حارس تاني ورا إخفاء الزرار: بدل شاشة مكالمة بتفشل فورًا، بنقول السبب.
    if (_otherBlocked) {
      _toast(CallService.blockedCallText);
      return;
    }
    unawaited(VoiceCall.launch(
      context,
      chatId: widget.chat.id,
      peerId: uid,
      peerName: widget.chat.titleFor(widget.me.id),
      peerAvatar: widget.chat.avatarOf(uid),
    ));
  }

  /// شاشة معلومات المجموعة. لو المستخدم خرج منها (pop بـtrue) بنقفل
  /// المحادثة نفسها لأنه مش عضو فيها تاني.
  Future<void> _openGroupInfo() async {
    // الشاشة بترجّع `true` لو المستخدم خرج من الجروب، أو `String` (رسالة
    // اتاختارت من بحث معلومات المجموعة) — والاتنين مش نفس الحاجة.
    final Object? result = await Navigator.of(context).push<Object?>(
      AppPageRoute<Object?>(
        builder: (_) => GroupInfoScreen(
          repository: widget.repository,
          chat: widget.chat,
          me: widget.me,
        ),
      ),
    );
    if (!mounted) return;
    if (result is String && result.isNotEmpty) {
      // نتيجة بحث: نروح للرسالة في المحادثة (نفس مسار فتح المحادثة من
      // نتيجة بحث القايمة).
      unawaited(_jumpToSeq(messageId: result));
    }
    final left = result == true;
    if (left == true) {
      // خرجت من معلومات المجموعة: الشاشة بتتقفل، ولو مقدرتش (الشات مفتوح
      // كجذر من إشعار أو لينك) الكومبوزر بيتقفل ويقول إنك مش عضو.
      if (mounted) setState(() => _leftGroup = true);
      _revokeAccess();
      _closeAfterLeave();
      return;
    }
    // نتيجة الـpop مش المصدر: بنسأل العضوية، فلو خرجت من مسار تاني (منيو
    // العضو، شاشة معلومات متداخلة، جهاز تاني) الكومبوزر بيتقفل برضه.
    await _verifyMembership();
    // رجعت من معلومات المجموعة: يمكن الإعداد اتغيّر من هناك.
    unawaited(_refreshChatRow());
    unawaited(_refreshChatRow());
  }

  /// قياس بيكبر مع إعداد «حجم الخط» زي باقي الشات.
  ///
  /// الهيدر والكومبوزر كانوا بيقروا قياسات ثابتة (22px أيقونة، 46px زر،
  /// 40px أفاتار)، فالتكبير 2.0 كان بيكبّر الرسايل وبس.
  double _scaled(BuildContext context, double value, {double maxFactor = 2}) =>
      MediaQuery.textScalerOf(context)
          .scale(value)
          .clamp(value, value * maxFactor);

  /// أفاتار الهيدر — **بدون** نقطة الحضور.
  ///
  /// واتساب بيرسم نقطة «متصل» في قايمة المحادثات بس، مش في هيدر الشات.
  /// قبل كده كانت النقطة بتطلع جنب دايرة فاضية لما مفيش صورة، فتبان
  /// نقطة خضرا طايرة لوحدها.
  Widget _headerAvatar(AppChatColors c) {
    final uid = widget.chat.otherUid(widget.me.id);
    // الجروب: صورة الجروب (ومعاها التغيير المحلي). الفردية: صورة الطرف التاني.
    final path = widget.chat.isGroup
        ? (_photoChanged ? _photoOverride : widget.chat.photoUrl)
        : widget.chat.otherAvatar(widget.me.id);
    return SizedBox(
      width: _scaled(context, ChatHeaderMetrics.avatar, maxFactor: 1.2),
      height: _scaled(context, ChatHeaderMetrics.avatar, maxFactor: 1.2),
      // نفس الأفاتار في القايمة: الـHero بينقله من الصف للهيدر (جدول ٣).
      child: Hero(
        tag: 'chat_avatar_${widget.chat.id}',
        child: UserAvatar(
          uid: widget.chat.isGroup ? null : uid,
          chatId: widget.chat.isGroup ? widget.chat.id : null,
          isGroup: widget.chat.isGroup,
          name: widget.chat.titleFor(widget.me.id),
          path: path,
          radius: ChatHeaderMetrics.avatar / 2,
          // واتساب بيرسم نقطة «متصل» في قايمة المحادثات بس، مش في هيدر
          // الشات — رجعت `false` عن قصد بعد ما جربت ربطها بالحضور.
          online: false,
          onlineColor: c.online,
          onlineBorderColor: c.topBarBg,
        ),
      ),
    );
  }

  /// بنود قائمة ⋮ في المحادثة — ترتيب واتساب بالحرف (ب-١٠): مجموعات
  /// بخطوط فاصلة، وبندين عليهم قائمة فرعية (كتم الإشعارات، إضافة إلى القائمة).
  ///
  /// البنود اللي واتساب بيحطها ومش قابلة للتنفيذ عندنا متشالة مش مزيّنة:
  /// «إضافة إلى جهات الاتصال» (البروفايل مالوش رقم نضيفه لدفتر الجهات)،
  /// و«إرسال رابط المكالمة» و«مكالمة جماعية جديدة» (مفيش مكالمات جماعية
  /// ولا روابط مكالمات في التطبيق).
  List<PopupMenuEntry<String>> _chatMenuItems() => <PopupMenuEntry<String>>[
        _menuItem('info', 'معلومات جهة الاتصال'),
        _menuItem('search', 'بحث'),
        _menuItem('select', 'تحديد الرسائل'),
        const PopupMenuDivider(height: 1),
        _menuItem('mute', 'كتم الإشعارات', submenu: true),
        _menuItem('disappearing', 'الرسائل ذاتية الاختفاء'),
        _menuItem('theme', 'سمة الدردشة'),
        _menuItem(
          'favourite',
          ChatFavouritesStore.instance.contains(widget.chat.id)
              ? 'إزالة من المفضلة'
              : 'إضافة إلى المفضلة',
        ),
        _menuItem('list', 'إضافة إلى القائمة', submenu: true),
        const PopupMenuDivider(height: 1),
        _menuItem('export', 'تصدير الدردشة'),
        _menuItem(
          'archive',
          _flags.archived ? 'إعادة فتح الدردشة' : 'إغلاق الدردشة',
        ),
        const PopupMenuDivider(height: 1),
        // زيادة عندنا (مش في واتساب): لينك المحادثة. كان البند الوحيد اللي
        // بيوصله، وشيله كان هيخسّر المستخدم حاجة شغالة.
        _menuItem('copyLink', 'انسخ رابط المحادثة'),
        const PopupMenuDivider(height: 1),
        if (!_isSavedChat) _menuItem('report', 'الإبلاغ'),
        if (!widget.chat.isGroup)
          _menuItem('block', _otherBlocked ? 'إلغاء الحظر' : 'حظر'),
        // «مغادرة المجموعة» من قايمة المحادثة نفسها: كانت موجودة في
        // `case 'leave'` بس مفيش بند بيوصلها، فالطريق الوحيد للخروج كان
        // معلومات المجموعة ← الإعدادات ← مغادرة.
        //
        // «حذف المجموعة» مش مضاف: مفيش API ليه في `ChatRepository`
        // (`deleteChat` بتحذف المحادثة من عندي أنا، مش من عند الكل).
        // بعد المغادرة البند بيفضل ظاهر ويوّدي لحوار «تخرج من المجموعة؟»
        // لمجموعة خرجت منها خلاص — النداء التاني بيفشل من السيرفر.
        if (widget.chat.isGroup && !_leftGroup)
          _menuItem('leave', 'مغادرة المجموعة'),
        _menuItem('clear', 'مسح الدردشة'),
        _menuItem('deleteChat', 'حذف الدردشة'),
      ];

  /// بند قائمة نصّي بارتفاع ٤٠ (نفس بند قايمة المحادثات)، وبسهم على اللي
  /// له قائمة فرعية.
  PopupMenuItem<String> _menuItem(
    String value,
    String label, {
    bool submenu = false,
  }) =>
      PopupMenuItem<String>(
        // مفتاح ثابت لكل بند: التستات كانت بتدوّر على النص العربي، وأي تغيير
        // في صياغة الليبل كان بيكسرها من غير ما يكون فيه عيب منتج.
        key: ValueKey<String>('chat_menu_$value'),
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

  /// قائمة فرعية تحت زر ⋮ (زي «كتم الإشعارات ▸»). بترجّع اللي اتختار.
  Future<String?> _openChatSubmenu(
    String semanticLabel,
    List<PopupMenuEntry<String>> items,
  ) {
    final Size screen = MediaQuery.sizeOf(context);
    final double top = MediaQuery.paddingOf(context).top + Space.u48;
    return showAppMenu<String>(
      context: context,
      anchor: Rect.fromLTWH(screen.width - Space.u8 - 1, top - 1, 1, 1),
      semanticLabel: semanticLabel,
      items: items,
    );
  }

  /// «كتم الإشعارات ▸»: نفس مدد واتساب (٨ ساعات، أسبوع، دائمًا).
  Future<void> _openMuteSubmenu() async {
    final String? chosen = await _openChatSubmenu(
      'كتم الإشعارات',
      <PopupMenuEntry<String>>[
        if (!_flags.muted) ...<PopupMenuEntry<String>>[
          _menuItem('mute8', '٨ ساعات'),
          _menuItem('mute7', 'أسبوع'),
          _menuItem('muteForever', 'دائمًا'),
        ] else
          _menuItem('unmute', 'إلغاء الكتم'),
      ],
    );
    if (chosen == null || !mounted) return;
    await _chatMenu(chosen);
  }

  /// «إضافة إلى القائمة ▸»: القوائم المخصصة وعلامة على اللي المحادثة
  /// جواها، وبند «قائمة جديدة» في الآخر.
  Future<void> _openAddToListSubmenu() async {
    final ChatCustomListsStore store = ChatCustomListsStore.instance;
    await store.load();
    if (!mounted) return;
    final List<ChatCustomList> lists = store.lists.value;
    final String? chosen = await _openChatSubmenu(
      'إضافة إلى القائمة',
      <PopupMenuEntry<String>>[
        for (final ChatCustomList list in lists)
          PopupMenuItem<String>(
            value: 'list:' + list.id,
            height: 40, // design-lint: ok (ارتفاع بند قائمة واتساب)
            padding: const EdgeInsets.symmetric(horizontal: Space.u16),
            child: Row(
              children: <Widget>[
                Icon(
                  list.contains(widget.chat.id)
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
        _menuItem('new', 'قائمة جديدة'),
      ],
    );
    if (chosen == null || !mounted) return;
    if (chosen == 'new') {
      await _createListWithChat();
      return;
    }
    if (!chosen.startsWith('list:')) return;
    final String listId = chosen.substring('list:'.length);
    final ChatCustomList? list = store.byId(listId);
    if (list == null) return;
    final bool member = list.contains(widget.chat.id);
    await store.setMember(listId, widget.chat.id, !member);
    if (!mounted) return;
    _toast(member
        ? 'اتشالت من «' + list.name + '»'
        : 'اتضافت لـ«' + list.name + '»');
  }

  /// قائمة جديدة من جوّه المحادثة: الاسم بس، والمحادثة دي بتتحط جواها.
  Future<void> _createListWithChat() async {
    final String? name = await _askListName();
    if (name == null || !mounted) return;
    final ChatCustomList? created = await ChatCustomListsStore.instance
        .createWithChat(name, widget.chat.id);
    if (!mounted) return;
    _toast(created == null
        ? 'اكتب اسم للقائمة'
        : 'اتعملت «' + created.name + '» وضفت لها المحادثة');
  }

  /// حوار اسم القائمة (من غير controller: الحوار بيقفل بحركة، والـcontroller
  /// كان بيتشال قبل ما الـTextField يخلص رسم فينهار).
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
            child: const Text('إنشاء'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return null;
    return name;
  }

  /// «تصدير الدردشة»: بيكتب المحادثة نص (تاريخ + مرسل + رسالة) وينسخه.
  ///
  /// مفيش مشاركة ملف .txt: التطبيق مش فيه حزمة مشاركة ملفات، وزر بيفتح
  /// حاجة مش موجودة أسوأ من بند بيقول الحقيقة.
  Future<void> _exportChat() async {
    final List<ChatMessage> messages = _visible();
    if (messages.isEmpty) {
      _toast('مفيش رسايل تتصدّر');
      return;
    }
    final StringBuffer out = StringBuffer();
    out.writeln(widget.chat.titleFor(widget.me.id));
    DateTime? day;
    for (final ChatMessage message in messages) {
      final DateTime at = message.createdAt.toLocal();
      if (day == null ||
          day.year != at.year ||
          day.month != at.month ||
          day.day != at.day) {
        day = at;
        out.writeln();
        out.writeln('— ' + _exportDate(at) + ' —');
      }
      final String sender = message.senderId == widget.me.id
          ? 'أنا'
          : widget.chat.nameOf(message.senderId);
      final String body = message.isDeleted
          ? 'تم حذف هذه الرسالة'
          : (message.content.trim().isEmpty
              ? '[' + message.type + ']'
              : message.content.trim());
      out.writeln(_exportTime(at) + ' ' + sender + ': ' + body);
    }
    await Clipboard.setData(ClipboardData(text: out.toString()));
    if (mounted) _toast('اتنسخت المحادثة كنص');
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String _exportDate(DateTime at) =>
      at.year.toString() + '-' + _two(at.month) + '-' + _two(at.day);

  static String _exportTime(DateTime at) =>
      _two(at.hour) + ':' + _two(at.minute);

  /// «إغلاق الدردشة» = أرشفة شخصية: بتختفي من القايمة وبترجع من المؤرشفة.
  Future<void> _toggleArchiveChat() async {
    final bool archived = _flags.archived;
    try {
      await widget.repository.setChatArchived(widget.chat.id, !archived);
      await _loadFlags();
      if (!mounted) return;
      _toast(archived ? 'رجعت للقايمة' : 'اتقفلت — هتلاقيها في المؤرشفة');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// «إضافة إلى المفضلة» من قائمة المحادثة (نفس مخزن شريحة «المفضلة»).
  Future<void> _toggleFavouriteChat() async {
    await ChatFavouritesStore.instance.load();
    final bool was = ChatFavouritesStore.instance.contains(widget.chat.id);
    await ChatFavouritesStore.instance.toggle(widget.chat.id);
    if (!mounted) return;
    setState(() {});
    _toast(was ? 'اتشالت من المفضلة' : 'اتضافت للمفضلة');
  }

  /// «حذف الدردشة»: بتتشال للطرفين (RPC `delete_chat`)، وبعدها بنخرج من
  /// الشاشة لأن المحادثة مش موجودة.
  Future<void> _deleteChatEverywhere() async {
    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف الدردشة؟'),
        content: const Text('المحادثة هتتشال من عندك وعند الطرف التاني.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: context.colors.danger),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await widget.repository.deleteChat(widget.chat.id);
      if (!mounted) return;
      _toast('اتحذفت المحادثة');
      Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// قائمة خيارات المحادثة من هيدر AppHeader: الأزرار هناك أيقونة + دالة،
  /// فبنفتح نفس القائمة برمجيًا تحت الزرار.
  /// رابط المحادثة: على الموبايل سكيم بيفتح التطبيق، وعلى الويب رابط
  /// https بيفتح المحادثة في المتصفح.
  Future<void> _copyChatLink() async {
    // على الويب الرابط بيتبني من مسار التطبيق الشغال (`Uri.base`): النسخة
    // المنشورة بتشتغل تحت `/messenger-web/preview/`، والثابت `kWebAppUrl`
    // بيدّي لينك على `/messenger-web/` — نسخة قديمة بترمي الـhash وترجّع
    // القايمة بدل المحادثة.
    final link = kIsWeb
        ? webChatLink(webAppBaseUrlFrom(Uri.base), widget.chat.id)
        : 'messenger://chat/${widget.chat.id}';
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) _toast('اتنسخ رابط المحادثة');
  }

  Future<void> _openChatMenu() async {
    // المفضلة والقوائم محلية وبتتحمّل مرة واحدة: من غير التحميل، بند
    // «إضافة إلى المفضلة» بيظهر على محادثة متضافة فعلًا.
    await ChatFavouritesStore.instance.load();
    await ChatCustomListsStore.instance.load();
    if (!mounted) return;
    // `showAppMenu` بدل `showMenu`: نفس البنود ونفس مكانها تحت الزرار، بس
    // بخلفية معتمة وراها. `showMenu` بتفتح على خلفية شفافة، فاسم المحادثة
    // والرسايل ورا القائمة كانوا بيتقروا مع بنودها.
    final Size screen = MediaQuery.sizeOf(context);
    final double top = MediaQuery.paddingOf(context).top + Space.u48;
    final String? value = await showAppMenu<String>(
      context: context,
      anchor: Rect.fromLTWH(screen.width - Space.u8 - 1, top - 1, 1, 1),
      semanticLabel: 'خيارات المحادثة',
      items: _chatMenuItems(),
    );
    if (value != null) _chatMenu(value);
  }

  /// هل الطرف التاني متصل دلوقتي (بيتحكم في لون سطر الحالة).
  bool get _headerOnline {
    if (widget.chat.isGroup) return false;
    final uid = _otherUid;
    if (uid != null && _liveOnline.value.contains(uid)) return true;
    return _otherPresence.online;
  }

  /// سطر الحالة تحت الاسم في الهيدر.
  String get _headerSubtitle {
    // الرسائل المختفية فعّالة: الشريط بيقولها بدل آخر ظهور — نفس اللي
    // واتساب بيعمله.
    if (_disappearingSeconds > 0) {
      return 'الرسائل تختفي بعد ${disappearingLabel(_disappearingSeconds)}';
    }
    return widget.chat.isGroup
        // العربي مالوش «1 أعضاء»: واحد بياخد صيغة المفرد، والجمع من 3
        // لفوق، والاتنين «عضوان».
        // بعد المغادرة العدد القديم بيكدب (كنت لسه محسوب). الشات بيقفل،
        // ولو رجع بأي طريق الرقم لازم يبقى اللي بعده.
        ? groupMembersLabel(_visibleMemberCount)
        : _shortPresenceLabel;
  }

  /// أزرار الناحية التانية من الهيدر، بترتيب RTL: فيديو، تليفون، بحث، قائمة.
  List<AppHeaderAction> _conversationActions(AppChatColors c) {
    return <AppHeaderAction>[
      // زرار المكالمة بيظهر على كل المقاسات: كان بيتشال تحت 380dp،
      // فمابانش خالص على 360dp (جهاز المستخدم) — وده اللي سأل عليه.
      //
      // مش في محادثة محظورة: السيرفر بيرفض المكالمة بين المحظورين، فزرار
      // بيوعد بحاجة هتترفض أسوأ من زرار مش موجود. السبب مكتوب في شريط
      // الحظر فوق الرسايل.
      if (!widget.chat.isGroup && !_otherBlocked)
        AppHeaderAction(
          icon: Icons.call,
          tooltip: 'مكالمة صوتية',
          // واتساب بيرسم الهاندست أخضر وأيقونة الفيديو أبيض.
          color: CallTokens.callActionGreen,
          onPressed: _startVoiceCall,
        ),
      // البحث مش في الهيدر: واتساب بيحطّه في قائمة ⋮ (وهي موجودة تحت)،
      // وأيقونة زيادة في الهيدر كانت بتزحم من غير داعي.
      // زرار القائمة بيفضل ⋮ مهما كانت حالة الكتم. قبل كده كان بيتحول
      // لجرس مكتوم، فكان بيوعد بحاجة تانية غير اللي بيعملها — واتساب
      // بيسيب ⋮ وبتحط الجرس المشطوب جنب الاسم.
      AppHeaderAction(
        icon: Icons.more_vert,
        tooltip: 'خيارات المحادثة',
        onPressed: _openChatMenu,
      ),
    ];
  }

  /// زر إلغاء التحديد المتعدد (بيحل مكان الرجوع في هيدر التحديد).
  Widget _cancelSelectionButton(AppChatColors c) {
    return IconButton(
      tooltip: 'إلغاء التحديد',
      onPressed: () => setState(() {
        _selection.clear();
        _selectMode = false;
      }),
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(
        width:
            _scaled(context, ChatHeaderMetrics.actionTapTarget, maxFactor: 1.2),
        height:
            _scaled(context, ChatHeaderMetrics.actionTapTarget, maxFactor: 1.2),
      ),
      icon: Icon(Icons.close,
          size: ChatHeaderMetrics.actionIcon, color: c.topBarIcon),
    );
  }

  List<AppHeaderAction> _selectionActions(AppChatColors c) {
    // مفيش رسالة متحددة = الأزرار معطّلة: «نسخ» و«حفظ» و«حذف» كانوا
    // بنفس الشكل عند ٠ وعند ٢، والضغط عليهم كان بيرجع بتوست أو ما يعملش
    // حاجة من غير ما يبان إنهم مش جاهزين.
    final bool hasSelection = _selection.isNotEmpty;
    return <AppHeaderAction>[
      AppHeaderAction(
          icon: Icons.copy_all_outlined,
          tooltip: 'نسخ',
          enabled: hasSelection,
          onPressed: _copySelection),
      AppHeaderAction(
          icon: Icons.star_border,
          tooltip: 'حفظ',
          enabled: hasSelection,
          onPressed: _starSelection),
      AppHeaderAction(
          icon: Icons.delete_outline,
          tooltip: 'حذف',
          enabled: hasSelection,
          onPressed: _deleteSelection),
      if (widget.chat.isGroup)
        AppHeaderAction(
            icon: Icons.group_outlined,
            tooltip: 'الأعضاء',
            onPressed: _openGroupInfo),
    ];
  }

  /// هيدر المحادثة: مش AppBar — الترتيب والحشو والخط الفاصل محدّدين
  /// بالظبط، وفي RTL أول عنصر في الـ Row بيبقى أقصى اليمين.
  /// معامل تكبير الهيدر مع تكبير نص النظام (سقف 1.3 عشان الشريط ما يبقاش
  /// عملاق). سهم الرجوع وأزرار الهيدر بيكبروا معاه، زي ما كان قبل التوحيد.
  double get _headerScale {
    final double factor = MediaQuery.textScalerOf(context).scale(1);
    return factor.clamp(1.0, 1.3);
  }

  PreferredSizeWidget _header(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    final double top = MediaQuery.paddingOf(context).top;
    final bool selecting = _selecting;
    final String title = _titleOverride ?? widget.chat.titleFor(widget.me.id);
    return PreferredSize(
      preferredSize: Size.fromHeight(
        _headerScale * ChatHeaderMetrics.barHeight + top,
      ),
      // العنوان والبيّلة بس هما اللي بيتبنوا مع السكرول (قيمتين
      // ValueNotifier)، مش الشاشة.
      child: ValueListenableBuilder<double>(
        valueListenable: _scrollUpFade,
        builder: (BuildContext context, double fade, Widget? _) {
          return ValueListenableBuilder<String>(
            valueListenable: _topDay,
            builder: (BuildContext context, String day, Widget? __) {
              return ValueListenableBuilder<bool>(
                valueListenable: _dayPillHeld,
                builder: (BuildContext context, bool held, Widget? ___) {
                  // الحضور بيغيّر سطر الحالة ونقطة «متصل» — الهيدر بس هو
                  // اللي بيتبني مع الحدث، مش القايمة والكومبوزر.
                  return ValueListenableBuilder<Set<String>>(
                    valueListenable: _liveOnline,
                    builder: (BuildContext context, Set<String> _live,
                        Widget? ____) {
                      // بيّلة اليوم بتظهر طول ما المستخدم بيسكرول وتختفي بعد آخر
                      // حركة (زي واتساب). قبل كده كانت مربوطة بمسافة السكرول،
                      // فلو المستخدم ساب الشات وهو فوق، البيّلة كانت تفضل مكان
                      // اسم المحادثة للأبد — وده اللي كان بيخلي «اسم الشخص يختفي».
                      final bool showDay = held && day.isNotEmpty;
                      // البحث: الهيدر كله بيبقى شريط بحث — مش شيت فوق الشات.
                      if (_searchMode) return _searchBar();
                      return AppHeader(
                        // خلفية الهيدر = ورق الشات نفسه (من الـAPK: ?0x7f0409bc)، عشان
                        // الشريط يبان جزء من الورق مش طبقة فوقه.
                        color: c.topBarBg,
                        // العنوان والحالة بيدخلوا بحركة أول ما المحادثة تفتح (صف ٦).
                        animateTitle: true,
                        // وضع التحديد من غير أي رسالة متحدة كان بيكتب «٠ محدد» — رقم
                        // بيقول للمستخدم إن اختياره ضاع وهو لسه ما اختارش حاجة. الرقم
                        // بيظهر لما يكون فيه اختيار فعلًا، وقبله الهيدر بيطلب الاختيار.
                        title: !selecting
                            ? title
                            : _selection.isEmpty
                                ? 'اختر رسايل'
                                : '${Ar.number(_selection.length)} محدد',
                        // المحادثة المكتومة: جرس مشطوب صغير جنب الاسم، زي واتساب.
                        titleIcon: !selecting && _flags.muted
                            ? Icons.notifications_off_outlined
                            : null,
                        // بيّلة التاريخ بتحل مكان العنوان بالتدريج وهو بيسكرول لفوق.
                        titleWidget: selecting || !showDay
                            ? null
                            : _headerTitleFade(title, fade, day),
                        subtitle: selecting || showDay ? null : _headerSubtitle,
                        isOnline: selecting ? false : _headerOnline,
                        onBack: () => Navigator.of(context).maybePop(),
                        avatarWidget: selecting ? null : _headerAvatar(c),
                        // من غير السطر ده AppHeader بيرجع يرسم دايرة الحروف، فصورة
                        // المحادثة كانت بتقعد في نص هيدر التحديد بين «محدد» والأزرار.
                        initials: selecting
                            ? null
                            : widget.chat.titleFor(widget.me.id),
                        leading: selecting ? _cancelSelectionButton(c) : null,
                        onTitleTap: selecting
                            ? null
                            : (widget.chat.isGroup
                                ? _openGroupInfo
                                : _openContactProfile),
                        scale: _headerScale,
                        showDivider: true,
                        // المواصفة: هيدر المحادثة 56.
                        barHeight: ChatHeaderMetrics.barHeight,
                        actions: selecting
                            ? _selectionActions(c)
                            : _conversationActions(c),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  /// العنوان اللي بيتحوّل لبيّلة تاريخ: اسم المحادثة بيفقد شفافيته
  /// والبيّلة بتاخدها، على نفس السطر.
  Widget _headerTitleFade(String title, double fade, String day) {
    final TextStyle style = context.chatMessageText.copyWith(
      color: context.colors.textPrimary,
      fontWeight: FontWeight.w600,
    );
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: <Widget>[
        if (fade < 1)
          Opacity(
            opacity: 1 - fade,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: Space.u8,
              vertical: Space.u2,
            ),
            decoration: BoxDecoration(
              color: context.colors.card,
              borderRadius: BorderRadiusDirectional.circular(Radii.pill),
              border: Border.all(
                color: context.colors.border,
                width: Sizes.dividerThickness,
              ),
            ),
            child: Text(
              day,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.typography.badge.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// القايمة المعروضة اللي اتولدت آخر مرة، والمفتاح اللي اتولدت بيه.
  _ChatDisplay? _display;
  _DisplayKey? _displayKey;

  /// بيتزوّد مع كل تغيير على الرسايل **مش بيغيّر** الطول ولا الأطراف:
  /// تعديل نص، إرجاع رسالة بعد فشل حذف، تحديث حالة فقاعة محلية، أو تبديل
  /// مجموعة المحفوظين كلها. المفتاح الرخيص لوحده (الطول + أول/آخر seq)
  /// ما بيلقطش الحالات دي.
  int _displayEpoch = 0;

  /// مفتاح رخيص لكل حاجة بتأثر في [_computeDisplay]:
  ///
  /// - ثانية واحدة من الساعة: الرسايل اللي وقتها بيخلص بتتشال من [_visible]
  ///   بالوقت، والمفتاح الثابت كان هيخليها معروضة لحد التقليم (١٥ ثانية).
  /// - عدد الرسايل وأول/آخر seq: إضافة، حذف، تقليم، مسح.
  /// - المخفي/المحفوظ: بيغيّروا [_visible] من غير ما يغيّروا `_bySeq`.
  /// - التفاعلات: الألبوم بيفصل لما صورة عليها تفاعل.
  /// - الرسايل المؤقتة: بتتضاف فوق الكل.
  /// - [_displayEpoch]: الباقي (تعديل، إرجاع، حالة فقاعة).
  _DisplayKey _displayKeyNow() => (
        second: WallClock.now().millisecondsSinceEpoch ~/ 1000,
        count: _bySeq.length,
        first: _bySeq.isEmpty ? 0 : _bySeq.firstKey()!,
        last: _bySeq.isEmpty ? 0 : _bySeq.lastKey()!,
        hidden: _hidden.length,
        starred: _starred.length,
        reactions: _reactions.length,
        outgoing: _outgoing.length,
        epoch: _displayEpoch,
      );

  _ChatDisplay _displayNow() {
    final _DisplayKey key = _displayKeyNow();
    final _ChatDisplay? cached = _display;
    if (cached != null && _displayKey == key) return cached;
    final _ChatDisplay fresh = _computeDisplay();
    _display = fresh;
    _displayKey = key;
    return fresh;
  }

  /// الحساب نفسه (نفس اللي كان في [build] بالحرف).
  _ChatDisplay _computeDisplay() {
    ChatScreen.debugDisplayBuilds++;
    final List<ChatMessage> messages = _visible();
    // الرسايل المؤقتة فوق الكل ومثبتة مكانها: ترتيبها بوقتها المحلي،
    // مش بالـ seq المزيف. من غير كده رسالة مستنية كانت بتقفز فوق رسالة
    // وصلت في نفس اللحظة، والمستخدم يشوف ترتيب مش حقيقي.
    // المستنية لسه ما اتأكدتش من السيرفر: لو اتخفت (حذف عندي) بتتشال من
    // العرض هنا كمان، وإلا كانت ترجع تبان لحظة التأكيد.
    //
    // وحارس أخير على مستوى العرض: أي فقاعة مستنية ليها نسخة مؤكدة **محمّلة**
    // بتتشال. المسارات اللي بتشيلها (رد النداء، الإيكو الحي، مراجعة الطابور)
    // ممكن تتأخر فريم أو تفوتها دفعة، والمستخدم وقتها بيشوف الرسالة مرتين.
    // الفلترة هنا مش تكرار للمنطق: دي آخر خط قبل الرسم.
    final Set<String> loadedClientIds = <String>{
      for (final ChatMessage m in messages)
        if (m.clientMsgId != null) m.clientMsgId!,
    };
    final List<ChatMessage> pending = _outgoing
        .where((m) =>
            !_hidden.contains(m.id) &&
            !(m.clientMsgId != null && loadedClientIds.contains(m.clientMsgId)))
        .toList(growable: false)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final List<ChatMessage> reversed = <ChatMessage>[
      ...pending,
      ...messages.reversed,
    ];
    // ألبومات: الصور المتتالية المتوافقة بتتقسم لمجموعات من صورتين بترتيب
    // زمني، وكل صورة بتنتمي لمجموعة واحدة بالظبط. الحساب هنا مرة واحدة لكل
    // تغيير — لو اتحسب جوه itemBuilder كان صف ممكن يبقى «تاني صورة» و«قائد
    // مجموعة» في نفس الوقت، والصور تختفي.
    final Set<String> albumLeaders = <String>{};
    final Map<String, String> albumPartnerOf = <String, String>{};
    final List<ChatMessage> chrono = reversed.reversed.toList();
    for (int i = 0; i + 1 < chrono.length; i++) {
      final ChatMessage a = chrono[i];
      final ChatMessage b = chrono[i + 1];
      if (albumPartnerOf.containsKey(a.id)) continue;
      if (!_albumCompatible(a, b)) continue;
      albumLeaders.add(a.id);
      albumPartnerOf[b.id] = a.id;
      i++; // الصورة اللي بعدها بقت جزء من المجموعة
    }
    // مفتاح الصف ← ترتيبه في القايمة. findChildIndexCallback بيدور
    // على الصف بمفتاحه في O(1) بدل ما يلف على القايمة كلها.
    //
    // المفتاح **مش** `id`: الرسالة المتفائلة بتتعمل بـ`id: 'local-$clientMsgId'`
    // (شوف `_showPendingUpload`)، فلحظة تأكيدها الـid بيتغيّر لـUUID السيرفر
    // ⟹ المفتاح يتغيّر ⟹ Flutter يرمي الـElement والـState ويعيد بناء الصف.
    // ده كان بيوقّف مؤشر الصوت ويقفّز الشريط مع وصول أي رسالة جديدة.
    // `clientMsgId` ثابت من أول لحظة للتأكيد، فهو الهوية الصح للصف.
    //
    // الحماية: لو الرسالة المتفائلة والنسخة المؤكدة موجودين مع بعض في نفس
    // اللحظة، المفتاح هيتكرر — والـListView بيرمي «Duplicate keys». فبنسجّل
    // التكرار ونرجع لـ`id` الفريد في الحالة دي بس.
    final Map<String, int> indexByKey = <String, int>{};
    final Map<String, String> rowKeyById = <String, String>{};
    final Set<String> usedRowKeys = <String>{};
    for (int i = 0; i < reversed.length; i++) {
      final ChatMessage m = reversed[i];
      final String preferred = m.clientMsgId ?? m.id;
      final String rowKey =
          usedRowKeys.add('row-$preferred') ? 'row-$preferred' : 'row-${m.id}';
      usedRowKeys.add(rowKey);
      rowKeyById[m.id] = rowKey;
      indexByKey[rowKey] = i;
    }
    return _ChatDisplay(
      rows: reversed,
      albumLeaders: albumLeaders,
      albumPartnerOf: albumPartnerOf,
      indexByKey: indexByKey,
      rowKeyById: rowKeyById,
    );
  }

  Widget _scrollDownButton() {
    return TweenAnimationBuilder<double>(
      key: const ValueKey<String>('scroll-down-in'),
      tween: Tween<double>(begin: 0.8, end: 1),
      duration: context.motion.fast,
      curve: context.motion.emphasizedCurve,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: t, child: child),
      ),
      child: Container(
        width: Sizes.touchTargetMin,
        height: Sizes.touchTargetMin,
        decoration: BoxDecoration(
          color: context.colors.card,
          shape: BoxShape.circle,
          border: Border.all(color: context.colors.border),
          boxShadow: context.shadows.floating,
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              setState(() => _missedWhileAway = 0);
              _scrollToLatest();
            },
            child: Center(
              child: _missedWhileAway > 0
                  ? Badge.count(
                      count: _missedWhileAway,
                      backgroundColor: context.colors.primary,
                      textColor: context.colors.onPrimary,
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: Sizes.iconMd,
                      ),
                    )
                  : Icon(
                      Icons.keyboard_arrow_down_rounded,
                      semanticLabel: 'النزول لآخر الرسايل',
                      size: Sizes.iconMd,
                      color: context.colors.primary,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ChatScreen.debugBuildCount++;
    // أول ما الشات يبني (أو يعيد البناء) بنشوف الفيديو الباين ونشغّله صامت.
    _scheduleAutoplay();
    // بنفتكر آخر رسالة اترد عليها عشان شريط الرد ينطوي بمحتواه.
    if (_replyingTo != null) _lastReplyTarget = _replyingTo;
    // القايمة المعروضة + مجموعات الألبوم + خريطة الصفوف: كانت بتتحسب في
    // كل بناء (نسخة من [_visible]، وقلبها، ولفة ألبومات، وخريطة بمفتاح
    // نصي لكل صف). بقت محسوبة مرة وبتتجدّد بس لما حاجة بتأثر فيها تتغيّر
    // — شوف [_displayNow].
    final _ChatDisplay display = _displayNow();
    final List<ChatMessage> reversed = display.rows;
    // خط المحادثة: Noto Naskh Arabic المشحون في التطبيق، مش خط النظام —
    // عشان الشكل يبقى واحد على كل جهاز. التأثير على شجرة الشات بس.
    return KeyboardShortcutScope(
      bindings: _shortcutBindings(),
      child: Theme(
        data: AppFonts.withChatFont(Theme.of(context)),
        child: Scaffold(
          // الـFAB كان بيركب فوق زر الإرسال (89% منه) فالضغطة كانت بتنزل
          // القايمة بدل ما تبعت. بنرفعه فوق الكومبوزر بمسافة.
          appBar: _searchMode ? null : _header(context),
          body: Column(
            children: [
              if (_searchMode) _searchChrome(),
              // شريط «مفيش نت» الرفيع تحت الهيدر (صف ٤١).
              const OfflineStrip(),
              if (_error != null)
                Container(
                  width: double.infinity,
                  color: context.colors.danger.withValues(alpha: Opacities.a14),
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.u16, vertical: Space.u8),
                  child: Text(
                    _error!,
                    style: TextStyle(
                        fontSize: 12,
                        color: context.colors
                            .danger), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                  ),
                ),
              _pinnedBar(),
              _disappearingBar(),
              _blockedBar(),
              Expanded(
                // حالة زر النزول وحدها بتعيد بناء مساحة المحادثة عند تخطي العتبة،
                // لكن السهم نفسه طبقة فوق القائمة ولا يغيّر هندستها.
                child: ClipRect(
                  key: const ValueKey<String>('chat-results-clip'),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _farFromBottom,
                    builder: (BuildContext context, bool farFromBottom,
                            Widget? _) =>
                        reversed.isEmpty
                            ? Stack(
                                fit: StackFit.expand,
                                children: <Widget>[
                                  ChatWallpaperLayer(
                                    wallpaper: _wallpaper,
                                    store: _wallpapers,
                                  ),
                                  // لسه بنحمّل أول صفحة: هيكل فقاعات ساكن. «مفيش رسايل
                                  // لسه» ممنوعة قبل ما التحميل يخلص — على الويب أول صفحة
                                  // بتاخد ثواني، وكانت بتظهر غلط والمحادثة فيها رسايل.
                                  if (!_firstPageArrived || !_settled)
                                    const _ChatSkeleton()
                                  // فشل التحميل ومفيش رسايل: رسالة الفراغ بتقول
                                  // للمستخدم إن المحادثة جديدة، وده كذب — لازم يقول
                                  // إن فيه خطأ ويديله طريق يرجع يحاول.
                                  else if (_error != null)
                                    _ChatErrorState(
                                      message: _error!,
                                      onRetry: _retryLoad,
                                    )
                                  else
                                    Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          // المواصفة: الحالة الفاضية بأيقونة ذهبية.
                                          Icon(
                                            Icons.waving_hand_outlined,
                                            size: Sizes.iconXxl,
                                            color: context.colors.accentGold,
                                          ),
                                          SizedBox(height: context.spacing.sm),
                                          Text(
                                            'مفيش رسايل لسه — ابدأ الكلام',
                                            style: TextStyle(
                                              color:
                                                  context.colors.textDisabled,
                                            ),
                                          ),
                                        ],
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
                                  // القائمة تفضل على حشو u12؛ السهم طبقة فوق الرسائل
                                  // بدل ما نحجز له مساحة داخل هندسة السكرول.
                                  NotificationListener<
                                      ScrollMetricsNotification>(
                                    onNotification: _onScrollMetrics,
                                    child: ListView.builder(
                                      controller: _scroll,
                                      reverse: true,
                                      // 600px هامش بناء حوالين الشاشة: التمرير السريع
                                      // بيلاقي الصفوف جاهزة بدل ما يبنيها في اللحظة.
                                      scrollCacheExtent:
                                          const ScrollCacheExtent.pixels(600),
                                      // مفيش keepAlive: الصفوف اللي بره الشاشة بتتفك،
                                      // فالذاكرة مابتكبرش مع طول المحادثة.
                                      addAutomaticKeepAlives: false,
                                      // كل صف في RepaintBoundary: تمرير القايمة مش
                                      // بيعيد رسم غير الصفوف اللي بتتحرك.
                                      addRepaintBoundaries: true,
                                      // القايمة معكوسة: أول رسالة بتلزق تحت عند شريط
                                      // الكتابة، والمساحة الزايدة بتبقى فوق مش تحت.
                                      //
                                      // على الشاشات العريضة (1280) الرسايل كانت بتلزق في
                                      // جنب وتسيب ~1050px فراغ. عمود المحادثة محصور في
                                      // 800px ومتوسّط، والخلفية بتفضل بعرض الشاشة.
                                      // حشوة القائمة ثابتة عند u12؛ موضع السهم منفصل كـoverlay.
                                      // المواصفة: حشوة أفقية sm–md (12) ورأسية u12.
                                      padding: EdgeInsets.only(
                                        top: Space.u12,
                                        bottom: Space.u12,
                                        // هامش الفقاعة من حرف الشاشة: اللقطة 46px على
                                        // كثافة 3x = 15.3dp. الفقاعة نفسها عندها 12dp
                                        // هامش ناحية الشاشة، فالقايمة بتكمّل 3dp.
                                        left: Space.u3 + _sideInset(context),
                                        right: Space.u3 + _sideInset(context),
                                      ),
                                      // +1 لصف الكارت التجاري في آخر القايمة (فوق خالص
                                      // لأن القايمة معكوسة) — جوه المحادثة وبيتحرك مع
                                      // السكرول زي واتساب، مش درج.
                                      itemCount: reversed.length +
                                          (_businessPeer == null ? 0 : 1),
                                      findChildIndexCallback: (key) {
                                        if (key is! ValueKey<String>) {
                                          return null;
                                        }
                                        return display.indexByKey[key.value];
                                      },
                                      itemBuilder: (_, index) {
                                        final ChatMemberInfo? business =
                                            _businessPeer;
                                        if (business != null &&
                                            index == reversed.length) {
                                          return BusinessAccountCard(
                                            member: business,
                                            repository: widget.repository,
                                            blocked: _otherBlocked,
                                            onOpenProfile: _openContactProfile,
                                            onBlock: _toggleBlock,
                                          );
                                        }
                                        final message = reversed[index];
                                        final older =
                                            index + 1 < reversed.length
                                                ? reversed[index + 1]
                                                : null;
                                        final showDay = older == null ||
                                            !_sameDay(older.createdAt,
                                                message.createdAt);
                                        // «نفس المجموعة» = نفس المرسل + نفس اليوم + أقل
                                        // من دقيقتين بينهم. الشرط الزمني ناقص قبل كده،
                                        // فرسايل نفس الشخص المتباعدة كانت بتلزق ببعض.
                                        final sameSender = older != null &&
                                            older.senderId ==
                                                message.senderId &&
                                            message.createdAt
                                                    .difference(older.createdAt)
                                                    .inSeconds
                                                    .abs() <
                                                120;
                                        // الفاصل بيتحط مرة واحدة بالظبط: تحت آخر رسالة
                                        // قريتها، ولو اللي بعدها رسالة من غيري. قبل كده
                                        // الشرط كان بيتحقق مع كل رسالة قديمة، فكان بيطلع
                                        // 4 فواصل متتالية — حتى فوق رسايلي أنا.
                                        final newer = index > 0
                                            ? reversed[index - 1]
                                            : null;
                                        // ألبوم: الصورة الأقدم بترسم الاتنين، والأحدث
                                        // صفها بيبقى فاضي — فالصورتين بياخدوا صف واحد.
                                        final bool albumSecond = display
                                            .albumPartnerOf
                                            .containsKey(message.id);
                                        final bool albumFirst = display
                                            .albumLeaders
                                            .contains(message.id);
                                        final firstUnread = _firstUnreadSeq;
                                        final showUnreadDivider =
                                            firstUnread != null &&
                                                message.seq < firstUnread &&
                                                newer != null &&
                                                newer.seq >= firstUnread &&
                                                newer.senderId != widget.me.id;
                                        // مفتاح الصف على الودجت الخارجي: Flutter بيشوف
                                        // مفتاح العنصر اللي بيرجّعه itemBuilder، ومفتاح
                                        // BubbleEnter جوه، فمن غير المفتاح ده أي
                                        // findChildIndexCallback مستقبلي مش هيلاقي الصف.
                                        return KeyedSubtree(
                                          key: ValueKey<String>(
                                              display.rowKeyById[message.id] ??
                                                  'row-${message.id}'),
                                          child: Column(
                                            key: _messageAnchor(message),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (showDay)
                                                _daySeparator(message.createdAt,
                                                    message.id),
                                              if (message.type == 'system')
                                                _systemBubble(message)
                                              else if (albumSecond)
                                                const SizedBox.shrink()
                                              else if (albumFirst &&
                                                  newer != null)
                                                _albumRow(message, newer)
                                              else
                                                // الفقاعة بتتحاذى على حرف الشات من هنا:
                                                // الـColumn اللي فوق بيتمركز (crossAxisAlignment
                                                // الافتراضي center)، والـAlign جوه _bubble عنده
                                                // widthFactor:1 فبيتقّلص لعرض الفقاعة — النتيجة
                                                // إن الصف كله كان بيتوسّط الشاشة. الـAlign ده
                                                // بياخد العرض الكامل وبيحط الفقاعة على جهتها.
                                                Align(
                                                  alignment: (message
                                                                  .senderId ==
                                                              widget.me.id) ==
                                                          _ChatBubbleSide
                                                              .outgoingAtStart
                                                      ? AlignmentDirectional
                                                          .centerStart
                                                      : AlignmentDirectional
                                                          .centerEnd,
                                                  child: _bubble(
                                                    message,
                                                    firstInGroup:
                                                        showDay || !sameSender,
                                                    lastInGroup: newer ==
                                                            null ||
                                                        newer.senderId !=
                                                            message.senderId,
                                                    sameSenderGap:
                                                        !showDay && sameSender,
                                                  ),
                                                ),
                                              // القايمة معكوسة: الفاصل بيتحط **تحت** آخر رسالة
                                              // مقروءة، يعني فوق أول رسالة جديدة.
                                              if (showUnreadDivider)
                                                _unreadDivider(),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  if (farFromBottom)
                                    PositionedDirectional(
                                      end: Space.u12,
                                      bottom: Space.u12,
                                      child: _scrollDownButton(),
                                    ),
                                ],
                              ),
                  ),
                ),
              ),
              CollapsibleBar(
                visible: _replyingTo != null,
                child: _replyBar(target: _replyingTo ?? _lastReplyTarget),
              ),
              _videoJobBarSlot(),
              _uploadBarSlot(),
              // بانر الانقطاع بس هو اللي بيتبني لما الشبكة تتغير.
              ValueListenableBuilder<bool>(
                valueListenable: _online,
                builder: (context, online, _) =>
                    _outboxBar(offline: !online || _queuedOffline),
              ),
              // سطر «بيكتب…» هو اللي بيتبني لما حد يكتب، مش القايمة.
              ValueListenableBuilder<Map<String, DateTime>>(
                valueListenable: _typers,
                builder: (context, _, __) => CollapsibleBar(
                  visible: _typingNames.isNotEmpty,
                  child: _typingBar(),
                ),
              ),
              // مفتاح لقياس ارتفاع الشريط (الرسائل بتظهر فوقه).
              KeyedSubtree(
                key: _composerKey,
                // حد حقل الكتابة الذهبي بس هو اللي بيتبني مع التركيز.
                child: ValueListenableBuilder<bool>(
                  valueListenable: _composerFocused,
                  builder: (context, focused, _) => _composer(focused: focused),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// بيمسح اللينكات اللي فاتت صلاحيتها بس (المستخدم مش شايفها خلاص).
  void _pruneSignedUrls() {
    final DateTime now = DateTime.now();
    _signedUrls.removeWhere((_, media) => !media.expiresAt.isAfter(now));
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
        // نفس سقف الإرسال (`messages_content_len`). هنا القص عند الحد
        // مقبول: مفيش مكان لسطر خطأ في الحوار، والعدّاد العربي بيقول
        // الباقي، واللي بيلزق نص طويل بيشوف الرقم بدل ما يبعت ويفشل.
        maxLength: kMaxMessageChars,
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
  ImageStreamCompleter loadImage(
      _MessageImage key, ImageDecoderCallback decode) {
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

/// مفتاح حساب القايمة المعروضة: كل حاجة بتأثر في [_ChatDisplay] وممكن
/// تتغيّر من غير ما تتغيّر مفاتيح الرسايل نفسها.
typedef _DisplayKey = ({
  int second,
  int count,
  int first,
  int last,
  int hidden,
  int starred,
  int reactions,
  int outgoing,
  int epoch,
});

/// القايمة المعروضة جاهزة للرسم: الصفوف بترتيب العرض، ومجموعات الألبوم،
/// وخريطة مفتاح الصف ← ترتيبه.
class _ChatDisplay {
  const _ChatDisplay({
    required this.rows,
    required this.albumLeaders,
    required this.albumPartnerOf,
    required this.indexByKey,
    required this.rowKeyById,
  });

  final List<ChatMessage> rows;
  final Set<String> albumLeaders;
  final Map<String, String> albumPartnerOf;
  final Map<String, int> indexByKey;

  /// مفتاح صف القايمة لكل رسالة — ثابت عبر تأكيد الإرسال (شوف `_buildDisplay`).
  final Map<String, String> rowKeyById;
}

/// عدّ + اسم بصيغة عربية صح: ١ «يوم واحد»، ٢ «يومين»، ٣–١٠ «٤ أيام»،
/// ١١+ «١١ يوم».
///
/// نفس قاعدة [Ar.membersLabel]، ومكتوبة هنا لأن الأسماء اللي بنحتاجها
/// (يوم/شهر/سنة/رسالة/محادثة) مش كلها في `Ar`. اللي كان قبل كده
/// «قبل ١ يوم» و«قبل ٢ شهر» و«قبل ٢ سنة» — صيغ مكسورة في واجهة عربية.
String _countLabel(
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

/// شريط حالة الطابور اللي فوق الكومبوزر.
///
/// السبب والزرار كانوا على طرفي الشاشة (Text متمدّد + TextButton في الآخر):
/// على 1280 كان بينهم ~1150px، فالعين مش بتربط بينهم. بقوا مجموعة واحدة
/// متوسّطة بينهم 8-12px، والنص بيلفّ/يتقصّر لو الشاشة ضيقة.
class OutboxBar extends StatelessWidget {
  const OutboxBar({
    super.key,
    required this.failed,
    required this.pending,
    required this.onRetry,
    required this.onRetryPending,
    this.offline = false,
  });

  final int failed;
  final int pending;

  /// الشبكة واقعة فعلًا؟ لو لأ، الطابور بيتبعت دلوقتي (بحد سرعة السيرفر)،
  /// والنص لازم يقول كده بدل ما يقول «مستنية النت» والنت شغال.
  final bool offline;

  final VoidCallback onRetry;

  /// المستني مش مرفوض: محاولة فورية بعد تصفير الباك أوف.
  final VoidCallback onRetryPending;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        right: Space.u20,
        left: Space.u20,
        bottom: context.spacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (failed > 0)
            _row(
              context,
              icon: Icons.error_outline_rounded,
              color: context.colors.danger,
              label: 'السيرفر رفض ${_countLabel(
                failed,
                one: 'رسالة',
                two: 'رسالتين',
                few: 'رسايل',
                many: 'رسالة',
              )}',
              action: TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: context.spacing.sm),
                  minimumSize: const Size(0, Sizes.touchTargetMin),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('حاول تاني',
                    style: TextStyle(
                        fontSize:
                            12)), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
              ),
            ),
          if (pending > 0)
            _row(
              context,
              icon: Icons.cloud_off,
              color: context.colors.warning,
              label: '${_countLabel(
                pending,
                one: 'رسالة',
                two: 'رسالتين',
                few: 'رسايل',
                many: 'رسالة',
              )} ${offline ? 'مستنية النت' : 'بتتبعت دلوقتي'}',
              // المحاولة اليدوية للطابور المستني: من غيرها المستخدم مستني
              // الباك أوف لوحده ومفيش قدامه أي تصرف (كانت في الشريط القديم
              // وضاعت وقت توحيد الشريط).
              action: TextButton(
                onPressed: onRetryPending,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: context.spacing.sm),
                  minimumSize: const Size(0, Sizes.touchTargetMin),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('جرّب تاني',
                    style: TextStyle(
                        fontSize:
                            12)), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    Widget? action,
  }) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: Space.u6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.typography.meta.copyWith(color: color),
            ),
          ),
          if (action != null) ...<Widget>[
            SizedBox(width: context.spacing.sm),
            action,
          ],
        ],
      ),
    );
  }
}

/// زر إغلاق عارض الصور.
///
/// قبل كده كان IconButton عريان: من غير tooltip ولا Semantics، ومقاسه
/// أصغر من 48×48 (قارئ الشاشة كان بيسميه «زر» من غير وظيفة، والضغطة
/// كانت صعبة على الموبايل).
class MediaViewerCloseButton extends StatelessWidget {
  const MediaViewerCloseButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'إغلاق الصورة',
      child: Tooltip(
        message: 'إغلاق',
        // الاسم من الـSemantics فوق؛ من غير كده بيتقرا مرتين.
        excludeFromSemantics: true,
        child: SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            icon: Icon(Icons.close, color: context.colors.onMedia),
            onPressed: onPressed,
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              tapTargetSize: MaterialTapTargetSize.padded,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
  }
}

/// قرار إرسال الفيديو: الملف النهائي + المدة + الناتج المؤقت اللي يتمسح.
class _VideoSendChoice {
  const _VideoSendChoice({required this.media, this.duration, this.compressed});

  final PickedMedia media;
  final Duration? duration;
  final File? compressed;
}

/// ذيل الفقاعة: منحنى صغير على الزاوية السفلية الخارجية، بنفس لون الفقاعة،
/// مرسوم بره حدودها (مفيش قص على الحاوية).
/// فقاعة واتساب: الفقاعة والذيل مسار واحد، مش شكلين ملزوقين.
///
/// الطريقة القديمة (مثلث بيتـرسم جنب Container) بتسيب خط لحام 1px من
/// الـantialiasing على أندرويد. هنا الحواف والذيل بيتـرسموا في نفس الـPath
/// بـquadraticBezierTo، والذيل بيتعمل بالعكس الأفقي للـcanvas — فالوارد
/// والصادر متماثلين بالظبط ومستحيل يطلعوا غير متماثلين.
class _WhatsAppBubblePainter extends CustomPainter {
  const _WhatsAppBubblePainter({
    required this.color,
    this.tailSide = 0,
  });

  final Color color;

  /// ناحية الذيل: 0 = مفيش، -1 = ناحية البداية (يمين في RTL)، 1 = ناحية
  /// النهاية (شمال في RTL). الذيل زاوية ٦dp على الزاوية العليا من ناحية
  /// المرسل في أول فقاعة بالمجموعة — باقي الزوايا ١٨.
  final int tailSide;

  static const double _tailRadius = 6;

  /// مفيش ذيل: واتساب ٢٠٢٦ بيرسم فقاعة مستديرة على كل الزوايا. المستخدم
  /// طلب صريح: «مش عايز ذيل». قبل كده كان فيه مسار ذيل على أول رسالة في
  /// المجموعة، وكان بيطلع مثلث حاد مش زي واتساب.
  static const double _radius = Corners.medium;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double r = math.min(_radius, h / 2);
    final Paint fill = Paint()
      ..color = color
      ..isAntiAlias = true;

    // الزاوية العليا على ناحية المرسل بتاخد ٦dp، والباقي ١٨: ده «الذيل»
    // اللي واتساب بيرسمه من غير مثلث حاد.
    final double t = math.min(_tailRadius, r);
    final Radius sharp = Radius.circular(t);
    final Radius soft = Radius.circular(r);
    final RRect rr = tailSide < 0
        // البداية = يمين في RTL: الزاوية العليا اليمين.
        ? RRect.fromLTRBAndCorners(0, 0, w, h,
            topLeft: sharp, topRight: soft, bottomLeft: soft, bottomRight: soft)
        : tailSide > 0
            ? RRect.fromLTRBAndCorners(0, 0, w, h,
                topLeft: soft,
                topRight: sharp,
                bottomLeft: soft,
                bottomRight: soft)
            : RRect.fromLTRBR(0, 0, w, h, soft);
    final Path path = Path()..addRRect(rr);

    canvas.drawPath(path, fill);
  }

  @override
  bool shouldRepaint(_WhatsAppBubblePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.tailSide != tailSide;
}

/// علامة القراءة: مسارين بيتـرسموا بالكود، مش أيقونة من خط.
///
/// أيقونة الخط بتترسم على 12px وبعدها تتكبّر، فبتطلع خطين رفيعين ونقطة
/// غريبة — «شخبطة» مش صح. هنا المسار هندسي: نزلة قصيرة من فوق، وبعدها
/// طلعة طويلة، بنهايات وزوايا مدوّرة، وسُمك 1.4dp، ومثبّت على بكسلات
/// الجهاز عشان ما يطلعش blur.
/// هيكل تحميل لفقاعات المحادثة: بيظهر بدل الفراغ لحد ما أول صفحة توصل.
///
/// ساكن عن قصد (زي ChatListSkeleton): أنيميشن مالوش نهاية بيمنع
/// pumpAndSettle في التستات، والشكل لوحده كفاية إن المستخدم يفهم إن في
/// رسايل بتيجي — بدل ما يشوف «مفيش رسايل» وهي موجودة.
class _ChatSkeleton extends StatelessWidget {
  const _ChatSkeleton();

  /// عرض كل فقاعة كنسبة من عرض الشاشة، وارتفاعها من توكنز المسافات.
  static const List<double> _widths = <double>[
    0.62,
    0.45,
    0.55,
    0.38,
    0.58,
    0.42,
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.u16,
        vertical: Space.u24,
      ),
      // SingleChildScrollView(reverse) عشان لو الشاشة قصيرة (اختبارات،
      // شاشة صغيرة، كيبورد مفتوح) الـColumn ما يعملش RenderFlex overflow:
      // الفقاعات بتتقص من فوق بدل ما الاختبار يقع.
      child: SingleChildScrollView(
        reverse: true,
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          // stretch عشان الـAlign ياخد عرض الشاشة كامل ويقدر يحاذي.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var i = 0; i < _widths.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.u10),
                child: Align(
                  // نفس جهة الفقاعة الحقيقية: وارد/صادر بالتبادل.
                  alignment: i.isEven
                      ? AlignmentDirectional.centerStart
                      : AlignmentDirectional.centerEnd,
                  child: FractionallySizedBox(
                    widthFactor: _widths[i],
                    child: Container(
                      height: i.isEven ? Space.u64 : Space.u40,
                      decoration: BoxDecoration(
                        color: context.colors.skeletonBase,
                        borderRadius: BorderRadius.circular(Corners.large),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// زرار «⋮» بيظهر على hover بالماوس (الويب).
///
/// على الماوس مفيش ضغط مطوّل مضمون، والسحب مش طبيعي، فده المسار اللي
/// المستخدم بيلاقيه فورًا: بيفتح نفس قائمة الضغط المطوّل بالظبط.
///
/// بيقع في ركن الفقاعة العلوي من ناحية النهاية، جوه مساحة الهامش، فمش
/// بيزحزح أي حاجة ولا بيكسر مقاس الفقاعة.
class _BubbleHoverMenu extends StatefulWidget {
  const _BubbleHoverMenu({
    required this.enabled,
    required this.background,
    required this.onPressed,
    required this.child,
  });

  /// بيتفعّل على الويب بس؛ على الموبايل الضغط المطوّل هو المسار.
  final bool enabled;

  /// لون الفقاعة، عشان الزرار يبان على خلفيتها مش على النص.
  final Color background;

  final VoidCallback onPressed;
  final Widget child;

  @override
  State<_BubbleHoverMenu> createState() => _BubbleHoverMenuState();
}

class _BubbleHoverMenuState extends State<_BubbleHoverMenu> {
  bool _hovered = false;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    // على الموبايل: الفقاعة زي ما هي، من غير أي طبقة زيادة.
    if (!widget.enabled) return widget.child;
    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          widget.child,
          if (_hovered)
            // برّه الفقاعة نص قطر الزرار: جوه الفقاعة كان بيقعد فوق أول
            // كلمة (الركن العلوي من ناحية النهاية) فيغطي النص اللي
            // المستخدم بيقراه. الـStack بـClip.none والصف عنده هامش
            // 12/15، فالنص برّه الفقاعة بيتقري عادي.
            PositionedDirectional(
              top: -Space.u12,
              end: -Space.u12,
              child: Semantics(
                button: true,
                label: 'خيارات الرسالة',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: widget.onPressed,
                  child: Container(
                    width: Space.u28,
                    height: Space.u28,
                    decoration: BoxDecoration(
                      color: widget.background,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: context.colors.accentGoldBorder,
                        width: Sizes.borderWidth,
                      ),
                      // ظل خفيف: الزرار بقى طاير على حرف الفقاعة مش جواها.
                      boxShadow: context.shadows.floating,
                    ),
                    child: Icon(
                      Icons.more_vert,
                      size: Sizes.iconSm,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// توكن واحد لجهة الفقاعات في المحادثة: الصادر عند end والوارد عند start.
///
/// في العربي (RTL) end = شمال، فبتاعي بيقعد شمال والوارد يمين — زي واتساب
/// وتيليجرام بالعربي. في الإنجليزي (LTR) end = يمين، فبتاعي يمين. الاتجاه
/// بيتقلب لوحده مع Directionality، ومفيش أي Alignment مطلق في الفقاعات.
/// لو احتاج يتقلب، السطر ده لوحده.
abstract final class _ChatBubbleSide {
  static const bool outgoingAtStart = false;
}

class TickMark extends StatelessWidget {
  const TickMark({super.key, required this.color, required this.count});

  final Color color;

  /// 1 = اتبعتت (صح واحدة)، 2 = وصلت/اتقرت (صحّين متراكبين).
  final int count;

  static const double box = 16;
  static const double overlap = 5;
  static const double width = box + overlap;

  @override
  Widget build(BuildContext context) {
    final double dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1;
    return CustomPaint(
      size: Size(count == 2 ? width : box, box),
      isComplex: false,
      painter: _TickPainter(color: color, count: count, dpr: dpr),
    );
  }
}

class _TickPainter extends CustomPainter {
  const _TickPainter({
    required this.color,
    required this.count,
    required this.dpr,
  });

  final Color color;
  final int count;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    // سُمك مقرّب لعدد صحيح من بكسلات الجهاز: 1.4dp على 3x = 4px.
    final double stroke = ((2.2 * dpr).roundToDouble() / dpr).clamp(1.0, 2.6);
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final double dy = (size.height - TickMark.box) / 2;
    for (int i = 0; i < count; i++) {
      final double dx = i * TickMark.overlap;
      final double left = dx + 1.6;
      final double top = dy + 7.6;
      final Path path = Path()
        ..moveTo(_snap(left), _snap(top))
        ..lineTo(_snap(left + 3.8), _snap(top + 4.2))
        ..lineTo(_snap(left + 12.2), _snap(top - 6.4));
      canvas.drawPath(path, paint);
    }
  }

  double _snap(double v) => (v * dpr).roundToDouble() / dpr;

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.color != color || old.count != count || old.dpr != dpr;
}

/// جسم شاشة المحادثة لما التحميل يفشل ومفيش رسايل معروضة.
///
/// من غيرها الشاشة كانت بتعرض «مفيش رسايل لسه — ابدأ الكلام» تحت شريط
/// الخطأ، فالرسالتين بيتناقضوا والمستخدم مش عارف المحادثة فاضية ولا
/// الشبكة وقعت. الأيقونة والنص بلون التحذير، والزرار بيعيد التحميل.
class _ChatErrorState extends StatelessWidget {
  const _ChatErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.u24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.cloud_off_outlined,
              size: Sizes.iconXxl,
              color: colors.textSecondary,
            ),
            SizedBox(height: context.spacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary),
            ),
            SizedBox(height: context.spacing.md),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: colors.primary),
              child: const Text('جرّب تاني'),
            ),
          ],
        ),
      ),
    );
  }
}

/// فلتر بحث المحادثة + يوم بعينه.
///
/// الفلتر المشترك ([ChatSearchFilter]) بيعرف النوع والمرسل وفترة نسبية
/// (آخر يوم/أسبوع/شهر). «تاريخ» بيسأل على يوم بالتقويم، والفرق مش رقم أيام:
/// «آخر ٣٠ يوم» بيسيب كل حاجة بعد الحد، واليوم المختار بيسيب يوم واحد بس.
class ChatSearchDayFilter extends ChatSearchFilter {
  const ChatSearchDayFilter({
    super.type,
    super.days,
    super.senderId,
    this.day,
  });

  final DateTime? day;

  @override
  bool matches(ChatMessage m, {DateTime? now}) {
    if (!super.matches(m, now: now)) return false;
    final DateTime? target = day;
    if (target == null) return true;
    final DateTime local = m.createdAt.toLocal();
    return local.year == target.year &&
        local.month == target.month &&
        local.day == target.day;
  }
}

/// شارة «GIF» على الصور المتحركة — نفس مكانها في واتساب (فوق يمين الفقاعة).
class _GifBadge extends StatelessWidget {
  const _GifBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u6,
        vertical: 1, // design-lint: ok (شارة صغيرة على الصورة)
      ),
      decoration: BoxDecoration(
        color: context.colors.scrim,
        borderRadius: BorderRadius.circular(Corners.small),
      ),
      child: Text(
        'GIF',
        style: context.typography.meta.copyWith(
          color: context.colors.onMedia,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5, // design-lint: ok (شعار بثلاث حروف)
        ),
      ),
    );
  }
}

/// حالة ميديا محتاجة تنزيل يدوي.
class _ManualMediaState {
  const _ManualMediaState({this.progress, this.failure});

  /// نسبة التنزيل (٠‑١)، أو null لو مش بيتنزّل دلوقتي.
  final double? progress;

  /// سبب الفشل لو فشل.
  final VideoFailureReason? failure;
}

/// حوار تسمية المجموعة.
///
/// الكنترولر ملك الحوار ده: بيتعمل مع الـState وبيتحرر في [dispose]. قبل
/// كده كان بيتعمل في `_renameGroup` ويتحرر بعد ما `showAppDialog` ترجّع —
/// والـfuture بترجع مع `pop` والحوار لسه عايش بيأنيميشن الخروج
/// (transitionDuration)، فـ`TextField` كان بيعيد ربط الليسنرز على كنترولر
/// متحرر ويرمي «A TextEditingController was used after being disposed» في
/// وش المستخدم أول ما يغيّر اسم مجموعة.
class _RenameGroupDialog extends StatefulWidget {
  const _RenameGroupDialog({required this.current});

  final String current;

  @override
  State<_RenameGroupDialog> createState() => _RenameGroupDialogState();
}

class _RenameGroupDialogState extends State<_RenameGroupDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('اسم المجموعة'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'الاسم'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}

/// غلاف للميديا اللي الـtap بتاعها جواها (زي مشغّل الفيديو): في وضع
/// التحديد بيمنع الـtap الداخلي ويحوّله لتحديد الرسالة.
class _SelectableMedia extends StatelessWidget {
  const _SelectableMedia({
    required this.selecting,
    required this.onTap,
    required this.child,
  });

  final bool selecting;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!selecting) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AbsorbPointer(child: child),
    );
  }
}

/// ملف صورة لسه بتترفع: البايتات على الويب، والمسار على الموبايل.
class _PendingImage {
  _PendingImage({this.bytes, this.path, this.media})
      : progress = ValueNotifier<double>(0),
        cancel = UploadCancelToken();

  final Uint8List? bytes;
  final String? path;

  /// الملف اللي بيترفع — بطاقة المستند بتقرا منه الاسم والنوع والحجم.
  final PickedMedia? media;

  /// نسبة رفع الملف ده لوحده. قبل كده كانت نسبة واحدة للشات كله، فملفين
  /// بيترفعوا مع بعض كانوا بيعرضوا رقم واحد مش بتاعهم.
  final ValueNotifier<double> progress;

  /// إلغاء الرفع ده: زرار ✕ على الفقاعة بيقفله، والرفع بيقفل السوكت.
  final UploadCancelToken cancel;
}

/// كبسولة وقت الملصق: خلفية سوداء شفافة على ركن الملصق ونص فاتح.
///
/// الملصق مالوش فقاعة، فالميتا كانت بتترسم على خلفية المحادثة نفسها. على
/// خلفية فيها نقوش الوقت كان بيبان باهت ومعلّق في الفراغ. المقاسات دي زي
/// واتساب أندرويد: الكبسولة بتلف سطر الميتا (وقت + تكات) بحواف دايرية
/// كاملة، وبتبعد عن حرف الملصق مسافة صغيرة عشان ما تلزقش في الحرف.
class _StickerMetaPill {
  const _StickerMetaPill._();

  /// المسافة بين الكبسولة وحرف الملصق.
  static const double inset = 6; // design-lint: ok (مقاس عنصر صغير جوه المكوّن)

  /// حشو الكبسولة الداخلي.
  ///
  /// الرأسي مش ٢: الخط العربي أطول من اللاتيني و«م» ليها ذيل نازل، فـ٢px
  /// كانت بتخلّي الوقت ملزوق في قاع الكبسولة. ٣ بيسيب فراغ تحت الذيل
  /// وفوق الأرقام، وارتفاع الكبسولة بيطلع ~٢٠ مع مقاس الخط (نفس واتساب).
  static const double padH = 8; // design-lint: ok (حشو عنصر صغير)
  static const double padV = 3; // design-lint: ok (حشو عنصر صغير)

  /// استدارة كاملة: الكبسولة أقصر من نص قطرها فبتطلع بيضاوية.
  static const double radius = 9; // design-lint: ok (استدارة عنصر صغير)

  /// أسود ٤٥٪: بيغمّق اللي تحته من غير ما يخفي الملصق.
  static const Color background = Color(
      0x73000000); // design-lint: ok (أسود ٤٥٪ ثابت: الكبسولة فوق الملصق مهما كان الثيم)

  /// لون النص فوق الكبسولة. ثابت مهما كان الثيم: الخلفية سوداء دايمًا.
  static const Color textOn =
      Color(0xFFFFFFFF); // design-lint: ok (أبيض ثابت فوق الخلفية السودا)
}
