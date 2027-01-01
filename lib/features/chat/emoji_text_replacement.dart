import 'package:flutter/services.dart';

/// «استبدال نص برمز تعبيري»: بيحوّل رموز المشاعر المكتوبة لإيموجي وقت
/// الكتابة، زي واتساب بالظبط (`:)` بيبقى 🙂 قبل ما تبعت).
///
/// القواعد اللي متّبعاها عشان ما تبوّظش كتابة عادية:
/// - الاستبدال بيحصل بس وقت **الكتابة** (إضافة حرف)، مش وقت المسح، ومش
///   لما الـIME بيجمع حروف عربية (`composing` شغّال) — عشان ما نكسرش
///   تشكيل الكلمة اللي المستخدم لسه بيكتبها.
/// - الرمز لازم يبقى في أول النص أو قبله مسافة: `http://` فيه `:/` بس
///   اللي قبله حرف، فمش بيتبدّل.
/// - لو في أكتر من رمز مطابق بناخد الأطول (`:-)` قبل `:)`).
class EmojiTextReplacement extends TextInputFormatter {
  const EmojiTextReplacement();

  /// الرموز المدعومة. مفاتيح بحروف كبيرة وصغيرة زي ما الناس بتكتبها.
  static const Map<String, String> replacements = <String, String>{
    '<3': '❤️',
    ':-)': '🙂',
    ':)': '🙂',
    ':-(': '🙁',
    ':(': '🙁',
    ':-D': '😄',
    ':D': '😄',
    ';-)': '😉',
    ';)': '😉',
    ':-P': '😛',
    ':P': '😛',
    ':-p': '😛',
    ':p': '😛',
    ':-O': '😮',
    ':O': '😮',
    ':-*': '😘',
    ':*': '😘',
    ':-/': '😕',
    ':/': '😕',
    ':\'(': '😢',
  };

  static bool _isBoundary(String char) =>
      char == ' ' || char == '\n' || char == '\t';

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // مسح أو تحديد مش كتابة.
    if (newValue.text.length <= oldValue.text.length) return newValue;
    if (!newValue.selection.isValid || !newValue.selection.isCollapsed) {
      return newValue;
    }
    // الـIME لسه بيجمع الحروف (عربي/صيني): منلمسش النص.
    if (newValue.composing.isValid) return newValue;

    final String text = newValue.text;
    final int cursor = newValue.selection.baseOffset;
    if (cursor <= 0 || cursor > text.length) return newValue;

    String? match;
    for (final String token in replacements.keys) {
      if (token.length > cursor) continue;
      final int start = cursor - token.length;
      if (!text.startsWith(token, start)) continue;
      if (start > 0 && !_isBoundary(text[start - 1])) continue;
      if (match == null || token.length > match.length) match = token;
    }
    if (match == null) return newValue;

    final int start = cursor - match.length;
    final String emoji = replacements[match]!;
    final String next = text.replaceRange(start, cursor, emoji);
    return TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }
}
