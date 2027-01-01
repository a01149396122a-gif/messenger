import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_preview.dart';
import 'package:messenger/features/chats/local_preview_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// معاينة صف القايمة لما الكاش المحلي يعرف حاجة السيرفر ما يعرفهاش.
///
/// العيب اللي الاختبارات دي بتحرسه: «حذف عندي» بيتخزن محلي (معرّفات في
/// `hidden_v1`)، وصف السيرفر لسه شايف الرسالة آخر رسالة — فالصف كان
/// بيفضل يعرض رسالة المستخدم شايلها من عنده.
void main() {
  const String me = 'me-1';
  const String other = 'other-1';
  const String chatId = 'chat-1';

  ChatSummary row({int seq = 10}) => const ChatSummary(
        id: chatId,
        type: ChatType.direct,
        title: '',
        members: <ChatMemberInfo>[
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
        lastMessageText: 'الرسالة اللي اتخفت',
        lastMessageType: 'text',
        lastSenderId: other,
      ).copyWith(seq: seq);

  ChatMessage message({
    required String id,
    required int seq,
    required String text,
    String sender = other,
    String type = 'text',
    DateTime? deletedAt,
  }) =>
      ChatMessage(
        id: id,
        chatId: chatId,
        seq: seq,
        senderId: sender,
        content: text,
        type: type,
        createdAt: DateTime(2026, 12, 27, 9, seq),
        deletedAt: deletedAt,
      );

  late LocalMessageStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = me;
    LocalMessageStore.debugResetWrites();
    store = LocalMessageStore();
  });

  /// لقطة الكاش اللي على الجهاز، وبعدها «حذف عندي» زي ما بيحصل في الشات.
  Future<void> cacheThenHide(List<ChatMessage> cached, String hiddenId) async {
    expect(await store.save(chatId, cached, revision: 5), isTrue);
    await store.addHidden(chatId, <String>[hiddenId]);
  }

  test('«حذف عندي» لآخر رسالة: الصف يعرض اللي قبلها مش المخفية', () async {
    final List<ChatMessage> cached = <ChatMessage>[
      message(id: 'm1', seq: 9, text: 'الرسالة اللي قبلها'),
      message(id: 'm2', seq: 10, text: 'الرسالة اللي اتخفت'),
    ];
    await cacheThenHide(cached, 'm2');

    expect(await store.loadHiddenSeq(chatId), 10,
        reason: 'رقم آخر رسالة مخفية لازم يتسجّل وقت الحذف');

    final ChatPreviewOverride? preview =
        await LocalPreviewSource(store: store).resolve(row());
    expect(preview, isNotNull, reason: 'الصف لازم ياخد معاينة من الكاش');
    expect(preview!.text, 'الرسالة اللي قبلها');
    expect(
      chatListSubtitle(
        chat: row(),
        meId: me,
        saved: false,
        local: preview,
      ),
      'الرسالة اللي قبلها',
    );
  });

  test('بعد ما اللقطة تتكتب من غير المخفية، المعاينة تفضل صح', () async {
    final List<ChatMessage> cached = <ChatMessage>[
      message(id: 'm1', seq: 9, text: 'الرسالة اللي قبلها'),
      message(id: 'm2', seq: 10, text: 'الرسالة اللي اتخفت'),
    ];
    await cacheThenHide(cached, 'm2');
    // الشات بيتقفل: اللقطة بتتكتب من المعروض، فالرسالة المخفية بتتشال منها.
    expect(
      await store.save(chatId, <ChatMessage>[cached.first], revision: 5),
      isTrue,
    );
    expect(await store.loadHidden(chatId), contains('m2'));

    final ChatPreviewOverride? preview =
        await LocalPreviewSource(store: store).resolve(row());
    expect(preview, isNotNull);
    expect(preview!.text, 'الرسالة اللي قبلها');
  });

  test('رسالة محلية أحدث من صف السيرفر: الصف ياخد منها', () async {
    // صف السيرفر لسه على seq ٩، والكاش وصل ١٠ (رسالة جديدة من الطرف التاني).
    await store.save(
      chatId,
      <ChatMessage>[
        message(id: 'm1', seq: 8, text: 'قديمة'),
        message(id: 'm2', seq: 9, text: 'اللي الصف شايفها'),
        message(id: 'm3', seq: 10, text: 'وصلت والصف لسه ما شافهاش'),
      ],
      revision: 7,
    );

    final ChatPreviewOverride? preview =
        await LocalPreviewSource(store: store).resolve(row(seq: 9));
    expect(preview, isNotNull);
    expect(preview!.text, 'وصلت والصف لسه ما شافهاش');
  });

  test('رسالة جديدة من حساب تاني: اسمها ونصها زي ما هي', () async {
    await store.save(
      chatId,
      <ChatMessage>[
        message(id: 'm2', seq: 9, text: 'اللي الصف شايفها'),
        message(id: 'm3', seq: 10, text: 'رسالة جديدة', sender: other),
      ],
      revision: 7,
    );

    final ChatPreviewOverride? preview =
        await LocalPreviewSource(store: store).resolve(row(seq: 9));
    expect(preview, isNotNull);
    expect(
      chatListSubtitle(chat: row(seq: 9), meId: me, saved: false, local: preview),
      'رسالة جديدة',
      reason: 'رسالة الطرف التاني في محادثة فردية من غير «أنت:»',
    );
  });

  test('الكاش متأخر عن الصف ومفيش حذف: مفيش بديل (الصف صح)', () async {
    // صف السيرفر على ١٠، والكاش لسه على ٨ — رسالة وصلت والشات ما اتفتحش.
    await store.save(
      chatId,
      <ChatMessage>[message(id: 'm1', seq: 8, text: 'قديمة')],
      revision: 3,
    );

    expect(await LocalPreviewSource(store: store).resolve(row()), isNull);
  });

  test('مفيش كاش خالص: مفيش بديل', () async {
    expect(await LocalPreviewSource(store: store).resolve(row()), isNull);
  });

  test('المخفية كانت لرسالة قديمة: آخر رسالة لسه ظاهرة', () async {
    final List<ChatMessage> cached = <ChatMessage>[
      message(id: 'm1', seq: 9, text: 'قديمة'),
      message(id: 'm2', seq: 10, text: 'آخر رسالة'),
    ];
    await cacheThenHide(cached, 'm1');

    expect(await store.loadHiddenSeq(chatId), 9);
    expect(
      await LocalPreviewSource(store: store).resolve(row()),
      isNull,
      reason: 'المخفي مش آخر رسالة، فصف السيرفر صح',
    );
  });

  test('رسالتي أنا الجديدة: «أنت:» قبل النص', () async {
    await store.save(
      chatId,
      <ChatMessage>[
        message(id: 'm2', seq: 9, text: 'اللي الصف شايفها'),
        message(id: 'm3', seq: 10, text: 'ردي أنا', sender: me),
      ],
      revision: 7,
    );

    final ChatPreviewOverride? preview =
        await LocalPreviewSource(store: store).resolve(row(seq: 9));
    expect(preview, isNotNull);
    expect(
      chatListSubtitle(chat: row(seq: 9), meId: me, saved: false, local: preview),
      'أنت: ردي أنا',
    );
  });

  test('ميديا من غير نص: نوع الرسالة بيدّي «صورة» مش سطر فاضي', () async {
    await store.save(
      chatId,
      <ChatMessage>[
        message(id: 'm2', seq: 9, text: 'اللي الصف شايفها'),
        message(id: 'm3', seq: 10, text: '', type: 'image'),
      ],
      revision: 7,
    );

    final ChatPreviewOverride? preview =
        await LocalPreviewSource(store: store).resolve(row(seq: 9));
    expect(preview, isNotNull);
    expect(
      chatListSubtitle(chat: row(seq: 9), meId: me, saved: false, local: preview),
      'صورة',
    );
  });

  test('مسح المحادثة: الرسايل اللي تحت cleared_seq مش معاينة', () async {
    await store.save(
      chatId,
      <ChatMessage>[
        message(id: 'm1', seq: 8, text: 'قديمة'),
        message(id: 'm2', seq: 9, text: 'اللي الصف شايفها'),
        message(id: 'm3', seq: 10, text: 'اتمسحت عندي'),
      ],
      revision: 7,
    );
    await store.saveClearedSeq(chatId, 10);

    expect(await LocalPreviewSource(store: store).resolve(row()), isNull);
  });

  test('محذوفة للجميع في الكاش: «تم حذف هذه الرسالة» زي الشات', () async {
    await store.save(
      chatId,
      <ChatMessage>[
        message(id: 'm2', seq: 9, text: 'اللي الصف شايفها'),
        message(
          id: 'm3',
          seq: 10,
          text: '',
          sender: other,
          deletedAt: DateTime(2026, 12, 27, 9, 30),
        ),
      ],
      revision: 7,
    );

    final ChatPreviewOverride? preview =
        await LocalPreviewSource(store: store).resolve(row(seq: 9));
    expect(preview, isNotNull);
    expect(
      chatListSubtitle(chat: row(seq: 9), meId: me, saved: false, local: preview),
      'تم حذف هذه الرسالة',
    );
  });

  test('حساب تاني على نفس الجهاز: مفيش تسريب من كاش الأول', () async {
    await store.save(
      chatId,
      <ChatMessage>[
        message(id: 'm2', seq: 9, text: 'اللي الصف شايفها'),
        message(id: 'm3', seq: 10, text: 'رسالة حساب أول'),
      ],
      revision: 7,
    );
    LocalMessageStore.currentUser = 'me-2';

    expect(
      await LocalPreviewSource(store: LocalMessageStore()).resolve(row(seq: 9)),
      isNull,
    );
  });
}
