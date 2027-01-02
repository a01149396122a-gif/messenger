import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// كل مكان بيفتح `MediaViewer` لازم يبعتله `resolveUrl`.
///
/// على الويب العارض بيجيب اللينك الموقّع من الـresolver ده. من غيره الصورة
/// بتفضل سبينر و«تحميل» بيرجّع «مش قادر أنزّل الصورة — جرّب من تاب جديد أو
/// شبكة تانية» — ده اللي كان بيحصل في معرض الميديا: العارض كان بيفتح من
/// غير `resolveUrl` بينما الشات بيبعته.
void main() {
  test('every MediaViewer call site passes resolveUrl', () {
    final List<String> violations = <String>[];
    for (final FileSystemEntity entity
        in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String src = entity.readAsStringSync();
      int from = 0;
      while (true) {
        final int i = src.indexOf('MediaViewer(', from);
        if (i < 0) break;
        from = i + 1;
        final String head = src.substring(i < 40 ? 0 : i - 40, i);
        // تعريف الـconstructor (`const MediaViewer({`) مش call site.
        if (head.contains('const ')) continue;
        final int close = _matchingParen(src, i + 'MediaViewer'.length);
        if (close < 0) continue;
        if (!src.substring(i, close + 1).contains('resolveUrl:')) {
          final int line = '\n'.allMatches(src.substring(0, i)).length + 1;
          violations.add('${entity.path}:$line');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'عارض بيتفتح من غير resolveUrl: ${violations.join(', ')}',
    );
  });
}

/// موضع القوس اللي بيقفل القوس اللي عند [openIndex]، أو -1.
int _matchingParen(String src, int openIndex) {
  int depth = 0;
  for (int i = openIndex; i < src.length; i++) {
    final String c = src[i];
    if (c == '(') depth++;
    if (c == ')') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}
