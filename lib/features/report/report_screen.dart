import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';

/// اللي بيتبلّغ عنه.
enum ReportSubject {
  message('رسالة'),
  user('شخص'),
  chat('مجموعة');

  const ReportSubject(this.noun);

  final String noun;
}

/// أسباب الإبلاغ. «سبب آخر» بيفتح خانة كتابة، والباقي بيمشي زي ما هو.
const List<String> reportReasons = <String>[
  'محتوى مزعج أو سبام',
  'احتيال أو نصب',
  'إساءة أو كراهية',
  'محتوى غير قانوني',
];

/// النص اللي بيتكتب في عمود `reason` (السيرفر بيقبل لحد ١٢٠ حرف).
const int reportReasonMaxLength = 120;

/// شاشة الإبلاغ عن رسالة/شخص/مجموعة.
///
/// **مش سنيكبار:** البلاغ بيتبعت فعلًا (`reportContent` → جدول
/// `content_reports`)، والفشل بيظهر بسببه مع إعادة محاولة، والبلاغ المكرر
/// بيقول «سبق إنك بلّغت» بدل ما يدّعي نجاح.
///
/// بعد ما البلاغ يتبعت، الشاشة بتعرض الإجراءات اللي واتساب بيعرضها: حظر
/// الشخص (في الفردية) أو مغادرة المجموعة (في الجروبات) — وكل واحد بينادي
/// الريبو فعلًا.
class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.repository,
    required this.subject,
    required this.subjectId,
    required this.chatId,
    this.subjectName,
    this.canBlock = false,
    this.canLeave = false,
  });

  final ChatRepository repository;
  final ReportSubject subject;

  /// معرّف الرسالة أو حساب الشخص أو المحادثة.
  final String subjectId;
  final String chatId;

  /// اسم معروض في العنوان (اسم الشخص/المجموعة) — اختياري.
  final String? subjectName;

  /// حظر الشخص بعد الإبلاغ (محادثة فردية).
  final bool canBlock;

  /// مغادرة المجموعة بعد الإبلاغ (جروب).
  final bool canLeave;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final TextEditingController _other = TextEditingController();

  /// السبب المختار: واحد من [reportReasons] أو `otherReason` لـ«سبب آخر».
  String? _reason;
  static const String otherReason = 'سبب آخر';

  bool _sending = false;
  String? _error;
  bool _alreadyReported = false;
  bool _sent = false;
  bool _blocked = false;
  bool _left = false;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  /// النص اللي هيتبعت للسيرفر: السبب المختار، أو نص «سبب آخر».
  String? get _payload {
    final String? reason = _reason;
    if (reason == null) return null;
    if (reason != otherReason) return reason;
    final String text = _other.text.trim();
    return text.isEmpty ? null : text;
  }

  bool get _canSend => _payload != null && !_sending;

  Future<void> _submit() async {
    final String? payload = _payload;
    if (payload == null) return;

    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تبعت البلاغ؟'),
        content: Text(
          'هيتبعت بلاغ عن ${widget.subject.noun} لفريق المراجعة. '
          'مش هيوصل ${widget.subjectName ?? 'للطرف التاني'} إنك بلّغت.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'إبلاغ',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.repository.reportContent(
        kind: widget.subject.name,
        targetId: widget.subjectId,
        chatId: widget.chatId,
        reason: payload.length > reportReasonMaxLength
            ? payload.substring(0, reportReasonMaxLength)
            : payload,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        // بلاغ مكرر: القيد `unique (reporter_id, target_kind, target_id)`.
        _alreadyReported = _isDuplicate(error);
        _error = _alreadyReported
            ? null
            : AuthService.arabicError(error);
      });
    }
  }

  static bool _isDuplicate(Object error) {
    final String text = error.toString().toLowerCase();
    return text.contains('23505') ||
        text.contains('duplicate key') ||
        text.contains('unique constraint');
  }

  Future<void> _block() async {
    setState(() => _sending = true);
    try {
      await widget.repository.blockUser(widget.subjectId);
      if (!mounted) return;
      setState(() {
        _blocked = true;
        _sending = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = AuthService.arabicError(error);
      });
    }
  }

  Future<void> _leave() async {
    setState(() => _sending = true);
    try {
      await widget.repository.leaveChat(widget.chatId);
      if (!mounted) return;
      setState(() {
        _left = true;
        _sending = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = AuthService.arabicError(error);
      });
    }
  }

  String get _title => switch (widget.subject) {
        ReportSubject.message => 'الإبلاغ عن رسالة',
        ReportSubject.user => 'الإبلاغ عن شخص',
        ReportSubject.chat => 'الإبلاغ عن مجموعة',
      };

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: SettingsAppBar(_title, divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: _sent || _alreadyReported
                ? _doneBody(context)
                : _formBody(context),
          ),
        ),
      ),
    );
  }

  Widget _formBody(BuildContext context) {
    final String? error = _error;
    return ListView(
      padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u24, Space.u16, Space.u24, Space.u8),
          child: Text(
            'إيه المشكلة في ${widget.subject.noun}؟',
            style: context.typography.listTitle
                .copyWith(color: context.colors.textPrimary),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u24, 0, Space.u24, Space.u12),
          child: Text(
            'البلاغ بيوصل لفريق المراجعة، ومحدش في المحادثة بيعرف إنك بلّغت.',
            style: context.texts.bodySmall?.copyWith(
              color: context.colors.textSecondary,
              height: 1.5,
            ),
          ),
        ),
        for (final String reason in <String>[...reportReasons, otherReason])
          _ReasonRow(
            label: reason,
            selected: _reason == reason,
            onTap: _sending
                ? null
                : () => setState(() {
                      _reason = reason;
                      _error = null;
                    }),
          ),
        if (_reason == otherReason)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u24, Space.u8, Space.u24, 0),
            child: TextField(
              controller: _other,
              enabled: !_sending,
              maxLength: reportReasonMaxLength,
              maxLines: 3,
              onChanged: (_) => setState(() => _error = null),
              decoration: const InputDecoration(
                hintText: 'اكتب السبب (هيوصل لفريق المراجعة)',
                border: OutlineInputBorder(),
              ),
            ),
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u24, Space.u12, Space.u24, 0),
            child: Text(
              error,
              style: context.texts.bodySmall
                  ?.copyWith(color: context.colors.danger),
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u24, Space.u16, Space.u24, 0),
          child: AppFilledButton(
            onPressed: _canSend ? _submit : null,
            child: _sending
                ? const SizedBox(
                    width: Space.u18,
                    height: Space.u18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('إبلاغ'),
          ),
        ),
      ],
    );
  }

  Widget _doneBody(BuildContext context) {
    final bool canAct = widget.canBlock || widget.canLeave;
    return ListView(
      padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u24, Space.u32, Space.u24, Space.u8),
          child: Text(
            _alreadyReported ? 'سبق إنك بلّغت عن ده' : 'تم إرسال البلاغ',
            style: context.typography.listTitle
                .copyWith(color: context.colors.textPrimary),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u24, 0, Space.u24, Space.u16),
          child: Text(
            _alreadyReported
                ? 'البلاغ اللي بعته قبل كده لسه تحت المراجعة.'
                : 'شكرًا — البلاغ وصل فريق المراجعة.',
            style: context.texts.bodySmall?.copyWith(
              color: context.colors.textSecondary,
              height: 1.5,
            ),
          ),
        ),
        if (widget.canBlock)
          _ActionRow(
            icon: Icons.block_rounded,
            label: _blocked
                ? 'الشخص اتحظر'
                : 'احظر ${widget.subjectName ?? 'الشخص'}',
            done: _blocked,
            onTap: _blocked || _sending ? null : _block,
          ),
        if (widget.canLeave)
          _ActionRow(
            icon: Icons.logout_rounded,
            label: _left ? 'خرجت من المجموعة' : 'اخرج من المجموعة',
            done: _left,
            onTap: _left || _sending ? null : _leave,
          ),
        if (canAct && _error != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u24, Space.u8, Space.u24, 0),
            child: Text(
              _error!,
              style: context.texts.bodySmall
                  ?.copyWith(color: context.colors.danger),
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u24, Space.u24, Space.u24, 0),
          child: OutlinedButton(
            onPressed: _sending ? null : () => Navigator.of(context).pop(),
            child: const Text('تمام'),
          ),
        ),
      ],
    );
  }
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: Space.u48),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u24,
          vertical: Space.u12,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: Sizes.iconLg,
              color: selected ? c.primary : c.textDisabled,
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Text(
                label,
                style: context.typography.listTitle
                    .copyWith(color: c.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.done = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListTile(
      leading: Icon(icon,
          color: done ? c.textDisabled : c.danger),
      title: Text(
        label,
        style: context.typography.listTitle.copyWith(
          color: done ? c.textDisabled : c.danger,
        ),
      ),
      trailing: done ? Icon(Icons.check_rounded, color: c.textDisabled) : null,
      onTap: onTap,
    );
  }
}
