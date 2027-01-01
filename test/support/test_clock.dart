// ساعة الاختبار: بتتحرك بأمر التست بدل الوقت الحقيقي.
//
// كل موقع في التطبيق بياخد `Clock` (شوف lib/data/wall_clock.dart)، والتست
// بيدّي النسخة دي ويمشيها بمدة قصيرة — بدل ما يستنى ١٥ دقيقة لينك، أو ٤٥
// ثانية رنين، أو ساعة إعادة محاولة.
//
//   final clock = TestClock();
//   final url = MediaUrl.signed(..., clock: clock, lifetime: 20ms);
//   clock.advance(const Duration(milliseconds: 25));
//   expect(url.expired, isTrue);
import 'package:messenger/data/wall_clock.dart';

class TestClock extends Clock {
  /// [start] افتراضيًا لحظة حقيقية: الكود اللي لسه بيقارن بـ`DateTime.now()`
  /// (زي `Outbox.isDue`) يفضل متسق مع ساعة التست.
  TestClock([DateTime? start]) : _now = start ?? DateTime.now();

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration by) => _now = _now.add(by);
}
