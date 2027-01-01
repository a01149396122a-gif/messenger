// test-quality: منطق بحت على نتيجة العملية الإدارية (قايمة أعضاء داخلة،
// قرار خارج) — مفيش واجهة ولا نداء سيرفر.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/member_action_verification.dart';

ChatMemberInfo _member(String id, ChatRole role) => ChatMemberInfo(
      userId: id,
      role: role,
      username: 'u_$id',
      displayName: 'U $id',
    );

void main() {
  // العيب اللي البوابة دي بتحميه: «تم» بتتعرض لعملية السيرفر رفضها.
  // القرار مش على نص الرسالة — على الحالة اللي رجعت من السيرفر.
  group('تحقّق العملية الإدارية', () {
    test('إزالة: العضو لسه موجود → مش متطبّقة (يعني «تم» ممنوعة)', () {
      final members = <ChatMemberInfo>[
        _member('a', ChatRole.member),
        _member('me', ChatRole.owner),
      ];
      expect(
        memberActionApplied(action: 'remove', userId: 'a', members: members),
        isFalse,
      );
    });

    test('إزالة: العضو اختفى فعلًا → متطبّقة', () {
      final members = <ChatMemberInfo>[_member('me', ChatRole.owner)];
      expect(
        memberActionApplied(action: 'remove', userId: 'a', members: members),
        isTrue,
      );
    });

    test('تغيير دور: الدور ما اتغيّرش → مش متطبّقة', () {
      final members = <ChatMemberInfo>[_member('a', ChatRole.member)];
      expect(
        memberActionApplied(
          action: 'admin',
          userId: 'a',
          members: members,
          newRole: ChatRole.admin,
        ),
        isFalse,
      );
    });

    test('تغيير دور: الدور بقى المطلوب → متطبّقة', () {
      final members = <ChatMemberInfo>[_member('a', ChatRole.admin)];
      expect(
        memberActionApplied(
          action: 'admin',
          userId: 'a',
          members: members,
          newRole: ChatRole.admin,
        ),
        isTrue,
      );
    });

    test('دور مطلوب مش معروف (newRole فاضي) → مش متطبّقة، مش «تم»', () {
      final members = <ChatMemberInfo>[_member('a', ChatRole.admin)];
      expect(
        memberActionApplied(action: '???', userId: 'a', members: members),
        isFalse,
      );
    });
  });
}
