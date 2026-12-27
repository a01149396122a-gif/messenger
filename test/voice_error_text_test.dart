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

    test('صيغة مش مدعومة: رسالة الجهاز، ومفيش كلام متصفح بره الويب', () {
      final text = voiceRecorderErrorText(
        'Bad state: MediaRecorder: no supported audio type in this browser',
      );
      // التستات بتشتغل بـ kIsWeb = false، يعني منصة مش متصفح: النص لازم
      // يقول إن الجهاز مش بيدعم النوع، وممنوع يقول «جرّب كروم أو سفاري».
      expect(text, contains('الجهاز مش بيدعم'));
      expect(text, isNot(contains('كروم')));
      expect(text, isNot(contains('جرّب تاني')));
    });

    test('SecurityError (صفحة مش https أو iframe): إذن، مش فشل عابر', () {
      final text = voiceRecorderErrorText(
        'SecurityError: getUserMedia is not allowed in this context',
      );
      expect(text, anyOf(contains('إذن'), contains('المتصفح')));
      expect(text, isNot(contains('جرّب تاني')));
      expect(VoiceService.classifyStartError('SecurityError: blocked'),
          VoiceStartResult.denied);
    });

    test('متصفح قديم مفيهوش MediaRecorder: مش مدعوم، مش فشل عابر', () {
      expect(
        VoiceService.classifyStartError(
            'ReferenceError: MediaRecorder is not defined'),
        VoiceStartResult.unsupported,
      );
    });

    test('إذن اتقفل من غير اختيار (dismissed): إذن', () {
      expect(
        VoiceService.classifyStartError('NotAllowedError: Permission dismissed'),
        VoiceStartResult.denied,
      );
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
