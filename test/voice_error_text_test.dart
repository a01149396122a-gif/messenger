import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/voice_service.dart';
import 'package:messenger/features/chat/voice/voice_error_text.dart';

/// رسالة فشل التسجيل لازم تقول السبب الحقيقي.
///
/// العيب اللي الملف ده بيحرسه: مسار ماكينة التسجيل كان بيرد على كل فشل
/// بـ«جرّب تاني» — حتى لو الإذن مقفول من إعدادات المتصفح، وإعادة المحاولة
/// مش هتنجح أبداً. المستخدم كان بيدوس وما بيحصلش حاجة وما بيعرفش ليه.
void main() {
  group('voiceRecorderErrorText', () {
    test('إذن مقفول: بيقول إن الإذن هو المشكلة، ومش بيوعد بإعادة محاولة', () {
      final text = voiceRecorderErrorText('NotAllowedError: Permission denied');
      expect(text, contains('إذن'));
      expect(text, contains('اسمح'));
      expect(text, isNot(contains('جرّب تاني')));
    });

    test('مفيش مايك: بيقول مفيش ميك', () {
      final text = voiceRecorderErrorText(
        'NotFoundError: Requested device not found',
      );
      expect(text, contains('مفيش ميك'));
      expect(text, isNot(contains('جرّب تاني')));
    });

    test('صيغة مش مدعومة: بيقول المتصفح مش بيسجل، مش «جرّب تاني»', () {
      final text = voiceRecorderErrorText(
        'Bad state: MediaRecorder: no supported audio type in this browser',
      );
      expect(text, contains('مش متاح في المتصفح'));
      expect(text, isNot(contains('جرّب تاني')));
    });

    test('فشل عابر: الحالة الوحيدة اللي فيها «جرّب تاني»', () {
      final text = voiceRecorderErrorText('TimeoutError: weird');
      expect(text, contains('جرّب تاني'));
    });

    test('الحالات الأربع نصوصها مختلفة عن بعض', () {
      final texts = <String>{
        voiceRecorderErrorText('NotAllowedError: Permission denied'),
        voiceRecorderErrorText('NotFoundError: Requested device not found'),
        voiceRecorderErrorText('NotReadableError: Could not start audio'),
        voiceRecorderErrorText('TimeoutError: weird'),
      };
      expect(texts.length, 4);
    });
  });

  group('voiceProblemText', () {
    test('ok مش بيرجّع رسالة', () {
      expect(voiceProblemText(VoiceStartResult.ok), isEmpty);
    });
  });
}
