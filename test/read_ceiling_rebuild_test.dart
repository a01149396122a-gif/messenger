// عطل: فقاعات الميديا (صورة/فيديو/ملف) فضلت ✓ واحدة رمادية بينما فقاعات
// النص في نفس الشات بقت ✓✓ زرقاء بنفس سقف القراءة.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('تغيّر سقف القراءة بيعيد بناء الشات (مش بس بيبلّغ الـnotifier)', () {
    final source =
        File('lib/features/chat/chat_screen.dart').readAsStringSync();
    final start = source.indexOf('void _applyCeilings(');
    expect(start, greaterThan(0));
    final body = source.substring(start, start + 1200);
    expect(body.contains('_ceilings.value = next;'), isTrue);
    expect(body.contains('setState(() {});'), isTrue,
        reason: 'إعادة البناء عند تغيّر السقف اتشالت');
  });
}
