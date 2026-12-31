// أعمدة `chat_list`: أي عمود مش موجود في الـview بيرجّع ٤٠٠ للاستعلام كله
// (PostgREST)، مش بيشتغل ناقص — فعمود واحد غلط بيوقف تحميل المحادثات كله
// (التحويل + ترقيم القايمة + بانر خطأ).
//
// التست بيمسك **أي** عمود جديد: أي حاجة مش في القايمة الحقيقية للـview
// بتفشل هنا، مش بعد ما تطلع للإنتاج.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';

/// الأعمدة الحقيقية في الـview `chat_list` (٢٤ عمود).
const Set<String> _viewColumns = <String>{
  'id',
  'type',
  'title',
  'photo_url',
  'direct_key',
  'seq',
  'last_message_text',
  'last_message_at',
  'last_sender_id',
  'my_role',
  'members',
  'my_last_read_seq',
  'unread_count',
  'group_min_read_seq',
  'disappearing_seconds',
  'pinned_at',
  'muted_until',
  'archived_at',
  'my_read_anchor_seq',
  'first_unread_seq',
  'unread_after_clear',
  'send_permission',
  'add_permission',
  'last_message_type',
  // patch_188 (اتنفّذ على القاعدة): `chats.is_saved` وبيوصل في الـview.
  'is_saved',
};

void main() {
  test('كل عمود في الـselect موجود في الـview', () {
    final Set<String> cols =
        kChatListColumns.split(',').map((String c) => c.trim()).toSet();
    final List<String> missing =
        cols.where((String c) => !_viewColumns.contains(c)).toList();
    expect(missing, isEmpty,
        reason: 'الأعمدة دي مش في chat_list وطلبها بيرجّع ٤٠٠: $missing');
  });

  test('أسماء الأعمدة اللي بتتلخبط: my_last_read_seq مش last_read_seq', () {
    final Set<String> cols =
        kChatListColumns.split(',').map((String c) => c.trim()).toSet();
    expect(cols.contains('last_read_seq'), isFalse,
        reason: 'العمود اسمه my_last_read_seq في الـview');
    expect(cols.contains('my_last_read_seq'), isTrue);
    expect(cols.contains('wallpaper'), isFalse,
        reason: 'wallpaper مش عمود في chat_list');
  });

  test('صف من الـview (من غير display_name) بيطلع منه اسم الطرف التاني', () {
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
    expect(chat.nameOf('friend'), 'سارة');
  });
}
