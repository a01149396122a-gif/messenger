import 'package:flutter/material.dart';
import '../../theme/design_tokens.dart';
import 'call_button.dart';
import 'call_kit_service.dart';
import 'call_models.dart';
import 'call_repository.dart';
import 'call_screen.dart' show formatCallDuration;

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
  late Future<_HistoryData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  /// إعدادات النظام اللي المكالمات محتاجاها (أندرويد 14+: شاشة القفل).
  Future<void> _openCallSettings() async {
    final ok = await CallKitService.instance.ensureFullScreenPermission();
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(ok
          ? 'شاشة المكالمة مسموح لها تظهر على قفل الشاشة'
          : 'لو التليفون أندرويد 14 أو أحدث، فعّل "الإشعارات على الشاشة الكاملة" من إعدادات النظام'),
    ));
  }

  Future<_HistoryData> _load() async {
    final calls = await _repo.recentCalls();
    final mine = _repo.myUid ?? '';
    final filtered = widget.chatId == null
        ? calls
        : calls.where((call) => call.chatId == widget.chatId).toList();
    final names =
        await _repo.namesFor(filtered.map((call) => call.peerOf(mine)));
    return _HistoryData(calls: filtered, names: names, myUid: mine);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('سجل المكالمات'),
        actions: <Widget>[
          IconButton(
            tooltip: 'إعدادات المكالمات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openCallSettings,
          ),
        ],
      ),
      body: FutureBuilder<_HistoryData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'مش قادر أجيب سجل المكالمات دلوقتي',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final data = snapshot.data!;
          if (data.calls.isEmpty) {
            return const Center(child: Text('مفيش مكالمات لسه'));
          }
          return ListView.separated(
            itemCount: data.calls.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final call = data.calls[index];
              return _CallRow(
                call: call,
                mine: data.myUid,
                peerName: data.names[call.peerOf(data.myUid)] ?? '',
                // الاتصال التاني متاح من السجل العام كمان (البروفايل)،
                // مش من سجل المحادثة بس.
                onCallBack: () => VoiceCall.launch(
                  context,
                  chatId: call.chatId,
                  peerId: call.peerOf(data.myUid),
                  peerName: data.names[call.peerOf(data.myUid)] ??
                      widget.peerName ??
                      '',
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _HistoryData {
  const _HistoryData({
    required this.calls,
    required this.names,
    required this.myUid,
  });

  final List<CallSession> calls;
  final Map<String, String> names;
  final String myUid;
}

class _CallRow extends StatelessWidget {
  const _CallRow({
    required this.call,
    required this.mine,
    required this.peerName,
    this.onCallBack,
  });

  final CallSession call;
  final String mine;
  final String peerName;
  final VoidCallback? onCallBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outgoing = call.callerId == mine;
    final missed = call.status == CallStatus.missed ||
        call.status == CallStatus.declined ||
        call.status == CallStatus.failed;
    final name = peerName.isNotEmpty ? peerName : 'مستخدم';
    final when = _formatWhen(call.startedAt);

    return ListTile(
      leading: Icon(
        outgoing ? Icons.call_made : Icons.call_received,
        color: missed ? context.colors.danger : context.colors.primary,
      ),
      title: Text(
        name,
        style: theme.textTheme.titleSmall?.copyWith(
          color: missed ? context.colors.danger : null,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        '${_statusLabel(outgoing)} · $when',
        style: theme.textTheme.bodySmall?.copyWith(
          color: context.colors.textSecondary,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (call.durationSeconds != null && call.durationSeconds! > 0)
            Text(
              formatCallDuration(Duration(seconds: call.durationSeconds!)),
              style: theme.textTheme.labelSmall?.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          if (onCallBack != null)
            IconButton(
              tooltip: 'اتصل تاني',
              icon: const Icon(Icons.call),
              color: context.colors.primary,
              onPressed: onCallBack,
            ),
        ],
      ),
    );
  }

  String _statusLabel(bool outgoing) {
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

  static String _formatWhen(DateTime at) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(at.year, at.month, at.day);
    final hm =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    if (day == today) return hm;
    if (today.difference(day).inDays == 1) return 'امبارح $hm';
    return '${at.day}/${at.month} $hm';
  }
}
