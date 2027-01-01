import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException _err(String message) =>
    PostgrestException(message: message, code: 'P0001');

void main() {
  group('أخطاء إنشاء المجموعة بالعربي', () {
    test('title required', () {
      expect(
        AuthService.arabicError(_err('title required')),
        'اكتب اسم للمجموعة الأول.',
      );
    });

    test('at least one member', () {
      expect(
        AuthService.arabicError(_err('at least one member')),
        'محتاج عضو واحد على الأقل في المجموعة.',
      );
    });

    test('too many members', () {
      expect(
        AuthService.arabicError(_err('too many members')),
        'عدد الأعضاء أكبر من المسموح.',
      );
    });

    test('chat is full', () {
      expect(
        AuthService.arabicError(_err('chat is full')),
        'المجموعة وصلت الحد الأقصى للأعضاء.',
      );
    });

    test('groups only', () {
      expect(
        AuthService.arabicError(_err('groups only')),
        'العملية دي للمجموعات بس.',
      );
    });

    test('admins only', () {
      expect(
        AuthService.arabicError(_err('admins only')),
        'المشرفين بس اللي يقدروا يعملوا ده.',
      );
    });

    test('رسالة عربية من السيرفر بتفضل زي ما هي', () {
      expect(
        AuthService.arabicError(_err('فيه عضو مش موجود')),
        'فيه عضو مش موجود',
      );
    });
  });
}
