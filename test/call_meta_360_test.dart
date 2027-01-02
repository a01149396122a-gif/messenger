// سجل المكالمات على ٣٦٠dp (عرض تليفون عبدالله): الوقت كان بيضيع.
//
// الحالة اللي اتشافت: بخط كبير «مرفوضة ٣١/١٢، …» (الوقت اختفى ورا «…»)،
// وبخط عادي النسخة المختصرة شالت الساعة نفسها وخلّت التاريخ بس. الاختبارات
// دي بتثبت قرار الشكل (سطر واحد ولا سطرين) وبإن الوقت الكامل بيفضل في
// النص في الحالتين.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';

void main() {
  // العرض المتاح لسطر النوع/الوقت جوه الصف بعد الأفاتار والأيقونات والمدة
  // وأزرار النجمة والاتصال: ~٨٨dp على ٣٦٠ و~١١٨dp على ٣٩٠ (نفس الأرقام
  // اللي كانت في الكود قبل التعديل).
  const double metaAt360 = 88;
  const double metaAt390 = 118;

  test('٣٦٠dp: سطرين (النوع فوق والوقت تحته)', () {
    expect(callMetaNeedsTwoLines(metaAt360, 1), isTrue);
    expect(callMetaNeedsTwoLines(metaAt360, 1.3), isTrue,
        reason: 'الخط الأكبر محتاج مساحة أوسع');
  });

  test('٣٩٠dp بخط عادي: سطر واحد، وبخط كبير: سطرين', () {
    expect(callMetaNeedsTwoLines(metaAt390, 1), isFalse);
    expect(callMetaNeedsTwoLines(metaAt390, 1.3), isTrue);
  });

  test('الوقت الكامل موجود في السطرين، بسطر واحد وبسطرين', () {
    const String when = '٣١/١٢ ٣:٤٢ م';
    final String twoLines =
        callMetaText(label: 'مرفوضة', when: when, twoLines: true);
    final String oneLine =
        callMetaText(label: 'مرفوضة', when: when, twoLines: false);

    expect(twoLines, 'مرفوضة\n$when');
    expect(oneLine, 'مرفوضة · $when');
    // الساعة نفسها — اللي كانت بتضيع في النسخة المختصرة — في الحالتين.
    expect(twoLines.contains('٣:٤٢ م'), isTrue);
    expect(oneLine.contains('٣:٤٢ م'), isTrue);
  });

  test('صف السجل ما بيستخدمش النسخة اللي بتشيل الساعة', () {
    // `callWhenCompact` بتشيل الساعة للأيام القديمة؛ صف السجل بقى بيعرض
    // `callWhenLabel` الكامل دايمًا.
    final String at360 = callMetaText(
      label: 'مرفوضة',
      when: callWhenLabel(DateTime(2026, 12, 31, 15, 42),
          now: DateTime(2027, 1, 2, 16)),
      twoLines: true,
    );
    expect(at360.contains('٣:٤٢ م'), isTrue);
    expect(at360.contains('٣١/١٢'), isTrue);
  });
}
