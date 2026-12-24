import 'dart:async';

import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'call_button.dart';
import 'call_diagnostics_screen.dart';
import 'call_kit_service.dart';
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
  });

  /// لو جاي من محادثة معينة: نعرض مكالماتها هي بس.
  final String? chatId;
  final String? peerId;
  final String? peerName;
  final CallRepository? repository;

  @override
  State<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

class _CallHistoryScreenState extends State<CallHistoryScreen> {
  late final CallRepository _repo = widget.repository ?? CallRepository();

  /// القايمة بتظهر أول ما أول استعلام يرجع، والأسماء بتتحدّث بعدها.
  /// قبل كده كنا بنستنى استعلامين ورا بعض، والشاشة تفضل سبينر — فأي لمسة
  /// في الفترة دي كانت بتضيع.
  List<CallSession>? _calls;
  Map<String, String> _names = const <String, String>{};
  String _mine = '';
  bool _failed = false;

  /// عدد المكالمات في الصفحة الواحدة، وعدد الصفوف الخام اللي اتجابت من
  /// السيرفر (قبل فلتر المحادثة) عشان `offset` الصفحة اللي بعدها.
  static const int _pageSize = 50;
  int _offset = 0;
  bool _hasMore = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// إعدادات النظام اللي المكالمات محتاجاها (أندرويد 14+: شاشة القفل).
  Future<void> _openCallSettings() async {
    final ok = await CallKitService.instance.ensureFullScreenPermission();
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(ok
          ? 'شاشة المكالمة مسموح لها تظهر على قفل الشاشة'
          : 'لو التليفون أندرويد ١٤ أو أحدث، فعّل "الإشعارات على الشاشة الكاملة" من إعدادات النظام'),
    ));
  }

  List<CallSession> _filterChat(List<CallSession> calls) => widget.chatId == null
      ? calls
      : calls.where((call) => call.chatId == widget.chatId).toList();

  Future<void> _load() async {
    try {
      final page = await _repo.recentCalls(limit: _pageSize);
      final mine = _repo.myUid ?? '';
      final filtered = _filterChat(page);
      if (!mounted) return;
      setState(() {
        _calls = filtered;
        _mine = mine;
        _failed = false;
        _offset = page.length;
        _hasMore = page.length == _pageSize;
      });
      await _loadNames(filtered, mine);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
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
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(
        'سجل المكالمات',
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
          IconButton(
            tooltip: 'إعدادات المكالمات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openCallSettings,
          ),
        ],
      ),
      body: DesktopSettingsBody(
        child: calls == null
          ? Center(
              child: _failed
                  ? AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'مش قادر أجيب السجل',
                      description: 'السجل محتاج نت. جرّب تاني لما الشبكة ترجع.',
                      isError: true,
                      actionLabel: 'جرّب تاني',
                      onAction: _load,
                    )
                  : const CircularProgressIndicator(),
            )
          : calls.isEmpty
              ? const AppEmptyState(
                  icon: Icons.call_outlined,
                  title: 'مفيش مكالمات لسه',
                  description: 'أول مكالمة صوتية بينك وبين حد هتظهر هنا '
                      'بوقتها ومدتها، وتقدر ترد تتصل بضغطة على الصف.',
                )
              : ListView.separated(
                  itemCount: calls.length + (_hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const Divider(
                    height: CallTokens.historyDividerThickness,
                    thickness: CallTokens.historyDividerThickness,
                    indent: CallTokens.historyDividerIndent,
                    endIndent: Space.u16,
                  ),
                  itemBuilder: (context, index) {
                    if (index >= calls.length) {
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
                    final call = calls[index];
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
                      // الصف كله بيتصل تاني، مش أيقونة صغيرة بس: قبل كده
                      // اللمس على الصف مكانش بيعمل حاجة خالص.
                      onTap: callBack,
                    );
                  },
                ),
      ),
    );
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
  final String hm = Ar.clock(at);
  if (day == today) return hm;
  if (today.difference(day).inDays == 1) return 'أمس $hm';
  return '${Ar.dayMonth(at)} $hm';
}

class _CallRow extends StatelessWidget {
  const _CallRow({
    required this.call,
    required this.mine,
    required this.peerName,
    this.onCallBack,
    this.onTap,
  });

  final CallSession call;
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
                      const SizedBox(width: Space.u4),
                      Flexible(
                        child: Text(
                          '${_statusLabel(outgoing)} · $when',
                          // التاريخ/الوقت مايتقصّوش: سطرين بيلتفوا عند 320 و1.3×.
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          // المكالمة الفائتة بتحمّر الاسم بس؛ الوقت بيفضل
                          // نص ثانوي زي الـAPK.
                          style: CallTokens.historySubtitle.copyWith(
                            color: context.colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (call.durationSeconds != null && call.durationSeconds! > 0)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: Space.u8),
                child: Text(
                  formatCallDuration(Duration(seconds: call.durationSeconds!)),
                  style: context.typography.meta.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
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

  String _statusLabel(bool outgoing) {
    // المتصل اللي قفل قبل الرد: هو شايف «ألغيتها»، والطرف التاني شايفها
    // «مكالمة فائتة» زي أي مكالمة مجتش.
    if (call.endReason == 'canceled') {
      return outgoing ? 'ألغيتها' : 'مكالمة فائتة';
    }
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


}
