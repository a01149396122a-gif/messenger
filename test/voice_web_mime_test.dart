import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/voice/voice_web_mime.dart';

/// نوع التسجيل اللي بيتحدد من اللي المتصفح رجّعه.
///
/// القاعدة اللي الباكيت بيمشي عليها: قائمة أنواع صريحة، وباراميتر الكوديك
/// (`;codecs=...`) بيتشال قبل الإرسال. أي نوع برّه القائمة (زي webm اللي
/// كروم القديم بيسجل بيه) بيرجع null عشان الشاشة تقول للمستخدم إن المتصفح
/// مش مدعوم بدل ما ترفع ملف السيرفر هيرفضه.
void main() {
  test('mp4 بباراميتر كوديك بيتشال وامتداده m4a', () {
    expect(
      voiceUploadType('audio/mp4;codecs=mp4a'),
      (mime: 'audio/mp4', ext: 'm4a'),
    );
    expect(voiceUploadType('audio/mp4'), (mime: 'audio/mp4', ext: 'm4a'));
  });

  test('الحالة والمسافات مش بتفرق', () {
    expect(
      voiceUploadType(' AUDIO/MP4 ;codecs=mp4a.40.2 '),
      (mime: 'audio/mp4', ext: 'm4a'),
    );
    expect(
      voiceUploadType('audio/ogg;codecs=opus'),
      (mime: 'audio/ogg', ext: 'ogg'),
    );
  });

  test('كل نوع في القائمة بيرجع بامتداده', () {
    expect(voiceUploadType('audio/aac'), (mime: 'audio/aac', ext: 'aac'));
    expect(voiceUploadType('audio/mpeg'), (mime: 'audio/mpeg', ext: 'mp3'));
  });

  test('webm وفاضي ومجهول بيرجعوا null', () {
    expect(voiceUploadType('audio/webm;codecs=opus'), isNull);
    expect(voiceUploadType(''), isNull);
    expect(voiceUploadType(null), isNull);
    expect(voiceUploadType('video/mp4'), isNull);
  });
}
