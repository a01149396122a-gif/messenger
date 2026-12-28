import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';


void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('معاينة حجم الخط بتتغير مع الاختيار', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const ChatFontSizeScreen(),
    ));
    await tester.pumpAndSettle();
    // المعاينة بقت محادثة مصغّرة جوّه زرار «معاينة»: سطر الرسالة الواردة
    // هو اللي بيورّي حجم الخط المختار.
    Text preview() => tester.widget<Text>(find.text('إزيك، أخبار الشغل إيه؟'));
    final before = preview().style?.fontSize;
    // المعاينة وحجم الخط بقوا في صفحة «حجم الخط» (زي واتساب).
    final option = find
        .text(AppSettings.textScaleLabel(AppSettings.textScaleOptions.last));
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
    final after = preview().style?.fontSize;
    expect(after, isNot(before));
  });
}
