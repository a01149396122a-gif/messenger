import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugPrint, kReleaseMode, visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/features.dart';
import '../core/errors/server_messages.dart';
import 'ar_text.dart';
import 'batch_receipts.dart';
import 'auto_download_settings.dart';
import 'chat_presence_channel.dart';
import 'chat_repository.dart';
import 'app_version.dart';
import 'client_log_policy.dart';
import 'send_rate_limit.dart';
import 'saved_chat.dart';
import 'crash_reporting.dart';
import '../domain/models/app_user.dart';
import '../domain/models/linked_device.dart';
import 'linked_devices_failure.dart';
import 'privacy_presence_cache.dart';
import 'wall_clock.dart';
import '../domain/models/avatar_update.dart';
import '../domain/models/business_profile.dart';
import '../domain/models/chat_summary.dart';
import 'account_state.dart';
import 'session_expiry.dart';
import 'contact_match_service.dart';
import 'message_delivery.dart';
import 'media_storage.dart' show activeMediaStorage;
import 'message_sync_state.dart';
import 'notification_service.dart';
import 'sync_limits.dart';
import '../domain/models/message.dart';
import '../domain/models/poll.dart';
import 'message_columns.dart';
import 'perf_log.dart';
import '../domain/models/privacy_settings.dart';
import 'status_privacy_signal.dart';
import '../domain/models/profile_card.dart';
import '../core/settings/app_settings_store.dart';
import '../core/flags/feature_flags.dart';
import '../theme/tokens.dart';

/// التنفيذ الحقيقي على Supabase.
///
/// ملاحظات مهمة:
/// - كل القراءات محدودة (limit) — مفيش stream مفتوح على كل الرسائل.
/// - seq بيتحسب في الداتابيز، التطبيق بيقرأه بس.
/// - الصلاحيات مش هنا: هي في RLS جوه supabase/schema.sql.
/// أعمدة `chat_list` اللي [ChatSummary] بيقراها — بدل `.select()` اللي
/// بيجيب كل أعمدة الـview.
///
/// الـview فيه أعمدة مش مستخدمة في التطبيق (زي `direct_key`)، وكل بايت
/// زيادة في الرد بيتدفع مع كل صفحة قايمة وكل نداء. أي عمود جديد في
/// [ChatSummary.fromMap] لازم يتضاف هنا، وإلا القيمة بترجع null.
/// نافذة تجاهل إعادة المزامنة: إعادة اشتراك جوه الثواني دي بعد مزامنة
/// ناجحة مش هتلاقي جديد (بتضيف نداء `revision` بيرجع صفر صف).
const Duration _catchUpSkipWindow = Duration(seconds: 3); // design-lint: ok (نافذة تجاهل إعادة مزامنة، مش حركة)

const String kChatListColumns = 'id,type,title,'
    'photo_url,members,my_role,seq,last_message_at,'
    'last_message_text,last_message_type,last_sender_id,'
    'my_last_read_seq,unread_count,muted_until,pinned_at,archived_at,'
    'send_permission,add_permission,disappearing_seconds,is_saved,'
    // علامة آخر رسالة في القايمة (✓✓ أزرق): الـview بيحسب أقل قراءة عند
    // الأعضاء التانيين، وهو الوحيد اللي بيعرّف الجروب إن **الكل** قرأ.
    // العمود موجود في الـview من patch_003، فطلبه آمن على أي نسخة.
    'group_min_read_seq';

/// نفس الأعمدة من غير `is_saved` — قبل `patch_188`.
///
/// `is_saved` اتضاف للـview مع ترحيل القاعدة. لو نسخة التطبيق وصلت جهاز
/// قبل الترحيل، أي قراءة بـ`is_saved` بترجع 400 والليست بتفضل فاضية عند
/// المستخدم. القراءة بترجع للقايمة دي مرة واحدة وتفضل عليها.
const String kChatListColumnsLegacy = 'id,type,title,'
    'photo_url,members,my_role,seq,last_message_at,'
    'last_message_text,last_message_type,last_sender_id,'
    'my_last_read_seq,unread_count,muted_until,pinned_at,archived_at,'
    'send_permission,add_permission,disappearing_seconds,group_min_read_seq';

/// هل الـview على القاعدة فيه `is_saved`؟ بيتحوّل لـfalse أول مرة القراءة
/// ترفض العمود، وبيفضل كده للجلسة كلها (مفيش 400 مع كل تحميل).
bool _chatListHasIsSaved = true;

/// هل الخطأ معناه إن العمود `is_saved` لسه مش موجود على القاعدة؟
bool isMissingIsSavedColumn(Object error) {
  if (error is! PostgrestException) return false;
  final String text = '${error.message} ${error.details ?? ''} '
      '${error.hint ?? ''}'.toLowerCase();
  return text.contains('is_saved') &&
      (text.contains('does not exist') || text.contains('could not find'));
}
// **ممنوع ترجع `display_name`/`avatar_url`/`username`/`user_id`/`role` هنا.**
// دي مش أعمدة في الـview `chat_list` — مكانها جوه `members` JSON (كل عضو
// ليه كائن) و`role` اسمه في الـview `my_role`. PostgREST بيرفض الاستعلام
// **كله** (٤٠٠، كود 42703) لو عمود واحد مش موجود، فطلب `display_name` كان
// بيضرب `loadChats` بالكامل: شيت التحويل ما بيفتحش، وبانر «حصل خطأ غير
// متوقع» في مسارات تانية، وترقيم القايمة واقف عند اللي جاله من
// `boot_snapshot` (٤٠ صفوف).

class SupabaseChatRepository implements ChatRepository, BatchReceiptsRepository {
  SupabaseChatRepository({SupabaseClient? client})
      : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;

  static const int _maxBuffered = kMaxHeldMessages;

  /// هل دالة البحث المقيّدة بالمحادثة (`search_messages_in_chat`) موجودة على
  /// القاعدة؟ `null` = لسه ما جرّبناش. أول نداء بيحدد الإجابة، وبعد كده
  /// بنستخدم المسار الصح من غير ما نعيد النداء الفاشل كل مرة.
  static bool? _chatSearchAvailable;

  /// إشارات ردود الفعل، بتيجي من قناة المحادثة نفسها (نفس بث الرسايل).
  ///
  /// الاشتراك في قناة زيادة لكل محادثة كان بيكلف اتصال إضافي، والاشتراك
  /// في تغييرات الجدول كان بيوصل لكل الأجهزة المفتوحة على أي محادثة.
  final StreamController<_ReactionSignal> _reactionSignals =
      StreamController<_ReactionSignal>.broadcast();

  /// إشارات تغيّر أصوات الاستطلاعات، بتيجي من قناة المحادثة نفسها.
  ///
  /// التريجر `tg_broadcast_poll_vote` بيبعت `poll_changed` على
  /// `chat:<id>` (patch_172) ومعاه poll_id و message_id بس. الشاشة بتعيد
  /// قراءة الاستطلاع من `poll_results`، والـRLS بتتحقق على كل قراءة.
  final StreamController<_PollSignal> _pollSignals =
      StreamController<_PollSignal>.broadcast();

  /// إشارات تثبيت/إلغاء تثبيت رسالة، بتيجي على نفس قناة المحادثة.
  ///
  /// التريجر `tg_broadcast_pin` بيبعت `message_pinned` على `chat:<id>`
  /// (patch_033). الشاشة بتسمع هنا وبتعيد قراءة المثبت، بدل ما الطرف
  /// التاني يشوف التثبيت بس لما يقفل الشات ويفتحه تاني.
  ///
  /// بنبعت chat_id بس: القائمة نفسها بتتقرأ من `my_pinned_messages`.
  final StreamController<String> _pinSignals =
      StreamController<String>.broadcast();

  /// حالة قناة كل محادثة مفتوحة. بيتحط في callback الاشتراك، وبيتشال
  /// لما القناة تتقفل.
  final Map<String, RealtimeSubscribeStatus> _channelStatus =
      <String, RealtimeSubscribeStatus>{};

  /// القناة المفتوحة لكل محادثة — واحدة بس، بيتشارك فيها الرسايل
  /// و«بيكتب» والقراءة.
  final Map<String, RealtimeChannel> _chatChannels =
      <String, RealtimeChannel>{};

  /// إعادة فتح القناة لمحادثة مفتوحة على الشاشة (بيتحط في watchMessages
  /// وبيتشال لما الاشتراك يتقفل).
  final Map<String, Future<void> Function()> _channelRevive =
      <String, Future<void> Function()>{};

  @override
  bool get isRealtimeConnected {
    try {
      return _db.realtime.isConnected;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> ensureChatChannelSubscribed(String chatId) async {
    if (isChatChannelSubscribed(chatId)) return true;
    final revive = _channelRevive[chatId];
    if (revive == null) return false; // مفيش شاشة مفتوحة على المحادثة
    try {
      await revive();
    } catch (_) {
      return false;
    }
    return isChatChannelSubscribed(chatId);
  }

  /// إشارات «بيكتب» و«قرأ» بتتوزع من نفس القناة، فمحتاجين controller
  /// لكل محادثة بدل مستمعين على القناة نفسها.
  final Map<String, StreamController<Map<String, dynamic>>> _typingSignals =
      <String, StreamController<Map<String, dynamic>>>{};
  final Map<String, StreamController<Map<String, dynamic>>> _receiptSignals =
      <String, StreamController<Map<String, dynamic>>>{};
  final Map<String, StreamController<Map<String, dynamic>>> _deliverySignals =
      <String, StreamController<Map<String, dynamic>>>{};

  StreamController<Map<String, dynamic>> _typingController(String chatId) =>
      _typingSignals.putIfAbsent(
        chatId,
        () => StreamController<Map<String, dynamic>>.broadcast(),
      );

  StreamController<Map<String, dynamic>> _receiptController(String chatId) =>
      _receiptSignals.putIfAbsent(
        chatId,
        () => StreamController<Map<String, dynamic>>.broadcast(),
      );

  StreamController<Map<String, dynamic>> _deliveryController(String chatId) =>
      _deliverySignals.putIfAbsent(
        chatId,
        () => StreamController<Map<String, dynamic>>.broadcast(),
      );

  /// إشارات تغيير إعداد الرسائل المختفية (من أي عضو في المحادثة).
  final Map<String, StreamController<Map<String, dynamic>>>
      _disappearingSignals = <String, StreamController<Map<String, dynamic>>>{};

  StreamController<Map<String, dynamic>> _disappearingController(
          String chatId) =>
      _disappearingSignals.putIfAbsent(
        chatId,
        () => StreamController<Map<String, dynamic>>.broadcast(),
      );

  @override
  Stream<Map<String, dynamic>> typingSignals(String chatId) =>
      _typingController(chatId).stream;

  @override
  Stream<Map<String, dynamic>> readReceiptSignals(String chatId) =>
      _receiptController(chatId).stream;

  @override
  Stream<Map<String, dynamic>> deliveryReceiptSignals(String chatId) =>
      _deliveryController(chatId).stream;

  /// بيتبعت مرة واحدة في الجلسة، عشان إشارة «بيكتب» بتتنادى كل 3 ثواني
  /// والفشل المتكرر بيملأ اللوج من غير فايدة.
  bool _typingFailureLogged = false;

  /// بيتسجل مرة واحدة: شكل حمولة «بيكتب» لو وصلت بشكل غير متوقع.
  bool _typingShapeLogged = false;

  /// ماركرات «الإشارة اتقفلت» بيتسجلوا مرة واحدة في الجلسة (شوف
  /// `sendTypingSignal`).
  static bool _typingSkipSettingLogged = false;
  static bool _typingSkipNoAuthLogged = false;

  /// هل «بيكتب…» شغال؟ مفتاح التشغيل العام وإعداد المستخدم، الاتنين لازم
  /// يكونوا مفتوحين. دالة ساكنة عشان الاختبار يتحقق من القرار من غير شبكة.
  @visibleForTesting
  static bool typingBroadcastAllowed() =>
      FeatureFlags.typingBroadcast &&
      AppSettingsStore.instance.typingBroadcast.value;

  /// الـrpc مش منشورة بعد؟ بنحاول مرة واحدة بس وبنكمّل على المسار القديم.
  static bool _batchDeliveredMissing = false;
  static bool _batchReadMissing = false;

  @override
  Future<bool> markDeliveredBatch({
    required List<String> chatIds,
    required List<int> seqs,
  }) async {
    if (_batchDeliveredMissing || chatIds.isEmpty) return false;
    if (chatIds.length != seqs.length) return false;
    try {
      await _db.rpc('mark_delivered_batch', params: <String, dynamic>{
        'p_chat_ids': chatIds,
        'p_seqs': seqs,
      });
      return true;
    } catch (error) {
      // PGRST202 = الدالة مش موجودة في schema cache. أي خطأ تاني (شبكة،
      // صلاحية) مش سبب نقفل الدفعة للأبد — بنرجّع false للمحاولة الجاية.
      if (_isMissingFunction(error)) _batchDeliveredMissing = true;
      return false;
    }
  }

  @override
  Future<bool> markReadBatch({
    required List<String> chatIds,
    required List<int> seqs,
  }) async {
    if (_batchReadMissing || chatIds.isEmpty) return false;
    if (chatIds.length != seqs.length) return false;
    try {
      await _db.rpc('mark_read_batch', params: <String, dynamic>{
        'p_chat_ids': chatIds,
        'p_seqs': seqs,
      });
      return true;
    } catch (error) {
      if (_isMissingFunction(error)) _batchReadMissing = true;
      return false;
    }
  }

  /// الدالة مش موجودة على القاعدة (لسه ما اتنشرتش) — مش عطل.
  static bool _isMissingFunction(Object error) {
    final String text = error.toString();
    return text.contains('PGRST202') ||
        text.toLowerCase().contains('could not find the function');
  }

  Future<void> sendTypingSignal(String chatId) async {
    // «بيكتب…» مقفول من الإعدادات أو من مفتاح التشغيل: مفيش حدث بيتبعت
    // خالص، مش بنبعته وبنسكته بعدين.
    if (!typingBroadcastAllowed()) {
      // تشخيص من غير طباعة في الإنتاج، **ومرة واحدة في الجلسة**:
      // `PerfLog` حلقة سعة ١٠٠، والماركر ده بيتسجل مع كل إشارة (سقفها
      // إشارة كل ٣ ثواني) — فكان هيمسح كل القياسات التانية في دقايق.
      if (!_typingSkipSettingLogged) {
        _typingSkipSettingLogged = true;
        unawaited(PerfLog.record('typing_skipped_setting', 0));
      }
      return;
    }
    if (_db.auth.currentUser == null) {
      if (!_typingSkipNoAuthLogged) {
        _typingSkipNoAuthLogged = true;
        unawaited(PerfLog.record('typing_skipped_no_auth', 0));
      }
      return;
    }
    try {
      // البث من الكلاينت مش بيعدّي على realtime.messages (السياسة بتشترط
      // extension='broadcast')، فالإشارة بقت عن طريق الدالة `send_typing`.
      // اسم الباراميتر **p_chat** بالحرف: أي اسم تاني بيرجع PGRST202
      // والنداء بيعدّي كأنه نجح، والمؤشر ما بيظهرش.
      await _db.rpc('send_typing', params: {'p_chat': chatId});
    } catch (error, stack) {
      // مش بنبلعها بصمت: المؤشر مش حرج، بس الفشل لازم يبان مرة واحدة
      // على الأقل (schema cache قديم، صلاحية، أو اسم باراميتر غلط).
      if (!_typingFailureLogged) {
        _typingFailureLogged = true;
        CrashReporting.record(error, stack, reason: 'send_typing');
        debugPrint('send_typing failed: $error');
      }
    }
  }

  @override
  bool isChatChannelSubscribed(String chatId) =>
      _channelStatus[chatId] == RealtimeSubscribeStatus.subscribed;

  /// بيتنادى مع الخروج: خرائط حالة القنوات ملك الجلسة اللي خرجت.
  ///
  /// الريبو نسخة واحدة في التطبيق (app.dart) وبيعيش أطول من الحساب،
  /// والخروج بيمسح الكاش والطابور لكن الخرائط دي كانت بتفضل زي ما هي.
  /// فقناة ماتت من غير ما الـsubscribe callback يتبعت كانت بتسيب
  /// 'subscribed' قديمة، وفحص الصحة في الشات (كل ٥ دقايق) بيرجع بدري
  /// على أساسها — يعني القناة ميتة والفحص مطمّن.
  ///
  /// القنوات نفسها مش بتتقفل من هنا: الشاشات بتشيلها في onCancel، والمسح
  /// هنا للحالة بس عشان ما نسيبش قناة بلا مالك.
  void resetRealtimeState() {
    _channelStatus.clear();
  }

  /// عدد الـcontrollers اللي لسه ماسكة ذاكرة لكل محادثة اتفتحت.
  ///
  /// كل قناة محادثة بتعمل controller لـ«بيكتب» والقراءة والتسليم وإعداد
  /// الاختفاء؛ لو واحد منهم ما اتشالش مع قفل الاشتراك، بيتجمّع واحد لكل
  /// محادثة اتفتحت في عمر التطبيق. الاختبارات بتحرس الرقم ده.
  @visibleForTesting
  int get debugSignalControllerCount =>
      _typingSignals.length +
      _receiptSignals.length +
      _deliverySignals.length +
      _disappearingSignals.length;

  // ================= بروفايل =================

  /// قراءات الإقلاع الأربعة في نداء واحد (`boot_extras`، patch_185).
  ///
  /// النداء بيتبعت مرة واحدة للجلسة، وأول واحد محتاجه بيبدأه: البروفايل،
  /// أو المحظورين، أو إعدادات الخصوصية. مفيش نداء زيادة لو الدالة مش
  /// موجودة على القاعدة — كل مستدعي بيرجع لقراءته القديمة زي ما هي.
  Future<Map<String, dynamic>?>? _bootExtras;
  String? _bootExtrasUid;
  /// البروفايل بيتاخد من اللقطة **مرة واحدة بس**: تحديث البروفايل بعد
  /// أول إطار لازم يروح للسيرفر، مش يقرا نفس اللقطة القديمة.
  bool _profileFromExtras = false;

  /// إبطال لقطة `boot_extras` بعد أي كتابة بتغيّر محتواها.
  ///
  /// اللقطة كانت بتتصفّر بس لما الـuid يتغير، فحظر حد أو تغيير إعداد
  /// خصوصية جوه الجلسة كان بيسيب `myBlockedIds()` وقايمة الحجب وقيم
  /// الخصوصية على حالة بداية الجلسة لحد إعادة التشغيل.
  void _invalidateBootExtras() {
    _bootExtras = null;
    // **`_bootExtrasUid` لازم يتصفّر كمان.** من غيرها `_bootExtrasOnce`
    // بتشوف الـuid زي ما هو، وتفتكر إن اللقطة موجودة، وترجّع
    // `_bootExtras!` — واللي بقى null — فترمي «Null check operator used
    // on a null value».
    //
    // ده كان بيكسر حاجتين بعد أي حظر أو تغيير خصوصية:
    //   * `myBlockedIds()` بيرمي → تحميل قايمة المحادثات يفشل كله → القايمة
    //     تفضل على حالتها القديمة (الصف المحظور ظاهر ٢٦ ثانية لحد reload).
    //   * شاشة الخصوصية تفضل «محمّلتش. جرّب تاني» — مسار القراءة من
    //     اللقطة بيرمي قبل أي طلب شبكة.
    _bootExtrasUid = null;
  }

  Future<Map<String, dynamic>?> _bootExtrasOnce() {
    final me = _db.auth.currentUser?.id;
    if (me == null) return Future<Map<String, dynamic>?>.value(null);
    // **مفيش `!` هنا.** الشرط القديم كان بيفحص الـuid وبس ويرجّع
    // `_bootExtras!` — فأي إبطال بيصفّر اللقطة ويسيب الـuid كان بيرمي
    // «Null check operator used on a null value». الشرط بقى على الاتنين
    // مع بعض: اللقطة موجودة **و** بتاعة نفس الحساب.
    final Future<Map<String, dynamic>?>? existing = _bootExtras;
    if (existing != null && _bootExtrasUid == me) return existing;
    _bootExtrasUid = me;
    _profileFromExtras = false;
    final Future<Map<String, dynamic>?> fresh = _fetchBootExtras();
    _bootExtras = fresh;
    return fresh;
  }

  Future<Map<String, dynamic>?> _fetchBootExtras() async {
    try {
      final result = await _db.rpc('boot_extras');
      final row = (result is List && result.isNotEmpty) ? result.first : result;
      if (row is! Map) return null;
      return Map<String, dynamic>.from(row);
    } catch (e) {
      // الدالة مش على القاعدة (نسخة أقدم من الترحيل) أو شكل رد غير متوقع:
      // كل مستدعي بيرجع لقراءته القديمة.
      if (e is PostgrestException) {
        if (e.code == 'PGRST202' || e.code == '42883') return null;
        if (e.message.contains('boot_extras')) return null;
      }
      return null;
    }
  }

  @override
  Future<AppUser?> getProfile(String uid) async {
    // الأعمدة الحساسة (last_seen_at / avatar_url / about) صلاحية قراءتها
    // مسحوبة من `profiles` في patch_060، فبنقراها من `profiles_public`:
    // الـview بتحجب القيمة بـcan_see_profile_field، وصاحب الصورة بيشوفها.
    final own = uid == _db.auth.currentUser?.id;

    // لقطة الإقلاع فيها صفّي أنا كامل (profiles + profiles_public): بتشيل
    // قراءتين من الإقلاع. مرة واحدة بس — التحديث بعد أول إطار بيروح
    // للسيرفر.
    if (own && !_profileFromExtras) {
      final extras = await _bootExtrasOnce();
      final mine = extras?['me'];
      if (mine is Map) {
        _profileFromExtras = true;
        return AppUser.fromMap(Map<String, dynamic>.from(mine));
      }
    }

    final Future<Map<String, dynamic>?> publicRow = _db
        .from('profiles_public')
        .select('id, username, display_name, avatar_url')
        .eq('id', uid)
        .maybeSingle();

    if (!own) {
      final row = await publicRow;
      if (row == null) return null;
      return AppUser.fromMap(row);
    }

    // صفّي أنا: onboarded مش موجود في الـview، فبيتقري من `profiles`،
    // والقراءتين بيتنفّذوا مع بعض عشان بدء التطبيق ما يستناش مرتين.
    final List<Map<String, dynamic>?> rows =
        await Future.wait<Map<String, dynamic>?>(<Future<Map<String, dynamic>?>>[
      _db
          .from('profiles')
          .select('id, username, display_name, onboarded')
          .eq('id', uid)
          .maybeSingle(),
      publicRow,
    ]);
    final row = rows[0];
    if (row == null) return null;
    final avatar = rows[1]?['avatar_url'];
    // كاش مسار الصورة بيتغذّى من نفس القراءة: بعد الإقلاع بكام مية مللي
    // الطلب التاني لمسار صورتي كان بيروح لـ`profiles_public` تاني
    // (قياس ٣١ ديسمبر: قراءتين لنفس الصف في نفس الإقلاع). القيمة دي هي
    // هي، والقيمة بتتشال بـ`forgetAvatarPath` مع بث تغيير الصورة زي ما
    // كانت.
    if (avatar is String) {
      _avatarPathRecent[uid] = (
        at: DateTime.now(),
        path: avatar.isEmpty ? null : avatar,
      );
    }
    return AppUser.fromMap(<String, dynamic>{
      ...row,
      'avatar_url': avatar,
    });
  }

  @override
  Future<AppUser?> findByUsername(String username) async {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) return null;
    // من `profiles_public`: الأعمدة العامة بس (id, username, display_name,
    // avatar_url, last_seen_at). القراءة من `profiles` مباشرة بترجع فاضي
    // مع RLS على باقي الأعمدة، فالبحث كان مش بيلاقي حد.
    final row = await _db
        .from('profiles_public')
        .select()
        .eq('username', name)
        .maybeSingle();
    if (row == null) return null;
    return AppUser.fromMap(row);
  }

  @override
  Future<bool> isUsernameFree(String username) async {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) return false;
    final row = await _db
        .from('profiles_public')
        .select('id')
        .eq('username', name)
        .maybeSingle();
    return row == null;
  }

