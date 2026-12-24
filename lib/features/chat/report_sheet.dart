import 'package:flutter/material.dart';

import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/report_tokens.dart';
import '../../theme/tokens.dart';

/// اللي بيتبلّغ عنه.
enum ReportTarget { message, user, chat }

/// أسباب الإبلاغ. نفس الأسباب في كل مكان في التطبيق (حالة/رسالة/شخص/جروب)
/// عشان المستخدم ما يتلخبطش: القايمة واحدة والفرق في عنوان الشيت بس.
const List<String> reportReasons = <String>[
  'محتوى مسيء أو كراهية',
  'احتيال أو رسائل مزعجة',
  'محتوى غير لائق',
  'انتحال شخصية',
  'سبب آخر',
];

/// عنوان الشيت حسب اللي بيتبلّغ عنه.
String reportTitle(ReportTarget target) => switch (target) {
      ReportTarget.message => 'الإبلاغ عن رسالة',
      ReportTarget.user => 'الإبلاغ عن شخص',
      ReportTarget.chat => 'الإبلاغ عن مجموعة',
    };

/// شيت الإبلاغ: سؤال واحد + قايمة أسباب + زرار «إبلاغ».
///
/// بيرجع السبب اللي المستخدم اختاره، أو null لو قفل الشيت. النداء للسيرفر
/// بيتم بره، عشان الشاشة اللي فوق هي اللي تعرف المحادثة والريبو.
Future<String?> showReportSheet(
  BuildContext context, {
  required ReportTarget target,
}) {
  return showAppSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => _ReportSheet(target: target),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.target});

  final ReportTarget target;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    // الأرقام من APK (res/layout/0x7f0e1447.xml): العنوان 16sp متمركز،
    // والسؤال 20sp (headline2) بحشو 16، والقايمة بعدها بـ12، والخيارات
    // 16sp بحشو 16، والشرح 14sp متمركز، والزرار بعرض الشاشة بحشو 16.
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  ReportTokens.padH, ReportTokens.padTop, ReportTokens.padH, 0),
              child: Text(
                reportTitle(widget.target),
                textAlign: TextAlign.center,
                style: context.typography.body.copyWith(
                  fontSize: ReportTokens.textMd,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  ReportTokens.padH, ReportTokens.padH, ReportTokens.padH, 0),
              child: Text(
                'إيه سبب البلاغ؟',
                style: context.typography.listTitle.copyWith(fontSize: ReportTokens.textLg),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  ReportTokens.padH, ReportTokens.gapList, ReportTokens.padH, 0),
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < reportReasons.length; i++)
                    RadioListTile<int>(
                      value: i,
                      groupValue: _selected,
                      onChanged: (v) => setState(() => _selected = v),
                      contentPadding: const EdgeInsets.symmetric(horizontal: ReportTokens.optionPadH),
                      title: Text(
                        reportReasons[i],
                        style: context.typography.body.copyWith(fontSize: ReportTokens.textMd),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  ReportTokens.padH, ReportTokens.padH, ReportTokens.padH, 0),
              child: Text(
                'البلاغ بيوصل لفريق المراجعة، والشخص اللي اتبلّغ عنه ما بيعرفش مين بلّغ.',
                textAlign: TextAlign.center,
                style: context.typography.subtitle.copyWith(
                  fontSize: ReportTokens.textSm,
                  color: context.colors.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(ReportTokens.padH, ReportTokens.padH,
                      ReportTokens.padH, ReportTokens.padH),
              child: FilledButton(
                onPressed: _selected == null
                    ? null
                    : () => Navigator.of(context).pop(reportReasons[_selected!]),
                child: const Text('إبلاغ'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// تأكيد بعد ما البلاغ يتبعت.
Future<void> showReportSent(BuildContext context, ReportTarget target) {
  return showAppSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(ReportTokens.successPadH,
            ReportTokens.padTop, ReportTokens.successPadH, ReportTokens.successPadH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(
              Icons.verified_outlined,
              size: ReportTokens.iconSize,
              color: sheetContext.colors.primary,
            ),
            const SizedBox(height: Space.u16),
            Text(
              'شكرًا، وصلنا بلاغك',
              textAlign: TextAlign.center,
              style: sheetContext.typography.listTitle.copyWith(fontSize: ReportTokens.textLg),
            ),
            const SizedBox(height: Space.u8),
            Text(
              switch (target) {
                ReportTarget.message => 'هنراجع الرسالة وناخد الإجراء المناسب لو فيها مخالفة.',
                ReportTarget.user => 'هنراجع الحساب وناخد الإجراء المناسب لو فيه مخالفة.',
                ReportTarget.chat => 'هنراجع المجموعة وناخد الإجراء المناسب لو فيها مخالفة.',
              },
              textAlign: TextAlign.center,
              style: sheetContext.typography.body.copyWith(
                fontSize: ReportTokens.textMd,
                color: sheetContext.colors.textSecondary,
              ),
            ),
            const SizedBox(height: ReportTokens.gapButton),
            FilledButton(
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    ),
  );
}
