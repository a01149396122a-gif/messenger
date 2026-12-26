// عطل ٢٥٣: مصطلح دور الأدمن كان متضارب — المنيو «خليه أدمن»، الديالوج
// «هيبقى أدمن»، والبادج «مشرف مجموعة». المصطلح الموحّد هو اللي البادج
// بيستخدمه: «مشرف».
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart'
    show groupActionErrorText;

/// الملف من غير تعليقات: بنفحص النصوص اللي بتتعرض للمستخدم بس.
String _visibleSource(String path) {
  final source = File(path).readAsStringSync();
  return source
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'//.*$'), ''))
      .join('\n');
}

void main() {
  test('اسم دور الأدمن اللي بيتعرض للمستخدم «مشرف»', () {
    expect(roleToArabic(ChatRole.admin), 'مشرف');
  });

  test('رسالة السيرفر «admins only» بتستخدم نفس المصطلح', () {
    expect(
      groupActionErrorText(PostgrestException(message: 'admins only')),
      'المشرفين بس اللي يقدروا يعملوا ده.',
    );
  });

  test('مفيش «أدمن» في أي نص ظاهر في معلومات المجموعة', () {
    final visible = _visibleSource('lib/features/chat/group_info_screen.dart');
    expect(visible.contains('أدمن'), isFalse,
        reason: 'المصطلح الموحّد «مشرف» — البادج هو المرجع');
  });

  test('بنود الأدوار في منيو العضو بالمصطلح الموحّد', () {
    final visible = _visibleSource('lib/features/chat/group_info_screen.dart');
    expect(visible.contains("Text('خليه مشرف')"), isTrue);
    expect(visible.contains('انت المشرف الوحيد — عيّن مشرف تاني الأول'), isTrue);
    expect(visible.contains('وانت تبقى مشرف.'), isTrue);
  });

  test('رسايل خطأ الأدوار في auth_service بالمصطلح الموحّد', () {
    final visible = _visibleSource('lib/data/auth_service.dart');
    expect(visible.contains('المشرفين بس اللي يقدروا يعملوا ده.'), isTrue);
    expect(visible.contains('المشرف مش مسموح له بالعملية دي.'), isTrue);
    expect(visible.contains("'الأدمن بس اللي يقدر يعمل ده.'"), isFalse);
  });
}
