import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_export.dart';

import 'fake_repository.dart';

/// تصدير المحادثة: الشكل والترتيب والمرفقات.
void main() {
  test('سطر لكل رسالة بالترتيب وبالتاريخ والوقت', () {
    final text = buildChatTranscript(
      messages: [
        message(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'me', content: 'تمام'),
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
      ],
      meId: 'me',
      nameOf: (uid) => uid == 'friend' ? 'سارة' : uid,
      chatTitle: 'محادثة تجربة',
    );
    final lines = text.trim().split('\n');
    expect(lines.first, 'محادثة تجربة');
    // سطر فاضي بعد العنوان، وبعده الرسايل بالترتيب.
    expect(lines[2], '[٢٠/١٢/٢٠٢٦ ١٠:٣٠] سارة: أهلاً');
    expect(lines[3], '[٢٠/١٢/٢٠٢٦ ١٠:٣٠] أنا: تمام');
  });

  test('الميديا بتتكتب بوصف بين قوسين مع التعليق', () {
    expect(
      messageExportBody(message(id: 'a', chatId: 'c', seq: 1, type: 'image', content: '')),
      '[صورة]',
    );
    expect(
      messageExportBody(message(id: 'a', chatId: 'c', seq: 1, type: 'voice', content: '')),
      '[رسالة صوتية]',
    );
    expect(
      messageExportBody(message(id: 'a', chatId: 'c', seq: 1, content: 'نص')),
      'نص',
    );
  });
}
