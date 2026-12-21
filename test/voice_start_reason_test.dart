import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/voice_service.dart';

/// 57: كل سبب فشل لازم يبان للمستخدم برسالة مختلفة. قبل كده كل الأسباب
/// كانت بترجع false ورسالة واحدة، أو ولا حاجة خالص.
void main() {
  test('تصنيف أخطاء getUserMedia', () {
    expect(
      VoiceService.classifyForTest(
          'DomException: NotFoundError: Requested device not found'),
      VoiceStartResult.noDevice,
    );
    expect(
      VoiceService.classifyForTest('NotAllowedError: Permission denied'),
      VoiceStartResult.denied,
    );
    expect(
      VoiceService.classifyForTest('NotReadableError: Could not start audio'),
      VoiceStartResult.busy,
    );
    expect(
      VoiceService.classifyForTest('UnsupportedError: MediaRecorder missing'),
      VoiceStartResult.unsupported,
    );
    expect(
      VoiceService.classifyForTest('something else entirely'),
      VoiceStartResult.failed,
    );
  });
}
