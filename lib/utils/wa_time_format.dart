/// تنسيق التواريخ والأوقات زي واتساب — **مصدر واحد** لكل وقت في التطبيق.
///
/// الملف ده هو نسخة المواصفة اللي جت من جيمناي (messenger-gemini-time-format)
/// مع فارق واحد: بدل حزمة `intl`، أسماء الشهور وأيام الأسبوع جدولين جوه الملف.
/// السبب: قاعدة المشروع إن مفيش dependency جديد من غير موافقة، والمخرَج
/// واحد بالحرف (نفس أسماء `DateFormat('EEEE'/'MMMM', 'ar')`).
///
/// القواعد اللي الكود بيمشي عليها:
/// - كل وقت بيتعرض بتوقيت الجهاز (`toLocal()`)، والفروق بتتحسب بفرق اليوم
///   التقويمي عبر `DateTime.utc` (آمن مع التوقيت الصيفي).
/// - 12 ساعة افتراضيًا، و24 اختياري ([TimeFormatMode]).
/// - الأرقام غربية (0-9) افتراضيًا: الأرقام العربية بتطلع بمسافة بين الرقمين
///   في خطوط عربية كتير. كل رقم معروض بيعدّي من [formatDigits].
/// - في العربي، المقاطع الرقمية بتتلف بـ LRI/PDI عشان `/` و`:` و`ص/م` ما
///   تنقلبش في سياق RTL.
library;

enum WaLanguage { ar, en }

enum WaArabicStyle {
  /// مطابق لواجهة واتساب العربية (فصحى مبسّطة).
  whatsappStandard,

  /// صياغة مصرية عامية اختيارية.
  egyptian,
}

enum TimeFormatMode { system, h12, h24 }

enum NumeralStyle { western, eastern }

enum NumeralPreference { system, western, eastern }

enum DateOrder { dmy, mdy }

enum WaPresenceState { offline, online, typing, recording }

enum WaCallOutcome { answered, missed, declined, noAnswer }

class WaTimeFormatConfig {
  final WaLanguage language;
  final WaArabicStyle arabicStyle;
  final bool use24Hour;
  final DateOrder dateOrder;
  final NumeralStyle numeralStyle;

  /// بيلف المقاطع الرقمية اللي فيها ':' أو '/' بـ LRI/PDI لو اللغة عربي.
  final bool useBidiIsolates;
  final bool uppercaseEnglishMeridiem;

  /// أندرويد كلاسيك بيقلب لتاريخ رقمي بعد «أمس» في آخر ظهور.
  final bool useWeekdayForLastSeen;

  /// بيسيب السنة في فواصل الشات (13 ديسمبر 2026).
  final bool hideYearForCurrentYearSeparator;

  const WaTimeFormatConfig({
    this.language = WaLanguage.ar,
    this.arabicStyle = WaArabicStyle.whatsappStandard,
    this.use24Hour = false,
    this.dateOrder = DateOrder.dmy,
    this.numeralStyle = NumeralStyle.western,
    this.useBidiIsolates = true,
    this.uppercaseEnglishMeridiem = true,
    this.useWeekdayForLastSeen = false,
    this.hideYearForCurrentYearSeparator = false,
  });

  WaTimeFormatConfig copyWith({
    WaLanguage? language,
    WaArabicStyle? arabicStyle,
    bool? use24Hour,
    DateOrder? dateOrder,
    NumeralStyle? numeralStyle,
    bool? useBidiIsolates,
    bool? uppercaseEnglishMeridiem,
    bool? useWeekdayForLastSeen,
    bool? hideYearForCurrentYearSeparator,
  }) {
    return WaTimeFormatConfig(
      language: language ?? this.language,
      arabicStyle: arabicStyle ?? this.arabicStyle,
      use24Hour: use24Hour ?? this.use24Hour,
      dateOrder: dateOrder ?? this.dateOrder,
      numeralStyle: numeralStyle ?? this.numeralStyle,
      useBidiIsolates: useBidiIsolates ?? this.useBidiIsolates,
      uppercaseEnglishMeridiem:
          uppercaseEnglishMeridiem ?? this.uppercaseEnglishMeridiem,
      useWeekdayForLastSeen:
          useWeekdayForLastSeen ?? this.useWeekdayForLastSeen,
      hideYearForCurrentYearSeparator:
          hideYearForCurrentYearSeparator ??
          this.hideYearForCurrentYearSeparator,
    );
  }
}

class WaTimeFormat {
  WaTimeFormat._();

  /// Unicode Left-to-Right Isolate / Pop Directional Isolate.
  static const String lri = '\u2066';
  static const String pdi = '\u2069';

  /// مسافة غير قابلة للكسر (مفيدة جوه RichText).
  static const String nbsp = '\u00A0';

