// وقت فلترة الحالات: ساعة الجهاز، بس متقفلة عند آخر لحظة ممكن السيرفر
// يشوفها «دلوقتي».
//
// العيب اللي الاختبار ده بيحرسه: القفل كان عند **لحظة إنشاء أحدث صف**،
// فحالة عمرها ٣٠ ساعة (خلصت من ٦ ساعات) كانت بتتقارن بوقت إنشائها وتطلع
// «لسه شغالة» — والشريط بيعرض حالة منتهية.
//
// بيتشغل بـ: flutter test test/status_clock_anchor_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';

StatusItem _status({
  required String id,
  required DateTime createdAt,
  required DateTime expiresAt,
  String userId = 'b',
}) =>
    StatusItem(
      id: id,
      userId: userId,
      kind: 'text',
      text: 'حالة',
      createdAt: createdAt,
      expiresAt: expiresAt,
    );

void main() {
  final DateTime now = DateTime(2026, 12, 27, 16);

  test('ساعة الجهاز مظبوطة: حالة خلصت بتتعامل كمنتهية', () {
    final item = _status(
      id: 'x1',
      createdAt: now.subtract(const Duration(hours: 30)),
      expiresAt: now.subtract(const Duration(hours: 6)),
    );
    final effective = serverAnchoredNow(<StatusItem>[item], now);
    expect(item.isExpiredAt(effective), isTrue,
        reason: 'حالة خلصت من ٦ ساعات مينفعش تفضل في الشريط');
  });

  test('ساعة الجهاز مظبوطة: حالة سارية بتفضل سارية', () {
    final item = _status(
      id: 'x2',
      createdAt: now.subtract(const Duration(hours: 1)),
      expiresAt: now.add(const Duration(hours: 23)),
    );
    final effective = serverAnchoredNow(<StatusItem>[item], now);
    expect(item.isExpiredAt(effective), isFalse);
    expect(effective, now, reason: 'مفيش انحراف ساعة، مفيش قفل');
  });

  test('ساعة الجهاز مقدّمة ٣ أيام: الحالة السارية بتفضل ظاهرة', () {
    final item = _status(
      id: 'x3',
      createdAt: now.subtract(const Duration(hours: 1)),
      expiresAt: now.add(const Duration(hours: 23)),
    );
    final deviceNow = now.add(const Duration(days: 3));
    final effective = serverAnchoredNow(<StatusItem>[item], deviceNow);
    expect(item.isExpiredAt(effective), isFalse,
        reason: 'جهاز ساعته مقدّمة مينفعش يرمي حالات سارية');
  });

  // ملاحظة مقصودة: تحت جهاز ساعته مقدّمة ٣ أيام، الحالة القديمة (٣٠ ساعة)
  // بترجع تبان شغالة — لأن في الحالة دي مفيش طريقة نعرف بيها إنها خلصت،
  // والأهم إن الحالات السارية ما تختفيش. الاختبار فوق بيثبت إن ده **مش**
  // بيحصل في الاستخدام العادي.
}
