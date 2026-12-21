import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/numerals.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);

  test('وقت صف المحادثة: النهاردة ساعة، إمبارح أمس، وأقدم يوم/شهر', () {
    expect(Ar.listTime(DateTime(2026, 12, 21, 10, 24), now: now), '١٠:٢٤');
    expect(Ar.listTime(DateTime(2026, 12, 20, 21, 31), now: now), 'أمس');
    expect(Ar.listTime(DateTime(2026, 12, 15, 9), now: now), '١٥/١٢');
  });

  test('الأرقام عربية-هندية في كل حالات الوقت', () {
    expect(Ar.clock(DateTime(2026, 12, 21, 7, 5)), '٠٧:٠٥');
    expect(Ar.dayMonth(DateTime(2026, 12, 2)), '٢/١٢');
    expect(Ar.date(DateTime(2026, 12, 2)), '٢/١٢/٢٠٢٦');
    expect(Ar.number(152), '١٥٢');
    expect(Ar.duration(const Duration(seconds: 65)), '٠١:٠٥');
    expect(Ar.digits('0.3.132+152'), '٠.٣.١٣٢+١٥٢');
  });
}
