import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_formatting.dart';

void main() {
  group('sameDay', () {
    test('نفس اليوم في التوقيت المحلي', () {
      expect(sameDay(DateTime(2026, 12, 30, 0, 1), DateTime(2026, 12, 30, 23, 59)), isTrue);
    });
    test('يومين مختلفين', () {
      expect(sameDay(DateTime(2026, 12, 30, 23, 59), DateTime(2026, 12, 31, 0, 1)), isFalse);
    });
    test('نفس اليوم/الشهر في سنة مختلفة', () {
      expect(sameDay(DateTime(2025, 12, 30), DateTime(2026, 12, 30)), isFalse);
    });
  });

  group('countLabel', () {
    String label(int n) => countLabel(n,
        one: 'يوم واحد', two: 'يومين', few: 'أيام', many: 'يوم');
    test('١ و٢ صيغة خاصة', () {
      expect(label(1), 'يوم واحد');
      expect(label(2), 'يومين');
    });
    test('٣–١٠ جمع قلة بأرقام عربية', () {
      expect(label(3), '٣ أيام');
      expect(label(10), '١٠ أيام');
    });
    test('١١+ تمييز مفرد', () {
      expect(label(11), '١١ يوم');
      expect(label(100), '١٠٠ يوم');
    });
  });
}
