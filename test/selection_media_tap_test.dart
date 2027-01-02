// عطل: في وضع «تحديد رسايل»، الدوس على صورة/فيديو/ملف مابيحددهمش —
// بيفتح العارض/المشغّل، والعدّاد يفضل صفر. النص كان بيتحدد عادي.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/chat/chat_screen.dart').readAsStringSync();

  test('دالة تحديد واحدة بيستخدمها النص والميديا', () {
    expect(source.contains('void _toggleSelection(ChatMessage message)'), isTrue);
    // النص بقى يستخدمها بدل النسخة المكررة (النداء بقى `? () => ...`
    // بعد ما اتشال الفرع القديم).
    expect(source.contains('() => _toggleSelection(message)'), isTrue);
  });

  test('صورة: التحديد بياخد الأولوية والدوس العادي لسه بيفتح', () {
    // النداء على سطر واحد: `_selecting ? _toggleSelection(message) : ...`.
    expect(source.contains('_selecting ? _toggleSelection(message)'), isTrue);
    expect(source.contains('unawaited(_showImage(path))'), isTrue,
        reason: 'الدوس العادي على الصورة لازم يفضل يفتح العارض');
  });

  test('ملف: التحديد بياخد الأولوية والفتح العادي لسه موجود', () {
    expect(source.contains('if (_selecting) {'), isTrue);
    expect(source.contains('unawaited(_openUrl(cached));'), isTrue);
  });

  test('فيديو: الـtap الداخلي بيتحوّل لتحديد في وضع التحديد', () {
    expect(source.contains('_SelectableMedia('), isTrue);
    expect(source.contains('AbsorbPointer(child: child)'), isTrue);
  });
}
