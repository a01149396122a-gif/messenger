import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

/// حارس: التطبيق كله بيرسم بخط واحد مشحون مع البايندل (Cairo).
///
/// قبل كده كان التطبيق بياخد خط النظام، والخط الافتراضي لأندرويد في العربي
/// طلع رفيع ووحش. دلوقتي الخط ملفات في `assets/fonts/cairo` ومعلن في
/// `pubspec.yaml`، والثيم بيحطه على كل النصوص. الاختبار ده بيمنع الرجوع
/// لخط النظام من غير ما حد ياخد باله، وبيمنع أي شاشة تحط عيلة خط بنفسها
/// (الشكل كان بيختلف من شاشة لشاشة).
void main() {
  test('الثيم بيحط Cairo على كل نصوص التطبيق', () {
    for (final theme in <ThemeData>[AppTheme.light(), AppTheme.dark()]) {
      final textTheme = theme.textTheme;
      for (final style in <TextStyle?>[
        textTheme.headlineSmall,
        textTheme.titleLarge,
        textTheme.titleMedium,
        textTheme.titleSmall,
        textTheme.bodyLarge,
        textTheme.bodyMedium,
        textTheme.bodySmall,
        textTheme.labelLarge,
        textTheme.labelSmall,
        theme.appBarTheme.titleTextStyle,
        theme.listTileTheme.titleTextStyle,
        theme.listTileTheme.subtitleTextStyle,
        theme.dialogTheme.titleTextStyle,
      ]) {
        expect(
          style?.fontFamily,
          AppFonts.family,
          reason: 'نمط نص من غير عيلة الخط المشحونة: $style',
        );
      }
      expect(textTheme.bodyMedium?.fontFamilyFallback, AppFonts.fallback);
    }
  });

  test('ملفات Cairo موجودة ومعلنة في pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('family: Cairo'), isTrue);
    expect(pubspec.contains('google_fonts'), isFalse);
    for (final weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final file = File('assets/fonts/cairo/Cairo-$weight.ttf');
      expect(file.existsSync(), isTrue, reason: 'ناقص: ${file.path}');
      // ملف مختصر أو تالف بيبقى أصغر من كده بكتير.
      expect(
        file.lengthSync(),
        greaterThan(80000),
        reason: '${file.path} صغير — يمكن يكون نسخة مختصرة',
      );
      expect(pubspec.contains(file.path), isTrue);
    }
    expect(File('assets/fonts/cairo/OFL.txt').existsSync(), isTrue);
  });

  test('مفيش عيلة خط مكتوبة في الشاشات', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      // ملفات الثيم والإعداد بس هي اللي بتعرف اسم العيلة.
      if (entity.path.startsWith('lib/theme/') ||
          entity.path.startsWith('lib/design/')) {
        continue;
      }
      final source = entity
          .readAsLinesSync()
          .where((line) {
            final t = line.trimLeft();
            return !t.startsWith('//') && !t.startsWith('///');
          })
          .join('\n');
      for (final needle in <String>['fontFamily:', 'GoogleFonts', 'google_fonts']) {
        if (source.contains(needle)) {
          offenders.add('${entity.path}: $needle');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'عيلة الخط بتتحدد في الثيم بس:\n${offenders.join('\n')}',
    );
  });
}
