import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// نص فيه الكلمة المطابقة للبحث متظللة.
///
/// التظليل كان في شيت البحث جوه الشات بس، ونتايج البحث في قايمة المحادثات
/// كانت بتعرض النص عادي — المستخدم مش عارف ليه النتيجة دي ظهرت. واتوحّد
/// هنا كمان عشان اللون والوزن يبقوا واحد في المكانين، وأقوى من الأول
/// (0.22 ألفا كان بيدوب في الخلفية الفاتحة).
class HighlightedText extends StatelessWidget {
  const HighlightedText(
    this.text, {
    super.key,
    required this.query,
    this.style,
    this.maxLines = 2,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final needle = query.trim();
    if (needle.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final lower = text.toLowerCase();
    final target = needle.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final hit = lower.indexOf(target, start);
      if (hit < 0) break;
      if (hit > start) {
        spans.add(TextSpan(text: text.substring(start, hit)));
      }
      spans.add(TextSpan(
        text: text.substring(hit, hit + target.length),
        style: TextStyle(
          backgroundColor: context.colors.primary.withValues(alpha: Opacities.a35),
          color: context.colors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ));
      start = hit + target.length;
    }
    if (spans.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    return RichText(
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textDirection: Directionality.of(context),
      text: TextSpan(style: style, children: spans),
    );
  }
}
