// مسح المحادثة لازم يفضّي معاينتها في كاش القايمة في نفس اللحظة.
//
// العيب اللي الاختبار ده بيحرسه: الكاش بيتكتب بعد رد `chat_list` بس.
// المستخدم يمسح المحادثة، التطبيق يتقفل قبل ما القايمة تتحمّل تاني (أو يفتح
// من غير نت) — الصف بيعرض النص اللي اتمسح من الكاش. الداتابيز بتأكد الحالة:
// `chat_list` معاينتها فاضية (`seq <= cleared_seq`) و`chats.last_message_text`
// لسه فيه النص، فالكاش هو آخر مكان بيفضل شايله.
//
// بيتشغل بـ: flutter test test/chat_list_cache_clear_preview_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_list_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChatSummary row(String id, String text) => ChatSummary(
      id: id,
      type: ChatType.direct,
      title: 'خالد',
      myRole: ChatRole.member,
      seq: 11,
      lastMessageText: text,
      lastMessageType: 'text',
      members: const <ChatMemberInfo>[],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String me = 'me';
  const String key = 'chat_list_cache_v1_$me';

  test('مسح المحادثة بيفضّي معاينتها في الكاش ويسيب الباقي زي ما هو', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      key: jsonEncode(<Map<String, dynamic>>[
        row('c1', 'الرسالة اللي اتمسحت').toMap(),
        row('c2', 'رسالة محادثة تانية').toMap(),
      ]),
    });

    await ChatListCache.instance.clearPreview(me, 'c1');

    final prefs = await SharedPreferences.getInstance();
    final rows = jsonDecode(prefs.getString(key)!) as List<dynamic>;
    final first = Map<String, dynamic>.from(rows[0] as Map);
    final second = Map<String, dynamic>.from(rows[1] as Map);
    expect(first['last_message_text'], '');
    expect(first.containsKey('last_message_type'), isFalse);
    expect(second['last_message_text'], 'رسالة محادثة تانية');
    expect(rows, hasLength(2), reason: 'الصف نفسه يفضل، المعاينة بس تتفضّى');
  });

  test('محادثة مش في الكاش: مفيش كتابة ولا استثناء', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      key: jsonEncode(<Map<String, dynamic>>[row('c2', 'نص').toMap()]),
    });
    final before = (await SharedPreferences.getInstance()).getString(key);

    await ChatListCache.instance.clearPreview(me, 'c1');

    final after = (await SharedPreferences.getInstance()).getString(key);
    expect(after, before);
  });
}
