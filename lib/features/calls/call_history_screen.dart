import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_list_cache.dart';
import '../../data/crash_reporting.dart';
import '../../domain/models/chat_summary.dart';

import '../../core/errors/app_failure.dart';
import '../../data/permission_service.dart';
import '../../core/haptics/app_haptics.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/app_fab.dart';
import '../../design/widgets/app_field.dart';
import '../../design/widgets/app_header.dart';
import '../settings/settings_widgets.dart';
import 'call_button.dart';
import 'call_dialer_screen.dart';
import 'favourites_store.dart';
import 'call_diagnostics_screen.dart';
import 'call_settings_screen.dart';
import 'call_models.dart';
import 'call_repository.dart';
import 'call_screen.dart' show formatCallDuration;
import 'new_call_screen.dart';
import '../../design/numerals.dart';
import '../../theme/call_tokens.dart';
import '../common/user_avatar.dart';

/// ساعة بديلة لاختبارات الرندر.
///
/// تسمية «إمتى» في صف السجل بتقارن بـ`DateTime.now()`: النهارده ← ساعة،
/// أمس ← «أمس»، وأقدم ← تاريخ + ساعة. يعني أي golden للتبويب بيبقى معتمد
/// على ساعة الجهاز، وأول ما اليوم يتغيّر الصف بيكتب «أمس» والصورة
/// القديمة ما بقتش مطابقة.
///
/// التستات بتثبّت الساعة من هنا، والإنتاج سايبها `null` = الساعة الحقيقية
/// زي ما هي (مفيش أي تغيير سلوك).
@visibleForTesting
DateTime? debugCallHistoryNow;

/// سجل المكالمات: كل المكالمات الصادرة والواردة، والفائتة بلون مميز.
///
/// ده المكان اللي المكالمة الفائتة بتبان فيه: الجدول بيسجل status=missed،
/// والشاشة دي بتعرضها في المحادثة اللي جت منها، وبزرار اتصال تاني.
class CallHistoryScreen extends StatefulWidget {
  const CallHistoryScreen({
    super.key,
    this.chatId,
    this.peerId,
    this.peerName,
    this.repository,
    this.showBack = true,
    this.notificationsAllowed,
    this.enableNotifications,
    this.favouritesStore,
    this.startCall,
    this.embedded = false,
  });

  /// الشاشة محطوطة جوّه تاب في شاشة المكالمة الجديدة: مفيش هيدر ولا
  /// زر عائم (التاب هو اللي بيدير الشريط)، والبحث بينزل فوق القايمة.
  final bool embedded;

  /// سهم الرجوع في الهيدر.
  ///
  /// الشاشة دي بتتفتح من مكانين: مسار مدفوع (من المحادثة/البروفايل) —
  /// وساعتها السهم لازم، و**تبويب «المكالمات»** — وساعتها مفيش حاجة
  /// يتقفل، فالسهم كان بيدوس ومفيش رد (اتشافت في الفحص: سجل المكالمات).
  final bool showBack;

  /// لو جاي من محادثة معينة: نعرض مكالماتها هي بس.
  final String? chatId;
  final String? peerId;
  final String? peerName;
  final CallRepository? repository;

  /// إذن الإشعارات مفتوح؟ `null` = المنصة مش بتقول الحالة (ويب/اختبار)،
  /// وساعتها مفيش بانر. بيتحقن في التست بدل قناة الأذونات.
  final Future<bool?> Function()? notificationsAllowed;

  /// «تشغيل» في البانر: بيطلب الإذن ويفتح إعدادات النظام لو مقفول نهائيًا.
  /// بيتحقن في التست.
  final Future<void> Function()? enableNotifications;

  /// مخزن المفضلة — بيتحقن في التست.
  final CallFavouritesStore? favouritesStore;

  /// بدء مكالمة من المفضلة — بيتحقن في التست بدل `CallService`.
  final void Function(String chatId, String peerId, String name)? startCall;

  @override
  State<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

/// فلتر سجل المكالمات — زي شرائح الـAPK: الكل / الفائتة / الصادرة.
enum CallHistoryFilter { all, missed, outgoing }

class _CallHistoryScreenState extends State<CallHistoryScreen> {
  late final CallRepository _repo = widget.repository ?? CallRepository();

  /// القايمة بتظهر أول ما أول استعلام يرجع، والأسماء بتتحدّث بعدها.
  /// قبل كده كنا بنستنى استعلامين ورا بعض، والشاشة تفضل سبينر — فأي لمسة
  /// في الفترة دي كانت بتضيع.
  List<CallSession>? _calls;
  Map<String, String> _names = const <String, String>{};
  String _mine = '';
  /// كاش القايمة اتقرا مرة واحدة للأسماء الاحتياطية.
  bool _cacheNamesRead = false;
  /// سبب فشل التحميل — قبل كده كان بوليان ورسالة واحدة («السجل محتاج
  /// نت») مهما كان السبب، فخطأ صلاحيات كان بيقول للمستخدم إن النت هو
  /// المشكلة.
  AppFailure? _failure;

  /// عدد المكالمات في الصفحة الواحدة، وعدد الصفوف الخام اللي اتجابت من
  /// السيرفر (قبل فلتر المحادثة) عشان `offset` الصفحة اللي بعدها.
  static const int _pageSize = 50;
  int _offset = 0;
  bool _hasMore = false;
  bool _loadingMore = false;
  CallHistoryFilter _filter = CallHistoryFilter.all;
  Set<String> _favourites = <String>{};

  /// المفضلة كأشخاص (جهة واحدة لكل واحد، بأحدث نجمة) — القسم اللي فوق
  /// القايمة بيعرضهم.
  List<FavouriteCall> _favouritePeople = const <FavouriteCall>[];

  late final CallFavouritesStore _favouritesStore =
      widget.favouritesStore ?? CallFavouritesStore.instance;

  /// البحث في السجل — بيتفتح من أيقونة في الهيدر، وبيشتغل على السجل كله
  /// مش على الصفحة اللي في الإيد.
  final TextEditingController _searchController = TextEditingController();
  bool _searching = false;
  String _query = '';

  /// بنكمّل صفحات أقدم في الخلفية وقت البحث: أول ٥٠ مكالمة مش كفاية لو
  /// اللي بتدوّر عليه مكالمته من شهرين.
  bool _loadingAllForSearch = false;

  /// وصلنا لسقف من السقفين، وفيه مكالمات أقدم لسه مش داخلة البحث.
  bool _searchCapped = false;

  /// سقف السجلات المقبولة: ١٠ صفحات (٥٠٠ مكالمة) **لعمر الشاشة**،
  /// والصفحة الأولى بتاعة [_load] محسوبة جوّاه. ده سقف الذاكرة واللي
  /// المستخدم شايفه، مش سقف شغل الشبكة.
  static const int _searchPageCap = 10;

  /// سقف الطلبات المرسلة: كل طلب بحث بيتحسب هنا **وقت إرساله**، ولو رجع
  /// قديم واتشال فاضل محسوب — الشغل اتعمل فعلًا. ده اللي بيحدّ شغل
  /// الشبكة، وهو اللي بيخلّي «اقفل/افتح» في حلقة آمنة.
  static const int _searchDispatchCap = 20;

