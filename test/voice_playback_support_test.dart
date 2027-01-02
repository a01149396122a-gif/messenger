// الرسايل الصوتية اللي المشغّل ماكانش بيعرف يشغّلها:
// ٣ رسايل بـ`audio/mpeg` و٢ بـmime فاضي (من ٢٣ على القاعدة).
//
// القايمة القديمة كانت `mp4/aac/ogg` بس، والوقت اللي النوع فيه فاضي كان
// بيتقرا على إنه «مش صوت». الاختبارات دي بتثبت القاعدة الجديدة: النوع
// المخزّن بيتوحّد، والفاضي بيتستنتج من امتداد المسار، والمجهول بيتجرّب.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/voice_playback_support.dart';

void main() {
  test('النوع المخزّن بيتوحّد: باراميتر الكوديك والمرادفات', () {
    expect(normalizeAudioMime('audio/MP4;codecs=mp4a'), 'audio/mp4');
    expect(normalizeAudioMime('audio/mp3'), 'audio/mpeg');
    expect(normalizeAudioMime('audio/x-mp3'), 'audio/mpeg');
    expect(normalizeAudioMime('audio/x-m4a'), 'audio/mp4');
    expect(normalizeAudioMime('audio/x-wav'), 'audio/wav');
    expect(normalizeAudioMime(''), '');
    expect(normalizeAudioMime(null), '');
  });

  test('audio/mpeg (mp3) بقى في الأنواع اللي بتتعرض للتشغيل', () {
    expect(isVoicePlaybackMime('audio/mpeg'), isTrue);
    expect(isVoicePlaybackMime('audio/mp3'), isTrue);
    expect(isVoicePlaybackMime('audio/mp4'), isTrue);
    expect(isVoicePlaybackMime('audio/aac'), isTrue);
    expect(isVoicePlaybackMime('audio/ogg;codecs=opus'), isTrue);
    expect(isVoicePlaybackMime('audio/wav'), isTrue);
    expect(isVoicePlaybackMime('audio/webm'), isTrue);
    expect(isVoicePlaybackMime('video/mp4'), isFalse);
    expect(isVoicePlaybackMime('image/png'), isFalse);
    expect(isVoicePlaybackMime(''), isFalse);
  });

  test('mime فاضي أو غريب: النوع من امتداد media_path', () {
    expect(
      voicePlaybackMime(storedMime: '', path: 'chat/1/me/صوت_123.mp3'),
      'audio/mpeg',
    );
    expect(
      voicePlaybackMime(storedMime: null, path: 'chat/1/me/صوت_123.m4a'),
      'audio/mp4',
    );
    expect(
      voicePlaybackMime(storedMime: 'application/octet-stream', path: 'v.ogg'),
      'audio/ogg',
    );
    // رابط موقّع: الامتداد قبل `?` بحروف كبيرة.
    expect(audioMimeFromPath('chat/1/me/v.MP3?token=abc'), 'audio/mpeg');
    // مفيش ميتاداتا ومفيش امتداد: مفيش دليل (مش «مش صوت»).
    expect(voicePlaybackMime(storedMime: '', path: 'chat/1/me/voice'), isNull);
  });

  test('الحالتين اللي في القاعدة بقوا يتجرّبوا بدل ما يترفضوا', () {
    expect(
      shouldAttemptVoicePlayback(
          storedMime: 'audio/mpeg', path: 'chat/1/me/v.mp3'),
      isTrue,
    );
    expect(
      shouldAttemptVoicePlayback(storedMime: '', path: 'chat/1/me/voice_1'),
      isTrue,
    );
    expect(
      shouldAttemptVoicePlayback(
          storedMime: 'application/octet-stream', path: 'chat/1/me/v.bin'),
      isTrue,
    );
  });

  test('الرفض بس لما النوع والمسار يقولوا مش صوت', () {
    expect(
      shouldAttemptVoicePlayback(
          storedMime: 'image/png', path: 'chat/1/me/x.png'),
      isFalse,
    );
    // المسار الصوتي أقوى من نوع غلط مخزّن.
    expect(
      shouldAttemptVoicePlayback(
          storedMime: 'image/png', path: 'chat/1/me/x.mp3'),
      isTrue,
    );
    expect(shouldAttemptVoicePlayback(path: null), isFalse);
  });

  test('امتداد الملف المسجّل بيطابق نوعه (mp3 مش .m4a)', () {
    expect(audioExtensionForMime('audio/mpeg'), 'mp3');
    expect(audioExtensionForMime('audio/mp3'), 'mp3');
    expect(audioExtensionForMime('audio/mp4'), 'm4a');
    expect(audioExtensionForMime('audio/aac'), 'aac');
    expect(audioExtensionForMime('audio/ogg;codecs=opus'), 'ogg');
    // النوع الفاضي بياخد امتداد الإنكودر الافتراضي بدل اسم من غير امتداد.
    expect(audioExtensionForMime(''), 'm4a');
  });
}
