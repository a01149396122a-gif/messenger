import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';

/// مجموعة صفوف مسطّحة تحت عنوان صغير باهت، وبين كل صفين فاصل شعري واحد.
///
/// القاعدة اللي بتمنع «صناديق جوه صناديق»: القسم مش بيلف الصفوف في كارت
/// ولا بيرسم حدود — الخلفية خلفية الشاشة، والفاصل هو الحاجة الوحيدة اللي
/// بتفصل. العنوان بلون [AppPalette.textMuted]، والفاصل بسُمك
/// [Sizes.hairlineDivider] وبحشوة [Space.u16] من الطرفين.
class RsSection extends StatelessWidget {
  const RsSection({
    super.key,
    this.header,
    this.children = const <Widget>[],
    this.footer,
    this.dividerIndent = Space.u16,
  });

  /// عنوان المجموعة (اختياري).
  final String? header;

  final List<Widget> children;

  /// سطر شرح صغير تحت آخر صف (اختياري).
  final String? footer;

  /// مسافة بداية الفاصل ونهايته.
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final palette = context.p;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: Sizes.hairlineDivider,
            thickness: Sizes.hairlineDivider,
            color: palette.divider,
            indent: dividerIndent,
            endIndent: dividerIndent,
          ),
        );
      }
      rows.add(children[i]);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (header != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16,
              Space.u16,
              Space.u16,
              Space.u8,
            ),
            child: Text(
              header!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.typography.sectionHeader
                  .copyWith(color: palette.textMuted),
            ),
          ),
        ...rows,
        if (footer != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16,
              Space.u8,
              Space.u16,
              Space.u8,
            ),
            child: Text(
              footer!,
              style:
                  context.typography.caption.copyWith(color: palette.textMuted),
            ),
          ),
      ],
    );
  }
}
