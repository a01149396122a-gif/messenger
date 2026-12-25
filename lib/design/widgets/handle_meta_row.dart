import 'package:flutter/widgets.dart';

/// سطر «@username · الدور» في صفوف الأعضاء.
///
/// ليه مش `Ltr.isolate`؟ محارف العزل (U+2066/U+2069) بتتحفظ في الكوبي،
/// فالمستخدم لما ينسخ الـhandle بياخد محارف مخفية معاه فالبحث والإشارة
/// بيتكسروا. وكمان `TextOverflow.ellipsis` ممكن يقص بين الفتح والإغلاق
/// فيطلع نص مقلوب. الحل الصح: `Directionality` متداخل حوالين الـText
/// اللاتيني لوحده — تشكيل العربي اللي حواليه مايتلمسش لأنه run منفصل.
class HandleMetaRow extends StatelessWidget {
  const HandleMetaRow({
    super.key,
    required this.handle,
    this.labels = const <String>[],
    required this.style,
  });

  /// اسم المستخدم من غير «@» أو معاها.
  final String handle;

  /// اللي بعد « · »: الدور، و«أنت» لو العضو هو المستخدم الحالي.
  final List<String> labels;

  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final String clean = handle.startsWith('@') ? handle.substring(1) : handle;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        Flexible(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              '@$clean',
              textDirection: TextDirection.ltr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
        for (final label in labels)
          Flexible(
            child: Text(
              ' · $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
      ],
    );
  }
}
