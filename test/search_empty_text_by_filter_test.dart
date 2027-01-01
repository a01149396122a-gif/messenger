// نص «مفيش نتايج» في البحث بيتبع الفلتر.
//
// العيب اللي كان: نص واحد لكل الفلاتر — «نص» و«صور» و«صوت» كلهم بيقولوا
// «مفيش رسالة فيها الكلمة دي»، واللي بيوحي إن الفلتر ما اتطبقش.
//
// بيتشغل بـ: flutter test test/search_empty_text_by_filter_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('كل فلتر ليه نصه', () {
    final source =
        File('lib/features/chats/chat_list_screen.dart').readAsStringSync();
    expect(source.contains('String _noHitsText()'), isTrue);
    expect(source.contains('مفيش صورة فيها الكلمة دي'), isTrue);
    expect(source.contains('مفيش تسجيل صوتي فيه الكلمة دي'), isTrue);
    expect(source.contains('مفيش ملف فيه الكلمة دي'), isTrue);
    expect(source.contains('مفيش رسالة نصية فيها الكلمة دي'), isTrue);
    // النص القديم لسه موجود كحالة «الكل» بس.
    final at = source.indexOf('String _noHitsText()');
    final block = source.substring(at, at + 700);
    expect(block.contains('default:'), isTrue);
    expect(block.contains("'مفيش رسالة فيها الكلمة دي'"), isTrue);
  });

  test('القايمة بتستخدم الدالة مش نص ثابت', () {
    final source =
        File('lib/features/chats/chat_list_screen.dart').readAsStringSync();
    expect(source.contains('Text(_noHitsText(), style: texts.bodySmall)'),
        isTrue);
  });
}
