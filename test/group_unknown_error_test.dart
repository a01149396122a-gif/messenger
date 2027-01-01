import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException _err(String message) =>
    PostgrestException(message: message, code: 'P0001');

void main() {
  group('رسالة سيرفر مش معروفة', () {
    test('بتظهر عربي عام، مش النص الخام بالإنجليزي', () {
      final text = groupActionErrorText(_err('new_policy_violation_xyz'));
      expect(text, isNot(contains('new_policy_violation_xyz')));
      expect(text, contains('جرّب تاني'));
    });

    test('الرسالة الخام مش بتضيع: بتتبعت للوج في وضع التطوير', () {
      // debugPrint في وضع التطوير بس؛ الاختبار بيتأكد إن النداء نفسه
      // بيحصل وما بيرميش، والنص الخام بيوصل له.
      final logs = <String>[];
      final original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) logs.add(message);
      };
      addTearDown(() => debugPrint = original);
      groupActionErrorText(_err('new_policy_violation_xyz'));
      expect(logs.any((line) => line.contains('new_policy_violation_xyz')), isTrue);
    });
  });
}
