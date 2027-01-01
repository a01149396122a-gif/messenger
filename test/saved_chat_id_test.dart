// «الرسائل المحفوظة» بتتعرف بالـid المحفوظ، والعنوان بديل لما المفتاح مش
// موجود — عشان إعادة التسمية ما تعملش محادثة تانية فاضية.
//
// بيتشغل بـ: flutter test test/saved_chat_id_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/saved_chat.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChatSummary _chat({
  String id = 'chat-1',
  String title = SavedChat.title,
  String member = 'me',
}) =>
    ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.owner,
      seq: 1,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: member,
          role: ChatRole.owner,
          username: 'u',
          displayName: 'u',
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SavedChat.forget('me');
  });

  tearDown(() => SavedChat.forget('me'));

  test('من غير مفتاح: التعرف بالعنوان زي الأول', () async {
    expect(SavedChat.isSaved(_chat(), 'me'), isTrue);
    expect(SavedChat.isSaved(_chat(title: 'اسم تاني'), 'me'), isFalse);
    expect(await SavedChat.loadId('me'), isNull);
  });

  test('بعد الحفظ: الاسم يتغيّر والمحادثة تفضل هي هي', () async {
    await SavedChat.remember('me', 'chat-1');
    expect(await SavedChat.loadId('me'), 'chat-1');
    // الاسم اتغيّر — ولسه محفوظات بالـid.
    expect(SavedChat.isSaved(_chat(title: 'محفوظات ٢٤٥'), 'me'), isTrue);
    expect(
      SavedChat.find(<ChatSummary>[_chat(title: 'محفوظات ٢٤٥')], 'me')?.id,
      'chat-1',
    );
    // ومحادثة تانية بنفس العنوان مش هي المحفوظات.
    expect(SavedChat.isSaved(_chat(id: 'chat-2'), 'me'), isFalse);
  });

  test('الـid بيفضل بعد إعادة القراءة (نفس المفتاح في الـprefs)', () async {
    await SavedChat.remember('me', 'chat-7');
    // فقدان الذاكرة المؤقتة (إعادة تشغيل التطبيق): بيتقرا من التخزين.
    SavedChat.forget('me');
    expect(await SavedChat.loadId('me'), 'chat-7');
    expect(SavedChat.isSaved(_chat(id: 'chat-7', title: 'أي اسم'), 'me'), isTrue);
  });

  test('محادثة مش جروب بعضو واحد مش محفوظات', () async {
    await SavedChat.remember('me', 'chat-1');
    expect(SavedChat.isSaved(_chat(member: 'friend'), 'me'), isFalse);
  });
}