  @override
  Future<bool> redeemInvite(String code) async {
    final result = await _db.rpc('redeem_invite', params: {'p_code': code.trim().toUpperCase()});
    return result == true;
  }

  @override
  Future<void> setMyPhoneHash(String hash) async {
    await _db.rpc('set_my_phone_hash', params: {'p_hash': hash});
  }

  @override
  Future<void> clearMyPhoneHash() async {
    await _db.rpc('clear_my_phone_hash');
  }

  @override
  Future<bool> myPhoneLinked() async {
    try {
      final result = await _db.rpc('my_phone_linked');
      return result == true;
    } catch (_) {
      // السيرفر لسه على النسخة القديمة (الدالة مش موجودة) — منقفلش الشاشة
      return false;
    }
  }

  /// السيرفر بياخد 500 بصمة في الطلب الواحد، ودفتر تليفونات عادي
  /// بيعدّي الرقم ده بسهولة. فبنقسّم هنا (400 عشان نبقى تحت السقف
  /// بهامش) وبنجمع النتايج. من غير التقسيم ده، صاحب ليك ممكن يغيب
  /// من القايمة في السكوت وحد ما ياخد باله.
  static const int _contactBatch = 400;

  @override
  Future<List<ContactMatch>> matchContacts(List<String> hashes) async {
    if (hashes.isEmpty) return const <ContactMatch>[];

    final seen = <String>{};
    final out = <ContactMatch>[];
    // أول خطأ في الدفعات: لو كل الدفعات فشلت بنرميه (مش بنبلع مشكلة
    // شبكة كأنها "مفيش جهات اتصال")، لكن دفعة واحدة فشلت والباقي نجح
    // مش لازم تودّي النتيجة كلها — بنكمّل باللي عرفناه.
    Object? firstFailure;
    var succeeded = 0;

    for (var start = 0; start < hashes.length; start += _contactBatch) {
      final end = (start + _contactBatch < hashes.length)
          ? start + _contactBatch
          : hashes.length;
      final batch = hashes.sublist(start, end);
      final List<dynamic> rows;
      try {
        final result = await _db.rpc('match_contacts', params: {
          'p_hashes': batch,
        });
        if (result is! List) {
          // رد مش متوقع: نعدّها فشلت، مش نجاح فاضي.
          firstFailure ??= StateError('match_contacts: unexpected result');
          continue;
        }
        rows = result;
      } catch (e) {
        firstFailure ??= e;
        continue;
      }
      succeeded++;
      for (final row in rows) {
        if (row is! Map) continue;
        final map = Map<String, dynamic>.from(row);
        final id = map['user_id'] as String?;
        if (id == null || !seen.add(id)) continue;
        out.add(ContactMatch(
          userId: id,
          username: (map['username'] as String?) ?? '',
          displayName: (map['display_name'] as String?) ?? '',
          contactName: '',
          hash: map['phone_hash'] as String?,
        ));
      }
    }
    if (succeeded == 0 && firstFailure != null) throw firstFailure;
    return out;
  }

  @override
  Future<String> createInvite({int maxUses = 1, int expiresInDays = 14}) async {
    final result = await _db.rpc('create_invite', params: {
      'p_max_uses': maxUses,
      'p_expires_in_days': expiresInDays,
    });
    return (result as String?) ?? '';
  }

  @override
  Future<void> claimUsername({
    required String username,
    required String displayName,
  }) async {
    // الدالة دي هي الطريق الوحيد لتغيير الـ username (صلاحية العمود مسحوبة)
    await _db.rpc('claim_username', params: {
      'p_username': username.trim().toLowerCase(),
      'p_display_name': displayName.trim(),
    });
  }

