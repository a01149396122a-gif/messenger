// أقل حجم مقبول لتسجيل صوتي: رقم واحد، ومش بايت واحد.
//
// العيب: `VoiceTokens.minVoiceFileBytes` كان **١**، و`VoiceService` كان
// بيقارن بـ**١٠٢٤** بنفسه. الفاعل كان الأصغر (١)، فأي ملف فاضي أو رأس
// بس كان بيعدّي ويتبعت كرسالة صوتية فاضية.
//
// flutter test test/voice_min_size_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/design_tokens/voice_tokens.dart';

void main() {
  test('الحد الأدنى لحجم التسجيل ١ك.ب على الأقل', () {
    expect(VoiceTokens.minVoiceFileBytes, greaterThanOrEqualTo(1024),
        reason: 'ملف ١ بايت كان بيعدّي كتسجيل صالح');
  });

  test('الحد الأدنى أقل من أي سقف رفع معروف', () {
    // القيمة مش سقف: أي تسجيل حقيقي (ثانية صوت) أكبر بكثير.
    expect(VoiceTokens.minVoiceFileBytes, lessThan(64 * 1024));
  });
}
