// شرائح بحث المحادثة: النوع بيحدد النتيجة، والتبديل بينهم مابيسيبش نتايج
// الشريحة القديمة. القواعد في `ChatSearchFilter` (مصدر واحد للشريط وورقة
// «كل النتايج»)، فالتست بيقيس القواعد دي مباشرة على نفس المدخلات.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';

ChatMessage _msg(
  String id,
  int seq, {
  String type = 'text',
  String content = '',
  Map<String, dynamic>? metadata,
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: content,
      type: type,
      createdAt: DateTime(2026, 12, 24, 9, 15),
      metadata: metadata ?? const <String, dynamic>{},
    );

ChatMessage _video(String id, int seq) => _msg(
      id,
      seq,
      type: 'file',
      content: 'clip.mp4',
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/clip.mp4',
        'name': 'clip.mp4',
        'mime': 'video/mp4',
      },
    );

ChatMessage _file(String id, int seq) => _msg(
      id,
      seq,
      type: 'file',
      content: 'contract.pdf',
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/contract.pdf',
        'name': 'contract.pdf',
        'mime': 'application/pdf',
      },
    );

ChatMessage _voice(String id, int seq) => _msg(
      id,
      seq,
      type: 'voice',
      content: 'voice.m4a',
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/voice.m4a',
        'mime': 'audio/mp4',
      },
    );

ChatMessage _image(String id, int seq) => _msg(
      id,
      seq,
      type: 'image',
      content: 'photo.jpg',
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/photo.jpg',
        'mime': 'image/jpeg',
      },
    );

List<String> _ids(Iterable<ChatMessage> all, String? type) => ChatSearchFilter.apply(
      all,
      ChatSearchFilter(type: type),
    ).map((ChatMessage m) => m.id).toList();

void main() {
  final List<ChatMessage> all = <ChatMessage>[
    _msg('t1', 1, content: 'الاجتماع بكره الساعة ٩'),
    _msg('t2', 2, content: 'شوف اللينك ده https://example.com/x'),
    _msg('t3', 3, content: 'الموقع www.example.org'),
    _msg('t4', 4, content: 'السعر ١٢.٥ جنيه'),
    _image('i1', 5),
    _video('v1', 6),
    _voice('a1', 7),
    _file('f1', 8),
  ];

  test('شريحة «فيديو» بتتقري من الـmime مش من النوع', () {
    expect(_ids(all, 'video'), <String>['v1'],
        reason: 'الفيديو متخزّن type=file والفرق في mime — لازم يتلقط');
  });

  test('شريحة «ملفات» مابتاخدش الفيديو، والفيديو مش بيتلغي منها', () {
    expect(_ids(all, 'file'), <String>['f1'],
        reason: '«ملفات» = file من غير الفيديو');
    expect(_ids(all, null).contains('v1'), isTrue,
        reason: '«الكل» لازم يشوف الفيديو');
  });

  test('شريحة «روابط» بتلقط http وhttps وwww بس', () {
    expect(_ids(all, 'link'), <String>['t3', 't2'],
        reason: 'ترتيب الأحدث الأول: t3 (٦) قبل t2 (٢)… رقم ٣ أحدث من ٢');
    expect(_ids(all, 'link'), isNot(contains('t4')),
        reason: '«١٢.٥ جنيه» مش رابط — النقطة لوحدها مش علامة لينك');
  });

  test('شريحة «صور» و«صوت» و«نص» كل واحدة بمنطقتها', () {
    expect(_ids(all, 'image'), <String>['i1']);
    expect(_ids(all, 'voice'), <String>['a1']);
    expect(_ids(all, 'text'), <String>['t4', 't3', 't2', 't1'],
        reason: 'النص = أي رسالة مش وسائط (الروابط نص برضه)');
  });

  test('التبديل بين الشرائط مابيسيبش نتايج الشريحة القديمة', () {
    final List<String> videos = _ids(all, 'video');
    final List<String> links = _ids(all, 'link');
    expect(videos, <String>['v1']);
    expect(links.toSet().intersection(videos.toSet()), isEmpty,
        reason: 'نتيجة الفيديو فضلت في قايمة الروابط');
    expect(_ids(all, null).length, all.length,
        reason: 'رجوع لـ«الكل» لازم يرجّع كل حاجة');
  });

  test('سطر «مفيش» بيتغيّر مع الشريحة', () {
    expect(ChatSearchFilter.emptyText('video'), 'مفيش فيديوهات');
    expect(ChatSearchFilter.emptyText('link'), 'مفيش روابط');
    expect(ChatSearchFilter.emptyText('image'), 'مفيش صور');
    expect(ChatSearchFilter.emptyText('file'), 'مفيش ملفات');
    expect(ChatSearchFilter.emptyText('voice'), 'مفيش رسائل صوتية');
    expect(ChatSearchFilter.emptyText('text'), 'مفيش رسائل نصية');
    expect(ChatSearchFilter.emptyText(null), 'لم يتم العثور على رسائل',
        reason: '«الكل» بيفضل بالنص العام');
  });

  test('الرسالة المحذوفة مش نتيجة في أي شريحة', () {
    final ChatMessage deleted = _msg('d1', 9, content: 'https://gone.example')
        .copyWith(deletedAt: DateTime(2026, 12, 24, 10));
    final List<ChatMessage> withDeleted = <ChatMessage>[...all, deleted];
    expect(_ids(withDeleted, 'link'), isNot(contains('d1')));
    expect(_ids(withDeleted, null), isNot(contains('d1')));
  });
}
