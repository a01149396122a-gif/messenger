import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/utils/wa_time_format.dart';

/// اختبارات تنسيق الوقت/التاريخ — نسخة المواصفة (test/utils/wa_time_format_test)
/// من غير `initializeDateFormatting`: أسماء الشهور والأيام جوه الملف.
void main() {
  final now = DateTime(2026, 12, 20, 22, 4); // الأحد 20 ديسمبر 2026 — 10:04 م

  const arWa = WaTimeFormatConfig(
    language: WaLanguage.ar,
    arabicStyle: WaArabicStyle.whatsappStandard,
    useBidiIsolates: false,
  );
  const arWa24 = WaTimeFormatConfig(
    language: WaLanguage.ar,
    use24Hour: true,
    useBidiIsolates: false,
  );
  const arWaBiDi = WaTimeFormatConfig(
    language: WaLanguage.ar,
    useBidiIsolates: true,
  );
  const arEastern = WaTimeFormatConfig(
    language: WaLanguage.ar,
    numeralStyle: NumeralStyle.eastern,
    useBidiIsolates: false,
  );
  const arEg = WaTimeFormatConfig(
    language: WaLanguage.ar,
    arabicStyle: WaArabicStyle.egyptian,
    useBidiIsolates: false,
  );
  const enDmy = WaTimeFormatConfig(
    language: WaLanguage.en,
    dateOrder: DateOrder.dmy,
  );
  const enMdy = WaTimeFormatConfig(
    language: WaLanguage.en,
    dateOrder: DateOrder.mdy,
  );
  const en24 = WaTimeFormatConfig(
    language: WaLanguage.en,
    use24Hour: true,
  );

  group('1a. formatMessageTime', () {
    test('منتصف الليل والظهر والصبح والمسا في 12/24', () {
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 0, 0), arWa), '12:00 ص');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 0, 0), arWa24), '00:00');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 0, 0), enDmy), '12:00 AM');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 0, 0), en24), '00:00');

      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 9, 5), arWa), '9:05 ص');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 9, 5), arWa24), '09:05');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 9, 5), arEastern), '٩:٠٥ ص');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 9, 5), enDmy), '9:05 AM');

      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 12, 0), arWa), '12:00 م');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 12, 0), enDmy), '12:00 PM');

      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 21, 5), arWa), '9:05 م');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 21, 5), arWa24), '21:05');
      expect(WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 21, 5), enDmy), '9:05 PM');
    });

    test('العربي بيلف الأرقام بـ LRI/PDI', () {
      expect(
        WaTimeFormat.formatMessageTime(DateTime(2026, 12, 20, 21, 5), arWaBiDi),
        '\u20669:05\u2069 م',
      );
      expect(
        WaTimeFormat.formatMessageTime(
          DateTime(2026, 12, 20, 21, 5),
          arWaBiDi.copyWith(use24Hour: true),
        ),
        '\u206621:05\u2069',
      );
    });

    test('UTC بيتعرض بتوقيت الجهاز', () {
      final utc = DateTime.utc(2026, 12, 20, 18, 5);
      final local = utc.toLocal();
      expect(
        WaTimeFormat.formatMessageTime(utc, arWa24),
        WaTimeFormat.formatMessageTime(local, arWa24),
      );
    });
  });

  group('1b. formatChatDaySeparator', () {
    test('الحدود باليوم التقويمي', () {
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 20, 0, 1), now, arWa), 'اليوم');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 20, 0, 1), now, arEg), 'النهاردة');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 20, 0, 1), now, enDmy), 'Today');

      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 19, 23, 59), now, arWa), 'أمس');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 19, 23, 59), now, arEg), 'امبارح');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 19, 23, 59), now, enDmy), 'Yesterday');

      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 18, 14, 0), now, arWa), 'الجمعة');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 18, 14, 0), now, enDmy), 'Friday');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 14, 9, 0), now, enDmy), 'Monday');

      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 13, 23, 59), now, arWa), '13 ديسمبر 2026');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 13, 23, 59), now, enDmy), '13 December 2026');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 13, 23, 59), now, enMdy), 'December 13, 2026');

      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2025, 11, 5, 10, 0), now, arWa), '5 نوفمبر 2025');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2025, 11, 5, 10, 0), now, enMdy), 'November 5, 2025');
      expect(WaTimeFormat.formatChatDaySeparator(DateTime(2026, 12, 25, 10, 0), now, arWa), '25 ديسمبر 2026');
    });
  });

  group('2. formatChatListTime', () {
    test('وقت / أمس / اسم اليوم / تاريخ مختصر', () {
      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 20, 21, 5), now, arWa), '9:05 م');
      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 20, 21, 5), now, arWa24), '21:05');
      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 20, 21, 5), now, enDmy), '9:05 PM');

      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 19, 8, 0), now, arWa), 'أمس');
      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 19, 8, 0), now, arEg), 'امبارح');
      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 19, 8, 0), now, enDmy), 'Yesterday');

      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 16, 15, 30), now, arWa), 'الأربعاء');
      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 16, 15, 30), now, enDmy), 'Wednesday');

      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 13, 15, 30), now, arWa), '13/12/2026');
      expect(
        WaTimeFormat.formatChatListTime(DateTime(2026, 12, 13, 15, 30), now, arWaBiDi),
        '\u206613/12/2026\u2069',
      );
      expect(WaTimeFormat.formatChatListTime(DateTime(2026, 12, 13, 15, 30), now, enMdy), '12/13/2026');

      expect(WaTimeFormat.formatChatListTime(DateTime(2025, 1, 5, 11, 0), now, arWa), '05/01/2025');
      expect(WaTimeFormat.formatChatListTime(DateTime(2025, 1, 5, 11, 0), now, enMdy), '01/05/2025');
    });
  });

  group('3. formatPresence', () {
    test('ترتيب الحالات وإخفاء آخر ظهور', () {
      expect(
        WaTimeFormat.resolvePresenceState(isRecording: true, isTyping: true, isOnline: true),
        WaPresenceState.recording,
      );
      expect(
        WaTimeFormat.formatPresence(state: WaPresenceState.recording, now: now, config: arWa),
        'يسجل صوتاً...',
      );
      expect(
        WaTimeFormat.formatPresence(state: WaPresenceState.recording, now: now, config: arEg),
        'بيسجل صوت...',
      );
      expect(
        WaTimeFormat.formatPresence(state: WaPresenceState.recording, now: now, config: enDmy),
        'recording audio...',
      );
      expect(
        WaTimeFormat.formatPresence(state: WaPresenceState.typing, now: now, config: arWa),
        'يكتب...',
      );
      expect(
        WaTimeFormat.formatPresence(state: WaPresenceState.typing, now: now, config: enDmy),
        'typing...',
      );
      expect(
        WaTimeFormat.formatPresence(
          state: WaPresenceState.online,
          now: now,
          isLastSeenHidden: true,
          config: enDmy,
        ),
        'online',
      );
      expect(
        WaTimeFormat.formatPresence(
          state: WaPresenceState.offline,
          lastSeen: DateTime(2026, 12, 20, 22, 3),
          now: now,
          isLastSeenHidden: true,
          config: arWa,
        ),
        isNull,
      );
    });

    test('آخر ظهور: اليوم / أمس / تاريخ / اسم اليوم اختياري', () {
      expect(
        WaTimeFormat.formatPresence(
          state: WaPresenceState.offline,
          lastSeen: DateTime(2026, 12, 20, 22, 3),
          now: now,
          config: arWa,
        ),
        'آخر ظهور اليوم الساعة 10:03 م',
      );
      expect(
        WaTimeFormat.formatPresence(
          state: WaPresenceState.offline,
          lastSeen: DateTime(2026, 12, 20, 22, 3),
          now: now,
          config: enDmy,
        ),
        'last seen today at 10:03 PM',
      );
      expect(
        WaTimeFormat.formatPresence(
          state: WaPresenceState.offline,
          lastSeen: DateTime(2026, 12, 19, 23, 20),
          now: now,
          config: arWa,
        ),
        'آخر ظهور أمس الساعة 11:20 م',
      );
      expect(
        WaTimeFormat.formatPresence(
          state: WaPresenceState.offline,
          lastSeen: DateTime(2026, 12, 13, 17, 30),
          now: now,
          config: arWa,
        ),
        'آخر ظهور 13/12/2026 الساعة 5:30 م',
      );
      expect(
        WaTimeFormat.formatPresence(
          state: WaPresenceState.offline,
          lastSeen: DateTime(2026, 12, 18, 17, 30),
          now: now,
          config: enDmy.copyWith(useWeekdayForLastSeen: true),
        ),
        'last seen Friday at 5:30 PM',
      );
    });
  });

  group('4. وقت ومدة المكالمة', () {
    test('وقت المكالمة في السجل', () {
      expect(WaTimeFormat.formatCallLogTime(DateTime(2026, 12, 20, 22, 4), now, arWa), 'اليوم، 10:04 م');
      expect(WaTimeFormat.formatCallLogTime(DateTime(2026, 12, 20, 22, 4), now, arEg), 'النهاردة، 10:04 م');
      expect(WaTimeFormat.formatCallLogTime(DateTime(2026, 12, 20, 22, 4), now, enDmy), 'Today, 10:04 PM');
      expect(WaTimeFormat.formatCallLogTime(DateTime(2026, 12, 19, 20, 15), now, arWa), 'أمس، 8:15 م');
      expect(WaTimeFormat.formatCallLogTime(DateTime(2026, 12, 18, 17, 30), now, arWa), '18 ديسمبر، 5:30 م');
      expect(WaTimeFormat.formatCallLogTime(DateTime(2026, 12, 18, 17, 30), now, enMdy), 'December 18, 5:30 PM');
      expect(WaTimeFormat.formatCallLogTime(DateTime(2025, 11, 5, 9, 10), now, arWa), '5 نوفمبر 2025، 9:10 ص');
      expect(WaTimeFormat.formatCallLogTime(DateTime(2025, 11, 5, 9, 10), now, enDmy), '5 November 2025, 9:10 AM');
    });

    test('مدة المكالمة بعداد وبالنص', () {
      expect(WaTimeFormat.formatCallDuration(const Duration(seconds: 45), arWa), '0:45');
      expect(WaTimeFormat.formatCallDuration(const Duration(seconds: 45), arWaBiDi), '\u20660:45\u2069');
      expect(WaTimeFormat.formatCallDuration(const Duration(seconds: 45), arEastern), '٠:٤٥');
      expect(WaTimeFormat.formatCallDuration(const Duration(minutes: 5, seconds: 9), enDmy), '5:09');
      expect(WaTimeFormat.formatCallDuration(const Duration(hours: 1, minutes: 5, seconds: 9), enDmy), '1:05:09');
      expect(
        WaTimeFormat.formatCallDuration(const Duration(seconds: 10), arWa, outcome: WaCallOutcome.missed),
        isNull,
      );

      expect(WaTimeFormat.formatCallDurationText(const Duration(seconds: 45), arWa), '45 ثانية');
      expect(WaTimeFormat.formatCallDurationText(const Duration(minutes: 2), arWa), 'دقيقتان');
      expect(WaTimeFormat.formatCallDurationText(const Duration(minutes: 5, seconds: 9), arWa), '5 دقائق و9 ثوانٍ');
      expect(WaTimeFormat.formatCallDurationText(const Duration(seconds: 45), enDmy), '45 sec');
    });
  });

  group('5. formatStatusTime', () {
    test('وقت حقيقي بالساعة في 12 و24 — مفيش نسبي', () {
      // 12 ساعة: نفس اليوم، أمس، وتاريخ أقدم.
      expect(WaTimeFormat.formatStatusTime(now.subtract(const Duration(seconds: 30)), now, arWa), 'اليوم، 10:03 م');
      expect(WaTimeFormat.formatStatusTime(now.subtract(const Duration(minutes: 5)), now, arWa), 'اليوم، 9:59 م');
      expect(WaTimeFormat.formatStatusTime(now.subtract(const Duration(hours: 3)), now, arWa), 'اليوم، 7:04 م');
      expect(WaTimeFormat.formatStatusTime(DateTime(2026, 12, 19, 23, 0), now, arWa), 'أمس، 11:00 م');
      expect(WaTimeFormat.formatStatusTime(DateTime(2026, 12, 13, 17, 30), now, arWa), '13 ديسمبر، 5:30 م');
      expect(WaTimeFormat.formatStatusTime(now.subtract(const Duration(seconds: 30)), now, enDmy), 'Today, 10:03 PM');

      // 24 ساعة.
      expect(WaTimeFormat.formatStatusTime(now.subtract(const Duration(seconds: 30)), now, arWa24), 'اليوم، 22:03');
      expect(WaTimeFormat.formatStatusTime(DateTime(2026, 12, 19, 23, 0), now, arWa24), 'أمس، 23:00');

      // مفيش أي نص نسبي في المخرَج.
      final label = WaTimeFormat.formatStatusTime(now.subtract(const Duration(minutes: 5)), now, arWa);
      expect(label.contains('قبل'), isFalse);
      expect(label.contains('منذ'), isFalse);
    });
  });

  group('6 و7. المساعدات وتوحيد الأرقام', () {
    test('12/24 والإنجليزي بأرقام غربية', () {
      expect(WaTimeFormat.resolveUse24Hour(TimeFormatMode.system, true), isTrue);
      expect(WaTimeFormat.resolveUse24Hour(TimeFormatMode.h12, true), isFalse);
      expect(WaTimeFormat.resolveUse24Hour(TimeFormatMode.h24, false), isTrue);

      expect(WaTimeFormat.formatDigits('5 رسائل', arEastern), '٥ رسائل');
      expect(WaTimeFormat.formatDigits('٥ رسائل', arWa), '5 رسائل');
      expect(
        WaTimeFormat.formatDigits(
          '١٢',
          enDmy.copyWith(numeralStyle: NumeralStyle.eastern),
        ),
        '12',
      );
    });
  });
}
