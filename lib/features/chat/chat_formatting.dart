/// دوال تنسيق نقية لمحادثة — **بدون `BuildContext` وبدون `State`**.
///
/// دي «المفردات المشتركة»: أي widget مستخرج من `chat_screen.dart` محتاجها،
/// ووجودها هنا بدل الملف الكبير هو اللي بيخلي الاستخراج ممكن أصلًا. مفيش
/// دالة هنا بتلمس حالة أو شاشة — مدخلات ومخرجات بس، فبتتختبر في أجزاء من
/// الثانية.
library;

import '../../design/numerals.dart';

/// نفس اليوم في التوقيت المحلي (مش UTC، ومش بنفس اليوم بالتاريخ الخام).
bool sameDay(DateTime a, DateTime b) {
  final x = a.toLocal();
  final y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// عدّ + اسم بصيغة عربية صح: ١ «يوم واحد»، ٢ «يومين»، ٣–١٠ «٤ أيام»،
/// ١١+ «١١ يوم».
///
/// نفس قاعدة [Ar.membersLabel]، ومكتوبة هنا لأن الأسماء اللي بنحتاجها
/// (يوم/شهر/سنة/رسالة/محادثة) مش كلها في `Ar`. اللي كان قبل كده
/// «قبل ١ يوم» و«قبل ٢ شهر» و«قبل ٢ سنة» — صيغ مكسورة في واجهة عربية.
String countLabel(
  int count, {
  required String one,
  required String two,
  required String few,
  required String many,
}) {
  if (count == 1) return one;
  if (count == 2) return two;
  if (count >= 3 && count <= 10) return '${Ar.number(count)} $few';
  return '${Ar.number(count)} $many';
}

