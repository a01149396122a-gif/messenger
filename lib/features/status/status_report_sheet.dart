import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import '../../theme/status_tokens.dart';
import '../../theme/tokens.dart';

/// أسباب الإبلاغ المتاحة.
const List<String> statusReportReasons = <String>[
  'محتوى مسيء أو كراهية',
  'احتيال أو رسايل مزعجة',
  'محتوى غير لائق',
  'انتحال شخصية',
];

/// شيت الإبلاغ عن حالة — خطوة واحدة.
///
/// بيرجع true لو البلاغ اتبعت. النداء الفعلي بيتم من [onReport] عشان
/// الشاشة اللي فوق هي اللي تعرف الحالة والـrepository.
Future<bool?> showStatusReportSheet(
  BuildContext context, {
  required Future<void> Function(String reason, bool alsoMute) onReport,
}) {
  return showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: statusInk73000000,
    scrollBody: false,
    builder: (context) => _ReportSheet(onReport: onReport),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.onReport});

  final Future<void> Function(String reason, bool alsoMute) onReport;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  int _selected = 0;
  bool _alsoMute = false;
  bool _sending = false;

  Future<void> _submit() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await widget.onReport(statusReportReasons[_selected], _alsoMute);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('البلاغ مابعتش، جرّب تاني')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    return Material(
      color: t.surfaceSheet,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.r24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: Space.u10, bottom: Space.u8),
              decoration: BoxDecoration(
                color: t.dragHandle,
                borderRadius: BorderRadius.circular(Radii.r2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.u16),
              child: Row(
                children: <Widget>[
                  Text(
                    'إبلاغ عن الحالة',
                    style: TextStyle(
                      fontSize: statusFont16,
                      fontWeight: FontWeight.w700,
                      color: t.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(Icons.close_rounded, color: t.textSecondary),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.divider),
            for (var i = 0; i < statusReportReasons.length; i++)
              SizedBox(
                height: 48,
                child: RadioListTile<int>(
                  value: i,
                  groupValue: _selected,
                  onChanged: (value) => setState(() => _selected = value ?? 0),
                  activeColor: t.brandPrimary,
                  title: Text(
                    statusReportReasons[i],
                    style:
                        TextStyle(fontSize: statusFont14, color: t.textPrimary),
                  ),
                ),
              ),
            CheckboxListTile(
              value: _alsoMute,
              onChanged: (value) => setState(() => _alsoMute = value ?? false),
              activeColor: t.brandPrimary,
              title: Text(
                'كتم حالات الشخص ده كمان',
                style: TextStyle(fontSize: statusFont14, color: t.textPrimary),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.u16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: AppFilledButton(
                  onPressed: _sending ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: t.dangerFill,
                    foregroundColor: t.onDangerFill,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(context.radii.xl),
                    ),
                  ),
                  child: _sending
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: t.onDangerFill,
                          ),
                        )
                      : const Text(
                          'إرسال البلاغ',
                          style: TextStyle(fontWeight: FontWeight.w700),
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