  @override
  Future<DateTime?> usernameChangedAt() async {
    final result = await _db.rpc('username_change_status');
    if (result is! Map) return null;
    final raw = result['changed_at'];
    if (raw is! String) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  @override
  Future<void> changeUsername(String username) async {
    // الدالة بترجع void، وبترمي رسالة عربية لو الصيغة غلط أو الاسم محجوز
    // أو الأسبوعين ما كملوش.
    await _db.rpc('change_username', params: {
      'p_username': username.trim().toLowerCase(),
    });
  }

  @override
  Future<void> touchLastSeen() async {
    try {
      await _db.rpc('touch_last_seen');
    } catch (_) {
      // مش حرج: لو فشل، المستخدم ممكن ياخد إشعار وهو قاعد
    }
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
    // الدالة دي بتشيل التوكن من أي حساب تاني الأول (توكن واحد = مستخدم واحد)،
    // وبتشيل صف نفس الجهاز القديم لما التوكن يتغيّر (device_id).
    await _db.rpc('register_device_token', params: {
      'p_token': token,
      'p_supports_inline_reply': supportsInlineReply,
      'p_platform': 'android',
      'p_device_id': deviceId,
      'p_device_name': deviceName,
      // وضع التنبيه: دالة البوش بتختار قناة إشعارات النظام منه، وبعد
      // patch_215 «مقفول» معناه مفيش إشعار خالص للجهاز ده.
      'p_alert_mode': alertMode,
    });
  }

  @override
  Future<List<LinkedDevice>> listDevices() async {
    // الفشل **مش** قايمة فاضية: «مفيش أجهزة» و«مش قادر أجيب الأجهزة» حاجتين
    // مختلفتين، والشاشة ليها كلام مختلف لكل واحدة. بنرمي سبب معروف واللي
    // فوق بيقرر يعرض إيه.
    try {
      final rows = await _db.rpc('list_my_devices');
      if (rows is! List) {
        throw const LinkedDevicesUnavailable(
          LinkedDevicesFailureReason.unknown,
        );
      }
      return rows
          .map(LinkedDevice.fromJson)
          .whereType<LinkedDevice>()
          .toList();
    } catch (error) {
      if (error is LinkedDevicesUnavailable) rethrow;
      throw LinkedDevicesUnavailable(
        linkedDevicesReasonOf(error),
        cause: error,
      );
    }
  }

  @override
  Future<void> revokeDevice(String deviceId) async {
    await _db.rpc('revoke_device', params: <String, Object?>{
      'p_device_id': deviceId,
    });
  }

  @override
  Future<void> unregisterDeviceToken({required String token}) async {
    await _db.rpc('unregister_device_token', params: {'p_token': token});
  }

  Future<bool?> usernameAvailable(String username) async {
    try {
      final result = await _db.rpc(
        'username_available',
        params: {'p_username': username.trim().toLowerCase()},
      );
      return result == true;
    } catch (_) {
      return null;
    }
  }

  Future<String> renameUsername(String username) async {
    final result = await _db.rpc(
      'rename_username',
      params: {'p_username': username.trim().toLowerCase()},
    );
    if (result is! String || result.isEmpty) {
      throw StateError('تغيير الاسم ماتأكدش من السيرفر');
    }
    return result;
  }

  Future<void> updateDisplayName(String uid, String displayName) async {
    await _db.from('profiles').update({'display_name': displayName.trim()}).eq('id', uid);
  }

  /// مسار صورة البروفايل: طلب واحد لكل مستخدم في نفس اللحظة، والنتيجة
  /// بتتخزن ٣٠ ثانية. شاشة المحادثات بتسأل عن نفس الأشخاص من أكتر من
  /// مكوّن، وكان كل مكوّن بيعمل طلب لوحده.
  final Map<String, Future<String?>> _avatarPathInFlight =
      <String, Future<String?>>{};
  final Map<String, ({DateTime at, String? path})> _avatarPathRecent =
      <String, ({DateTime at, String? path})>{};
  static const Duration _avatarPathFreshFor = Duration(seconds: 30); // design-lint: ok — مؤقت/مهلة، مش حركة
 // design-lint: ok — صلاحية كاش، مش مدة حركة
  /// بيتنادى لما صورة حد تتغير، عشان الكاش ما يفضلش قديم.
  void forgetAvatarPath(String uid) {
    _avatarPathRecent.remove(uid);
    _avatarPathInFlight.remove(uid);
  }

  @override
  Future<String?> publicAvatarPath(String uid) {
    final recent = _avatarPathRecent[uid];
    if (recent != null &&
        DateTime.now().difference(recent.at) < _avatarPathFreshFor) {
      return Future<String?>.value(recent.path);
    }
    final inFlight = _avatarPathInFlight[uid];
    if (inFlight != null) return inFlight;
    final future = _publicAvatarPathUncached(uid);
    _avatarPathInFlight[uid] = future;
    future.whenComplete(() {
      if (identical(_avatarPathInFlight[uid], future)) {
        _avatarPathInFlight.remove(uid);
      }
    });
    return future.then((path) {
      _avatarPathRecent[uid] = (at: DateTime.now(), path: path);
      return path;
    });
  }

  Future<String?> _publicAvatarPathUncached(String uid) async {
    // نتحقق من صلاحية عرض الصورة قبل قراءتها أو فتح نسخة محلية منها.
    // لو باتش الخصوصية مش موجود، ما نعرضش بيانات مستخدم تاني.
    if (uid != _db.auth.currentUser?.id) {
      final card = await profileCard(uid);
      if (card?.canSeePhoto != true) return null;
    }
    final row = await _db
        .from('profiles_public')
        .select('avatar_url')
        .eq('id', uid)
        .maybeSingle();
    if (row == null) return null;
    final path = row['avatar_url'];
    return path is String && path.isNotEmpty ? path : null;
  }

  @override
  Future<void> updateAvatarPath(String? path) async {
    final me = _db.auth.currentUser?.id;
    if (me == null) throw StateError('not signed in');
    // RLS: صفّي أنا بس، والصلاحية على العمود ده بس (avatar_url).
    await _db.from('profiles').update({'avatar_url': path}).eq('id', me);
  }

  /// قناة واحدة للصور: تغييرات `profiles` (صور البروفايل) و`chats`
  /// (صور الجروبات). RLS هي اللي بتحدد أي صفوف توصل: البروفايلات
  /// مسموحة لكل مستخدم مفعّل، والمحادثات لأعضائها بس.
  @override
  Stream<AvatarUpdate> watchAvatarUpdates() {
    RealtimeChannel? channel;
    late final StreamController<AvatarUpdate> controller;
    void handle(Map<String, dynamic> row, {required bool chat}) {
      final id = row['id'];
      if (id is! String || id.isEmpty || controller.isClosed) return;
      final raw = row[chat ? 'photo_url' : 'avatar_url'];
      final path = raw is String && raw.isNotEmpty ? raw : null;
      // الصورة اتغيرت: الكاش القصير بتاع المسار لازم يتشال.
      forgetAvatarPath(id);
      controller.add(chat ? AvatarUpdate.chat(id, path) : AvatarUpdate.user(id, path));
    }

    controller = StreamController<AvatarUpdate>.broadcast(
      onListen: () {
        channel = _db.channel(
          'avatars',
          opts: const RealtimeChannelConfig(private: true),
        )
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'profiles',
            callback: (payload) {
              final row = payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord;
              final id = row['id'];
              if (id is String && id.isNotEmpty) {
                unawaited(() async {
                  try {
                    // الكاش القصير بتاع المسار لازم يتشال قبل الجلب،
                    // وإلا الصورة الجديدة ما بتوصلش أبدًا: `publicAvatarPath`
                    // بترجّع المسار القديم المحفوظ زي ما هو.
                    forgetAvatarPath(id);
                    final path = await publicAvatarPath(id);
                    if (!controller.isClosed && controller.hasListener) {
                      controller.add(AvatarUpdate.user(id, path));
                    }
                  } catch (error) {
                    // فشل الشبكة مش معناه إن صاحب الصورة مسحها. بس السكوت
                    // التام كان بيخلي العيب مستحيل يتشخص من الجهاز.
                    debugPrint('avatar realtime: قراءة المسار فشلت لـ$id: $error');
                  }
                }());
              }
            },
          )
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chats',
            callback: (payload) {
              final row = payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord;
              handle(row, chat: true);
            },
          )
          ..subscribe((status, error) {
            // الاشتراك نفسه ممكن يفشل (سياسة الموضوع، أو جدول مش في
            // النشرة). من غير اللوج ده كان العيب بيبان كإن الصور «ما
            // بتتحدثش» وخلاص، من غير أي أثر في السجل.
            if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut) {
              debugPrint('avatar realtime: الاشتراك فشل ($status): $error');
            }
          });
      },
      onCancel: () async {
        final current = channel;
        channel = null;
        if (current != null) {
          try {
            await _db.removeChannel(current);
          } catch (_) {
            // القناة اتقفلت خلاص
          }
        }
      },
    );
    return controller.stream;
  }

  // ================= المحادثات =================

  /// استعلامات قائمة المحادثات اللي لسه في الطريق، بمفتاح (offset:limit).
  ///
  /// ليه: أول تحميل بيبعت نفس الاستعلام مرتين (مقاس على البناء 147:
  /// 75098ms و75186ms — 88 مللي بينهم). مهما كان مصدر التكرار، الاستعلام
  /// واحد، فالطلب واحد، وكل مستدعي بياخد نسخته هو من النتايج.
  final Map<String, Future<List<Map<String, dynamic>>>> _chatsInFlight =
      <String, Future<List<Map<String, dynamic>>>>{};

  /// آخر نتيجة لكل (offset:limit) مع وقتها.
  ///
  /// ليه: القايمة بتتطلب من أكتر من مكان في نفس الإقلاع (شاشة المحادثات
  /// والإشعارات)، وكل طلب كان بيروح للسيرفر لوحده لأن _chatsInFlight
  /// بيتفضّى أول ما يخلص. نافذة قصيرة (٣ ثواني) بتخلي التحميل الواحد
  /// يطلع بطلب واحد، وأي تحديث بعد كده لسه بيجيب بيانات جديدة.
  static const Duration _chatsFreshFor = Duration(seconds: 3); // design-lint: ok — مؤقت/مهلة، مش حركة
  final Map<String, ({DateTime at, List<Map<String, dynamic>> rows})>
      _chatsRecent = <String, ({DateTime at, List<Map<String, dynamic>> rows})>{}; // design-lint: ok — صلاحية كاش، مش مدة حركة

  /// آخر صف في صفحة انتهت عند offset معيّن: أساس الصفحة اللي بعدها.
  ///
  /// الترقيم بـOFFSET على `last_message_at` بيسقط محادثات: العمود بيتغيّر
  /// مع كل رسالة جديدة، فمحادثة بتطلع فوق بين طلبين بتزحزح كل اللي تحتها
  /// — الصفحة التانية بتكرر محادثة وتسقط التانية. المفتاح هنا هو
  /// (last_message_at, id) بالظبط زي ترتيب القايمة، فالصفحة بتكمّل من
  /// آخر صف اتشاف بدل ما تعتمد على موقعه في اللحظة دي.
  final Map<String, ({String at, String id})> _chatPageCursors =
      <String, ({String at, String id})>{};

  /// بيتنادى بعد أي تغيير في محادثة (إرسال رسالة، وصول رسالة، قراءة):
  /// النافذة القصيرة بتاعة القايمة ما لازم تخدمش صف قديم، خصوصًا على
  /// جهاز اللي بعت — هو شايف المحادثة دلوقتي ولازم يلاقي آخر رسالة فيها.
  void invalidateChatListCache() {
    _chatsRecent.clear();
  }

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) async {
    final rows = await _chatRows(offset: offset, limit: limit);
    return rows.map(ChatSummary.fromMap).toList();
  }

  /// آخر seq **وصل** لجهاز كل عضو — من `chat_members` مباشرة.
  ///
  /// ليه: `chat_list` مش بيعرض `last_delivered_seq`، فعلامة ✓✓ الرمادية
  /// (اتوصلت ومحدش قراها لسه) كانت مستحيلة على صف القايمة. بدل ما نغيّر
  /// الـview على قاعدة المستخدم الحية، بنقرا الجدول نفسه: سياسة
  /// `chat_members_select_member` (`000a_schema.sql`) بتسمح للعضو يقرا
  /// **كل** صفوف شاتاته، مش صفه بس.
  ///
  /// النداء بيتبعت للشاتات اللي آخر رسالة فيها منّي بس (غير كده مفيش علامة
  /// أصلًا)، وأي فشل — شبكة، صلاحية، عمود مش موجود — بيرجّع القايمة زي ما
  /// هي، فالعلامة تفضل ✓ عادية ومفيش رسالة خطأ للمستخدم.
  @override
  Future<List<ChatSummary>> fillDeliveredSeqs(List<ChatSummary> chats) async {
    final String? me = _db.auth.currentUser?.id;
    if (me == null || chats.isEmpty) return chats;
    final List<String> ids = <String>[
      for (final ChatSummary chat in chats)
        if (chat.lastSenderId == me) chat.id,
    ];
    if (ids.isEmpty) return chats;
    try {
      final List<dynamic> rows = await _db
          .from('chat_members')
          .select('chat_id,user_id,last_delivered_seq')
          .inFilter('chat_id', ids);
      final Map<String, Map<String, int>> delivered = <String, Map<String, int>>{};
      for (final dynamic row in rows) {
        if (row is! Map) continue;
        final Object? chatId = row['chat_id'];
        final Object? userId = row['user_id'];
        final Object? seq = row['last_delivered_seq'];
        if (chatId is! String || userId is! String || seq is! num) continue;
        (delivered[chatId] ??= <String, int>{})[userId] = seq.toInt();
      }
      if (delivered.isEmpty) return chats;
      return <ChatSummary>[
        for (final ChatSummary chat in chats)
          delivered.containsKey(chat.id)
              ? chat.copyWith(
                  members: <ChatMemberInfo>[
                    for (final ChatMemberInfo m in chat.members)
                      ChatMemberInfo.fromMap(<String, dynamic>{
                        ...m.toMap(),
                        'last_delivered_seq': delivered[chat.id]![m.userId] ??
                            m.lastDeliveredSeq,
                      }),
                  ],
                )
              : chat,
      ];
    } catch (_) {
      return chats;
    }
  }

  /// بيسجّل آخر صف في صفحة انتهت عند [end] عشان الصفحة اللي بعدها تكمّل
  /// منه بالـkeyset.
  void _rememberChatPage(
    String uid,
    int end,
    List<Map<String, dynamic>> rows,
  ) {
    if (rows.isEmpty) return;
    final last = rows.last;
    final at = last['last_message_at'];
    final id = last['id'];
    if (at is! String || id is! String) return;
    _chatPageCursors['$uid:$end'] = (at: at, id: id);
  }

  /// مفتاح الصفحة اللي بعد [offset]: آخر صف اتقرأ عند الحد ده.
  ///
  /// المطابقة بالظبط هي الحالة العادية (الصفحة اللي قبلها سجّلت مفتاحها).
  /// لو مش موجودة — القايمة اتبنت من `boot_snapshot`، أو صف اتضاف من البث
  /// فبقى العدّاد المحلي مش مطابق لعدد اللي اتقرأ من السيرفر — بنجيب صف
  /// الحدود نفسه بنداء صف واحد ونكمّل منه بالـkeyset. نداء صغير بدل صفحة
  /// OFFSET بتكرر محادثة وتسقط التانية.
  Future<({String at, String id})?> _chatCursorAt(
    String uid,
    int offset,
  ) async {
    if (offset <= 0) return null;
    final exact = _chatPageCursors['$uid:$offset'];
    if (exact != null) return exact;
    try {
      final rows = await _db
          .from('chat_list')
          .select('id,last_message_at')
          .order('last_message_at', ascending: false)
          .order('id', ascending: false)
          .range(offset - 1, offset - 1);
      if (rows.isNotEmpty) {
        final row = rows.first;
        final at = row['last_message_at'];
        final id = row['id'];
        if (at is String && id is String) {
          final cursor = (at: at, id: id);
          _chatPageCursors['$uid:$offset'] = cursor;
          return cursor;
        }
      }
    } catch (_) {
      // نت أو صلاحيات: بنرجع لـOFFSET زي الأول بدل ما نوقف الترقيم.
    }
    return null;
  }

  /// بيسجّل آخر صف في أول صفحة جاية من `boot_snapshot` كأساس للصفحة
  /// اللي بعدها (نفس دور [_rememberChatPage] في مسار `chat_list`).
  ///
  /// اللقطة لازم تكون أول الصفحة بترتيب القايمة نفسه عشان الصف الأخير
  /// فيها يكون اللي بعده على طول. لو الترتيب مختلف — مثبّت مرفوع فوق، أو
  /// وقت راجع لورا — مانسجّلش حاجة، والترقيم يكمّل بـOFFSET زي الأول بدل
  /// ما نسقط محادثات.
  void _rememberBootPage(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return;
    ({String at, String id})? boundary;
    DateTime? boundaryAt;
    DateTime? previousAt;
    for (final row in rows) {
      final at = row['last_message_at'];
      final id = row['id'];
      if (id is! String) return;
      if (at is! String) {
        // محادثة من غير رسايل: وقتها فاضي وترتيب السيرفر بيحطها في الأول
        // (NULLS FIRST). ظهورها بعد صف ليه وقت معناه إن الترتيب مش ترتيب
        // القايمة.
        if (previousAt != null) return;
        continue;
      }
      final parsed = DateTime.tryParse(at);
      if (parsed == null) return;
      if (previousAt != null && parsed.isAfter(previousAt)) return;
      previousAt = parsed;
      // آخر صف في ترتيب القايمة: أقدم وقت، وعند التساوي أصغر id.
      final current = boundary;
      final currentAt = boundaryAt;
      final bool older = current == null ||
          currentAt == null ||
          parsed.isBefore(currentAt) ||
          (parsed.isAtSameMomentAs(currentAt) && id.compareTo(current.id) < 0);
      if (older) {
        boundary = (at: at, id: id);
        boundaryAt = parsed;
      }
    }
    if (boundary == null) return;
    final uid = _db.auth.currentUser?.id ?? '';
    _chatPageCursors['$uid:${rows.length}'] = boundary;
  }

  Future<List<Map<String, dynamic>>> _chatRows({
    required int offset,
    required int limit,
  }) {
    // المفتاح فيه الحساب: الخروج ما بيمسحش الخرائط دي، وحساب تاني على نفس
    // الجهاز كان ممكن ياخد صفحة محادثات الحساب اللي قبله من الكاش (٣ ثواني)
    // قبل ما السيرفر يرد.
    final uid = _db.auth.currentUser?.id ?? '';
    final key = '$uid:$offset:$limit';
    // الصفحة اللي بعد الأولى بتكمّل من آخر صف في اللي قبلها بالـkeyset.
    // المفتاح بيتحدد جوه الطلب نفسه ([_chatCursorAt]): لو مش مسجّل من
    // الصفحة اللي قبلها بندوّر على صف الحدود بنفسه بدل ما نرجع لـOFFSET.
    final existing = _chatsInFlight[key];
    if (existing != null) return existing;
    final recent = _chatsRecent[key];
    if (recent != null &&
        DateTime.now().difference(recent.at) < _chatsFreshFor) {
      return Future<List<Map<String, dynamic>>>.value(recent.rows);
    }
    late final Future<List<Map<String, dynamic>>> future;
    future = () async {
      try {
        final hadMemCursor = _chatPageCursors['$uid:$offset'] != null;
        final cursor = await _chatCursorAt(uid, offset);
        // منين جاله المفتاح: mem = صفحة قبلها سجّلته، seek = صف الحدود
        // اتجاب بنداء واحد، none = مفيش مفتاح فالصفحة راحت OFFSET.
        final keyset = cursor == null
            ? 'none'
            : (hadMemCursor ? 'mem' : 'seek');
        // range بدل limit: السقف بقى صفحة، ومش حد أقصى لعدد المحادثات.
        // الأعمدة بتتبني جوه read عشان لو `is_saved` مش على القاعدة
        // نعيد بنفس الفلاتر والترتيب بالأعمدة القديمة.
        Future<List<Map<String, dynamic>>> build(String cols) {
          var query = _db.from('chat_list').select(cols);
          if (cursor != null) {
            // keyset: أصغر من (last_message_at, id) — نفس ترتيب القايمة،
            // فالصفحة بتكمّل من آخر صف اتشاف مهما اتحركت المحادثات.
            query = query.or(
              'last_message_at.lt.${cursor.at},'
              'and(last_message_at.eq.${cursor.at},id.lt.${cursor.id})',
            );
          }
          final ordered = query
              .order('last_message_at', ascending: false)
              // ترتيب كامل: من غير الـid المحادثات اللي ليها نفس
              // last_message_at (دقيقة واحدة في الداتابيز) بتيجي بترتيب
              // غير ثابت، فحدود الصفحات بتتحرك من طلب لطلب.
              .order('id', ascending: false);
          return (cursor != null
                  ? ordered.limit(limit)
                  : ordered.range(offset, offset + limit - 1))
              .timeout(const Duration(seconds: 15)); // design-lint: ok (مهلة شبكة)
        }
        // حد السرعة على القراءة (٥٣٤٠٠/429) مش فشل: بنستنى المدة اللي
        // السيرفر طلبها (بس مش أكتر من ثانيتين في مسار واجهة) وبنحاول
        // مرة واحدة. قبل كده كان بيطلع للمستخدم كبانر خطأ — وده اللي كان
        // بيمنع شيت التحويل إنه يفتح أصلًا، وكان بيوقف ترقيم القايمة.
        // سقف انتظار: القايمة بترسم من الكاش، بس استعلام معلّق بلا سقف
        // بيسيب `_chatsInFlight` ماسك المفتاح للأبد، فكل تحديث بعد كده
        // بيرجع نفس الـfuture المعلّق. المهلة على الـfuture نفسه قبل
        // `await` — لو اتحطت بعد الـawait مابتعملش حاجة.
        Future<List<Map<String, dynamic>>> read([String? cols]) =>
            build(cols ?? (_chatListHasIsSaved ? kChatListColumns : kChatListColumnsLegacy));
        List<Map<String, dynamic>> rows;
        try {
          rows = await read();
        } catch (e) {
          if (_chatListHasIsSaved && isMissingIsSavedColumn(e)) {
            _chatListHasIsSaved = false;
            rows = await read(kChatListColumnsLegacy);
          } else {
          final SendRateLimit? rate = SendRateLimit.from(e);
          if (rate == null) rethrow;
          final Duration wait = rate.retryAfter > const Duration(seconds: 2)
              ? const Duration(seconds: 2)
              : rate.retryAfter;
          await Future<void>.delayed(wait);
          rows = await read();
          }
        }
        final parsed = rows.map((row) => Map<String, dynamic>.from(row)).toList();
        _logReadDiagnostic(
          'chat_list rows=${parsed.length} offset=$offset keyset=$keyset '
          'first=${parsed.isEmpty ? '-' : parsed.first['id']}',
          screen: 'chat_list',
        );
        _rememberChatPage(uid, offset + limit, parsed);
        _chatsRecent[key] = (at: DateTime.now(), rows: parsed);
        return parsed;
      } catch (e) {
        final code = e is PostgrestException ? e.code : null;
        final details = e is PostgrestException ? e.details : null;
        _logReadDiagnostic(
          'chat_list ERROR code=$code message=$e details=$details',
          screen: 'chat_list',
          isError: true,
        );
        rethrow;
      } finally {
        if (identical(_chatsInFlight[key], future)) _chatsInFlight.remove(key);
      }
    }();
    _chatsInFlight[key] = future;
    return future;
  }

  @override
  Future<ChatSummary?> loadChat(String chatId) async {
    Map<String, dynamic>? row;
    try {
      row = await _db
          .from('chat_list')
          .select(
              _chatListHasIsSaved ? kChatListColumns : kChatListColumnsLegacy)
          .eq('id', chatId)
          .maybeSingle();
    } catch (e) {
      if (!_chatListHasIsSaved || !isMissingIsSavedColumn(e)) rethrow;
      // نسخة جديدة على قاعدة لسه من غير العمود: نكمّل بالأعمدة القديمة.
      _chatListHasIsSaved = false;
      row = await _db
          .from('chat_list')
          .select(kChatListColumnsLegacy)
          .eq('id', chatId)
          .maybeSingle();
    }
    if (row == null) return null;
    return ChatSummary.fromMap(Map<String, dynamic>.from(row));
  }

  /// نداء `boot_snapshot` اللي اتبعت بدري (قبل ما شاشة القايمة تتركب).
  ///
  /// الشاشة بتتركب بعد قراءة البروفايل من الكاش — ~٣٠٠ مللي بعد أول إطار —
  /// والنداء كان بيتبعت لحظة التركيب، فبيخلص متأخر بنفس المدة. بنبعته أول
  /// ما نعرف المستخدم، والشاشة بتستهلكه هنا. النتيجة بتتستهلك مرة واحدة:
  /// أي نداء بعد كده (سحب للتحديث، إعادة اتصال) بيبعت من جديد.
  Future<BootSnapshot?>? _primedBoot;
  String? _primedFor;

  @override
  void primeBootSnapshot(String uid) {
    if (_primedFor == uid && _primedBoot != null) return;
    _primedFor = uid;
    final Future<BootSnapshot?> primed = _fetchBootSnapshot();
    // الخطأ بيتبلّع هنا لحد ما الشاشة تستهلكه: لو الشاشة ما ركبتش (خروج،
    // أو حساب لسه ما اتفعّلش) الـfuture بيفضل من غير مستمع، وخطأ من غير
    // مستمع بيوصل لـzone كخطأ غير معالج.
    unawaited(primed.catchError((Object _) => null));
    _primedBoot = primed;
  }

  @override
  Future<BootSnapshot?> bootSnapshot() {
    final Future<BootSnapshot?>? primed = _primedBoot;
    final String? uid = _db.auth.currentUser?.id;
    _primedBoot = null;
    final String? primedFor = _primedFor;
    _primedFor = null;
    // حساب تاني على نفس الجهاز: نتيجة الحساب القديم ما تتعرضش لحساب جديد.
    if (primed != null && uid != null && uid == primedFor) return primed;
    return _fetchBootSnapshot();
  }

  /// نداء `boot_snapshot` بمعالجة «التوكن لسه ما اتحمّلش».
  ///
  /// الدالة على القاعدة **مش** `security definer` وبتنادي
  /// `public.my_account_state()` جوّاها، واللي ممنوحة لـ`authenticated` بس.
  /// فنداء بدور `anon` (أول ما التطبيق يقوم أو وسط تجديد توكن) بيرمي
  /// `42501 permission denied for function my_account_state` — **والإقلاع
  /// كله بيضيع**: القايمة والفلاجز والخصوصية، مش الحالة بس.
  Future<BootSnapshot?> _fetchBootSnapshot() async {
    try {
      return await _fetchBootSnapshotOnce();
    } catch (e) {
      if (!isAuthNotReadyError(e)) {
        // 401 على `boot_snapshot` وتوكن مخزّن = الجلسة ماتت، مش عطل
        // شبكة: بنبلّغ عشان التطبيق يمسح التوكن ويودّي المستخدم للدخول،
        // بدل ما الإقلاع يعيد المحاولة للأبد بتوكن مرفوض.
        SessionExpiry.reportIfExpired(e);
        rethrow;
      }
      await _waitForSession();
      return _fetchBootSnapshotOnce();
    }
  }

  /// بنستنى الجلسة تبقى جاهزة قبل إعادة المحاولة (بسقف: الشاشة ليها
  /// مسارها لو التأخير طال).
  Future<void> _waitForSession() async {
    if (_db.auth.currentSession != null) return;
    try {
      await _db.auth.onAuthStateChange
          .firstWhere((AuthState s) =>
              s.event == AuthChangeEvent.signedIn ||
              s.event == AuthChangeEvent.tokenRefreshed ||
              s.event == AuthChangeEvent.initialSession)
          .timeout(const Duration(seconds: 5)); // design-lint: ok (مهلة شبكة)
    } catch (_) {
      // مفيش جلسة جاية: إعادة المحاولة تحت هتفشل بنفس الخطأ، والشاشة
      // بتتعامل مع الغياب.
    }
  }

  Future<BootSnapshot?> _fetchBootSnapshotOnce() async {
    // قياس النداء نفسه من جوه الكلاينت: `boot_list` بيقيس من أول `main`
    // لحد ما القايمة تجهز، فمش بيقول النداء خد قد إيه ولا الوقت ده راح
    // فين. الرقمين دول (النداء + الفك) بيحسموا هل الوقت شبكة/توكن ولا
    // شغل محلي.
    final Stopwatch rpcWatch = Stopwatch()..start();
    final raw = await _db.rpc('boot_snapshot');
    rpcWatch.stop();
    unawaited(PerfLog.record('boot_snapshot_rpc', rpcWatch.elapsedMilliseconds));
    // من هنا لقياس الفك لوحده (من غير زمن النداء).
    rpcWatch
      ..reset()
      ..start();
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final chats = <ChatSummary>[];
    final chatRows = map['chats'];
    final parsedRows = <Map<String, dynamic>>[];
    if (chatRows is List) {
      for (final row in chatRows) {
        if (row is! Map) continue;
        final mapRow = Map<String, dynamic>.from(row);
        try {
          chats.add(ChatSummary.fromMap(mapRow));
          parsedRows.add(mapRow);
        } catch (_) {
          // صف واحد بايظ ما يمنعش القايمة كلها — بيرجع للمسار القديم لو
          // القايمة طلعت فاضية.
        }
      }
    }
    // اللقطة هي أول صفحة القايمة: بنسجّل آخر صف فيها أساسًا للصفحة اللي
    // بعدها زي ما مسار `chat_list` بيسجّل. من غير كده أول «حمّل المزيد»
    // بعد فتح التطبيق بيرجع لـOFFSET على عمود بيتغيّر مع كل رسالة — نفس
    // العيب اللي الـkeyset بيقفله.
    _rememberBootPage(parsedRows);
    final flags = <String, ChatFlags>{};
    final flagRows = map['flags'];
    if (flagRows is List) {
      for (final row in flagRows) {
        if (row is! Map) continue;
        final flagMap = Map<String, dynamic>.from(row);
        final id = flagMap['chat_id'] as String?;
        if (id == null) continue;
        flags[id] = ChatFlags.fromMap(flagMap);
      }
    }
    unawaited(PerfLog.record('boot_snapshot_parse', rpcWatch.elapsedMilliseconds));
    return BootSnapshot(chats: chats, flags: flags);
  }

  @override
  Future<ChatMeta?> loadChatMeta(String chatId) async {
    // عمودين بس: الرد بيبقى صغير، والفرق في الزمن هو ما بينزّل مع
    // الـview الكامل (٦٥٧ مللي مقابل قراءة ضيقة).
    final row = await _db
        .from('chat_list')
        .select('send_permission, disappearing_seconds')
        .eq('id', chatId)
        .maybeSingle();
    if (row == null) return null;
    final permission = row['send_permission'];
    final seconds = row['disappearing_seconds'];
    return ChatMeta(
      sendPermission: permission is String ? permission : null,
      disappearingSeconds: seconds is num ? seconds.toInt() : null,
    );
  }

  @override
  Future<bool> isMember(String chatId) async {
    try {
      final role = await _db.rpc('chat_role', params: {'p_chat': chatId});
      return role != null;
    } catch (_) {
      // لو السؤال نفسه فشل (نت)، منقفلش الشات بالغلط
      return true;
    }
  }

  @override
  Future<List<ChatMessage>> refreshRecent({
    required String chatId,
    int count = 50,
  }) async {
    final rows = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .order('seq', ascending: false)
        .limit(count);
    return rows.map(ChatMessage.fromMap).toList();
  }

  @override
  Future<BusinessProfile?> businessProfile(String uid) async {
    if (uid.isEmpty) return null;
    final row = await _db
        .from('business_profiles')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    if (row == null) return null;
    return BusinessProfile.fromMap(row);
  }

  @override
  Future<void> saveBusinessProfile(BusinessProfile profile) async {
    await _db
        .from('business_profiles')
        .upsert(profile.toWriteMap(), onConflict: 'user_id');
  }

  @override
  Future<List<ChatMessage>> systemMessages({
    required String chatId,
    int limit = 200,
  }) async {
    final rows = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .eq('type', 'system')
        .order('seq', ascending: false)
        .limit(limit);
    return rows.map(ChatMessage.fromMap).toList();
  }

  @override
  Future<DateTime?> lastSeenOf(String chatId, String uid) async {
    if (chatId.isEmpty || uid.isEmpty) return null;
    // الحضور بييجي من الدالة (دقة دقيقة) مش من profiles.last_seen_at:
    // العمود ده مش متاح للعميل بعد باتشات RLS، والدالة بتتحقق إنك عضو
    // في المحادثة.
    final rows = await _db.rpc('chat_presence', params: {'p_chat': chatId});
    if (rows is! List) return null;
    for (final row in rows) {
      if (row is! Map) continue;
      if (row['user_id'] != uid) continue;
      final raw = row['last_seen_bucket'];
      if (raw is! String) return null;
      return DateTime.tryParse(raw)?.toLocal();
    }
    return null;
  }

  @override
  ChatPresence watchPresence(String chatId) {
    return ChatPresenceChannel(
      db: _db,
      chatId: chatId,
      // مش مسجّل دخول: القناة بتشتغل للقراءة بس، و`me` الفاضي مش بيتسجّل
      // في الحضور (القناة بتفلتر الأرقام الفاضية).
      me: _db.auth.currentUser?.id ?? '',
    );
  }

  // ================= الخصوصية والإعدادات =================

  /// الهوية الحالية، ومحاولة إرجاع الجلسة لو ضاعت من غير خروج.
  ///
  /// `currentUser` بيرجّع null لما الجلسة تتلغى أو لما تجديد التوكن يفشل،
  /// وكل نداء بعد كده كان بيرمي **قبل أي طلب شبكة**. النتيجة اللي شافها
  /// الفحص في شاشة الخصوصية: زرار «جرّب تاني» بيتداس مرتين ومفيش ولا طلب
  /// واحد بيطلع، والشاشة واقعة لحد ما المستخدم يعمل reload كامل.
  ///
  /// المحاولة هنا مرة واحدة بس: `refreshSession` بيطلب توكن جديد، ولو
  /// الجلسة ملغية فعلًا هيفشل وبنرمي نفس الخطأ القديم — يعني مفيش لوب
  /// ومفيش تأخير على المسار السليم.
  Future<String> _requireUid() async {
    final String? current = _db.auth.currentUser?.id;
    if (current != null) return current;
    try {
      await _db.auth.refreshSession();
    } catch (_) {
      // الجلسة مش قابلة للتجديد: بنكمل ونرمي الخطأ المعتاد.
    }
    final String? recovered = _db.auth.currentUser?.id;
    if (recovered != null) return recovered;
    throw const AuthException('مفيش جلسة صالحة');
  }

  @override
  Future<PrivacySettings> loadPrivacySettings({bool forceRefresh = false}) async {
    // بنخزّن «آخر ظهور» محليًا عشان نطبق التبادل في العرض (شوف
    // PrivacyPresenceCache).

    final me = await _requireUid();
    // **زرار «جرّب تاني» بيتخطى اللقطة.** لقطة الإقلاع بتتحفظ للجلسة
    // كلها، فلو الشاشة فشلت وهي بتقرا منها، المحاولة التانية كانت بترجع
    // لنفس اللقطة تاني — من غير أي طلب شبكة، والنتيجة نفس الفشل للأبد
    // لحد reload كامل. ده اللي الفحص شافه: صفر طلبات والجلسة سليمة.
    if (forceRefresh) _invalidateBootExtras();
    // لقطة الإقلاع فيها صف الخصوصية بتاعي: بتشيل قراءة رابعة من الإقلاع.
    final extras = forceRefresh ? null : await _bootExtrasOnce();
    final cached = extras?['privacy'];
    if (cached is Map && cached.isNotEmpty) {
      final settings = PrivacySettings.fromMap(Map<String, dynamic>.from(cached));
      PrivacyPresenceCache.instance.updateFrom(settings);
      unawaited(AutoDownloadSettings.instance
          .seedFromLegacy(settings.mediaAutoDownload));
      return settings;
    }
    // `maybeSingle` مش `single`: الصف بيتعمل بـtrigger عند إنشاء الحساب
    // (patch_060)، لكن لو اتمسح (أدمن/ترحيل) `single` بيرمي للأبد والشاشة
    // تفضل واقعة على «محمّلتش» — والمستخدم مالهوش ذنب. الافتراضيات أصدق.
    final row = await _db
        .from('privacy_settings')
        .select()
        .eq('user_id', me)
        .maybeSingle();
    final settings = row == null
        ? PrivacySettings.defaults
        : PrivacySettings.fromMap(row);
    PrivacyPresenceCache.instance.updateFrom(settings);
    // العمود القديم كان بيحفظ شبكات تنزيل صور الشات بس. بنستخدمه مرة
    // واحدة كبذرة لإعداد التنزيل التلقائي المحلي لو المستخدم غيّره بنفسه.
    unawaited(AutoDownloadSettings.instance
        .seedFromLegacy(settings.mediaAutoDownload));
    return settings;

  }

  @override
  Future<void> savePrivacySettings(PrivacySettings settings, {Set<String>? only}) async {
    final me = await _requireUid();
    final values = settings.toMap();
    if (only != null) values.removeWhere((key, _) => !only.contains(key));
    final row = await _db.from('privacy_settings').update(values).eq('user_id', me).select().single();
    _invalidateBootExtras();
    PrivacyPresenceCache.instance.updateFrom(PrivacySettings.fromMap(row));
    unawaited(AutoDownloadSettings.instance
        .seedFromLegacy(PrivacySettings.fromMap(row).mediaAutoDownload));
    // خصوصية الحالة: صفوف privacy_settings محمية بـRLS (كل واحد بيقرا صفه)،
    // فمفيش حدث realtime بيوصل لباقي الناس لما صاحب الحالة يغيّرها. الإشارة
    // دي بتخلي الشريط عندهم يعيد القراءة فورًا، وRLS بتخفي الصفوف بعدها.
    if (only == null || only.contains('status')) {
      unawaited(_signalStatusPrivacyChange(me));
    }
  }

  /// إشارة broadcast واحدة على قناة عامة — مفيش بيانات فيها غير معرّف المُرسل.
  Future<void> _signalStatusPrivacyChange(String userId) async {
    RealtimeChannel? channel;
    try {
      // نفس الموضوع بالظبط من غير أي لاحقة: البث على قناة بلاحقة عشوائية
      // محدش سامع عليه (المستمعين مشتركين في `statusPrivacySignalTopic`)،
      // فالإشارة كانت بتضيع دايمًا.
      channel = _db.channel(statusPrivacySignalTopic);
      await channel.subscribe();
      await channel.sendBroadcastMessage(
        event: statusPrivacyChangedEvent,
        payload: statusPrivacySignalPayload(userId),
      );
    } catch (error, stack) {
      // القناة مش حرجة: الشريط هيعيد القراءة أول ما يفتح تاني على أي حال.
      CrashReporting.record(error, stack, reason: 'realtime:typing_channel');
    } finally {
      // `removeChannel` مش `unsubscribe`: القناة بتفضل متسجّلة في الـclient
      // بعد الـunsubscribe، وكل تغيير خصوصية كان بيسيب قناة وراه.
      final current = channel;
      channel = null;
      if (current != null) {
        try {
          await _db.removeChannel(current);
        } catch (error, stack) {
          CrashReporting.record(error, stack, reason: 'realtime:unsubscribe');
        }
      }
    }
  }

  @override
  Future<void> setMyAbout(String? about) async {
    final me = await _requireUid();
    final text = (about ?? '').trim();
    await _db
        .from('profiles')
        .update(<String, dynamic>{'about': text.isEmpty ? null : text})
        .eq('id', me)
        .select('id')
        .single();
  }

  /// بطاقة بروفايل شغالة لنفس المستخدم بترجّع نفس الـfuture.
  ///
  /// قياس ٣١ ديسمبر (بناء ٣٦٩، إرسال واحد): **نداءين** `readable_profile_card`
  /// لنفس المستخدم في نفس المللي ثانية (٢٩٥ و٦٦٣ مللي) — واحد من الهيدر
  /// وواحد من الفقاعة الجديدة. نفس نمط `_reactionsInFlight`.
  final Map<String, Future<ProfileCard?>> _profileCardInFlight =
      <String, Future<ProfileCard?>>{};

  /// خطّاف للاختبارات: بدل النداء الحقيقي على `readable_profile_card`.
  ///
  /// محاكاة postgrest في تست محتاجة نسخة مطابقة من الـclient الداخلي، وكل
  /// تحديث بيكسرها. الخطّاف بيسيب الـclient الحقيقي برّه التست، والتست
  /// بيقيس اللي إحنا عايزينه: النداء اتعمل مرة ولا مرتين. في الإنتاج `null`.
  @visibleForTesting
  static Future<Object?> Function(String uid)? debugProfileCardRpc;

  @override
  Future<ProfileCard?> profileCard(String uid) {
    if (uid.isEmpty) return Future<ProfileCard?>.value(null);
    final running = _profileCardInFlight[uid];
    if (running != null) return running;
    final future = _profileCard(uid);
    _profileCardInFlight[uid] = future;
    // `.then(...)` الأول بيمنع خطأ غير متداول من الـfuture المشتق، والتنظيف
    // بيحصل في الحالتين.
    future.then<void>((_) {}, onError: (Object _, StackTrace __) {}).whenComplete(() {
      if (identical(_profileCardInFlight[uid], future)) {
        _profileCardInFlight.remove(uid);
      }
    });
    return future;
  }

  Future<ProfileCard?> _profileCard(String uid) async {
    try {
      final hook = SupabaseChatRepository.debugProfileCardRpc;
      final rows = hook != null
          ? await hook(uid)
          : await _db.rpc('readable_profile_card', params: {'p_user': uid});
      if (rows is List && rows.isNotEmpty) {
        return ProfileCard.fromMap(Map<String, dynamic>.from(rows.first as Map));
      }
      return null;
    } on PostgrestException catch (error) {
      // 42883 / PGRST202 = الدالة لسه مش موجودة (الترحيل ما اتطبّقش).
      if (error.code == 'PGRST202' ||
          error.code == '42883' ||
          error.message.contains('profile_card')) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<List<AppUser>> loadPrivacyContacts() async {
    final rows = await _db.rpc('list_privacy_contacts');
    return (rows as List).map((row) => AppUser.fromMap(Map<String, dynamic>.from(row as Map))).toList();
  }

  @override
  Future<void> addPrivacyContact(String username) async {
    await _db.rpc('add_privacy_contact', params: {'p_username': username.trim().toLowerCase()});
  }

  @override
  Future<void> removePrivacyContact(String uid) async {
    final me = await _requireUid();
    await _db.from('privacy_contacts').delete().eq('owner_id', me).eq('contact_id', uid);
  }

  @override
  Future<int> markRead({required String chatId, required int seq}) async {
    if (seq <= 0) return 0;
    final result = await _db.rpc('mark_read', params: {
      'p_chat': chatId,
      'p_seq': seq,
    });
    _logReadDiagnostic('mark_read chat=$chatId seq=$seq result=$result');
    // null = الدالة ما حدّثتش صف (مش عضو، أو المحادثة اتشالت). قبل كده كنا
    // بنرجّع `seq` كأنه اتسجل، فالزرار يقول «اتعلّمت» والشارة زي ما هي.
    return (result as num?)?.toInt() ?? 0;
  }

  /// «علّم المحادثة كلها مقروءة» — السقف بيتقرا من السيرفر نفسه.
  ///
  /// بيرجّع `-1` لو الدالة لسه ما اترحّلتش (قاعدة قديمة): اللي بينادي بياخد
  /// ساعتها مسار `markRead` بالرقم المحسوب، فالبيلد شغال على الحالتين.
  @override
  Future<int> markChatRead(String chatId) async {
    try {
      final result =
          await _db.rpc('mark_chat_read', params: {'p_chat': chatId});
      final int value = (result as num?)?.toInt() ?? 0;
      _logReadDiagnostic('mark_chat_read chat=$chatId result=$value raw=$result');
      return value;
    } catch (e) {
      if (_isMissingMarkChatRead(e)) {
        _logReadDiagnostic('mark_chat_read chat=$chatId MISSING $e',
            isError: true);
        return -1;
      }
      _logReadDiagnostic('mark_chat_read chat=$chatId ERROR $e', isError: true);
      rethrow;
    }
  }

  /// تشخيص مؤقت لمسار القراءة: بيروح لـ`client_error_logs` (اللي الإدارة
  /// بتقراها) عشان نشوف النداء والرد بالحرف من جهاز حقيقي. بيتشال بعد ما
  /// المشكلة تتقفل.
  /// نسخة عامة: شاشات بتشتغل مع `ChatRepository` المجرّد بتستخدمها لما
  /// تبقى هي صاحب الرسالة التشخيصية (زي «قراءة الكل»).
  void logDiagnostic(String message) =>
      _logReadDiagnostic(message, isError: true);

  void _logReadDiagnostic(
    String message, {
    String screen = 'mark_read',
    bool isError = false,
  }) {
    debugPrint(message);
    // **الأخطاء بس تطلع للسيرفر** (شوف [ClientLogPolicy]): أسطر النجاح زي
    // `chat_list rows=50` كانت بتملا الجدول وتغرق العيب الحقيقي.
    if (!ClientLogPolicy.shouldUpload(isError: isError)) return;
    try {
      final uid = _db.auth.currentUser?.id;
      unawaited(_db
          .from('client_error_logs')
          .insert(ClientLogPolicy.row(
            message: message,
            screen: screen,
            build: AppVersion.buildNumber,
            isError: isError,
            userId: uid,
          ))
          .then((_) {}, onError: (Object _) {}));
    } catch (_) {
      // التشخيص ما بيكسرش القراءة أبدًا.
    }
  }

  @override
  Future<({int applied, int seq})?> markReadWithCeiling({
    required String chatId,
    required int seq,
  }) async {
    try {
      final result = await _db.rpc('mark_read_with_ceiling', params: {
        'p_chat': chatId,
        'p_seq': seq,
      });
      final row = (result is List && result.isNotEmpty) ? result.first : result;
      if (row is! Map) return null;
      final applied = row['applied'];
      final chatSeq = row['chat_seq'];
      if (applied is! num || chatSeq is! num) return null;
      return (applied: applied.toInt(), seq: chatSeq.toInt());
    } catch (e) {
      // الدالة مش على القاعدة (نسخة أقدم من الترحيل): المسار القديم.
      if (e is PostgrestException) {
        if (e.code == 'PGRST202' || e.code == '42883') return null;
        if (e.message.contains('mark_read_with_ceiling')) return null;
      }
      rethrow;
    }
  }

  /// `chat_ceilings` مش على القاعدة (نسخة أقدم من patch_186).
  bool _isMissingChatCeilings(Object error) {
    if (error is! PostgrestException) return false;
    if (error.code == 'PGRST202' || error.code == '42883') return true;
    return error.message.contains('chat_ceilings');
  }

  bool _isMissingMarkChatRead(Object error) {
    if (error is! PostgrestException) return false;
    if (error.code == 'PGRST202' || error.code == '42883') return true;
    return error.message.contains('mark_chat_read');
  }

  @override
  Future<int> fetchReadCeiling(String chatId) async =>
      (await fetchCeilings(chatId)).read;

  @override
  /// صف عضويتي في المحادثة — قراءة واحدة تتشارك بين [fetchClearedSeq]
  /// و[_isMember].
  ///
  /// قياس ٢ يناير على الويب: الفتح كان بيطلع **نداءين** على `chat_members`
  /// لنفس الصف (`cleared_seq` في الإقلاع، و`chat_id` في فحص العضوية).
  /// القيمة بتتخزّن لثواني معدودة: العضوية ممكن تتغيّر (طرد)، فمش صح
  /// نعتمد على قراءة قديمة، ومش صح نسأل مرتين في نفس الفتحة.
  static const Duration _memberRowTtl = Duration(seconds: 20);

  final Map<String, ({bool member, int clearedSeq, DateTime at})>
      _memberRowCache = <String, ({bool member, int clearedSeq, DateTime at})>{};

  /// قراءة شغالة لنفس الصف: الاتنين بيتنادوا في نفس اللحظة وقت الفتح،
  /// فالتخزين بعد الرد ما بيمنعش الطلب التاني. بنخزّن الـfuture نفسه.
  final Map<String, Future<({bool member, int clearedSeq})?>> _memberRowInFlight =
      <String, Future<({bool member, int clearedSeq})?>>{};

  Future<({bool member, int clearedSeq})?> _memberRow(String chatId) {
    final me = _db.auth.currentUser?.id;
    if (me == null) return Future<({bool member, int clearedSeq})?>.value();
    final cached = _memberRowCache[chatId];
    if (cached != null &&
        DateTime.now().difference(cached.at) < _memberRowTtl) {
      return Future<({bool member, int clearedSeq})?>.value(
        (member: cached.member, clearedSeq: cached.clearedSeq),
      );
    }
    final running = _memberRowInFlight[chatId];
    if (running != null) return running;
    final future = _fetchMemberRow(chatId, me);
    _memberRowInFlight[chatId] = future;
    future.whenComplete(() {
      if (identical(_memberRowInFlight[chatId], future)) {
        _memberRowInFlight.remove(chatId);
      }
    });
    return future;
  }

  Future<({bool member, int clearedSeq})?> _fetchMemberRow(
    String chatId,
    String me,
  ) async {
    try {
      final row = await _db
          .from('chat_members')
          .select('chat_id, cleared_seq')
          .eq('chat_id', chatId)
          .eq('user_id', me)
          .maybeSingle();
      final value = row?['cleared_seq'];
      final result = (
        member: row != null,
        clearedSeq: value is num ? value.toInt() : 0,
      );
      _memberRowCache[chatId] = (
        member: result.member,
        clearedSeq: result.clearedSeq,
        at: DateTime.now(),
      );
      if (_memberRowCache.length > 200) _memberRowCache.clear();
      return result;
    } catch (_) {
      // شبكة أو صلاحيات: مش دليل على طرد، ومفيش فلتر محلي نعتمد عليه.
      return null;
    }
  }

  @override
  Future<int> fetchClearedSeq(String chatId) async {
    final row = await _memberRow(chatId);
    // null = القراءة فشلت: صفر يعني «مفيش فلتر محلي»، والسيرفر لسه بيفلتر.
    return row?.clearedSeq ?? 0;
  }

  /// `chats.seq` الحقيقي: أعلى رقم رسالة موجود على السيرفر للمحادثة.
  ///
  /// الكاش المحلي ممكن يكون **أقدم** أو **أكبر** منه (رسايل اتمسحت أو
  /// اتمسح المحادثة من جهاز تاني)، والفرق ده هو اللي كان بيعرض ٢٠٠ رسالة
  /// في محادثة السيرفر بيقول إن آخرها ١٧.
  @override
  Future<int> fetchChatSeq(String chatId) async {
    try {
      final row = await _db
          .from('chats')
          .select('seq')
          .eq('id', chatId)
          .maybeSingle();
      final value = row?['seq'];
      return value is num ? value.toInt() : 0;
    } catch (_) {
      return 0;
    }
  }

  @override
  Future<int> markDelivered({required String chatId, required int seq}) async {
    if (seq <= 0) return 0;
    try {
      final result = await _db.rpc('mark_delivered', params: {
        'p_chat': chatId,
        'p_seq': seq,
      });
      return (result as num?)?.toInt() ?? seq;
    } catch (e) {
      // قاعدة لسه ما اترحّلتش (patch_085): مفيش تسجيل تسليم أصلًا، فالسكوت
      // أحسن من رمي خطأ في وش المستخدم — العلامة بتفضل ✓ واحدة.
      if (_isMissingDeliveryRoutine(e)) return 0;
      rethrow;
    }
  }

  @override
  Future<ReceiptCeilings> fetchCeilings(String chatId) async {
    // نداء واحد بدل اتنين (`chat_ceilings`، patch_186). القيم متحقَّقة
    // على القاعدة: ٣ محادثات رجّعت نفس أرقام الدالتين القديمتين بالحرف
    // (٨/٤ · ١/١ · ٣٨/٣٨). لو الدالة مش موجودة بنرجع للمسار القديم.
    try {
      final rows = await _db
          .rpc('chat_ceilings', params: <String, dynamic>{'p_chat': chatId});
      if (rows is List) {
        if (rows.isEmpty || rows.first is! Map) {
          // مش عضو أو المحادثة مش موجودة: نفس نتيجة المسار القديم.
          return const ReceiptCeilings(delivered: 0, read: 0);
        }
        final row = Map<String, dynamic>.from(rows.first as Map);
        final delivered = (row['delivered'] as num?)?.toInt() ?? 0;
        final read = (row['read_seq'] as num?)?.toInt() ?? 0;
        return ReceiptCeilings(
          delivered: delivered < 0 ? 0 : delivered,
          read: read < 0 ? 0 : read,
        );
      }
    } catch (e) {
      if (!_isMissingChatCeilings(e)) rethrow;
    }
    try {
      final results = await Future.wait<Object?>(<Future<Object?>>[
        _db.rpc('chat_delivery_ceiling', params: <String, dynamic>{'p_chat': chatId}),
        _db.rpc('chat_read_ceiling', params: <String, dynamic>{'p_chat': chatId}),
      ]);
      final delivered = (results[0] as num?)?.toInt() ?? 0;
      final read = (results[1] as num?)?.toInt() ?? 0;
      return ReceiptCeilings(
        delivered: delivered < 0 ? 0 : delivered,
        read: read < 0 ? 0 : read,
      );
    } catch (e) {
      if (!_isMissingDeliveryRoutine(e)) rethrow;
      // نسخة قديمة من القاعدة: مفيش عدّاد تسليم. السقفين بيبقوا واحد
      // (نفس السلوك اللي كان قبل patch_085) بدل ما الشاشة تفضل فاضية.
      final read = await _legacyReadCeiling(chatId);
      return ReceiptCeilings(delivered: read, read: read);
    }
  }

  /// هل الرفض معناه إن دوال الترحيل مش موجودة على السيرفر؟
  ///
  /// PostgREST بيرجع PGRST202 لو الدالة نفسها مش في الكاش، و42883 لو
  /// Postgres نفسه مش لاقيها. الحالتين معناهم «القاعدة أقدم من الكود».
  bool _isMissingDeliveryRoutine(Object error) {
    if (error is! PostgrestException) return false;
    if (error.code == 'PGRST202' || error.code == '42883') return true;
    final message = error.message;
    return message.contains('mark_delivered') ||
        message.contains('chat_delivery_ceiling') ||
        message.contains('chat_read_ceiling');
  }

  /// السقف القديم (patch_062): من view الـ chat_list.
  Future<int> _legacyReadCeiling(String chatId) async {
    final row = await _db
        .from('chat_list')
        .select('type, members, group_min_read_seq')
        .eq('id', chatId)
        .maybeSingle();
    if (row == null) return 0;
    if ((row['type'] as String?) == 'group') {
      return (row['group_min_read_seq'] as num?)?.toInt() ?? 0;
    }
    final me = _db.auth.currentUser?.id;
    var ceiling = 0;
    final members = row['members'];
    if (members is List) {
      for (final m in members) {
        if (m is! Map) continue;
        if (me != null && m['user_id'] == me) continue;
        final v = (m['last_read_seq'] as num?)?.toInt() ?? 0;
        if (v > ceiling) ceiling = v;
      }
    }
    return ceiling;
  }

  @override
  Future<String> createDirectChat(String otherUid) async {
    final result = await _db.rpc('create_direct_chat', params: {'p_other': otherUid});
    return result as String;
  }

  @override
  @override
  Future<String> createSavedChat() async {
    final result = await _db.rpc('ensure_saved_chat');
    return result as String;
  }

  Future<String> createGroupChat(String title, List<String> memberUids) async {
    final String trimmed = title.trim();
    final String? me = _db.auth.currentUser?.id;
    // محادثة مع النفس مش جروب. بنرفض بوضوح بدل ما نستنتج «محفوظات» —
    // الاستنتاج الخفي ده كان بيعمل محفوظات لأي حد اختار عنوانها.
    if (me != null && memberUids.where((String uid) => uid != me).isEmpty) {
      throw StateError('at least one member');
    }
    final result = await _db.rpc('create_group_chat', params: {
      'p_title': trimmed,
      'p_members': memberUids,
    });
    return result as String;
  }

  @override
  Future<void> renameChat({required String chatId, required String title}) async {
    await _db.from('chats').update({'title': title.trim()}).eq('id', chatId);
  }

  @override
  Future<String?> chatDescription(String chatId) async {
    final row = await _db
        .from('chats')
        .select('description')
        .eq('id', chatId)
        .maybeSingle();
    final value = row?['description'];
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  @override
  Future<void> setChatDescription({
    required String chatId,
    required String description,
  }) async {
    // الدالة بتتحقق من الأدمن — التحديث المباشر على الجدول بيعدي على
    // أي عضو.
    await _db.rpc('set_chat_description', params: {
      'p_chat': chatId,
      'p_description': description.trim(),
    });
  }

  /// هل عمود `description` موجود؟ (patch_106)
  ///
  /// قراءة صف واحد من العمود نفسه: لو العمود مش موجود PostgREST بيرجّع
  /// `42703` (column does not exist). أي فشل تاني (شبكة، صلاحيات، رد مش
  /// متوقع) بيرجع `null` = «مش عارفين» — مش بنخفي الميزة على شك.
  @override
  Future<bool?> chatDescriptionSupported() async {
    try {
      await _db.from('chats').select('description').limit(1);
      return true;
    } on PostgrestException catch (error) {
      if (error.code == '42703') return false;
      return null;
    } catch (_) {
      return null;
    }
  }


  // ================= الرسائل =================

  /// هل أنا لسه عضو؟ ده السؤال الوحيد اللي بيحدد "اتشال من المحادثة".
  /// بنسأله صريح بدل ما نستنتج من كود خطأ، لأن RLS على SELECT بترجّع
  /// قائمة فاضية مش استثناء.
  Future<bool> _isMember(String chatId) async {
    final me = _db.auth.currentUser?.id;
    if (me == null) return false;
    final row = await _memberRow(chatId);
    // فشل القراءة مش دليل على طرد، فمنقولش للمستخدم إنه اتشال.
    return row?.member ?? true;
  }

  Stream<List<ChatMessage>> watchMessages(
    String chatId, {
    int limit = 30,
    int afterSeq = 0,
    int afterRevision = 0,
  }) {
    late final StreamController<List<ChatMessage>> controller;
    RealtimeChannel? channel;

    // المخزن والمؤشرين بقوا في كلاس لوحده (message_sync_state.dart) عشان
    // منطق الفجوات والمزامنة يبقى قابل للاختبار من غير سيرفر ولا سوكيت.
    final state = MessageSyncState(
      afterSeq: afterSeq,
      afterRevision: afterRevision,
      capacity: _maxBuffered,
    );

    var catching = false;
    var rerun = false;
    /// أول مرة نشترك في القناة = فتح الشات (مش إعادة اتصال).
    var firstSubscribe = true;
    /// آخر مرة خلص فيها [catchUp] بنجاح.
    ///
    /// إعادة الاشتراك بتحصل بعد الفتح بلحظة (القناة بتتصل تاني)، وكل مرة
    /// كانت بتفتح حلقة `revision` كاملة ترجع **صفر صف** — قياس ٢ يناير على
    /// الويب: `revision=gt.…&limit=200` في ٤ من ٥ فتحات، صفر صف كل مرة.
    DateTime? lastCatchUpAt;
    Timer? signalDebounce;
    /// إشارات `seq` المستنية تتجمّع في نداء واحد.
    final Set<int> pendingSeqs = <int>{};
    Timer? pushTimer;
    /// شبكة أمان: إشارة الـrealtime ممكن تتوه (قناة ماتت، جهاز صحّى من
    /// النوم، RLS لحظة الإرسال). من غير سحب دوري، الشات المفتوح بيفضل
    /// قديم **لحد reload** — وده اللي كان بيحصل مع «حذف للجميع»: السيرفر
    /// نفّذ، والقايمة اتحدّثت، والنص فضل ظاهر في الشات المفتوح.
    Timer? safetyTimer;

    void push() {
      state.trim();
      if (controller.isClosed) return;
      controller.add(state.ordered);
    }

    /// رسم مؤجّل بدورة واحدة قصيرة: رسايل كتير في نفس اللحظة = تحديث واحد.
    /// 50ms أقل من أي تأخير محسوس، وأقل بكتير من الـ500ms بتاعة المزامنة.
    void pushSoon() {
      if (pushTimer != null) return;
      pushTimer = Timer(const Duration(milliseconds: 50), () { // design-lint: ok (تأخير دفع)
        pushTimer = null;
        push();
      });
    }

    /// مؤقت شبكة الأمان: بيتصفّر مع كل دورة، فمفيش طلبات متكررة.
    Timer? seqSafetyTimer;

    Future<void> _seqSafetyNet() async {
      if (controller.isClosed) return;
      final int floor = state.maxSeq;
      try {
        final List<Map<String, dynamic>> rows = await _db
            .from('messages')
            .select(kMessageColumns)
            .eq('chat_id', chatId)
            .gt('seq', floor)
            .order('seq', ascending: true)
            // السؤال «فيه أحدث؟» مش تحميل صفحة: ٥٠ صف كفاية، وأي تراكم
            // أكبر منه بيوصل بالبث أو بالدورة اللي بعده.
            .limit(50);
        if (controller.isClosed || rows.isEmpty) return;
        state.applyChanges(rows.map(ChatMessage.fromMap).toList());
        push();
      } catch (_) {
        // نت أو صلاحيات — الدورة الجاية (سكرول/رسالة/إعادة اتصال)
      }
    }

    /// شبكة أمان `seq`: بعد أول رسم، من غير ما تنافس الفتح.
    void _scheduleSeqSafetyNet() {
      seqSafetyTimer?.cancel();
      seqSafetyTimer = Timer(const Duration(milliseconds: 300), () { // design-lint: ok (تأجيل عمل، مش حركة)
        seqSafetyTimer = null;
        unawaited(_seqSafetyNet());
      });
    }

    /// يجيب اللي فات: أول مرة (آخر [limit] أو اللي بعد [afterSeq])، وبعد كل
    /// إعادة اتصال، وبعد أي فجوة في الـ seq. الحماية من التزاحم: لو اتنادى
    /// وهو شغال، بينفّذ نفسه مرة تانية بعد ما يخلص.
    /// [seqSafetyNet] بيشغّل شبكة أمان `seq` بعد الرسم.
    ///
    /// **مش في الفتح**: قياس ٢ يناير على الويب إن النداء ده (`seq=gt.<آخر
    /// seq>&limit=200`) وقف **١١٬٣٥٣ مللي** ورجّع صفر صف، وكان من ١٤ طلب
    /// بيبدأوا في نفس اللحظة — الشبكة بتتشبّع والنداء بيقف في الطابور.
    /// الفتح مش محتاجه أصلًا: الاستعلام الأساسي بيرجّع آخر الرسايل، فأي
    /// حاجة أحدث منه هي فيه. اللي محتاجه هو **الدورة الدورية** (٣٠ ثانية)
    /// بعد ما الشات يبقى مفتوح، عشان تلحق أي إشارة ضاعت.
    /// [initial] = أول فتح للمحادثة: آخر [limit] رسالة بس، من غير حلقة
    /// الـrevision. قياس ٢ يناير على الويب: الفتح كان بيطلع **٧ نداءات**
    /// `messages` — الصفحة الأولى، حلقة revision، شبكة أمان seq، ونداءات
    /// الشاشة بعدهم. الفتح مش محتاج غير آخر رسايل؛ التعديل/الحذف اللي حصل
    /// واحنا بره بيلحقه الـresume وإعادة الاتصال.
    Future<void> catchUp({bool seqSafetyNet = false, bool initial = false}) async {
      if (controller.isClosed) return;
      if (catching) {
        rerun = true;
        return;
      }
      catching = true;
      try {
        // أول مرة بجد: مفيش كاش ولا مؤشر مزامنة. أي حالة تانية بتمشي على
        // revision، عشان الشات المتخزّن ما يعيدش تنزيل تاريخه كله.
        if (state.isEmpty && afterSeq <= 0 && afterRevision <= 0) {
          final rows = await _db
              .from('messages')
              .select(kMessageColumns)
              .eq('chat_id', chatId)
              .order('seq', ascending: false)
              .limit(limit);
          // الاشتراك ممكن يتقفل وإحنا بنقرأ (الشات اتقفل): مفيش حد هيسمع
          // النتيجة، والمخزن ده هيتشال مع الاشتراك.
          if (controller.isClosed) return;
          state.seedInitial(rows.map(ChatMessage.fromMap).toList());
        } else if (initial) {
          // أول فتح: آخر صفحة بس. مفيش حلقة revision ولا شبكة أمان.
          final rows = await _db
              .from('messages')
              .select(kMessageColumns)
              .eq('chat_id', chatId)
              .order('seq', ascending: false)
              .limit(limit);
          if (controller.isClosed) return;
          if (rows.isNotEmpty) {
            state.applyChanges(rows.map(ChatMessage.fromMap).toList());
          }
        } else {
          // كل اللي revision بتاعه أكبر من مؤشرنا: الجديد والمتعدّل
          // والمحذوف في نفس الاستعلام.
          //
          // السقف (١٠ صفحات × ٢٠٠) حماية من لفّة طويلة، لكن قبل كده كان
          // بيسيب المؤشر في النص ويخلّص في السكوت — الشاشة ترسم نسخة ناقصة
          // ومحدش يعرف. لو الصفحة الأخيرة طلعت مليانة يبقى لسه فيه
          // تغييرات: بنطلب دورة تانية (المؤشر اتقدّم مع كل صفحة، فالدورة
          // الجاية بتكمّل من مكانه) بدل ما نقف.
          var more = false;
          for (var page = 0; page < 10; page++) {
            final rows = await _db
                .from('messages')
                .select(kMessageColumns)
                .eq('chat_id', chatId)
                .gt('revision', state.revCursor)
                .order('revision', ascending: true)
                .limit(200);
            if (controller.isClosed) break;
            if (rows.isEmpty) {
              more = false;
              break;
            }
            state.applyChanges(rows.map(ChatMessage.fromMap).toList());
            more = rows.length >= 200;
            if (!more) break;
          }
          if (more) rerun = true;
        }
        push();
        // شبكة أمان ضد الاعتماد الكامل على `revision`: لو ترتيب الـrevision
        // في الداتابيز مش متزايد مع seq (backfill قديم، أو sequence اتعاد
        // ضبطه، أو صف اتكتب بـrevision أقل من اللي قبله)، الشرط
        // `revision > revCursor` بيسيب رسايل جديدة بره للأبد — والمحادثة
        // تفضل ناقصة حتى بعد ريلود كامل. بنسأل عن اللي seq بتاعه أكبر من
        // أعلى seq عندنا وندمجه.
        //
        // **بعد** أول دفعة اترسمت، مش معاها: قياس ٢ يناير على الويب إن
        // الاستعلام ده (تاريخ المحادثة من أوله، ١٨٩ صف) كان بينافس استعلام
        // الفتح على الشبكة وبياخد ~٩٣٠ مللي. المستخدم مش محتاجه عشان يشوف
        // آخر رسايل — فبيتنفّذ بعد الرسم بشوية، والنتيجة بتوصل لوحدها.
        if (seqSafetyNet) _scheduleSeqSafetyNet();
      } catch (e, st) {
        if (controller.isClosed) return;
        // مفيش استنتاج من كود الخطأ: RLS على SELECT بترجّع قائمة فاضية
        // مش 42501، و 42501 ممكن تيجي من توكن واقع مش من طرد. بنسأل
        // العضوية صريح، ولو مش عضو يبقى اتشال فعلًا.
        final stillMember = await _isMember(chatId);
        // الفحص ده نداء شبكة كمان: ممكن الاشتراك يتقفل في النص.
        if (controller.isClosed) return;
        if (stillMember == false) {
          controller.addError(const ChatAccessRevoked(), st);
          unawaited(controller.close());
          return;
        }
        controller.addError(e, st);
      } finally {
        catching = false;
        if (rerun) {
          rerun = false;
          unawaited(catchUp());
        }
      }
    }

    /// بيجيب آخر [count] رسالة تاني ويحدّث اللي عندنا.
    ///
    /// السبب: التعديل والحذف بيحصلوا على رسايل شفناها خلاص، والـ catchUp
    /// بيجيب اللي بعد آخر seq بس — يعني تعديل حصل وإحنا offline كان بيضيع.
    // ignore: unused_element
    Future<void> refreshRecent({int count = 50}) async {
      if (controller.isClosed) return;
      try {
        final rows = await _db
            .from('messages')
            .select(kMessageColumns)
            .eq('chat_id', chatId)
            .order('seq', ascending: false)
            .limit(count);
        if (rows.isEmpty) return;
        var changed = false;
        for (final row in rows) {
          final m = ChatMessage.fromMap(row);
          final old = state.at(m.seq);
          if (old == null || old.content != m.content || old.isDeleted != m.isDeleted) {
            state.upsert(m);
            changed = true;
          }
        }
        if (changed) push();
      } catch (_) {
        // نت أو صلاحيات — المحاولة الجاية
      }
    }

    /// بتطبّق الرسالة اللي جوه حدث البث. بترجّع `true` لو اتحطت في المخزن.
    ///
    /// الصلاحية زي ما هي: القناة `chat:<id>` خاصة، و RLS على
    /// realtime.messages بتسمح بعضوية المحادثة بس (`chat_members_can_receive`)
    /// — يعني اللي بياخد الحمولة عضو فعلًا، زي ما كان بياخد الصف بالـ SELECT.
    bool _applyFromBroadcast(Map<String, dynamic> payload) {
      final signal = _signalOf(payload);
      if (signal == null || signal['truncated'] == true) return false;
      final raw = signal['msg'];
      if (raw is! Map) return false;
      try {
        final message = ChatMessage.fromMap(Map<String, dynamic>.from(raw));
        if (message.seq <= 0 || message.chatId != chatId) return false;
        return state.applyBroadcast(message);
      } catch (_) {
        // شكل غير متوقع: المزامنة العادية بتغطيها.
        return false;
      }
    }

    /// الإشارة بتيجي من الداتابيز. من patch_039 بقت بتحمل صف الرسالة نفسها
    /// على قناة المحادثة (`msg`)، فالرسالة بتدخل المخزن من غير أي طلب شبكة.
    ///
    /// الاحتياطيات، بالترتيب: حمولة مختصرة (`truncated`) أو سيرفر لسه على
    /// النسخة القديمة (مفيش `msg`) أو فجوة في الـ seq → بنرجع للمزامنة
    /// العادية اللي بتقرأ من الجدول. يعني البث السريع ما بيلغيش التحقق اللي
    /// كان موجود، هو بس بيوفّر الطلب في الحالة العادية.
    /// قراءة رسالة واحدة بالـ`seq` بتاعها: بتغطي التحديثات (حذف للجميع،
    /// تعديل) اللي مزامنة `revision` بتفوتها لأن رقم الـrevision بتاع
    /// الرسالة القديمة أقل من أعلى رقم شفناه.
    /// نداء واحد لعدة `seq` — بدل نداء لكل رسالة.
    ///
    /// الإشارة اللي فيها `seq` بس كانت بتعمل `readSeq` **لكل رسالة**،
    /// فوصول ٢ رسايل = ٢ رحلة شبكة متسلسلة، والتأخير بيزيد مع كل رسالة
    /// (اتقاس: ١ رسالة ≈ ١.٩ث، ٢ ≈ ٤.٠ث). بقت تتجمّع في نافذة ٦٠ مللي
    /// وتتقرا في استعلام واحد بـ`in`.
    Future<void> readSeqs(Set<int> seqs) async {
      final ids = seqs.where((int s) => s > 0).toList(growable: false);
      if (controller.isClosed || ids.isEmpty) return;
      try {
        final rows = await _db
            .from('messages')
            .select(kMessageColumns)
            .eq('chat_id', chatId)
            .inFilter('seq', ids)
            .limit(ids.length);
        if (controller.isClosed) return;
        if (rows.isEmpty) return;
        for (final row in rows) {
          final message = ChatMessage.fromMap(row);
          if (message.chatId != chatId) continue;
          state.applyBroadcast(message);
        }
        pushSoon();
      } catch (_) {
        // فشل الشبكة: المزامنة الكاملة بتغطي.
        unawaited(catchUp());
      }
    }

    void onSignal(Map<String, dynamic> payload) {
      if (_applyFromBroadcast(payload)) {
        // مفيش حاجة فاتت: مفيش قراءة من الجدول. بنلمّ الرسم في دورة واحدة
        // قصيرة (50ms) عشان دفعة رسايل ورا بعض تطلع تحديث واحد للشاشة
        // بدل تحديث لكل رسالة — الشاشة بترسم المخزن كله في كل push.
        signalDebounce?.cancel();
        pushSoon();
        return;
      }
      signalDebounce?.cancel();
      final signal = _signalOf(payload);
      switch (MessageSyncState.actionFor(signal)) {
        case MessageSignalAction.readSeq:
          // الإشارة فيها `seq` بس (التريجر ما بيبعتش الصف): بنقرا الرسالة
          // دي بالظبط بدل ما نستنى catchUp اللي بيمشي على `revision` —
          // وده اللي كان بيخلّي الحذف للجميع والتعديل ما يوصلوش للشات
          // المفتوح (الرسالة القديمة `revision` بتاعها أقل من المؤشر).
          pendingSeqs.add((signal!['seq'] as num).toInt());
          signalDebounce?.cancel();
          signalDebounce = Timer(Dwell.signalBatch, () {
            final Set<int> batch = Set<int>.of(pendingSeqs);
            pendingSeqs.clear();
            unawaited(readSeqs(batch));
          });
        case MessageSignalAction.applyInline:
        case MessageSignalAction.catchUp:
          // الإشارة مجرد "في حاجة جديدة" — مزامنة واحدة بعد 500ms
          // بدل مطاردة كل seq لوحده.
          signalDebounce = Timer(const Duration(milliseconds: 500), () { // design-lint: ok (مؤقت أو مهلة، مش حركة)
            unawaited(catchUp());
          });
      }
    }

    void onMemberRemoved(Map<String, dynamic> payload) {
      final signal = _signalOf(payload);
      if (signal == null) return;
      final removed = signal['user_id'];
      final me = _db.auth.currentUser?.id;
      if (removed is String && me != null && removed == me) {
        if (!controller.isClosed) {
          controller.addError(const ChatAccessRevoked());
          unawaited(controller.close());
        }
      }
    }

    /// تغيّر تفاعل على رسالة في المحادثة دي.
    ///
    /// الإشارة فيها message_id بس — مفيش إمبوجي ولا اسم. الشاشة بتعيد
    /// قراءة الجدول، وRLS بتتحقق على كل قراءة.
    void onReactionSignal(Map<String, dynamic> payload) {
      final signal = _signalOf(payload);
      final id = signal?['message_id'];
      if (id is String && id.isNotEmpty && !_reactionSignals.isClosed) {
        _reactionSignals.add(_ReactionSignal(chatId: chatId, messageId: id));
      }
    }

    /// تغيّرت أصوات استطلاع في المحادثة دي (تصويت، تبديل، أو إلغاء).
    ///
    /// الإشارة فيها message_id و poll_id بس — مفيش أسماء ولا أعداد. الشاشة
    /// بتعيد قراءة الاستطلاع من `poll_results`.
    void onPollSignal(Map<String, dynamic> payload) {
      final signal = _signalOf(payload);
      final id = signal?['message_id'];
      if (id is String && id.isNotEmpty && !_pollSignals.isClosed) {
        _pollSignals.add(_PollSignal(chatId: chatId, messageId: id));
      }
    }

    /// تثبيت أو إلغاء تثبيت رسالة في المحادثة دي.
    ///
    /// الإشارة فيها chat_id و message_id و event (INSERT/DELETE)، ومش
    /// محتاجة أكتر من "في حاجة اتغيرت" — الشاشة بتعيد قراءة القائمة كلها
    /// من الدالة، وRLS بتتحقق على كل قراءة.
    void onPinSignal(Map<String, dynamic> payload) {
      final signal = _signalOf(payload);
      final id = signal?['chat_id'];
      if (id is String && id.isNotEmpty && !_pinSignals.isClosed) {
        _pinSignals.add(id);
      }
    }

    /// بتفتح قناة المحادثة وتشترك. منفصلة في دالة عشان فحص الصحة يقدر
    /// يعيد الاشتراك من الأول لو القناة ماتت من غير ما تبلّغ.
    Future<void> openChannel() async {
        // الاشتراك اتقفل قبل ما نوصل هنا: فتح قناة معناه قناة بتفضل
        // مفتوحة ومحدش بيشيلها (الـonCancel عدّى خلاص).
        if (controller.isClosed) return;
        // قناة خاصة (private) عشان RLS على realtime.messages تتطبّق فعلًا.
        final realtime = _db.channel(
          'chat:$chatId',
          opts: const RealtimeChannelConfig(private: true),
        );
        realtime
            .onBroadcast(event: 'message_changed', callback: onSignal)
            .onBroadcast(event: 'member_removed', callback: onMemberRemoved)
            .onBroadcast(event: 'reaction_changed', callback: onReactionSignal)
            .onBroadcast(event: 'poll_changed', callback: onPollSignal)
            .onBroadcast(event: 'message_pinned', callback: onPinSignal)
            // إعداد الاختفاء اتغير من عضو تاني: الشاشة تحدّث الشريط فورًا.
            .onBroadcast(event: 'disappearing_changed', callback: (payload) {
          final signal = _signalOf(payload);
          if (signal != null) _disappearingController(chatId).add(signal);
        })
            // الجوب مسح رسايل منتهية: نشيلها من المخزن بدل ما نستنى إعادة
            // تحميل. المعرّفات بس، والشرط المحلي (expires_at) هو اللي بيحكم.
            .onBroadcast(event: 'messages_expired', callback: (payload) {
          if (state.pruneExpired(WallClock.now())) pushSoon();
        })
            // «بيكتب» و«قرأ» على نفس الاشتراك: قناة واحدة لكل محادثة.
            .onBroadcast(event: 'typing', callback: (payload) {
          final signal = _signalOf(payload);
          if (signal == null) {
            if (!_typingShapeLogged) {
              _typingShapeLogged = true;
              debugPrint('typing payload shape: $payload');
            }
            return;
          }
          _typingController(chatId).add(signal);
        })
            .onBroadcast(event: 'read_receipt', callback: (payload) {
          final signal = _signalOf(payload);
          if (signal != null) _receiptController(chatId).add(signal);
        })
            .onBroadcast(event: 'delivery_receipt', callback: (payload) {
          final signal = _signalOf(payload);
          if (signal != null) _deliveryController(chatId).add(signal);
        })
            .subscribe((status, error) {
          // القناة دي ممكن تكون اتشالت واتفتحت غيرها (إحياء أو شاشة تانية
          // فتحت نفس المحادثة): الحالة والنداءات هنا بتاعة قناة ميتة،
          // وكتابتها على الخرائط بتمسح حالة القناة الشغالة.
          if (!identical(channel, realtime)) return;
          _channelStatus[chatId] = status;
          if (status == RealtimeSubscribeStatus.subscribed) {
            // بيتنادى تاني بعد كل إعادة اتصال — بنعوّض اللي فات.
            // وقبلها: هل أنا لسه عضو؟ حدث الطرد بيضيع لو الجهاز كان مقفول.
            unawaited(() async {
              final stillMember = await _isMember(chatId);
              // نداء شبكة: القناة أو الاشتراك ممكن يكونوا اتغيّروا في النص.
              if (!identical(channel, realtime) || controller.isClosed) return;
              if (stillMember == false) {
                controller.addError(const ChatAccessRevoked());
                await controller.close();
                return;
              }
              // أول اشتراك = الفتح: صفحة واحدة بس. بعد إعادة الاتصال
              // بيمشي على الـrevision عشان يلحق اللي فات.
              final bool first = firstSubscribe;
              firstSubscribe = false;
              // إعادة اشتراك بعد الفتح بلحظة: مفيش حاجة ممكن تكون فاتت
              // الاستعلام الأول، فحلقة الـrevision بترجع صفر صف على الفاضي.
              final DateTime? done = lastCatchUpAt;
              final bool tooSoon = done != null &&
                  DateTime.now().difference(done) < _catchUpSkipWindow;
              if (tooSoon) return;
              await catchUp(initial: first);
              lastCatchUpAt = DateTime.now();
            }());
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut ||
              status == RealtimeSubscribeStatus.closed) {
            if (!controller.isClosed) {
              controller.addError(error ?? 'realtime: $status');
            }
            // على الأقل نعرض اللي في الداتابيز
            unawaited(catchUp());
          }
        });
        channel = realtime;
        _chatChannels[chatId] = realtime;
    }

    // دالة الإحياء بتتخزن في _channelRevive؛ بنمسكها هنا عشان الـonCancel
    // يعرف يشيل نسخته هو بس، مش نسخة شاشة تانية فتحت نفس المحادثة بعده.
    late Future<void> Function() revive;

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        revive = () async {
          // الاشتراك اتقفل قبل الإحياء: مفيش حد مستني القناة دي.
          if (controller.isClosed) return;
          final old = channel;
          channel = null;
          // نفس السبب: ما نمسحش قناة اشتراك تاني بقى هو الحالي.
          if (old == null || identical(_chatChannels[chatId], old)) {
            _chatChannels.remove(chatId);
            _channelStatus.remove(chatId);
          }
          if (old != null) {
            try {
              await _db.removeChannel(old);
            } catch (error, stack) {
              CrashReporting.record(error, stack, reason: 'realtime:remove_channel');
            }
          }
          // القفل ممكن يحصل وإحنا بنشيل القناة القديمة.
          if (controller.isClosed) return;
          await openChannel();
        };
        _channelRevive[chatId] = revive;
        // القراءة الأولى **مش** شرط على نجاح الـrealtime.
        //
        // قبل كده `catchUp` كان بيتنادى جوه رد `subscribe` بس (لما الحالة
        // تبقى subscribed). لو القناة ما وصلتش للحالة دي — سوكيت مقفول،
        // صلاحية قناة خاصة مرفوضة، أو الحالة فضلت `closed` (ومكنش ليها
        // معالجة) — مفيش قراءة خالص: الشات بيفضل على الكاش المحلي،
        // والرسايل الجديدة ما بتنزلش أبدًا حتى بعد ريلود. ده اللي بيخلي
        // رسايل موجودة في الداتابيز (وقايمة المحادثات شايفاها) تفضل
        // مخفية على جهاز واحد بس.
        unawaited(catchUp());
        unawaited(openChannel());
        // كل ٣٠ ثانية والشات مفتوح: سحب التغييرات (جديد + معدّل +
        // محذوف) بالـrevision. ده بيمسك أي إشارة ضاعت في أي مسار.
        safetyTimer?.cancel();
        safetyTimer = Timer.periodic(const Duration(seconds: 30), (_) { // design-lint: ok (مؤقت مراجعة، مش حركة)
          if (controller.isClosed) return;
          unawaited(catchUp(seqSafetyNet: true));
        });
      },
      onCancel: () async {
        signalDebounce?.cancel();
        pushTimer?.cancel();
        safetyTimer?.cancel();
        safetyTimer = null;
        seqSafetyTimer?.cancel();
        seqSafetyTimer = null;
        final current = channel;
        channel = null;
        // شاشة تانية ممكن تكون فتحت نفس المحادثة واشتركت قبل ما الاشتراك
        // ده يتقفل: المسح من غير فحص بيمسح قناتها هي وحالتها.
        if (current != null && identical(_chatChannels[chatId], current)) {
          _chatChannels.remove(chatId);
          _channelStatus.remove(chatId);
        }
        if (identical(_channelRevive[chatId], revive)) {
          _channelRevive.remove(chatId);
        }
        // الـ controllers دي بتتعمل لكل محادثة وتفضل في الـ map للأبد لو
        // ما اتشالتش هنا: كل محادثة بتتفتح بتسيب واحد وراها. بنشيلها من
        // الـ map (من غير close عشان مين ما زال سامع ما ياخدش done).
        _typingSignals.remove(chatId);
        _receiptSignals.remove(chatId);
        _deliverySignals.remove(chatId);
        _disappearingSignals.remove(chatId);
        if (current != null) await _db.removeChannel(current);
      },
    );

    return controller.stream;
  }

  /// الإشارة جوه payload.payload (شكل الرسالة)، أو في الجذر لو جت مسطّحة.
  Map<String, dynamic>? _signalOf(Map<String, dynamic> payload) {
    final inner = payload['payload'];
    if (inner is Map) {
      var map = Map<String, dynamic>.from(inner);
      // السيرفر بيبعت {event, chat_id, user_id}، وممكن توصل متداخلة جوه
      // مفتاح تاني. بنفكّها لحد ما نلاقي user_id بدل ما نرمي الحدث.
      for (var depth = 0; depth < 3; depth++) {
        if (map.containsKey('user_id') || map.containsKey('seq')) break;
        final nested = map['payload'];
        if (nested is! Map) break;
        map = Map<String, dynamic>.from(nested);
      }
      return map;
    }
    if (payload.containsKey('seq') ||
        payload.containsKey('user_id') ||
        payload.containsKey('message_id')) {
      return Map<String, dynamic>.from(payload);
    }
    return null;
  }

  @override
  Future<List<ChatMessage>> loadNewer({
    required String chatId,
    required int afterSeq,
    int limit = 50,
  }) async {
    final rows = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .gt('seq', afterSeq)
        .order('seq', ascending: true)
        .limit(limit);
    return rows.map(ChatMessage.fromMap).toList();
  }

  @override
  Future<List<ChatMessage>> loadAround({
    required String chatId,
    int? seq,
    String? messageId,
    int before = 25,
    int after = 15,
  }) async {
    var anchor = seq;
    if (anchor == null) {
      if (messageId == null) return <ChatMessage>[];
      final row = await _db
          .from('messages')
          .select('seq')
          .eq('chat_id', chatId)
          .eq('id', messageId)
          .maybeSingle();
      if (row == null) return <ChatMessage>[];
      anchor = (row['seq'] as num).toInt();
    }
    // استعلامين بدل واحد: PostgREST مش بيعرف "قبل وبعد" في نفس النداء.
    final older = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .lte('seq', anchor)
        .order('seq', ascending: false)
        .limit(before + 1);
    final newer = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .gt('seq', anchor)
        .order('seq', ascending: true)
        .limit(after);
    final byId = <String, ChatMessage>{};
    for (final row in <dynamic>[...older, ...newer]) {
      final message = ChatMessage.fromMap(Map<String, dynamic>.from(row as Map));
      byId[message.id] = message;
    }
    final list = byId.values.toList()..sort((a, b) => a.seq.compareTo(b.seq));
    return list;
  }

  @override
  Future<List<ChatMessage>> loadOlder({
    required String chatId,
    required int beforeSeq,
    int limit = 30,
  }) async {
    final rows = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .lt('seq', beforeSeq)
        .order('seq', ascending: false)
        .limit(limit);
    final list = rows.map(ChatMessage.fromMap).toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return list;
  }

  @override
  Future<ChatMessage?> fetchMessage({
    required String chatId,
    required String messageId,
  }) async {
    try {
      final row = await _db
          .from('messages')
          .select(kMessageColumns)
          .eq('chat_id', chatId)
          .eq('id', messageId)
          .maybeSingle();
      return row == null ? null : ChatMessage.fromMap(row);
    } catch (_) {
      return null;
    }
  }

  /// مصير رسالة لسه «بتتبعت»: الصف اللي اتبعت بنفس client_msg_id.
  ///
  /// من غيرها الشاشة كان عندها طريقتين بس تعرف إن الرسالة اتأكدت: رد
  /// الإرسال نفسه أو echo حيّ — لو الاتنين ضاعوا (طلب علّق، إشارة ما
  /// وصلتش، طابور اتمسح) الفقاعة كانت تفضل ساعة للأبد والرسالة على
  /// السيرفر أصلًا. الخطأ هنا **بيطلع** مش بيترجع null، عشان «مش عارف»
  /// ما تتحولش لـ«مش موجود» فيتعلّم الرسالة فاشلة وهي واصلة.
  @override
  Future<ChatMessage?> fetchByClientMsgId({
    required String chatId,
    required String clientMsgId,
  }) async {
    final me = _db.auth.currentUser?.id;
    final row = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .eq('client_msg_id', clientMsgId)
        .eq('sender_id', me ?? '')
        .maybeSingle();
    return row == null ? null : ChatMessage.fromMap(row);
  }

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
    final content = text.trim();
    // الملصق والفويس والوسائط محتواها في المسار/الميتاداتا مش في النص.
    // الفاضي مسموح ليهم؛ غير كده الإرسال بيرجع null من غير أي خطأ
    // والمستخدم فاكر إنه بعت (ده اللي كان بيحصل مع الملصقات).
    // 'video' مش في القيد بتاع الجدول: الفيديو بيتسجل 'file' والفرق في
    // الـmime، فوجوده هنا كان بيسمح بنداء بيفشل دايمًا بـ23514.
    const mediaTypes = <String>{'sticker', 'voice', 'image', 'file'};
    if (content.isEmpty && !mediaTypes.contains(type)) return null;

    // نفس الـ id في كل محاولة: لو النت قطع بعد ما السيرفر خزّن الرسالة،
    // إعادة المحاولة بترجع 23505 على الفهرس الفريد، وساعتها بنعتبرها
    // "اتبعتت خلاص" وبنرجّع الرسالة اللي متخزنة.
    final clientId = clientMsgId ?? newClientMessageId();

    // الـpayload اللي إحنا بعتاه: بيرجع ندمجه مع الأعمدة المولّدة بدل ما
    // نستلم المحتوى والميتاداتا تاني — هم معانا هنا أصلًا.
    final payload = <String, dynamic>{
      'chat_id': chatId,
      'sender_id': senderId,
      'content': content,
      'type': type,
      'client_msg_id': clientId,
      if (metadata != null) 'metadata': metadata,
      if (replyTo != null) 'reply_to': replyTo,
    };

    // قياس الإدخال لوحده: `bubble` و`send_ack` بيقولوا الرقم الكلي، ومش
    // بيفرّقوا شبكة عن سيرفر. العلامتين دول حوالين النداء بالظبط، وبـ`at`
    // بتاع كل صف في PerfLog يبان مكانهم في الخط الزمني.
    //
    // التسجيل في `finally` مش بعد الـ`await`: لو النداء رمى، `start` من غير
    // نهاية بتخلّي أي متوسط محسوب من الصفوف اللي وصلت يكذب — لأنه بيرمي
    // الفشل من الحساب بدل ما يحسبه. الفشل بيتسجل باسمه (`send_insert_failed`).
    final Stopwatch insertWatch = Stopwatch()..start();
    var insertSucceeded = false;
    unawaited(PerfLog.record('send_insert_start', 0));
    try {
      final row = await _db
          .from('messages')
          .insert(payload)
          .select(kGeneratedMessageColumns)
          .single();
      insertSucceeded = true;

      // الإشعار بيتبعت من الداتابيز (تريجر → Edge Function)، مش من هنا
      // القايمة اتغيرت: نلغي نافذة الكاش القصيرة عشان الرجوع للقائمة
      // يوري آخر رسالة، مش نسخة عمرها ثانية.
      invalidateChatListCache();
      return ChatMessage.fromMap(<String, dynamic>{...payload, ...row});
    } on PostgrestException catch (e) {
      // بنعالج بس التصادم على client_msg_id. أي 23505 تاني (زي تكرار
      // (chat_id, seq)) لازم يطلع كخطأ حقيقي، مش يتجاهل.
      //
      // الفهرس الفريد اسمه messages_sender_client_uidx، والخطأ بيجي باسمه
      // مش باسم العمود — من غير الفحص ده إعادة الإرسال بعد نت قطع كانت
      // بتطلع للمستخدم كخطأ بدل ما تتعرّف كرسالة اتبعتت خلاص.
      final detail = '${e.message} ${e.details ?? ''}';
      final isDuplicateSend = e.code == '23505' &&
          (detail.contains('client_msg_id') ||
              detail.contains('messages_sender_client_uidx'));
      if (!isDuplicateSend) rethrow;

      final existing = await _db
          .from('messages')
          .select(kMessageColumns)
          .eq('chat_id', chatId)
          .eq('sender_id', senderId)
          .eq('client_msg_id', clientId)
          .maybeSingle();
      if (existing == null) rethrow;
      // الإدخال رمى (تكرار) بس الرسالة موجودة: الإرسال نفسه نجح.
      insertSucceeded = true;
      // الرسالة اتبعتت فعلًا (المحاولة اللي قبلها): القايمة لازم تسيب
      // نسختها القديمة، وإلا الرجوع للقايمة بيوري آخر رسالة قديمة.
      invalidateChatListCache();
      return ChatMessage.fromMap(existing);
    } finally {
      insertWatch.stop();
      unawaited(PerfLog.record(
        insertSucceeded ? 'send_insert_done' : 'send_insert_failed',
        insertWatch.elapsedMilliseconds,
      ));
    }
  }

  @override
  Future<void> editMessage({
    required String chatId,
    required String messageId,
    required String text,
  }) async {
    final content = text.trim();
    if (content.isEmpty) return;
    // التعديل بقى RPC. الكتابة المباشرة على `messages` مرفوضة للمستخدم
    // (صلاحيته SELECT بس)، فكانت بترجع 0 صفوف والرسالة ما بتتعدّلش.
    // الـRPC بيتحقق من الملكية ونافذة الـ١٥ دقيقة ومن إن الرسالة نصية،
    // وهو اللي بيحط `edited_at`.
    final ok = await _db.rpc('edit_message', params: {
      'p_id': messageId,
      'p_content': content,
    });
    if (ok != true) {
      // السيرفر رد false: الرسالة مش موجودة، أو مش بتاعتك، أو النافذة
      // قفلت. نوع لوحده عشان ما يتحفظش في طابور الأوفلاين.
      throw MessageGoneException('الرسالة دي مبقاش ينفع تتعدّل — يمكن اتشالت.');
    }
    invalidateChatListCache();
  }

  @override
  Future<void> deleteMessage({required String chatId, required String messageId}) async {
    // الحذف للجميع بقى RPC كمان. الـupdate المباشر كان بيترفض (الصلاحية
    // SELECT بس) والكلاينت كان بيبلع الرفض، فيقول للمستخدم «اتحذفت
    // للجميع» وهي ما اتحذفتش لحد، وترجع له بعد reload.
    final ok = await _db.rpc('delete_message_for_everyone', params: {
      'p_id': messageId,
    });
    if (ok != true) {
      throw MessageGoneException('الرسالة دي مبقاش ينفع تتشال — يمكن اتشالت.');
    }
    invalidateChatListCache();
    // الميديا: السيرفر بيقول المسار **بس لو** مفيش رسالة تانية (غير
    // محذوفة) بتشاور على نفس الملف — الرفع بالـsha256 فالصورة ممكن تكون
    // في رسايل تانية. أي فشل هنا مش فشل حذف: الرسالة اتشالت خلاص.
    await _deleteMediaIfUnreferenced(messageId);
  }

  /// فرق ساعة السيرفر عن ساعة الجهاز. صفر لحد أول مزامنة.
  Duration _serverOffset = Duration.zero;

  /// وقت آخر مزامنة للساعة.
  DateTime? _clockSyncedAt;

  @override
  DateTime get now => WallClock.now().add(_serverOffset);

  @override
  Future<void> syncServerClock() async {
    final DateTime? last = _clockSyncedAt;
    // مزامنة كل ٥ دقايق كفاية: الساعة بتنجرف ببطء، وكل فتح شات مش محتاج نداء.
    if (last != null &&
        DateTime.now().difference(last) <
            const Duration(minutes: 5)) {
      return;
    }
    try {
      final result = await _db.rpc('server_now');
      final DateTime? server = result is String ? DateTime.tryParse(result) : null;
      if (server == null) return;
      _serverOffset = server.difference(WallClock.now());
      _clockSyncedAt = DateTime.now();
    } catch (error) {
      debugPrint('[clock] مزامنة ساعة السيرفر فشلت: $error');
    }
  }

  /// بتنضّف ملف الرسالة المحذوفة من التخزين لو مبقاش فيه مرجع ليه.
  Future<void> _deleteMediaIfUnreferenced(String messageId) async {
    try {
      final path = await _db.rpc('message_media_path', params: <String, dynamic>{
        'p_id': messageId,
      });
      if (path is! String || path.isEmpty) return;
      await activeMediaStorage.delete(path);
    } catch (error) {
      // مش بنبلعها بصمت: بتتسجل، وبتظهر في تشخيص العميل.
      debugPrint('[media] تنظيف ميديا رسالة محذوفة فشل: $error');
      _logReadDiagnostic('delete_media_failed message=$messageId error=$error');
    }
  }

  // ================= الأعضاء =================

  @override
  Future<void> addMember({required String chatId, required String uid}) async {
    await _db.rpc('add_chat_member', params: {'p_chat': chatId, 'p_user': uid});
  }

  @override
  Future<void> setChatMute(String chatId, DateTime? until) async {
    await _db.rpc('set_chat_mute', params: {
      'p_chat': chatId,
      'p_until': until?.toUtc().toIso8601String(),
    });
    // الكتم لازم يوصل لخدمة الإشعارات فورًا: هي اللي بتقرر تعرض أو تسكت،
    // وقايمتها كانت بتتبني من رايات القايمة بس — فالكتم من جوه المحادثة أو
    // من «معلومات المحادثة» مكانش بيسكت أي إشعار، والتطبيق مفتوح أو مقفول.
    unawaited(NotificationService.instance.setChatMuted(
      chatId,
      until != null && until.isAfter(DateTime.now()),
    ));
    invalidateChatListCache();
  }

  // الأرشفة والتثبيت والكتم كلهم بيغيّروا القايمة (ترتيبها أو فلترها أو
  // راياتها). من غير إلغاء الكاش القصير، اللي بيغيّرهم من **جوه الشات**
  // يرجع للقايمة في نفس التانية فيشوف نسخة قديمة → «الزرار مبيعملش حاجة».
  @override
  Future<void> setChatPin(String chatId, bool pinned) async {
    await _db.rpc('set_chat_pin', params: {'p_chat': chatId, 'p_pinned': pinned});
    invalidateChatListCache();
  }

  @override
  Future<void> deleteChatForMe(String chatId) async {
    // دالة واحدة على السيرفر: `cleared_seq = seq` + `hidden_at = now()`.
    // قبل patch_208 كان `clear_chat` + أرشفة، والأرشفة مش حذف: المحادثة
    // كانت بتظهر في «المؤرشفة» والمستخدم يسأل «فين اللي مسحته؟».
    await _db.rpc('delete_chat_for_me', params: {'p_chat': chatId});
    invalidateChatListCache();
  }

  @override
  Future<void> setChatArchived(String chatId, bool archived) async {
    await _db.rpc('set_chat_archived', params: {
      'p_chat': chatId,
      'p_archived': archived,
    });
    invalidateChatListCache();
  }

  @override
  Future<void> setChatDisappearing(String chatId, int seconds) async {
    // اسم الباراميتر بالحرف: أي اسم تاني بيرجع PGRST202 والنداء بيعدّي
    // كأنه نجح من غير ما الإعداد يتغير.
    await _db.rpc('set_chat_disappearing', params: {
      'p_chat': chatId,
      'p_seconds': seconds,
    });
  }

  @override
  Future<bool> chatCanDelete(String chatId) async {
    try {
      final value = await _db.rpc('chat_can_delete', params: {'p_chat': chatId});
      return value == true;
    } on PostgrestException catch (error) {
      // PGRST202 / 42883 = الدالة لسه مش موجودة (patch_145 ما اتطبّقش).
      if (error.code == 'PGRST202' || error.code == '42883') return false;
      rethrow;
    }
  }

  @override
  Future<void> deleteChat(String chatId) async {
    await _db.rpc('delete_chat', params: {'p_chat': chatId});
  }

  @override
  Future<bool> chatCanTransferOwnership(String chatId) async {
    try {
      final value = await _db.rpc(
        'chat_can_transfer_ownership',
        params: {'p_chat': chatId},
      );
      return value == true;
    } on PostgrestException catch (error) {
      // PGRST202 / 42883 = الدالة لسه مش موجودة (patch_144 ما اتطبّقش).
      if (error.code == 'PGRST202' || error.code == '42883') return false;
      rethrow;
    }
  }

  @override
  Future<void> transferChatOwnership({
    required String chatId,
    required String uid,
  }) async {
    await _db.rpc('transfer_chat_ownership', params: {
      'p_chat': chatId,
      'p_user': uid,
    });
  }

  @override
  Future<void> setChatAddPermission(String chatId, String mode) async {
    // اسم الباراميترين بالحرف (`p_chat` / `p_mode`).
    await _db.rpc('set_chat_add_permission', params: {
      'p_chat': chatId,
      'p_mode': mode,
    });
  }

  @override
  Future<ChatInviteState> chatInviteState(String chatId) async {
    try {
      final rows = await _db.rpc('chat_invite_peek', params: {'p_chat': chatId});
      final code = rows is String ? rows : null;
      return ChatInviteState(
        available: true,
        code: (code == null || code.isEmpty) ? null : code,
      );
    } on PostgrestException catch (error) {
      // PGRST202 / 42883 = الدالة لسه مش موجودة (patch_142 ما اتطبّقش).
      // بنقول «مش متاح» بدل ما نرمي: البند بيختفي بدل ما الشاشة تقع.
      if (error.code == 'PGRST202' || error.code == '42883') {
        return ChatInviteState.unavailable;
      }
      rethrow;
    }
  }

  @override
  Future<String> createChatInvite(String chatId) async {
    final code = await _db.rpc('create_chat_invite', params: {'p_chat': chatId});
    return code is String ? code : '';
  }

  @override
  Future<void> revokeChatInvite(String chatId) async {
    await _db.rpc('revoke_chat_invite', params: {'p_chat': chatId});
  }

  @override
  Future<String> joinChatByInvite(String code) async {
    // اسم الباراميتر بالحرف (`p_code`): أي اسم تاني بيرجع PGRST202.
    final chatId = await _db.rpc('join_chat_by_invite', params: {'p_code': code});
    return chatId is String ? chatId : '';
  }

  @override
  Future<void> setChatSendPermission(String chatId, String mode) async {
    // اسم الباراميترين بالحرف (`p_chat` / `p_mode`): أي اسم تاني بيرجع
    // PGRST202 والنداء بيعدّي كأنه نجح من غير ما الإعداد يتغير.
    await _db.rpc('set_chat_send_permission', params: {
      'p_chat': chatId,
      'p_mode': mode,
    });
  }

  @override
  Future<void> reportContent({
    required String kind,
    required String targetId,
    required String chatId,
    required String reason,
  }) async {
    // الصف بيتكتب من العميل مباشرة: السياسة في الداتابيز بتتأكد إن المُبلّغ
    // عضو في المحادثة، والقيد بيمنع نوع مستهدف مش معروف.
    await _db.from('content_reports').insert(<String, dynamic>{
      'reporter_id': _db.auth.currentUser?.id,
      'target_kind': kind,
      'target_id': targetId,
      'chat_id': chatId,
      'reason': reason,
    });
  }

  @override
  Stream<Map<String, dynamic>> disappearingSignals(String chatId) =>
      _disappearingController(chatId).stream;

  @override
  Future<void> setChatWallpaper({
    required String chatId,
    Map<String, dynamic>? wallpaper,
  }) async {
    await _db.rpc('set_chat_wallpaper', params: {
      'p_chat': chatId,
      'p_wallpaper': wallpaper,
    });
  }

  @override
  Future<Map<String, ChatFlags>> loadChatFlags() async {
    final dynamic rows;
    try {
      rows = await _db.rpc('my_chat_flags');
    } catch (e) {
      // نفس حكاية `boot_snapshot`: 401 هنا معناه جلسة ميتة، والشاشة
      // كانت بتعيد النداء كل دورة من غير أي فايدة.
      SessionExpiry.reportIfExpired(e);
      rethrow;
    }
    final out = <String, ChatFlags>{};
    if (rows is List) {
      for (final row in rows) {
        if (row is! Map) continue;
        final map = Map<String, dynamic>.from(row);
        final id = map['chat_id'] as String?;
        if (id == null) continue;
        out[id] = ChatFlags.fromMap(map);
      }
    }
    return out;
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
    final trimmed = query.trim();
    if (trimmed.length < 2) return <MessageSearchHit>[];
    // الدالة الحية: تطبيع عربي + tsvector + trigram + حد 60 نداء في الدقيقة.
    // لازم نداء بالاسم: النسخة القديمة ببارامترين اتشالت، والنداء بالترتيب
    // بيروح لدالة تانية أو يفشل.
    //
    // ليه أكتر من نداء؟ تطبيع القاعدة (`ar_norm`) ما بيلمسش الأرقام: «2024»
    // و«٢٠٢٤» نصين مختلفين عندها. فبنبعت كل صيغة ممكن يكون النص متخزَّن
    // بيها وبندمج النتايج. الاستعلام العادي (حروف عربي) = نداء واحد زي ما
    // كان، مفيش أي زيادة في الحمل.
    final variants = ArText.queryVariants(trimmed);
    final byId = <String, MessageSearchHit>{};
    Object? firstError;
    for (final variant in variants) {
      try {
        final rows = await _db.rpc('search_messages', params: {
          'p_query': variant,
          'p_limit': limit,
          'p_type': type,
          'p_sender': senderId,
          'p_from': from?.toUtc().toIso8601String(),
          'p_to': to?.toUtc().toIso8601String(),
        });
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is! Map) continue;
          final hit = MessageSearchHit.fromMap(Map<String, dynamic>.from(row));
          if (hit.messageId.isEmpty) continue;
          byId[hit.messageId] = hit;
        }
      } catch (e) {
        // أول صيغة فشلت = البحث نفسه مش شغال (الترحيل مش مطبَّق أو النداء
        // كتير): بنرمي زي الأول عشان الشاشة تقول «مش متاح» بدل «مفيش نتايج».
        // صيغة إضافية فشلت بعد ما لقينا نتايج: بنكمّل باللي معانا.
        firstError ??= e;
        if (byId.isEmpty && variant == variants.first) rethrow;
      }
    }
    if (byId.isEmpty && firstError != null) throw firstError;
    await _fillSearchChatTitles(byId);
    final out = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out.take(limit).toList();
  }

  /// الدالة بترجّع `chat_title` من عمود `chats.title`، وده فاضي في
  /// المحادثة الفردية (الاسم بيتحسب من الطرف التاني). من غير التعبية دي
  /// كل نتيجة بحث كانت بتظهر بعنوان «محادثة».
  ///
  /// استعلام واحد لكل العناوين الناقصة، مش واحد لكل نتيجة. ولو فشل،
  /// البحث بيكمّل — العنوان بس هو اللي بيفضل ناقص.
  Future<void> _fillSearchChatTitles(
    Map<String, MessageSearchHit> byId,
  ) async {
    final me = _db.auth.currentUser?.id ?? '';
    final missing = <String>{
      for (final hit in byId.values)
        if (hit.chatTitle.trim().isEmpty && hit.chatId.isNotEmpty) hit.chatId,
    };
    if (missing.isEmpty) return;
    try {
      final rows = await _db
          .from('chat_list')
          .select()
          .inFilter('id', missing.toList());
      if (rows is! List) return;
      final titles = <String, String>{};
      for (final row in rows) {
        if (row is! Map) continue;
        final summary = ChatSummary.fromMap(Map<String, dynamic>.from(row));
        final title = summary.titleFor(me).trim();
        if (title.isNotEmpty) titles[summary.id] = title;
      }
      if (titles.isEmpty) return;
      for (final hit in byId.values.toList()) {
        if (hit.chatTitle.trim().isNotEmpty) continue;
        final title = titles[hit.chatId];
        if (title == null) continue;
        byId[hit.messageId] = MessageSearchHit(
          messageId: hit.messageId,
          chatId: hit.chatId,
          chatTitle: title,
          senderId: hit.senderId,
          senderName: hit.senderName,
          snippet: hit.snippet,
          createdAt: hit.createdAt,
        );
      }
    } catch (_) {
      // فشل جلب العناوين مش سبب يفشّل البحث نفسه.
    }
  }

  @override
  Future<List<ChatMessage>> pinnedMessages(String chatId) async {
    final rows = await _db.rpc('my_pinned_messages', params: {'p_chat': chatId});
    if (rows is! List) return <ChatMessage>[];
    // `my_pinned_messages` بترجّع أعمدة مختصرة بس (message_id, content, seq…) —
    // مفيش metadata ولا reply_to ولا revision ولا client_msg_id. بناء
    // ChatMessage من الصف ده بإيدنا كان بيضيّع مرفق الرسالة المثبتة: الفيديو
    // المثبت كان بيبان «ملف» لأن isVideo بيقرا metadata['mime']
    // (models/message.dart:117-120)، واسم المرفق بيرجع null.
    //
    // الحل: المعرّفات بترتيب التثبيت من الدالة، والصفوف الكاملة من messages
    // بنفس fromMap اللي كل مسارات القراءة التانية بتستخدمه — فالـmetadata
    // والرد والتعديل بيوصلوا زي ما هي. (النداء التاني بيدور على RLS الرسايل
    // نفسها، فمفيش صف بيظهر لعضو مش في المحادثة.)
    final ids = <String>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final id = row['message_id'];
      if (id is String && id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }
    if (ids.isEmpty) return <ChatMessage>[];
    final full = await _db.from('messages').select().inFilter('id', ids);
    if (full is! List) return <ChatMessage>[];
    final byId = <String, ChatMessage>{};
    for (final row in full) {
      if (row is! Map) continue;
      try {
        final message = ChatMessage.fromMap(Map<String, dynamic>.from(row));
        byId[message.id] = message;
      } catch (_) {
        // صف بشكل غير متوقع: بنسقطه بدل ما شريط المثبت يقع كله.
      }
    }
    // الترتيب ترتيب التثبيت (pinned_at desc) اللي الدالة رجّعته، مش ترتيب
    // الرد من messages.
    return <ChatMessage>[
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  @override
  Future<void> pinMessage({required String chatId, required String messageId}) async {
    final me = _db.auth.currentUser?.id;
    await _db.from('pinned_messages').insert(<String, dynamic>{
      'chat_id': chatId,
      'message_id': messageId,
      'pinned_by': me,
    });
  }

  @override
  Future<void> unpinMessage({required String chatId, required String messageId}) async {
    await _db
        .from('pinned_messages')
        .delete()
        .eq('chat_id', chatId)
        .eq('message_id', messageId);
  }

  @override
  Future<int> deleteMyMessages(List<String> messageIds) async {
    if (messageIds.isEmpty) return 0;
    // اسم الباراميتر على السيرفر `p_ids`. الكود كان بيبعت `p_message_ids`،
    // وPostgREST بيرد 404 (PGRST202) فالحذف عندي كان بيفشل دايمًا: الرسالة
    // تختفي من الشاشة وترجع تاني أول ما المستخدم يخرج ويدخل.
    // بنجرّب الاسم الصح الأول، وبنرجع للاسم القديم لو الدالة على السيرفر
    // لسه بالشكل القديم.
    try {
      final result = await _db.rpc('delete_my_messages', params: {
        'p_ids': messageIds,
      });
      final count = (result as num?)?.toInt() ?? 0;
      if (count > 0) invalidateChatListCache();
      return count;
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      final result = await _db.rpc('delete_my_messages', params: {
        'p_message_ids': messageIds,
      });
      final count = (result as num?)?.toInt() ?? 0;
      if (count > 0) invalidateChatListCache();
      return count;
    }
  }

  @override
  Future<MessagePreview?> messagePreview(String messageId) async {
    final row = await _db.rpc('message_preview', params: {
      'p_message_id': messageId,
    });
    if (row is! Map) return null;
    final map = Map<String, dynamic>.from(row);
    return MessagePreview(
      chatId: (map['chat_id'] as String?) ?? '',
      senderName: (map['sender_name'] as String?) ?? '',
      preview: (map['preview'] as String?) ?? '',
    );
  }

  @override
  Future<void> setMemberRole({
    required String chatId,
    required String uid,
    required ChatRole role,
  }) async {
    await _db.rpc('set_member_role', params: {
      'p_chat': chatId,
      'p_user': uid,
      'p_role': role.name,
    });
  }

  @override
  Future<List<ChatMessage>> chatMediaMessages({
    required String chatId,
    int limit = 200,
  }) async {
    final rows = await _db
        .from('messages')
        .select(kMessageColumns)
        .eq('chat_id', chatId)
        .neq('type', 'text')
        // الرسالة المحذوفة مش عنصر ميديا: نفس قاعدة `_galleryQuery`. من غير
        // الفلتر ده، صورة اتحذفت بتفضل تظهر في «وسائط المحادثة» بمحتوى
        // فاضي وبتفتح على مشهد مكسور.
        .isFilter('deleted_at', null)
        .order('seq', ascending: false)
        .limit(limit);
    return rows
        .map((row) => ChatMessage.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// هروب نمط LIKE قبل ما النص يتحوّل wildcards.
  ///
  /// النص ده جاي من المستخدم: بحث عن «100%» كان بيبقى `%100%%` ويرجّع
  /// كل الرسايل، و«_» كانت بتطابق أي حرف واحد. الباك سلاش الأول عشان
  /// الهروب اللي بنضيفه ما يتهربش تاني.
  static String escapeLikePattern(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');

  Future<List<ChatMessage>> searchMessages({
    required String chatId,
    required String query,
    int limit = 50,
  }) async {
    final text = query.trim();
    if (text.length < 2) return const <ChatMessage>[];
    final variants = ArText.queryVariants(text);

    // ١) `search_messages_in_chat`: بحث مقيّد بالمحادثة، بيرجّع الصف كامل في
    // نداء واحد (مش snippet وبعدين استعلام تاني بالـids) وبيحترم حد المسح
    // (cleared_seq) والرسايل المحذوفة — زي الدالة العامة.
    //
    // قبل كده كان بيسأل `search_messages` العامة (أعلى 50 نتيجة في كل
    // محادثات المستخدم) وبعدين يرمي كل صف مش من المحادثة دي. لو المحادثة
    // عندها مطابقات كتير أو قديمة، أعلى 50 مكانوش بيوصلوا لها، فالبحث كان
    // يقول «مفيش نتايج» وهو فيه.
    if (_chatSearchAvailable != false) {
      final found = <String, ChatMessage>{};
      try {
        for (final variant in variants) {
          final rows = await _db.rpc('search_messages_in_chat', params: {
            'p_query': variant,
            'p_chat': chatId,
            'p_limit': limit,
          });
          if (rows is! List) continue;
          for (final row in rows) {
            if (row is! Map) continue;
            final message = ChatMessage.fromMap(Map<String, dynamic>.from(row));
            if (message.isDeleted || message.chatId != chatId) continue;
            found[message.id] = message;
          }
        }
        _chatSearchAvailable = true;
        return _newest(found.values, limit);
      } catch (e) {
        if (_missingChatSearch(e)) {
          // الترحيل لسه ما اتطبَّقش: بنكمّل بالمسار القديم من غير ما نكرر
          // النداء الفاشل كل مرة.
          _chatSearchAvailable = false;
        } else if (found.isNotEmpty) {
          return _newest(found.values, limit);
        }
      }
    }

    // ٢) المسار القديم: الدالة العامة + فلترة بالمحادثة. بيفضل موجود عشان
    // التطبيق يشتغل على قاعدة لسه ما اترحّلتش.
    try {
      final ids = <String>[];
      for (final variant in variants) {
        final hits = await _db.rpc(
          'search_messages',
          params: <String, dynamic>{'p_query': variant, 'p_limit': limit},
        );
        if (hits is! List) continue;
        for (final row in hits) {
          if (row is! Map) continue;
          final rowChat = '${row['chat_id'] ?? ''}';
          if (rowChat.toLowerCase() != chatId.toLowerCase()) continue;
          final id = row['message_id'] ?? row['id'];
          if (id is String && id.isNotEmpty && !ids.contains(id)) ids.add(id);
        }
      }
      if (ids.isNotEmpty) {
        final rows = await _db.from('messages').select().inFilter('id', ids);
        final byId = <String, ChatMessage>{};
        for (final row in rows as List) {
          if (row is! Map) continue;
          final message = ChatMessage.fromMap(Map<String, dynamic>.from(row));
          if (message.isDeleted || message.chatId != chatId) continue;
          byId[message.id] = message;
        }
        final ordered = _newest(byId.values, limit);
        if (ordered.isNotEmpty) return ordered;
      }
    } catch (_) {
      // الدالة مش متاحة أو باراميتر مختلف: بنكمل للبحث المباشر.
    }

    // ٣) البحث المباشر: ده اللي كان شغال قبل الدالة، ومفيش داعي يقع
    // أبدًا عشان الدالة رجعت فاضي أو فشلت. بنشيل المحذوف في الاستعلام نفسه
    // بدل ما نجيبه وبعدين نرميه.
    final direct = <String, ChatMessage>{};
    for (final variant in variants) {
      final rows = await _db
          .from('messages')
          .select()
          .eq('chat_id', chatId)
          .ilike('content', '%${escapeLikePattern(variant)}%')
          .order('seq', ascending: false)
          .limit(limit);
      for (final row in rows) {
        final message = ChatMessage.fromMap(Map<String, dynamic>.from(row));
        if (message.isDeleted || message.chatId != chatId) continue;
        direct[message.id] = message;
      }
    }
    return _newest(direct.values, limit);
  }

  /// أحدث [limit] رسالة من مجموعة نتايج (الترتيب في الشات بالـseq).
  static List<ChatMessage> _newest(Iterable<ChatMessage> messages, int limit) {
    final list = messages.toList()
      ..sort((a, b) => b.seq.compareTo(a.seq));
    return list.take(limit).toList();
  }

  /// هل الخطأ معناه إن الدالة الجديدة مش موجودة على القاعدة؟
  static bool _missingChatSearch(Object error) {
    final text = error.toString();
    return text.contains('search_messages_in_chat') ||
        text.contains('PGRST202') ||
        text.contains('schema cache');
  }

  @override
  Future<void> clearChat(String chatId) async {
    await _db.rpc('clear_chat', params: {'p_chat': chatId});
    // المعاينة بتبقى فاضية بعد المسح: الكاش القصير لازم يتلغى.
    invalidateChatListCache();
  }

  @override
  Future<void> starMessage(String messageId) async {
    await _db.rpc('star_message', params: {'p_message': messageId});
  }

  @override
  Future<void> unstarMessage(String messageId) async {
    await _db.rpc('unstar_message', params: {'p_message': messageId});
  }

  /// عدد المعرّفات في الطلب الواحد لتفاعلات الرسايل: ١٠٠ × ٣٧ حرف ≈ ٣.٧
  /// كيلوبايت، وهو نص السقف اللي matchContacts بيسيبه هامش تحته.
  static const int _reactionBatch = 100;

  /// نداء ردود فعل شغال بنفس (المحادثة + نفس الرسايل) بيرجّع نفس الـfuture.
  ///
  /// قياس ٣١ ديسمبر: إرسال رسالة واحدة كان بيطلع **نفس** طلب
  /// `message_reactions` مرتين بنفس الـids بالحرف — واحد من
  /// `_loadReactionsSoon` لما الرسالة ترجع من البث، وواحد من شغل ما بعد
  /// الإرسال. الاتنين بيبدأوا قبل ما الأول يخلص، فالتاني طلب شبكة كامل
  /// على الفاضي (والرد واحد). نفس نمط `publicAvatarPath`.
  final Map<String, Future<Map<String, ReactionSummary>>> _reactionsInFlight =
      <String, Future<Map<String, ReactionSummary>>>{};

  @override
  Future<Map<String, ReactionSummary>> loadReactions({
    required String chatId,
    required List<String> messageIds,
  }) {
    if (messageIds.isEmpty) {
      return Future<Map<String, ReactionSummary>>.value(
        <String, ReactionSummary>{},
      );
    }
    final key = '$chatId|${(List<String>.from(messageIds)..sort()).join(",")}';
    final running = _reactionsInFlight[key];
    if (running != null) return running;
    final future = _loadReactionsUncached(
      chatId: chatId,
      messageIds: messageIds,
    );
    _reactionsInFlight[key] = future;
    future.whenComplete(() {
      if (identical(_reactionsInFlight[key], future)) {
        _reactionsInFlight.remove(key);
      }
    });
    return future;
  }

  Future<Map<String, ReactionSummary>> _loadReactionsUncached({
    required String chatId,
    required List<String> messageIds,
  }) async {
    final me = _db.auth.currentUser?.id;
    // `in.(...)` بيتبني في الـURL: الشاشة بتبعت لحد kMaxHeldMessages (٢٠٠)
    // رسالة، يعني ~٧.٤ كيلوبايت + الترميز — قريب من سقف طول الـURL عند
    // البوابة، والطلب كان بيرجع 414 أو فاضي. بنقسّم زي matchContacts
    // وبنجمع النتايج.
    final rows = <dynamic>[];
    for (var start = 0; start < messageIds.length; start += _reactionBatch) {
      final end = (start + _reactionBatch < messageIds.length)
          ? start + _reactionBatch
          : messageIds.length;
      final batch = await _db
          .from('message_reactions')
          .select('message_id, user_id, emoji')
          .inFilter('message_id', messageIds.sublist(start, end));
      rows.addAll(batch);
    }

    final counts = <String, Map<String, int>>{};
    final reactors = <String, Map<String, List<String>>>{};
    final mine = <String, String>{};
    for (final row in rows) {
      final map = Map<String, dynamic>.from(row as Map);
      final id = map['message_id'] as String?;
      final emoji = map['emoji'] as String?;
      if (id == null || emoji == null) continue;
      counts.putIfAbsent(id, () => <String, int>{});
      counts[id]![emoji] = (counts[id]![emoji] ?? 0) + 1;
      final uid = map['user_id'];
      if (uid is String && uid.isNotEmpty) {
        reactors.putIfAbsent(id, () => <String, List<String>>{});
        reactors[id]!.putIfAbsent(emoji, () => <String>[]).add(uid);
      }
      if (me != null && map['user_id'] == me) mine[id] = emoji;
    }

    return counts.map((id, c) => MapEntry(
          id,
          ReactionSummary(
            counts: c,
            mine: mine[id],
            reactors: reactors[id] ?? const <String, List<String>>{},
          ),
        ));
  }

  @override
  Future<String?> toggleReaction({
    required String messageId,
    required String emoji,
  }) async {
    final result = await _db.rpc('toggle_reaction', params: {
      'p_message': messageId,
      'p_emoji': emoji,
    });
    return result as String?;
  }

  @override
  Stream<String> watchReactionChanges(String chatId) {
    if (!reactionsOnChatChannel) {
      return _watchReactionChangesFromTable(chatId);
    }
    // نفس قناة المحادثة اللي الرسايل بتيجي عليها: التريجر على الجدول
    // بيبعت 'reaction_changed' عليها (patch_034). يعني قناة واحدة لكل
    // محادثة مفتوحة، ومفيش اشتراك في تغييرات الجدول بيوصل لكل الأجهزة.
    return _reactionSignals.stream
        .where((signal) => signal.chatId == chatId)
        .map((signal) => signal.messageId);
  }

  @override
  Stream<String> watchPinnedChanges(String chatId) {
    // نفس القناة: التريجر `tg_broadcast_pin` بيبعت `message_pinned` على
    // `chat:<id>`، فمفيش اشتراك زيادة ولا قناة لكل محادثة.
    return _pinSignals.stream.where((id) => id == chatId);
  }

  // ---------- استطلاع الرأي (patch_172) ----------

  @override
  Future<Map<String, Poll>> loadPolls({
    required String chatId,
    required List<String> messageIds,
  }) async {
    if (messageIds.isEmpty) return <String, Poll>{};
    final dynamic result = await _db.rpc(
      'poll_results',
      params: <String, dynamic>{
        'p_chat': chatId,
        'p_message_ids': messageIds,
      },
    );
    final Map<String, Poll> out = <String, Poll>{};
    if (result is List) {
      for (final dynamic row in result) {
        if (row is! Map) continue;
        final Poll poll = Poll.fromMap(Map<String, dynamic>.from(row));
        if (poll.messageId.isEmpty) continue;
        out[poll.messageId] = poll;
      }
    }
    return out;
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
    final Map<String, dynamic> params = <String, dynamic>{
      'p_chat': chatId,
      'p_question': question,
      'p_options': options,
      'p_allow_multiple': allowMultiple,
      'p_hide_voters': hideVoters,
      'p_closes_at': closesAt?.toUtc().toIso8601String(),
      'p_reply_to': replyTo,
      'p_client_msg_id': clientMsgId,
    };
    try {
      final dynamic result = await _db.rpc('create_poll', params: params);
      final CreatedPoll? created = _createdPollOf(result);
      if (created != null) invalidateChatListCache();
      return created;
    } on PostgrestException catch (e) {
      // إعادة الإرسال بعد انقطاع: نفس client_msg_id بيرجع 23505 من الفهرس
      // الفريد، والاستطلاع موجود فعلًا. بنرجّعه بدل ما نطلع خطأ للمستخدم
      // ونخلّيه يعمل استطلاع تاني مكرر.
      final String detail = '${e.message} ${e.details ?? ''}';
      final bool isDuplicate = e.code == '23505' &&
          (detail.contains('client_msg_id') ||
              detail.contains('messages_sender_client_uidx'));
      if (!isDuplicate || clientMsgId == null) rethrow;
      final ChatMessage? existing = await fetchByClientMsgId(
        chatId: chatId,
        clientMsgId: clientMsgId,
      );
      if (existing == null) rethrow;
      final Map<String, Poll> polls = await loadPolls(
        chatId: chatId,
        messageIds: <String>[existing.id],
      );
      final Poll? poll = polls[existing.id];
      if (poll == null) rethrow;
      invalidateChatListCache();
      return CreatedPoll(message: existing, poll: poll);
    }
  }

  /// بيقرا شكل `{message, poll}` اللي `create_poll` بترجّعه.
  CreatedPoll? _createdPollOf(dynamic result) {
    if (result is! Map) return null;
    final dynamic rawMessage = result['message'];
    final dynamic rawPoll = result['poll'];
    if (rawMessage is! Map || rawPoll is! Map) return null;
    try {
      return CreatedPoll(
        message: ChatMessage.fromMap(Map<String, dynamic>.from(rawMessage)),
        poll: Poll.fromMap(Map<String, dynamic>.from(rawPoll)),
      );
    } catch (_) {
      // شكل غير متوقع: الشاشة بتعامله كأن الإنشاء ما نجحش (بترجع للشبكة
      // بدل ما تحط رسالة ناقصة في المخزن).
      return null;
    }
  }

  @override
  Future<Poll?> votePoll({
    required String pollId,
    required List<String> optionIds,
  }) async {
    final dynamic result = await _db.rpc(
      'poll_vote',
      params: <String, dynamic>{
        'p_poll': pollId,
        'p_option_ids': optionIds,
      },
    );
    if (result is! Map) return null;
    return Poll.fromMap(Map<String, dynamic>.from(result));
  }

  @override
  Stream<String> watchPollChanges(String chatId) {
    // نفس قناة المحادثة اللي الرسايل والتفاعلات بتيجي عليها: التريجر
    // `tg_broadcast_poll_vote` بيبعت `poll_changed` عليها (patch_172).
    return _pollSignals.stream
        .where((signal) => signal.chatId == chatId)
        .map((signal) => signal.messageId);
  }

  /// المسار القديم: قناة زيادة + اشتراك في تغييرات الجدول.
  ///
  /// متساب كاحتياطي لو تريجر patch_034 لسه ما اتطبقش — التبديل من
  /// [reactionsOnChatChannel].
  Stream<String> _watchReactionChangesFromTable(String chatId) {
    // الجدول مش فيه chat_id، فبنسمع الجدول كله: RLS بتمنع أي صف مش من
    // رسايل انت عضو فيها. كل تغيير بيرجّع message_id والشاشة بتعيد السؤال.
    RealtimeChannel? channel;
    late final StreamController<String> controller;
    controller = StreamController<String>.broadcast(
      onListen: () {
        // قناة خاصة كمان: Postgres Changes مش بيفلتر DELETE بـRLS، فقناة
        // عامة معناها إن المشترك يستقبل حذف تفاعلات محادثات مش بتاعته.
        channel = _db.channel(
          'reactions:$chatId',
          opts: const RealtimeChannelConfig(private: true),
        )
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'message_reactions',
            callback: (payload) {
              final row = payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord;
              final id = row['message_id'];
              if (id is String && id.isNotEmpty && !controller.isClosed) {
                controller.add(id);
              }
            },
          )
          ..subscribe();
      },
      onCancel: () async {
        final current = channel;
        channel = null;
        if (current != null) {
          try {
            await _db.removeChannel(current);
          } catch (error, stack) {
            CrashReporting.record(error, stack, reason: 'realtime:remove_channel');
          }
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<List<ChatMessage>> myStarredMessages() async {
    final rows = await _db.rpc('my_starred_messages');
    final out = <ChatMessage>[];
    if (rows is List) {
      for (final row in rows) {
        if (row is! Map) continue;
        final map = Map<String, dynamic>.from(row);
        // الدالة بترجّع message_id بدل id
        map['id'] = map['message_id'];
        out.add(ChatMessage.fromMap(map));
      }
    }
    return out;
  }

  @override
  Future<void> setChatPhoto({required String chatId, String? path}) async {
    // RLS بتسمح للأدمن والمالك بس بتعديل صف المحادثة.
    await _db.from('chats').update({'photo_url': path}).eq('id', chatId);
  }

  @override
  Future<void> blockUser(String uid) async {
    final me = _db.auth.currentUser?.id;
    if (me == null) throw StateError('not signed in');
    await _db.from('blocked_users').insert(<String, dynamic>{
      'blocker_id': me,
      'blocked_id': uid,
    });
    _invalidateBootExtras();
    // المحادثة بتختفي من القايمة أول ما الحظر يتفعّل، وترجع أول ما يتفك.
    // الكاش القصير كان بيرجّع الصف القديم لحد reload يدوي — نفس عيلة
    // الأرشفة.
    invalidateChatListCache();
  }

  @override
  Future<void> unblockUser(String uid) async {
    final me = _db.auth.currentUser?.id;
    if (me == null) throw StateError('not signed in');
    await _db
        .from('blocked_users')
        .delete()
        .eq('blocker_id', me)
        .eq('blocked_id', uid);
    _invalidateBootExtras();
    invalidateChatListCache();
  }

  @override
  Future<int> myBlockedCount() async {
    // **من نفس مصدر القايمة** (`list_blocked_users`)، مش `count()` على
    // الجدول. السبب: مصدرين = إجابتين. `count()` على الجدول بيمر على RLS
    // (`blocked_users` بتسمح للمستخدم يقرا صفوفه — محاكاة دور
    // `authenticated` رجّعت صفوفه صح)، بس أي فرق مستقبلي في السياسة أو
    // الفلترة هيخلّي العداد والقايمة يتناقضوا من غير ما حد ياخد باله.
    // الـRPC `security definer` وبيقرا منه الشاشة، فالعداد بياخد منه كمان.
    final rows = await blockedUsers();
    return rows.length;
  }

  @override
  Future<List<AppUser>> blockedUsers() async {
    final rows = await _db.rpc('list_blocked_users');
    return <AppUser>[
      for (final row in rows as List)
        AppUser(
          id: (row as Map)['user_id'] as String? ?? '',
          username: row['username'] as String? ?? '',
          displayName: (row['display_name'] as String?) ?? '',
          onboarded: true,
        ),
    ];
  }

  @override
  Future<List<String>> myBlockedIds() async {
    final extras = await _bootExtrasOnce();
    final blocked = extras?['blocked'];
    if (blocked is List) {
      return <String>[
        for (final id in blocked)
          if (id is String) id,
      ];
    }
    // **نفس مصدر القايمة والعدّاد:** `list_blocked_users` (security definer).
    // القراءة المباشرة من `blocked_users` كانت بترجع فاضي لأن RLS مش
    // بتسمح للمستخدم يقرا صفوفه — فالبانر والقايمة والعدّاد كانوا بيدّوا
    // تلات إجابات مختلفة في نفس اللحظة.
    try {
      final rows = await _db.rpc('list_blocked_users');
      return <String>[
        for (final row in rows as List)
          if ((row as Map)['user_id'] is String) (row as Map)['user_id'] as String,
      ];
    } catch (_) {
      return <String>[];
    }
  }

  @override
  Future<void> leaveChat(String chatId, {String? heir}) async {
    final me = _db.auth.currentUser?.id;
    if (me == null) throw StateError('not signed in');
    // نداء واحد: المالك بيمرر الوارث، والسيرفر بيحوّل الملكية ويشيله في
    // نفس المعاملة. قبل كده كان تسليم ملكية + خروج كنداءين، ولو التاني
    // فشل كان المالك بقى أدمن وهو لسه في المجموعة.
    await _db.rpc('leave_chat', params: {
      'p_chat': chatId,
      'p_heir': heir,
    });
  }

  @override
  Future<void> removeMember({required String chatId, required String uid}) async {
    await _db.rpc('remove_chat_member', params: {'p_chat': chatId, 'p_user': uid});
  }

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
    try {
      return await _galleryPage(
        chatId: chatId,
        kind: kind,
        offset: offset,
        limit: limit,
        beforeSeq: beforeSeq,
        afterSeq: afterSeq,
        sort: sort,
        includeUnknownMime: true,
      );
    } catch (_) {
      // صياغة `or` على عمود JSON مش مدعومة في كل إصدارات PostgREST. لو
      // رفضها، بنرجع للفلتر القديم (بيستبعد الملفات من غير mime) بدل ما
      // تبويب الملفات كله يقع.
      if (kind != GalleryKind.file) rethrow;
      return _galleryPage(
        chatId: chatId,
        kind: kind,
        offset: offset,
        limit: limit,
        beforeSeq: beforeSeq,
        afterSeq: afterSeq,
        sort: sort,
        includeUnknownMime: false,
      );
    }
  }

  Future<GalleryPage> _galleryPage({
    required String chatId,
    required GalleryKind kind,
    required int offset,
    required int limit,
    required bool includeUnknownMime,
    int? beforeSeq,
    int? afterSeq,
    GallerySort sort = GallerySort.newest,
  }) async {
    // العدّاد استعلام لوحده (count فقط) والصفحة استعلام تاني — الاتنين
    // بيتنفذوا على السيرفر، فالعميل بيستلم [limit] صف بس مهما كان عدد
    // رسايل المحادثة.
    final counted = await _galleryTotal(chatId, kind, includeUnknownMime);
    // cursor: كل الصفحات اللي بعد أول واحدة بتتقرا «اللي قبل آخر seq
    // شفناه» — مش «بعد أول N عنصر». العناصر الجديدة اللي بتوصل فوق بتفضل
    // فوق ومش بتزح الصفحة الجاية.
    //
    // ترتيب «الأكبر» مالوش cursor (الحجم مش عمود فريد)، فبيترقّم بالإزاحة
    // زي أي ترتيب مش زمني.
    final rows = switch (sort) {
      GallerySort.newest => beforeSeq == null
          ? await _galleryQuery(chatId, kind, includeUnknownMime)
              .order('seq', ascending: false)
              .range(offset, offset + limit - 1)
          : await _galleryQuery(chatId, kind, includeUnknownMime)
              .lt('seq', beforeSeq)
              .order('seq', ascending: false)
              .limit(limit),
      GallerySort.oldest => afterSeq == null
          ? await _galleryQuery(chatId, kind, includeUnknownMime)
              .order('seq', ascending: true)
              .range(offset, offset + limit - 1)
          : await _galleryQuery(chatId, kind, includeUnknownMime)
              .gt('seq', afterSeq)
              .order('seq', ascending: true)
              .limit(limit),
      // `metadata->size` بيترتب رقميًا لو الحقل رقم في الـJSON، وبيرجع
      // للحجم المخزّن في الموديل لو السيرفر رفض الترتيب على مسار JSON
      // (شوف الـcatch في loadGallery).
      GallerySort.largest => await _galleryQuery(chatId, kind, includeUnknownMime)
          .order('metadata->size', ascending: false)
          .range(offset, offset + limit - 1),
    };
    final items = rows.map(ChatMessage.fromMap).toList(growable: false);
    final loadedTo = offset + items.length;
    // لو العدّاد رجع صفر (إصدار postgrest مختلف أو الرد مش رقم) منسيبش
    // المعرض يقف على صفحة واحدة: صفحة ممتلئة معناها إن فيه احتمال صفحة
    // تانية، فبنسيب الترقيم شغال لحد ما صفحة ترجع ناقصة.
    final total = counted > 0
        ? (counted < loadedTo ? loadedTo : counted)
        : (items.length >= limit ? loadedTo + 1 : loadedTo);
    return GalleryPage(items: items, total: total);
  }

  /// عدد عناصر المعرض. بيتقرأ من نفس الاستعلام بـ`count=exact` — السيرفر
  /// بيرجّع الرقم في الهيدر، فمفيش صفوف بتتحمّل عشان العدّاد.
  Future<int> _galleryTotal(
    String chatId,
    GalleryKind kind,
    bool includeUnknownMime,
  ) async {
    final dynamic value =
        await _galleryQuery(chatId, kind, includeUnknownMime)
            .count(CountOption.exact);
    if (value is int) return value;
    if (value is num) return value.toInt();
    // بعض إصدارات postgrest بترجّع الاستجابة كاملة بدل الرقم.
    try {
      final dynamic count = (value as dynamic).count;
      if (count is num) return count.toInt();
    } catch (_) {
      // مفيش حقل count — بنرجع صفر والسقف تحت بيصلّحه من طول الصفحة.
    }
    return 0;
  }

  /// استعلام المعرض: نفس الفلاتر للعدّاد والصفحة عشان الرقم يطابق اللي بيتعرض.
  PostgrestFilterBuilder<PostgrestList> _galleryQuery(
    String chatId,
    GalleryKind kind,
    bool includeUnknownMime,
  ) {
    final base = _db
        .from('messages')
        .select()
        .eq('chat_id', chatId)
        // الرسالة المحذوفة مش عنصر في المعرض — الشات بيعرضها كسطر «اتحذفت».
        .isFilter('deleted_at', null);
    switch (kind) {
      case GalleryKind.image:
        return base.eq('type', 'image');
      case GalleryKind.voice:
        return base.eq('type', 'voice');
      case GalleryKind.video:
        // الفيديو بيتخزن نوعه 'file' والفرق في الـmime (نفس قاعدة ChatMessage.isVideo).
        return base.eq('type', 'file').like('metadata->>mime', 'video/%');
      case GalleryKind.file:
        if (!includeUnknownMime) {
          return base
              .eq('type', 'file')
              .not('metadata->>mime', 'like', 'video/%');
        }
        // `NOT LIKE` على NULL بيرجّع NULL، فالملفات القديمة اللي مالهاش
        // mime كانت بتغيب عن التبويب خالص. بنضمها صريح.
        return base.eq('type', 'file').or(
              'metadata->>mime.is.null,metadata->>mime.not.like.video/*',
            );
      case GalleryKind.link:
        return base.eq('type', 'text').ilike('content', '%http%');
      case GalleryKind.sticker:
        return base.eq('type', 'sticker');
    }
  }
}

/// إشارة تغيير تفاعل، جاية على قناة المحادثة نفسها.
class _ReactionSignal {
  const _ReactionSignal({required this.chatId, required this.messageId});

  final String chatId;
  final String messageId;
}

/// إشارة تغيّر أصوات استطلاع: المحادثة والرسالة اللي الاستطلاع مربوط بيها.
class _PollSignal {
  const _PollSignal({required this.chatId, required this.messageId});

  final String chatId;
  final String messageId;
}

