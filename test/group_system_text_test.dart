import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/group_system_text.dart';

void main() {
  group('صف النظام: «أنشأ المجموعة»', () {
    test('أنا اللي عملت المجموعة → صيغة المتكلم', () {
      expect(
        systemRowText(
          body: 'أنشأ المجموعة',
          isGroup: true,
          isMe: true,
          actorName: 'عبدالله',
        ),
        'أنت أنشأت المجموعة',
      );
    });

    test('حد تاني عملها → اسمه قبل الفعل', () {
      expect(
        systemRowText(
          body: 'أنشأ المجموعة',
          isGroup: true,
          isMe: false,
          actorName: 'أحمد',
        ),
        'أحمد أنشأ المجموعة',
      );
    });

    test('الاسم مش معروف → الفعل لوحده، مش «حساب محذوف»', () {
      expect(
        systemRowText(
          body: 'أنشأ المجموعة',
          isGroup: true,
          isMe: false,
          actorName: null,
        ),
        'أنشأ المجموعة',
      );
    });

    test('إنشاء المجموعة مش تغيير أعضاء', () {
      expect(isMemberChange('أنشأ المجموعة'), isFalse);
    });

    test('الإنشاء ما بيكسرش أفعال تانية في القاموس', () {
      expect(
        systemRowText(
          body: 'أضاف سارة',
          isGroup: true,
          isMe: true,
          actorName: 'عبدالله',
        ),
        'أنت ضفت سارة',
      );
    });
  });
}
