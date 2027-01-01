import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_preview.dart';

/// معاينة المحادثة في القايمة: لازم تفضل مفهومة في كل الحالات، وممنوع
/// توصل لـ«انت: .» ولا لـ«انت:» معلّقة على آخر الشات.
void main() {
  const me = 'me-1';
  const other = 'other-1';

  ChatSummary direct({
    required String lastMessageText,
    String? lastSenderId = other,
    String? lastMessageType,
    ChatType type = ChatType.direct,
    List<ChatMemberInfo>? members,
  }) =>
      ChatSummary(
        id: 'c1',
        type: type,
        title: '',
        members: members ??
            const <ChatMemberInfo>[
              ChatMemberInfo(
                userId: me,
                role: ChatRole.member,
                username: 'me',
                displayName: 'أنا',
              ),
              ChatMemberInfo(
                userId: other,
                role: ChatRole.member,
                username: 'khaled',
                displayName: 'خالد',
              ),
            ],
        myRole: ChatRole.member,
        seq: 10,
        lastMessageText: lastMessageText,
        lastSenderId: lastSenderId,
        lastMessageType: lastMessageType,
      );

  String subtitle(ChatSummary chat, {bool saved = false, String draft = ''}) =>
      chatListSubtitle(chat: chat, meId: me, saved: saved, draft: draft);

  group('رسالة محذوفة', () {
    test('آخر رسالة اتحذفت والسيرفر رجّع المعاينة فاضية: مش «انت:»', () {
      final chat = direct(lastMessageText: '', lastSenderId: me);
      expect(subtitle(chat), 'ابدأ الكلام');
    });

    test('محذوفة في جروب: عدد الأعضاء بدل سطر فاضي', () {
      final chat = direct(
        lastMessageText: '',
        lastSenderId: me,
        type: ChatType.group,
      );
      // المثنى مرفوع «عضوان» لأنه ليبل مستقل، والجمع «أعضاء» من ٣ لفوق.
      expect(subtitle(chat), anyOf(contains('عضوان'), contains('أعضاء')));
      expect(subtitle(chat), isNot(contains('أنت:')));
    });

    test('محذوفة ومحفوظة: وصف المحفوظات', () {
      final chat = direct(lastMessageText: '', lastSenderId: me);
      expect(subtitle(chat, saved: true), contains('ملاحظاتك'));
    });
  });

  group('مرفق من غير تعليق', () {
    test('صورة من غير تعليق (المحتوى فاضي): «صورة» مش «ابدأ الكلام»', () {
      final chat = direct(
        lastMessageText: '',
        lastSenderId: me,
        lastMessageType: 'image',
      );
      expect(subtitle(chat), 'أنت: صورة');
    });

    test('صورة من غير تعليق والسيرفر خزّن نقطة بدل النص: مفيش «انت: .»', () {
      final chat = direct(
        lastMessageText: '.',
        lastSenderId: me,
        lastMessageType: 'image',
      );
      expect(subtitle(chat), 'أنت: صورة');
      expect(subtitle(chat), isNot(contains('.')));
    });

    test('ملصق من غير تعليق', () {
      final chat = direct(
        lastMessageText: '',
        lastSenderId: me,
        lastMessageType: 'sticker',
      );
      expect(subtitle(chat), 'أنت: ملصق');
    });

    test('رسالة صوتية من غير تعليق', () {
      final chat = direct(
        lastMessageText: '',
        lastSenderId: me,
        lastMessageType: 'voice',
      );
      expect(subtitle(chat), 'أنت: رسالة صوتية');
    });

    test('ملف من غير تعليق', () {
      final chat = direct(
        lastMessageText: '',
        lastSenderId: me,
        lastMessageType: 'file',
      );
      expect(subtitle(chat), 'أنت: ملف');
    });

    test('مرفق من الطرف التاني: من غير «انت» ولا اسم معلّق', () {
      final chat = direct(
        lastMessageText: '.',
        lastMessageType: 'image',
      );
      expect(subtitle(chat), 'صورة');
    });
  });

  group('مرفق بتعليق', () {
    test('صورة بتعليق: التعليق هو المعاينة', () {
      final chat = direct(
        lastMessageText: 'البحر النهاردة',
        lastSenderId: me,
        lastMessageType: 'image',
      );
      expect(subtitle(chat), 'أنت: البحر النهاردة');
    });

    test('ملف باسمه: الاسم بيفضل زي ما هو', () {
      final chat = direct(
        lastMessageText: 'فاتورة_ديسمبر.pdf',
        lastSenderId: me,
        lastMessageType: 'file',
      );
      expect(subtitle(chat), 'أنت: فاتورة_ديسمبر.pdf');
    });
  });

  group('مسافات وسطور فاضية', () {
    test('مسافات بس: مفيش معاينة ومفيش «انت:»', () {
      final chat = direct(lastMessageText: '   ', lastSenderId: me);
      expect(subtitle(chat), 'ابدأ الكلام');
    });

    test('سطور فاضية بس (نص متعدد السطور): نفس الحكم', () {
      final chat = direct(lastMessageText: '\n\n\t\n  \n', lastSenderId: me);
      expect(subtitle(chat), 'ابدأ الكلام');
    });

    test('نص فيه سطور فاضية في النص: سطر واحد منضّف', () {
      final chat = direct(
        lastMessageText: 'تمام\n\n\nبكرة الصبح',
        lastSenderId: me,
      );
      expect(subtitle(chat), 'أنت: تمام بكرة الصبح');
    });

    test('نقط بس (لو السيرفر خزّنها): مفيش «انت: .»', () {
      final chat = direct(lastMessageText: '.', lastSenderId: me);
      expect(subtitle(chat), 'ابدأ الكلام');
      expect(subtitle(chat), isNot(contains('أنت:')));
    });

    test('نقط كتير أو شرطة أو علامة استفهام: نفس الحكم', () {
      for (final raw in <String>['...', '…', '-', '؟', '..  ..']) {
        final chat = direct(lastMessageText: raw, lastSenderId: me);
        expect(subtitle(chat), 'ابدأ الكلام', reason: 'المعاينة: $raw');
      }
    });

    test('المسودة بتغلب أي معاينة', () {
      final chat = direct(lastMessageText: '.', lastSenderId: me);
      expect(subtitle(chat, draft: '   ') , 'ابدأ الكلام');
      expect(subtitle(chat, draft: 'هكتب بكره'), 'مسودة: هكتب بكره');
    });
  });

  group('رسالة عادية من الطرف التاني', () {
    test('فردية: النص من غير اسم', () {
      expect(subtitle(direct(lastMessageText: 'وصلت؟')), 'وصلت؟');
    });

    test('جروب: اسم الكاتب', () {
      final chat = direct(
        lastMessageText: 'اجتماع بكره',
        type: ChatType.group,
      );
      expect(subtitle(chat), 'خالد: اجتماع بكره');
    });

    test('جروب: اسم الكاتب مش بيتكرر لو السيرفر حطّه جوّا النص', () {
      // اللي كان بيطلع في القايمة: «خالد: خالد: أنا جاي بعد شوية».
      final chat = direct(
        lastMessageText: 'خالد: أنا جاي بعد شوية',
        type: ChatType.group,
      );
      expect(subtitle(chat), 'خالد: أنا جاي بعد شوية');
    });

    test('جروب: اسم عضو تاني في النص مايتشالش', () {
      final chat = direct(
        lastMessageText: 'سارة: خالد جاي؟',
        type: ChatType.group,
      );
      expect(subtitle(chat), 'خالد: سارة: خالد جاي؟');
    });
  });
}
