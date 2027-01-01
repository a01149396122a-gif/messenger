/// ساعة التطبيق اللي بتقاوم تغيير ساعة الجهاز.
///
/// المشكلة: قرارات زي «الرسالة المختفية انتهت» و«الحالة خلصت» بتقارن
/// وقت الانتهاء اللي جاي من السيرفر بساعة الجهاز. لو المستخدم غيّر ساعته
/// (أو النظام ظبطها لوحده)، القرارات دي بتقلب: قفزة لقدام بتمسح رسايل
/// لسه وقتها، وقفزة لورا بتخلي رسايل منتهية تفضل ظاهرة.
///
/// الحل: عدّاد زمني (Stopwatch) مش بيتأثر بساعة النظام. بنمسك لحظة
/// مرجعية، وبنمشي عليها. كل ما نشوف إن ساعة النظام متسقة مع العدّاد
/// (الفرق صغير)، بنعيد المرجع — فالسلوك الطبيعي بيفضل زي ما هو، والقفزة
/// الكبيرة بتتجاهل بدل ما تقلب القرارات.
import 'package:flutter/foundation.dart' show visibleForTesting;

class WallClock {
  WallClock._();

  /// أكبر فرق مقبول بين العدّاد وساعة النظام قبل ما نعتبرها قفزة.
  static const Duration jumpTolerance = Duration(minutes: 2); // design-lint: ok (حدّ انحراف ساعة، مش حركة)

  /// مصدر ساعة النظام. للاختبارات بس: بنقدر نعمل قفزة من غير ما نلمس
  /// ساعة الجهاز الحقيقية.
  @visibleForTesting
  static DateTime Function() wallSource = DateTime.now;

  static final Stopwatch _mono = Stopwatch()..start();
  static DateTime _anchorWall = DateTime.now();
  static Duration _anchorMono = _mono.elapsed;

  /// الوقت الموثوق دلوقتي: مرجع + الزمن اللي عدّى على العدّاد.
  static DateTime now() {
    final wall = wallSource();
    final expected = _anchorWall.add(_mono.elapsed - _anchorMono);
    final drift = wall.difference(expected);
    final jump = drift.isNegative ? -drift : drift;
    if (jump > jumpTolerance) {
      // ساعة النظام اتحركت: منسحبهاش معانا، بس نرجّع القيمة القديمة +
      // الزمن الحقيقي اللي عدّى.
      return expected;
    }
    // متسقة: بنعيد المرجع (تصحيح تدريجي بطيء، مش قفزة).
    _anchorWall = wall;
    _anchorMono = _mono.elapsed;
    return wall;
  }

  /// هل ساعة الجهاز اتغيرت بشكل كبير من آخر مرة سألنا؟
  static bool jumped() {
    final wall = wallSource();
    final expected = _anchorWall.add(_mono.elapsed - _anchorMono);
    final drift = wall.difference(expected);
    return (drift.isNegative ? -drift : drift) > jumpTolerance;
  }

  /// للاختبارات: نبدأ من جديد.
  static void resetForTest() {
    _mono
      ..reset()
      ..start();
    _anchorWall = wallSource();
    _anchorMono = Duration.zero;
  }
}

/// ساعة قابلة للحقن: مصدر الوقت لأي مهلة أو انتهاء صلاحية.
///
/// ليه: `tester.pump` بيحرّك ساعة الاختبار الوهمية بس، فأي قرار مبني على
/// `DateTime.now()` حقيقي مستحيل يتغطى في تست — يعني «اللينك مات» أو
/// «الرنين خلص» أو «أجّل المحاولة» بيوصلوا للمستخدم من غير أي اختبار.
/// الخدمات بتاخد [Clock] في الباني (نفس فكرة `elapsedWatch` في
/// voice_record_controller)، والاختبار بيدّي ساعة بتتحرك بأمره.
abstract class Clock {
  const Clock();

  /// الوقت الحالي.
  DateTime now();

  // عدّاد زمني (`stopwatch()`) ما اتضافش هنا: مفيش موقع في التطبيق بيقيس
  // مدة عبر الـClock، وعدّاد مش متستارت = `elapsed` صفر للأبد. لما يبقى
  // فيه موقع كده، بيرجع للواجهة بـ`Stopwatch()..start()` زي `WallClock`.
}

/// الساعة الحقيقية: نفس `DateTime.now()` اللي كان في الكود قبل الحقن.
class SystemClock extends Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// قفل زمني: بيسمح بعملية واحدة كل [window] على الأقل.
///
/// بيقيس بـ[clock] مش `DateTime.now()`، فالاختبار بيفتح القفل بخطوة واحدة
/// بدل ما يستنى المدة الحقيقية.
class Cooldown {
  Cooldown({required this.clock, required this.window});

  final Clock clock;
  final Duration window;

  DateTime? _last;

  /// true لو العملية اتطلبت قبل ما [window] تعدّي على اللي قبلها.
  bool tooSoon() {
    final now = clock.now();
    final last = _last;
    if (last != null && now.difference(last) < window) return true;
    _last = now;
    return false;
  }
}
