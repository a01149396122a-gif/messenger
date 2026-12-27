// أعمدة `chat_list` في الـselect: أي عمود مش موجود في الـview بيرجّع
// ٤٠٠ للاستعلام كله (PostgREST)، مش بيشتغل ناقص — فطلب `display_name`
// كان بيوقف تحميل المحادثات كله (التحويل + ترقيم القايمة).
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';

void main() {
  test('الـselect ما بيطلبش أعمدة مش موجودة في الـview', () {
    final Set<String> cols =
        kChatListColumns.split(',').map((String c) => c.trim()).toSet();
    // الأعمدة دي مكانها جوه `members` JSON، و`role` اسمه `my_role`.
    for (final String missing in <String>[
      'display_name',
      'avatar_url',
      'username',
      'user_id',
      'role',
    ]) {
      expect(cols.contains(missing), isFalse,
          reason: 'العمود «$missing» مش في chat_list — طلبه بيفشّل الاستعلام كله');
    }
    expect(cols.contains('my_role'), isTrue, reason: 'الدور اسمه my_role');
    expect(cols.contains('members'), isTrue,
        reason: 'أسماء وأفاتار الأعضاء بتيجي من members');
  });

  test('صف من الـview (من غير display_name) بيطلع منه اسم الطرف التاني',
      () {
    final ChatSummary chat = ChatSummary.fromMap(<String, dynamic>{
      'id': 'chat-1',
      'type': 'direct',
      'title': '',
      'seq': 3,
      'my_role': 'owner',
      'last_message_text': 'آخر رسالة',
      'members': <Map<String, dynamic>>[
        <String, dynamic>{
          'user_id': 'me',
          'role': 'owner',
          'username': 'abdullah',
          'display_name': 'عبدالله',
        },
        <String, dynamic>{
          'user_id': 'friend',
          'role': 'member',
          'username': 'sara',
          'display_name': 'سارة',
        },
      ],
    });
    expect(chat.nameOf('friend'), 'سارة',
        reason: 'اسم الطرف التاني بيتقرا من members مش من عمود في الـview');
  });
}
