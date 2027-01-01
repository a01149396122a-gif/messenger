import 'package:flutter/widgets.dart';

import 'numerals.dart';

/// نتيجة تنسيق التاريخ: النص + هل لازم يتعرض LTR.
class SmartDateLabel {
  const SmartDateLabel(this.text, {this.forceLtr = false});

  final String text;

  /// التاريخ المختصر «٥/١٢» لازم LTR: الشرطة المائلة محرف فاصل ضعيف،
  /// والأرقام العربية-هندية حواليه بتعيد الترتيب في السياق العربي.
  final bool forceLtr;
}

/// تنسيق الوقت الذكي في القوايم — بدل «٢٠٢٦/١٢/٢٠» المضغوط على كل صف.
///
/// القواعد: النهارده = الساعة (١٢ ساعة بص/م)، أمس = «أمس»، آخر أسبوع = اسم
/// اليوم، وبعد كده تاريخ مختصر (يوم/شهر)، والسنة اللي فاتت بسنتها.
///
/// الحساب بأيام التقويم (`DateTime.utc(y,m,d)`) مش بفرق الساعات: رسالتين
/// بينهم ١٠ دقايق عبر نص الليل المفروض واحدة «النهارده» والتانية «أمس»،
/// وفرق الساعات كان بيغلط. وفي مصر التوقيت الصيفي بيرجّع ٢٣ ساعة في اليوم،
/// فالحساب بالساعات كان بيكسر الأسبوع كمان.
abstract final class SmartDateAr {
  const SmartDateAr._();

  /// فاضي في ٠ لأن `DateTime.weekday` بيبدأ من ١ (الإثنين).
  static const List<String> _weekdays = <String>[
    '',
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static SmartDateLabel format(DateTime timestamp, {DateTime? now}) {
    final DateTime localTs = timestamp.toLocal();
    final DateTime localNow = (now ?? debugDisplayNow ?? DateTime.now()).toLocal();
    final DateTime todayUtc =
        DateTime.utc(localNow.year, localNow.month, localNow.day);
    final DateTime msgUtc =
        DateTime.utc(localTs.year, localTs.month, localTs.day);
    final int dayDiff = todayUtc.difference(msgUtc).inDays;

    // مستقبلي (ساعة الجهاز مش مضبوطة) بيتعامل زي النهارده.
    if (dayDiff <= 0) return SmartDateLabel(Ar.clock12(localTs));
    if (dayDiff == 1) return const SmartDateLabel('أمس');
    if (dayDiff <= 6) return SmartDateLabel(_weekdays[localTs.weekday]);

    final String day = Ar.number(localTs.day);
    final String month = Ar.number(localTs.month);
    if (localTs.year == localNow.year) {
      return SmartDateLabel('$day/$month', forceLtr: true);
    }
    return SmartDateLabel('$day/$month/${Ar.number(localTs.year)}',
        forceLtr: true);
  }
}

/// `Text` بيعرض التاريخ الذكي، وبيلفّه في `Directionality` LTR لما يكون
/// تاريخ مختصر. التاريخ اللي بيتعرض في جملة عربية بدل ما يتلف هنا، بيتلف
/// بـ`\u2066…\u2069` (نفس قاعدة `Ltr.isolate`).
class SmartDateText extends StatelessWidget {
  const SmartDateText({
    super.key,
    required this.timestamp,
    this.style,
    this.now,
  });

  /// null = مفيش تاريخ (رسالة مسودة مثلًا): بيتعرض فاضي.
  final DateTime? timestamp;

  final TextStyle? style;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final DateTime? at = timestamp;
    if (at == null) return Text('', style: style);
    final SmartDateLabel label = SmartDateAr.format(at, now: now);
    final Text text = Text(
      label.text,
      maxLines: 1,
      softWrap: false,
      // **visible مش clip.** الافتراضي في `Text` هو `clip`: لو الصندوق
      // ضاق حرف واحد عن عرض النص، الأرقام بتتقص وانت شايف وقت تاني
      // («١٠:٣٢ ص» بقت «١:٣٢ ص» في قايمة المحادثات). الوقت رقم واحد
      // مالوش بديل: يتعرض كامل، ولو ضاق الصف بيتصغّر (FittedBox عند
      // المستدعي) مش يتقطع.
      overflow: TextOverflow.visible,
      textDirection: label.forceLtr ? TextDirection.ltr : null,
      style: style,
    );
    if (!label.forceLtr) return text;
    return Directionality(textDirection: TextDirection.ltr, child: text);
  }
}
