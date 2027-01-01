import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/calls/call_history_screen.dart'
    show debugCallHistoryNow;

/// لحظة العرض اللي اللقطات المرجعية بتتثبّت عليها.
///
/// ٢٤ ديسمبر ٢٠٢٦، ٨ م — تاريخ توليد معظم اللقطات في `test/shots`
/// (`git log -1 -- test/shots`). القيمة ثابتة، فالنص المشتق من الوقت
/// («اليوم» / «أمس» / اسم اليوم / التاريخ، ووقت صف المحادثة، ووقت سجل
/// المكالمة) ما بيتغيّرش مع تاريخ تشغيل الـCI.
///
/// ليه اللقطات كانت بتتحرك: `Ar.dayLabel` و`SmartDateAr.format` و
/// `callWhenLabel` بيقارنوا بـ«الآن». الفيكستشر ثابت (٢٠ ديسمبر مثلًا)،
/// فالفاصل كان بيطلع «الأحد» يوم ٢٤، و«٢٠ ديسمبر ٢٠٢٦» يوم ٢٨ — نفس
/// الكود، صورة مختلفة، فالتست بيفشل من غير ما حد يلمس حاجة.
final DateTime shotNow = DateTime(2026, 12, 24, 20, 0);

/// تثبيت ساعة العرض وساعة سجل المكالمات على [at] (افتراضيًا [shotNow]).
void pinDisplayClock([DateTime? at]) {
  final DateTime moment = at ?? shotNow;
  debugDisplayNow = moment;
  debugCallHistoryNow = moment;
}

/// رجوع الساعتين للساعة الحقيقية.
void unpinDisplayClock() {
  debugDisplayNow = null;
  debugCallHistoryNow = null;
}
