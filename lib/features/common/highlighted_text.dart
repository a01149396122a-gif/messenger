import 'package:flutter/material.dart';

import '../../data/ar_text.dart';
import '../../theme/app_theme.dart';

/// نص فيه الكلمة المطابقة للبحث متظللة.
///
/// التظليل كان في شيت البحث جوه الشات بس، ونتايج البحث في قايمة المحادثات
/// كانت بتعرض النص عادي — المستخدم مش عارف ليه النتيجة دي ظهرت. واتوحّد
/// هنا كمان عشان اللون والوزن يبقوا واحد في المكانين، وأقوى من الأول
/// (0.22 ألفا كان بيدوب في الخلفية الفاتحة).
///
/// المطابقة بتتم على النص المطبَّع ([ArText]) مش على النص الخام: السيرفر
/// بيرجّع «أحمد» لما تكتب «احمد»، ومن غير التطبيع كانت النتيجة بتظهر من
/// غير أي تظليل — يعني المستخدم بيفتكرها نتيجة غلط.
class HighlightedText extends StatelessWidget {
  const HighlightedText(
    this.text, {
    super.key,
    required this.query,
    this.style,
    this.maxLines = 2,
    this.highlightColor,
    this.textColor,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final int maxLines;

  /// لون خلفية الكلمة المطابقة. null = لون العلامة الافتراضي.
  final Color? highlightColor;

  /// لون نص الكلمة المطابقة. null = لون النص الأساسي.
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final ranges = ArText.matchesIn(text, query);
    if (ranges.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final highlight = TextStyle(
      backgroundColor:
          highlightColor ?? context.colors.primary.withValues(alpha: Opacities.a35),
      color: textColor ?? context.colors.textPrimary,
      fontWeight: FontWeight.w700,
    );
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final range in ranges) {
      if (range.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, range.start)));
      }
      spans.add(TextSpan(
        text: text.substring(range.start, range.end),
        style: highlight,
      ));
      cursor = range.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return RichText(
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textDirection: Directionality.of(context),
      text: TextSpan(style: style, children: spans),
    );
  }
}
