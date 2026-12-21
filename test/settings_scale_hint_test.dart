import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

/// تكبير الخط فوق 1.6 بيقص الكلمة الإرشادية جوّه الحقل، فبتتشال بدل ما
/// تتقطع. الاختبار ده بيقفل السلوك على المكوّن المشترك اللي كل حقول
/// الإعدادات والدخول بتمر منه.
Widget _wrap(Widget child, {required double scale}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
    ),
    home: Scaffold(body: child),
  );
}

String? _hintOf(WidgetTester tester) {
  final field = tester.widget<TextField>(find.byType(TextField));
  return field.decoration?.hintText;
}

void main() {
  testWidgets('تحت 1.6 الكلمة الإرشادية ظاهرة زي ما هي', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const ArabicCountedField(maxLength: 40, hintText: 'اكتب حاجة عنك'),
        scale: 1,
      ),
    );
    expect(_hintOf(tester), 'اكتب حاجة عنك');
  });

  testWidgets('فوق 1.6 الكلمة الإرشادية بتتشال بدل ما تتقص', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const ArabicCountedField(maxLength: 40, hintText: 'اكتب حاجة عنك'),
        scale: 2,
      ),
    );
    expect(_hintOf(tester), isNull);
  });

  test('الدالة بتقرا نفس حد التخطيط المضغوط', () {
    expect(Layout.textScaleCompactThreshold, 1.6);
  });

  test('عمود الإعدادات على الويب بياخد سقف Layout.maxWidthList', () {
    expect(DesktopSettingsBody.maxWidth, Layout.maxWidthList);
  });
}
