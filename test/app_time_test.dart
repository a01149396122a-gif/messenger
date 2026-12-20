import 'dart:ui' show Locale;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_time.dart';
import 'package:messenger/data/time_format_service.dart';
import 'package:messenger/utils/wa_time_format.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الجسر: إعداد 12/24 + لغة الجهاز + التوقيت المحلي.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TimeFormatService.instance.format.value = ClockFormat.system;
    AppTime.systemUses24 = false;
    AppTime.debugLocale = const Locale('ar', 'EG');
  });

  tearDown(() {
    AppTime.debugLocale = null;
    AppTime.systemUses24 = false;
    TimeFormatService.instance.format.value = ClockFormat.system;
  });

  test('الافتراضي «حسب الجهاز» — جهاز 12 ساعة', () {
    expect(TimeFormatService.instance.format.value, ClockFormat.system);
    expect(AppTime.use24, isFalse);
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u20669:05\u2069 م');
    expect(AppTime.clock(DateTime(2026, 12, 20, 9, 5)), '\u20669:05\u2069 ص');
  });

  test('«حسب الجهاز» بيتبع إعداد الموبايل', () {
    AppTime.systemUses24 = true;
    expect(AppTime.use24, isTrue);
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u206621:05\u2069');
    AppTime.systemUses24 = false;
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u20669:05\u2069 م');
  });

  test('التثبيت اليدوي بيكسب إعداد الجهاز', () {
    AppTime.systemUses24 = true;
    TimeFormatService.instance.format.value = ClockFormat.h12;
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u20669:05\u2069 م');
    TimeFormatService.instance.format.value = ClockFormat.h24;
    AppTime.systemUses24 = false;
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u206621:05\u2069');
  });

  testWidgets('إعداد الجهاز بيتقرا من MediaQuery', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(alwaysUse24HourFormat: true),
        child: Builder(
          builder: (context) {
            AppTime.syncFromContext(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(AppTime.systemUses24, isTrue);
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u206621:05\u2069');

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(alwaysUse24HourFormat: false),
        child: Builder(
          builder: (context) {
            AppTime.syncFromContext(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(AppTime.systemUses24, isFalse);
  });

  test('24 ساعة لما الإعداد يتغير', () {
    TimeFormatService.instance.format.value = ClockFormat.h24;
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u206621:05\u2069');
    expect(AppTime.clock(DateTime(2026, 12, 20, 9, 5)), '\u206609:05\u2069');
  });

  test('التطبيق عربي دايمًا: ص/م مهما كانت لغة الجهاز', () {
    AppTime.debugLocale = const Locale('en', 'US');
    expect(AppTime.clock(DateTime(2026, 12, 20, 21, 5)), '\u20669:05\u2069 م');
    expect(AppTime.fullDate(DateTime(2026, 12, 13)), '\u206613/12/2026\u2069');
  });

  test('WaTimeFormat نفسه بيدعم الإنجليزي لو التطبيق اتعرب بعدين', () {
    const en = WaTimeFormatConfig(language: WaLanguage.en);
    expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 21, 5), en), '9:05 PM');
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
    expect(AppTime.mediaDuration(12), '0:12');
    expect(AppTime.mediaDurationOf(const Duration(seconds: 3723)), '1:02:03');
    expect(AppTime.callDuration(const Duration(minutes: 5, seconds: 9)), '5:09');
    expect(AppTime.callDuration(const Duration(seconds: 45)), '0:45');
  });

  test('الأرقام المعروضة غربية', () {
    expect(AppTime.digits('٥'), '5');
    expect(AppTime.digits('12'), '12');
  });

  test('إعداد 12/24 بيتحفظ ويتقرأ', () async {
    expect(TimeFormatService.parse(null), ClockFormat.system);
    expect(TimeFormatService.parse('system'), ClockFormat.system);
    expect(TimeFormatService.parse('h12'), ClockFormat.h12);
    expect(TimeFormatService.parse('h24'), ClockFormat.h24);
    expect(TimeFormatService.parse('حاجة تانية'), ClockFormat.system);
    expect(TimeFormatService.label(ClockFormat.system), 'حسب الجهاز');
    expect(TimeFormatService.example(ClockFormat.system, systemUses24: true), '21:05');
    await TimeFormatService.instance.set(ClockFormat.h24);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('clock_format'), 'h24');
    expect(TimeFormatService.label(ClockFormat.h24), '24 ساعة');
    expect(TimeFormatService.example(ClockFormat.h12), '9:05 م');
  });
}
