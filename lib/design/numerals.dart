/// الأرقام في الواجهة: عربية-هندية (٠١٢٣٤٥٦٧٨٩) من مكان واحد.
///
/// سبب وجود الملف: الأرقام كانت بتتكتب في كل شاشة بطريقتها، فطلعت أرقام
/// لاتينية في أماكن عربية (وقت المحادثة، تاريخ الفاصل، عدّاد الإعدادات،
/// مدة المكالمة). القاعدة دلوقتي: مفيش `hour.toString()` ولا `DateFormat`
/// بره الملف ده — و`test/numerals_test.dart` بيفشل لو حد كتب واحدة.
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

  /// ساعة:دقيقة بصفر بادئ — «١٠:٢٤».
  static String clock(DateTime at) {
    final local = at.toLocal();
    return digits(
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}',
    );
  }

  /// يوم/شهر — «٢/١».
  static String dayMonth(DateTime at) {
    final local = at.toLocal();
    return digits('${local.day}/${local.month}');
  }

  /// يوم/شهر/سنة — «٢/١/٢٠٢٦».
  static String date(DateTime at) {
    final local = at.toLocal();
    return digits('${local.day}/${local.month}/${local.year}');
  }

  /// وقت صف المحادثة: النهاردة ساعة، إمبارح «أمس»، وأقدم يوم/شهر.
  ///
  /// الدالة هنا مش في الشاشة عشان تتختبر لوحدها: كل الصفوف في لقطة المراجعة
  /// كانت مكتوب عليها «أمس»، والسبب إن تواريخ اللقطة نفسها متثبتة على
  /// إمبارح — مش إن التنسيق بايظ. الاختبار بيثبت التلات حالات.
  static String listTime(DateTime? at, {DateTime? now}) {
    if (at == null) return '';
    final local = at.toLocal();
    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return clock(local);
    if (diff == 1) return 'أمس';
    return dayMonth(local);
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
