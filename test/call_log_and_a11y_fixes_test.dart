// عطل ٢٥٥:
// ٤) سجل المكالمات كان بصيغة ٢٤ ساعة («١٤:٥٥») وقايمة المحادثات «٢:٤٦ م».
// ٥) a11y: فلاتر سجل المكالمات كانت معرّفة checkbox (اختيار واحد من متعدد
//    = radio)، وخانة الرقم السري اسمها المعلن «••••» مش «الرقم السري».
// ١) الحالة المنشورة: الاستعلام كان بيفلتر بـexpires_at بساعة الجهاز، فأي
//    فرق ساعة بيرجّع 200 بلا صفوف والحالة ما تظهرش.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/calls/call_history_screen.dart';

String _code(String path) => File(path).readAsStringSync();

void main() {
  test('وقت سجل المكالمات بنفس صيغة باقي التطبيق (١٢ ساعة + ص/م)', () {
    final DateTime at = DateTime(2026, 12, 26, 14, 55);
    final String label = callWhenLabel(at, now: DateTime(2026, 12, 26, 20))
        .replaceAll('\u00A0', ' ');
    expect(label, Ar.clock12(at));
    expect(label.contains('م'), isTrue, reason: 'لازم يكون فيه ص/م');
    expect(label.contains('٢:٥٥'), isTrue);
    expect(label.contains('١٤:٥٥'), isFalse, reason: 'مفيش ٢٤ ساعة');

    final String compact = callWhenCompact(at, now: DateTime(2026, 12, 26, 20))
        .replaceAll('\u00A0', ' ');
    expect(compact, Ar.clock12(at));
  });

  test('فلاتر سجل المكالمات معرّفة كمجموعة متبادلة (radio) مش checkbox', () {
    final source = _code('lib/features/calls/call_history_screen.dart');
    expect(source.contains('inMutuallyExclusiveGroup: true'), isTrue,
        reason: 'الفلتر اختيار واحد من متعدد');
    // الشرائح نفسها لسه ChoiceChip — الشكل ما اتغيّرش.
    expect(source.contains('ChoiceChip('), isTrue);
  });

  test('خانة الرقم السري اسمها المعلن «الرقم السري» مش النقط', () {
    final source = _code('lib/features/settings/app_lock_settings_screen.dart');
    expect(source.contains("label: 'الرقم السري'"), isTrue,
        reason: 'قارئ الشاشة لازم يسمّي الخانة باسمها');
  });

  test('قراءة الحالات مابتفلترش بساعة الجهاز', () {
    final source = _code('lib/data/supabase_status_repository.dart');
    expect(source.contains(".gt('expires_at'"), isFalse,
        reason: 'الفلترة الزمنية بساعة السيرفر (RLS) وبعدها محليًا');
  });
}
