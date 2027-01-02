/// ساعة العرض في التستات: بتحل محل `DateTime.now()` في أي نص بيتحسب
/// بالنسبة لـ«الآن» (فاصل اليوم، وقت الصف في القايمة، عنوان مجموعة في المعرض).
///
/// ليه: اللقطات المرجعية بتتقارن بالبكسل، والنص ده كان بيتغيّر مع تاريخ
/// تشغيل الـCI — «اليوم» بقت «أمس» بقت اسم يوم بقت تاريخ، فاللقطة تفشل من
/// غير ما الكود يتغيّر. التست بيثبّت اللحظة، والكود بيفضل بيقرا الساعة
/// الحقيقية في الإنتاج.
///
/// null = الساعة الحقيقية. مفيش أي كود إنتاج بيغيّره؛ الإعداد في التست بس
/// (`test/support/display_clock.dart`).
DateTime? debugDisplayNow;

/// الأرقام في الواجهة: عربية-هندية (٠١٢٣٤٥٦٧٨٩) من مكان واحد.
///
/// سبب وجود الملف: الأرقام كانت بتتكتب في كل شاشة بطريقتها، فطلعت أرقام
/// لاتينية في أماكن عربية (وقت المحادثة، تاريخ الفاصل، عدّاد الإعدادات،
/// مدة المكالمة). القاعدة دلوقتي: مفيش `hour.toString()` ولا `DateFormat`
/// ولا دالة تحويل أرقام تانية بره الملف ده — و`test/numerals_test.dart`
/// بيفشل لو حد كتب واحدة، أو كتب نص عربي فيه رقم لاتيني أو `%` بدل `٪`.
///
/// الأرقام اللاتينية مسموحة في الحاجات التقنية بس: رقم تليفون، كود تحقق،
/// رقم إصدار، امتداد ملف، دقة فيديو. السطر اللي فيه استثناء بيتعلّم
/// بـ`// numerals-lint: ok (السبب)`.
///
/// الأرقام العربية-الهندية بتحافظ على ترتيب الخانات من الشمال لليمين زي
/// اللاتينية، فمفيش داعي لعكسها؛ التنسيق (النقطتين بين الساعة والدقيقة،
/// والشرطة المائلة بين اليوم والشهر) بيفضل زي ما هو.
abstract final class Ar {
  const Ar._();

  static const String _map = '٠١٢٣٤٥٦٧٨٩';

  /// بيحوّل أي رقم لاتيني في النص لعربي-هندي ويسيب باقي الحروف زي ما هي.
  static String digits(String raw) {
    final out = StringBuffer();
    for (final rune in raw.runes) {
      if (rune >= 0x30 && rune <= 0x39) {
        out.write(_map[rune - 0x30]);
      } else {
        out.writeCharCode(rune);
      }
    }
    return out.toString();
  }

  /// رقم صحيح أو عشري كـ«١٢» / «١٢.٥».
  static String number(num value) => digits(value.toString());

  /// عدد الأعضاء بصيغة عربية سليمة: «عضو واحد»، «عضوان»، «٣ أعضاء»،
  /// «١١ عضو».
  ///
  /// السبب: «٢ من الأعضاء» كانت بتترسم «٢٠ من الأعضاء» لأن الفاصل «·»
  /// محايد جنب الرقم في سياق RTL، فالمستخدم شاف عددين متضاربين في نفس
  /// الشاشة. المثنى «عضوان» بيشيل الرقم من أصله، والجمع بيتبني على
  /// قاعدة ٣–١٠ / ١١+.
  static String membersLabel(int count) {
    if (count == 1) return 'عضو واحد';
    // «عضوان» مش «عضوين»: الدالة دي بترجّع ليبل مستقل (هيدر المجموعة، سطر
    // القايمة، هيدر الأعضاء) ومش بتحط جوه جملة — فالمثنى مرفوع. نفس الصيغة
    // اللي معلَّقة في chat_screen.dart عند «والاتنين «عضوان»».
    if (count == 2) return 'عضوان';
    if (count >= 3 && count <= 10) return '${number(count)} أعضاء';
    return '${number(count)} عضو';
  }

