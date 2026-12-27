import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';
import '../../core/haptics/app_haptics.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/app_fab.dart';
import '../settings/settings_widgets.dart';
import 'call_button.dart';
import 'call_dialer_screen.dart';
import 'favourites_store.dart';
import 'call_diagnostics_screen.dart';
import 'call_settings_screen.dart';
import 'call_models.dart';
import 'call_repository.dart';
import 'call_screen.dart' show formatCallDuration;
import '../../design/numerals.dart';
import '../../theme/call_tokens.dart';
import '../common/user_avatar.dart';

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
  });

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

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadFavourites());
  }

  Future<void> _loadFavourites() async {
    final list = await CallFavouritesStore.instance.load();
    if (!mounted) return;
    // النجمة صف-بصف: مفتاحها رقم المكالمة نفسها. قبل كده كانت مفتاحها
    // جهة الاتصال، فنجمة واحدة كانت بتنجّم كل صفوف نفس الشخص (في سجل
    // المحادثة: الأربع كلهم).
    setState(() => _favourites = list
        .map((FavouriteCall f) => f.callId)
        .where((String id) => id.isNotEmpty)
        .toSet());
  }

  Future<void> _toggleFavourite(CallSession call) async {
    final peerId = call.peerOf(_mine);
    final name = _names[peerId] ?? widget.peerName ?? '';
    final added = await CallFavouritesStore.instance.toggle(FavouriteCall(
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
          ],
        ),
      ),
    );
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
    final page = result.value!;
    final mine = _repo.myUid ?? '';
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
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.recentCalls(limit: _pageSize, offset: _offset);
      final filtered = _filterChat(page);
      if (!mounted) return;
      setState(() {
        _calls = <CallSession>[...?_calls, ...filtered];
        _offset += page.length;
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
      await _loadNames(filtered, _mine);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _loadNames(List<CallSession> calls, String mine) async {
    if (calls.isEmpty) return;
    final names = await _repo.namesFor(calls.map((call) => call.peerOf(mine)));
    if (!mounted) return;
    setState(() => _names = <String, String>{..._names, ...names});
  }

  @override
  Widget build(BuildContext context) {
    final calls = _calls;
    final shown = calls == null ? const <CallSession>[] : _applyFilter(calls);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(
        'سجل المكالمات',
        back: widget.showBack,
        actions: <Widget>[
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
      floatingActionButton: AppFab(
        label: 'لوحة الأرقام',
        icon: Icons.dialpad_rounded,
        onPressed: () => Navigator.of(context).push(
          AppPageRoute<void>(builder: (_) => const CallDialerScreen()),
        ),
      ),
      body: DesktopSettingsBody(
        child: Column(
          children: <Widget>[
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
                      onAction: () {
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
                  onAction: () => Navigator.of(context).push(
                    AppPageRoute<void>(builder: (_) => const CallDialerScreen()),
                  ),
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
                        onTap: _loadingMore ? null : _loadMore,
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
                      isFavourite: _favourites.contains(call.id),
                      onToggleFavourite: () => _toggleFavourite(call),
                      // الصف كله بيتصل تاني، مش أيقونة صغيرة بس: قبل كده
                      // اللمس على الصف مكانش بيعمل حاجة خالص.
                    );
                  },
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
  if (day == today) return hm;
  if (today.difference(day).inDays == 1) return 'أمس $hm';
  return '${Ar.dayMonth(at)} $hm';
}

/// نسخة مختصرة من [callWhenLabel] للشاشات الضيقة (٣٢٠): الساعة للنهارده،
/// «أمس» للبارح، والتاريخ للأقدم — من غير ساعة.
///
/// ليه: سطر النوع لازم يبقى سطر واحد مقروء، و«صادرة · ٢٤/١٢ ٢٢:٣٤» مش
/// بيسع جنب الأيقونات والزرار على ٣٢٠، فكان الوقت بيتقصّ بـ«…». تقصير
/// «إمتى» نفسه أحسن من تقصير النص.
String callWhenCompact(DateTime at, {DateTime? now}) {
  final DateTime ref = now ?? DateTime.now();
  final DateTime today = DateTime(ref.year, ref.month, ref.day);
  final DateTime day = DateTime(at.year, at.month, at.day);
  if (day == today) return Ar.clock12(at);
  if (today.difference(day).inDays == 1) return 'أمس';
  return Ar.dayMonth(at);
}

class _CallRow extends StatelessWidget {
  const _CallRow({
    required this.call,
    required this.mine,
    required this.peerName,
    this.onCallBack,
    this.onTap,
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

  @override
  Widget build(BuildContext context) {
    final outgoing = call.callerId == mine;
    final missed = call.status == CallStatus.missed ||
        call.status == CallStatus.declined ||
        call.status == CallStatus.failed;
    final name = peerName.isNotEmpty ? peerName : 'مستخدم';
    final when = callWhenLabel(call.startedAt);

    return InkWell(
      onTap: onTap,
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
                        // الوقت. على ٣٩٠ فيه سطر واحد بفاصل، وعلى ٣٢٠
                        // المساحة جنب الأيقونات والمدة والزرار بتفضل
                        // ~٥٢dp، فالاتنين مش بيسعوا في سطر: النوع في سطر
                        // والوقت في السطر اللي تحته، ومن غير فاصل عشان
                        // ما يفضلش «·» معلّق في آخر السطر.
                        child: LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints box) {
                            final bool narrow = box.maxWidth < 110;
                            final String label = callRowLabel(call, outgoing);
                            final String stamp = narrow
                                ? callWhenCompact(call.startedAt)
                                : when;
                            return Text(
                              narrow ? '$label\n$stamp' : '$label · $stamp',
                              maxLines: narrow ? 2 : 1,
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
                  formatCallDuration(Duration(seconds: call.durationSeconds!)),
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