  static const String _easternDigits = '٠١٢٣٤٥٦٧٨٩';
  static const String _persianDigits = '۰۱۲۳۴۵۶۷۸۹';

  // أيام الأسبوع: الاثنين = 1 في DateTime.weekday.
  static const List<String> _weekdaysAr = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> _weekdaysEn = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _monthsAr = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const List<String> _monthsEn = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static bool resolveUse24Hour(TimeFormatMode mode, bool systemIs24Hour) {
    switch (mode) {
      case TimeFormatMode.system:
        return systemIs24Hour;
      case TimeFormatMode.h12:
        return false;
      case TimeFormatMode.h24:
        return true;
    }
  }

  static NumeralStyle resolveNumeralStyle(
    NumeralPreference preference,
    WaLanguage language,
    bool systemUsesEasternDigits,
  ) {
    if (language == WaLanguage.en) return NumeralStyle.western;
    switch (preference) {
      case NumeralPreference.system:
        return systemUsesEasternDigits
            ? NumeralStyle.eastern
            : NumeralStyle.western;
      case NumeralPreference.western:
        return NumeralStyle.western;
      case NumeralPreference.eastern:
        return NumeralStyle.eastern;
    }
  }

  static WaPresenceState resolvePresenceState({
    required bool isRecording,
    required bool isTyping,
    required bool isOnline,
  }) {
    if (isRecording) return WaPresenceState.recording;
    if (isTyping) return WaPresenceState.typing;
    if (isOnline) return WaPresenceState.online;
    return WaPresenceState.offline;
  }

  /// فرق الأيام التقويمي المحلي — آمن مع التوقيت الصيفي.
  static int calendarDaysDiff(DateTime now, DateTime target) {
    final n = now.toLocal();
    final t = target.toLocal();
    final nowDay = DateTime.utc(n.year, n.month, n.day);
    final targetDay = DateTime.utc(t.year, t.month, t.day);
    return nowDay.difference(targetDay).inDays;
  }

  /// مصدر واحد لشكل الأرقام في التطبيق كله. الإنجليزي غربي دايمًا.
  static String formatDigits(String input, WaTimeFormatConfig config) {
    final useEastern = config.language == WaLanguage.ar &&
        config.numeralStyle == NumeralStyle.eastern;
    final buffer = StringBuffer();

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      final code = ch.codeUnitAt(0);
      if (useEastern) {
        if (code >= 48 && code <= 57) {
          buffer.write(_easternDigits[code - 48]);
        } else {
          final persianIndex = _persianDigits.indexOf(ch);
          buffer.write(
            persianIndex >= 0 ? _easternDigits[persianIndex] : ch,
          );
        }
      } else {
        final easternIndex = _easternDigits.indexOf(ch);
        if (easternIndex >= 0) {
          buffer.write(easternIndex);
        } else {
          final persianIndex = _persianDigits.indexOf(ch);
          buffer.write(persianIndex >= 0 ? persianIndex : ch);
        }
      }
    }

