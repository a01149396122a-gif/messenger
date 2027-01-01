import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';

ChatMessage row({required String type, Map<String, dynamic>? metadata}) =>
    ChatMessage(
      id: 'm1',
      chatId: 'c1',
      seq: 1,
      senderId: 'friend',
      content: '',
      createdAt: DateTime(2026, 12, 21),
      type: type,
      metadata: metadata,
    );

void main() {
  test('صف نوعه voice ومعاه pack_id بيتعامل كملصق', () {
    final sticker = row(
      type: 'voice',
      metadata: <String, dynamic>{
        'path': 'stickers/u1/p1/a.webp',
        'pack_id': 'p1',
      },
    );
    expect(sticker.stickerPackId, 'p1');
    // التصنيف اللي الشاشة بتستخدمه: ملصق حتى لو النوع غلط.
    expect(sticker.isSticker || sticker.stickerPackId != null, isTrue);
  });

  test('الرسالة الصوتية الحقيقية تفضل صوت', () {
    final voice = row(
      type: 'voice',
      metadata: <String, dynamic>{
        'path': 'chat/c1/u1/voice_1.mp3',
        'duration': 7,
      },
    );
    expect(voice.stickerPackId, isNull);
    expect(voice.isVoice, isTrue);
    expect(voice.isSticker || voice.stickerPackId != null, isFalse);
  });

  test('الملصق العادي بيفضل ملصق', () {
    final sticker = row(
      type: 'sticker',
      metadata: <String, dynamic>{'path': 'stickers/u1/p1/a.webp'},
    );
    expect(sticker.isSticker, isTrue);
  });
}
