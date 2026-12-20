import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';

/// حارس: التطبيق كله بياخد خط النظام زي واتساب.
///
/// أي `fontFamily` صريح في أي ملف جوه lib/ (شاشة، ويدجت، زر، توكن) بيرجّع
/// الخط المخصص اللي اتشال، فالاختبار ده بيفشل بدل ما الشكل يختلف من شاشة
/// لشاشة من غير ما حد ياخد باله.
void main() {
  test('مفيش عائلة خط صريحة في أي ملف جوه lib/', () {
    final offenders = <String>[];
    final dir = Directory('lib');
    expect(dir.existsSync(), isTrue);

    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      // الكود بس: سطر تعليق بيشرح «مفيش fontFamily» مش مخالفة.
      final source = entity
          .readAsLinesSync()
          .where((line) {
            final t = line.trimLeft();
            return !t.startsWith('//') && !t.startsWith('///');
          })
          .join('\n');
      // قايمة الخطوط البديلة مسموحة في ملف الثيم بس: دي مش عائلة خط
      // مخصصة، دي طلب للنظام/المتصفح يستخدم أول خط فيه حروف عربية.
      final allowFallbackList = entity.path == 'lib/theme/app_theme.dart';
      for (final needle in <String>[
        'fontFamily:',
        if (!allowFallbackList) 'fontFamilyFallback',
        'GoogleFonts',
        'google_fonts',
      ]) {
        if (source.contains(needle)) {
          offenders.add('${entity.path}: $needle');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'خطوط مخصصة ممنوعة — سيب العيلة للثيم/خط النظام:\n'
          '${offenders.join('\n')}',
    );
  });

  test('الثيم مابيحطش عائلة خط', () {
    for (final theme in <ThemeData>[AppTheme.light(), AppTheme.dark()]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, isNot('IBMPlexSansArabic'));
      expect(theme.textTheme.titleMedium?.fontFamily, isNot('IBMPlexSansArabic'));
      expect(theme.textTheme.bodySmall?.fontFamily, isNot('Cairo'));
      expect(theme.textTheme.labelLarge?.fontFamily, isNot('Tajawal'));
    }
  });

  test('مفيش ملفات خط في الأصول ولا في pubspec', () {
    final assets = Directory('assets');
    if (assets.existsSync()) {
      final fonts = assets
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.ttf') || f.path.endsWith('.otf'))
          .map((f) => f.path)
          .toList();
      expect(fonts, isEmpty, reason: 'ملفات خط مش لازم تتشحن: $fonts');
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('fonts:'), isFalse);
    expect(pubspec.contains('google_fonts'), isFalse);
  });
}
