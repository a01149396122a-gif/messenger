import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_time.dart';
import 'package:messenger/data/time_format_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الجسر: إعداد 12/24 + لغة الجهاز + التوقيت المحلي.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TimeFormatService.instance.format.value = ClockFormat.h12;
    AppTime.debugLocale = const Locale('ar', 'EG');
  });

  tearDown(() {
    AppTime.debugLocale = null;
    TimeFormatService.instance.format.value = ClockFormat.h12;
  });

  test('12 ساعة افتراضيًا', () {
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u20669:05\u2069 م');
    expect(AppTime.clock(DateTime(2026, 12, 20, 9, 5)), '\u20669:05\u2069 ص');
  });

  test('24 ساعة لما الإعداد يتغير', () {
    TimeFormatService.instance.format.value = ClockFormat.h24;
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u206621:05\u2069');
    expect(AppTime.clock(DateTime(2026, 12, 20, 9, 5)), '\u206609:05\u2069');
  });

  test('لغة الجهاز: إنجليزي = AM/PM وترتيب الشهر قبل اليوم', () {
    AppTime.debugLocale = const Locale('en', 'US');
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '9:05 PM');
    expect(AppTime.fullDate(DateTime(2026, 12, 13)), '12/13/2026');
  });

  test('عربي = ص/م وتاريخ يوم/شهر/سنة', () {
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u20669:05\u2069 م');
    expect(AppTime.fullDate(DateTime(2026, 12, 13)), '\u206613/12/2026\u2069');
  });

  test('فواصل الأيام وقايمة المحادثات', () {
    final now = DateTime(2026, 12, 20, 22, 4);
    expect(AppTime.daySeparator(DateTime(2026, 12, 20, 0, 1), now: now), 'اليوم');
    expect(AppTime.daySeparator(DateTime(2026, 12, 19, 23, 59), now: now), 'أمس');
    expect(AppTime.daySeparator(DateTime(2026, 12, 18, 14, 0), now: now), 'الجمعة');
    expect(AppTime.daySeparator(DateTime(2026, 12, 13, 14, 0), now: now), '13 ديسمبر 2026');

    expect(AppTime.listStamp(DateTime(2026, 12, 20, 21, 5), now: now), '\u20669:05\u2069 م');
    expect(AppTime.listStamp(DateTime(2026, 12, 19, 8, 0), now: now), 'أمس');
    expect(AppTime.listStamp(DateTime(2026, 12, 16, 15, 30), now: now), 'الأربعاء');
    expect(AppTime.listStamp(DateTime(2026, 12, 13, 15, 30), now: now), '\u206613/12/2026\u2069');
    expect(AppTime.listStamp(null), '');
  });

  test('المدد: ميديا ومكالمة', () {
    expect(AppTime.mediaDuration(12), '\u20660:12\u2069');
    expect(AppTime.mediaDurationOf(const Duration(seconds: 3723)), '\u20661:02:03\u2069');
    expect(AppTime.callDuration(const Duration(minutes: 5, seconds: 9)), '\u20665:09\u2069');
    expect(AppTime.callDuration(const Duration(seconds: 45)), '\u20660:45\u2069');
  });

  test('الأرقام المعروضة غربية', () {
    expect(AppTime.digits('٥'), '5');
    expect(AppTime.digits('12'), '12');
  });

  test('إعداد 12/24 بيتحفظ ويتقرأ', () async {
    expect(TimeFormatService.parse(null), ClockFormat.h12);
    expect(TimeFormatService.parse('h24'), ClockFormat.h24);
    expect(TimeFormatService.parse('حاجة تانية'), ClockFormat.h12);
    await TimeFormatService.instance.set(ClockFormat.h24);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('clock_format'), 'h24');
    expect(TimeFormatService.label(ClockFormat.h24), '24 ساعة');
    expect(TimeFormatService.example(ClockFormat.h12), '9:05 م');
  });
}