    return buffer.toString();
  }

  /// 1أ. وقت الرسالة جوه الفقاعة («9:05 م»، «21:05»، «9:05 PM»).
  static String formatMessageTime(
    DateTime dateTime,
    WaTimeFormatConfig config,
  ) {
    final local = dateTime.toLocal();
    final mm = local.minute.toString().padLeft(2, '0');

    if (config.use24Hour) {
      final hh = local.hour.toString().padLeft(2, '0');
      return _wrapNumeric('$hh:$mm', config);
    }

    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final core = _wrapNumeric('$hour12:$mm', config);

    if (config.language == WaLanguage.ar) {
      final meridiem = local.hour < 12 ? 'ص' : 'م';
      return '$core $meridiem';
    }

    final meridiem = local.hour < 12
        ? (config.uppercaseEnglishMeridiem ? 'AM' : 'am')
        : (config.uppercaseEnglishMeridiem ? 'PM' : 'pm');
    return '$core $meridiem';
  }

  /// 1ب. شيب فاصل الأيام في الشات.
  static String formatChatDaySeparator(
    DateTime messageTime,
    DateTime now,
    WaTimeFormatConfig config,
  ) {
    final diffDays = calendarDaysDiff(now, messageTime);
    if (diffDays == 0) return _todayLabel(config);
    if (diffDays == 1) return _yesterdayLabel(config);
    if (diffDays >= 2 && diffDays <= 6) {
      return _weekdayName(messageTime, config);
    }

    final msgLocal = messageTime.toLocal();
    final nowLocal = now.toLocal();
    final includeYear =
        !config.hideYearForCurrentYearSeparator ||
        msgLocal.year != nowLocal.year;
    return _formatLongDate(msgLocal, config, includeYear: includeYear);
  }

  /// 2. وقت آخر رسالة في قايمة المحادثات.
  static String formatChatListTime(
    DateTime lastMessageTime,
    DateTime now,
    WaTimeFormatConfig config,
  ) {
    final diffDays = calendarDaysDiff(now, lastMessageTime);
    if (diffDays == 0) return formatMessageTime(lastMessageTime, config);
    if (diffDays == 1) return _yesterdayLabel(config);
    if (diffDays >= 2 && diffDays <= 6) {
      return _weekdayName(lastMessageTime, config);
    }
    return formatShortDate(lastMessageTime, config);
  }

  /// تاريخ رقمي مختصر (dd/MM/yyyy أو MM/dd/yyyy).
  static String formatShortDate(
    DateTime dateTime,
    WaTimeFormatConfig config,
  ) {
    final local = dateTime.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    final y = local.year.toString().padLeft(4, '0');
    final raw = config.dateOrder == DateOrder.mdy ? '$m/$d/$y' : '$d/$m/$y';
    return _wrapNumeric(raw, config);
  }

  /// 3. سطر الحالة / آخر ظهور في شريط الشات. بيرجع null لو مخفي أو مش متاح.
  static String? formatPresence({
    required WaPresenceState state,
    DateTime? lastSeen,
    required DateTime now,
    bool isLastSeenHidden = false,
    required WaTimeFormatConfig config,
  }) {
    final isEg = config.arabicStyle == WaArabicStyle.egyptian;

    switch (state) {
      case WaPresenceState.recording:
        if (config.language == WaLanguage.ar) {
          return isEg ? 'بيسجل صوت...' : 'يسجل صوتاً...';
        }
        return 'recording audio...';
      case WaPresenceState.typing:
        if (config.language == WaLanguage.ar) {
          return isEg ? 'بيكتب...' : 'يكتب...';
        }
        return 'typing...';
      case WaPresenceState.online:
        if (config.language == WaLanguage.ar) {
          return isEg ? 'أونلاين' : 'متصل الآن';
        }
        return 'online';
      case WaPresenceState.offline:
        if (isLastSeenHidden || lastSeen == null) return null;
        final diffDays = calendarDaysDiff(now, lastSeen);
        final time = formatMessageTime(lastSeen, config);

        if (diffDays == 0) {
          return config.language == WaLanguage.ar
              ? 'آخر ظهور ${_todayLabel(config)} الساعة $time'
              : 'last seen today at $time';
        }
        if (diffDays == 1) {
          return config.language == WaLanguage.ar
              ? 'آخر ظهور ${_yesterdayLabel(config)} الساعة $time'
              : 'last seen yesterday at $time';
        }
        if (diffDays >= 2 && diffDays <= 6 && config.useWeekdayForLastSeen) {
          final weekday = _weekdayName(lastSeen, config);
          return config.language == WaLanguage.ar
              ? 'آخر ظهور $weekday الساعة $time'
              : 'last seen $weekday at $time';
        }

        final shortDate = formatShortDate(lastSeen, config);
        return config.language == WaLanguage.ar
            ? 'آخر ظهور $shortDate الساعة $time'
            : 'last seen $shortDate at $time';
    }
  }

  /// 4أ. وقت المكالمة في السجل («اليوم، 10:04 م»، «18 ديسمبر، 5:30 م»).
  static String formatCallLogTime(
    DateTime callTime,
    DateTime now,
    WaTimeFormatConfig config,
  ) {
    final diffDays = calendarDaysDiff(now, callTime);
    final time = formatMessageTime(callTime, config);
    final sep = config.language == WaLanguage.ar ? '، ' : ', ';

    if (diffDays == 0) return '${_todayLabel(config)}$sep$time';
    if (diffDays == 1) return '${_yesterdayLabel(config)}$sep$time';

    final callLocal = callTime.toLocal();
    final nowLocal = now.toLocal();
    final datePart = _formatLongDate(
      callLocal,
      config,
      includeYear: callLocal.year != nowLocal.year,
    );
    return '$datePart$sep$time';
  }

  /// 4ب. مدة المكالمة بعداد («0:45»، «5:09»، «1:05:09»).
  /// null للمكالمات الفائتة/المرفوضة/اللي محدش رد عليها.
  static String? formatCallDuration(
    Duration duration,
    WaTimeFormatConfig config, {
    WaCallOutcome outcome = WaCallOutcome.answered,
  }) {
    if (outcome != WaCallOutcome.answered) return null;
    final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    final raw = hours > 0 ? '$hours:$mm:$ss' : '$minutes:$ss';
    return _wrapNumeric(raw, config);
  }

  /// مدة المكالمة بالنص (شاشة تفاصيل المكالمة).
  static String? formatCallDurationText(
    Duration duration,
    WaTimeFormatConfig config, {
    WaCallOutcome outcome = WaCallOutcome.answered,
  }) {
    if (outcome != WaCallOutcome.answered) return null;
    final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    if (config.language == WaLanguage.ar) {
      final isEg = config.arabicStyle == WaArabicStyle.egyptian;
      final parts = <String>[];
      if (hours > 0) {
        parts.add(_arHours(hours, egyptian: isEg, genitive: false));
        if (minutes > 0) {
          parts.add(_arMinutes(minutes, egyptian: isEg, genitive: false));
        }
      } else if (minutes > 0) {
        parts.add(_arMinutes(minutes, egyptian: isEg, genitive: false));
        if (seconds > 0) {
          parts.add(_arSeconds(seconds, egyptian: isEg, genitive: false));
        }
      } else {
        parts.add(
          seconds == 0
              ? '0 ثانية'
              : _arSeconds(seconds, egyptian: isEg, genitive: false),
        );
      }
      return formatDigits(parts.join(' و'), config);
    }

    final parts = <String>[];
    if (hours > 0) {
      parts.add('$hours hr');
      if (minutes > 0) parts.add('$minutes min');
    } else if (minutes > 0) {
      parts.add('$minutes min');
      if (seconds > 0) parts.add('$seconds sec');
    } else {
      parts.add('$seconds sec');
    }
    return parts.join(' ');
  }

  /// 5. وقت الحالة/الستوري: وقت حقيقي بالساعة دايمًا — مفيش نص نسبي
  /// («قبل 5 دقايق» مرفوض من صاحب المشروع).
  static String formatStatusTime(
    DateTime postedAt,
    DateTime now,
    WaTimeFormatConfig config,
  ) {
    return formatCallLogTime(postedAt, now, config);
  }

  // --- داخلي ---

  static String _todayLabel(WaTimeFormatConfig config) {
    if (config.language == WaLanguage.en) return 'Today';
    return config.arabicStyle == WaArabicStyle.egyptian ? 'النهاردة' : 'اليوم';
  }

  static String _yesterdayLabel(WaTimeFormatConfig config) {
    if (config.language == WaLanguage.en) return 'Yesterday';
    return config.arabicStyle == WaArabicStyle.egyptian ? 'امبارح' : 'أمس';
  }

  static String _weekdayName(DateTime dateTime, WaTimeFormatConfig config) {
    final local = dateTime.toLocal();
    final index = (local.weekday - 1) % 7;
    return config.language == WaLanguage.ar
        ? _weekdaysAr[index]
        : _weekdaysEn[index];
  }

  static String _formatLongDate(
    DateTime localDate,
    WaTimeFormatConfig config, {
    required bool includeYear,
  }) {
    final isAr = config.language == WaLanguage.ar;
    final month = isAr
        ? _monthsAr[localDate.month - 1]
        : _monthsEn[localDate.month - 1];
    final String raw;
    if (isAr) {
      raw = includeYear
          ? '${localDate.day} $month ${localDate.year}'
          : '${localDate.day} $month';
    } else if (config.dateOrder == DateOrder.mdy) {
      raw = includeYear
          ? '$month ${localDate.day}, ${localDate.year}'
          : '$month ${localDate.day}';
    } else {
      raw = includeYear
          ? '${localDate.day} $month ${localDate.year}'
          : '${localDate.day} $month';
    }
    return formatDigits(raw, config);
  }

  static String _wrapNumeric(String raw, WaTimeFormatConfig config) {
    final localized = formatDigits(raw, config);
    if (config.language == WaLanguage.ar && config.useBidiIsolates) {
      return '$lri$localized$pdi';
    }
    return localized;
  }

  static String _arSeconds(
    int n, {
    required bool egyptian,
    required bool genitive,
  }) {
    if (n == 1) return egyptian ? 'ثانية' : 'ثانية واحدة';
    if (n == 2) return genitive ? 'ثانيتين' : 'ثانيتان';
    if (n >= 3 && n <= 10) return egyptian ? '$n ثواني' : '$n ثوانٍ';
    return '$n ثانية';
  }

  static String _arMinutes(
    int n, {
    required bool egyptian,
    required bool genitive,
  }) {
    if (n == 1) return egyptian ? 'دقيقة' : 'دقيقة واحدة';
    if (n == 2) return genitive ? 'دقيقتين' : 'دقيقتان';
    if (n >= 3 && n <= 10) return egyptian ? '$n دقايق' : '$n دقائق';
    return '$n دقيقة';
  }

  static String _arHours(
    int n, {
    required bool egyptian,
    required bool genitive,
  }) {
    if (n == 1) return egyptian ? 'ساعة' : 'ساعة واحدة';
    if (n == 2) return genitive ? 'ساعتين' : 'ساعتان';
    if (n >= 3 && n <= 10) return '$n ساعات';
    return '$n ساعة';
  }
}
