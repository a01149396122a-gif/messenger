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
    // القاعدة: Cairo هي الخط الافتراضي للتطبيق كله، وNoto Naskh مسموح على
    // شاشة المحادثة بس، وأي عيلة تانية بتفشل.
    //
    // اللي بيتفحص هو اسم العيلة اللي الشاشة بتكتبه بنفسها: نص حرفي
    // ('Cairo'، 'Roboto'، …) أو توكن من AppFonts. تمرير عيلة أيقونة جاهزة
    // (icon.fontFamily) مش كتابة اسم عيلة، فمسموح.
    final offenders = <String>[];
    final literal = RegExp(r"""fontFamily:\s*['"]""");
    final token = RegExp(r'fontFamily:\s*(AppFonts\.[A-Za-z0-9_]+)');
    // عيلة الأيقونات مسموحة في أي مكان: الرسّامات بتحتاج العيلة صريحة عشان
    // ترسم الجليف، ودي مش عيلة نص.
    const anyPlaceFamilies = <String>{'AppFonts.iconFamily'};
    // عيلة الواجهة (`AppFonts.family` = Cairo) مسموحة في شاشة المحادثة
    // **بس**، ولسه ممنوعة في أي شاشة تانية: `chatTextSpan` بيقسّم النص
    // مقطعين — العربي بخط الشات واللاتيني بخط الواجهة — لأن Naskh عنده
    // جليفات لاتيني، فالـfallback ما بيشتغلش أبدًا واللاتيني بيطلع سيريف
    // وسط واجهة Cairo. ده قرار تصميم موثّق في الودجت نفسه، مش استثناء
    // عشان البوابة تعدّي.
    const chatOnlyFamilies = <String>{
      'AppFonts.family',
      'AppFonts.chatFamily',
      'AppFonts.chatFontOverride',
    };

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      // ملفات الثيم والإعداد هي اللي بتعرف اسم العيلة.
      if (entity.path.startsWith('lib/theme/') ||
          entity.path.startsWith('lib/design/')) {
        continue;
      }
      // أدوات تطوير مستقلة (معاينات/بنشمارك): مفيش أي `import` ليها من
      // `lib`، يعني مش جزء من واجهة المستخدم. القاعدة على الشاشات اللي
      // المستخدم بيشوفها.
      if (entity.path.startsWith('lib/dev/')) continue;
      final isChatScreen = entity.path.startsWith('lib/features/chat/');
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final trimmed = line.trimLeft();
        if (trimmed.startsWith('//')) continue;
        if (literal.hasMatch(line)) {
          offenders.add('${entity.path}:${i + 1}: عيلة نص حرفية');
          continue;
        }
        final match = token.firstMatch(line);
        if (match == null) continue;
        final family = match.group(1)!;
        if (anyPlaceFamilies.contains(family)) continue;
        if (!chatOnlyFamilies.contains(family)) {
          offenders.add('${entity.path}:${i + 1}: $family مش مسموح بره الثيم');
        } else if (!isChatScreen) {
          offenders.add(
            '${entity.path}:${i + 1}: $family مسموح على شاشة المحادثة بس',
          );
        }
      }
      for (final needle in <String>['GoogleFonts', 'google_fonts']) {
        if (lines.any((line) => line.contains(needle))) {
          offenders.add('${entity.path}: $needle');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'الخط الافتراضي Cairo من الثيم، وNoto Naskh للشات بس:\n'
          '${offenders.join('\n')}',
    );
  });
}