  /// ساعة:دقيقة بصفر بادئ — «١٠:٢٤».
  static String clock(DateTime at) {
    final local = at.toLocal();
    return digits(
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}',
    );
  }

  /// عدّاد التسجيل: دقايق من غير صفر بادئ — «٠:٠٠» لحد «١٢:٤٥».
  ///
  /// مش [duration]: عدّاد التسجيل بيقف جنب الموجة في كبسولة ضيقة، فالصفر
  /// البادئ بياخد مساحة من غير فايدة.
  static String counter(Duration value) {
    final int total = value.inSeconds.abs();
    final int minutes = total ~/ 60;
    final String seconds = (total % 60).toString().padLeft(2, '0');
    return digits('$minutes:$seconds');
  }

  /// ساعة الدردشة بنظام ١٢ ساعة مع ص/م — «١٠:٢٤ ص» أو «١:١٥ م».
  ///
  /// ده تنسيق واتساب العربي نفسه؛ الـ[clock] الـ٢٤ ساعة فضل للشاشات
  /// اللي بتعرض وقت تقني (سجل مكالمات، تشخيص).
  static String clock12(DateTime at) {
    final local = at.toLocal();
    final int h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final String period = local.hour < 12 ? 'ص' : 'م';
    return digits(
      '$h12:${local.minute.toString().padLeft(2, '0')} $period',
    );
  }

  static const List<String> _months = <String>[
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

  static const List<String> _weekdays = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// فاصل اليوم في الدردشة — «اليوم» / «أمس» / «الخميس» /
  /// «٢٠ ديسمبر ٢٠٢٦»، زي واتساب العربي.
  static String dayLabel(DateTime at, {DateTime? now}) {
    final local = at.toLocal();
    final DateTime current = (now ?? debugDisplayNow ?? DateTime.now()).toLocal();
    final DateTime today = DateTime(current.year, current.month, current.day);
    final DateTime day = DateTime(local.year, local.month, local.day);
    // الفرق بين يومين لازم يتحسب على تواريخ UTC-منتصف-الليل: الطرح بين
    // تواريخ محلية بيطلع ٢٣ أو ٢٥ ساعة في يوم تغيير التوقيت الصيفي، و
    // `inDays` بيقصّرها لصفر — فـ«أمس» كانت بتطلع «اليوم» مرتين في السنة.
    final int diff = DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(day.year, day.month, day.day))
        .inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'أمس';
    if (diff > 1 && diff < 7) return _weekdays[local.weekday - 1];
    return digits('${local.day} ${_months[local.month - 1]} ${local.year}');
  }

  /// يوم/شهر — «٢/١».
  static String dayMonth(DateTime at) {
    final local = at.toLocal();
    return digits('${local.day}/${local.month}');
  }

  /// اسم الشهر والسنة — «ديسمبر ٢٠٢٦» (سطر عنوان منتقي التاريخ، م-٣).
  static String monthYear(DateTime at) {
    final local = at.toLocal();
    return '${_months[local.month - 1]} ${digits('${local.year}')}';
  }

  /// أيام الأسبوع القصيرة بترتيب واتساب العربي: الأسبوع بيبدأ سبت،
  /// والقايمة من اليمين للشمال (أول عنصر بيترسم على اليمين في RTL).
  static const List<String> shortWeekdays = <String>[
    'سبت',
    'جمعة',
    'خميس',
    'أربعاء',
    'ثلاثاء',
    'إثنين',
    'أحد',
  ];

  /// يوم/شهر/سنة — «٢/١/٢٠٢٦».
  static String date(DateTime at) {
    final local = at.toLocal();
    return digits('${local.day}/${local.month}/${local.year}');
  }

  /// مدة لعمود سجل المكالمات: نفس [duration] بس بمسافة رقيقة قبل النقطتين
  /// لما تكون الدقايق صفر — «٠ :٢٢» بدل «٠٠:٢٢».
  ///
  /// السبب: الصفر العربي-الهندي «٠» **نقطة**، فـ«٠٠:» بيبان تلات نقط
  /// متتالية («···») والمستخدم ما بيفرّقش بينها وبين النقطتين. المسافة
  /// الرقيقة (U+2009) بتفصلهم من غير ما تغيّر شكل الأرقام ولا الشكل العام
  /// عن واتساب. المدد فوق دقيقة زي ما هي («١٢:٣٤»، «١:٠٢:٠٣»).
  static String callLogDuration(Duration value) {
    final total = value.inSeconds.abs();
    if (total >= 3600) return duration(value);
    // أقل من دقيقة: «٢٢ث». الصفر العربي «٠» نقطة، فـ«٠٠:» بيبان تلات نقط
    // والمستخدم ما بيفرّقش بينها وبين النقطتين؛ والمسافة الرقيقة قلبت
    // الترتيب لـ«٢٢:٠» بسبب الـbidi.
    if (total < 60) return digits('$totalث');
    final minutes = total ~/ 60;
    final ss = (total % 60).toString().padLeft(2, '0');
    return digits('$minutes:$ss');
  }

  /// مدة زي عدّاد المكالمة أو الفيديو — «٠١:٠٥» أو «١:٠٢:٠٣».
  static String duration(Duration value) {
    final total = value.inSeconds.abs();
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final ss = seconds.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    if (hours > 0) {
      return digits('${hours.toString().padLeft(2, '0')}:$mm:$ss');
    }
    return digits('$mm:$ss');
  }
}
