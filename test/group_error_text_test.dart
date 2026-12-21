import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException _err(String message) =>
    PostgrestException(message: message, code: 'P0001');

void main() {
  group('رسايل أخطاء المجموعة بالعربي', () {
    test('admins only', () {
      expect(groupActionErrorText(_err('admins only')), 'الأدمن بس اللي يقدر يعمل ده.');
    });

    test('groups only', () {
      expect(groupActionErrorText(_err('groups only')), 'ده مش جروب.');
    });

    test('cannot remove an owner', () {
      expect(
        groupActionErrorText(_err('cannot remove an owner')),
        'مينفعش تشيل مالك المجموعة.',
      );
    });

    test('only an owner can remove an admin', () {
      expect(
        groupActionErrorText(_err('only an owner can remove an admin')),
        'المالك بس اللي يشيل أدمن.',
      );
    });

    test('chat is full', () {
      expect(
        groupActionErrorText(_err('chat is full')),
        'المجموعة وصلت الحد الأقصى للأعضاء.',
      );
    });

    test('invite_required', () {
      expect(
        groupActionErrorText(_err('invite_required')),
        'لازم تكون داخل بدعوة عشان تضيف أعضاء.',
      );
    });

    test('رسالة غير معروفة بتفضل زي ما هي مش بتختفي', () {
      expect(groupActionErrorText(_err('some new server error')), 'some new server error');
    });

    test('خطأ مش من السيرفر بيرجع نص عربي عام مش فراغ', () {
      final text = groupActionErrorText(StateError('boom'));
      expect(text.trim(), isNotEmpty);
    });
  });
}
