// اسم واحد لزرار الرجوع: «رجوع» مش «رجوع رجوع».
//
// العيب اللي كان: `Semantics(label: 'رجوع')` ملفوف حوالين
// `IconButton(tooltip: 'رجوع')` — الاتنين بيعملوا عقدة وصول، فقارئ الشاشة
// بيقرا الاسم مرتين.
//
// ملاحظة: ده فحص على المصدر مش على شجرة الوصول وقت التشغيل — التحقق
// النهائي هو إعادة جولة الوصول في المتصفح.
//
// بيتشغل بـ: flutter test test/a11y_back_label_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('مفيش Semantics(label: رجوع) حوالين IconButton(tooltip: رجوع)', () {
    final source =
        File('lib/features/chat/media_viewer.dart').readAsStringSync();
    // الاسم من الـtooltip بس.
    expect(source.contains("tooltip: 'رجوع'"), isTrue);
    expect(source.contains("label: 'رجوع'"), isFalse,
        reason: 'الاسم متكرر: label فوق tooltip = «رجوع رجوع»');
  });

  test('زرار الخيارات في الهيدر بيستخدم مسار واحد للاسم', () {
    final source =
        File('lib/design/widgets/app_header.dart').readAsStringSync();
    // _HeaderButton: Semantics(label:) + Tooltip(excludeFromSemantics: true)
    expect(source.contains('excludeFromSemantics: true'), isTrue);
  });
}
