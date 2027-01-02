// test-quality: حارس على الكود المصدري — بيقرا ملف ويقيس وجود سطرين،
// مفيش فعل واجهة ولا شبكة. الحالة اللي بتحرسها خاصة بالكلاس.
// `_invalidateBootExtras` لازم تصفّر الـuid كمان.
//
// كان بيصفّر اللقطة بس ويسيب `_bootExtrasUid`، فـ`_bootExtrasOnce` كانت
// تفتكر إن اللقطة موجودة وترجّع `_bootExtras!` على null → «Null check
// operator used on a null value». النتيجة: بعد أي حظر، `myBlockedIds()`
// بيرمي فتحميل قايمة المحادثات يفشل كله (الصف المحظور يفضل ظاهر)، وشاشة
// الخصوصية تفضل «محمّلتش. جرّب تاني».
//
// التست بيقيس الفرق على مستوى الكود المصدري لأن الحالة خاصة بالكلاس
// (`_bootExtrasUid` مش معروض) — والحارس المطلوب إن السطرين موجودين.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('إبطال لقطة الإقلاع بيصفّر uid كمان', () {
    final source =
        File('lib/data/supabase_chat_repository.dart').readAsStringSync();
    final start = source.indexOf('void _invalidateBootExtras() {');
    expect(start, greaterThan(-1), reason: 'الدالة موجودة');
    final body = source.substring(start, source.indexOf('}', start));
    expect(body.contains('_bootExtras = null;'), isTrue);
    expect(
      body.contains('_bootExtrasUid = null;'),
      isTrue,
      reason: 'من غيرها اللقطة بترجع null بعلامة ! وترمي',
    );
  });
}
