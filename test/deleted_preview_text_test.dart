// بريفيو الرسالة المحذوفة في القايمة = نص الفقاعة، من مصدر واحد.
//
// العيب اللي كان: القايمة كانت بتعرض نص السيرفر زي ما هو. التريجر بيخزّن
// «رسالة محذوفة»، وبيانات قديمة فيها «رسالة محدودة» — والفقاعة بتقول
// «تم حذف هذه الرسالة». نصين لنفس الحالة.
//
// بيتشغل بـ: flutter test test/deleted_preview_text_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_preview.dart';

ChatSummary _chat(String text) => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: 'QA',
      myRole: ChatRole.owner,
      seq: 5,
      lastMessageText: text,
      lastMessageType: 'text',
      lastSenderId: 'me',
      lastMessageAt: DateTime(2026, 12, 20, 10, 0),
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'me',
            displayName: 'أنا'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
    );

void main() {
  test('كل صيغة محذوفة بتطلع بنفس نص الفقاعة', () {
    for (final String marker in <String>[
      'تم حذف هذه الرسالة',
      'رسالة محذوفة',
      'رسالة محدودة',
      '—',
    ]) {
      final subtitle = chatListSubtitle(
        chat: _chat(marker),
        meId: 'me',
        saved: false,
      );
      expect(subtitle, kDeletedMessageText, reason: 'الصيغة: $marker');
      expect(subtitle, deletedMessageLabel);
      expect(subtitle.contains('أنت:'), isFalse,
          reason: 'واتساب ما بيحطّش اسم المرسل على المحذوفة');
    }
  });

  test('رسالة عادية ما اتغيّرتش', () {
    // المباشر بيحطّ «أنت:» قبل رسايلي — ده سلوك القايمة العادي.
    expect(
      chatListSubtitle(chat: _chat('رسالة عادية'), meId: 'me', saved: false),
      'أنت: رسالة عادية',
    );
  });

  test('النص مكتوب مرة واحدة في الكود', () {
    final files = <String>[
      'lib/domain/models/message.dart',
      'lib/features/chats/chat_list_preview.dart',
      'lib/features/chat/chat_text_bubble.dart',
      'lib/features/chat/message_info_sheet.dart',
      'lib/domain/models/reply_snapshot.dart',
    ];
    var literals = 0;
    for (final path in files) {
      final src = File(path).readAsStringSync();
      literals += RegExp("'تم حذف هذه الرسالة'").allMatches(src).length;
    }
    expect(literals, 1, reason: 'المصدر الوحيد هو kDeletedMessageText');
  });
}
