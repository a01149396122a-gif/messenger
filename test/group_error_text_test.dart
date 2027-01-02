import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException _err(String message) =>
    PostgrestException(message: message, code: 'P0001');

void main() {
  group('رسايل أخطاء المجموعة بالعربي', () {
    test('admins only', () {
      expect(groupActionErrorText(_err('admins only')), 'المشرفين بس اللي يقدروا يعملوا ده.');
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
        'المالك بس اللي يشيل مشرف.',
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

    // قبل كده كان النص الخام بيتعرض زي ما هو، فمستخدم في واجهة عربية
    // كان بيقرأ إنجليزي. دلوقتي بياخد رسالة عربية عامة، والنص الخام
    // بيروح للوج في وضع التطوير بس (شوف group_unknown_error_test.dart).
    test('رسالة غير معروفة بتظهر عربي عام بدل النص الخام', () {
      final text = groupActionErrorText(_err('some new server error'));
      expect(text, isNot('some new server error'));
      expect(text, contains('جرّب تاني'));
    });

    // «السيرفر رجّع من غير خطأ بس الحالة ما اتغيّرتش» — العيب اللي كان
    // بيخلي الشاشة تقول «تم» لعملية السيرفر رفضها.
    test('عملية ما اتنفّذتش ليها نصها هي، مش النص العام', () {
      expect(
        groupActionErrorText(const MemberActionNotApplied()),
        memberActionNotAppliedMessage,
      );
      expect(memberActionNotAppliedMessage, contains('ما نفّذش'));
    });

    test('خطأ مش من السيرفر بيرجع نص عربي عام مش فراغ', () {
      final text = groupActionErrorText(StateError('boom'));
      expect(text.trim(), isNotEmpty);
    });
  });
}
