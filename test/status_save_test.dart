import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/supabase_status_repository.dart';

StatusItem _item({
  required String kind,
  String? caption,
  String? text,
  String? mediaPath,
}) {
  final now = DateTime(2026, 12, 21, 12);
  return StatusItem(
    id: 's1',
    userId: 'u1',
    kind: kind,
    createdAt: now,
    expiresAt: now.add(const Duration(hours: 24)),
    text: text,
    caption: caption,
    mediaPath: mediaPath,
  );
}

void main() {
  group('حفظ الحالة على الجهاز: امتداد الملف', () {
    test('الفيديو بيتحفظ mp4 مش txt', () {
      final video = _item(
        kind: 'video',
        caption: 'تعليق على الفيديو',
        mediaPath: 'status/u1/clip.mp4',
      );
      expect(statusSaveExtension(video), 'mp4');
      // العيب القديم: الفيديو كان بياخد فرع النص فيتحفظ .txt
      expect(statusSaveExtension(video), isNot('txt'));
    });

    test('الصورة بتتحفظ jpg', () {
      final image = _item(
        kind: 'image',
        caption: 'تعليق',
        mediaPath: 'status/u1/photo.jpg',
      );
      expect(statusSaveExtension(image), 'jpg');
    });

    test('الحالة النصية بتتحفظ txt', () {
      final text = _item(kind: 'text', text: 'كلام');
      expect(statusSaveExtension(text), 'txt');
    });

    test('نص فاضي أو تعليق فاضي ما بيكسرش الامتداد', () {
      final videoNoCaption = _item(
        kind: 'video',
        mediaPath: 'status/u1/clip.mp4',
      );
      expect(statusSaveExtension(videoNoCaption), 'mp4');
      final textEmpty = _item(kind: 'text', text: '');
      expect(statusSaveExtension(textEmpty), 'txt');
    });
  });
}