  /// العدّادات على مستوى الشاشة مش البحث: قفل البحث وفتحه أو تغيير
  /// الكلمة مابيرجّعوهمش، وإلا «اقفل/افتح/اكتب» يفضل يسحب السجل زي
  /// «اكتب/اكتب/اكتب». بيرجعوا في [_load] بس — إعادة تحميل أول صفحة.
  int _searchDispatches = 0;
  int _searchPagesAccepted = 0;

  /// جيل البحث: بيتزوّد مع كل تغيير في النص، ومع المسح، ومع القفل. أي
  /// صفحة بترجع بجيل قديم بتتشال قبل ما تلمس الحالة.
  int _searchGeneration = 0;

  /// قفل الترقيم الواحد: البحث و«عرض المزيد» بيقروا نفس [_offset]، فلو
  /// اشتغلوا مع بعض هيطلبوا نفس الـoffset مرتين ويعدّوا على نطاق.
  bool _paging = false;

  /// إذن الإشعارات مقفول؟ البانر بيظهر هنا لأن المكالمة الفائتة أهم إشعار
  /// في التطبيق، وبتضيع في صمت لما الإذن يكون مقفول.
  bool _notificationsOff = false;

  /// المستخدم قفل البانر بنفسه — في الجلسة دي بس.
  bool _bannerDismissed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadFavourites());
    unawaited(_loadNotificationState());
  }

  Future<void> _loadNotificationState() async {
    bool? allowed;
    try {
      allowed = await (widget.notificationsAllowed ??
          _defaultNotificationsAllowed)();
    } catch (_) {
      allowed = null;
    }
    if (!mounted) return;
    // null = المنصة مش بتقول الحالة: مفيش بانر كدّاب.
    setState(() => _notificationsOff = allowed == false);
  }

  static Future<bool?> _defaultNotificationsAllowed() async {
    final state =
        await PermissionService.instance.status(AppPermission.notifications);
    if (state == null) return null;
    return state == PermissionState.granted;
  }

  Future<void> _enableNotifications() async {
    try {
      final custom = widget.enableNotifications;
      if (custom != null) {
        await custom();
      } else {
        final outcome = await PermissionService.instance
            .ensure(AppPermission.notifications);
        // مقفول نهائيًا: النظام مش هيسأل تاني، فالحل إعدادات الجهاز.
        if (outcome == PermissionOutcome.blocked) {
          await PermissionService.instance.openSettings(notifications: true);
        }
      }
    } catch (_) {
      // القناة مش موجودة (ويب/اختبار): البانر بيفضل زي ما هو.
    }
    if (!mounted) return;
    await _loadNotificationState();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFavourites() async {
    final list = await _favouritesStore.load();
    if (!mounted) return;
    // جهة واحدة لكل شخص: النجمة صف-بصف، والقسم بيعرض الناس مش المكالمات.
    final seen = <String>{};
    final people = <FavouriteCall>[
      for (final FavouriteCall f in list)
        if (seen.add(f.peerId)) f,
    ];
    // النجمة صف-بصف: مفتاحها رقم المكالمة نفسها. قبل كده كانت مفتاحها
    // جهة الاتصال، فنجمة واحدة كانت بتنجّم كل صفوف نفس الشخص (في سجل
    // المحادثة: الأربع كلهم).
    setState(() {
      _favourites = list
          .map((FavouriteCall f) => f.callId)
          .where((String id) => id.isNotEmpty)
          .toSet();
      _favouritePeople = people;
    });
  }

  Future<void> _toggleFavourite(CallSession call) async {
    final peerId = call.peerOf(_mine);
    final name = _names[peerId] ?? widget.peerName ?? '';
    final added = await _favouritesStore.toggle(FavouriteCall(
      peerId: peerId,
      chatId: call.chatId,
      name: name,
      callId: call.id,
    ));
    await _loadFavourites();
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(added ? 'اتضاف للمفضلة' : 'اتشال من المفضلة'),
    ));
  }

  List<CallSession> _filterChat(List<CallSession> calls) => widget.chatId == null
      ? calls
      : calls.where((call) => call.chatId == widget.chatId).toList();

  /// الفلتر بيشتغل على اللي اتحمّل فعلًا، مش على السيرفر: الصفحات بتتجاب
  /// لوحدها، والفلتر بيقلّب اللي في الإيد. عشان كده «مفيش نتايج للفلتر»
  /// حالة مختلفة عن «مفيش سجل» — التانية معناها مفيش مكالمات خالص.
  List<CallSession> _applyFilter(List<CallSession> calls) {
    switch (_filter) {
      case CallHistoryFilter.all:
        return calls;
      case CallHistoryFilter.missed:
        // كل صف حالته `missed` بيظهر هنا، من أي ناحية. قبل كده كان فيه
        // شرط `callerId != me` كمان، فصف «محدش رد» على جهاز المتصل كان
        // بيتخفي من الفلتر والسجل يبان فاضي وهو فيه مكالمة فائتة.
        // الاستثناء الوحيد: اللي أنا لغيتها بنفسي (end_reason=canceled) —
        // دي مش مكالمة فائتة، وبتتقرا في السجل «ألغيتها».
        // المرفوضة/الفاشلة بتفضل للمستقبل بس: عند المتصل دي «اترفضت»،
        // مش مكالمة فاتته.
        return calls
            .where((call) =>
                (call.status == CallStatus.missed &&
                    call.endReason != 'canceled') ||
                (call.callerId != _mine &&
                    (call.status == CallStatus.declined ||
                        call.status == CallStatus.failed)))
            .toList();
      case CallHistoryFilter.outgoing:
        return calls.where((call) => call.callerId == _mine).toList();
    }
  }

  /// chip فلتر واحد — نفس شكل شرائح قائمة الشات بالظبط (pill بحدود هادية،
  /// والمختار بيتعبّى بلمسة أكسنت خفيفة من غير علامة صح).
  Widget _filterChip(
      BuildContext context, CallHistoryFilter value, String label) {
    final selected = _filter == value;
    final accent = context.p.accent;
    // فلاتر السجل اختيار واحد من مجموعة: القارئ لازم يسمعها **radio** مش
    // checkbox. `ChoiceChip` بيعرّف نفسه كـcheckbox في شجرة الوصول، و
    // `inMutuallyExclusiveGroup` لوحدها مش بتغيّر الدور. فبنشيل دلالات
    // الشريحة (ExcludeSemantics) وبنعلن عقدة واحدة `checked` جوه مجموعة
    // متبادلة — دي اللي بتتقري radio على أندرويد وiOS — وبنوصّل التفعيل
    // بالضغط على العقدة نفسها.
    return Semantics(
      container: true,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: () {
        AppHaptics.trigger(AppHaptic.selection);
        setState(() => _filter = value);
      },
      child: ExcludeSemantics(
        child: ChoiceChip(
      showCheckmark: false,
      side: BorderSide(
        color: selected ? accent : context.colors.border,
        width: Sizes.borderWidth,
      ),
      // شفاف بأكسنت ألفاه صفر بدل اللون الخام، زي شرائح قائمة الشات.
      backgroundColor: accent.withValues(alpha: 0),
      selectedColor: accent.withValues(alpha: Opacities.a16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.circular(context.radii.pill),
      ),
      label: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: context.texts.labelMedium?.copyWith(
          color: selected ? accent : context.colors.textSecondary,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      labelPadding: EdgeInsets.symmetric(horizontal: context.spacing.xs),
      selected: selected,
      onSelected: (_) {
        AppHaptics.trigger(AppHaptic.selection);
        setState(() => _filter = value);
      },
        ),
      ),
    );
  }

  /// تفاصيل المكالمة: الاسم والنوع والوقت والمدة، وزر اتصال جوّه.
  ///
  /// واتساب بيفتح التفاصيل لما تدوس على الصف، وإعادة الاتصال على أيقونة
  /// التليفون بس — قبل كده الصف كله كان بيعيد الاتصال.
  void _showDetails(CallSession call, String peerName, VoidCallback callBack) {
    final outgoing = call.callerId == _mine;
    final missed = call.status == CallStatus.missed ||
        call.status == CallStatus.declined ||
        call.status == CallStatus.failed;
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u16, Space.u16, Space.u8),
              child: Text('تفاصيل المكالمة',
                  style: context.texts.titleMedium),
            ),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(peerName.isEmpty ? 'مستخدم' : peerName),
            ),
            ListTile(
              leading: Icon(outgoing ? Icons.call_made : Icons.call_received),
              title: Text(callStatusLabel(call, outgoing)),
              subtitle: Text('${callWhenLabel(call.startedAt)}'
                  '${call.durationSeconds != null && call.durationSeconds! > 0 ? ' · ${formatCallDuration(Duration(seconds: call.durationSeconds!))}' : ''}'),
              textColor: missed ? context.colors.danger : null,
            ),
            ListTile(
              leading: const Icon(Icons.call_rounded),
              title: const Text('اتصال'),
              onTap: () {
                Navigator.of(context).pop();
                callBack();
              },
            ),
            // حذف المدخل **عند صاحبه بس**: القاعدة بتعلّم عمود الإخفاء
            // بتاع المستخدم الحالي (`hide_call_for_me`)، فالطرف التاني
            // بيفضل شايف مكالمته. كان البند ناقص في العميل: الدالة
            // موجودة من غير أي زرار بيوصلها.
            ListTile(
              leading: Icon(Icons.delete_outline, color: context.colors.danger),
              title: Text('حذف من السجل',
                  style: TextStyle(color: context.colors.danger)),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(_hideEntry(call));
              },
            ),
          ],
        ),
      ),
    );
  }

  /// ضغط مطوّل على صف المكالمة = حذف المدخل (نفس طريقة واتساب).
  ///
  /// التأكيد قبل الحذف: الحذف مالوش رجعة من الواجهة، والضغط المطوّل ممكن
  /// يحصل بالغلط أثناء السكرول.
  Future<void> _confirmHideEntry(CallSession call) async {
    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تحذف المكالمة من السجل؟'),
        content: const Text(
            'بتتشال من سجلك انت بس — الطرف التاني بيفضل شايف مكالمته.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'حذف',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _hideEntry(call);
  }

  /// حذف مدخل من السجل عند المستخدم الحالي.
  ///
  /// الصف واحد للطرفين، فالحذف المباشر بيمسحه عند الاتنين — الدالة بتخفي
  /// عندي بس. الشاشة بتشيل الصف بعد نجاح النداء فقط: لو الشبكة وقعت
  /// الصف بيفضل ظاهر بدل ما يختفي ويظهر تاني مع أول تحديث.
  Future<void> _hideEntry(CallSession call) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await _repo.hideCallForMe(call.id);
    } catch (_) {
      if (!mounted) return;
      messenger?.showSnackBar(
        const SnackBar(content: Text('مش قادر أحذف المدخل — جرّب تاني')),
      );
      return;
    }
    if (!mounted) return;
    setState(() {
      final List<CallSession>? list = _calls;
      if (list != null) {
        _calls = list.where((CallSession c) => c.id != call.id).toList();
      }
    });
    messenger?.showSnackBar(const SnackBar(content: Text('اتشال من السجل')));
  }

  Future<void> _load() async {
    final result = await guard(
      () => _repo.recentCalls(limit: _pageSize),
      stage: 'calls.history.load',
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() => _failure = result.failure);
      return;
    }
    // إعادة تحميل أول صفحة = الشاشة بتبدأ من جديد: سقف المقبول بيرجع
    // للصفحة الأولى اللي لسه بنجيبها دلوقتي، وسقف المرسل لصفر.
    _searchPagesAccepted = 1;
    _searchDispatches = 0;
    _searchGeneration++;
    final page = result.value!;
    // الجلسة ممكن ما تكونش رجعت لسه: `myUid` بيقرا `auth.currentUser`، ولو
    // فاضي `peerOf('')` بيرجّع `callerId` — يعني الصف بيعرض **اسم المتصل**
    // بدل الطرف التاني. فبنستنى الجلسة بدل ما نحسب غلط.
    final mine = await _resolveMyUid();
    final filtered = _filterChat(page);
    if (!mounted) return;
    setState(() {
      _calls = filtered;
      _mine = mine;
      _failure = null;
      _offset = page.length;
      _hasMore = page.length == _pageSize;
    });
    await _loadNames(filtered, mine);
  }

  /// صفحة كمان تحت القايمة: أي مكالمة أقدم من أول ٥٠ بتظهر بالضغط على
  /// «عرض المزيد» بدل ما تفضل مستخبية.
  Future<void> _loadMore() async {
    if (_paging || !_hasMore) return;
    _paging = true;
    setState(() => _loadingMore = true);
    try {
      // الـoffset بيتقري مرة واحدة قبل الطلب، ومفيش حد تاني بيغيّره في
      // نفس اللحظة لأن [_paging] مقفول.
      final offset = _offset;
      final page = await _repo.recentCalls(limit: _pageSize, offset: offset);
      final filtered = _filterChat(page);
      if (!mounted) return;
      setState(() {
        _calls = <CallSession>[...?_calls, ...filtered];
        _offset = offset + page.length;
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
      await _loadNames(filtered, _mine);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    } finally {
      _paging = false;
    }
  }

  /// معرّف المستخدم الحالي، مع استنظار قصير لو الجلسة لسه ما رجعتش.
  ///
  /// من غير كده `peerOf('')` بيرجّع `callerId`، فالسجل يعرض اسم المتصل في
  /// كل صف — عيب حقيقي مش مجرد اسم ناقص.
  Future<String> _resolveMyUid() async {
    const int attempts = 6;
    for (int attempt = 0; attempt < attempts; attempt++) {
      final String uid = _repo.myUid ?? '';
      if (uid.isNotEmpty) return uid;
      if (attempt < attempts - 1) {
    await Future<void>.delayed(Dwell.afterSheetClose);
      }
    }
    return '';
  }

  Future<void> _loadNames(List<CallSession> calls, String mine) async {
    // من غير `mine` مفيش طريقة نعرف مين الطرف التاني في المكالمة — أي اسم
    // هنا هيبقى تخمين، فالأحسن نسيب الاسم العام بدل اسم غلط.
    if (calls.isEmpty || mine.isEmpty) return;
    // الاسم من الجهاز الأول (لو موجود) عشان يظهر من غير استنظار الشبكة.
    await _fillNamesFromCache(mine);
    final Map<String, String> names;
    try {
      names = await _repo.namesFor(calls.map((call) => call.peerOf(mine)));
    } catch (error) {
      // فشل الاستعلام (شبكة/صلاحيات) كان بيضيع بهدوء وكل الصفوف تبقى
      // «مستخدم» من غير أثر نقدر نتتبعه. بنسجّل السبب، والأسماء اللي جت
      // من الكاش فضلت معروضة بدل ما الشاشة تقع كلها على الاسم العام.
      CrashReporting.log('calls.history.names: $error');
      return;
    }
    if (!mounted) return;
    // اسم السيرفر بيكسب: الكاش ممكن يكون قديم بعد تغيير الاسم.
    setState(() => _names = <String, String>{..._names, ...names});
  }

  /// أسماء احتياطية من كاش قايمة المحادثات — نفس الاسم اللي القايمة بتعرضه.
  ///
  /// `profiles_public` هو المصدر الأول، بس لما يرجع فاضي (صف ناقص) أو يفشل
  /// (شبكة/صلاحيات) كان الصف بيسيب الاسم العام «مستخدم» — والاسم موجود
  /// أصلًا على الجهاز في كاش القايمة، وده اللي واتساب بيعمله: السجل بيوريك
  /// نفس الاسم اللي في قايمة المحادثات. الكاش مش بيتغير هنا، بيتقرا بس.
  Future<void> _fillNamesFromCache(String mine) async {
    if (_cacheNamesRead || mine.isEmpty) return;
    _cacheNamesRead = true;
    List<ChatSummary> chats;
    try {
      chats = await ChatListCache.instance.load(mine);
    } catch (error) {
      CrashReporting.log('calls.history.cache: $error');
      return;
    }
    if (chats.isEmpty) return;
    final Map<String, String> cached = <String, String>{};
    for (final ChatSummary chat in chats) {
      if (chat.isGroup) continue;
      final String? uid = chat.otherUid(mine);
      if (uid == null || uid.isEmpty) continue;
      final String name = chat.nameOf(uid).trim();
      if (name.isEmpty) continue;
      cached[uid] = name;
    }
    if (cached.isEmpty || !mounted) return;
    // الموجود (اسم السيرفر) بيكسب لو كان أسبق.
    setState(() => _names = <String, String>{...cached, ..._names});
  }

  /// بانر «الإشعارات متوقفة. تشغيل» فوق القايمة، بشكل واتساب: خلفية خضرا
  /// غامقة، النص عادي وكلمة «تشغيل» بالأكسنت، وقفل على الطرف.
  Widget _notificationsBanner() {
    final palette = context.p;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16, Space.u8, Space.u16, Space.u0),
      child: Container(
        key: const Key('notifications-off-banner'),
        decoration: BoxDecoration(
          color: palette.accentSoft,
          borderRadius: BorderRadius.circular(Radii.r12),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u12, Space.u4, Space.u4, Space.u4),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.notifications_off_outlined,
              size: Sizes.iconMd,
              color: palette.accent,
            ),
            const SizedBox(width: Space.u8),
            Expanded(
              child: Text(
                'الإشعارات متوقفة.',
                style: context.texts.bodyMedium
                    ?.copyWith(color: palette.textPrimary),
              ),
            ),
            TextButton(
              key: const Key('notifications-off-enable'),
              onPressed: () => unawaited(_enableNotifications()),
              style: TextButton.styleFrom(
                foregroundColor: palette.accent,
                padding: const EdgeInsets.symmetric(horizontal: Space.u8),
                minimumSize: const Size(Space.u0, Sizes.touchTargetMin),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('تشغيل'),
            ),
            IconButton(
              key: const Key('notifications-off-dismiss'),
              tooltip: 'إخفاء التنبيه',
              icon: const Icon(Icons.close_rounded, size: Sizes.iconSm),
              color: palette.textSecondary,
              onPressed: () => setState(() => _bannerDismissed = true),
            ),
          ],
        ),
      ),
    );
  }

  /// مكالمة من المفضلة: المفضلة معاها chatId وpeerId، فبتتصل على طول.
  void _callFavourite(FavouriteCall favourite) {
    final custom = widget.startCall;
    if (custom != null) {
      custom(favourite.chatId, favourite.peerId, favourite.name);
      return;
    }
    VoiceCall.launch(
      context,
      chatId: favourite.chatId,
      peerId: favourite.peerId,
      peerName: favourite.name,
    );
  }

  /// «إضافة إلى المفضلة»: بنختار من الناس اللي في السجل نفسه.
  ///
  /// النجمة على الصف بتضيف مكالمة، والقسم ده بيضيف شخص — من غير ما
  /// نطلب منه يدوّر على صف قديم في السجل عشان ينجّمه.
  Future<void> _addFavourite() async {
    final mine = _mine;
    final seen = <String>{};
    final candidates = <FavouriteCall>[
      for (final CallSession call in _calls ?? const <CallSession>[])
        if (seen.add(call.peerOf(mine)))
          FavouriteCall(
            peerId: call.peerOf(mine),
            chatId: call.chatId,
            name: _names[call.peerOf(mine)] ?? '',
          ),
    ];
    final existing = _favouritePeople.map((FavouriteCall f) => f.peerId).toSet();
    final pick = await showModalBottomSheet<FavouriteCall>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u16, Space.u16, Space.u8),
              child: Text('إضافة إلى المفضلة',
                  style: context.texts.titleMedium),
            ),
            if (candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.all(Space.u16),
                child: Text('مفيش حد في السجل يتضاف',
                    style: context.texts.bodyMedium
                        ?.copyWith(color: context.p.textSecondary)),
              ),
            for (final FavouriteCall person in candidates)
              ListTile(
                leading: UserAvatar(name: person.name, radius: Sizes.iconMd),
                title: Text(person.name.isEmpty ? person.peerId : person.name),
                trailing: existing.contains(person.peerId)
                    ? Icon(Icons.check_rounded, color: context.p.accent)
                    : null,
                onTap: () => Navigator.of(context).pop(person),
              ),
          ],
        ),
      ),
    );
    if (pick == null || !mounted) return;
    if (existing.contains(pick.peerId)) return;
    await _favouritesStore.toggle(pick);
    await _loadFavourites();
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('اتضاف للمفضلة')),
    );
  }

  /// قسم المفضلة فوق القايمة: العنوان، شريط الأشخاص، وصف الإضافة.
  Widget _favouritesSection() {
    final palette = context.p;
    return Column(
      key: const Key('favourites-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16, Space.u12, Space.u16, Space.u4),
          child: Text(
            'المفضلة',
            style: context.typography.sectionHeader
                .copyWith(color: palette.textMuted),
          ),
        ),
        if (_favouritePeople.isNotEmpty)
          SizedBox(
            height: Space.u88,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, 0, Space.u16, 0),
              itemCount: _favouritePeople.length,
              itemBuilder: (BuildContext context, int index) {
                final FavouriteCall person = _favouritePeople[index];
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: Space.u12),
                  child: InkWell(
                    key: Key('favourite-tile-${person.peerId}'),
                    borderRadius: BorderRadius.circular(Radii.r12),
                    onTap: () => _callFavourite(person),
                    child: SizedBox(
                      width: Space.u56,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          UserAvatar(
                              name: person.name, radius: Sizes.iconMd),
                          const SizedBox(height: Space.u4),
                          Text(
                            person.name.isEmpty ? person.peerId : person.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.labelSmall
                                ?.copyWith(color: palette.textPrimary),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        InkWell(
          key: const Key('add-favourite-row'),
          onTap: () => unawaited(_addFavourite()),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16, Space.u4, Space.u16, Space.u4),
            child: Row(
              children: <Widget>[
                Icon(Icons.person_add_alt_1_outlined,
                    size: Sizes.iconMd, color: palette.accent),
                const SizedBox(width: Space.u12),
                Text(
                  'إضافة إلى المفضلة',
                  style: context.texts.bodyMedium
                      ?.copyWith(color: palette.textPrimary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// فتح/قفل خانة البحث. القفل بيمسح النص، فالشاشة ترجع زي ما كانت.
  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchController.clear();
        _query = '';
        _searchCapped = false;
        // جيل جديد = أي صفحة في الطريق بتتشال.
        _searchGeneration++;
      }
    });
  }

  void _clearSearch() {
    setState(() {
      _searchController.clear();
      _query = '';
      _searchCapped = false;
      _searchGeneration++;
    });
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
      _searchCapped = false;
      // كل تعديل بيبطل أي صفحة في الطريق.
      _searchGeneration++;
    });
    if (value.trim().isEmpty) return;
    unawaited(_loadAllForSearch());
  }

  /// بيكمّل السجل لحد آخر صفحة (بسقف) وقت ما فيه بحث شغّال.
  ///
  /// البحث في اللي اتحمّل بس كان هيرجّع «مفيش نتايج» لشخص مكالمته من
  /// شهرين — وده بالظبط اللي بيخلّي المستخدم يدوّر في السجل بإيده.
  Future<void> _loadAllForSearch() async {
    // طلب واحد في المرة: نفس القفل اللي «عرض المزيد» بياخده.
    if (_paging || !_hasMore) return;
    if (_query.trim().isEmpty) return;
    if (_searchPagesAccepted >= _searchPageCap ||
        _searchDispatches >= _searchDispatchCap) {
      setState(() => _searchCapped = true);
      return;
    }
    final generation = _searchGeneration;
    _paging = true;
    var restart = false;
    setState(() {
      _loadingAllForSearch = true;
      _searchCapped = false;
    });
    try {
      while (mounted &&
          _hasMore &&
          _searchPagesAccepted < _searchPageCap &&
          _searchDispatches < _searchDispatchCap &&
          generation == _searchGeneration) {
        // النص اتفضّى أو البحث اتقفل بعد آخر طلب: مفيش طلب جديد.
        if (_query.trim().isEmpty) break;
        final offset = _offset;
        // سقف المرسل بيتصرف هنا، قبل الطلب. الصفحة المتروكة بعد كده
        // بتفضل محسوبة عليه.
        _searchDispatches++;
        final page = await _repo.recentCalls(limit: _pageSize, offset: offset);
        if (!mounted) return;
        if (generation != _searchGeneration) {
          // جيل قديم: النتيجة كلها بتتشال — مفيش _calls، مفيش _offset،
          // ومفيش زيادة في سقف المقبول. الـoffset بيفضل زي ما هو، فالطلب
          // الجاي بيطلب نفس النطاق اللي ما اتحمّلش (إعادة محاولة مقصودة).
          restart = true;
          return;
        }
        final filtered = _filterChat(page);
        setState(() {
          _calls = <CallSession>[...?_calls, ...filtered];
          _offset = offset + page.length;
          _hasMore = page.length == _pageSize;
          _searchPagesAccepted++;
        });
        await _loadNames(filtered, _mine);
        if (!mounted) return;
        // صفحة فاضية = خلص السجل، مفيش داعي نطلب تاني.
        if (page.isEmpty) break;
      }
      if (!mounted) return;
      setState(() {
        _loadingAllForSearch = false;
        _searchCapped = _hasMore &&
            (_searchPagesAccepted >= _searchPageCap ||
                _searchDispatches >= _searchDispatchCap);
      });
    } catch (_) {
      // البحث بيفضل شغّال على اللي اتحمّل: مشكلة الشبكة مش سبب لمسح النص.
      if (!mounted) return;
      setState(() => _loadingAllForSearch = false);
    } finally {
      _paging = false;
      if (mounted) {
        if (_loadingAllForSearch) {
          setState(() => _loadingAllForSearch = false);
        }
        // جيل جديد اتكتب أثناء الطلب: بنبدأ من جديد بالجيل الحالي.
        if (restart && _query.trim().isNotEmpty && _hasMore) {
          unawaited(_loadAllForSearch());
        }
      }
    }
  }

  /// البحث: بالاسم الظاهر، أو بمعرّف الطرف التاني (اليوزرنيم/الـuid)، أو
  /// بمعرّف المحادثة.
  ///
  /// مفيش رقم تليفون في صف المكالمة نفسه (`CallSession` فيها المعرّفات
  /// بس)، فالرقم مش حقل بحث هنا — بدل ما ندوّر في حقل مش موجود.
  List<CallSession> _applySearch(List<CallSession> calls) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return calls;
    return calls.where((CallSession call) {
      final peer = call.peerOf(_mine);
      final name = (_names[peer] ?? '').toLowerCase();
      return name.contains(query) ||
          peer.toLowerCase().contains(query) ||
          call.chatId.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final calls = _calls;
    final filtered =
        calls == null ? const <CallSession>[] : _applyFilter(calls);
    final shown = _applySearch(filtered);
    final searchingText = _query.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: widget.embedded
          ? null
          : SettingsAppBar(
        'سجل المكالمات',
        back: widget.showBack,
        // خانة البحث في الهيدر نفسه، زي الإعدادات وقايمة المحادثات.
        search: _searching
            ? AppHeaderSearch(
                controller: _searchController,
                onClose: _toggleSearch,
                hintText: 'دوّر بالاسم أو المعرّف',
                onChanged: _onQueryChanged,
              )
            : null,
        actions: <Widget>[
          if (!_searching)
            IconButton(
              tooltip: 'بحث في المكالمات',
              icon: const Icon(Icons.search_rounded),
              onPressed: _toggleSearch,
            ),
          // «مكالمة جديدة»: اختيار جهة اتصال بالاسم من التبويب. الزر
          // العائم فضل على لوحة الأرقام زي ما هو — ده مسار زيادة، مش بديل.
          IconButton(
            tooltip: 'مكالمة جديدة',
            icon: const Icon(Icons.add_ic_call_outlined),
            onPressed: () => Navigator.of(context).push(
              AppPageRoute<void>(builder: (_) => const NewCallScreen()),
            ),
          ),
          IconButton(
            tooltip: 'تشخيص المكالمات',
            icon: const Icon(Icons.monitor_heart_outlined),
            onPressed: () => Navigator.of(context).push(
              AppPageRoute<void>(
                builder: (_) => const CallDiagnosticsScreen(),
              ),
            ),
          ),
          // الشاشة بقت موجودة فعلًا: نغمة الرنين والاهتزاز وشكل الإشعار،
          // وإذن الشاشة الكاملة جوّاها.
          IconButton(
            tooltip: 'إعدادات المكالمات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              AppPageRoute<void>(builder: (_) => const CallSettingsScreen()),
            ),
          ),
        ],
      ),
      // نفس الزر العائم بتاع قائمة المحادثات (`AppFab`): قبل كده كان
      // `FloatingActionButton` خام، فكان بياخد لون M3 التلقائي (أخضر
      // باهت) ويطلع بشكل تاني خالص لنفس الدور.
      floatingActionButton: widget.embedded
          ? null
          : AppFab(
        label: 'لوحة الأرقام',
        icon: Icons.dialpad_rounded,
        onPressed: () => Navigator.of(context).push(
          AppPageRoute<void>(builder: (_) => const CallDialerScreen()),
        ),
      ),
      body: DesktopSettingsBody(
        child: Column(
          children: <Widget>[
            // جوّه تاب مفيش هيدر، فالبحث اللي كان أيقونة في الهيدر بينزل
            // هنا بنفس الكنترولر والحالة — مش نسخة تانية من البحث.
            if (widget.embedded)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16, Space.u8, Space.u16, Space.u8),
                child: AppField(
                  key: const Key('embedded-history-search'),
                  controller: _searchController,
                  hintText: 'دوّر بالاسم أو المعرّف',
                  leadingIcon: Icons.search,
                  semanticLabel: 'بحث في المكالمات',
                  minHeight: Space.u40,
                  onChanged: _onQueryChanged,
                ),
              ),
            if (_notificationsOff && !_bannerDismissed) _notificationsBanner(),
            // المفضلة فوق القايمة، زي واتساب: ناس بنتصل بيهم كتير.
            //
            // القسم بيظهر بس لما فيه مفضّل واحد على الأقل: عنوان فاضي أو
            // صف «إضافة» لوحده فوق قايمة مش حاجة المستخدم الجديد محتاج
            // يشوفها. أول مفضّل بيتضاف من النجمة على الصف (زرار موجود
            // أصلاً)، وبعد كده الصف ده بيوسّع القايمة.
            if (_favouritePeople.isNotEmpty) _favouritesSection(),
            // شرائح الـAPK: الكل / الفائتة / الصادرة — بتفلتر اللي اتحمّل.
            if (calls != null && calls.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u8, Space.u8, Space.u8, Space.u4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: context.spacing.sm,
                    runSpacing: context.spacing.xs,
                    children: <Widget>[
                      _filterChip(context, CallHistoryFilter.all, 'الكل'),
                      _filterChip(context, CallHistoryFilter.missed, 'الفائتة'),
                      _filterChip(context, CallHistoryFilter.outgoing, 'الصادرة'),
                    ],
                  ),
                ),
              ),
            // البحث بيكمّل صفحات أقدم: بنقول إنه بيدوّر بدل ما القايمة
            // تبان ناقصة من غير سبب.
            if (_searching && _loadingAllForSearch)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16, 0, Space.u16, Space.u4),
                child: Row(
                  children: <Widget>[
                    const SizedBox(
                      width: Space.u16,
                      height: Space.u16,
                      child: CircularProgressIndicator(
                          strokeWidth: Sizes.spinnerStroke),
                    ),
                    const SizedBox(width: Space.u8),
                    Text(
                      'بيدوّر في السجل كله…',
                      style: context.texts.labelMedium
                          ?.copyWith(color: context.colors.textSecondary),
                    ),
                  ],
                ),
              ),
            Expanded(
              // حالة واحدة بس: خطأ ← تحميل ← فاضي ← بيانات.
              child: calls == null
          ? Center(
              child: _failure != null
                  ? AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'مش قادر أجيب السجل',
                      description: _failure!.message,
                      isError: true,
                      actionLabel: AppFailure.retryLabel,
                      onAction: () async {
                        setState(() => _failure = null);
                        unawaited(_load());
                      },
                    )
                  : const CircularProgressIndicator(),
            )
          : calls.isEmpty
              ? AppEmptyState(
                  icon: Icons.call_outlined,
                  title: 'مفيش مكالمات لسه',
                  description: 'أول مكالمة صوتية بينك وبين حد هتظهر هنا '
                      'بوقتها ومدتها، وتقدر ترد تتصل بضغطة على الصف.',
                  // الـAPK بيحط إجراء في الحالة الفاضية؛ عندنا أقرب حاجة
                  // إننا نرجّعه للمحادثات اللي منها يبدأ مكالمة.
                  actionLabel: 'مكالمة جديدة',
                  onAction: () async {
                    await Navigator.of(context).push(
                      AppPageRoute<void>(
                          builder: (_) => const CallDialerScreen()),
                    );
                  },
                )
              : shown.isEmpty && searchingText
                  // بحث من غير نتايج: الرسالة بتقول إن البحث هو اللي مفيش
                  // فيه حاجة، مش إن السجل فاضي.
                  ? AppEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'مفيش نتايج',
                      description: 'مفيش مكالمة بالاسم أو المعرّف ده'
                          '${_searchCapped ? ' في اللي اتحمّل من السجل' : ''}.',
                      actionLabel: 'مسح البحث',
                      onAction: () async => _clearSearch(),
                    )
              : shown.isEmpty
                  // فلتر من غير نتايج ≠ سجل فاضي: الرسالة بتقول إن الفلتر
              // اللي مختار هو اللي مفيش فيه حاجة.
              ? AppEmptyState(
                  icon: _filter == CallHistoryFilter.missed
                      ? Icons.call_missed_outlined
                      : Icons.call_made,
                  title: _filter == CallHistoryFilter.missed
                      ? 'مفيش مكالمات فائتة'
                      : 'مفيش مكالمات صادرة',
                  description: 'السجل فيه مكالمات، بس مفيش ولا واحدة داخلة '
                      'في الفلتر ده.',
                  actionLabel: 'مسح الفلتر',
                  onAction: () => setState(
                      () => _filter = CallHistoryFilter.all),
                )
              : ListView.separated(
                  // الزر العائم الذهبي (لوحة الأرقام) بيطفو فوق الجسم، وكان
                  // بيغطي آخر صف في القايمة على ٣٦٠dp: آخر صف مكانش بيتشاف
                  // ولا يتلمس. الحشو ده بيسيب مساحة بقده (الزر + هامشه)
                  // تحت آخر صف. جوّه التاب مفيش زر عائم، فمفيش حشو.
                  padding: EdgeInsetsDirectional.only(
                    bottom: widget.embedded ? 0 : Sizes.fab + Space.u16,
                  ),
                  itemCount: shown.length + (_hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const Divider(
                    height: CallTokens.historyDividerThickness,
                    thickness: CallTokens.historyDividerThickness,
                    indent: CallTokens.historyDividerIndent,
                    endIndent: Space.u16,
                  ),
                  itemBuilder: (context, index) {
                    if (index >= shown.length) {
                      return ListTile(
                        onTap: _paging ? null : _loadMore,
                        title: Center(
                          child: _loadingMore
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Text('عرض المزيد'),
                        ),
                      );
                    }
                    final call = shown[index];
                    final peerName =
                        _names[call.peerOf(_mine)] ?? widget.peerName ?? '';
                    void callBack() => VoiceCall.launch(
                          context,
                          chatId: call.chatId,
                          peerId: call.peerOf(_mine),
                          peerName: peerName,
                        );
                    return _CallRow(
                      call: call,
                      mine: _mine,
                      peerName: peerName,
                      onCallBack: callBack,
                      onTap: () => _showDetails(call, peerName, callBack),
                      onLongPress: () => _confirmHideEntry(call),
                      isFavourite: _favourites.contains(call.id),
                      onToggleFavourite: () => _toggleFavourite(call),
                      // الصف كله بيتصل تاني، مش أيقونة صغيرة بس: قبل كده
                      // اللمس على الصف مكانش بيعمل حاجة خالص.
                    );
                  },
                ),
            ),
            // سقف البحث: بنقول إن فيه أقدم مش داخل البحث بدل ما النتيجة
            // تبان كاملة وهي مش كاملة.
            if (_searchCapped)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16, Space.u4, Space.u16, Space.u8),
                child: Text(
                  'لسه فيه مكالمات أقدم من كده مش داخلة في البحث',
                  style: context.texts.labelSmall
                      ?.copyWith(color: context.colors.textSecondary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String callStatusLabel(CallSession call, bool outgoing) {
    // الحالة الأول، وبعدها سبب النهاية.
    //
    // قبل كده `endReason == 'canceled'` كان بيتقرا **قبل** الحالة، فأي
    // مكالمة اتصلت وخلصت (ended/accepted) وسبب نهايتها canceled كانت
    // بتطلع «ألغيتها» باللون الأحمر — يعني سجل كله فايت وهو فيه مكالمات
    // واردة وصادرة. سبب النهاية بيفرق في حالة «محدش رد» بس.
    switch (call.status) {
      case CallStatus.missed:
        if (!outgoing) return 'مكالمة فائتة';
        // المتصل اللي لغى قبل الرد مش "من غير رد" — هو اللي قفل.
        return call.endReason == 'canceled'
            ? 'ألغيتها'
            : 'مكالمة صادرة بدون رد';
      case CallStatus.declined:
        return outgoing ? 'اترفضت' : 'مرفوضة';
      case CallStatus.failed:
        return 'فشلت';
      case CallStatus.ended:
      case CallStatus.accepted:
        return outgoing ? 'مكالمة صادرة' : 'مكالمة واردة';
      case CallStatus.ringing:
        return 'جارية';
    }
  }

/// نوع المكالمة **في صف السجل**: صيغة قصيرة (كلمة واحدة) عشان السطر ما
/// يتقصّرش على 320.
///
/// قبل كده الصف كان بيستخدم [callStatusLabel] الطويل («مكالمة صادرة بدون
/// رد») مع التاريخ والوقت في سطر واحد، فالنص كان بيتقصّر لـ«مكالمة …» —
/// يعني النوع نفسه كان بيضيع. الاسم الطويل لسه مستخدم في شيت تأكيد
/// المكالمة، اللي عنده مساحة.
String callRowLabel(CallSession call, bool outgoing) {
  switch (call.status) {
    case CallStatus.missed:
      if (!outgoing) return 'فائتة';
      return call.endReason == 'canceled' ? 'ألغيتها' : 'بدون رد';
    case CallStatus.declined:
      return outgoing ? 'اترفضت' : 'مرفوضة';
    case CallStatus.failed:
      return 'فشلت';
    case CallStatus.ended:
    case CallStatus.accepted:
      return outgoing ? 'صادرة' : 'واردة';
    case CallStatus.ringing:
      return 'جارية';
  }
}

/// نص «إمتى» في صف سجل المكالمات: الساعة لو النهارده، «أمس» لو امبارح،
/// وإلا التاريخ + الساعة.
///
/// `now` بارامتر اختياري عشان التست يثبّت الساعة: قبل كده كانت الدالة
/// بتقرا `DateTime.now()` جوّاها، فأي تست بيحط تاريخ مطلق كان بيكسر لما
/// اليوم يتغيّر (وده اللي حصل مع نص الليل).
String callWhenLabel(DateTime at, {DateTime? now}) {
  final DateTime ref = now ?? DateTime.now();
  final DateTime today = DateTime(ref.year, ref.month, ref.day);
  final DateTime day = DateTime(at.year, at.month, at.day);
  final String hm = Ar.clock12(at);
  if (day == today) return _noWrap(hm);
  if (today.difference(day).inDays == 1) return _noWrap('أمس $hm');
  return _noWrap('${Ar.dayMonth(at)} $hm');
}

/// مسافة غير قابلة للكسر (U+00A0) جوه «إمتى».
///
/// على ٣٦٠dp الصف كان بيلف على ٣ سطور: «٢٤/١٢ ١٢:٥٧» على سطر، و«ص»
/// لوحده على سطر تحته — لأن المسافة العادية بين الوقت والعلامة مكان
/// كسر مسموح. النص واحد ما بيتغيّرش، بس مابيتكسّرش في نصّه: بينزل سطر
/// كامل لو ما لقاش مكان.
String _noWrap(String s) => s.replaceAll(' ', '\u00A0');

/// نسخة مختصرة من [callWhenLabel]: الساعة للنهارده، «أمس» للبارح،
/// والتاريخ للأقدم — من غير ساعة.
///
/// **مش مستخدمة في صف السجل** (بعد ما كانت بتستخدم على الشاشات الضيقة):
/// الصف كان بيقصّر «إمتى» نفسه على ٣٦٠dp، فالوقت (٣:٤٢ م) كان بيختفي
/// خالص — معلومة ضايعة مش مقصوصة. الصف بقى بيعرض الوقت كامل ويلف على
/// سطر تاني ([callMetaNeedsTwoLines]). الدالة سايبة لو شاشة تانية عايزة
/// صيغة مختصرة فعلًا.
String callWhenCompact(DateTime at, {DateTime? now}) {
  final DateTime ref = now ?? DateTime.now();
  final DateTime today = DateTime(ref.year, ref.month, ref.day);
  final DateTime day = DateTime(at.year, at.month, at.day);
  if (day == today) return Ar.clock12(at);
  if (today.difference(day).inDays == 1) return 'أمس';
  return Ar.dayMonth(at);
}

/// سطر النوع/الوقت في صف السجل محتاج سطرين؟
///
/// العتبة بتكبر مع حجم الخط: الخط الأكبر محتاج مساحة أوسع لنفس النص،
/// والعتبة الثابتة كانت بتخلي الخط الكبير يفضل في وضع السطر الواحد
/// ويقصّ الوقت بـ«…» — على ٣٦٠dp (عرض تليفون عبدالله) الوقت كان يختفي
/// بالكامل في الحالة دي.
bool callMetaNeedsTwoLines(double availableWidth, double textScale) {
  final double scale = textScale <= 0 ? 1 : textScale;
  return availableWidth < CallTokens.historyMetaNarrowWidth * scale;
}

/// نص سطر النوع/الوقت: سطر واحد بفاصل، أو سطرين (النوع فوق والوقت تحته).
///
/// الوقت في الحالتين هو [callWhenLabel] الكامل (تاريخ + ساعة) — مفيش نسخة
/// بتشيل الساعة.
String callMetaText({
  required String label,
  required String when,
  required bool twoLines,
}) =>
    twoLines ? '$label\n$when' : '$label · $when';

class _CallRow extends StatelessWidget {
  const _CallRow({
    required this.call,
    required this.mine,
    required this.peerName,
    this.onCallBack,
    this.onTap,
    this.onLongPress,
    this.isFavourite = false,
    this.onToggleFavourite,
  });

  final CallSession call;

  /// هل جهة الاتصال دي في المفضلة (النجمة مليانة).
  final bool isFavourite;
  final VoidCallback? onToggleFavourite;
  final String mine;
  final String peerName;
  final VoidCallback? onCallBack;

  /// اللمس على الصف كله (نفس فعل زرار الاتصال التاني).
  final VoidCallback? onTap;

  /// ضغط مطوّل على الصف: حذف المدخل — نفس طريقة واتساب.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final outgoing = call.callerId == mine;
    final missed = call.status == CallStatus.missed ||
        call.status == CallStatus.declined ||
        call.status == CallStatus.failed;
    final name = peerName.isNotEmpty ? peerName : 'مستخدم';
    final when =
        callWhenLabel(call.startedAt, now: debugCallHistoryNow);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(
          minHeight: CallTokens.historyRowMinHeight,
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(
          CallTokens.historyRowMarginH,
          0,
          CallTokens.historyRowMarginH,
          0,
        ),
        child: Row(
          children: <Widget>[
            UserAvatar(
              name: name,
              uid: call.peerOf(mine),
              radius: CallTokens.historyAvatar / 2,
            ),
            // APK: `call_info` paddingStart = `0x7f071420` = 8dp.
            const SizedBox(width: Space.u8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    style: CallTokens.historyTitle.copyWith(
                      color: missed
                          ? context.colors.danger
                          : context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: Space.u2),
                  // APK (`0x7f0e03a1`/`0x7f0e17bd`): أيقونة الاتجاه جوّه سطر
                  // الوقت تحت الاسم — `call_info` → أيقونة + `time_label`
                  // (15sp، لون `?0x7f0409c2` = نص ثانوي)، مش عمود قبل الاسم.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        outgoing ? Icons.call_made : Icons.call_received,
                        size: CallTokens.historyIconSize,
                        color: missed
                            ? context.colors.danger
                            : (outgoing
                                ? context.colors.primary
                                : context.colors.success),
                      ),
                      // فاصل واضح بين السهم والنوع: قبل كده كان 2dp فالسهم
                      // كان بيلزق في الأيقونة اللي جنبه.
                      const SizedBox(width: Space.u4),
                      // نوع المكالمة جانب السهم، زي واتساب: كل مكالمات
                      // التطبيق صوتية دلوقتي (supportsVideo: false)، فالأيقونة
                      // الصوتية هي الصح مش اختراع نوع مش موجود.
                      Icon(
                        Icons.call,
                        size: CallTokens.historyIconSize,
                        color: context.colors.textSecondary,
                        semanticLabel: 'مكالمة صوتية',
                      ),
                      // والفاصل بين الأيقونات ونص الحالة: 4dp كان بيخلّي
                      // «ألغيتها» ملزوقة في السهم.
                      const SizedBox(width: Space.u8),
                      Expanded(
                        // النوع المختصر («فائتة»/«صادرة»/«ألغيتها») وبعده
                        // الوقت **كامل** (تاريخ + ساعة).
                        //
                        // قبل كده الضيق كان بياخد نسخة مختصرة بتشيل الساعة
                        // نفسها («٣١/١٢» بس)، والوقت كان بيضيع بدل ما يتقص —
                        // على ٣٦٠dp (عرض تليفون عبدالله) وبخط كبير كان
                        // السطر بيتقصّ بـ«…» والساعة تختفي. دلوقتي: سطر
                        // واحد لو بيسع، وإلا سطرين (النوع فوق والوقت تحته)
                        // والوقت بيلف على سطر تالت لو احتاج، فالمعلومة ما
                        // بتضيعش.
                        child: LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints box) {
                            // عتبة «ضيق» بتكبر مع حجم الخط: الخط الأكبر
                            // محتاج مساحة أوسع لنفس النص، والعتبة الثابتة
                            // كانت بتخلي الخط الكبير يفضل في وضع السطر
                            // الواحد ويقصّ الوقت.
                            final double textScale =
                                MediaQuery.textScalerOf(context).scale(1);
                            final bool narrow = callMetaNeedsTwoLines(
                                box.maxWidth, textScale);
                            final String label = callRowLabel(call, outgoing);
                            return Text(
                              callMetaText(
                                label: label,
                                when: when,
                                twoLines: narrow,
                              ),
                              // الوقت ليه سطر كامل، ولو الخط كبير بيلف على
                              // تاني بدل ما يتقص.
                              maxLines: narrow ? 3 : 2,
                              softWrap: true,
                              overflow: TextOverflow.ellipsis,
                              strutStyle: StrutStyle(
                                fontSize: CallTokens.historySubtitle.fontSize,
                                height: 1.35,
                                forceStrutHeight: true,
                              ),
                              // المكالمة الفائتة بتحمّر الاسم بس؛ الوقت
                              // بيفضل نص ثانوي زي الـAPK.
                              style: digitText(
                                CallTokens.historySubtitle.copyWith(
                                  color: context.colors.textSecondary,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (call.durationSeconds != null && call.durationSeconds! > 0)
              Padding(
                // مساحة صريحة بين مدة المكالمة والنجمة/زرار الاتصال: قبل
                // كده كانت 8dp فالمدة كانت بتبان ملزوقة في أيقونة السماعة.
                padding: const EdgeInsetsDirectional.only(
                  start: Space.u12,
                  end: Space.u4,
                ),
                child: Text(
                  // عمود المدة: «٠ :٢٢» — الصفر العربي نقطة والنقطتين
                  // بيلزقوا فيه فبيبانوا تلات نقط.
                  Ar.callLogDuration(Duration(seconds: call.durationSeconds!)),
                  maxLines: 1,
                  softWrap: false,
                  style: digitText(
                    context.typography.meta.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              ),
            if (onToggleFavourite != null)
              IconButton(
                tooltip: isFavourite ? 'شيل من المفضلة' : 'ضيف للمفضلة',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  isFavourite ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: CallTokens.historyStarSize,
                ),
                color: isFavourite
                    ? context.colors.accentGold
                    : context.colors.textSecondary,
                onPressed: onToggleFavourite,
              ),
            if (onCallBack != null)
              IconButton(
                tooltip: 'اتصل تاني',
                icon: const Icon(Icons.call_outlined),
                color: context.colors.accentGold,
                onPressed: onCallBack,
              ),
          ],
        ),
      ),
    );
  }

}
