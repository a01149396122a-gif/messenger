import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/status/status_image.dart';

/// العيب: فيديو الحالة كان **مكتوم على كل المنصات دايمًا** (`setVolume(0)`
/// من غير شرط) و**بيلف** (`setLooping(true)`) — فحالة فيديو بصوت كانت
/// بتتفرج من غير صوت، واللوب كان بيرجّع الفيديو من الأول والشريط مكمّل.
void main() {
  group('صوت فيديو الحالة', () {
    test('على الموبايل من غير كتم: الصوت شغال', () {
      expect(statusVideoVolume(web: false, muted: false), 1.0);
    });

    test('على الويب: مكتوم — شرط التشغيل التلقائي في المتصفح', () {
      expect(statusVideoVolume(web: true, muted: false), 0.0);
    });

    test('المستخدم كاتم صاحب الحالة: مكتوم على أي منصة', () {
      expect(statusVideoVolume(web: false, muted: true), 0.0);
      expect(statusVideoVolume(web: true, muted: true), 0.0);
    });
  });

  /// زرار السماعة في العارض: بيقرر الكتم قبل ما الفيديو يتحمّل، وعلى
  /// الويب بس. أندرويد من الأول صوت = ١، فمفيش زرار ومفيش تغيير في سلوكه.
  group('قرار الكتم اللي زرار السماعة بيغيّره', () {
    test('أندرويد: مكتوم بس لو صاحب الحالة مكتوم — الزرار مابيفرقش', () {
      expect(
        statusVideoMuted(web: false, authorMuted: false, soundOn: false),
        isFalse,
      );
      expect(
        statusVideoMuted(web: false, authorMuted: false, soundOn: true),
        isFalse,
      );
    });

    test('الويب: بيبدأ مكتوم، والزرار بيفتحه', () {
      expect(
        statusVideoMuted(web: true, authorMuted: false, soundOn: false),
        isTrue,
        reason: 'من غير الكتم المتصفح مابيشغّلش الفيديو أصلًا',
      );
      expect(
        statusVideoMuted(web: true, authorMuted: false, soundOn: true),
        isFalse,
        reason: 'دوسة السماعة لازم تفتح الصوت',
      );
    });

    test('كتم صاحب الحالة بيكسب الزرار على أي منصة', () {
      expect(
        statusVideoMuted(web: true, authorMuted: true, soundOn: true),
        isTrue,
      );
      expect(
        statusVideoMuted(web: false, authorMuted: true, soundOn: true),
        isTrue,
      );
    });
  });
}
