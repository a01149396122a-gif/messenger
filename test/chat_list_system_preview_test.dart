// عطل ٢٥٣: معاينة رسالة النظام في القايمة كانت بتطلع «حساب محذوف: خرج من
// المجموعة» — الاسم بيتحسب من قايمة الأعضاء، واللي خرج بقى مش عضو فيها.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_preview.dart';

const String _me = 'me';

ChatSummary _group({
  required String lastText,
  String? lastType,
  String? lastSenderId,
  List<ChatMemberInfo>? members,
}) =>
    ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 10,
      members: members ??
          const <ChatMemberInfo>[
            ChatMemberInfo(
              userId: 'me',
              role: ChatRole.admin,
              username: 'abdullah',
              displayName: 'عبدالله',
            ),
            ChatMemberInfo(
              userId: 'sara',
              role: ChatRole.member,
              username: 'sara',
              displayName: 'سارة',
            ),
          ],
      lastMessageText: lastText,
      lastMessageType: lastType,
      lastSenderId: lastSenderId,
      lastMessageAt: DateTime(2026, 12, 26, 12),
    );

void main() {
  test('خروج عضو: المعاينة بالنص من غير «حساب محذوف»', () {
    // العضو اللي خرج مش موجود في القايمة خلاص — زي الحالة الحقيقية.
    final chat = _group(
      lastText: 'خرج من المجموعة',
      lastType: 'system',
      lastSenderId: 'gone',
    );
    final subtitle = chatListSubtitle(chat: chat, meId: _me, saved: false);
    expect(subtitle, 'خرج من المجموعة');
    expect(subtitle.contains('حساب محذوف'), isFalse);
  });

  test('رسالة نظام مني أنا كمان من غير «أنت:»', () {
    final chat = _group(
      lastText: 'غيّر اسم المجموعة لـ «شلة الشغل»',
      lastType: 'system',
      lastSenderId: _me,
    );
    expect(
      chatListSubtitle(chat: chat, meId: _me, saved: false),
      'غيّر اسم المجموعة لـ «شلة الشغل»',
    );
  });

  test('الرسالة العادية في المجموعة لسه فيها اسم المرسل', () {
    final chat = _group(
      lastText: 'أنا جاي بعد شوية',
      lastType: 'text',
      lastSenderId: 'sara',
    );
    expect(
      chatListSubtitle(chat: chat, meId: _me, saved: false),
      'سارة: أنا جاي بعد شوية',
    );
  });
}
